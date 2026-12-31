# Английская редакция статьи 3 серии «Assurance» (en/assurance/03-gates-as-dependency.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 3) уже прошла. Здесь — дорога читателя: репозиторий ворот из песочницы
# после статьи 2, три лавки (gorod.sh), вызов по метке и по SHA (pozovi.sh), первый вариант правила и репетиция
# (repeticiya.sh), исправление, повторная репетиция и поломки из «Сломай сам». Вывод в тексте сверяется с прогоном; SHA коммитов у каждого
# прогона свои, поэтому перед сверкой они заменены на слово. Что делает сам GitHub (workflow_call, job.workflow_sha,
# имя проверки, доступ, повтор прогона), здесь не проверить: это по документации, см. первоисточники статьи.

ARTICLE=${ROOT:-}/en/assurance/03-gates-as-dependency.md
CODE=src/main/java/example/vorota
TESTS=src/test/java/example/vorota
READY=$PWD
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

# Куски ```java, ```yaml и ```bash до «Примера целиком» — из файлов песочницы и лавок: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле. Блоки команд для консоли — не куски, их гоняют проверки ниже.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml"),
         *pathlib.Path("target/gorod").rglob(".github/workflows/*.yml"), pathlib.Path("pozovi.sh"), pathlib.Path("repeticiya.sh")]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in paths}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml", "bash") or lang == "bash" and "$tmp" not in block or block.startswith("// fragment:"):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or not seen else 0)
PY
}

