# Статья 9б «Один ответ — разные виды» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты: молоко без аннотаций и карточки без вида, молоко без @JsonCreator,
# поле без @JsonView, вид именем класса.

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

JSON=(-H "Content-Type: application/json")
LATTE='{"kind":"drink","name":"латте","price":250,"volume":300,"milk":["обычное","овсяное","кокосовое"]}'

section "Новые классы и тела запросов"
for f in Milk CardView ItemCard DrinkCard DessertCard MenuCards GuestChoice DrinkChoice DessertChoice CupLabel \
         MenuCardController; do
    expect_file "$C/$f.java"
done
expect_contains "$(cat oat.json)" '{"kind":"drink","milk":"овсяное","toGo":true}' "oat.json — как в статье"
expect_contains "$(cat warm.json)" '{"kind":"dessert","warm":true}' "warm.json — как в статье"

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Список — коротко, карточка — подробно; kind есть в обоих"
out=$(curl -s "$BASE/menu/cards")
expect_contains "$out" '[{"kind":"drink","name":"латте","price":250},{"kind":"drink","name":"капучино","price":220},{"kind":"dessert","name":"круассан","price":180},{"kind":"dessert","name":"чизкейк","price":320}]' \
    "короткий список — как в статье"
show "$out"
out=$(curl -s "$BASE/menu/cards/латте")
expect_contains "$out" "$LATTE" "карточка латте — как в статье"
show "$out"
expect_contains "$(curl -s "$BASE/menu/cards/круассан")" \
    '{"kind":"dessert","name":"круассан","price":180,"weight":70,"warm":true}' "карточка круассана — как в статье"
expect_regex "$(curl -si "$BASE/menu/cards/раф")" '^HTTP/1\.1 404' "карточки нет — 404 от CafeErrors"
expect_contains "$(curl -s "$BASE/menu/латте")" '{"name":"латте","price":250,"qty":1}' "прежний адрес позиции цел"

section "Выбор гостя: одно тело — два вида; 200"
out=$(curl -si "${JSON[@]}" -d "@oat.json" "$BASE/menu/cards/латте/label")
expect_regex "$out" '^HTTP/1\.1 200' "200, а не 201"
expect_contains "$out" '{"text":"латте: овсяное молоко, с собой"}' "латте: овсяное молоко, с собой"
expect_contains "$(curl -s "${JSON[@]}" -d "@warm.json" "$BASE/menu/cards/круассан/label")" \
    '{"text":"круассан: подогреть"}' "круассан: подогреть"

section "@JsonCreator: большая буква проходит, козье — 400, причина — в логе"
expect_contains "$(curl -s "${JSON[@]}" -d '{"kind":"drink","milk":"Овсяное","toGo":true}' "$BASE/menu/cards/латте/label")" \
    '{"text":"латте: овсяное молоко, с собой"}' "«Овсяное» — та же подпись"
expect_regex "$(curl -si "${JSON[@]}" -d '{"kind":"drink","milk":"козье","toGo":true}' "$BASE/menu/cards/латте/label")" \
    '^HTTP/1\.1 400' "«козье» — 400"
stop_app
log=$(cat target/run.log)
expect_contains "$log" 'HttpMessageNotReadableException: JSON parse error: Cannot construct instance of `example.nakovalnya.Milk`, problem: Молока «козье» нет]' \
    "в логе — наш текст"
expect_not_contains "$log" "ERROR" "в логе ни одной строки ERROR"

section "Что будет, если: молоко без @JsonValue, карточки без @JsonTypeInfo — имена констант, вида нет"
v=$(make_variant plain)
sed -i '/@JsonValue$/d; /@JsonCreator$/d' "$v/$C/Milk.java"
sed -i '/^@JsonTypeInfo/d' "$v/$C/ItemCard.java"
sed -i 's/@JsonView(CardView\.[A-Za-z]*\.class) *//' "$v/$C/DrinkCard.java" "$v/$C/DessertCard.java"
sed -i '/@JsonView(/d' "$v/$C/MenuCardController.java"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(curl -s "$BASE/menu/cards")
    expect_contains "$out" '{"name":"латте","price":250,"volume":300,"milk":["COW","OAT","COCONUT"]}' "латте без вида, молоко — именами"
    expect_contains "$out" '{"name":"круассан","price":180,"weight":70,"warm":true}' "круассан без вида"
    show "$out"
    stop_app
else
    fail "вариант plain не собрался"
fi

section "Что будет, если: без @JsonCreator — «овсяное» читается, «Овсяное» — 400; поле без @JsonView пропало"
v=$(make_variant no-creator)
sed -i '/@JsonCreator$/d' "$v/$C/Milk.java"
sed -i 's/@JsonView(CardView.Short.class) String name/String name/' "$v/$C/DrinkCard.java"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_contains "$(curl -s "${JSON[@]}" -d "@oat.json" "$BASE/menu/cards/латте/label")" \
        '{"text":"латте: овсяное молоко, с собой"}' "«овсяное» прочитано по @JsonValue"
    expect_regex "$(curl -si "${JSON[@]}" -d '{"kind":"drink","milk":"Овсяное","toGo":true}' "$BASE/menu/cards/латте/label")" \
        '^HTTP/1\.1 400' "«Овсяное» — 400"
    expect_contains "$(curl -s "$BASE/menu/cards")" '[{"kind":"drink","price":250},' "в коротком виде нет name"
    expect_contains "$(curl -s "$BASE/menu/cards/латте")" '{"kind":"drink","price":250,"volume":300,' "и в подробном нет"
    stop_app
else
    fail "вариант no-creator не собрался"
fi

section "🔴 Id.CLASS — в kind имя класса Java"
v=$(make_variant by-class)
sed -i 's/JsonTypeInfo.Id.NAME/JsonTypeInfo.Id.CLASS/' "$v/$C/ItemCard.java"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    expect_contains "$(curl -s "$BASE/menu/cards/латте")" '{"kind":"example.nakovalnya.DrinkCard","name":"латте"' \
        "example.nakovalnya.DrinkCard"
    stop_app
else
    fail "вариант by-class не собрался"
fi
