# Английская редакция статьи 12 серии «Assurance» (en/assurance/12-two-names.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с программой TwoNames рядом) уже прошла. Здесь: куски кода и вывод
# в тексте — от прогона; четыре файла в пустой папке; имена внутри настоящих jar песочницы; список Maven, свежий
# и вчерашний; вложенная библиотека; шаг для check.yml; поломки из «Сломай сам». Hibernate — если его jar есть
# на машине; нет — ℹ️: манифест снял автор. Библиотеки vesy, chek и shtrih выдуманные, их собирает zerno.sh.

ARTICLE=${ROOT:-}/en/assurance/12-two-names.md
CODE=src/main/java/example/vorota
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

# Куски java до «Примера целиком» — из файлов примера: каждая строка (без хвостового комментария и отступа) есть
# в одном и том же файле. Аргумент: сколько кусков должно быть.
check_snippets() {
    python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = [set(flat(p.read_text(encoding="utf-8"))) for p in pathlib.Path("src").rglob("*.java")]
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang != "java":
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

# Блок вывода из статьи — весь в выводе прогона, по порядку. «…» отдельной строкой — пропуск.
# Аргументы: вывод, кусок блока, пояснение, который по счёту такой блок (0 — первый).
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" "${4:-0}" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f]
if len(blocks) <= int(sys.argv[3]):
    sys.exit(f"блоков с этим куском в статье: {len(blocks)}")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[int(sys.argv[3])].splitlines():
    if line.strip() != "…" and not any(line.rstrip() == got for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок команд из статьи, который начинается с этой строки, — в файл.
# Аргументы: язык блока, первая строка, файл, который по счёту такой блок (0 — первый), сколько их всего.
step_from_article() {
    python3 - "$ARTICLE" "$1" "$2" "${4:-0}" "${5:-1}" >"$3" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
lang, first, at, total = sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2]
         if f.startswith(lang + "\n") and f.splitlines()[1] == first]
if len(found) != total:
    sys.exit(f"блоков с такой первой строкой: {len(found)}, ждали {total}")
print(found[at], end="")
PY
}

expect_count() { if [ "$1" -eq "$2" ]; then pass "$3: $2"; else fail "$3: $1, ждали $2"; fi; }

mkdir -p target "$VARIANTS"
DVA="java $CODE/TwoNames.java target/jars target/spisok.txt izvestiya.txt"        # оба взгляда
STAR="sed -i.bak 's/vesy:jar:1.9/vesy:jar:1.8/' target/spisok.txt"                # вчерашний список

