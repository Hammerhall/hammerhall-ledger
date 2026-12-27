# Статья 13а «Кофейня звонит сама» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье. Поставщика играет
# supplier/Supplier.java, порт — NAKOVALNYA_SUPPLIER_PORT, по умолчанию 8081.
# «Что будет, если…» — варианты: без стартера RestClient, поле boxes переименовано, проба RestClient (retrieve без
# ответа, bindTo после build, переменная в адресе).

JAR=target/nakovalnya-0.0.1-SNAPSHOT.jar
PORT=${NAKOVALNYA_PORT:-8080}
SPORT=${NAKOVALNYA_SUPPLIER_PORT:-8081}
BASE=http://localhost:$PORT
SUPPLIER=http://localhost:$SPORT
JSON=(-H "Content-Type: application/json")
C=src/main/java/example/nakovalnya
T=src/test/java/example/nakovalnya
OFFERS='[{"code":"cow","title":"Молоко 3,2 %","litres":12},{"code":"oat","title":"Овсяное","litres":6},{"code":"coconut","title":"Кокосовое","litres":6}]'

start_app() {   # start_app <jar> <лог> [опции java]
    local jar=$1 log=$2
    shift 2
    java -Dstdout.encoding=UTF-8 "$@" -jar "$jar" --server.port="$PORT" --supplier.url="$SUPPLIER" >"$log" 2>&1 &
    APP=$!
    if wait_http "$BASE/menu" 90 >/dev/null; then pass "сервис ответил"; else fail "не дождались сервиса"; fi
}

stop_app() {
    kill "$APP" 2>/dev/null
    wait "$APP" 2>/dev/null || true
}

start_supplier() {   # start_supplier <лог> [режим]
    local log=$1 i
    shift
    : >"$log"
    java -Dstdout.encoding=UTF-8 -Dport="$SPORT" supplier/Supplier.java "$@" >"$log" 2>&1 &
    SUP=$!
    for ((i = 0; i < 60; i++)); do
        if grep -qF "Поставщик слушает порт" "$log"; then pass "$(grep -m1 -F "Поставщик слушает порт" "$log")"; return; fi
        sleep 1
    done
    fail "не дождались поставщика"
}

stop_supplier() {
    kill "$SUP" 2>/dev/null
    wait "$SUP" 2>/dev/null || true
}

section "Стартер, настройка и новые файлы"
expect_contains "$(cat pom.xml)" "<artifactId>spring-boot-starter-restclient</artifactId>" "spring-boot-starter-restclient"
expect_contains "$(cat src/main/resources/application.properties)" "supplier.url=http://localhost:8081" "supplier.url"
expect_contains "$(cat src/main/resources/application.properties)" "spring.servlet.multipart.max-file-size=100KB" "предел файла из 10б на месте"
for f in SupplierConfig MilkOffer MilkNeed MilkRequest MilkTicket MilkSupplier MilkController; do expect_file "$C/$f.java"; done
expect_file "$T/MilkSupplierTest.java"
expect_contains "$(cat milk.json)" '{"code":"oat","boxes":2}' "milk.json — как в статье"

section "Поставщик и сервис"
start_supplier target/supplier.log
expect_contains "$(curl -s "$SUPPLIER/milk")" \
    '{"code":"oat","title":"Овсяное","litres":6,"boxes":18,"barcode":"2000000000022"}' "у поставщика пять полей"
start_app "$JAR" target/run.log

section "GET /milk — три поля из пяти"
out=$(curl -s "$BASE/milk")
expect_contains "$out" "$OFFERS" "список — как в статье"
show "$out"

section "POST /milk/requests — 200, номер и время; поставщик получил свои поля"
out=$(curl -si "${JSON[@]}" -d "@milk.json" "$BASE/milk/requests")
expect_regex "$out" '^HTTP/1\.1 200' "200, а не 201 поставщика"
expect_contains "$out" '{"number":"M-318","arrives":"07:30"}' "номер и время машины"
expect_contains "$(cat target/supplier.log)" '← POST /requests {"shop":"Наковальня","code":"oat","boxes":2}' \
    "поставщик увидел shop, code, boxes"
expect_contains "$(cat target/supplier.log)" '→ 201 {"number":"M-318","arrives":"07:30","driver":"Семён"}' "ответил 201"

section "Ноль коробок — 400, поставщик не узнал"
before=$(wc -l <target/supplier.log)
expect_regex "$(curl -si "${JSON[@]}" -d '{"code":"oat","boxes":0}' "$BASE/milk/requests")" '^HTTP/1\.1 400' "400"
if [ "$(wc -l <target/supplier.log)" -eq "$before" ]; then pass "у поставщика ни строки"; else fail "запрос дошёл"; fi
stop_app
stop_supplier

section "⚠️ Boot 4: без стартера RestClient.Builder нет"
v=$(make_variant no-starter)
sed -i '/spring-boot-starter-restclient/s/restclient/jackson/' "$v/pom.xml"
log=$(cd "$v" && mvn -B -ntp test -Dtest=NakovalnyaApplicationTests 2>&1)
expect_contains "$log" "required a bean of type 'org.springframework.web.client.RestClient\$Builder' that could not be found" \
    "сервис не запускается"

section "Красный тест: поле boxes в MilkRequest переименовано в count"
v=$(make_variant count)
sed -i 's/int boxes/int count/' "$v/$C/MilkRequest.java"
log=$(cd "$v" && mvn -B -ntp test -Dtest=MilkSupplierTest 2>&1)
expect_contains "$log" "MilkSupplierTest.requestGoesToSupplier:46" "упал requestGoesToSupplier, строка 46"
expect_contains "$log" "Expected: boxes" "ждали поле boxes"
show "$(grep -A3 'ERROR\] Failures' <<<"$log")"

section "Проба: retrieve без ответа, bindTo после build, переменная в адресе"
v=$(make_variant probe)
cat >"$v/$T/ProbeTest.java" <<'EOF'
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;

import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

class ProbeTest {

    private final RestClient.Builder builder = RestClient.builder().baseUrl("http://supplier.invalid");

    @Test
    void retrieveAloneSendsNothing() {
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        RestClient client = builder.build();
        server.expect(requestTo("http://supplier.invalid/requests")).andRespond(withSuccess());
        client.post().uri("/requests").retrieve();
        assertThatThrownBy(server::verify).isInstanceOf(AssertionError.class);
        client.post().uri("/requests").retrieve().toBodilessEntity();
        server.verify();
    }

    @Test
    void bindAfterBuildGoesToNetwork() {
        RestClient client = builder.build();
        MockRestServiceServer.bindTo(builder).build();
        assertThatThrownBy(() -> client.get().uri("/milk").retrieve().body(String.class))
                .isInstanceOf(ResourceAccessException.class);
    }

    @Test
    void variableIsEncoded() {
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        RestClient client = builder.build();
        server.expect(requestTo("http://supplier.invalid/milk/%D0%BA%D0%BE%D0%B7%D1%8C%D0%B5%201%2F2%3F"))
                .andRespond(withSuccess("[]", MediaType.APPLICATION_JSON));
        client.get().uri("/milk/{code}", "козье 1/2?").retrieve().body(String.class);
        server.verify();
    }
}
EOF
log=$(cd "$v" && mvn -B -ntp test -Dtest=ProbeTest 2>&1)
expect_contains "$log" "Tests run: 3, Failures: 0, Errors: 0" "все три утверждения верны"
