# Статья 12 «Меню на чужом сайте» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Браузера здесь нет: за него — curl с заголовками Origin и Access-Control-Request-*.
# «Что будет, если…» — варианты: правил нет, exposedHeaders нет, сайты не названы, звёздочка вместе с cookie.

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

WIDGET_PORT=${WIDGET_PORT:-9000}
TOWER="Origin: http://localhost:9000"
ALIEN="Origin: https://chuzhoj.example"
ORDER=(-H "Content-Type: application/json" -d '{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1}]}')

only_mapping() {   # only_mapping <папка варианта> <код правила> — в NeighbourSites остаётся одно правило
    python3 - "$1/$C/NeighbourSites.java" "$2" <<'PY'
import re, sys
path, rule = sys.argv[1:]
text = open(path, encoding="utf-8").read()
text = re.sub(r"(CorsRegistry registry\) \{\n).*?(\n    \})", lambda m: m.group(1) + "        " + rule + m.group(2), text, flags=re.S)
open(path, "w", encoding="utf-8").write(text)
PY
}

section "Новые файлы"
for f in "$C/NeighbourSites.java" widget/index.html preflight.txt; do expect_file "$f"; done
expect_contains "$(cat widget/index.html)" 'const answer = await fetch(cafe + "/menu");' "fetch в странице — как в статье"

section "Страницу «Башни» раздаёт jwebserver из JDK"
jwebserver -p "$WIDGET_PORT" -d "$PWD/widget" >target/widget.log 2>&1 &
WEB=$!
expect_contains "$(wait_http "http://localhost:$WIDGET_PORT/" 30)" "Кофе через дорогу — «Наковальня»" "страница открылась"
kill "$WEB"; wait "$WEB" 2>/dev/null || true

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Меню: своему сайту — разрешение, чужому — 403, без Origin — как раньше"
out=$(curl -si -H "$TOWER" "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 200' "сайту «Башни» — 200"
expect_contains "$out" "Access-Control-Allow-Origin: http://localhost:9000" "разрешение — этому сайту"
expect_contains "$out" '{"name":"латте","price":250,"qty":1}' "тело — то же меню"
show "$(head -8 <<<"$out")"
out=$(curl -si -H "$ALIEN" "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 403' "чужому — 403"
expect_contains "$out" "Invalid CORS request" "тело — Invalid CORS request"
expect_not_contains "$out" "Access-Control-Allow-Origin" "разрешения нет"
expect_regex "$(curl -si -H "Origin: http://127.0.0.1:9000" "$BASE/menu")" '^HTTP/1\.1 403' "⚠️ 127.0.0.1 — уже другой origin"
out=$(curl -si "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 200' "без Origin — 200"
expect_not_contains "$out" "Access-Control-Allow-Origin" "и без заголовков CORS"

section "Предварительный запрос о заказе"
out=$(curl -si -X OPTIONS -H "@preflight.txt" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 200' "200"
for h in "Access-Control-Allow-Origin: http://localhost:9000" "Access-Control-Allow-Methods: POST" \
         "Access-Control-Allow-Headers: content-type" "Access-Control-Expose-Headers: Location" "Access-Control-Max-Age: 1800"; do
    expect_contains "$out" "$h" "$h"
done
show "$out"
expect_regex "$(curl -si "$BASE/orders/11")" '^HTTP/1\.1 404' "заказ не заведён, номер не потрачен"

section "Заказ со страницы и то, что закрыто"
out=$(curl -si -H "$TOWER" "${ORDER[@]}" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 201' "заказ — 201"
expect_contains "$out" "Location: /orders/11" "номер — 11"
expect_contains "$out" "Access-Control-Expose-Headers: Location" "Location показан странице"
out=$(curl -si -H "$TOWER" "$BASE/orders?day=2026-12-19")
expect_regex "$out" '^HTTP/1\.1 403' "заказы дня «Башне» — 403"
expect_contains "$out" "Invalid CORS request" "тело — Invalid CORS request"
out=$(curl -si -H "$TOWER" "$BASE/book")
expect_regex "$out" '^HTTP/1\.1 200' "⚠️ /book без правила — 200"
expect_not_contains "$out" "Access-Control-Allow-Origin" "но разрешения в ответе нет"
stop_app

section "Что будет, если: правил нет — ответы без разрешения"
v=$(make_variant no-rules)
only_mapping "$v" ""
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si -H "$TOWER" "$BASE/menu")
    expect_regex "$out" '^HTTP/1\.1 200' "меню — 200, сервис его отдал"
    expect_not_contains "$out" "Access-Control-Allow-Origin" "разрешения нет — браузер страницу не пустит"
    expect_not_contains "$(curl -si -X OPTIONS -H "@preflight.txt" "$BASE/orders")" "Access-Control-Allow" "и на вопрос о заказе — без разрешения"
    stop_app
else
    fail "вариант no-rules не собрался"
fi

section "Что будет, если: без exposedHeaders"
v=$(make_variant no-expose)
only_mapping "$v" 'registry.addMapping("/orders").allowedOrigins(TOWER).allowedMethods("POST").allowedHeaders("Content-Type");'
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si -H "$TOWER" "${ORDER[@]}" "$BASE/orders")
    expect_contains "$out" "Location: /orders/11" "Location в ответе есть"
    expect_not_contains "$out" "Access-Control-Expose-Headers" "а странице о нём не сказано"
    stop_app
else
    fail "вариант no-expose не собрался"
fi

section "⚠️ Сайты не названы — открыто всем"
v=$(make_variant open)
only_mapping "$v" 'registry.addMapping("/**");'
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_contains "$(curl -si -H "$ALIEN" "$BASE/menu")" "Access-Control-Allow-Origin: *" "чужому сайту — звёздочка"
    stop_app
else
    fail "вариант open не собрался"
fi

section "Звёздочка вместе с cookie — 500 на адресах этого правила"
v=$(make_variant star)
only_mapping "$v" 'registry.addMapping("/menu/**").allowedOrigins("*").allowCredentials(true);'
if build_variant "$v"; then
    java -Dstdout.encoding=UTF-8 -jar "$v/$JAR" --server.port="$PORT" >"$v/run.log" 2>&1 &
    APP=$!
    for ((i = 0; i < 90; i++)); do
        code=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/menu") && break
        sleep 1
    done
    expect_contains "$code" "500" "/menu и без Origin — 500"
    expect_contains "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/wifi")" "200" "адрес без правила отвечает как раньше"
    stop_app
    expect_contains "$(cat "$v/run.log")" 'When allowCredentials is true, allowedOrigins cannot contain the special value "*"' "причина — в логе"
else
    fail "вариант star не собрался"
fi
