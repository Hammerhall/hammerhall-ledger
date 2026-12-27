# Статья 11 «Свои типы в адресе и в теле» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сервис запускается из собранного .jar; порт — NAKOVALNYA_PORT, по умолчанию 8080, как в статье.
# «Что будет, если…» — варианты: без преобразователей, без подсказок Jackson и преобразователь бином,
# сериализатор на именах Jackson 2.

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

brew() {   # brew <напиток> <параметр=значение>… — ответ целиком, со статусом
    local drink=$1 args=() p
    shift
    for p in "$@"; do args+=(--data-urlencode "$p"); done
    curl -si -G "${args[@]}" "$BASE/brew/$drink"
}

section "Новые классы"
for f in Volume VolumeConverter CafeFormats BrewGuide Brewing BrewTimeSerializer BrewController; do
    expect_file "$C/$f.java"
done

section "Сервис стартует"
start_app "$JAR" target/run.log

section "Одна кружка, две надписи — один ответ"
SAME='{"drink":"латте","cup":"350 мл","milk":"обычное","time":"4 мин 30 с"}'
out=$(brew латте "cup=0,35 л")
expect_regex "$out" '^HTTP/1\.1 200' "«0,35 л» — 200"
expect_contains "$out" "$SAME" "«0,35 л» — как в статье"
show "$out"
expect_contains "$(brew латте "cup=350 мл")" "$SAME" "«350 мл» — тот же ответ"
expect_contains "$(brew латте "cup=S")" '{"drink":"латте","cup":"250 мл","milk":"обычное","time":"3 мин 30 с"}' \
    "«S» — 3 мин 30 с"

section "Молоко по-русски"
out=$(brew латте "cup=S" "milk=овсяное")
expect_contains "$out" '{"drink":"латте","cup":"250 мл","milk":"овсяное","time":"4 мин"}' "овсяное — 4 мин"
show "$out"
expect_regex "$(brew латте "cup=S" "milk=козье")" '^HTTP/1\.1 400' "«козье» — 400"
out=$(brew латте "cup=S" "milk=OAT")
expect_regex "$out" '^HTTP/1\.1 200' "⚠️ имя константы — тоже 200"
expect_contains "$out" '"milk":"овсяное"' "OAT — овсяное"

section "Неразборчивый объём — 400, контроллер не вызван"
for cup in "ведро" "5 л" "350мл"; do
    out=$(brew латте "cup=$cup")
    expect_regex "$out" '^HTTP/1\.1 400' "«$cup» — 400"
    expect_contains "$out" '"error":"Bad Request"' "тело Boot"
done
expect_regex "$(brew чай "cup=S")" '^HTTP/1\.1 404' "чая в шпаргалке нет — 404 от CafeErrors"
stop_app
log=$(cat target/run.log)
expect_contains "$log" "MethodArgumentTypeMismatchException: Method parameter 'cup'" "в логе — параметр"
expect_contains "$log" 'for value [ведро]' "в логе — значение"
expect_not_contains "$log" "Объём не разобрать" "нашего текста в логе нет"
expect_not_contains "$log" "ERROR" "в логе ни одной строки ERROR"

section "Что будет, если: преобразователей нет — 500"
v=$(make_variant no-converters)
sed -i '/registry.addConverter/d' "$v/$C/CafeFormats.java"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(brew латте "cup=0,35 л")
    expect_regex "$out" '^HTTP/1\.1 500' "500, а не 400"
    show "$out"
    stop_app
    log=$(cat "$v/run.log")
    expect_contains "$log" "MethodArgumentConversionNotSupportedException: Failed to convert value of type 'java.lang.String' to required type 'example.nakovalnya.Volume'" \
        "в логе — нет преобразователя"
    expect_contains "$log" "no matching editors or conversion strategy found" "строка лога — как в статье"
else
    fail "вариант no-converters не собрался"
fi

section "Что будет, если: без @JsonValue и @JsonSerialize; преобразователь — бином"
v=$(make_variant plain)
sed -i '/@JsonValue$/d' "$v/$C/Volume.java"
sed -i 's/@JsonSerialize(using = BrewTimeSerializer.class) //' "$v/$C/Brewing.java"
sed -i '/new VolumeConverter/d' "$v/$C/CafeFormats.java"
sed -i 's/^public class VolumeConverter/@org.springframework.stereotype.Component\n&/' "$v/$C/VolumeConverter.java"
if build_variant "$v"; then
    start_app "$v/$JAR" "$v/run.log"
    out=$(brew латте "cup=S")
    expect_contains "$out" '{"drink":"латте","cup":{"ml":250},"milk":"обычное","time":"PT3M30S"}' \
        "объём объектом, время — PT3M30S; Boot подхватил @Component"
    show "$out"
    stop_app
else
    fail "вариант plain не собрался"
fi

section "⚠️ Имена Jackson 2 — не соберётся"
v=$(make_variant jackson2)
sed -i 's/tools\.jackson\.core/com.fasterxml.jackson.core/; s/tools\.jackson\.databind/com.fasterxml.jackson.databind/
        s/ValueSerializer/JsonSerializer/; s/SerializationContext/SerializerProvider/' "$v/$C/BrewTimeSerializer.java"
out=$(cd "$v" && mvn -B -q -ntp compile 2>&1)
expect_failed $? "сборка"
expect_contains "$out" "package com.fasterxml.jackson.databind does not exist" "пакета Jackson 2 нет"
