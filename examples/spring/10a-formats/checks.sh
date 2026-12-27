# Статья 10а «Не только JSON» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты: заголовок с именем файла строкой и без кодировки, меню без заголовка;
# без Boot — таблица без charset в produces.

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

NAME="UTF-8''%D0%9C%D0%B5%D0%BD%D1%8E%20%D0%9D%D0%B0%D0%BA%D0%BE%D0%B2%D0%B0%D0%BB%D1%8C%D0%BD%D0%B8.txt"
DISPOSITION="Content-Disposition: inline; filename=\"____ __________.txt\"; filename*=$NAME"

section "Четыре новых класса"
for f in TakingsLine Takings TakingsController MenuPrintController; do expect_file "$C/$f.java"; done

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Выручка: application/json — объекты, 348 байт; text/csv — таблица, 198 байт"
out=$(curl -si -H "Accept: application/json" "$BASE/takings")
expect_regex "$out" '^HTTP/1\.1 200' "JSON — 200"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "Content-Length: 348" "Content-Length: 348"
expect_contains "$out" '[{"name":"латте","qty":4,"sum":1000},{"name":"капучино","qty":4,"sum":880},{"name":"эспрессо"' "первые строки — как в статье"
out=$(curl -si -H "Accept: text/csv" "$BASE/takings")
expect_regex "$out" '^HTTP/1\.1 200' "CSV — 200"
expect_contains "$out" "Content-Type: text/csv;charset=UTF-8" "text/csv;charset=UTF-8"
expect_contains "$out" "Content-Length: 198" "Content-Length: 198"
table=$(curl -s -H "Accept: text/csv" "$BASE/takings")
if [ "$table" = "позиция;штук;сумма
латте;4;1000
капучино;4;880
эспрессо;3;450
американо;1;170
раф;1;290
какао;1;200
круассан;3;540
чизкейк;3;960" ]; then pass "таблица — слово в слово"; else fail "таблица не та"; fi
show "$table"

section "application/pdf — 406, в заголовке Accept — какие виды есть, тела нет"
out=$(curl -si -H "Accept: application/pdf" "$BASE/takings")
expect_regex "$out" '^HTTP/1\.1 406' "406"
offered=$(grep -i '^Accept:' <<<"$out")   # порядок в перечне Spring не обещает
expect_contains "$offered" "text/csv;charset=UTF-8" "в заголовке Accept — text/csv;charset=UTF-8"
expect_contains "$offered" "application/json" "и application/json"
expect_contains "$out" "Content-Length: 0" "Content-Length: 0"

section "Меню на печать: inline, два имени файла, 344 байта"
out=$(curl -si "$BASE/menu/print")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "$DISPOSITION" "Content-Disposition — как в статье"
expect_contains "$out" "Content-Type: text/plain;charset=UTF-8" "text/plain;charset=UTF-8"
expect_contains "$out" "Content-Length: 344" "Content-Length: 344"
expect_contains "$out" "латте       250 ₽" "строка латте"
expect_contains "$out" "капучино    220 ₽" "строка капучино"
show "$out"

section "HEAD — те же заголовки, тела нет; OPTIONS — Allow"
out=$(curl -sI "$BASE/menu/print")
expect_regex "$out" '^HTTP/1\.1 200' "HEAD — 200"
expect_contains "$out" "$DISPOSITION" "то же имя файла"
expect_contains "$out" "Content-Length: 344" "тот же размер"
expect_not_contains "$out" "латте" "тела нет"
out=$(curl -si -X OPTIONS "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 200' "OPTIONS — 200"
allow=$(grep -i '^Allow:' <<<"$out")
for m in GET HEAD PUT DELETE OPTIONS; do expect_contains "$allow" "$m" "Allow: $m"; done
show "$allow"
stop_app
expect_not_contains "$(cat target/run.log)" "ERROR" "в логе ни одной строки ERROR"

section "⚠️ Заголовок строкой и имя без кодировки — Content-Disposition до клиента не доходит"
v=$(make_variant raw-header)
perl -0pi -e 's/\.headers\(headers -> headers\.setContentDisposition\(file\)\)/.header("Content-Disposition", "attachment; filename=\\"Меню.txt\\"")/' \
    "$v/$C/MenuPrintController.java"
if grep -q 'attachment; filename=' "$v/$C/MenuPrintController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/menu/print")
    expect_regex "$out" '^HTTP/1\.1 200' "строкой — 200"
    expect_contains "$out" "латте       250 ₽" "тело на месте"
    expect_not_contains "$out" "Content-Disposition" "а заголовка нет"
    stop_app
else
    fail "вариант raw-header не собрался"
fi
v=$(make_variant no-charset)
perl -0pi -e 's/\.filename\("Меню Наковальни\.txt", StandardCharsets\.UTF_8\)/.filename("Меню.txt")/' "$v/$C/MenuPrintController.java"
if grep -q 'filename("Меню.txt")' "$v/$C/MenuPrintController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/menu/print")
    expect_regex "$out" '^HTTP/1\.1 200' "filename без кодировки — 200"
    expect_not_contains "$out" "Content-Disposition" "и тоже без заголовка"
    stop_app
else
    fail "вариант no-charset не собрался"
fi

section "⚠️ Без Spring Boot: text/csv без charset — ISO-8859-1 и вопросы вместо букв; с charset — буквы целы"
v=$(make_variant bare)
mkdir -p "$v/src/test/java/example/nakovalnya"
cat >"$v/src/test/java/example/nakovalnya/BareCsvTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.nio.charset.StandardCharsets;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

class BareCsvTest {

    @RestController
    static class NoCharset {
        @GetMapping(path = "/bare", produces = "text/csv")
        public String bare() {
            return "латте";
        }
    }

    @Test
    void withoutBoot() throws Exception {
        TakingsController takings = new TakingsController(new Takings(new Menu(), new Counter()));
        MockMvc mvc = MockMvcBuilders.standaloneSetup(new NoCharset(), takings).build();
        MockHttpServletResponse bare = mvc.perform(get("/bare").header("Accept", "text/csv")).andReturn().getResponse();
        assertThat(bare.getContentType()).isEqualTo("text/csv;charset=ISO-8859-1");
        assertThat(new String(bare.getContentAsByteArray(), StandardCharsets.UTF_8)).isEqualTo("?????");
        MockHttpServletResponse table = mvc.perform(get("/takings").header("Accept", "text/csv")).andReturn().getResponse();
        assertThat(new String(table.getContentAsByteArray(), StandardCharsets.UTF_8)).contains("латте;4;1000");
    }
}
JAVA
out=$(cd "$v" && mvn -B -ntp test -Dtest=BareCsvTest -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
expect_contains "$out" "Tests run: 1, Failures: 0, Errors: 0, Skipped: 0" "без Boot: ????? без charset, буквы — с ним"
