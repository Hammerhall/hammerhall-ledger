# Статья 13б «Поставщик не отвечает» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье. Поставщика играет
# supplier/Supplier.java, порт — NAKOVALNYA_SUPPLIER_PORT, по умолчанию 8081.
# «Было» — вариант с MilkSupplier и SupplierConfig из примера статьи 13а: без onStatus и без тайм-аутов.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
SPORT=${NAKOVALNYA_SUPPLIER_PORT:-8081}
BASE=http://localhost:$PORT
JSON=(-H "Content-Type: application/json")
C=src/main/java/example/nakovalnya
PREVIOUS=$PWD/../13a-rest-client
TAIL='"status":502,"title":"С поставщиком не вышло","type":"https://nakovalnya.example/problems/supplier"}'

start_app() {   # start_app <jar> <лог> [опции java]
    local jar=$1 log=$2
    shift 2
    java -Dstdout.encoding=UTF-8 "$@" -jar "$jar" --server.port="$PORT" --supplier.url="http://localhost:$SPORT" >"$log" 2>&1 &
    APP=$!
    if wait_http "$BASE/menu" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

start_supplier() {   # start_supplier <лог> [режим]
    local log=$1 i
    shift
    : >"$log"
    java -Dstdout.encoding=UTF-8 -Dport="$SPORT" supplier/Supplier.java "$@" >"$log" 2>&1 &
    SUP=$!
    for ((i = 0; i < 60; i++)); do
        if grep -qF "Поставщик слушает порт" "$log"; then pass "$(grep -m1 -F "Поставщик слушает порт" "$log")"; return; fi
        sleep 1
    done
    fail "не дождались поставщика"
}

stop_supplier() {
    kill "$SUP" 2>/dev/null
    wait "$SUP" 2>/dev/null || true
}

seconds_between() {   # seconds_between <сколько> <от> <до> <что>
    if awk -v s="$1" -v a="$2" -v b="$3" 'BEGIN { exit !(s >= a && s <= b) }'; then pass "$4: $1 с"; else fail "$4: $1 с, ждали $2–$3"; fi
}

section "Было: закрытый и выключенный поставщик — 500 у кофейни"
v=$(make_variant before)
cp "$PREVIOUS/$C/MilkSupplier.java" "$PREVIOUS/$C/SupplierConfig.java" "$v/$C/"
if (cd "$v" && mvn -B -q -ntp package -Dmaven.test.skip=true) >/dev/null 2>&1; then
    start_supplier target/closed.log closed
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/milk")
    expect_regex "$out" '^HTTP/1\.1 500' "закрыт — 500"
    show "$out"
    stop_supplier
    expect_regex "$(curl -si "$BASE/milk")" '^HTTP/1\.1 500' "выключен — 500"
    log=$(cat "$v/run.log")
    expect_contains "$log" 'HttpServerErrorException$ServiceUnavailable: 503 Service Unavailable: "{"error":"переучёт"}"' \
        "в логе — HttpServerErrorException"
    expect_contains "$log" "ResourceAccessException: I/O error on GET request for \"http://localhost:$SPORT/milk\": null" \
        "в логе — ResourceAccessException"

    section "Было: медленный поставщик — десять секунд"
    start_supplier target/slow.log slow
    out=$(curl -s -w '\n%{time_total} с\n' "${JSON[@]}" -d "@milk.json" "$BASE/milk/requests")
    expect_contains "$out" '{"number":"M-318","arrives":"07:30"}' "заявка принята"
    show "$out"
    seconds_between "$(tail -1 <<<"$out" | cut -d' ' -f1)" 10 12 "кофейня ждала"
    stop_app

    section "Было: два потока заняты ожиданием — /wifi не отвечает"
    start_app "$v/$JAR" "$v/threads.log" -Dserver.tomcat.threads.max=2
    curl -s -o /dev/null "$BASE/milk" &
    one=$!
    curl -s -o /dev/null "$BASE/milk" &
    two=$!
    sleep 2
    if curl -s -m 3 "$BASE/wifi" >/dev/null; then fail "/wifi ответил"; else pass "/wifi молчит три секунды"; fi
    wait "$one" "$two"
    expect_contains "$(curl -s "$BASE/wifi")" "Nakovalnya-Guest" "потоки освободились — /wifi отвечает"
    stop_app
    stop_supplier
else
    fail "вариант before не собрался"
fi

section "Стало: открытый поставщик — список, заявка и отказ на козье"
start_supplier target/open.log
start_app "$JAR" target/run.log
expect_contains "$(curl -s "$BASE/milk")" '{"code":"oat","title":"Овсяное","litres":6}' "список цел"
expect_contains "$(curl -s "${JSON[@]}" -d "@milk.json" "$BASE/milk/requests")" '{"number":"M-318","arrives":"07:30"}' "заявка цела"
expect_contains "$(cat goat.json)" '{"code":"goat","boxes":2}' "goat.json — как в статье"
out=$(curl -si "${JSON[@]}" -d "@goat.json" "$BASE/milk/requests")
expect_regex "$out" '^HTTP/1\.1 502' "козье — 502"
expect_contains "$out" "Content-Type: application/problem+json" "ProblemDetail"
expect_contains "$out" "{\"detail\":\"Молока «goat» больше нет. Обнови список\",\"instance\":\"/milk/requests\",$TAIL" "текст — как в статье"
show "$out"
out=$(curl -si -F "supplier=Обжарка на Лесной" -F "invoice=@words.csv" "$BASE/grain/invoice")
expect_regex "$out" '^HTTP/1\.1 400' "накладная из 10б — по-прежнему 400: в CafeErrors оба обработчика"
expect_contains "$out" "https://nakovalnya.example/problems/bad-invoice" "и свой вид отказа"
stop_supplier

section "Стало: закрыт — 502 на список и на заявку"
start_supplier target/closed.log closed
out=$(curl -s "$BASE/milk")
expect_contains "$out" "{\"detail\":\"Поставщик сейчас закрыт. Попробуй позже\",\"instance\":\"/milk\",$TAIL" "список"
show "$out"
expect_contains "$(curl -s "${JSON[@]}" -d "@milk.json" "$BASE/milk/requests")" "Поставщик сейчас закрыт. Попробуй позже" "заявка"
stop_supplier

section "Стало: молчит — 502 через четыре секунды, а заявка всё-таки принята"
start_supplier target/slow.log slow
# В статье до этого шага поставщик уже принял одну медленную заявку, M-318: отправим её сами.
curl -s -o /dev/null "${JSON[@]}" -d "@milk.json" "http://localhost:$SPORT/requests" &
first=$!
out=$(curl -s -w '\n%{time_total} с\n' "$BASE/milk")
expect_contains "$out" "{\"detail\":\"Поставщик молчит. Открой список чуть позже\",\"instance\":\"/milk\",$TAIL" "список"
show "$out"
seconds_between "$(tail -1 <<<"$out" | cut -d' ' -f1)" 4 6 "кофейня ждала"
out=$(curl -s "${JSON[@]}" -d "@milk.json" "$BASE/milk/requests")
expect_contains "$out" \
    "{\"detail\":\"Поставщик молчит. Заявка могла дойти: позвони ему и проверь\",\"instance\":\"/milk/requests\",$TAIL" "заявка"
show "$out"
wait "$first"
sleep 8
expect_contains "$(cat target/slow.log)" '→ 201 {"number":"M-319","arrives":"07:30","driver":"Семён"}' "поставщик заявку принял, номер — следующий"
stop_app
stop_supplier
expect_not_contains "$(cat target/run.log)" "ERROR" "в логе ни одной строки ERROR"
