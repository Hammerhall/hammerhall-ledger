# Статья 4 «Заказ с телефона» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Тело заказа — файл zoya.json из «Примера целиком». «Что будет, если…» — варианты метода place:
# без статуса (200) и с @ResponseStatus(CREATED) (201 без Location); 404 без Boot и стойка
# под нагрузкой — тесты в варианте проекта.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
JSON=(-H "Content-Type: application/json")
ZOYA='{"number":11,"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}'

start_app() {
    java -Dstdout.encoding=UTF-8 -jar "$1" --server.port="$PORT" >"$2" 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

expect_file zoya.json

section "curl не из папки проекта: файла нет — Failed to open zoya.json, запрос не ушёл"
out=$(cd target && curl -i -H "Content-Type: application/json" -d "@zoya.json" "http://localhost:$PORT/orders" 2>&1)
code=$?
expect_contains "$out" "curl: Failed to open zoya.json" "Failed to open zoya.json"
expect_contains "$out" "option -d: error encountered when reading a file" "и строка про -d"
if [ "$code" -eq 26 ]; then pass "код выхода 26"; else fail "код выхода $code"; fi
show "$out"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "⚠️ Без Content-Type — 415 и Accept; оборванный JSON — 400; причины — в логе"
out=$(curl -si -d "@zoya.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 415' "415"
expect_contains "$out" "Accept: application/json, application/*+json" "заголовок Accept"
show "$out"
out=$(curl -sv -d "@zoya.json" "$BASE/orders" 2>&1)
expect_contains "$out" "> Content-Type: application/x-www-form-urlencoded" "curl -d без -H — данные формы"
expect_contains "$out" "> POST /orders HTTP/1.1" "с -d curl сам выбрал POST"
printf '{"guest":' >target/broken.json
expect_regex "$(curl -si "${JSON[@]}" -d @target/broken.json "$BASE/orders")" '^HTTP/1\.1 400' "оборванный JSON — 400"
sleep 1
log=$(cat target/run.log)
expect_contains "$log" "HttpMediaTypeNotSupportedException: Content-Type 'application/x-www-form-urlencoded;charset=UTF-8' is not supported" "415 в логе"
expect_contains "$log" "HttpMessageNotReadableException: JSON parse error" "400 в логе"
expect_contains "$(curl -s "$BASE/orders?day=2026-12-19")" '"number":10,' "заказы на месте"
expect_not_contains "$(curl -s "$BASE/orders?day=2026-12-19")" '"number":11,' "отказы заказ не завели"

section "POST /orders — 201, Location, заказ с номером 11; счёт Зои — 365.50"
out=$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 201' "201"
expect_contains "$out" "Location: /orders/11" "Location: /orders/11"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "$ZOYA" "тело как в статье"
show "$out"
body=$(curl -s "$BASE/orders/11/bill")
want='{"number":11,"guest":{"name":"Зоя","discount":15},"items":[{"name":"латте","price":250,"qty":1},'
want+='{"name":"круассан","price":180,"qty":1}],"toPay":365.50,"day":"19 декабря 2026"}'
if [ "$body" = "$want" ]; then pass "счёт как в статье"; else fail "счёт: $body"; fi
expect_contains "$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")" "Location: /orders/12" "следующий — 12"

section "DELETE /orders/4 — 204 без тела; потом 404 по правилу, в логе тихо"
out=$(curl -si -X DELETE "$BASE/orders/4")
expect_regex "$out" '^HTTP/1\.1 204' "204"
expect_not_contains "$out" "Content-Type" "тела нет"
show "$out"
out=$(curl -si "$BASE/orders/4")
expect_regex "$out" '^HTTP/1\.1 404' "GET /orders/4 — 404"
expect_contains "$out" '"status":404,"error":"Not Found","path":"/orders/4"}' "тело ошибки от Boot"
show "$out"
expect_regex "$(curl -si "$BASE/orders/4/bill")" '^HTTP/1\.1 404' "счёт — 404"
expect_regex "$(curl -si -X DELETE "$BASE/orders/42")" '^HTTP/1\.1 404' "DELETE /orders/42 — 404"
sleep 1
log=$(cat target/run.log)
expect_not_contains "$log" "NoSuchOrder" "в логе нет NoSuchOrder"
expect_not_contains "$log" " ERROR " "в логе нет ERROR"
expect_regex "$(curl -si "$BASE/menu/xyz")" '^HTTP/1\.1 500' "позиции нет в меню — пока 500"
expect_regex "$(curl -si -H "X-Card: 999" "$BASE/orders/mine")" '^HTTP/1\.1 500' "карты 999 нет — пока 500"
stop_app

section "После перезапуска номера снова с 11: заказы — в памяти"
start_app "$JAR" target/run2.log
expect_contains "$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")" "Location: /orders/11" "снова 11"
stop_app

