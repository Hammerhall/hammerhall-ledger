# Статья 2 «Как запись становится JSON» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» и правила Jackson — варианты проекта: счёт без аннотаций, дата без locale,
# опыты на JsonMapper, который настраивает Boot (double, геттер с public и без, перечисление, SNAKE_CASE).

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
BASE=http://localhost:$PORT

start_app() {
    java -Dstdout.encoding=UTF-8 -jar "$JAR" --server.port="$PORT" >target/run.log 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

section "Файл настроек — там, где его оставил start.spring.io"
expect_file src/main/resources/application.properties

section "Сервис стартует"
start_app

section "GET /orders/4 — объект с массивом позиций, суммы нет"
out=$(curl -si "$BASE/orders/4")
expect_regex "$out" '^HTTP/1\.1 200' "200"
expect_contains "$out" "Content-Type: application/json" "application/json"
expect_contains "$out" "Content-Length: 129" "129 байт"
body=$(curl -s "$BASE/orders/4")
want='{"number":4,"guest":"Глеб","items":[{"name":"латте","price":250,"qty":2},{"name":"чизкейк","price":320,"qty":1}]}'
if [ "$body" = "$want" ]; then pass "тело как в статье"; else fail "тело: $body"; fi
expect_not_contains "$body" "total" "поля total нет"
show "$out"

section "GET /menu/prices — словарь объектом, в порядке меню"
body=$(curl -s "$BASE/menu/prices")
want='{"латте":250,"капучино":220,"эспрессо":150,"американо":170,"раф":290,"какао":200,"матча":280,"чай":120,'
want+='"круассан":180,"чизкейк":320,"сырник":210,"эклер":190}'
if [ "$body" = "$want" ]; then pass "тело как в статье"; else fail "тело: $body"; fi
show "$body"

section "GET /orders/1/bill — счёт по договору: toPay, день словами, без номера карты"
body=$(curl -s "$BASE/orders/1/bill")
want='{"number":1,"guest":{"name":"Анна","discount":10},"items":[{"name":"латте","price":250,"qty":1},'
want+='{"name":"круассан","price":180,"qty":1}],"toPay":387.00,"day":"19 декабря 2026"}'
if [ "$body" = "$want" ]; then pass "тело как в статье"; else fail "тело: $body"; fi
expect_not_contains "$body" "К-101" "номера карты нет"
body=$(curl -s "$BASE/orders/7/bill")
expect_contains "$body" '"guest":{"name":"Егор","discount":0}' "у гостя без карты скидка 0"
expect_contains "$body" '"toPay":150.00' "Егор платит 150.00"
show "$body"
stop_app

section "Счёт без аннотаций (часть 2): total, номер карты, день по ISO"
v=$(make_variant plain)
sed -i -e 's/@JsonProperty("toPay") //' -e 's/@JsonFormat(pattern = "d MMMM yyyy", locale = "ru") //' \
    "$v/src/main/java/example/nakovalnya/Bill.java"
sed -i 's/@JsonIgnore //' "$v/src/main/java/example/nakovalnya/Guest.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    java -Dstdout.encoding=UTF-8 -jar "$v/$JAR" --server.port="$PORT" >"$v/run.log" 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then
        body=$(curl -s "$BASE/orders/1/bill")
        want='{"number":1,"guest":{"name":"Анна","card":"К-101","discount":10},"items":[{"name":"латте","price":250,'
        want+='"qty":1},{"name":"круассан","price":180,"qty":1}],"total":387.00,"day":"2026-12-19"}'
        if [ "$body" = "$want" ]; then pass "тело как в статье"; else fail "тело: $body"; fi
        show "$body"
    else
        fail "вариант plain не ответил"
    fi
    stop_app
else
    fail "вариант plain не собрался"
fi

section "⚠️ Без locale месяц — на языке машины: на английской — December"
v=$(make_variant no-locale)
sed -i 's/@JsonFormat(pattern = "d MMMM yyyy", locale = "ru")/@JsonFormat(pattern = "d MMMM yyyy")/' \
    "$v/src/main/java/example/nakovalnya/Bill.java"
if (cd "$v" && mvn -B -q -ntp package -DskipTests) >/dev/null 2>&1; then
    java -Dstdout.encoding=UTF-8 -Duser.language=en -Duser.country=US -jar "$v/$JAR" \
        --server.port="$PORT" >"$v/run.log" 2>&1 &
    APP=$!
    if wait_http "$BASE/wifi" 90 >/dev/null; then
        expect_contains "$(curl -s "$BASE/orders/1/bill")" '"day":"19 December 2026"' "19 December 2026"
    else
        fail "вариант no-locale не ответил"
    fi
    stop_app
else
    fail "вариант no-locale не собрался"
fi

section "Правила Jackson из статьи: геттер, перечисление, null, double, даты, SNAKE_CASE"
v=$(make_variant rules)
mkdir -p "$v/src/test/java/example/nakovalnya"
cat > "$v/src/test/java/example/nakovalnya/RulesPlainTest.java" <<'JAVA'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import tools.jackson.databind.json.JsonMapper;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;

@SpringBootTest
class RulesPlainTest {

    enum Size { SMALL, LARGE }

    public record WithMethods(int number) {
        public int getTotal() { return 42; }
        public int total() { return 1; }
    }

    public record HiddenGetter(int number) {
        int getTotal() { return 42; }
    }

    public record Values(Size size, String nothing, double dbl, double sum, LocalDate day, LocalTime time,
                         LocalDateTime at) {}

    @Autowired
    JsonMapper json;

    @Test
    void print() {
        System.out.println("RULES getter " + json.writeValueAsString(new WithMethods(4)));
        System.out.println("RULES hidden " + json.writeValueAsString(new HiddenGetter(4)));
        System.out.println("RULES values " + json.writeValueAsString(new Values(Size.LARGE, null, 387.0, 0.1 + 0.2,
                LocalDate.of(2026, 12, 19), LocalTime.of(9, 15), LocalDateTime.of(2026, 12, 19, 9, 15))));
    }
}
JAVA
cat > "$v/src/test/java/example/nakovalnya/RulesSnakeTest.java" <<'JAVA'
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonProperty;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import tools.jackson.databind.json.JsonMapper;

import java.math.BigDecimal;

@SpringBootTest(properties = "spring.jackson.property-naming-strategy=SNAKE_CASE")
class RulesSnakeTest {

    public record Contract(@JsonProperty("toPay") BigDecimal total, String cardNumber) {}

    @Autowired
    JsonMapper json;

    @Test
    void print() {
        System.out.println("RULES snake " + json.writeValueAsString(new Contract(BigDecimal.valueOf(38700, 2), "К-101")));
    }
}
JAVA
out=$(cd "$v" && mvn -B -ntp test -Dtest='Rules*Test' -Dsurefire.failIfNoSpecifiedTests=false 2>&1)
expect_contains "$out" 'RULES getter {"number":4,"total":42}' "public getTotal() — поле total, public total() — нет"
expect_contains "$out" 'RULES hidden {"number":4}' "getTotal() без public — поля total нет"
expect_contains "$out" '"size":"LARGE","nothing":null' "перечисление — именем константы, null — null"
expect_contains "$out" '"dbl":387.0,"sum":0.30000000000000004' "double: 387.0 и 0.30000000000000004"
expect_contains "$out" '"day":"2026-12-19","time":"09:15:00","at":"2026-12-19T09:15:00"' "даты по ISO, как в таблице"
expect_contains "$out" 'RULES snake {"toPay":387.00,"card_number":"К-101"}' "SNAKE_CASE: card_number, а toPay не тронут"
show "$(grep '^RULES' <<<"$out")"
