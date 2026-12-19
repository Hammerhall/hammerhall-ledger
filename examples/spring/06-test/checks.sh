# Статья 6 «Проверь свой сервис тестом» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сам тест статьи (OrderControllerTest) уже прогнал mvn verify; здесь — его итог, вывод Maven и варианты
# «что будет, если»: срез без заглушек, без заглушки карт, @PostMapping вместо @PutMapping, контроллер
# спрашивает стойку не о том номере; факты о заглушке и о сравнении JSON — отдельным тестом в варианте.

T=src/test/java/example/nakovalnya
C=src/main/java/example/nakovalnya
JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}

run_test() {   # run_test <папка> [классы] — вывод Maven; без классов — все тесты, как ./mvnw test
    if [ -n "${2:-}" ]; then
        (cd "$1" && mvn -B -ntp test -Dtest="$2" -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
    else
        (cd "$1" && mvn -B -ntp test 2>&1)
    fi
}

section "Тестовый стартер веба — в pom.xml, scope test"
pom=$(cat pom.xml)
expect_contains "$pom" "<artifactId>spring-boot-starter-webmvc-test</artifactId>" "spring-boot-starter-webmvc-test"
expect_regex "$(grep -A1 'spring-boot-starter-webmvc-test' pom.xml)" '<scope>test</scope>' "scope test"
expect_file "$T/OrderControllerTest.java"
expect_file "$T/NakovalnyaApplicationTests.java"

section "mvn verify: OrderControllerTest — 4 теста, все зелёные; отчёты — в target/surefire-reports"
report=$(cat target/surefire-reports/example.nakovalnya.OrderControllerTest.txt 2>/dev/null)
expect_contains "$report" "Tests run: 4, Failures: 0, Errors: 0, Skipped: 0" "4 теста, 0 упавших"
expect_file target/surefire-reports/example.nakovalnya.NakovalnyaApplicationTests.txt

section "./mvnw test — итог класса и проекта, предупреждения Mockito и JDK, Tomcat не стартует"
out=$(run_test .)
expect_regex "$out" 'Tests run: 4, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: [0-9.]+ s -- in example\.nakovalnya\.OrderControllerTest' \
    "итог класса"
expect_contains "$out" "[INFO] Tests run: 5, Failures: 0, Errors: 0, Skipped: 0" "итог проекта: 5"
expect_contains "$out" "[INFO] BUILD SUCCESS" "BUILD SUCCESS"
expect_contains "$out" "Mockito is currently self-attaching" "предупреждение Mockito"
expect_contains "$out" "WARNING: A Java agent has been loaded dynamically" "предупреждение JDK"
expect_contains "$out" "Started OrderControllerTest" "срез поднялся"
expect_not_contains "$out" "Tomcat started" "Tomcat не запускался"
show "$(grep -E '^\[INFO\] (Tests run|BUILD)' <<<"$out")"

section "Живой сервис: на заказ 42 — 404 и тело ошибки Boot (в тесте тело пустое)"
java -Dstdout.encoding=UTF-8 -jar "$JAR" --server.port="$PORT" >target/run.log 2>&1 &
APP=$!
if wait_http "http://localhost:$PORT/menu" 90 >/dev/null; then
    out=$(curl -si "http://localhost:$PORT/orders/42")
    expect_regex "$out" '^HTTP/1\.1 404' "404"
    expect_contains "$out" '"status":404,"error":"Not Found","path":"/orders/42"}' "тело ошибки Boot"
else
    fail "не дождались сервиса"
fi
kill "$APP" 2>/dev/null
wait "$APP" 2>/dev/null || true

section "Что будет, если: тест-срез без заглушек — APPLICATION FAILED TO START, нужен Counter"
v=$(make_variant bare-slice)
cat >"$v/$T/OrderControllerTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import static org.assertj.core.api.Assertions.assertThat;

@WebMvcTest(OrderController.class)
class OrderControllerTest {

    @Autowired
    private MockMvcTester mvc;

    @Test
    void orderByNumber() {
        assertThat(mvc.get().uri("/orders/4")).hasStatusOk();
    }
}
JAVA
out=$(run_test "$v" OrderControllerTest)
expect_contains "$out" "APPLICATION FAILED TO START" "APPLICATION FAILED TO START"
expect_contains "$out" "Parameter 0 of constructor in example.nakovalnya.OrderController required a bean of type 'example.nakovalnya.Counter' that could not be found." \
    "Parameter 0 … Counter"
expect_contains "$out" "Tests run: 1, Failures: 0, Errors: 1" "тест упал с ошибкой, до запроса"
show "$(sed -n '/^Description:/,/^Action:/p' <<<"$out" | head -4)"

section "Что будет, если: заглушка только для стойки — без Cards контроллер не создать"
v=$(make_variant no-cards)
perl -0pi -e 's/\n    \@MockitoBean\n    private Cards cards;\n//' "$v/$T/OrderControllerTest.java"
perl -0pi -e 's/\n    \@Test\n    void mineSendsTotalInHeader\(\).*?\n    \}\n/\n/s' "$v/$T/OrderControllerTest.java"
out=$(run_test "$v" OrderControllerTest)
expect_contains "$out" "Parameter 1 of constructor in example.nakovalnya.OrderController required a bean of type 'example.nakovalnya.Cards' that could not be found." \
    "Parameter 1 … Cards"

section "Красный тест: @PostMapping вместо @PutMapping — editReplacesWholeOrder:65, ждали 200, пришёл 405"
v=$(make_variant post-not-put)
sed -i 's/    @PutMapping("\/{number}")/    @PostMapping("\/{number}")/' "$v/$C/OrderController.java"
out=$(run_test "$v" OrderControllerTest)
expect_contains "$out" "Tests run: 4, Failures: 1, Errors: 0" "упал один тест из четырёх"
expect_regex "$out" 'OrderControllerTest\.editReplacesWholeOrder:65 \[HTTP status code\]' "editReplacesWholeOrder:65 [HTTP status code]"
expect_contains "$out" "expected: 200" "expected: 200"
expect_contains "$out" " but was: 405" "but was: 405"
expect_contains "$out" "MockHttpServletResponse:" "MockMvc напечатал ответ"
expect_regex "$out" 'Status = 405' "Status = 405"
expect_contains "$out" "Error message = Method 'PUT' is not supported." "Method 'PUT' is not supported."
show "$(sed -n '/^\[ERROR\] Failures:/,/but was/p' <<<"$out")"

section "Заглушка проверяет и контроллер: спросил стойку о другом номере — тест падает"
v=$(make_variant wrong-number)
sed -i 's/return counter.replace(number, form.guest(), form.items());/return counter.replace(number + 1, form.guest(), form.items());/' \
    "$v/$C/OrderController.java"
if grep -q 'number + 1' "$v/$C/OrderController.java"; then
    out=$(run_test "$v" OrderControllerTest)
    expect_contains "$out" "Tests run: 4, Failures: 0, Errors: 1" "упал один тест: пустое тело — не JSON"
    expect_regex "$out" 'OrderControllerTest\.editReplacesWholeOrder:[0-9]+ » IllegalState' "упал editReplacesWholeOrder"
else
    fail "вариант wrong-number не собран"
fi

section "Факты: ненастроенная заглушка — пусто; isStrictlyEqualTo — без порядка полей, но без пропусков; @Import"
v=$(make_variant facts)
cat >"$v/$T/StubFactsTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.when;

@WebMvcTest(OrderController.class)
class StubFactsTest {

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private Counter counter;

    @MockitoBean
    private Cards cards;

    @Test
    void unconfiguredStubAnswersEmpty() {
        assertThat(counter.order(4)).isNull();
        assertThat(counter.day()).isNull();
        assertThat(counter.orders(LocalDate.of(2026, 12, 19), "Анна")).isEmpty();
        System.out.println("FACT empty-stub");
    }

    @Test
    void otherQuestionGetsNullAndEmptyBody() {
        when(counter.order(4)).thenReturn(new Order(4, "Глеб", List.of(new Item("латте", 250, 2))));
        assertThat(mvc.get().uri("/orders/5")).hasStatusOk().hasBodyTextEqualTo("");
        System.out.println("FACT other-question");
    }

    @Test
    void strictIgnoresOrderButNotMissingField() {
        when(counter.order(4)).thenReturn(new Order(4, "Глеб", List.of(new Item("латте", 250, 2))));
        assertThat(mvc.get().uri("/orders/4")).bodyJson().isStrictlyEqualTo("""
                {"items": [{"qty": 2, "price": 250, "name": "латте"}], "guest": "Глеб", "number": 4}
                """);
        assertThatThrownBy(() -> assertThat(mvc.get().uri("/orders/4")).bodyJson().isStrictlyEqualTo("""
                {"guest": "Глеб", "items": [{"name": "латте", "price": 250, "qty": 2}]}
                """)).isInstanceOf(AssertionError.class);
        assertThat(mvc.get().uri("/orders/4")).bodyJson().isLenientlyEqualTo("""
                {"guest": "Глеб", "items": [{"name": "латте", "price": 250, "qty": 2}]}
                """);
        System.out.println("FACT strict-lenient");
    }
}
JAVA
cat >"$v/$T/RealCounterTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import static org.assertj.core.api.Assertions.assertThat;

@WebMvcTest(OrderController.class)
@Import({Counter.class, Cards.class})
class RealCounterTest {

    @Autowired
    private MockMvcTester mvc;

    @Test
    void realCounterInSlice() {
        assertThat(mvc.get().uri("/orders/4")).hasStatusOk()
                .bodyJson().extractingPath("$.guest").isEqualTo("Глеб");
        System.out.println("FACT import");
    }
}
JAVA
out=$(run_test "$v" 'StubFactsTest,RealCounterTest')
expect_contains "$out" "FACT empty-stub" "не настроено — null и пустой список"
expect_contains "$out" "FACT other-question" "спросили не так — null, 200 и пустое тело"
expect_contains "$out" "FACT strict-lenient" "strict: порядок полей не важен, пропуск — ошибка; lenient пропуск терпит"
expect_contains "$out" "FACT import" "@Import — настоящая стойка в срезе"
expect_contains "$out" "Tests run: 4, Failures: 0, Errors: 0" "все четыре факта — зелёные"