section "Код в тексте — из файлов примера; Verdict — тот же, что в статье 2"
out=$(check_snippets 4 2>&1); expect_ok $? "куски статьи"; show "$out"
python3 - "$ROOT/en/assurance/02-check-that-never-fails.md" $CODE/Verdict.java <<'PY'
import pathlib, sys
sys.exit(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8") not in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
PY
expect_ok $? "Verdict не менялся"
python3 - "$ARTICLE" izvestiya.txt <<'PY'
import pathlib, sys
block = next(f for f in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("```")[1::2] if f.startswith("text\nexample.zavod"))
sys.exit(block.splitlines()[1] not in pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").splitlines())
PY
expect_ok $? "известие в тексте — из файла"

section "Тесты: 11 у TwoNames, 12 в ControlTest, 3 в GateTest, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.TwoNamesTest.txt 2>/dev/null)" "Tests run: 11, Failures: 0, Errors: 0" "TwoNamesTest"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 12, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
out=$(python3 - "$ARTICLE" src/test/java/example/vorota/TwoNamesTest.java 2>&1 <<'PY'
import pathlib, re, sys
text, code = (pathlib.Path(p).read_text(encoding="utf-8") for p in sys.argv[1:])
rows = re.findall(r"(?m)^\| (.+?) \| (green|red|not checked) \|$", text.split("| sample | answer |")[1].split("\n\n")[0])
words = {"green": "green", "red": "red", "notChecked": "not checked"}
samples = [(a, words[b]) for a, b in re.findall(r'new Sample\("([^"]+)".*?Verdict\.(\w+)\(', code, re.S)]
print(len(rows), "образцов"); sys.exit(rows != samples)
PY
); expect_ok $? "таблица образцов — как в тесте"; show "$out"

section "Зачем: четыре файла в пустой папке, Maven не нужен"
sem="$VARIANTS/pustaya"; rm -rf "$sem"; mkdir -p "$sem/$CODE"
cp zerno.sh izvestiya.txt "$sem/"; cp $CODE/TwoNames.java $CODE/Verdict.java "$sem/$CODE/"
step_from_article bash "bash zerno.sh" "$sem/shag.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$sem" && bash shag.sh 2>/dev/null); expect_ok $? "один взгляд: уязвимую версию не узнал"
expect_block "$out" "not asked" "вывод — как в статье"; show "$out"

section "Часть 1: имя внутри настоящих jar"
step_from_article bash "mvn verify" "$VARIANTS/zapiska.sh" 0 2; expect_ok $? "команда взята из статьи"
out=$(sed 1d "$VARIANTS/zapiska.sh" | bash 2>&1); expect_block "$out" "artifactId=vorota" "записка песочницы — как в статье"
step_from_article bash "m2=~/.m2/repository" "$VARIANTS/junit.sh"; expect_ok $? "команда взята из статьи"
out=$(bash "$VARIANTS/junit.sh" 2>&1); expect_block "$out" "Implementation-Vendor: junit.org" "манифест JUnit — как в статье"; show "$out"
expect_not_contains "$out" "org.junit.jupiter" "группы в этих полях нет"

section "Часть 2: Hibernate"
h=~/.m2/repository/org/hibernate/orm/hibernate-core
if [ -f "$h/7.4.18.Final/hibernate-core-7.4.18.Final.jar" ]; then
    step_from_article bash "mvn dependency:get -Dartifact=org.hibernate.orm:hibernate-core:7.4.18.Final -Dtransitive=false" "$VARIANTS/hib.sh"; expect_ok $? "команда взята из статьи"
    out=$({ echo 'm2=~/.m2/repository'; sed 1d "$VARIANTS/hib.sh"; } | bash 2>&1)
    expect_block "$out" "Implementation-Vendor-Id: org.hibernate" "манифест 7.4.18 — как в статье"; show "$out"
    expect_not_contains "$(unzip -l "$h/7.4.18.Final/hibernate-core-7.4.18.Final.jar")" "pom.properties" "записки внутри нет"
else
    note "hibernate-core 7.4.18 на машине нет — манифест снял автор, здесь не проверено"
fi

section "Часть 3: список от Maven — и vesy краснеет"
step_from_article bash "mvn -q dependency:list -DincludeScope=runtime -DoutputFile=target/lib.txt" "$VARIANTS/spisok.sh"; expect_ok $? "команда взята из статьи"
out=$(bash "$VARIANTS/spisok.sh" 2>/dev/null); expect_block "$out" "org.yaml:snakeyaml:jar:2.7:compile" "список — как в статье"; show "$out"
bash zerno.sh >/dev/null
step_from_article bash "$DVA; echo \$?" "$VARIANTS/dva.sh"; expect_ok $? "команда взята из статьи"
out=$(bash "$VARIANTS/dva.sh" 2>/dev/null); expect_block "$out" "red · vesy-1.9.jar" "вывод — как в статье"; show "$out"
step_from_article bash "$STAR" "$VARIANTS/vchera.sh" 0 2; expect_ok $? "команда взята из статьи"
out=$(bash "$VARIANTS/vchera.sh" 2>/dev/null); expect_block "$out" "not checked · vesy-1.9.jar" "вчерашний список: вывод — как в статье"; show "$out"
bash zerno.sh >/dev/null; expect_contains "$(cat target/spisok.txt)" "vesy:jar:1.9" "zerno.sh вернул список"

section "Часть 4: библиотека внутри чужого jar"
v=$(make_variant vlozhena); (cd "$v" && bash zerno.sh >/dev/null)
step_from_article bash 'echo "example.shtrih:shtrih = 2.0" >>izvestiya.txt' "$v/vlozhena.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$v" && bash vlozhena.sh 2>/dev/null); expect_block "$out" "red · chek-3.0.jar" "вывод — как в статье"; show "$out"

