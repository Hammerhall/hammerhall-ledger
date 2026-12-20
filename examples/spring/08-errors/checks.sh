# Статья 8 «Ошибки одним языком» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты: сервис до статьи (без общего обработчика, @ResponseStatus над NoSuchOrder,
# правка без проверки гостя), обработчик в MenuController, общий обработчик со строкой (и с обработчиком того же
# исключения, что у badOrder), ProblemDetail без instance, тест статьи 6 с прежней проверкой.

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT
JSON=(-H "Content-Type: application/json")
C=src/main/java/example/nakovalnya
T=src/test/java/example/nakovalnya
TYPES=https://nakovalnya.example/problems/
GLINT=/menu/%d0%b3%d0%bb%d0%b8%d0%bd%d1%82%d0%b2%d0%b5%d0%b9%d0%bd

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

section "Общий обработчик, исключения, anna.json; над NoSuchOrder больше нет @ResponseStatus"
for f in CafeErrors NoSuchItem NoSuchCard OtherGuest; do expect_file "$C/$f.java"; done
expect_file anna.json
expect_contains "$(cat $C/CafeErrors.java)" "@RestControllerAdvice" "@RestControllerAdvice над CafeErrors"
expect_not_contains "$(cat $C/NoSuchOrder.java)" "@ResponseStatus" "NoSuchOrder без @ResponseStatus"
expect_contains "$(cat $C/CafeErrors.java)" \
    "private static ProblemDetail addressed(ProblemDetail problem, String kind, HttpServletRequest request)" \
    "закрытый метод addressed — как в статье"
expect_not_contains "$(cat $C/Menu.java $C/Cards.java $C/Counter.java)" "NoSuchElementException" \
    "службы бросают свои исключения"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Глинтвейн — 404 и ProblemDetail: type, title, status, detail, instance и своё поле item"
out=$(curl -si "$BASE/menu/глинтвейн")
expect_regex "$out" '^HTTP/1\.1 404' "404"
expect_contains "$out" "Content-Type: application/problem+json" "application/problem+json"
expect_contains "$out" "{\"detail\":\"Позиции «глинтвейн» в меню нет\",\"instance\":\"$GLINT\",\"status\":404,\"title\":\"Позиции нет\",\"type\":\"${TYPES}no-such-item\",\"item\":\"глинтвейн\"}" \
    "тело как в статье"
show "$out"

section "Позиция заказа, карта, заказ — 404 ProblemDetail со своим видом"
out=$(curl -si "$BASE/orders/1/items/эклер")
expect_regex "$out" '^HTTP/1\.1 404' "эклер в заказе 1 — 404"
expect_contains "$out" '"detail":"В заказе 1 нет позиции «эклер»"' "detail"
expect_contains "$out" "\"type\":\"${TYPES}no-such-item\",\"item\":\"эклер\"}" "тот же вид no-such-item"
out=$(curl -si -H "X-Card: 999" "$BASE/orders/mine")
expect_regex "$out" '^HTTP/1\.1 404' "карта 999 — 404"
expect_contains "$out" "{\"detail\":\"Карты К-999 нет\",\"instance\":\"/orders/mine\",\"status\":404,\"title\":\"Карты нет\",\"type\":\"${TYPES}no-such-card\"}" \
    "no-such-card"
out=$(curl -si "$BASE/orders/42")
expect_regex "$out" '^HTTP/1\.1 404' "заказ 42 — 404"
expect_contains "$out" "Content-Type: application/problem+json" "application/problem+json"
expect_contains "$out" "{\"detail\":\"Заказа 42 сегодня не было\",\"instance\":\"/orders/42\",\"status\":404,\"title\":\"Заказа нет\",\"type\":\"${TYPES}no-such-order\"}" \
    "no-such-order, тело как в статье"
show "$out"
expect_contains "$(curl -si -X DELETE "$BASE/orders/42")" "\"type\":\"${TYPES}no-such-order\"}" "DELETE /orders/42 — то же"

section "anna.json на заказ 3 — 409 other-guest, заказ остался Веры; vera.json — 200"
out=$(curl -si -X PUT "${JSON[@]}" -d "@anna.json" "$BASE/orders/3")
expect_regex "$out" '^HTTP/1\.1 409' "409"
expect_contains "$out" "Content-Type: application/problem+json" "application/problem+json"
expect_contains "$out" "{\"detail\":\"Заказ 3 принят на другого гостя\",\"instance\":\"/orders/3\",\"status\":409,\"title\":\"Гостя заказа не поменять\",\"type\":\"${TYPES}other-guest\"}" \
    "тело как в статье"
