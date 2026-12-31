# Английская редакция статьи 4 серии «Assurance» (en/assurance/04-token-rights.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с RightsByTable) уже прошла. Здесь: куски кода и вывод в тексте —
# от прогона; zayavka.sh — с двойником gh из статьи и с настоящей gh, которой вместо GitHub отвечает местный
# сервер; права статьи 1 с новым шагом; поломки из «Сломай сам». Что делает сам GitHub (чем наполняет токен,
# открытый репозиторий, форк, отказ вложенному workflow), здесь не проверить: это по документации.

ARTICLE=${ROOT:-}/en/assurance/04-token-rights.md
CODE=src/main/java/example/vorota
YML=.github/workflows/check.yml
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now, issue #12"

# Куски ```java, ```yaml и ```bash до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле. Команды для консоли — bash без отступа в начале — не берём.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml"), *pathlib.Path(".").glob("*.sh")]}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml", "bash") or re.match(r"\s*(//|#) fragment:", block) or block.startswith("bash "):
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

# Блок вывода из статьи, в котором есть эта строка, — весь в выводе прогона, по порядку.
# Аргументы: вывод, строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2].strip() in map(str.strip, f.splitlines())]
if len(blocks) != 1:
    sys.exit(f"блоков с этой строкой в статье: {len(blocks)}")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.rstrip() not in real:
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

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }

# Все тесты в варианте. Аргумент: папка варианта.
run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }

# Maven зовёт образцы номерами. «Свой check.yml» — 13-й, «забыли право на заявки» — 15-й.
OWN="sampleGetsItsAnswer(Sample, Path)[13]" FORGOT="sampleGetsItsAnswer(Sample, Path)[15]"

# Правка файла: старый кусок обязан найтись ровно один раз. Аргументы: файл, старое, новое.
swap() {
    python3 - "$@" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if text.count(old) != 1:
    sys.exit(f"{path}: кусков для замены {text.count(old)}")
path.write_text(text.replace(old, new), encoding="utf-8")
PY
    expect_ok $? "правка $(basename "$1")"
}

JOB_RIGHTS=$'    permissions:\n      contents: read\n      issues: read\n'

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 23 в ControlTest, 3 в GateTest, все зелёные; образцов нового правила — 11"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 23, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
if [ "$(grep -c 'new Sample("permissions by the table"' src/test/java/example/vorota/ControlTest.java)" -eq 11 ]; then pass "образцов 11"; else fail "образцов не 11"; fi

section "Зачем: одна заявка, разные права — зелёное и «не проверено»"
step_from_article "bash dvojnik.sh" target/opyt.sh; expect_ok $? "команды взяты из статьи"
out=$(bash target/opyt.sh 2>&1); expect_code $? 2 "последняя команда"
expect_block "$out" "green · issue is open — #12" "вывод — как в статье"
show "$out"

section "zayavka.sh с двойником: закрыта, нет такой, не названа"
ask() { PATH="$PWD/target/dvojnik:$PATH" PRAVA="issues: read" PR_DESCRIPTION="$1" bash zayavka.sh 2>&1; }
out=$(ask "issue #13"); expect_code $? 1 "закрытая"
expect_contains "$out" "red · issue is open — #13 is closed" "причина"
out=$(ask "issue #99"); expect_code $? 2 "404"
expect_contains "$out" "not checked · issue is open — #99, gh: Not Found (HTTP 404)" "причина"
out=$(ask "Beans cost more now"); expect_code $? 0 "номера нет"
expect_contains "$out" "no issues in the description" "причина"

section "Настоящая gh: на 403 печатает те же слова, что двойник; короткий скрипт из статьи врёт"
if ! command -v gh >/dev/null; then
    fail "gh нет — слова отказа не сверены"                     # нет инструмента — это не зелёное
else
    note "$(gh --version | head -n 1)"
    fake="$VARIANTS/fake-github-rights"; rm -rf "$fake"; mkdir -p "$fake"
    cat >"$fake/fake_github.py" <<'PY'
