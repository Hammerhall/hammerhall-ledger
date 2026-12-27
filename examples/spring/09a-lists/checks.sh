# Статья 9а «Длинный список» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты: параметры без правил, страница без Math.min, страница раньше отбора,
# порядок без ветки в switch.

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

section "Шесть новых файлов; правила — перед параметрами"
for f in BookRow BookPage BookSort BookQuery DayBook DayBookController; do expect_file "$C/$f.java"; done
expect_contains "$(cat $C/DayBookController.java)" '@Positive @Max(1000) int page' "@Positive @Max(1000) у page"
expect_contains "$(cat $C/DayBookController.java)" '@Positive @Max(20) int size' "@Positive @Max(20) у size"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Весь день массивом — 1064 байта"
expect_contains "$(curl -si "$BASE/orders?day=2026-12-19")" "Content-Length: 1064" "Content-Length: 1064"

section "Страницы: без параметров — первая из четырёх строк; третья — две строки; девятая — пустая, 200"
out=$(curl -si "$BASE/book")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" '{"orders":[{"number":1,"guest":"Анна","total":430},{"number":2,"guest":"Борис","total":300},{"number":3,"guest":"Вера","total":220},{"number":4,"guest":"Глеб","total":820}],"page":1,"pages":3,"found":10,"sum":4490}' \
    "первая страница"
out=$(curl -s "$BASE/book?page=3")
expect_contains "$out" '{"orders":[{"number":9,"guest":"Борис","total":660},{"number":10,"guest":"Жанна","total":200}],"page":3,"pages":3,"found":10,"sum":4490}' \
    "третья страница — как в статье"
show "$out"
out=$(curl -si "$BASE/book?page=9")
expect_regex "$out" '^HTTP/1\.1 200' "девятая — 200"
expect_contains "$out" '{"orders":[],"page":9,"pages":3,"found":10,"sum":4490}' "и пустой список"

section "Предел: size=1000, page=0 и страница за тысячу — 400 от Boot"
out=$(curl -si "$BASE/book?size=1000")
expect_regex "$out" '^HTTP/1\.1 400' "size=1000 — 400"
expect_contains "$out" '"status":400,"error":"Bad Request","path":"/book"}' "тело Boot"
show "$out"
for q in "size=21" "size=0" "page=0" "page=1001" "page=abc"; do
    expect_regex "$(curl -si "$BASE/book?$q")" '^HTTP/1\.1 400' "$q — 400"
done
expect_regex "$(curl -si "$BASE/book?size=20")" '^HTTP/1\.1 200' "size=20 — 200: предел включительно"

section "Отбор: сумма от 500, две позиции сразу"
out=$(curl -s "$BASE/book?minTotal=500")
expect_contains "$out" '{"orders":[{"number":4,"guest":"Глеб","total":820},{"number":6,"guest":"Дина","total":650},{"number":8,"guest":"Вера","total":890},{"number":9,"guest":"Борис","total":660}],"page":1,"pages":1,"found":4,"sum":3020}' \
    "minTotal=500 — как в статье"
out=$(curl -s -G --data-urlencode "item=латте" --data-urlencode "item=чизкейк" "$BASE/book")
expect_contains "$out" '{"orders":[{"number":4,"guest":"Глеб","total":820},{"number":8,"guest":"Вера","total":890}],"page":1,"pages":1,"found":2,"sum":1710}' \
    "латте и чизкейк — заказы 4 и 8"
show "$out"

section "Порядок: BIGGEST, GUEST; чужое слово и строчные — 400; опечатка в имени параметра молчит"
expect_contains "$(curl -s "$BASE/book?sort=BIGGEST")" \
    '{"orders":[{"number":8,"guest":"Вера","total":890},{"number":4,"guest":"Глеб","total":820},{"number":9,"guest":"Борис","total":660},{"number":6,"guest":"Дина","total":650}],"page":1,"pages":3,"found":10,"sum":4490}' \
    "BIGGEST — как в статье"
