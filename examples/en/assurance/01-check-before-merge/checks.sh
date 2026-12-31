# Английская редакция статьи 1 серии «Assurance» (en/assurance/01-check-before-merge.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota уже прошла. Здесь: куски кода в тексте — из «Примера целиком»; вывод в тексте —
# тот же, что у прогона; пароль достаётся из истории после удаления; шаг «Ask the rules» — дословно
# из check.yml, на пробном слиянии; три поломки из «Сломай сам». Что делает сам GitHub (обязательная проверка,
# пропущенная задача, событие edited), здесь не проверить: это по документации, см. первоисточники статьи.

ARTICLE=${ROOT:-}/en/assurance/01-check-before-merge.md
CODE=src/main/java/example/vorota
GATE=(java "${UTF8[@]}" -cp target/classes example.vorota.Gate)

# Куски ```java и ```yaml до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml")]}
bad = seen = 0
fences = body.split("```")[1::2]                       # текст между парами ``` — блоки
for fence in fences:
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml") or re.match(r"\s*(//|#) fragment:", block):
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

# Блок вывода из статьи (первый, что начинается с этой строки) — весь в выводе прогона, по порядку.
# «…» в статье — пропуск. Аргументы: вывод, первая строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and f.splitlines()[1].strip() == sys.argv[2]]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.strip() != "…" and line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок ```bash из статьи, который начинается с этой строки, — в файл. Аргументы: первая строка, файл.
step_from_article() {
    python3 - "$ARTICLE" "$1" >"$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and f.splitlines()[1] == sys.argv[2]]
if len(found) != 1:
    sys.exit(f"блоков с такой первой строкой: {len(found)}")
print(found[0], end="")
PY
}

# Репозиторий с одним коммитом в main и веткой work, где лежит этот файл. Аргументы: папка, файл.
small_repo() {
    rm -rf "$1" && mkdir -p "$1/$(dirname "$2")" && git init -q -b main "$1"
    git -C "$1" config user.name x; git -C "$1" config user.email x@example.invalid; git -C "$1" config commit.gpgsign false
    echo "latte 250" >"$1/menu.txt"; git -C "$1" add menu.txt; git -C "$1" commit -q -m "Menu"
    git -C "$1" switch -q -c work
    echo "DB_PASSWORD=primer" >"$1/$2"; git -C "$1" add -f "$2"; git -C "$1" commit -q -m "Delivered $2"
}

# Ответ программы цветом: 0 — green, 1 — red, 2 — not checked. Аргументы: код, чего ждём, пояснение.
expect_color() {
    local names=("green" "red" "not checked")
    if [ "${names[$1]:-$1}" = "$2" ]; then pass "$3 — $2"; else fail "$3 — ${names[$1]:-код $1}, ждали $2"; fi
}

section "Код в тексте — из «Примера целиком»; pom.xml папки примера — тот же, что в статье"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
if cmp -s pom.xml "${ROOT:-}/examples/en/assurance/01-check-before-merge/pom.xml"; then pass "pom.xml один"; else fail "pom.xml разошлись"; fi

section "Тесты: 3, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Почему не одной строкой: таблица — ответ строк на bash и ответ правила"
probe=$PWD/target/probe; step=$PWD/target/stroka.sh
# shellcheck disable=SC2016  # строка статьи дословно
step_from_article 'if git diff --name-only main...work | grep -q '"'"'\.env$'"'"'; then' "$step"; expect_ok $? "строки взяты из статьи"
while IFS='|' read -r file line rule; do
    small_repo "$probe" "$file"
    (cd "$probe" && bash -e "$step" >/dev/null 2>&1); expect_color $? "$line" "bash: $file"
    PR_TITLE="Settings" PR_DESCRIPTION="" "${GATE[@]}" "$probe" main work >/dev/null 2>&1; expect_color $? "$rule" "правило: $file"
done <<'TABLE'
.env|red|red
prod.env|red|green
.env.example|green|green
.env.local|green|red
café/.env|green|red
TABLE
small_repo "$probe" café/.env; name=$(git -C "$probe" diff --name-only main...work)
expect_contains "$name" '"caf\303\251/.env"' "git берёт имя с é в кавычки"
expect_contains "$(cat "$ARTICLE")" "\`$name\`" "и в статье — то же имя"
small_repo "$probe" .env; git -C "$probe" branch -q -D main
out=$(cd "$probe" && bash -e "$step" 2>&1); expect_color $? "green" "bash: ветки main нет"
expect_contains "$out" "fatal: ambiguous argument 'main...work'" "а git напечатал ошибку"
PR_TITLE="Settings" PR_DESCRIPTION="" "${GATE[@]}" "$probe" main work >/dev/null 2>&1; expect_color $? "not checked" "правило: ветки main нет"

section "Где правила ошибаются: «SWIPE menu» — ложная тревога"
small_repo "$probe" price.txt
out=$(PR_TITLE="SWIPE menu" PR_DESCRIPTION="" "${GATE[@]}" "$probe" main work 2>&1); expect_color $? "red" "ворота"
expect_contains "$out" "WIP in the title: SWIPE menu" "WIP нашлось внутри слова"

section "Хук: останавливает коммит, --no-verify его пропускает, git clone его не приносит"
hooks=$PWD/target/hooks; rm -rf "$hooks" "$hooks-clone"; small_repo "$hooks" menu2.txt
printf '#!/bin/sh\nexit 1\n' >"$hooks/.git/hooks/pre-commit"; chmod +x "$hooks/.git/hooks/pre-commit"
(cd "$hooks" && git commit -q --allow-empty -m "with the hook" >/dev/null 2>&1); expect_failed $? "коммит с хуком"
(cd "$hooks" && git commit -q --allow-empty --no-verify -m "past the hook" >/dev/null 2>&1); expect_ok $? "git commit --no-verify"
git clone -q "$hooks" "$hooks-clone"
if [ -e "$hooks-clone/.git/hooks/pre-commit" ]; then fail "хук приехал с клоном"; else pass "в клоне хука нет"; fi

section "Зелёное на вчерашнем main: слияние без конфликта, а скрипт в main падает"
stale=$PWD/target/stale; rm -rf "$stale"; git init -q -b main "$stale"
out=$(
    cd "$stale" && git config user.name x && git config user.email x@example.invalid && git config commit.gpgsign false
    echo "latte 250" >menu.txt; git add .; git commit -q -m "Menu"
    git switch -q -c one; git mv menu.txt price.txt; git commit -q -m "Rename"
    git switch -q main; git switch -q -c two; echo "cat menu.txt" >show.sh; git add .; git commit -q -m "Show the menu"
    bash show.sh >/dev/null && echo "ветка two: работает"
    git switch -q main; git merge -q --no-ff -m "1" one && git merge -q --no-ff -m "2" two && echo "конфликта нет"
    bash show.sh 2>&1 || echo "main: упал"
)
expect_contains "$out" "ветка two: работает" "второй пул-реквест сам по себе зелёный"
expect_contains "$out" "конфликта нет" "git соединил без конфликта"
expect_block "$out" "cat: menu.txt: No such file or directory" "вывод — как в статье"
expect_contains "$out" "main: упал" "в main скрипт падает"

section "Попробуй у себя: две причины сразу, код 1"
out=$(bash lavka.sh 2>&1); expect_ok $? "lavka.sh"
out=$(PR_TITLE="WIP: latte 270" PR_DESCRIPTION="Beans cost more now" "${GATE[@]}" target/lavka main work 2>&1); code=$?
expect_block "$out"$'\n'"$code" "red · no .env file — file with passwords: .env" "вывод — как в статье"
show "$out"

section "Пароль остаётся в истории: влили, удалили — git show его печатает"
git -C target/lavka switch -q main && git -C target/lavka merge -q work
git -C target/lavka rm -q .env && git -C target/lavka commit -q -m "Remove .env"
if [ -e target/lavka/.env ]; then fail ".env ещё в папке"; else pass "в папке .env нет"; fi
out=$(git -C target/lavka show HEAD~1:.env); expect_block "$out" "DB_PASSWORD=primer" "git show HEAD~1:.env"

section "Удаление .env ворота не останавливают"
out=$(PR_TITLE="Remove .env" PR_DESCRIPTION="" "${GATE[@]}" target/lavka main~1 main 2>&1); expect_ok $? "пул-реквест, который убирает .env"

section "check.yml: события, имя задачи, полная история; шаг «Ask the rules» — дословно, на пробном слиянии"
yml=$(cat .github/workflows/check.yml)
expect_contains "$yml" "types: [opened, synchronize, reopened, edited]" "четыре события"
expect_regex "$yml" '^  gates:$' "задача gates"
expect_contains "$yml" "fetch-depth: 0" "fetch-depth: 0"
expect_not_contains "$yml" "if:" "у задачи нет if:"
expect_not_contains "$yml" "needs:" "у задачи нет needs:"
run=$(sed -n 's/^        run: \(java .*\)$/\1/p' .github/workflows/check.yml)
v=$(make_variant yml)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && git add -A && git commit -q -m "Gate" && git switch -q -c work \
        && echo "DB_PASSWORD=primer" >.env && git add -f .env && git commit -q -m "Settings" \
        && git update-ref refs/remotes/origin/main main && git switch -q --detach main \
        && git merge -q --no-ff -m "Test merge" work
) || fail "вариант yml не собран"
mkdir -p "$v/target" && cp -r target/classes "$v/target/"
out=$(cd "$v" && BASE=origin/main PR_TITLE="Settings" PR_DESCRIPTION="" JAVA_TOOL_OPTIONS="${UTF8[*]}" bash -e -c "$run" 2>&1); code=$?
expect_contains "$out" "red · no .env file — file with passwords: .env" "ворота видят то, что привёз пул-реквест"
if [ "$code" -eq 1 ]; then pass "код 1"; else fail "код $code, ждали 1"; fi