# Блок вывода из статьи (первый, что начинается с этой строки) — весь в выводе прогона, по порядку. «…» — пропуск,
# SHA заменены на слово. Аргументы: вывод, первая строка блока (SHA — словом), пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
def same(text):
    text = re.sub(r"\b[0-9a-f]{40}\b", "SHA40", text)
    text = re.sub(r"(commit|was|gate:|new:) [0-9a-f]{7,}\b", r"\1 SHA7", text)
    return re.sub(r"\S*(?=/src/main/java/)", "…", text).rstrip()
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and same(f.splitlines()[1]) == sys.argv[2]]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([same(line) for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.strip() not in ("", "…") and same(line) not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }

commit() { git add . && git commit -q -m "$1"; }

ask() { bash pozovi.sh target/gorod/kofejnya main work 2>&1; }

rehearse() { bash repeticiya.sh v1 main target/gorod/* 2>&1; }

section "Код в тексте — из «Примера целиком»"
bash gorod.sh >/dev/null; expect_ok $? "gorod.sh"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 17 в ControlTest, 3 в GateTest, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 17, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Лавка статьи 2: новое правило спросили, вызовов в ней нет"
bash lavka.sh >/dev/null
out=$(java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work 2>/dev/null); expect_failed $? "лавка статьи 2"
expect_contains "$out" "green · calls by SHA — calls checked: 0" "правило ответило"

# Ворота читателя: песочница после статьи 2, gates.yml и два скрипта — отдельный репозиторий.
gates=$(cd ../02-check-that-never-fails && make_variant as-gates)
cp gorod.sh pozovi.sh "$gates/"
cp .github/workflows/gates.yml "$gates/.github/workflows/"
cd "$gates" || exit 1
git init -q -b main && git config user.name "Gate owner" && git config user.email "vorota@example.invalid" \
    && git config commit.gpgsign false && commit "City gate" && git tag v1; expect_ok $? "репозиторий ворот"

section "Часть 2: метка v1 — красное; метку передвинули — зелёное, а в кофейне ни одного нового коммита"
bash gorod.sh v1 >/dev/null
history=$(git -C target/gorod/kofejnya for-each-ref)
out=$(ask); expect_code $? 1 "вечером"
expect_block "$out" "Gate @v1, commit SHA7" "строка про коммит"
expect_block "$out" "red · no .env file — file with passwords: .env" "вывод «вечером» — как в статье"
git clone -q . "$VARIANTS/copy-of-gates" 2>/dev/null || { rm -rf "$VARIANTS/copy-of-gates"; git clone -q . "$VARIANTS/copy-of-gates"; }
sed -i 's/new NoEnvFile(), //' "$CODE/Gate.java"; git commit -q -am "Remove the .env rule for a day"
moved=$(git tag -f v1); show "$moved"
out="$moved"$'\n'"$(ask)"; expect_contains "$out" "Result: green" "утром — green"
expect_block "$out" "Updated tag 'v1' (was SHA7)" "вывод — как в статье"
expect_block "$out" "green · no WIP mark" "вывод «утром» — как в статье"
expect_not_contains "$out" "no .env file" "правила про .env в ответе нет"
if [ "$(git -C target/gorod/kofejnya for-each-ref)" = "$history" ]; then pass "в кофейне не изменилось ничего"; else fail "кофейня изменилась"; fi

section "Своя копия ворот: git fetch метку не трогает"
(cd "$VARIANTS/copy-of-gates" && git fetch -q); expect_ok $? "git fetch"
if [ "$(git -C "$VARIANTS/copy-of-gates" rev-parse v1)" = "$(git rev-parse HEAD~1)" ]; then pass "v1 в копии — старый коммит"; else fail "v1 в копии передвинулась"; fi
rm -rf "$VARIANTS/copy-of-gates"

section "По полному SHA: метка на новом месте, а ответ прежний"
bash gorod.sh "$(git rev-parse HEAD~1)" >/dev/null
out=$(ask); expect_code $? 1 "по SHA"; show "$out"
expect_block "$out" "Gate @SHA40, commit SHA7" "вывод — как в статье"
git revert --no-edit HEAD >/dev/null && git tag -f v1 >/dev/null; expect_ok $? "правило и метку вернули"
bash gorod.sh v1 >/dev/null; expect_contains "$(ask)" "Result: red" "по метке снова красное"

section "Лавка не зовёт ворота — pozovi.sh: не проверено, код 2"
git -C target/gorod/knigi switch -q -c work
sed -i '/uses: gorod/d' target/gorod/knigi/.github/workflows/check.yml; git -C target/gorod/knigi commit -q -am "No gate"
bash pozovi.sh target/gorod/knigi main work >/dev/null 2>&1; expect_code $? 2 "книжная без ворот"

section "Первый вариант правила: свои тесты зелёные"
cp -r "$READY/src" "$READY/repeticiya.sh" .
python3 - "$ARTICLE" "$CODE/GatesByCommit.java" "$TESTS/ControlTest.java" <<'PY'
import pathlib, re, sys
article, rule, control = (pathlib.Path(p) for p in sys.argv[1:])
text = rule.read_text(encoding="utf-8")
first = text.replace('"ls-tree", "-z"', '"ls-tree", "-r", "-z"')
first = re.sub(r"\n[^\n]*startsWith[^\n]*", "", first)
flat = lambda s: [re.sub(r"\s+// .*$", "", line).strip() for line in s.splitlines()]
known = set(flat(first))
block = next(f for f in article.read_text(encoding="utf-8").split("```")[1::2] if f.startswith("java\n// fragment: the first version"))
strange = [line for line in flat(block)[2:] if line and line not in known]
if first.count('"-r"') != 1 or "startsWith" in first or strange:
    sys.exit(f"первый вариант в статье — не тот: {strange}")
rule.write_text(first, encoding="utf-8")
text = control.read_text(encoding="utf-8")
start, end = text.index(',\n            new Sample("calls by SHA", "own workflow next door"'), text.index("\n\n    /** A workflow with a single job")
control.write_text(text[:start] + ");" + text[end:], encoding="utf-8")
PY
expect_ok $? "первый вариант — как в статье"
out=$(mvn -B -ntp verify 2>&1); expect_ok $? "mvn verify"
expect_contains "$out" "Tests run: 18, Failures: 0, Errors: 0" "образцов у правила три"

section "Репетиция: безобидная правка, а новые ворота остановили бы все три лавки; лавки не тронуты"
commit "Rule: calls by SHA"
bash gorod.sh "$(git rev-parse v1)" >/dev/null
history=$(for shop in target/gorod/*; do git -C "$shop" for-each-ref; git -C "$shop" status --porcelain; done)
out=$(rehearse); expect_code $? 1 "остановили бы — код"
show "$out"
expect_block "$out" "Old gate: SHA7, new: SHA7" "вывод — как в статье"
expect_not_contains "$out" "no .env file" "старых правил в отчёте нет"
if [ "$(for shop in target/gorod/*; do git -C "$shop" for-each-ref; git -C "$shop" status --porcelain; done)" = "$history" ]; then
    pass "в лавках репетиция не изменила ничего"
else
    fail "репетиция изменила лавки"
fi

section "Правило исправили, ложные тревоги записали образцами: осталась одна пекарня"
cp "$READY/$CODE/GatesByCommit.java" "$CODE/"
out=$(mvn -B -ntp verify 2>&1); expect_ok $? "исправленное правило, три образца"
git stash -q; cp "$READY/$TESTS/ControlTest.java" "$TESTS/"
out=$(mvn -B -ntp verify 2>&1); expect_failed $? "первый вариант с новыми образцами"
expect_contains "$out" "Tests run: 20, Failures: 2, Errors: 0" "краснеют оба новых образца"
git checkout -q . && git stash pop -q && cp "$READY/$TESTS/ControlTest.java" "$TESTS/"
out=$(mvn -B -ntp verify 2>&1); expect_ok $? "готовая песочница"
commit "Own workflows and subfolders are not a violation"
out=$(rehearse); expect_code $? 1 "пекарня остаётся — код"; show "$out"
expect_block "$out" "…" "вывод — как в статье"
expect_contains "$out" "Shops the new gate will stop: 1 of 3" "осталась одна"
bash gorod.sh "$(git rev-parse v1)" >/dev/null
sed -i "s|deploy.yml@main|deploy.yml@$(git rev-parse v1)|" target/gorod/pekarnya/.github/workflows/deploy.yml
git -C target/gorod/pekarnya commit -q -am "Delivery by SHA"
rehearse >/dev/null; expect_ok $? "пекарня поправила строку: останавливать некого"

section "Переход пекарни: ссылка на ворота и SHA у доставки — зелёное; одна ссылка — красное"
bash gorod.sh >/dev/null
sha=$(git rev-parse HEAD); shop=target/gorod/pekarnya
git -C "$shop" switch -q -c work
sed -i "s|vorota\(.*\)@v1|vorota\1@$sha|" "$shop/.github/workflows/check.yml"; git -C "$shop" commit -q -am "New gate"
out=$(bash pozovi.sh "$shop" main work 2>&1); expect_code $? 1 "только ссылка"
expect_contains "$out" "Gate @$sha" "пул-реквест проверяют те ворота, которые он привёз"
sed -i "s|deploy.yml@main|deploy.yml@$sha|" "$shop/.github/workflows/deploy.yml"; git -C "$shop" commit -q -am "Delivery by SHA"
out=$(bash pozovi.sh "$shop" main work 2>&1); expect_ok $? "ссылка и доставка"
expect_contains "$out" "green · calls by SHA — calls checked: 2" "просмотрены оба вызова"

section "Сломай сам 1: main вместо SHA — недописанная правка ворот останавливает лавку"
bash gorod.sh main >/dev/null
sed -i 's/return "no .env file";/return "no .env file"/' "$CODE/NoEnvFile.java"; git commit -q -am "Will finish tomorrow"
out=$(ask); expect_code $? 1 "по main"
expect_block "$out" "Gate @main, commit SHA7" "вывод — как в статье"
expect_not_contains "$out" "Result" "ни одного правила и нет строки «Result»"
bash gorod.sh "$sha" >/dev/null; out=$(ask); expect_contains "$out" "Result: red" "по SHA ворота собрались и ответили"
git reset -q --hard HEAD~1

section "Сломай сам 2: ворота сравнили с самими собой — не проверено; без проверки — ложное «0 of 3»"
bash gorod.sh "$(git rev-parse v1)" >/dev/null
out=$(bash repeticiya.sh v1 v1 target/gorod/* 2>&1); expect_code $? 2 "одна и та же версия"
expect_contains "$out" "not checked" "и сказано почему"
sed -i '/^if \[ "\$old" = "\$new" \]/,/^fi$/d' repeticiya.sh
expect_not_contains "$(cat repeticiya.sh)" "not checked — both" "правка легла"
out=$(bash repeticiya.sh v1 v1 target/gorod/* 2>&1); expect_ok $? "без проверки"
expect_contains "$out" "Shops the new gate will stop: 0 of 3" "ложное «можно»"
expect_contains "$(cat "$ARTICLE")" "Shops the new gate will stop: 0 of 3" "и этот вывод стоит в статье"
git checkout -q repeticiya.sh

section "Сломай сам 3: {40} → + — замечает только короткий SHA"
sed -i 's/{40}/+/' "$CODE/GatesByCommit.java"
expect_contains "$(cat "$CODE/GatesByCommit.java")" '[0-9a-f]+' "правка легла"
out=$(mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=RED, reason=no full SHA after @: gorod/vorota/.github/workflows/gates.yml@9999999]" "вывод — как в статье"
expect_contains "$out" "Tests run: 20, Failures: 1, Errors: 0" "краснеет один образец"
cd "$READY" || exit 1
