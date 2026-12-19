# Статья 0 «Что происходит, когда гость открывает меню» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT

section "Сборка дала один .jar"
expect_file "$JAR"

section "Сервис стартует, слушает порт и не завершается"
java -Dstdout.encoding=UTF-8 -jar "$JAR" --server.port="$PORT" >target/run.log 2>&1 &
APP=$!
if wait_http "$BASE/menu" 90 >/dev/null; then pass "ответил на GET /menu"; else fail "не дождались ответа на GET /menu"; fi
log=$(cat target/run.log)
expect_contains "$log" "Tomcat started on port $PORT (http) with context path '/'" "строка Tomcat из статьи"
expect_contains "$log" "Started NakovalnyaApplication in" "строка «Started NakovalnyaApplication»"
if kill -0 "$APP" 2>/dev/null; then pass "процесс жив: сервис ждёт запросов"; else fail "процесс завершился"; fi
show "$(grep -E 'Tomcat started|Started NakovalnyaApplication' <<<"$log")"

section "curl -i /menu: 200, application/json, массив из двенадцати позиций"
out=$(curl -si "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 200' "статус 200, без слова OK"
expect_not_contains "$out" "200 OK" "Tomcat не пишет OK"
expect_contains "$out" "Content-Type: application/json" "Content-Type"
expect_contains "$out" "Content-Length: 529" "Content-Length: 529"
body=$(curl -s "$BASE/menu")
expect_contains "$body" '[{"name":"латте","price":250,"qty":1},{"name":"капучино","price":220,"qty":1},' "начало тела"
expect_contains "$body" '{"name":"эспрессо","price":150,"qty":1},{"name":"американо","price":170,"qty":1},' "вторая строка тела"
expect_contains "$body" '{"name":"сырник","price":210,"qty":1},{"name":"эклер","price":190,"qty":1}]' "конец тела"
items=$(grep -o '"name"' <<<"$body" | wc -l)
if [ "$items" -eq 12 ]; then pass "позиций 12"; else fail "позиций $items, ждали 12"; fi
show "$out"

section "Обмен из части 1: клиент просит Accept: application/json"
out=$(curl -si -H "Accept: application/json" "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Type: application/json" "Content-Type"
expect_contains "$out" "Content-Length: 529" "Content-Length: 529"

section "curl -v: запрос — тот самый текст"
out=$(curl -sv "$BASE/menu" 2>&1 >/dev/null)
expect_contains "$out" "> GET /menu HTTP/1.1" "первая строка запроса"
expect_contains "$out" "> Host: localhost:$PORT" "Host"
expect_contains "$out" "> Accept: */*" "Accept: */* у curl"
expect_contains "$out" "> User-Agent: curl/" "User-Agent"
expect_regex "$out" '^\* ' "служебные строки со звёздочкой"
show "$(grep -E '^[<>]' <<<"$out")"

section "Адреса нет — 404; POST на /menu — 405 и Allow: GET"
out=$(curl -si "$BASE/nothing")
expect_regex "$out" '^HTTP/1\.1 404' "404 на /nothing"
expect_contains "$out" '"status":404,"error":"Not Found","path":"/nothing"}' "тело ошибки от Boot"
show "$out"
out=$(curl -si -X POST "$BASE/menu")
expect_regex "$out" '^HTTP/1\.1 405' "405 на POST /menu"
expect_contains "$out" "Allow: GET" "заголовок Allow"
expect_contains "$out" '"status":405,"error":"Method Not Allowed","path":"/menu"}' "тело ошибки от Boot"
show "$out"

section "Второй запуск, пока жив первый, — порт занят"
out=$(timeout 90 java -Dstdout.encoding=UTF-8 -jar "$JAR" --server.port="$PORT" 2>&1); code=$?
expect_failed "$code" "второй запуск"
expect_contains "$out" "Web server failed to start. Port $PORT was already in use." "строка из статьи"
show "$(grep -A 8 'APPLICATION FAILED TO START' <<<"$out")"

kill "$APP" 2>/dev/null
wait "$APP" 2>/dev/null || true