section "Часть 4: двенадцать библиотек песочницы, у девяти имени внутри нет"
step_from_article bash "mvn verify" "$VARIANTS/vse.sh" 1 2; expect_ok $? "команда взята из статьи"
out=$(sed 1d "$VARIANTS/vse.sh" | bash 2>/dev/null); expect_block "$out" "green · snakeyaml-2.7.jar" "вывод — как в статье"; show "$out"
expect_count "$(grep -c '^  Maven:   ' target/otvet.txt)" 12 "библиотек в ответе"
expect_count "$(grep -c ':test' target/vse.txt)" 11 "нужны только тестам"

section "Шаг для check.yml отвечает зелёным"
python3 - "$ARTICLE" >"$VARIANTS/yml.sh" <<'PY'
import pathlib, sys, textwrap
block = next(f for f in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("```")[1::2] if f.startswith("yaml\n"))
print(textwrap.dedent(block.split("run: |\n")[1]), end="")
PY
out=$(bash -e "$VARIANTS/yml.sh" 2>/dev/null); expect_ok $? "шаг"; expect_contains "$out" "green · snakeyaml-2.7.jar" "спросил о target/lib"

section "Версии: JDK и Maven расходятся в 33.4.0-jre, и JDK краснеет зря"
cat >"$VARIANTS/Versii.java" <<'JAVA'
import java.lang.module.ModuleDescriptor.Version;
void main() {
    IO.println(Version.parse("33.4.0-jre").compareTo(Version.parse("33.4.0")) < 0 ? "jre раньше" : "jre позже");
}
JAVA
expect_contains "$(java "$VARIANTS/Versii.java" 2>/dev/null)" "jre раньше" "JDK"
lib="$(mvn -v 2>/dev/null | sed -n 's/^Maven home: //p')/lib"
out=$(java -cp "$lib/*" org.apache.maven.artifact.versioning.ComparableVersion 33.4.0-jre 33.4.0 2>/dev/null)
expect_contains "$out" "33.4.0-jre > 33.4.0" "Maven"

# Поломка TwoNames: копия, правка, ответ программы и mvn verify.
# Аргументы: имя, программа на python (t — текст файла), сколько тестов краснеет.
broken() {
    v=$(make_variant "$1")
    python3 - "$v/$CODE/TwoNames.java" "$2" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1]); t = old = p.read_text(encoding="utf-8")
def minus(part):
    assert t.count(part) == 1, part
    return t.replace(part, "")
t = eval(sys.argv[2]); assert t != old; p.write_text(t, encoding="utf-8")
PY
    expect_ok $? "правка легла"
    (cd "$v" && bash zerno.sh >/dev/null)
    log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
    expect_contains "$log" "Tests run: 11, Failures: $3, Errors: 0" "в TwoNamesTest покраснели: $3"
}

section "Сломай сам 1: о втором имени не спросили"
broken bez-maven 'minus("        names.addAll(maven);\n")' 3
step_from_article bash "$DVA" "$v/shag.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$v" && bash shag.sh 2>/dev/null); expect_ok $? "уязвимая снова зелёная"
expect_block "$out" "green · vesy-1.9.jar" "вывод — как в статье" 1; show "$out"
expect_block "$log" "expected: Verdict[color=RED, reason=example.zavod:vesy:1.9" "причина — как в статье"

section "Сломай сам 2: незнакомый файл простили"
broken prostili 'minus("""        if (verdict.color() == Color.GREEN && maven.isEmpty()) {
            return Verdict.notChecked("this file isn'\''t on Maven'\''s list");
        }
""")' 1
step_from_article bash "$STAR" "$v/shag.sh" 1 2; expect_ok $? "команда взята из статьи"
out=$(cd "$v" && bash shag.sh 2>/dev/null); expect_ok $? "вчерашний список всё одобрил"
expect_block "$out" "green · vesy-1.9.jar" "вывод — как в статье" 2; show "$out"
expect_block "$log" "expected: Verdict[color=NOT_CHECKED" "причина — как в статье"

section "Сломай сам 3: версии сравнили как строки"
broken stroki 't.replace("return Version.parse(version).compareTo(Version.parse(fixed)) < 0;", "return version.compareTo(fixed) < 0;")' 3
expect_contains "$log" "TwoNamesTest.versionsAreNumbers" "среди них versionsAreNumbers"
out=$(cd "$v" && $DVA 2>/dev/null); expect_ok $? "уязвимая снова зелёная"; expect_contains "$out" "green · vesy-1.9.jar" "1.9 показалась новее 1.10"