expect_contains "$(curl -s "$BASE/book?sort=GUEST&size=6")" \
    '{"orders":[{"number":1,"guest":"Анна","total":430},{"number":5,"guest":"Анна","total":170},{"number":2,"guest":"Борис","total":300},{"number":9,"guest":"Борис","total":660},{"number":3,"guest":"Вера","total":220},{"number":8,' \
    "GUEST — у одного гостя заказы по номеру"
expect_regex "$(curl -si "$BASE/book?sort=price")" '^HTTP/1\.1 400' "sort=price — 400"
expect_regex "$(curl -si "$BASE/book?sort=biggest")" '^HTTP/1\.1 400' "sort=biggest — 400"
out=$(curl -si "$BASE/book?srot=BIGGEST")
expect_regex "$out" '^HTTP/1\.1 200' "srot — 200"
expect_contains "$out" '{"orders":[{"number":1,' "и обычный порядок"

section "Всё вместе: самый крупный заказ Веры"
expect_contains "$(curl -s -G --data-urlencode "guest=Вера" -d "sort=BIGGEST" -d "size=1" "$BASE/book")" \
    '{"orders":[{"number":8,"guest":"Вера","total":890}],"page":1,"pages":2,"found":2,"sum":1110}' "как в статье"
stop_app
log=$(cat target/run.log)
expect_contains "$log" "MethodArgumentTypeMismatchException: Method parameter 'sort': Failed to convert value of type 'java.lang.String' to required type 'example.nakovalnya.BookSort';" \
    "в логе — причина отказа на sort=price"
expect_not_contains "$log" "ERROR" "в логе ни одной строки ERROR"

section "Что будет, если: параметры без правил — size=1000000 отдаёт всё, page=0 — 500"
v=$(make_variant no-limits)
sed -i 's/ @Positive @Max([0-9]*)//' "$v/$C/DayBookController.java"
if ! grep -q "@Max" "$v/$C/DayBookController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -s "$BASE/book?size=1000000")" '"number":10,.*"pages":1,"found":10' "size=1000000 — все десять"
    expect_regex "$(curl -si "$BASE/book?page=0")" '^HTTP/1\.1 500' "page=0 — 500"
    stop_app
else
    fail "вариант no-limits не собрался"
fi

section "Что будет, если: без Math.min — девятая страница 500"
v=$(make_variant no-min)
sed -i -e 's/Math.min((page - 1) \* size, found.size())/(page - 1) * size/' -e 's/Math.min(from + size, found.size())/from + size/' \
    "$v/$C/DayBook.java"
if ! grep -q "Math.min" "$v/$C/DayBook.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si "$BASE/book?page=9")" '^HTTP/1\.1 500' "page=9 — 500"
    stop_app
    expect_contains "$(cat "$v/run.log")" "IndexOutOfBoundsException" "в логе — IndexOutOfBoundsException"
else
    fail "вариант no-min не собрался"
fi

section "Что будет, если: сначала отрезать, потом отбирать — заказ 8 Веры пропал, статус 200"
v=$(make_variant cut-first)
perl -0pi -e 's/for \(Order order : counter\.orders\(counter\.day\(\), null\)\)/List<Order> all = counter.orders(counter.day(), null);\n        for (Order order : all.subList(Math.min((page - 1) * size, all.size()), Math.min(page * size, all.size())))/; s/int from = [^;]*;/int from = 0;/' \
    "$v/$C/DayBook.java"
if grep -q "all.subList" "$v/$C/DayBook.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si -G --data-urlencode "guest=Вера" "$BASE/book")
    expect_regex "$out" '^HTTP/1\.1 200' "200"
    expect_contains "$out" '{"orders":[{"number":3,"guest":"Вера","total":220}],"page":1,"pages":1,"found":1,"sum":220}' \
        "один заказ из двух — как в статье"
    show "$out"
    stop_app
else
    fail "вариант cut-first не собрался"
fi

section "Что будет, если: порядок без ветки в switch — проект не соберётся"
v=$(make_variant no-branch)
sed -i 's/NUMBER, BIGGEST, GUEST/NUMBER, BIGGEST, GUEST, LATEST/' "$v/$C/BookSort.java"
out=$(cd "$v" && mvn -B -ntp compile 2>&1)
expect_contains "$out" "the switch expression does not cover all possible input values" \
    "the switch expression does not cover all possible input values"
