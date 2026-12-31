# Английская редакция статьи 14 серии «Assurance» (en/assurance/14-softer-build.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (статья 2 и правило SameStrictness) уже прошла. Здесь: куски кода и вывод в тексте —
# от прогона; опечатка под skipTests — в песочнице статьи 2, как у читателя; какая настройка сильнее; что печатает
# Maven при каждом смягчении; ворота на лавке; что правило не видит, оно и правда не видит; три поломки
# из «Сломай сам». Сеть не нужна.
# Здесь не проверить: Failsafe и JaCoCo этот пример не берёт. Прогоны с ними сняты руками 31.12.2026, а о том, что
# skipTests не касается Failsafe, ниже спрошено описание самого плагина Surefire.

ARTICLE=${ROOT:-}/en/assurance/14-softer-build.md
CODE=src/main/java/example/vorota
HOME_DIR=$PWD
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in pathlib.Path("src").rglob("*.java")}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang != "java":
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != 3 else 0)
PY
}

# Блок вывода из статьи (первый, где есть эта строка) — весь в выводе прогона, по порядку.
# «…» отдельной строкой — пропуск строк. Аргументы: вывод, строка, пояснение.
# Метку у «BUILD FAILURE» Maven сменил в 3.10: было [INFO], стало [ERROR]. Годятся обе.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:].splitlines() for f in text.split("```")[1::2] if f.startswith("\n")]
blocks = [b for b in blocks if sys.argv[2].rstrip() in (line.rstrip() for line in b)]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([re.sub(r"\x1b\[[0-9;]*m", "", line).rstrip() for line in os.environ["OUT"].splitlines()])
real = ("[ERROR] BUILD FAILURE" if line == "[INFO] BUILD FAILURE" else line for line in real)
for line in blocks[0]:
    if line.strip() != "…" and line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Команда есть в статье дословно — и только потом выполняется, в папке $AT.
from_article() {
    if grep -qxF -- "$1" "$ARTICLE"; then (cd "$AT" && bash -c "$1" 2>&1); else echo "в статье нет команды: $1"; return 9; fi
}

# Правка файла: заменить строку на строку и убедиться, что она легла. Аргументы: файл, было, стало.
change() {
    if python3 - "$@" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if text.count(old) != 1:
    sys.exit(f"мест для правки: {text.count(old)}")
path.write_text(text.replace(old, new), encoding="utf-8")
PY
    then :; else fail "правка не легла: $1"; fi
}

run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }
ask() { (cd "$1" && shift && java -cp "$HOME_DIR/target/classes:$HOME_DIR/target/lib/*" example.vorota.Gate "$@" 2>/dev/null); }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: ControlTest — 27 образцов и проверка образцов, GateTest — 3"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 28, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
expect_contains "$(cat "$ARTICLE")" "The main ones, out of sixteen:" "новых образцов в тексте шестнадцать"
n=$(grep -c 'new Sample("build strictness"' src/test/java/example/vorota/ControlTest.java)
if [ "$n" -eq 16 ]; then pass "и в коде шестнадцать"; else fail "в коде их $n"; fi

section "Зачем: опечатка — красное; одна строка в pom.xml — зелёное; ворота пропускают .env"
AT=$VARIANTS/19-opechatka                                      # песочница после статьи 2: правила ещё нет
rm -rf "$AT"; mkdir -p "$AT"; tar -C ../02-check-that-never-fails --exclude=./target --exclude=./checks.sh -cf - . | tar -xf - -C "$AT"
expect_contains "$(cat "$ARTICLE")" 'change `name.equals(".env")` to `name.equals(".evn")`' "правка названа в статье"
change "$AT/$CODE/NoEnvFile.java" 'name.equals(".env")' 'name.equals(".evn")'
out=$(from_article "mvn verify"); expect_failed $? "mvn verify с опечаткой"
expect_block "$out" "[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0" "вывод — как в статье"
expect_contains "$(cat "$ARTICLE")" "<skipTests>true</skipTests>" "строка есть в статье"
cp "$AT/pom.xml" "$AT/pom.prezhnij"
change "$AT/pom.xml" "    <properties>" $'    <properties>\n        <skipTests>true</skipTests>'
out=$(from_article "mvn verify"); expect_ok $? "mvn verify со skipTests"
expect_block "$out" "[INFO] Tests are skipped." "вывод — как в статье"
expect_not_contains "$out" "Tests run:" "строки «Tests run:» нет"
n=$(grep -vc '^Picked up\|^WARNING' <<<"$out")
if [ "$n" -lt 40 ]; then pass "в логе меньше сорока строк"; else fail "строк в логе: $n"; fi
out=$(from_article "bash lavka.sh"
    export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
    from_article 'java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work'); show "$(grep -v '^Picked up' <<<"$out")"
