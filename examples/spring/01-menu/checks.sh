# Статья 1 «Меню по адресу» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты без @Service над Menu и без @RestController над MenuController;
# 💡 о кодировке без Boot — опыт на голом Spring MVC (MockMvcBuilders.standaloneSetup).

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
WIFI="Сеть Nakovalnya-Guest, пароль: kofe2026"

start_app() {
    java -Dstdout.encoding=UTF-8 -jar "$1" --server.port="$PORT" >"$2" 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

section "Сервис стартует"
start_app "$JAR" target/run.log

section "GET /wifi — строка уходит как есть, текстом в UTF-8"
out=$(curl -si "$BASE/wifi")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Type: text/plain;charset=UTF-8" "text/plain;charset=UTF-8"
expect_contains "$out" "Content-Length: 49" "49 байт"
body=$(curl -s "$BASE/wifi")
if [ "$body" = "$WIFI" ]; then pass "тело без кавычек"; else fail "тело: $body"; fi
chars=$(printf '%s' "$body" | LC_ALL=C.UTF-8 wc -m)
if [ "$chars" -eq 39 ]; then pass "знаков 39"; else fail "знаков $chars, ждали 39"; fi
show "$out"

section "GET /menu — массив JSON, объекты с полями в порядке компонент записи"
out=$(curl -si "$BASE/menu")
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" '[{"name":"латте","price":250,"qty":1},{"name":"капучино","price":220,"qty":1},' "начало тела"

section "Тип ответа выбирает и клиент: /wifi с Accept: application/json"
out=$(curl -si -H "Accept: application/json" "$BASE/wifi")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Type: application/json" "в заголовке application/json"
expect_contains "$out" "Content-Length: 49" "49 байт"
body=$(curl -s -H "Accept: application/json" "$BASE/wifi")
if [ "$body" = "$WIFI" ]; then pass "в теле та же строка без кавычек — не JSON"; else fail "тело: $body"; fi
show "$out"
stop_app

section "Без @Service над Menu приложение не запускается"
v=$(make_variant no-service)
sed -i 's/^@Service$//' "$v/src/main/java/example/nakovalnya/Menu.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    out=$(java -Dstdout.encoding=UTF-8 -jar "$v/$JAR" --server.port="$PORT" 2>&1); code=$?
    expect_failed "$code" "запуск без @Service"
    expect_contains "$out" "APPLICATION FAILED TO START" "заголовок блока"
    expect_contains "$out" "Parameter 0 of constructor in example.nakovalnya.MenuController required a bean of type 'example.nakovalnya.Menu' that could not be found." "текст из статьи"
    show "$(grep -A 6 'APPLICATION FAILED TO START' <<<"$out")"
else
    fail "вариант no-service не собрался"
fi

section "Без @RestController адреса /menu нет: 404, а в логе тихо"
v=$(make_variant no-rest-controller)
sed -i 's/^@RestController$//' "$v/src/main/java/example/nakovalnya/MenuController.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    java -Dstdout.encoding=UTF-8 -jar "$v/$JAR" --server.port="$PORT" >"$v/run.log" 2>&1 &
    APP=$!
    for _ in $(seq 1 90); do
        grep -q "Started NakovalnyaApplication" "$v/run.log" && break
        sleep 1
    done
    if grep -q "Started NakovalnyaApplication" "$v/run.log"; then
        out=$(curl -si "$BASE/menu")
        expect_regex "$out" '^HTTP/1\.1 404' "404 на /menu"
        sleep 1
        expect_contains "$(cat "$v/run.log")" "Started NakovalnyaApplication" "приложение запустилось"
        expect_not_contains "$(cat "$v/run.log")" " WARN " "в логе нет WARN"
        expect_not_contains "$(cat "$v/run.log")" " ERROR " "в логе нет ERROR"
    else
        fail "вариант no-rest-controller не запустился"
    fi
    stop_app
else
    fail "вариант no-rest-controller не собрался"
fi

section "💡 Без Spring Boot: text/plain по умолчанию в ISO-8859-1, с Accept charset=UTF-8 — в UTF-8"
v=$(make_variant bare-mvc)
mkdir -p "$v/src/test/java/example/nakovalnya"
cat > "$v/src/test/java/example/nakovalnya/BareMvcTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.nio.charset.StandardCharsets;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

class BareMvcTest {

    private final MockMvc mvc = MockMvcBuilders.standaloneSetup(new MenuController(new Menu())).build();

    @Test
    void print() throws Exception {
        for (String accept : new String[] {"*/*", "text/plain;charset=UTF-8"}) {
            var response = mvc.perform(get("/wifi").header("Accept", accept)).andReturn().getResponse();
            System.out.println("BARE " + accept + " -> " + response.getContentType() + " | "
                    + new String(response.getContentAsByteArray(), StandardCharsets.UTF_8));
        }
    }
}
JAVA
out=$(cd "$v" && mvn -B -ntp test -Dtest=BareMvcTest -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
expect_contains "$out" "BARE */* -> text/plain;charset=ISO-8859-1 | ???? Nakovalnya-Guest, ??????: kofe2026" "без charset — ISO-8859-1, вопросы"
expect_contains "$out" "BARE text/plain;charset=UTF-8 -> text/plain;charset=UTF-8 | $WIFI" "с charset=UTF-8 — UTF-8"
show "$(grep '^BARE' <<<"$out")"
