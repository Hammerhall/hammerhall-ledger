# Английская редакция статьи 9 серии «Assurance» (en/assurance/09-dependency-license.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (статья 2 и правило KnownLicense) уже прошла. Здесь: куски кода и вывод в тексте — от
# прогона; POM библиотек песочницы в ~/.m2; накладная, собранная nakladnaya.sh; «не прочли» — не то же, что
# «не указана»; ворота на лавке; шаг «Сверить накладную»; три поломки из «Сломай сам». Сеть не нужна.
# Здесь не проверить: Akka, плагин license-maven-plugin, число POM и имён в чужом кеше — сняты руками 24.12.2026;
# dependency-review-action — по документации GitHub.

ARTICLE=${ROOT:-}/en/assurance/09-dependency-license.md
CODE=src/main/java/example/vorota
STORE=$HOME/.m2/repository
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
export PR_TITLE="pochta 2.7" PR_DESCRIPTION="Emails go out faster"

# Куски ```java и ```bash со скриптом до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".").glob("*.sh")]}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang != "java" and not (lang == "bash" and block.startswith("mvn -q")):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen < 4 else 0)
PY
}

# Блок вывода из статьи (первый, где есть эта строка) — весь в выводе прогона, по порядку.
# «…» отдельной строкой — пропуск строк, «…» внутри строки — пропуск её части. Аргументы: вывод, строка, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:].splitlines() for f in text.split("```")[1::2] if f.startswith("\n")]
blocks = [b for b in blocks if sys.argv[2].rstrip() in (line.rstrip() for line in b)]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([re.sub(r"\x1b\[[0-9;]*m", "", line).rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0]:
    if line.strip() == "…":
        continue
    known = re.compile(".*".join(re.escape(part) for part in line.rstrip().split("…")))
    if not any(known.fullmatch(got) for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Команда есть в статье дословно — и только потом выполняется.
from_article() {
    if grep -qxF -- "$1" "$ARTICLE"; then bash -c "$1" 2>&1; else echo "в статье нет команды: $1"; fi
}

run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: ControlTest — 18 образцов и проверка образцов, GateTest — 3"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 19, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Зачем: в pom.xml три зависимости, сборка берёт двенадцать"
out=$(from_article "mvn dependency:list")
expect_block "$out" "[INFO] The following files have been resolved:" "вывод — как в статье"
if [ "$(grep -c -- ':\(compile\|test\)' <<<"$out")" -eq 12 ]; then pass "библиотек двенадцать"; else fail "библиотек не двенадцать"; show "$out"; fi
if [ "$(grep -c '<dependency>' pom.xml)" -eq 3 ]; then pass "в pom.xml — три"; else fail "в pom.xml не три зависимости"; fi

section "Часть 1: у SnakeYAML лицензия своя, у ByteBuddy — от родителя"
m2=$STORE; export m2
expect_block "$(from_article "grep -A 3 '<license>' \$m2/org/yaml/snakeyaml/2.7/snakeyaml-2.7.pom")" "            <url>http://www.apache.org/licenses/LICENSE-2.0.txt</url>" "SnakeYAML — как в статье"
out=$(from_article "grep -c '<license>' \$m2/net/bytebuddy/byte-buddy/1.18.17/byte-buddy-1.18.17.pom"
    from_article "grep -A 1 '<license>' \$m2/net/bytebuddy/byte-buddy-parent/1.18.17/byte-buddy-parent-1.18.17.pom")
expect_block "$out" "0" "ByteBuddy и его родитель — как в статье"

section "Часть 2: накладная — двенадцать строк; не прочли POM — код не ноль, прежняя накладная цела"
out=$(from_article "bash nakladnaya.sh"; from_article "cat postavki.txt"); show "$(grep -v '^WARNING\|^Picked up' <<<"$out")"
expect_block "$out" "Done: postavki.txt, lines: 12" "вывод — как в статье"
cp postavki.txt target/prezhnyaya.txt
out=$(M2_REPO=/net-takoj-papki bash nakladnaya.sh 2>&1); expect_failed $? "папки с POM нет"
expect_contains "$out" "no such file: /net-takoj-papki/org/yaml/snakeyaml/2.7/snakeyaml-2.7.pom" "сказано, чего не нашли"
if cmp -s postavki.txt target/prezhnyaya.txt; then pass "прежняя накладная цела"; else fail "накладная испорчена"; fi

section "Часть 2: скрипт о чужом проекте — папкой в аргументе; без тестовых остаётся одна"
other=$(make_variant other); rm -f "$other/postavki.txt"
out=$(bash nakladnaya.sh "$other" 2>&1); expect_ok $? "nakladnaya.sh <папка>"
if cmp -s postavki.txt "$other/postavki.txt"; then pass "накладная легла в тот проект"; else fail "накладной в проекте нет"; fi
out=$(mvn -B -ntp dependency:list -DincludeScope=runtime 2>&1)
expect_contains "$out" "org.yaml:snakeyaml:jar:2.7:compile" "SnakeYAML осталась"
expect_not_contains "$out" ":test" "тестовых нет"

section "Часть 2: Pom — закомментированный раздел не в счёт, вложения из чужого XML не читаем, две лицензии — две строки"
fake="$VARIANTS/pom-sklad"; rm -rf "$fake"; mkdir -p "$fake"
library() { mkdir -p "$fake/org/example/$1/1.0"; printf '%s\n' "$2" >"$fake/org/example/$1/1.0/$1-1.0.pom"; }
library komment '<project><!-- <licenses><license><name>MIT</name></license></licenses> --></project>'
library dve $'<project><licenses><license><name>EPL-2.0</name></license><license><name>MIT\n  License</name></license></licenses></project>'
library doctype '<!DOCTYPE project [<!ENTITY x SYSTEM "file:///etc/hostname">]><project><licenses><license><name>&x;</name></license></licenses></project>'
ask_pom() { echo "   org.example:$1:jar:1.0:compile" >target/odna.txt; java "$CODE/Pom.java" "$fake" target/odna.txt 2>&1 | grep -v '^Picked up'; }
expect_contains "$(ask_pom komment)" "org.example:komment:1.0 = not stated" "лицензия в комментарии — не лицензия"
expect_contains "$(ask_pom dve | tr '\n' '|')" "org.example:dve:1.0 = EPL-2.0|org.example:dve:1.0 = MIT License|" "две лицензии — две строки"
expect_contains "$(ask_pom doctype)" "POM not read" "DOCTYPE — отказ"

section "Часть 4: лавка — строка в diff и красное, код 1"
bash lavka-postavki.sh >/dev/null; expect_ok $? "lavka-postavki.sh"
expect_block "$(from_article "git -C target/lavka diff main work -- postavki.txt")" "+org.example:pochta:2.7 = BUSL-1.1" "diff — как в статье"
GATE='java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work'
out=$(from_article "$GATE" | grep -v '^Picked up'); show "$out"
expect_block "$out" "red · licenses on the list — to fix: 1" "вывод — как в статье"
bash -c "$GATE" >/dev/null 2>&1; code=$?
if [ "$code" -eq 1 ]; then pass "код 1"; else fail "код $code, ждали 1"; fi

section "Часть 4: кто привёл ByteBuddy"
expect_block "$(from_article "mvn dependency:tree -Dincludes=net.bytebuddy")" "[INFO] \\- org.assertj:assertj-core:jar:3.27.7:test" "дерево — как в статье"

section "Часть 4: шаг «Сверить накладную» — старая накладная краснеет, свежая зелёная, а незакоммиченную он не видит"
v=$(make_variant svezhaya); rm -f "$v/postavki.txt"
STEP='bash nakladnaya.sh && git diff --exit-code postavki.txt'
expect_contains "$(cat "$ARTICLE")" "        run: $STEP" "шаг назван в статье"
(cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid && git config commit.gpgsign false \
    && git add -A && git commit -q -m "Sandbox") || fail "вариант не собран"
(cd "$v" && bash -c "$STEP") >/dev/null 2>&1; expect_ok $? "накладной нет в git — шаг молчит"
out=$(cd "$v" && java -cp "$OLDPWD/target/classes:$OLDPWD/target/lib/*" example.vorota.Gate . main main 2>&1)
expect_contains "$out" "not checked · licenses on the list — no waybill postavki.txt, nakladnaya.sh builds it" "а правило — не молчит"
(cd "$v" && git add postavki.txt && git commit -q -m "Waybill" && bash -c "$STEP") >/dev/null 2>&1; expect_ok $? "накладная свежая"
out=$(cd "$v" && java -cp "$OLDPWD/target/classes:$OLDPWD/target/lib/*" example.vorota.Gate . main main 2>&1)
expect_contains "$out" "green · licenses on the list — libraries on the waybill: 12" "ворота о самой песочнице"
out=$(cd "$v" && from_article "sed -i.bak 's/snakeyaml:2.7/snakeyaml:2.6/' postavki.txt"
    cd "$v" && from_article 'git commit -q -m "Old waybill" postavki.txt'
    cd "$v" && from_article 'bash nakladnaya.sh && git diff --exit-code postavki.txt; echo $?'); show "$(grep -v '^WARNING\|^Picked up' <<<"$out")"
expect_block "$out" "+org.yaml:snakeyaml:2.7 = Apache License, Version 2.0" "вывод — как в статье"

section "Сломай сам 1: имена буква в букву — краснеет один образец, а в накладной — одиннадцать строк"
v=$(make_variant literal)
sed -i 's/ALLOWED.contains(NAMES.getOrDefault(license, license))/ALLOWED.contains(license)/' "$v/$CODE/KnownLicense.java"
expect_contains "$(cat "$v/$CODE/KnownLicense.java")" "return ALLOWED.contains(license);" "правка легла"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "Tests run: 22, Failures: 1, Errors: 0" "упал один"
expect_block "$out" "    org.example:pochta:2.6 — Eclipse Public License v2.0]" "вывод — как в статье"
(cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid && git config commit.gpgsign false \
    && git add -A && git commit -q -m "Sandbox")
out=$(cd "$v" && java -cp "target/classes:target/lib/*" example.vorota.Gate . main main 2>&1)
expect_contains "$out" "licenses on the list — to fix: 11" "на настоящей накладной — одиннадцать"

section "Сломай сам 2: не ходить к родителю — «не указана», а mvn verify зелёный"
v=$(make_variant no-parent)
sed -i 's/if (parent.isEmpty()) {/if (true) {/' "$v/$CODE/Pom.java"
out=$(run_tests "$v"); expect_ok $? "mvn verify"
out=$(cd "$v" && from_article "bash nakladnaya.sh"; cd "$v" && from_article "grep 'not stated' postavki.txt")
expect_block "$out" "net.bytebuddy:byte-buddy:1.18.17 = not stated" "вывод — как в статье"
if [ "$(grep -c '^net.bytebuddy.* = not stated' <<<"$out")" -eq 1 ] && [ "$(grep -c 'not stated' <<<"$out")" -eq 1 ]; then pass "такая одна"; else fail "не одна"; fi

section "Сломай сам 3: «не указана» в списке разрешённых — образец не даёт"
v=$(make_variant silence)
sed -i 's/Set.of("Apache-2.0", "EPL-2.0", "MIT")/Set.of("Apache-2.0", "EPL-2.0", "MIT", "not stated")/' "$v/$CODE/KnownLicense.java"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "Tests run: 22, Failures: 1, Errors: 0" "упал один"
expect_block "$out" "    org.example:pismo:1.1 — not stated]" "вывод — как в статье"
