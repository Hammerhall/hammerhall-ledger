# Статья 3 «Что говорит адрес» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Короткая дата зависит от языка: Accept-Language и JVM с -Duser.language=ru.
# «Что будет, если…» — вариант: необязательный max объявлен int, а заголовок X-Guest с русским именем
# читает метод-проба (кодировку заголовка решает Tomcat, поэтому — на живом сервисе, не в MockMvc).

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
ANNA='[{"number":1,"guest":"Анна","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,'
ANNA+='"qty":1}]},{"number":5,"guest":"Анна","items":[{"name":"американо","price":170,"qty":1}]}]'

start_app() { # jar, лог, опции JVM
    local jar=$1 log=$2
    shift 2
    java -Dstdout.encoding=UTF-8 "$@" -jar "$jar" --server.port="$PORT" >"$log" 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Переменная пути: /menu/латте — позиция; curl сам кодирует русские буквы в пути"
out=$(curl -si "$BASE/menu/латте")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Length: 41" "41 байт"
expect_contains "$out" '{"name":"латте","price":250,"qty":1}' "тело как в статье"
out=$(curl -sv "$BASE/menu/латте" 2>&1 >/dev/null)
expect_contains "$out" "> GET /menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5 HTTP/1.1" "curl закодировал путь"
show "$(grep '^> GET' <<<"$out")"
body=$(curl -s "$BASE/menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5")
if [ "$body" = '{"name":"латте","price":250,"qty":1}' ]; then pass "запасной путь: название кодами — та же позиция"; else fail "тело: $body"; fi

section "Текст в число: /orders/01 — заказ 1, /orders/abc — 400 и причина в логе, /orders/11 — 500"
expect_contains "$(curl -s "$BASE/orders/01")" '{"number":1,"guest":"Анна"' "01 — заказ 1"
out=$(curl -si "$BASE/orders/abc")
expect_regex "$out" '^HTTP/1\.1 400' "400 на abc"
expect_contains "$out" '"status":400,"error":"Bad Request","path":"/orders/abc"}' "тело ошибки от Boot"
sleep 1
expect_contains "$(cat target/run.log)" "MethodArgumentTypeMismatchException: Method parameter 'number': Failed to convert value of type 'java.lang.String' to required type 'int'; For input string: \"abc\"" "строка лога из статьи"
show "$out"
out=$(curl -si "$BASE/orders/11")
expect_regex "$out" '^HTTP/1\.1 500' "500 на заказ 11"

section "Точный адрес важнее переменной: /menu/prices — цены; две переменные — позиция в заказе"
expect_contains "$(curl -s "$BASE/menu/prices")" '{"латте":250,"капучино":220,' "цены, а не позиция"
body=$(curl -s "$BASE/orders/4/items/латте")
if [ "$body" = '{"name":"латте","price":250,"qty":2}' ]; then pass "латте в заказе 4 — две"; else fail "тело: $body"; fi

section "Обязательный day: за 18-е — [], без day — 400 и строка лога, 2026-12-32 — 400"
out=$(curl -si "$BASE/orders?day=2026-12-18")
expect_regex "$out" '^HTTP/1\.1 200' "200"
if [ "$(curl -s "$BASE/orders?day=2026-12-18")" = "[]" ]; then pass "пустой массив"; else fail "не пустой массив"; fi
expect_regex "$(curl -si "$BASE/orders")" '^HTTP/1\.1 400' "без day — 400"
sleep 1
expect_contains "$(cat target/run.log)" "MissingServletRequestParameterException: Required request parameter 'day' for method parameter type LocalDate is not present" "строка лога из статьи"
expect_regex "$(curl -si "$BASE/orders?day=2026-12-32")" '^HTTP/1\.1 400' "2026-12-32 — 400"
sleep 1
expect_contains "$(cat target/run.log)" "to type [@org.springframework.web.bind.annotation.RequestParam java.time.LocalDate] for value [2026-12-32]" "в логе — дата, которой нет"
items=$(curl -s "$BASE/orders?day=2026-12-19" | grep -o '"number"' | wc -l)
if [ "$items" -eq 10 ]; then pass "без guest — все 10 заказов"; else fail "заказов $items"; fi

section "Короткая дата — на языке браузера (Accept-Language): русский — 19.12.2026, английский — 12/19/26"
ru=(-H "Accept-Language: ru-RU")
en=(-H "Accept-Language: en-US")
items=$(curl -s "${ru[@]}" "$BASE/orders?day=19.12.2026" | grep -o '"number"' | wc -l)
if [ "$items" -eq 10 ]; then pass "ru-RU: 19.12.2026 — 200, заказы за 19 декабря"; else fail "ru-RU: заказов $items"; fi
expect_regex "$(curl -si "${en[@]}" "$BASE/orders?day=19.12.2026")" '^HTTP/1\.1 400' "en-US: 19.12.2026 — 400"
items=$(curl -s "${en[@]}" "$BASE/orders?day=12/19/26" | grep -o '"number"' | wc -l)
if [ "$items" -eq 10 ]; then pass "en-US: 12/19/26 — 200, заказы за 19 декабря"; else fail "en-US: заказов $items"; fi
expect_regex "$(curl -si "${ru[@]}" "$BASE/orders?day=2026-12-32")" '^HTTP/1\.1 400' "ru-RU: 2026-12-32 — 400"
expect_regex "$(curl -si "${en[@]}" "$BASE/orders?day=2026-12-32")" '^HTTP/1\.1 400' "en-US: 2026-12-32 — 400"

section "Необязательный guest: -G --data-urlencode — заказы Анны; русские буквы в параметре без кодов — 400 от Tomcat"
body=$(curl -s -G --data-urlencode "day=2026-12-19" --data-urlencode "guest=Анна" "$BASE/orders")
if [ "$body" = "$ANNA" ]; then pass "заказы Анны, как в статье"; else fail "тело: $body"; fi
show "$body"
out=$(curl -si "$BASE/orders?day=2026-12-19&guest=Анна")
expect_regex "$out" '^HTTP/1\.1 400' "400"
expect_contains "$out" "Content-Type: text/html" "страница HTML"
expect_contains "$out" "HTTP Status 400 – Bad Request" "ответил Tomcat"
sleep 1
expect_contains "$(cat target/run.log)" "Invalid character found in the request target" "Spring запрос не получил: отказал Tomcat"
body=$(curl -s "$BASE/orders?day=2026-12-19&guest=%d0%90%d0%bd%d0%bd%d0%b0")
if [ "$body" = "$ANNA" ]; then pass "запасной путь: имя кодами в адресе — заказы Анны"; else fail "тело: $body"; fi

section "Необязательное число max и умолчание qty"
body=$(curl -s "$BASE/menu?max=200")
want='[{"name":"эспрессо","price":150,"qty":1},{"name":"американо","price":170,"qty":1},{"name":"какао","price":200,"qty":1},'
want+='{"name":"чай","price":120,"qty":1},{"name":"круассан","price":180,"qty":1},{"name":"эклер","price":190,"qty":1}]'
if [ "$body" = "$want" ]; then pass "до 200 ₽ — как в статье"; else fail "тело: $body"; fi
items=$(curl -s "$BASE/menu" | grep -o '"name"' | wc -l)
if [ "$items" -eq 12 ]; then pass "без max — всё меню"; else fail "позиций $items"; fi
expect_regex "$(curl -si "$BASE/menu?max=abc")" '^HTTP/1\.1 400' "max=abc — 400"
expect_contains "$(curl -s "$BASE/menu/латте?qty=2")" '{"name":"латте","price":250,"qty":2}' "qty=2"
expect_contains "$(curl -s "$BASE/menu/латте?qty=")" '"qty":1}' "qty= без значения — умолчание 1"
expect_regex "$(curl -si "$BASE/menu/латте?qty=abc")" '^HTTP/1\.1 400' "qty=abc — 400"

section "Заголовок запроса X-Card и свой заголовок ответа X-Total"
out=$(curl -si -H "X-Card: 101" "$BASE/orders/mine")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "X-Total: 600" "X-Total: 600"
body=$(curl -s -H "X-Card: 101" "$BASE/orders/mine")
if [ "$body" = "$ANNA" ]; then pass "заказы Анны"; else fail "тело: $body"; fi
expect_regex "$(curl -si "$BASE/orders/mine")" '^HTTP/1\.1 400' "без заголовка — 400"
expect_regex "$(curl -si -H "X-Card: abc" "$BASE/orders/mine")" '^HTTP/1\.1 400' "X-Card: abc — 400"
body=$(curl -s -H "X-Card: 102" "$BASE/orders/mine")
expect_contains "$body" '{"number":2,"guest":"Борис"' "🔴 чужой номер карты — чужие заказы (Бориса)"
expect_contains "$body" '{"number":9,"guest":"Борис"' "и второй заказ Бориса"
show "$out"
stop_app

section "Короткая дата — на языке машины: JVM на русском, curl без Accept-Language"
start_app "$JAR" target/run-ru.log -Duser.language=ru -Duser.country=RU
items=$(curl -s "$BASE/orders?day=19.12.2026" | grep -o '"number"' | wc -l)
if [ "$items" -eq 10 ]; then pass "русская машина: 19.12.2026 — 200, заказы за 19 декабря"; else fail "заказов $items"; fi
expect_regex "$(curl -si "$BASE/orders?day=2026-12-32")" '^HTTP/1\.1 400' "русская машина: 2026-12-32 — 400"
expect_regex "$(curl -si "$BASE/orders?day=12/19/26")" '^HTTP/1\.1 400' "русская машина: 12/19/26 — 400"
expect_regex "$(curl -si -H "Accept-Language: en-US" "$BASE/orders?day=19.12.2026")" '^HTTP/1\.1 400' \
    "русская машина, браузер на английском: 19.12.2026 — 400, язык браузера важнее"
stop_app

section "Что будет, если: max объявлен int — 500; X-Guest с русским именем — мусор в методе"
v=$(make_variant probes)
sed -i -e 's/required = false) Integer max/required = false) int max/' -e 's/if (max == null) {/if (false) {/' \
    "$v/src/main/java/example/nakovalnya/MenuController.java"
cat > "$v/src/main/java/example/nakovalnya/GuestProbe.java" <<'JAVA'
package example.nakovalnya;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class GuestProbe {

    @GetMapping("/probe/guest")
    public String guest(@RequestHeader("X-Guest") String guest) {
        return "[" + guest + "] len=" + guest.length() + " eq=" + guest.equals("Анна");
    }
}
JAVA
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si "$BASE/menu")" '^HTTP/1\.1 500' "int max без max — 500"
    sleep 1
    expect_contains "$(cat "$v/run.log")" "Optional int parameter 'max' is present but cannot be translated into a null value due to being declared as a primitive type" "строка из статьи"
    body=$(curl -s -H "X-Guest: Анна" "$BASE/probe/guest")
    # «А» — это байты D0 90, и второй из них Tomcat превратил в невидимый знак U+0090; без невидимых — ÐÐ½Ð½Ð°
    visible=$(LC_ALL=C sed 's/\xc2[\x80-\x9f]//g' <<<"$body")
    expect_contains "$visible" "[ÐÐ½Ð½Ð°]" "в методе — ÐÐ½Ð½Ð°"
    expect_contains "$body" "len=8 eq=false" "восемь знаков, не «Анна»"
    show "$body"
    stop_app
else
    fail "вариант probes не собрался"
fi