section "Что будет, если: place без статуса — 200; cancel без @ResponseStatus — 200 и Content-Length: 0"
v=$(make_variant status-200)
perl -0pi -e 's/public ResponseEntity<Order> place\(\@RequestBody NewOrder form\) \{.*?\n    \}/public Order place(\@RequestBody NewOrder form) {\n        return counter.place(form.guest(), form.items());\n    }/s; s/(\@DeleteMapping\("\/\{number\}"\)\n)    \@ResponseStatus\(HttpStatus.NO_CONTENT\)\n/$1/' \
    "$v/src/main/java/example/nakovalnya/OrderController.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 200' "POST — 200"
    expect_contains "$out" "Content-Length: 130" "130 байт, как в статье"
    expect_not_contains "$out" "Location" "без Location"
    expect_contains "$out" "$ZOYA" "тело то же"
    out=$(curl -si -X DELETE "$BASE/orders/4")
    expect_regex "$out" '^HTTP/1\.1 200' "DELETE — 200"
    expect_contains "$out" "Content-Length: 0" "Content-Length: 0"
    stop_app
else
    fail "вариант status-200 не собрался"
fi

section "Что будет, если: @ResponseStatus(CREATED) — 201, но без Location"
v=$(make_variant status-201)
perl -0pi -e 's/public ResponseEntity<Order> place\(\@RequestBody NewOrder form\) \{.*?\n    \}/\@ResponseStatus(HttpStatus.CREATED)\n    public Order place(\@RequestBody NewOrder form) {\n        return counter.place(form.guest(), form.items());\n    }/s' \
    "$v/src/main/java/example/nakovalnya/OrderController.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 201' "201"
    expect_not_contains "$out" "Location" "без Location"
    show "$out"
    stop_app
else
    fail "вариант status-201 не собрался"
fi

section "Без Boot (как в задачах кузни) 404 от NoSuchOrder — без тела; стойка под нагрузкой — разные номера"
v=$(make_variant bare)
mkdir -p "$v/src/test/java/example/nakovalnya"
cat > "$v/src/test/java/example/nakovalnya/BareStatusTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.List;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

class BareStatusTest {

    @Test
    void print() throws Exception {
        MockMvc mvc = MockMvcBuilders.standaloneSetup(new OrderController(new Counter(), new Cards())).build();
        var response = mvc.perform(get("/orders/42")).andReturn().getResponse();
        System.out.println("BARE status=" + response.getStatus() + " body=[" + response.getContentAsString() + "]");

        Counter counter = new Counter();
        Set<Integer> numbers = ConcurrentHashMap.newKeySet();
        try (ExecutorService pool = Executors.newFixedThreadPool(8)) {
            for (int i = 0; i < 1000; i++) {
                pool.submit(() -> numbers.add(counter.place("Зоя", List.of(new Item("латте", 250, 1))).number()));
            }
            pool.shutdown();
            pool.awaitTermination(30, TimeUnit.SECONDS);
        }
        System.out.println("BARE distinct=" + numbers.size());
    }
}
JAVA
out=$(cd "$v" && mvn -B -ntp test -Dtest=BareStatusTest -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
expect_contains "$out" "BARE status=404 body=[]" "без Boot — 404 и пустое тело"
expect_contains "$out" "BARE distinct=1000" "1000 заказов из восьми потоков — 1000 разных номеров"
show "$(grep '^BARE' <<<"$out")"
