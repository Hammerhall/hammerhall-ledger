# Статья 10б «Что ещё присылает клиент» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Накладные — invoice.csv и words.csv из «Примера целиком»; файл больше предела делает head, как в статье.
# Второй запуск — на русской машине: английский и там английский. «Что будет, если…» — вариант, где
# messages.properties назван иначе: языки на месте, а бина с текстами нет.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
C=src/main/java/example/nakovalnya

start_app() {   # start_app <jar> <лог> [опции java]
    local jar=$1 log=$2
    shift 2
    java -Dstdout.encoding=UTF-8 "$@" -jar "$jar" --server.port="$PORT" >"$log" 2>&1 &
    APP=$!
    if wait_http "$BASE/menu" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

build_variant() {   # build_variant <папка> — jar без тестов; 0 — собрался
    (cd "$1" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1
}

RES=src/main/resources
SUPPLIER="supplier=Обжарка на Лесной"
EN='{"title":"Menu for today","rows":[{"name":"Latte","price":"250 ₽"},{"name":"Cappuccino","price":"220 ₽"},{"name":"Espresso","price":"150 ₽"},'
RU='{"title":"Меню на сегодня","rows":[{"name":"латте","price":"250 ₽"},{"name":"капучино","price":"220 ₽"},{"name":"эспрессо","price":"150 ₽"},'

section "Новые классы, тексты, накладные; предел файла — в application.properties"
for f in InvoiceTotal BadInvoice InvoiceCheck GrainController CupSize CupChoice CupController MenuRow MenuBoard \
         MenuBoardController; do
    expect_file "$C/$f.java"
done
for f in messages messages_ru messages_en; do expect_file "$RES/$f.properties"; done
expect_file invoice.csv
expect_file words.csv
expect_contains "$(cat $RES/application.properties)" "spring.servlet.multipart.max-file-size=100KB" "предел файла — 100KB"
expect_contains "$(cat $RES/application.properties)" "spring.application.name=nakovalnya" "имя приложения на месте"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Накладная: итог; строку не разобрать — 400 с её номером"
expect_contains "$(curl -s -F "$SUPPLIER" -F "invoice=@invoice.csv" "$BASE/grain/invoice")" \
    '{"supplier":"Обжарка на Лесной","lines":2,"kg":42,"sum":66300}' "invoice.csv — как в статье"
out=$(curl -si -F "$SUPPLIER" -F "invoice=@words.csv" "$BASE/grain/invoice")
expect_regex "$out" '^HTTP/1\.1 400' "words.csv — 400"
expect_contains "$out" "Content-Type: application/problem+json" "application/problem+json"
expect_contains "$out" '{"detail":"Строку 3 накладной не разобрать","instance":"/grain/invoice","status":400,"title":"Накладную не разобрать","type":"https://nakovalnya.example/problems/bad-invoice","line":3}' \
    "тело — как в статье"
show "$out"

section "Другой тип тела — 415; файл больше предела — 413 без тела"
out=$(curl -si -H "Content-Type: application/json" -d '{}' "$BASE/grain/invoice")
expect_regex "$out" '^HTTP/1\.1 415' "JSON — 415"
head -c 150000 /dev/zero > target/big.csv
out=$(curl -si -F "$SUPPLIER" -F "invoice=@target/big.csv" "$BASE/grain/invoice")
expect_regex "$out" '^HTTP/1\.1 413' "150 000 байт — 413"
expect_contains "$out" "Content-Length: 0" "Content-Length: 0"

section "Стакан: cookie ставится, читается, без неё — null, XL — 400"
expect_contains "$(curl -s "$BASE/cup")" '{"sizes":["S","M","L"],"usual":null}' "без cookie — null"
out=$(curl -si -X PUT "$BASE/cup?size=L")
expect_regex "$out" '^HTTP/1\.1 200' "PUT /cup?size=L — 200"
expect_regex "$out" 'Set-Cookie: cup=L; Path=/; Max-Age=7776000; Expires=[^;]* GMT; HttpOnly; SameSite=Lax' "Set-Cookie — как в статье"
expect_contains "$out" '{"sizes":["S","M","L"],"usual":"L"}' "тело — уже с выбором"
show "$out"
expect_contains "$(curl -s -b "cup=L" "$BASE/cup")" '{"sizes":["S","M","L"],"usual":"L"}' "с cookie — L"
expect_regex "$(curl -si -b "cup=XL" "$BASE/cup")" '^HTTP/1\.1 400' "cup=XL — 400"

section "Доска с меню: en-GB — по-английски, ru — по-русски"
out=$(curl -s -H "Accept-Language: en-GB" "$BASE/menu/board")
expect_contains "$out" "$EN" "en-GB — как в статье"
show "$out"
expect_contains "$(curl -s -H "Accept-Language: ru" "$BASE/menu/board")" "$RU" "ru — как в статье"
stop_app
log=$(cat target/run.log)
expect_contains "$log" "MaxUploadSizeExceededException: Maximum upload size exceeded" "в логе — MaxUploadSizeExceededException"
expect_not_contains "$log" "ERROR" "в логе ни одной строки ERROR"

section "Русская машина: en — всё равно по-английски, ru — по-русски"
start_app "$JAR" target/run-ru.log -Duser.language=ru -Duser.country=RU
expect_contains "$(curl -s -H "Accept-Language: en" "$BASE/menu/board")" "$EN" "en"
expect_contains "$(curl -s -H "Accept-Language: ru" "$BASE/menu/board")" "$RU" "ru"
stop_app

section "⚠️ Без messages.properties бина с текстами нет: /menu/board — 500"
v=$(make_variant no-base)
mv "$v/src/main/resources/messages.properties" "$v/src/main/resources/other.properties"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si -H "Accept-Language: en" "$BASE/menu/board")" '^HTTP/1\.1 500' "500, хотя messages_en на месте"
    stop_app
    expect_contains "$(cat "$v/run.log")" "NoSuchMessageException" "в логе — NoSuchMessageException"
else
    fail "вариант no-base не собрался"
fi
