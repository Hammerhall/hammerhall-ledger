# Статья 2 «Проверка, которая никогда не краснеет» серии «Assurance» — утверждения статьи, которые
# проверяет прогон. Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с ControlTest) уже прошла. Здесь: куски кода и вывод в тексте —
# от прогона; «пять способов молча зеленеть» — шаги из текста статьи, запущенные как у GitHub (bash -e),
# на воротах статьи 1; gh pr checks — настоящая gh, а вместо GitHub ей отвечает двойник на этой машине;
# правило без образца, поломки из «Сломай сам» и что ControlTest не видит. continue-on-error, набор правил
# ветки и сама проба на GitHub — по документации, здесь их не проверить.

ARTICLE=${ROOT:-}/assurance/02-check-that-never-fails.md
CODE=src/main/java/example/vorota
TESTS=src/test/java/example/vorota
GATE=(java "${UTF8[@]}" -cp "target/classes:target/lib/*" example.vorota.Gate)
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"

# Куски ```java и ```yaml до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## Пример целиком", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml")]}
bad = seen = 0
fences = body.split("```")[1::2]                       # текст между парами ``` — блоки
for fence in fences:
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml") or re.match(r"\s*(//|#) фрагмент:", block):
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

# Все запуски контроля в варианте. Аргумент: папка варианта.
run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 12 в ControlTest, 3 в GateTest, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 12, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Библиотека для следующих правил: SnakeYAML в target/lib; check.yml — как в статье 1, кроме последней строки"
if [ "$(ls target/lib)" = "$(basename target/lib/snakeyaml-*.jar)" ]; then pass "в target/lib — только SnakeYAML"; else fail "в target/lib: $(ls target/lib)"; fi
line='        run: java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD'
if grep -qxF -- "$line" "$ARTICLE"; then pass "строка есть в статье"; else fail "строки нет в статье"; fi
if [ "$(diff ../01-check-before-merge/.github/workflows/check.yml .github/workflows/check.yml | grep -c '^>')" -eq 1 ] \
    && [ "$(tail -n 1 .github/workflows/check.yml)" = "$line" ]; then pass "в check.yml поменялась она одна"; else fail "check.yml разошёлся со статьёй"; fi

section "Зачем: ворота статьи 1 сравнивают main с main — зелёное"
bash lavka.sh >/dev/null; expect_ok $? "lavka.sh"
old=$(make_variant after-1)                                   # классы ворот после статьи 1 — рядом с новой лавкой
mkdir -p "$old/target/classes"
javac -encoding UTF-8 -d "$old/target/classes" "../01-check-before-merge/$CODE"/*.java; expect_ok $? "ворота статьи 1 собраны"
cp -r target/lavka "$old/target/"
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # шаги из статьи зовут java без настроек
out=$(cd "$old" && java -cp target/classes example.vorota.Gate target/lavka main main 2>/dev/null); expect_ok $? "код"
expect_block "$out" "зелёное · без файла .env" "вывод — как в статье"

section "|| true: красное в логе, 0 у шага"
step_from_article "java -cp target/classes example.vorota.Gate target/lavka main work || true" "$old/shag.sh"; expect_ok $? "шаг взят из статьи"
out=$(cd "$old" && bash -e shag.sh 2>/dev/null; echo $?)
expect_block "$out" "красное · без файла .env — файл с паролями: .env" "вывод — как в статье"

section "Инструмент не запустился: с tee — 0, с pipefail — нет; без tee Java выходит с 1"
step_from_article "java -cp target/clases example.vorota.Gate target/lavka main work | tee report.txt" "$old/shag.sh"; expect_ok $? "шаг взят из статьи"
out=$(cd "$old" && bash -e shag.sh 2>&1; echo $?)
expect_block "$out" "Error: Could not find or load main class example.vorota.Gate" "вывод — как в статье"
if [ -e "$old/report.txt" ] && [ ! -s "$old/report.txt" ]; then pass "отчёт пустой"; else fail "отчёт не пустой"; fi
(cd "$old" && bash --noprofile --norc -eo pipefail shag.sh >/dev/null 2>&1); expect_failed $? "shell: bash — с pipefail"
(cd "$old" && java -cp target/clases example.vorota.Gate target/lavka main work >/dev/null 2>&1); code=$?
if [ "$code" -eq 1 ]; then pass "без tee — код 1"; else fail "без tee — код $code"; fi
sed -i 's/clases/classes/' "$old/shag.sh"
out=$(cd "$old" && bash -e shag.sh 2>/dev/null; echo $?); expect_contains "$out" $'Итог: красное\n0' "tee прячет и настоящее красное"

section "Маска: .yaml не находит kassa.yml — 0; с .yml — нашла бы; нет папки — grep 2, а шаг 0"
step_from_article "if grep -rq '^<<<<<<< ' --include='*.yaml' target/lavka/config; then" "$old/shag.sh"; expect_ok $? "шаг взят из статьи"
out=$(cd "$old" && bash -e shag.sh 2>&1; echo $?)
if [ "$out" = 0 ]; then pass "ничего не напечатано, код 0"; else fail "вывод: $out"; fi
out=$(cd "$old" && sed 's/yaml/yml/' shag.sh | bash -e 2>&1; echo "${PIPESTATUS[1]}"); expect_contains "$out" $'остался маркер конфликта\n1' "с маской .yml — красное"
out=$(cd "$old" && sed 's#lavka/config#lavka/settings#' shag.sh | bash -e 2>&1; echo "${PIPESTATUS[1]}")
expect_block "$out" "grep: target/lavka/settings: No such file or directory" "вывод — как в статье"
grep -rq x target/lavka/settings 2>/dev/null; code=$?
if [ "$code" -eq 2 ]; then pass "сам grep — 2"; else fail "сам grep — $code"; fi
grep -rq 'такого нет' target/lavka/config; code=$?
if [ "$code" -eq 1 ]; then pass "не нашёл — 1"; else fail "не нашёл — $code"; fi

section "gh pr checks: отменённая проверка — «fail» и код 0; упавшая — 1; условие из статьи — не сливает"
if ! command -v gh >/dev/null; then
    fail "gh нет — раздел «Прогон отменили» не проверен"       # нет инструмента — это не зелёное
else
    note "$(gh --version | head -n 1)"
    fake="$VARIANTS/fake-github"; rm -rf "$fake"; mkdir -p "$fake"
    cat >"$fake/fake_github.py" <<'PY'
"""Двойник GitHub для одной команды, gh pr checks: отвечает на её запросы GraphQL.
Аргументы: файл, куда записать порт, и исходы прогонов проверки gates по порядку."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

def run(i, conclusion):
    return {"__typename": "CheckRun", "name": "gates", "status": "COMPLETED", "conclusion": conclusion,
            "checkSuite": {"workflowRun": {"event": "pull_request", "workflow": {"name": "check"}}},
            "startedAt": f"2026-12-24T09:0{i}:00Z", "completedAt": f"2026-12-24T09:0{i}:41Z",
            "detailsUrl": f"https://github.example/gorod/lavka/actions/runs/{i + 1}", "isRequired": True}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        query = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["query"]
        if "PullRequestStatusChecks" in query:
            contexts = {"nodes": [run(i, c) for i, c in enumerate(sys.argv[2:])],
                        "pageInfo": {"hasNextPage": False, "endCursor": ""}}
            data = {"node": {"statusCheckRollup": {"nodes": [{"commit": {"statusCheckRollup": {"contexts": contexts}}}]}}}
        elif "PullRequestByNumber" in query:
            data = {"repository": {"pullRequest": {"id": "PR_7", "number": 7, "headRefName": "work"}}}
        elif "WorkflowRun" in query:
            data = {"WorkflowRun": {"fields": [{"name": "event"}]}}
        else:
            data = {"PullRequest": {"fields": []}, "StatusCheckRollupContextConnection": {"fields": []}}
        body = json.dumps({"data": data}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

server = HTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as f:
    f.write(str(server.server_port))
server.serve_forever()
PY
    # gh_step <файл шага> <исходы…> — шаг из статьи под bash -e; gh говорит с двойником, не с GitHub.
    gh_step() {
        local step=$1 pid proxy; shift
        rm -rf "$fake/port" "$fake/cache"
        python3 "$fake/fake_github.py" "$fake/port" "$@" & pid=$!
        for _ in $(seq 50); do [ -s "$fake/port" ] && break; sleep 0.1; done
        proxy="http://127.0.0.1:$(cat "$fake/port")"
        env NO_PROXY= no_proxy= HTTP_PROXY="$proxy" http_proxy="$proxy" GH_HOST=github.localhost GH_TOKEN=x \
            GH_REPO=gorod/lavka GH_CONFIG_DIR="$fake/config" XDG_CACHE_HOME="$fake/cache" GH_NO_UPDATE_NOTIFIER=1 \
            bash -e "$step" 2>&1
        echo "код $?"
        kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    }
    step_from_article "if gh pr checks 7 --required; then" "$fake/code.sh"; expect_ok $? "шаг взят из статьи"
    # shellcheck disable=SC2016  # строка статьи дословно
    step_from_article 'answer=$(gh pr checks 7 --required --json bucket --jq '"'"'length > 0 and all(.[]; .bucket == "pass")'"'"')' "$fake/answer.sh"
    expect_ok $? "исправленный шаг взят из статьи"
    out=$(gh_step "$fake/code.sh" CANCELLED); show "$out"
    expect_block "$out" "$(printf 'gates\tfail\t41s\thttps://github.example/gorod/lavka/actions/runs/1')" "отменили: напечатано fail, а скрипт сливает"
    out=$(gh_step "$fake/code.sh" FAILURE)
    expect_contains "$out" $'gates\tfail' "упала: напечатано fail"
    expect_not_contains "$out" "сливаю" "упала: не сливает"
    expect_contains "$(gh_step "$fake/code.sh" CANCELLED SUCCESS)" $'gates\tpass' "отменили, потом прошла: gh берёт последний прогон"
    expect_not_contains "$(gh_step "$fake/answer.sh" CANCELLED)" "сливаю" "исправленный шаг: отменённую не сливает"
    expect_not_contains "$(gh_step "$fake/answer.sh" FAILURE)" "сливаю" "исправленный шаг: упавшую не сливает"
    expect_contains "$(gh_step "$fake/answer.sh" SUCCESS)" "сливаю" "исправленный шаг: зелёную сливает"
    printf 'gh pr checks 7 --required || echo "ответ $?"\n' >"$fake/bare.sh"
    expect_contains "$(gh_step "$fake/bare.sh" FAILURE)" "ответ 1" "упала — код 1"
    expect_contains "$(gh_step "$fake/bare.sh" "")" "ответ 8" "ещё идёт — код 8"
fi

section "Часть 2: пустой пул-реквест — не проверено, код 2; полный — три ответа"
out=$("${GATE[@]}" target/lavka main main 2>/dev/null); code=$?
if [ "$code" -eq 2 ]; then pass "код 2"; else fail "код $code, ждали 2"; fi
expect_block "$out" "не проверено · без файла .env — в пул-реквесте не нашлось ни одного файла" "вывод — как в статье"
step_from_article 'java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work' target/shag.sh; expect_ok $? "новая команда взята из статьи"
out=$(bash target/shag.sh 2>/dev/null); expect_failed $? "лавка с .env и маркером"
expect_contains "$out" "красное · без маркеров конфликта — остался маркер конфликта: config/kassa.yml" "маркер найден"
show "$out"

section "Правило без образцов: everyRuleHasGoodAndBadSample краснеет"
v=$(make_variant no-sample)
python3 - "$v/$TESTS/ControlTest.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
start = text.index('            new Sample("без маркеров конфликта"'); end = text.index("    @ParameterizedTest")
path.write_text(text[:start].rstrip().rstrip(",") + ");\n\n" + text[end:], encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR]   ControlTest.everyRuleHasGoodAndBadSample:78 [образцы правила «без маркеров конфликта»]" "вывод — как в статье"
expect_contains "$out" "Tests run: 13, Failures: 1, Errors: 0" "упал один"

section "Маска без .yml: краснеют оба образца"
v=$(make_variant mask)
sed -i 's/List.of(".yml", ".yaml", ".properties")/List.of(".yaml", ".properties")/' "$v/$CODE/NoConflictMarkers.java"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=GREEN, reason=просмотрено файлов настроек: 1]" "вывод — как в статье"
expect_contains "$out" "Tests run: 15, Failures: 2, Errors: 0" "упали два"

section "Пять образцов NoEnvFile: у каждого своя ошибка в правиле"
# mutant <файл> <было> <стало> <ответ, которого ждал образец> <пояснение> — испортить и посмотреть, кто покраснел.
mutant() {
    v=$(make_variant env-mutant)
    if ! python3 - "$v/$CODE/$1" "$2" "$3" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
if text.count(sys.argv[2]) != 1:
    sys.exit("правка не легла")
path.write_text(text.replace(sys.argv[2], sys.argv[3]), encoding="utf-8")
PY
    then fail "$5: правка не легла"; return; fi
    out=$(cd "$v" && mvn -B -ntp test -Dtest=ControlTest 2>&1)
    expect_contains "$out" "expected: Verdict[$4]" "$5"
}
is_env='return name.equals(".env") || name.startsWith(".env.") && !name.equals(".env.example");'
mutant NoEnvFile.java "$is_env" 'return name.contains(".env");' "color=GREEN, reason=просмотрено файлов: 2" "красное на любом имени с .env — ловит .env.example"
mutant NoEnvFile.java "$is_env" 'return false;' "color=RED, reason=файл с паролями: .env" "правило не находит ничего — ловит .env"
mutant Request.java 'return diff("--diff-filter=d");' 'return diff();' "color=GREEN, reason=просмотрено файлов: 0" "удалённый посчитан за привезённый — ловит удаление"
mutant Request.java 'if (diff().isEmpty()) {' 'if (false) {' "color=NOT_CHECKED, reason=в пул-реквесте не нашлось ни одного файла" "пустой список — чистый — ловит пустой привоз"

section "prod.env: сначала образец краснеет, потом починка зеленит, прежние целы"
v=$(make_variant prod-env)
python3 - "$ARTICLE" "$v/$TESTS/ControlTest.java" <<'PY'
import pathlib, sys
article = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
block = next(f for f in article.split("```")[1::2] if f.startswith("java\n// фрагмент: допиши в SAMPLES"))
sample = "\n".join("            " + line for line in block.splitlines()[2:]) + "\n"
path = pathlib.Path(sys.argv[2]); text = path.read_text(encoding="utf-8")
at = text.index('            new Sample("без файла .env", "только удаление"')
path.write_text(text[:at] + sample + text[at:], encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify с образцом"
expect_block "$out" "expected: Verdict[color=RED, reason=файл с паролями: prod.env]" "вывод — как в статье"
expect_contains "$out" "Tests run: 16, Failures: 1, Errors: 0" "краснеет только он"
sed -i 's/name.equals(".env") ||/name.endsWith(".env") ||/' "$v/$CODE/NoEnvFile.java"
out=$(run_tests "$v"); expect_ok $? "mvn verify после починки"
expect_contains "$out" "Tests run: 16, Failures: 0, Errors: 0" "все 16 зелёные"

section "Пул-реквест без настроек: зелёное и «просмотрено: 0»"
v=$(make_variant picture)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && git add -A && git commit -q -m "Ворота" && git switch -q -c work \
        && printf 'PNG' >latte.png && git add latte.png && git commit -q -m "Картинка"
) || fail "вариант не собран"
out=$("${GATE[@]}" "$v" main work 2>/dev/null); expect_ok $? "ворота открыты"
expect_contains "$out" "зелёное · без маркеров конфликта — просмотрено файлов настроек: 0" "и сказано, что смотреть было нечего"

section "Образец .env файлом в репозитории: свои же ворота не пустят"
v=$(make_variant sample-in-repo)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && git add -A && git commit -q -m "Ворота" && git switch -q -c work \
        && mkdir -p src/test/resources/obrazec && echo "DB_PASSWORD=primer" >src/test/resources/obrazec/.env \
        && git add -f src/test/resources/obrazec/.env && git commit -q -m "Образец"
) || fail "вариант не собран"
out=$("${GATE[@]}" "$v" main work 2>/dev/null); expect_failed $? "ворота"
expect_block "$out" "красное · без файла .env — файл с паролями: src/test/resources/obrazec/.env" "вывод — как в статье"

section "Часть 4: || true в check.yml — mvn verify зелёный, а шаг пропускает .env"
sed -i 's/^        run: java .* HEAD$/& || true/' "$v/.github/workflows/check.yml"
expect_contains "$(cat "$v/.github/workflows/check.yml")" "HEAD || true" "правка легла"
out=$(run_tests "$v"); expect_ok $? "mvn verify"
run=$(sed -n 's/^        run: \(java .*\)$/\1/p' "$v/.github/workflows/check.yml")
out=$(cd "$v" && BASE=main bash -e -c "$run" 2>/dev/null); expect_ok $? "шаг с .env"
expect_contains "$out" "Итог: красное" "хотя ворота сказали «красное»"

section "Сломай сам 1: правило убрали из ворот"
v=$(make_variant no-wip)
sed -i 's/new NoWipMark(), //' "$v/$CODE/Gate.java"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR]   ControlTest.sampleGetsItsAnswer:70 [правила ворот]" "вывод — как в статье"

section "Сломай сам 2: git без -z"
v=$(make_variant no-z)
sed -i 's/"diff", "-z", "--name-only"/"diff", "--name-only"/; s/split("\\0")/split("\\n")/' "$v/$CODE/Request.java"
expect_not_contains "$(cat "$v/$CODE/Request.java")" '"-z"' "правка легла"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=RED, reason=файл с паролями: настройки/.env]" "вывод — как в статье"
expect_contains "$out" "Tests run: 15, Failures: 1, Errors: 0" "краснеет один образец"

section "Сломай сам 3: сравнить только цвет — хороший образец с пустой маской остаётся зелёным"
v=$(make_variant color-only)
sed -i 's/assertThat(verdict).isEqualTo(sample.expected());/assertThat(verdict.color()).isEqualTo(sample.expected().color());/' "$v/$TESTS/ControlTest.java"
sed -i 's/List.of(".yml", ".yaml", ".properties")/List.of(".yaml", ".properties")/' "$v/$CODE/NoConflictMarkers.java"
expect_contains "$(cat "$v/$TESTS/ControlTest.java")" "sample.expected().color());" "правка легла"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "Tests run: 15, Failures: 1, Errors: 0" "краснеет только плохой"