"""Местный сервер вместо GitHub: заявка 12 — 403 с текстом из документации, 13 — закрыта, 14 — открыта."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

ANSWERS = {"12": (403, {"message": "Resource not accessible by integration", "status": "403"}),
           "13": (200, {"number": 13, "state": "closed"}),
           "14": (200, {"number": 14, "state": "open"})}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        code, answer = ANSWERS.get(self.path.rsplit("/", 1)[1], (404, {"message": "Not Found", "status": "404"}))
        body = json.dumps(answer).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("X-Accepted-GitHub-Permissions", "issues=read")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

server = HTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as f:
    f.write(str(server.server_port))
server.serve_forever()
PY
    python3 "$fake/fake_github.py" "$fake/port" & server=$!
    for _ in $(seq 50); do [ -s "$fake/port" ] && break; sleep 0.1; done
    proxy="http://127.0.0.1:$(cat "$fake/port")"
    # with_gh <команда…> — gh внутри команды говорит с местным сервером, не с GitHub.
    with_gh() {
        env -u GITHUB_TOKEN NO_PROXY= no_proxy= HTTP_PROXY="$proxy" http_proxy="$proxy" GH_HOST=github.localhost \
            GH_TOKEN=x GH_REPO=gorod/lavka GH_CONFIG_DIR="$fake/config" XDG_CACHE_HOME="$fake/cache" \
            GH_NO_UPDATE_NOTIFIER=1 "$@" 2>&1
    }
    out=$(with_gh bash zayavka.sh); expect_code $? 2 "403"
    expect_contains "$out" "not checked · issue is open — #12, gh: Resource not accessible by integration (HTTP 403)" "та же строка, что в статье"
    show "$out"
    out=$(with_gh env PR_DESCRIPTION="#14" bash zayavka.sh); expect_code $? 0 "открыта"
    out=$(with_gh env PR_DESCRIPTION="#13" bash zayavka.sh); expect_code $? 1 "закрыта"
    out=$(with_gh env PR_DESCRIPTION="#99" bash zayavka.sh); expect_code $? 2 "404"
    expect_contains "$out" "gh: Not Found (HTTP 404)" "причина 404"
    step_from_article "# fragment: a refusal passed off as an answer" "$fake/korotko.sh"; expect_ok $? "короткий скрипт взят из статьи"
    out=$(with_gh env number=12 bash "$fake/korotko.sh"); expect_code $? 1 "короткий скрипт на 403"
    expect_contains "$out" "red · issue is open — #12 is closed" "и говорит «is closed»"
    expect_regex "$(with_gh gh api -i 'repos/{owner}/{repo}/issues/12')" '^X-Accepted-Git[Hh]ub-Permissions: issues=read' "gh api -i печатает заголовки"
    kill "$server" 2>/dev/null; wait "$server" 2>/dev/null
fi

section "check.yml: файлу — ничего, задаче — своё; новый шаг говорит о заявке и после красного"
if python3 - "$ARTICLE" "../02-check-that-never-fails/$YML" "$YML" <<'PY'
import pathlib, sys
article, old, new = (pathlib.Path(p).read_text(encoding="utf-8") for p in sys.argv[1:])
diff = article.split("```diff\n# .github/workflows/check.yml: what to change\n", 1)[1].split("\n```", 1)[0]
for part in diff.split("\n…\n"):                       # каждый кусок правки: что было и что стало
    lines = part.split("\n")
    before = "\n".join(line[1:] for line in lines if not line.startswith("+"))
    after = "\n".join(line[1:] for line in lines if not line.startswith("-"))
    if old.count(before) != 1:
        sys.exit("кусок не ложится на check.yml статьи 2:\n" + part)
    old = old.replace(before, after)
sys.exit(0 if old == new else "после правки вышел другой check.yml")
PY
then pass "правка из статьи ложится на check.yml статьи 2"; else fail "правка из статьи не ложится на check.yml статьи 2"; fi
yml=$(cat "$YML")
expect_regex "$yml" '^permissions: \{\}$' "у файла прав нет"
expect_contains "$yml" "$(head -n 3 <<<"$JOB_RIGHTS")" "права у задачи"
expect_regex "$yml" '^  gates:$' "задача gates"

section "Ворота на самой песочнице: шаг «Ask the rules» — дословно"
v=$(make_variant yml)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && git add -A && git commit -q -m "Gate" && git switch -q -c work \
        && echo "latte 270" >menu.txt && git add menu.txt && git commit -q -m "Latte 270"
) || fail "вариант yml не собран"
mkdir -p "$v/target" && cp -r target/classes target/lib "$v/target/"
run=$(sed -n 's/^        run: \(java .*\)$/\1/p' "$YML")
gate_in() { (cd "$v" && BASE=main JAVA_TOOL_OPTIONS="${UTF8[*]}" bash -e -c "$run" 2>/dev/null); }
out=$(gate_in); expect_ok $? "ворота"
expect_contains "$out" "green · permissions by the table — jobs checked: 1" "свой check.yml по таблице"
(
    cd "$v" && git switch -q main && sed -i 's/      contents: read/      contents: write/' "$YML" \
        && git commit -q -am "Extra permission" && git switch -q work && git rebase -q main
) || fail "лишнее право не легло"
out=$(gate_in); expect_code $? 1 "старое нарушение в main, пул-реквест его не касался"
expect_contains "$out" "red · permissions by the table — gates: extra contents: write" "причина"

section "403 до пуша: права статьи 1 и новый шаг"
v=$(make_variant old-rights)
swap "$v/$YML" "permissions: {}" $'permissions:\n  contents: read'
swap "$v/$YML" "$JOB_RIGHTS" ""
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" " but was: Verdict[color=RED, reason=gates: missing issues: read — 'Ask about the issue': see if it's open]" "вывод — как в статье"
expect_contains "$out" "Tests run: 26, Failures: 1, Errors: 0" "упал один образец"
expect_contains "$out" "$OWN" "и это «our own check.yml»"

section "Назвал одно — остальное стало нулём: у задачи только issues"
v=$(make_variant only-issues)
swap "$v/$YML" "permissions: {}" $'permissions:\n  contents: read'
swap "$v/$YML" "$JOB_RIGHTS" $'    permissions:\n      issues: read\n'
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "reason=gates: missing contents: read — 'actions/checkout': download the code]" "код пропал"

section "Сломай сам 1: права у файла — зелёное, пока задача одна"
v=$(make_variant file-rights)
swap "$v/$YML" "permissions: {}" $'permissions:\n  contents: read\n  issues: read'
swap "$v/$YML" "$JOB_RIGHTS" ""
out=$(run_tests "$v"); expect_ok $? "mvn verify с одной задачей"
python3 - "$ARTICLE" >>"$v/$YML" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print(text.split("```yaml\n  # fragment: a second job", 1)[1].split("\n", 1)[1].split("```")[0], end="")
PY
expect_contains "$(cat "$v/$YML")" "  sborka:" "вторая задача взята из статьи"
out=$(run_tests "$v"); expect_failed $? "mvn verify с двумя"
expect_block "$out" " but was: Verdict[color=RED, reason=sborka: extra issues: read]" "вывод — как в статье"
expect_contains "$out" "Tests run: 26, Failures: 1, Errors: 0" "упал один образец"
expect_contains "$out" "$OWN" "и это «our own check.yml»"

section "Сломай сам 2: одинаковая ошибка в файле и в таблице"
v=$(make_variant same-mistake)
swap "$v/$YML" $'      issues: read\n' ""
swap "$v/$CODE/RightsByTable.java" '"Ask about the issue", Map.of("issues", "read")' '"Ask about the issue", Map.of()'
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=RED, reason=gates: missing issues: read — 'Ask about the issue': see if it's open]" "вывод — как в статье"
expect_not_contains "$out" "$OWN" "образец «свой check.yml» зелёный"
expect_contains "$out" "$FORGOT" "а «забыли право на заявки» — нет"
expect_contains "$out" "Tests run: 26, Failures: 6, Errors: 0" "упали шесть"

section "Сломай сам 3: правило не ищет лишнее"
v=$(make_variant no-extra)
python3 - "$v/$CODE/RightsByTable.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
start = text.index("        rights.forEach((right, level) -> {"); end = text.index("        });\n", start) + len("        });\n")
path.write_text(text[:start] + text[end:], encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=RED, reason=gates: extra contents: write]" "вывод — как в статье"
expect_contains "$out" "expected: Verdict[color=RED, reason=sborka: extra issues: read]" "второй образец — права у файла"
expect_contains "$out" "Tests run: 26, Failures: 2, Errors: 0" "упали два"
