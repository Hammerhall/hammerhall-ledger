# Статья 7 «Плохой заказ — внятный отказ» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# Тела запросов — файлы JSON из «Примера целиком». «Что будет, если…» — варианты: песочница до статьи
# (без @Valid и @Positive), без обработчика badOrder, javax вместо jakarta, гость объектом (с @Valid, без неё,
# с int вместо Integer), @Validated над MenuController — в Boot (и на русской JVM) и без Boot.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
JSON=(-H "Content-Type: application/json")
C=src/main/java/example/nakovalnya
LATTE_PATH=/menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5
BOTH='{"guest":["назовите гостя"],"items":["в заказе нет ни одной позиции"]}'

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

section "Стартер проверки — в pom.xml; файлы тел — рядом с pom.xml"
expect_contains "$(cat pom.xml)" "<artifactId>spring-boot-starter-validation</artifactId>" "spring-boot-starter-validation"
for f in zoya.json vera.json items.json ira.json blank.json noqty.json; do expect_file "$f"; done
expect_contains "$(cat $C/NewOrder.java)" '@NotBlank(message = "назовите гостя")' "@NotBlank у гостя"
expect_contains "$(cat $C/OrderController.java)" "place(@Valid @RequestBody NewOrder form)" "@Valid у place"
expect_contains "$(cat $C/OrderController.java)" "@Valid @RequestBody NewOrder form) {" "@Valid у edit"
expect_contains "$(cat $C/OrderController.java)" "badOrder(MethodArgumentNotValidException e)" "обработчик badOrder"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "blank.json — 400 и перечень полей по алфавиту; строки WARN нет"
out=$(curl -si "${JSON[@]}" -d "@blank.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 400' "400"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "Content-Length: 107" "Content-Length: 107"
expect_contains "$out" "$BOTH" "guest и items с сообщениями"
show "$out"

section "ira.json — 400, только items; номер не потрачен: Зоя получает 11"
expect_contains "$(curl -s "${JSON[@]}" -d "@ira.json" "$BASE/orders")" \
    '{"items":["в заказе нет ни одной позиции"]}' "items: в заказе нет ни одной позиции"
expect_contains "$(curl -s "${JSON[@]}" -d '{"guest":"Аполлинария Вениаминовна","items":[{"name":"латте","price":250,"qty":1}]}' \
    "$BASE/orders")" '{"guest":["имя гостя — не длиннее 20 знаков"]}' "имя длиннее 20 знаков"
out=$(curl -s "${JSON[@]}" -d "{\"guest\":\"$(printf '%25s' '')\",\"items\":[{\"name\":\"латте\",\"price\":250,\"qty\":1}]}" "$BASE/orders")
expect_contains "$out" '"имя гостя — не длиннее 20 знаков"' "25 пробелов — слишком длинное"
expect_contains "$out" '"назовите гостя"' "25 пробелов — и пустое: два сообщения у одного поля"
out=$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 201' "201"
expect_contains "$out" "Location: /orders/11" "Location: /orders/11"

section "PUT /orders/3 с items.json — 400, гость обязателен; заказ остался Веры"
out=$(curl -si -X PUT "${JSON[@]}" -d "@items.json" "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 400' "400"
expect_contains "$out" '{"guest":["назовите гостя"]}' "guest: назовите гостя"
expect_contains "$(curl -s "$BASE/orders/3")" '"guest":"Вера"' "заказ 3 — Веры"
expect_regex "$(curl -si -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3")" '^HTTP/1\.1 200' "vera.json — 200"

section "Ноль и минус прямо в теле заказа — пока 201: у Item правил нет"
out=$(curl -si "${JSON[@]}" -d '{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":0}]}' "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 201' "qty 0 в теле — 201"
out=$(curl -si "${JSON[@]}" -d '{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":-2}]}' "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 201' "qty -2 в теле — 201"

section "noqty.json — 400 от Jackson раньше проверки: тело Boot, в логе Cannot map null into int"
out=$(curl -si "${JSON[@]}" -d "@noqty.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 400' "400"
expect_contains "$out" '"status":400,"error":"Bad Request","path":"/orders"}' "тело ошибки Boot, перечня нет"
out=$(curl -si "${JSON[@]}" -d '{"guest":' "$BASE/orders")
expect_contains "$out" '"status":400,"error":"Bad Request","path":"/orders"}' "оборванный JSON — тоже тело Boot"

section "?qty=0 — 400 встроенной проверкой; ?qty=2 — 200"
out=$(curl -si "$BASE/menu/латте?qty=0")
expect_regex "$out" '^HTTP/1\.1 400' "400"
expect_contains "$out" "\"status\":400,\"error\":\"Bad Request\",\"path\":\"$LATTE_PATH\"}" "тело ошибки Boot с адресом"
show "$out"
expect_contains "$(curl -s "$BASE/menu/латте?qty=2")" '{"name":"латте","price":250,"qty":2}' "qty=2 — позиция на две"
stop_app
log=$(cat target/run.log)
expect_contains "$log" 'HttpMessageNotReadableException: JSON parse error: Cannot map `null` into type `int`' \
    "в логе — Cannot map null into type int"
expect_not_contains "$log" "MethodArgumentNotValidException" "отказ проверки тела в лог не попал: его забрал обработчик"
expect_not_contains "$log" "HandlerMethodValidationException" "о ?qty=0 в логе ни строки"
expect_not_contains "$log" "ERROR" "ни одной строки ERROR"

section "Что будет, если: песочница до статьи — без @Valid и @Positive (и если забыть @Valid)"
v=$(make_variant before)
sed -i 's/@Valid @RequestBody/@RequestBody/' "$v/$C/OrderController.java"
sed -i 's/ @Positive int qty/ int qty/' "$v/$C/MenuController.java"
if ! grep -q "@Valid @RequestBody" "$v/$C/OrderController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "@ira.json" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 201' "ira.json — 201"
    expect_contains "$out" '{"number":11,"guest":"Ира","items":null}' "items: null"
    show "$out"
    expect_regex "$(curl -si "$BASE/orders/11/bill")" '^HTTP/1\.1 500' "счёт к заказу 11 — 500"
    expect_regex "$(curl -si "${JSON[@]}" -d "@blank.json" "$BASE/orders")" '^HTTP/1\.1 201' "blank.json — 201"
    out=$(curl -si "$BASE/menu/латте?qty=0")
    expect_regex "$out" '^HTTP/1\.1 200' "?qty=0 — 200"
    expect_contains "$out" "Content-Length: 41" "Content-Length: 41"
    expect_contains "$out" '{"name":"латте","price":250,"qty":0}' "позиция на ноль порций"
    stop_app
    expect_contains "$(cat "$v/run.log")" 'because "this.items" is null' "в логе — NullPointerException: items null"
else
    fail "вариант before не собрался"
fi

section "Что будет, если: без обработчика badOrder — 400 от Boot без причины, причина — в логе WARN"
v=$(make_variant no-handler)
perl -0pi -e 's/\n    \@ExceptionHandler\(MethodArgumentNotValidException\.class\).*?return reasons;\n    \}\n/\n/s' \
    "$v/$C/OrderController.java"
if ! grep -q "ExceptionHandler(" "$v/$C/OrderController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "@blank.json" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 400' "400"
    expect_contains "$out" '"status":400,"error":"Bad Request","path":"/orders"}' "тело ошибки Boot"
    show "$out"
    expect_contains "$(curl -si "${JSON[@]}" -d "@zoya.json" "$BASE/orders")" "Location: /orders/11" "номер не потрачен"
    stop_app
    log=$(cat "$v/run.log")
    expect_contains "$log" "WARN" "WARN"
    expect_contains "$log" "Resolved [org.springframework.web.bind.MethodArgumentNotValidException: Validation failed for argument [0] in public" \
        "MethodArgumentNotValidException"
    expect_contains "$log" "OrderController.place(example.nakovalnya.NewOrder) with 2 errors:" "две ошибки"
    expect_contains "$log" "[Field error in object 'newOrder' on field 'guest': rejected value [   ];" "поле guest"
    expect_contains "$log" "default message [назовите гостя]]" "сообщение guest"
    expect_contains "$log" "[Field error in object 'newOrder' on field 'items': rejected value [[]];" "поле items"
    expect_contains "$log" "default message [в заказе нет ни одной позиции]]" "сообщение items"
else
    fail "вариант no-handler не собрался"
fi

section "⚠️ javax.validation вместо jakarta.validation — проект не собирается"
v=$(make_variant javax)
sed -i 's/import jakarta.validation.constraints.NotBlank;/import javax.validation.constraints.NotBlank;/' "$v/$C/NewOrder.java"
out=$(cd "$v" && mvn -B -ntp compile 2>&1)
expect_contains "$out" "package javax.validation.constraints does not exist" "package javax.validation.constraints does not exist"

guest_card() {   # guest_card <папка> <тип card> <перед GuestCard> — гость объектом, как во фрагменте статьи
    cat >"$1/$C/GuestCard.java" <<JAVA
package example.nakovalnya;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Positive;

public record GuestCard(@NotBlank(message = "назовите гостя") String name,
                        @Positive(message = "номер карты — больше нуля") $2 card) {
}
JAVA
    cat >"$1/$C/NewOrder.java" <<JAVA
package example.nakovalnya;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;

import java.util.List;

public record NewOrder(@NotNull(message = "назовите гостя") $3 GuestCard guest,
                       @NotEmpty(message = "в заказе нет ни одной позиции") List<Item> items) {
}
JAVA
    sed -i 's/form\.guest(), form\.items()/form.guest().name(), form.items()/' "$1/$C/OrderController.java"
}
LATTE='"items":[{"name":"латте","price":250,"qty":1}]'

section "Вложенная запись с @Valid — путь поля через точку: guest.name, guest.card; без карты — 201"
v=$(make_variant guest-card)
guest_card "$v" Integer "@Valid"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "{\"guest\":{\"name\":\"   \",\"card\":103},$LATTE}" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 400' "имя из пробелов — 400"
    expect_contains "$out" '{"guest.name":["назовите гостя"]}' "guest.name"
    show "$out"
    expect_contains "$(curl -s "${JSON[@]}" -d "{\"guest\":{\"name\":\"Вера\",\"card\":0},$LATTE}" "$BASE/orders")" \
        '{"guest.card":["номер карты — больше нуля"]}' "card 0 — guest.card"
    out=$(curl -si "${JSON[@]}" -d "{\"guest\":{\"name\":\"Вера\",\"card\":103},$LATTE}" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 201' "тело из статьи — 201"
    expect_regex "$(curl -si "${JSON[@]}" -d "{\"guest\":{\"name\":\"Ира\"},$LATTE}" "$BASE/orders")" '^HTTP/1\.1 201' \
        "без карты — 201"
    stop_app
else
    fail "вариант guest-card не собрался"
fi

section "Вложенная запись без @Valid — правила GuestCard молчат: имя из пробелов — 201"
v=$(make_variant guest-card-no-valid)
guest_card "$v" Integer ""
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si "${JSON[@]}" -d "{\"guest\":{\"name\":\"   \",\"card\":103},$LATTE}" "$BASE/orders")" \
        '^HTTP/1\.1 201' "201"
    stop_app
else
    fail "вариант guest-card-no-valid не собрался"
fi

section "int вместо Integer — гость без карты: 400 от Jackson до проверки, перечня нет"
v=$(make_variant int-card)
guest_card "$v" int "@Valid"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "${JSON[@]}" -d "{\"guest\":{\"name\":\"Ира\"},$LATTE}" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 400' "400"
    expect_contains "$out" '"status":400,"error":"Bad Request","path":"/orders"}' "тело ошибки Boot"
    stop_app
    expect_contains "$(cat "$v/run.log")" \
        "HttpMessageNotReadableException: JSON parse error: Cannot map \`null\` into type \`int\` (set \`DeserializationFeature.FAIL_ON_NULL_FOR_PRIMITIVES\` to 'false' to allow)" \
        "в логе — Cannot map null into type int"
else
    fail "вариант int-card не собрался"
fi

section "⚠️ @Validated над MenuController в Boot — ?qty=0 даёт 500, ConstraintViolationException"
v=$(make_variant validated)
sed -i 's/^@RestController$/@RestController\n@org.springframework.validation.annotation.Validated/' "$v/$C/MenuController.java"
if grep -q "annotation.Validated" "$v/$C/MenuController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si "$BASE/menu/латте?qty=0")" '^HTTP/1\.1 500' "500"
    stop_app
    expect_contains "$(cat "$v/run.log")" "ConstraintViolationException: item.qty: must be greater than 0" \
        "в логе — ConstraintViolationException: item.qty: must be greater than 0"
    start_app "$v/$JAR" "$v/run-ru.log" -Duser.language=ru -Duser.country=RU
    expect_regex "$(curl -si "$BASE/menu/латте?qty=0")" '^HTTP/1\.1 500' "русская JVM — 500"
    stop_app
    expect_contains "$(cat "$v/run-ru.log")" "ConstraintViolationException: item.qty: должно быть больше 0" \
        "на русской системе — должно быть больше 0"
else
    fail "вариант validated не собрался"
fi

section "⚠️ Без Spring Boot: @Positive без @Validated — 400; с @Validated — правило пропадает, 200"
v=$(make_variant bare)
mkdir -p "$v/src/test/java/example/nakovalnya"
cat >"$v/src/test/java/example/nakovalnya/BareValidationTest.java" <<'JAVA'
package example.nakovalnya;

import jakarta.validation.constraints.Positive;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

class BareValidationTest {

    @RestController
    static class Plain {
        @GetMapping("/plain")
        public String plain(@RequestParam("qty") @Positive int qty) {
            return "qty=" + qty;
        }
    }

    @RestController
    @Validated
    static class WithValidated {
        @GetMapping("/validated")
        public String validated(@RequestParam("qty") @Positive int qty) {
            return "qty=" + qty;
        }
    }

    @Test
    void withoutBoot() throws Exception {
        MockMvc mvc = MockMvcBuilders.standaloneSetup(new Plain(), new WithValidated()).build();
        assertThat(mvc.perform(get("/plain?qty=0")).andReturn().getResponse().getStatus()).isEqualTo(400);
        var validated = mvc.perform(get("/validated?qty=0")).andReturn().getResponse();
        assertThat(validated.getStatus()).isEqualTo(200);
        assertThat(validated.getContentAsString()).isEqualTo("qty=0");
    }
}
JAVA
out=$(cd "$v" && mvn -B -ntp test -Dtest=BareValidationTest -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
expect_contains "$out" "Tests run: 1, Failures: 0, Errors: 0, Skipped: 0" "без Boot: 400 и 200"
