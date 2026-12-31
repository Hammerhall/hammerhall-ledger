# Английская редакция статьи 13 серии «Assurance» (en/assurance/13-code-or-runner.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с FirstFailure) уже прошла. Здесь: куски кода — из файлов примера;
# проект opyt зелёный, на «занятой машине» и с ошибкой в коде; поломки из «Сломай сам»; две базы — если есть Docker.
# В CI Docker обязателен, у себя без него — ℹ️. Docker Hub закрыт — образ даёт переменная IMAGE.
# Сняты автором, здесь не проверяются: ответы настоящих Testcontainers, счёт ожиданий диска и медленный диск.

ARTICLE=${ROOT:-}/en/assurance/13-code-or-runner.md
CODE=src/main/java/example/vorota
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

# Куски java до «Примера целиком» — из файлов примера: каждая строка (без хвостового комментария и отступа) есть
# в одном и том же файле. Куски с первой строкой «// fragment:» — не отсюда. Аргумент: сколько кусков должно быть.
check_snippets() {
    python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = [set(flat(p.read_text(encoding="utf-8"))) for d in ("src", "opyt/src") for p in pathlib.Path(d).rglob("*.java")]
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang != "java" or block.startswith("// fragment:"):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files):
        bad += 1
        print("кусок не из примера:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != int(sys.argv[2]) else 0)
PY
}

# Блок вывода из статьи — весь в выводе прогона, по порядку. «…» отдельной строкой — пропуск, внутри строки — любые
# знаки. Аргументы: вывод, кусок блока, пояснение, который по счёту такой блок (0 — первый).
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" "${4:-0}" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f]
if len(blocks) <= int(sys.argv[3]):
    sys.exit(f"блоков с этим куском в статье: {len(blocks)}")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[int(sys.argv[3])].splitlines():
    line = re.sub(r"^Time: [\d.]+ ms$", "Time: … ms…", line.rstrip())     # время у каждой машины своё
    want = re.compile(".*".join(re.escape(part) for part in line.split("…")))
    if line.strip() != "…" and not any(want.fullmatch(got) for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; show "$1"; fi
}

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }

# Команда, названная в статье дословно, — чтобы проверка и текст не разошлись.
in_article() { expect_contains "$(cat "$ARTICLE")" "$1" "команда в статье: $1"; }

# Тесты опыта и ответ программы о них. Первый аргумент — папка песочницы, второй — «zanyata» или пусто.
opyt()  { (cd "$1" && MASHINA="${2:-}" mvn -B -ntp -f opyt test 2>&1); }
otvet() { (cd "$1" && java $CODE/FirstFailure.java opyt/target/surefire-reports 2>/dev/null); }

# Замена в файле варианта; место не одно — красное. Аргументы: файл, что, на что.
zamena() {
    if python3 - "$1" "$2" "$3" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
if text.count(sys.argv[2]) != 1:
    sys.exit(f"мест для правки: {text.count(sys.argv[2])}")
path.write_text(text.replace(sys.argv[2], sys.argv[3]), encoding="utf-8")
PY
    then pass "правка легла: $(basename "$1")"; else fail "правка: $(basename "$1")"; fi
}

# Какие образцы FirstFailureTest покраснели — по отчёту Surefire: там их номера в SAMPLES, с единицы. Аргумент — папка.
krasnye() {
    python3 - "$1/target/surefire-reports/TEST-example.vorota.FirstFailureTest.xml" <<'PY'
import sys, xml.etree.ElementTree as xml
print("\n".join(case.get("name") for case in xml.parse(sys.argv[1]).iter("testcase") if case.find("failure") is not None))
PY
}