expect_not_contains "$out" "Вера" "имени Веры в отказе нет"
show "$out"
expect_contains "$(curl -s "$BASE/orders/3")" '{"number":3,"guest":"Вера","items":[{"name":"капучино"' "заказ 3 — прежний"
expect_regex "$(curl -si -X PUT "${JSON[@]}" -d "@vera.json" "$BASE/orders/3")" '^HTTP/1\.1 200' "vera.json — 200"

section "Кривое тело заказа — прежний ответ badOrder статьи 7"
out=$(curl -si "${JSON[@]}" -d "@ira.json" "$BASE/orders")
expect_regex "$out" '^HTTP/1\.1 400' "ira.json — 400"
expect_contains "$out" "Content-Type: application/json" "application/json, не problem+json"
expect_contains "$out" '{"items":["в заказе нет ни одной позиции"]}' "перечень полей статьи 7"
stop_app
log=$(cat target/run.log)
expect_not_contains "$log" "ERROR" "в логе ни одной строки ERROR"
expect_not_contains "$log" "NoSuchItem" "отказы общего обработчика в лог не попали"

section "Что будет, если: сервис до статьи — 500 на глинтвейн, эклер и карту, 404 Boot, правка на Анну — 200"
v=$(make_variant before)
rm "$v/$C/CafeErrors.java"
sed -i 's/^public class NoSuchOrder/@org.springframework.web.bind.annotation.ResponseStatus(org.springframework.http.HttpStatus.NOT_FOUND)\npublic class NoSuchOrder/' \
    "$v/$C/NoSuchOrder.java"
perl -0pi -e 's/\n        if \(!old\.guest\(\)\.equals\(guest\)\) \{\n            throw new OtherGuest\(number\);\n        \}//' \
    "$v/$C/Counter.java"
if ! grep -q "throw new OtherGuest" "$v/$C/Counter.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/menu/глинтвейн")
    expect_regex "$out" '^HTTP/1\.1 500' "глинтвейн — 500"
    expect_contains "$out" "\"status\":500,\"error\":\"Internal Server Error\",\"path\":\"$GLINT\"}" "тело Boot"
    expect_regex "$(curl -si "$BASE/orders/1/items/эклер")" '^HTTP/1\.1 500' "эклер в заказе 1 — 500"
    expect_regex "$(curl -si -H "X-Card: 999" "$BASE/orders/mine")" '^HTTP/1\.1 500' "карта 999 — 500"
    out=$(curl -si "$BASE/orders/42")
    expect_regex "$out" '^HTTP/1\.1 404' "заказ 42 — 404"
    expect_contains "$out" '"status":404,"error":"Not Found","path":"/orders/42"}' "тело Boot без причины"
    out=$(curl -si -X PUT "${JSON[@]}" -d "@anna.json" "$BASE/orders/3")
    expect_regex "$out" '^HTTP/1\.1 200' "правка на Анну — 200"
    expect_contains "$out" '{"number":3,"guest":"Анна"' "заказ 3 переписан на Анну"
    stop_app
else
    fail "вариант before не собрался"
fi

section "Что будет, если: обработчик в MenuController — глинтвейн 404 текстом, эклер в заказе — 500"
v=$(make_variant local)
rm "$v/$C/CafeErrors.java"
perl -0pi -e 's/\n\}\n\z/\n\n    \@org.springframework.web.bind.annotation.ExceptionHandler(NoSuchItem.class)\n    \@org.springframework.web.bind.annotation.ResponseStatus(org.springframework.http.HttpStatus.NOT_FOUND)\n    public String noSuchItem(NoSuchItem e) {\n        return e.getMessage();\n    }\n}\n/' \
    "$v/$C/MenuController.java"
if grep -q "noSuchItem" "$v/$C/MenuController.java" && build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/menu/глинтвейн")
    expect_regex "$out" '^HTTP/1\.1 404' "глинтвейн — 404"
    expect_contains "$out" "Content-Type: text/plain;charset=UTF-8" "text/plain;charset=UTF-8"
    expect_contains "$out" "Content-Length: 56" "Content-Length: 56"
    expect_contains "$out" "Позиции «глинтвейн» в меню нет" "тело — текст исключения"
    show "$out"
    expect_regex "$(curl -si "$BASE/orders/1/items/эклер")" '^HTTP/1\.1 500' "эклер в заказе 1 — по-прежнему 500"
    stop_app
else
    fail "вариант local не собрался"
fi

