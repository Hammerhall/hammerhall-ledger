# Статья 14 «Тест, который ловит поломку» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# В каждый вариант кладётся одна поломка из таблицы статьи и рядом с новыми тестами — прежний, слабый (WeakMilkTest).
# Проверяется, кто покраснел. Последний вариант — безобидная правка: краснеть не должен никто.

C=src/main/java/example/nakovalnya
T=src/test/java/example/nakovalnya

weak_test() {   # weak_test <папка> — прежний тест статьи
    cat >"$1/$T/WeakMilkTest.java" <<'EOF'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;

@WebMvcTest(MilkController.class)
class WeakMilkTest {

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private MilkSupplier supplier;

    @Test
    void milkIsOrdered() {
        when(supplier.request("oat", 2)).thenReturn(new MilkTicket("M-318", "07:30"));

        assertThat(mvc.post().uri("/milk/requests")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"code": "oat", "boxes": 2}"""))
                .hasStatusOk();
    }
}
EOF
}

run_tests() {   # run_tests <папка> — вывод Maven в LOG, прежний тест обязан остаться зелёным
    weak_test "$1"
    LOG=$(cd "$1" && mvn -B -ntp test -Dtest='MilkControllerTest,WeakMilkTest' 2>&1)
    expect_regex "$LOG" 'Tests run: 1, Failures: 0, Errors: 0.* in example.nakovalnya.WeakMilkTest' "прежний тест зелёный"
    REPORT=$(cat "$1/target/surefire-reports/TEST-example.nakovalnya.MilkControllerTest.xml")
}

red() {     # red <метод> — среди упавших есть этот метод
    expect_regex "$LOG" "ERROR\\].*MilkControllerTest\\.$1:" "покраснел $1"
}

section "Без поломок — всё зелёное"
expect_file "$T/MilkControllerTest.java"
v=$(make_variant clean)
run_tests "$v"
expect_contains "$REPORT" 'tests="7"' "пять тестов, семь прогонов"
expect_contains "$LOG" "BUILD SUCCESS" "все зелёные"

section "Поломка 1: контроллер всегда заказывает одну коробку"
v=$(make_variant one-box)
sed -i 's/need\.code(), need\.boxes()/need.code(), 1/' "$v/$C/MilkController.java"
run_tests "$v"
red ticketComesFromSupplier
red edgeBoxesAreOrdered
show "$(grep -A12 'ERROR\] Failures' <<<"$LOG")"

section "Поломка 2: пропал @Max"
v=$(make_variant no-max)
sed -i 's/@Max(value = 20, message = "[^"]*") //' "$v/$C/MilkNeed.java"
run_tests "$v"
expect_not_contains "$(cat "$v/$C/MilkNeed.java")" "@Max" "предела нет"
red wrongBoxesNeverReachSupplier
expect_contains "$LOG" "Tests run: 8, Failures: 1, Errors: 0" "упал один прогон"

section "Поломка 3: предел 19"
v=$(make_variant max-19)
sed -i 's/@Max(value = 20,/@Max(value = 19,/' "$v/$C/MilkNeed.java"
run_tests "$v"
red edgeBoxesAreOrdered
expect_contains "$LOG" "Tests run: 8, Failures: 1, Errors: 0" "упал один прогон"

section "Поломка 4: сначала заявка, потом проверка"
v=$(make_variant late-check)
python3 - "$v/$C/MilkController.java" <<'EOF'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
old = """    public MilkTicket request(@Valid @RequestBody MilkNeed need) {
        return supplier.request(need.code(), need.boxes());
    }"""
new = """    public MilkTicket request(@RequestBody MilkNeed need) {
        MilkTicket ticket = supplier.request(need.code(), need.boxes());
        if (need.code().isBlank() || need.boxes() < 1 || need.boxes() > 20) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.BAD_REQUEST);
        }
        return ticket;
    }"""
assert old in text
open(path, "w", encoding="utf-8").write(text.replace(old, new))
EOF
run_tests "$v"
red wrongBoxesNeverReachSupplier
red milkMustBeChosen
expect_contains "$LOG" "No interactions wanted here" "Mockito: вызова не ждали"
show "$(grep -A10 'ERROR\] Failures' <<<"$LOG")"

section "Поломка 5: пропал обработчик SupplierFailure"
v=$(make_variant no-handler)
sed -i '/@ExceptionHandler(SupplierFailure\.class)/d' "$v/$C/CafeErrors.java"
run_tests "$v"
red refusalReachesBarista

section "Безобидная правка: другой title и новое поле — все зелёные"
v=$(make_variant harmless)
sed -i 's/problem\.setTitle("С поставщиком не вышло");/problem.setTitle("Молока не будет"); problem.setProperty("phone", "555-01-81");/' \
    "$v/$C/CafeErrors.java"
expect_contains "$(cat "$v/$C/CafeErrors.java")" 'setProperty("phone"' "правка на месте"
run_tests "$v"
expect_contains "$LOG" "BUILD SUCCESS" "новые тесты зелёные"

section "⚠️ Как в кузнице, без библиотеки сверки JSON: целиком не сверить, поле — можно"
v=$(make_variant no-jsonassert)
python3 - "$v/pom.xml" <<'EOF'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
old = "<artifactId>spring-boot-starter-webmvc-test</artifactId>"
assert text.count(old) == 1
new = old + "<exclusions><exclusion><groupId>org.skyscreamer</groupId><artifactId>jsonassert</artifactId></exclusion></exclusions>"
open(path, "w", encoding="utf-8").write(text.replace(old, new))
EOF
cat >"$v/$T/LenientTest.java" <<'EOF'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;

@WebMvcTest(MilkController.class)
class LenientTest {

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private MilkSupplier supplier;

    @Test
    void lenient() {
        when(supplier.request("oat", 2)).thenReturn(new MilkTicket("M-318", "07:30"));
        assertThat(mvc.post().uri("/milk/requests").contentType(MediaType.APPLICATION_JSON).content("""
                {"code": "oat", "boxes": 2}"""))
                .bodyJson().isLenientlyEqualTo("""
                        {"number": "M-318"}""");
    }
}
EOF
LOG=$(cd "$v" && mvn -B -ntp test -Dtest='MilkControllerTest,LenientTest' 2>&1)
expect_contains "$LOG" "No JSON assertion library found" "сообщение — как в статье"
red ticketComesFromSupplier
expect_regex "$LOG" 'ERROR\].*LenientTest\.lenient:' "isLenientlyEqualTo — тоже (статья 6)"
expect_contains "$LOG" "Tests run: 8, Failures: 0, Errors: 2" "остальные, с extractingPath, зелёные"
show "$(grep -A6 'ERROR\] Errors' <<<"$LOG")"