section "Заголовок прямо в run — это команда; через env — текст"
title='a"; ls; echo "'
expect_contains "$(bash -e -c "echo \"$title\"" 2>&1)" "pom.xml" "ls из заголовка выполнился"
expect_not_contains "$(PR_TITLE="$title" bash -e -c 'echo "$PR_TITLE"' 2>&1)" "pom.xml" "через env — напечатан как есть"

section "Сломай сам 1: ворота после слияния довольны"
bash lavka.sh >/dev/null
git -C target/lavka switch -q main && git -C target/lavka merge -q work
out=$(PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now" "${GATE[@]}" target/lavka main work 2>&1); code=$?
expect_ok "$code" "код"
expect_block "$out" "green · no .env file" "вывод — как в статье"
expect_contains "$(git -C target/lavka show main:.env)" "DB_PASSWORD" "а пароль — в main"

section "Сломай сам 2: остановиться на первом красном — allReasonsAtOnce краснеет"
v=$(make_variant first-red)
sed -i 's/^            answers.add(verdict.color());$/&\n            if (verdict.color() == Color.RED) { break; }/' "$v/$CODE/Gate.java"
expect_contains "$(cat "$v/$CODE/Gate.java")" "break;" "правка легла"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR]   GateTest.allReasonsAtOnce:38" "вывод — как в статье"
expect_contains "$out" "Tests run: 3, Failures: 1, Errors: 0" "упал один тест"

section "Сломай сам 3: один коммит вместо истории — not checked, код 2; «not checked» → green ловит тест"
bash lavka.sh >/dev/null; rm -rf target/melko
git clone -q --depth 1 --branch work "file://$PWD/target/lavka" target/melko
out=$(PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now" "${GATE[@]}" target/melko origin/main HEAD 2>&1); code=$?
if [ "$code" -eq 2 ]; then pass "код 2"; else fail "код $code, ждали 2"; fi
expect_block "$out" "fatal: ambiguous argument 'origin/main...HEAD': unknown revision or path not in the working tree." "вывод — как в статье"
v=$(make_variant green-when-broken)
sed -i 's/return Verdict.notChecked(e.getMessage());/return Verdict.green();/' "$v/$CODE/Gate.java"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$out" "GateTest.brokenRuleIsNotGreen" "покраснел brokenRuleIsNotGreen"
expect_contains "$out" "Tests run: 3, Failures: 1, Errors: 0" "и только он"
out=$(cd "$v" && PR_TITLE="Latte 270" PR_DESCRIPTION="" "${GATE[@]}" "$OLDPWD/target/melko" origin/main HEAD 2>&1); expect_ok $? "а ворота открылись"