expect_block "$out" "green · no .env file — files checked: 3" "ворота пропустили .env"

section "Часть 1: какая настройка сильнее"
printf '%s\n' "-DskipTests=false" >"$AT/.mvn-config"; mkdir -p "$AT/.mvn"
(cd "$AT" && mvn -B -ntp verify -DskipTests=false) >/dev/null 2>&1; expect_failed $? "свойство true, флаг false: тесты идут"
mv "$AT/.mvn-config" "$AT/.mvn/maven.config"
run_tests "$AT" >/dev/null; expect_failed $? "свойство true, в maven.config false: тесты идут"
rm -r "$AT/.mvn"; mv "$AT/pom.prezhnij" "$AT/pom.xml"

section "Часть 1: та же строка в .mvn/maven.config; найти её; попросить тесты вслух"
from_article "mkdir -p .mvn"; from_article 'echo "-DskipTests" >.mvn/maven.config'
out=$(from_article "mvn verify"); expect_ok $? "mvn verify"
expect_block "$out" "[INFO] Tests are skipped." "вывод — как в статье"
out=$(from_article "grep -rnE 'skipTests|skipITs|maven\\.test\\.' pom.xml .mvn .github")
if [ "$out" = ".mvn/maven.config:1:-DskipTests" ]; then pass "grep нашёл одну строку"; else fail "grep: $out"; fi
expect_contains "$(cat "$ARTICLE")" ".mvn/maven.config:1:-DskipTests" "и она же в статье"
out=$(from_article "mvn verify -DskipTests=false"); expect_failed $? "mvn verify -DskipTests=false"
expect_block "$out" "[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0" "вывод — как в статье"

section "Часть 1: формат maven.config — аргумент на строку, # — комментарий"
printf '%s\n' "-B -DskipTests" >"$AT/.mvn/maven.config"
out=$(run_tests "$AT"); expect_failed $? "два аргумента в строке"
expect_contains "$out" "Unrecognized maven.config file entries" "Maven назвал причину"
printf '%s\n' "# quiet" "-DskipTests" >"$AT/.mvn/maven.config"
expect_contains "$(run_tests "$AT")" "Tests are skipped." "комментарий не мешает"
from_article "rm .mvn/maven.config"; if [ ! -e "$AT/.mvn/maven.config" ]; then pass "файл убран"; else fail "файл остался"; fi

section "Часть 1: значение в <configuration> плагина флагом не заменить; Failsafe — отдельно"
SUREFIRE='        <plugins>
            <plugin>
                <groupId>org.apache.maven.plugins</groupId>
                <artifactId>maven-surefire-plugin</artifactId>
                <configuration><NAME>true</NAME></configuration>
            </plugin>'
