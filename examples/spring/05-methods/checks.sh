# Статья 5 «Один заказ — разные действия» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Тела запросов — zoya.json, vera.json и items.json из «Примера целиком». «Что будет, если…» —
# варианты: prices() остался в контроллере, метод @Bean с именем menu.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
JSON=(-H "Content-Type: application/json")
VERA3='{"number":3,"guest":"Вера","items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}'
NOBODY3='{"number":3,"guest":null,"items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}'
PRICES='{"латте":250,"капучино":220,"эспрессо":150,"американо":170,"раф":290,"какао":200,"матча":280,"чай":120,'
PRICES+='"круассан":180,"чизкейк":320,"сырник":210,"эклер":190}'

start_app() {
    java -Dstdout.encoding=UTF-8 -jar "$1" --server.port="$PORT" >"$2" 2>&1 &
    APP=$!
    if wait_http "$BASE/menu" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

count_orders() {
    curl -s "$BASE/orders?day=2026-12-19" | grep -o '"number":' | wc -l | tr -d ' '
}

expect_file zoya.json
expect_file vera.json
expect_file items.json

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Один адрес — три метода: POST /orders/3 — 405, в Allow — GET, PUT и DELETE в любом порядке"
out=$(curl -si -X POST "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 405' "405"
allow=$(grep -i '^Allow:' <<<"$out" | tr -d '\r')
for m in GET PUT DELETE; do
    expect_regex "$allow" "\\b$m\\b" "в Allow есть $m"
done
expect_not_contains "$allow" "POST" "POST в Allow нет"
show "$(head -2 <<<"$out")"

section "PUT /orders/42 — номера нет: 404, заказов не прибавилось"
expect_regex "$(curl -si -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/42")" '^HTTP/1\.1 404' "404"
if [ "$(count_orders)" = 10 ]; then pass "заказов за день — 10"; else fail "заказов за день — $(count_orders)"; fi

section "PUT /orders/3 с vera.json — 200, 125 байт, заказ Веры заменён; счёт — 396.00"
out=$(curl -sv -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3" 2>&1)
expect_contains "$out" "> PUT /orders/3 HTTP/1.1" "с -X PUT curl шлёт PUT, хотя есть -d"
out=$(curl -si -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "Content-Length: 125" "Content-Length: 125"
expect_contains "$out" "$VERA3" "тело как в статье"
show "$out"
body=$(curl -s "$BASE/orders/3")
if [ "$body" = "$VERA3" ]; then pass "GET /orders/3 — новый заказ"; else fail "GET /orders/3: $body"; fi
expect_contains "$(curl -s "$BASE/orders/3/bill")" '"guest":{"name":"Вера","discount":10}' "счёт — Вера со скидкой 10 %"
expect_contains "$(curl -s "$BASE/orders/3/bill")" '"toPay":396.00' "toPay 396.00"
expect_contains "$(curl -s "$BASE/orders?day=2026-12-19")" '{"number":3,"guest":"Вера"' "заказ 3 — третий в списке дня"

section "PUT дважды — тот же ответ и тот же заказ, заказов по-прежнему 10"
out=$(curl -si -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Length: 125" "Content-Length: 125"
expect_contains "$out" "$VERA3" "тот же заказ"
if [ "$(count_orders)" = 10 ]; then pass "заказов за день — 10"; else fail "заказов за день — $(count_orders)"; fi

section "PUT без гостя (items.json) — 200, guest null; счёт — 440.00 без скидки"
out=$(curl -si -X PUT "${JSON[@]}" -d "@items.json" "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "$NOBODY3" "guest: null, позиции те же"
show "$out"
bill=$(curl -s "$BASE/orders/3/bill")
expect_contains "$bill" '"toPay":440.00' "toPay 440.00"
expect_contains "$bill" '"guest":{"name":null,"discount":0}' "скидки нет"
curl -s -o /dev/null -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3"

section "POST дважды — два заказа: Location /orders/11 и /orders/12"
expect_contains "$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")" "Location: /orders/11" "первый — 11"
expect_contains "$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")" "Location: /orders/12" "второй — 12"
if [ "$(count_orders)" = 12 ]; then pass "заказов за день — 12"; else fail "заказов за день — $(count_orders)"; fi

section "Цены и пароль — маршрутами: те же тела и заголовки"
out=$(curl -si "$BASE/menu/prices")
expect_regex "$out" '^HTTP/1\.1 200' "цены — 200"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "Content-Length: 229" "Content-Length: 229"
expect_contains "$out" "$PRICES" "словарь цен в порядке меню"
show "$out"
out=$(curl -si "$BASE/wifi")
expect_regex "$out" '^HTTP/1\.1 200' "пароль — 200"
expect_contains "$out" "Content-Type: text/plain;charset=UTF-8" "text/plain;charset=UTF-8"
expect_contains "$out" "Content-Length: 49" "Content-Length: 49"
expect_contains "$out" "Сеть Nakovalnya-Guest, пароль: kofe2026" "пароль"
show "$out"
expect_contains "$(curl -s "$BASE/menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5")" '{"name":"латте","price":250,"qty":1}' \
    "/menu/латте — по-прежнему контроллер"
expect_contains "$(curl -s "$BASE/menu?max=150")" '[{"name":"эспрессо","price":150,"qty":1},{"name":"чай"' \
    "?max= — по-прежнему контроллер"
stop_app

section "Что будет, если: prices() остался в MenuController — отвечает маршрут, в логе тихо"
v=$(make_variant twin)
perl -0pi -e 's/(\n    \@GetMapping\("\/menu\/\{name\}"\))/\n    \@GetMapping("\/menu\/prices")\n    public java.util.Map<String, Integer> prices() {\n        return java.util.Map.of("контроллер", 1);\n    }\n$1/' \
    "$v/src/main/java/example/nakovalnya/MenuController.java"
if grep -q '"контроллер"' "$v/src/main/java/example/nakovalnya/MenuController.java" \
        && (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -s "$BASE/menu/prices")
    if [ "$out" = "$PRICES" ]; then pass "ответил маршрут"; else fail "ответил не маршрут: $out"; fi
    stop_app
    expect_not_contains "$(cat "$v/run.log")" "WARN" "в логе ни одного WARN"
else
    fail "вариант twin не собрался"
fi

section "⚠️ Метод @Bean с именем menu — приложение не стартует"
v=$(make_variant bean-name)
sed -i 's/RouterFunction<ServerResponse> routes()/RouterFunction<ServerResponse> menu()/' \
    "$v/src/main/java/example/nakovalnya/MenuRoutes.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    out=$(cd "$v" && timeout 90 java -Dstdout.encoding=UTF-8 -jar "$JAR" --server.port="$PORT" 2>&1)
    expect_contains "$out" "APPLICATION FAILED TO START" "APPLICATION FAILED TO START"
    expect_contains "$out" "The bean 'menu', defined in class path resource [example/nakovalnya/MenuRoutes.class], could not be registered. A bean with that name has already been defined in" \
        "бин menu уже есть"
    expect_regex "$out" "Menu\.class\] and overriding is disabled\." "…Menu.class and overriding is disabled."
    show "$(sed -n '/^Description:/,/^Action:/p' <<<"$out")"
else
    fail "вариант bean-name не собрался"
fi