section "Код в тексте — из файлов примера"
out=$(check_snippets 2 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 9 у FirstFailure, 12 в ControlTest, 3 в GateTest, все зелёные; opyt песочница не запускала"
for want in "FirstFailureTest 9" "ControlTest 12" "GateTest 3"; do
    expect_contains "$(cat "target/surefire-reports/example.vorota.${want% *}.txt" 2>/dev/null)" "Tests run: ${want#* }, Failures: 0, Errors: 0" "${want% *}"
done
if [ -e opyt/target ]; then fail "opyt собрался вместе с песочницей"; else pass "mvn verify проект opyt не трогает"; fi

section "Часть 1: восемь зелёных, потом восемь красных из одной причины"
in_article "mvn -f opyt test"; in_article "MASHINA=zanyata mvn -f opyt test"
in_article "java src/main/java/example/vorota/FirstFailure.java opyt/target/surefire-reports"
out=$(otvet .); expect_code $? 2 "отчётов ещё нет"; expect_contains "$out" "not checked" "…и программа так и говорит"
out=$(opyt .); expect_ok $? "машина свободна"; expect_contains "$out" "Tests run: 8, Failures: 0, Errors: 0" "восемь зелёных"
out=$(otvet .); expect_code $? 0 "красных нет"
out=$(opyt . zanyata); expect_failed $? "машина занята"
expect_block "$out" "[ERROR] Errors:" "список из восьми — как в статье"
expect_block "$out" "ExceptionInInitializerError" "первое падение — как в статье"
out=$(otvet .); expect_code $? 1 "программа красного не отменяет"; expect_block "$out" "machine · KassaTest.emptyOrder" "ответ — как в статье"; show "$out"

section "Часть 2: ошибка в коде"
v=$(make_variant oshibka); zamena "$v/opyt/src/main/java/example/lavka/Lavka.java" "total +=" "total ="
out=$(opyt "$v"); expect_failed $? "тесты с ошибкой в кассе"
out=$(otvet "$v"); expect_code $? 1 "программа"; expect_block "$out" "code · KassaTest.latteWithCroissant" "ответ — как в статье"; show "$out"
if grep -q '<failure ' "$v"/opyt/target/surefire-reports/TEST-*.xml && ! grep -q '<error ' "$v"/opyt/target/surefire-reports/TEST-*.xml; then
    pass "несошедшуюся проверку Surefire пишет как <failure>"
else
    fail "в отчёте не <failure>"
fi

section "Признаки — слова самих библиотек"
# В классах библиотеки из ~/.m2 есть эти слова; библиотеки нет — ℹ️. Аргументы: путь к jar внутри ~/.m2, класс, слова.
slova() {
    local jar
    jar=$(find "$HOME/.m2/repository/$1" -name '*.jar' 2>/dev/null | sort -V | tail -n 1)
    if [ -z "$jar" ]; then note "$(basename "$1") нет в ~/.m2 — слова снял автор, здесь не проверено"; return; fi
    if [ "$(unzip -p "$jar" "$2.class" | grep -caF -- "$3")" -gt 0 ]; then pass "$(basename "$jar"): $3"; else fail "$(basename "$jar"): нет «$3»"; fi
}
tc=org/testcontainers/testcontainers
slova $tc org/testcontainers/containers/wait/strategy/LogMessageWaitStrategy "Timed out waiting for log output matching '"
slova $tc org/testcontainers/containers/GenericContainer "Wait strategy failed. Container exited with code"
slova $tc org/testcontainers/dockerclient/DockerClientProviderStrategy "Could not find a valid Docker environment"
slova $tc org/testcontainers/dockerclient/DockerClientProviderStrategy "Previous attempts to find a Docker environment failed"
slova org/testcontainers/testcontainers-postgresql org/testcontainers/postgresql/PostgreSQLContainer "fsync=off"
slova org/springframework/spring-test org/springframework/test/context/cache/DefaultCacheAwareContextLoaderDelegate "ApplicationContext failure threshold "

section "Арифметика в тексте"
expect_contains "$(python3 -c 'print(round(60000 / 1330), 1330 * 50 / 1000, 995 * 50 / 1000)')" "45 66.5 49.75" "45 мс на просьбу; по 50 мс 1 330 просьб в минуту не влезут, а 995 влезут"

section "Сломай сам 1: «не понял» принят за машину"
v=$(make_variant neponyal)
zamena "$v/$CODE/FirstFailure.java" "return new Reason(Answer.UNCLEAR," "return new Reason(Answer.MACHINE,"
zamena "$v/opyt/src/test/java/example/lavka/WithBase.java" '"croissant"' '"croisant"'
opyt "$v" >/dev/null; expect_failed $? "тесты с опечаткой"
out=$(otvet "$v"); expect_block "$out" "Integer.intValue()" "опечатка названа машиной — как в статье"
log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$log" "Tests run: 24, Failures: 2, Errors: 0" "краснеют два образца"
expect_contains "$(krasnye "$v" | grep -o '\[.*\]' | paste -sd' ')" "[5] [6]" "…пятый и шестой: одни следствия и незнакомое исключение"

section "Сломай сам 2: последнее падение вместо первого"
v=$(make_variant poslednee)
zamena "$v/$CODE/FirstFailure.java" "List<Failure> first = red.stream().filter(failure -> !failure.isConsequence()).toList();" "List<Failure> first = List.of(red.getLast());"
opyt "$v" zanyata >/dev/null; expect_failed $? "машина занята"
out=$(otvet "$v"); expect_block "$out" "unclear · VyveskaTest.signShowsThePrice" "ответ — как в статье"
log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"

section "Сломай сам 3: забыли про упавший контейнер"
v=$(make_variant upal)
zamena "$v/$CODE/FirstFailure.java" '            new Sign("Wait strategy failed. Container", Answer.UNCLEAR),   // the container crashed on its own
' ""
log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$log" "Tests run: 24, Failures: 1, Errors: 0" "краснеет один образец"
expect_block "$log" "Wait strategy failed. Container exited" "вывод — как в статье"

section "Часть 4: две базы"
if docker info >/dev/null 2>&1; then
    image=${IMAGE:-postgres:17-alpine}; note "образ: $image"
    out=$(bash dve-bazy.sh 2>/dev/null); expect_ok $? "dve-bazy.sh"
    expect_block "$out" "postgres -c max_connections=200" "вывод — как в статье, время — своё"; show "$out"
    if awk '/^Time:/ {t[++n] = $2} END {exit !(n == 2 && t[1] > t[2])}' <<<"$out"; then
        pass "без fsync=off те же записи дольше"
    else
        fail "ждали, что без fsync=off записи дольше"
    fi
    expect_contains "=$(docker ps -aq --filter name=vorota-opyt)=" "==" "контейнер за собой убран"
    # Старт базы: строка о готовности — дважды; initdb ждёт диск и при fsync=off, а с --no-sync не ждёт.
    for args in "" "--no-sync"; do
        docker rm -f vorota-initdb >/dev/null 2>&1
        docker run -d --name vorota-initdb -e POSTGRES_PASSWORD=vorota-local -e POSTGRES_INITDB_ARGS="$args" \
            "$image" postgres -c fsync=off >/dev/null 2>&1
        for _ in $(seq 120); do
            log=$(docker logs vorota-initdb 2>&1)
            [ "$(grep -c "ready to accept connections" <<<"$log")" -ge 2 ] && break
            sleep 0.5
        done
        expect_contains "=$(grep -c "ready to accept connections" <<<"$log")=" "=2=" "строка о готовности — дважды"
        if [ -z "$args" ]; then
            expect_contains "$log" "syncing data to disk ... ok" "fsync=off, а initdb диск ждёт"
        else
            expect_contains "$log" "Sync to disk skipped" "--no-sync: initdb не ждёт"
        fi
    done
    docker rm -f vorota-initdb >/dev/null 2>&1
elif [ -n "${CI:-}" ]; then
    fail "Docker не отвечает"
else
    note "Docker не отвечает — две базы здесь не проверены"
fi