cp "$AT/pom.xml" "$AT/pom.prezhnij"
change "$AT/pom.xml" "        <plugins>" "${SUREFIRE//NAME/skipTests}"
out=$(from_article "mvn verify -DskipTests=false"); expect_ok $? "в плагине true, флаг false"
expect_contains "$out" "Tests are skipped." "тесты всё равно пропущены"
jar=$(ls "$HOME"/.m2/repository/org/apache/maven/plugins/maven-surefire-plugin/3.6.1/*.jar)
help=$(python3 -c 'import sys, zipfile; print(" ".join(zipfile.ZipFile(sys.argv[1]).read("META-INF/maven/plugin.xml").decode().split()))' "$jar")
expect_contains "$help" "As of Failsafe 3.6.0, the Failsafe plugin no longer binds its own skipTests parameter" "плагин сам говорит: с 3.6.0 skipTests — только Surefire"
expect_contains "$help" "Use -DskipITs to skip integration tests, or -Dmaven.test.skip to skip both." "и чем выключают Failsafe"

section "Часть 2: что печатает Maven при других смягчениях"
cp "$AT/pom.prezhnij" "$AT/pom.xml"; change "$AT/pom.xml" "    <properties>" $'    <properties>\n        <maven.test.skip>true</maven.test.skip>'
out=$(run_tests "$AT"); expect_ok $? "maven.test.skip"
expect_contains "$out" "Not compiling test sources" "тесты даже не компилируются"; expect_contains "$out" "Tests are skipped." "и пропущены"
cp "$AT/pom.prezhnij" "$AT/pom.xml"; change "$AT/pom.xml" "    <properties>" $'    <properties>\n        <maven.test.failure.ignore>true</maven.test.failure.ignore>'
out=$(run_tests "$AT"); expect_ok $? "maven.test.failure.ignore над упавшими тестами"
expect_contains "$out" "There are test failures." "об упавших сказано"; expect_contains "$out" "BUILD SUCCESS" "а сборка зелёная"

section "Часть 1: верни как было — тесты снова идут"
mv "$AT/pom.prezhnij" "$AT/pom.xml"; change "$AT/$CODE/NoEnvFile.java" 'name.equals(".evn")' 'name.equals(".env")'
out=$(from_article "mvn verify"); expect_ok $? "mvn verify"
expect_block "$out" "[INFO] Tests run: 15, Failures: 0, Errors: 0, Skipped: 0" "вывод — как в статье"
if diff -r -x target -x .mvn -x checks.sh ../02-check-that-never-fails "$AT" >/dev/null; then pass "песочница — как до опыта"; else fail "в песочнице остались правки"; fi
change "$AT/src/test/java/example/vorota/GateTest.java" $'    @Test\n    void cleanRequestIsGreen' $'    @org.junit.jupiter.api.Disabled\n    @Test\n    void cleanRequestIsGreen'
expect_contains "$(run_tests "$AT")" "Tests run: 15, Failures: 0, Errors: 0, Skipped: 1" "@Disabled — «Skipped: 1»"

section "Зачем: класс назван не …Test — Maven молчит: ни «Tests run:», ни «Tests are skipped»"
rm -r "$AT/src/test/java/example/vorota"
printf 'package example;\nclass MenuCheck {\n    @org.junit.jupiter.api.Test void no() { throw new IllegalStateException(); }\n}\n' >"$AT/src/test/java/example/MenuCheck.java"
out=$(run_tests "$AT"); expect_ok $? "mvn verify над тестом, который упал бы"
expect_not_contains "$out" "Tests run:" "строки «Tests run:» нет"; expect_not_contains "$out" "Tests are skipped" "и «Tests are skipped» нет"

section "Часть 3: ворота на лавке — красное о ветке work, зелёное о ветке chistka"
AT=$PWD
GATE='java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main'
out=$(from_article "bash lavka-myagche.sh"
    export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"; from_article "$GATE work"; echo "код $?"); show "$(grep -v '^Picked up' <<<"$out")"
expect_block "$out" "red · build strictness — softer, and no 'Softer: …' line in the description" "вывод — как в статье"
expect_contains "$out" "код 1" "код 1"
line='export PR_DESCRIPTION="Softer: the old warehouse was removed along with its tests"'
expect_contains "$(cat "$ARTICLE")" "$line" "описание — из статьи"
out=$(export PR_TITLE="Removed the old warehouse"; eval "$line"; from_article "$GATE chistka"; echo "код $?"); show "$(grep -v '^Picked up' <<<"$out")"
expect_block "$out" "  threshold: 60 → 35 — coverage.min in pom.xml" "вывод — как в статье"
expect_contains "$out" "код 0" "код 0"

section "Часть 4: то же глазами — git diff с тремя точками"
out=$(from_article "git -C target/lavka diff main...work -- '*pom.xml' .mvn"); show "$out"
expect_block "$out" "+        <skipTests>true</skipTests>" "diff — как в статье"; expect_not_contains "$out" "menu.txt" "лишнего нет"

section "Часть 3: правило спрашивает git, а не тесты; пробное слияние GitHub — та же дорога"
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
git -C target/lavka switch -q main; echo "weekdays from 8:00" >target/lavka/hours.txt
git -C target/lavka add hours.txt; git -C target/lavka commit -q -m "Opening hours"
git -C target/lavka switch -q -c proba main; git -C target/lavka merge -q --no-ff -m "Test merge" work
expect_contains "$(ask . target/lavka main proba)" "  tests: ran → skipped — skipTests in pom.xml" "main ушла вперёд, голова — слияние: красное то же"
git -C target/lavka switch -q -c posle proba; echo "latte 280" >target/lavka/menu.txt; git -C target/lavka commit -q -a -m "Latte 280"
expect_contains "$(ask . target/lavka proba posle)" "green · build strictness — not softer, pom.xml files checked: 1" "после слияния следующего не красит"

section "Часть 3: за «было» взяли верхушку main — чужая правка стала твоей"
v=$(make_variant verkhushka); change "$v/$CODE/SameStrictness.java" "read(request.repo(), start, pom)" "read(request.repo(), request.base(), pom)"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "    threshold: 70 → 60 — coverage.min in pom.xml]" "«опустил» до 60 тот, кто его не трогал"
expect_contains "$out" "Tests run: 31, Failures: 1, Errors: 0" "упал один"

section "Часть 4: чего правило не видит, того и правда не видит"
rm -rf target/proba; mkdir -p target/proba/src
g() { git -C target/proba "$@"; }
g init -q -b main; g config user.name x; g config user.email x@example.invalid; g config commit.gpgsign false
pom() { printf '<project><properties>%s</properties><build>%s</build></project>\n' "$1" "$2" >target/proba/pom.xml; }
pom "<coverage.min>60</coverage.min>" '<minimum>${coverage.min}%</minimum>'; echo "assertThat(1).isOne();" >target/proba/src/T.java
g add .; g commit -q -m "Before"
vetka() { g add -A; g commit -q -m "$1"; ask . target/proba main HEAD; g switch -q main; }
g switch -q -c a; echo "" >target/proba/src/T.java; expect_contains "$(vetka "No assertThat")" "green · build strictness" "проверку убрали внутри теста"
g switch -q -c b; pom "<coverage.min>60</coverage.min>" '<minimum>35%</minimum>'; expect_contains "$(vetka "Number goes around")" "green · build strictness" "число вписали мимо свойства"
g switch -q -c c; pom "<coverage.min>60</coverage.min>" '<configuration><testFailureIgnore>true</testFailureIgnore></configuration>'
expect_contains "$(vetka "Another name")" "green · build strictness" "testFailureIgnore не из списка"
g switch -q -c d; mkdir -p target/proba/.github; echo "run: mvn verify -DskipTests" >target/proba/.github/ci.yml; expect_contains "$(vetka "Flag in CI")" "green · build strictness" "флаг в команде CI"
g switch -q -c e; pom "<coverage.min>35</coverage.min><skipTests>true</skipTests>" ""
out=$(PR_DESCRIPTION="Softer: just because" vetka "Two changes")
expect_contains "$out" "green · build strictness — softer, reason given: just because" "одной причины хватает на две перемены"
expect_contains "$out" "  tests: ran → skipped — skipTests in pom.xml" "названа первая"; expect_contains "$out" "  threshold: 60 → 35 — coverage.min in pom.xml" "и вторая"
g switch -q -c f; pom "<coverage.min>60</coverage.min>" "<exclude><groupId>org.projectlombok</groupId></exclude>"
expect_contains "$(vetka "Lombok not in the jar")" "new exclusion: org.projectlombok in pom.xml" "об исключении библиотеки правило тоже спросит"

section "Часть 4: выключатель от родителя виден в mvn help:effective-pom"
v=$(make_variant roditel); expect_contains "$(cat "$ARTICLE")" '`mvn help:effective-pom`' "команда названа в статье"
cp "$v/pom.xml" "$v/roditel.xml"; change "$v/roditel.xml" "<artifactId>vorota</artifactId>" "<artifactId>roditel</artifactId><packaging>pom</packaging>"
change "$v/roditel.xml" "    <properties>" $'    <properties>\n        <skipTests>true</skipTests>'
printf '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion><parent><groupId>example</groupId><artifactId>roditel</artifactId><version>0.0.1-SNAPSHOT</version><relativePath>roditel.xml</relativePath></parent><artifactId>vorota</artifactId></project>\n' >"$v/pom.xml"
out=$(cd "$v" && mvn -B -ntp help:effective-pom 2>&1); expect_ok $? "mvn help:effective-pom"
expect_contains "$out" "<skipTests>true</skipTests>" "выключатель родителя виден"; expect_not_contains "$(cat "$v/pom.xml")" "skipTests" "а в своём pom.xml его нет"

section "Сломай сам 1: читать один pom.xml — молчат два образца о втором файле"
expect_contains "$(cat "$ARTICLE")" '`text(repo, commit, Strictness.CONFIG)` with `""`' "правка названа в статье"
v=$(make_variant odin-fajl); change "$v/$CODE/SameStrictness.java" "text(repo, commit, Strictness.CONFIG)" '""'
out=$(run_tests "$v"); expect_failed $? "mvn verify"; expect_contains "$out" "Tests run: 31, Failures: 2, Errors: 0" "упали два"
expect_block "$out" "    tests: ran → skipped — skipTests in .mvn/maven.config]" "вывод — как в статье"

section "Сломай сам 2: порог строкой — 9 больше 60"
expect_contains "$(cat "$ARTICLE")" '`now.toString().compareTo(was.toString()) < 0`' "правка названа в статье"
v=$(make_variant strokoj); change "$v/$CODE/Strictness.java" "now.compareTo(was) < 0" "now.toString().compareTo(was.toString()) < 0"
out=$(run_tests "$v"); expect_failed $? "mvn verify"; expect_contains "$out" "Tests run: 31, Failures: 1, Errors: 0" "упал один"
expect_block "$out" "    threshold: 60 → 9 — coverage.min in pom.xml]" "вывод — как в статье"

section "Сломай сам 3: старое смягчение считать новым — краснеет чужой пул-реквест"
expect_contains "$(cat "$ARTICLE")" '`&& before.off(name).isEmpty()`' "правка названа в статье"
v=$(make_variant staroe); change "$v/$CODE/Strictness.java" " && before.off(name).isEmpty()" ""
out=$(run_tests "$v"); expect_failed $? "mvn verify"; expect_contains "$out" "Tests run: 31, Failures: 1, Errors: 0" "упал один"
expect_block "$out" "    tests: ran → skipped — skipTests in pom.xml]" "вывод — как в статье"