section "Что будет, если: общий обработчик отвечает строкой — 404 с обоих адресов; badOrder — раньше общего"
v=$(make_variant advice-text)
# Сверх фрагмента статьи — обработчик того же исключения, что ловит badOrder (ответ 418): его Spring не спросит.
cat >"$v/$C/CafeErrors.java" <<'JAVA'
package example.nakovalnya;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class CafeErrors {

    @ExceptionHandler(NoSuchItem.class)
    @ResponseStatus(HttpStatus.NOT_FOUND)
    public String noSuchItem(NoSuchItem e) {
        return e.getMessage();
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    @ResponseStatus(HttpStatus.I_AM_A_TEAPOT)
    public String sameAsBadOrder(MethodArgumentNotValidException e) {
        return "общий обработчик";
    }
}
JAVA
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_regex "$(curl -si "$BASE/menu/глинтвейн")" '^HTTP/1\.1 404' "глинтвейн — 404"
    out=$(curl -si "$BASE/orders/1/items/эклер")
    expect_regex "$out" '^HTTP/1\.1 404' "эклер в заказе 1 — 404"
    expect_contains "$out" "Content-Length: 54" "Content-Length: 54"
    expect_contains "$out" "В заказе 1 нет позиции «эклер»" "текст исключения"
    out=$(curl -si "${JSON[@]}" -d "@ira.json" "$BASE/orders")
    expect_regex "$out" '^HTTP/1\.1 400' "ira.json — 400, не 418 общего обработчика"
    expect_contains "$out" '{"items":["в заказе нет ни одной позиции"]}' \
        "badOrder контроллера — раньше общего обработчика того же исключения"
    stop_app
else
    fail "вариант advice-text не собрался"
fi

section "⚠️ ProblemDetail без HttpServletRequest — instance Spring сам не заполняет, type about:blank не пишет"
v=$(make_variant no-instance)
cat >"$v/$C/CafeErrors.java" <<'JAVA'
package example.nakovalnya;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.net.URI;

@RestControllerAdvice
public class CafeErrors {

    @ExceptionHandler(NoSuchItem.class)
    public ProblemDetail noSuchItem(NoSuchItem e) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
        problem.setType(URI.create("https://nakovalnya.example/problems/no-such-item"));
        problem.setTitle("Позиции нет");
        problem.setProperty("item", e.name());
        return problem;
    }

    @ExceptionHandler(NoSuchCard.class)
    public ProblemDetail noSuchCard(NoSuchCard e) {
        return ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
    }
}
JAVA
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -si "$BASE/menu/глинтвейн")
    expect_regex "$out" '^HTTP/1\.1 404' "404 без @ResponseStatus — статус из ProblemDetail"
    expect_contains "$out" "Content-Type: application/problem+json" "application/problem+json"
    expect_contains "$out" "{\"detail\":\"Позиции «глинтвейн» в меню нет\",\"status\":404,\"title\":\"Позиции нет\",\"type\":\"${TYPES}no-such-item\",\"item\":\"глинтвейн\"}" \
        "тело без instance"
    show "$out"
    expect_contains "$(curl -s -H "X-Card: 999" "$BASE/orders/mine")" '{"detail":"Карты К-999 нет","status":404,"title":"Not Found"}' \
        "без setType — type не пишется, title — по статусу"
    stop_app
else
    fail "вариант no-instance не собрался"
fi

section "Тест статьи 6 с прежней проверкой пустого тела — красный, строка 50"
v=$(make_variant red-test)
perl -0pi -e 's/\.hasContentType\(MediaType\.APPLICATION_PROBLEM_JSON\)[^\n]*\n\s*\.bodyJson\(\)\.extractingPath\("\$\.title"\)\.isEqualTo\("Заказа нет"\);/.hasBodyTextEqualTo("");/' \
    "$v/$T/OrderControllerTest.java"
if grep -q 'hasBodyTextEqualTo("")' "$v/$T/OrderControllerTest.java"; then
    out=$(cd "$v" && mvn -B -ntp test -Dtest=OrderControllerTest -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
    expect_contains "$out" "[ERROR]   OrderControllerTest.unknownOrderIs404:50" "упал unknownOrderIs404, строка 50"
    expect_contains "$out" 'expected: ""' 'expected: ""'
    expect_contains "$out" " but was: \"{\"detail\":\"Заказа 42 сегодня не было\",\"instance\":\"/orders/42\",\"status\":404,\"title\":\"Заказа нет\",\"type\":\"${TYPES}no-such-order\"}\"" \
        "but was: ProblemDetail"
    show "$(grep -A3 '^\[ERROR\] Failures:' <<<"$out")"
else
    fail "вариант red-test: проверку не заменили"
fi
