# Английская редакция статьи 11 серии «Assurance» (en/assurance/11-two-scanners.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с ящиком и таблицей) уже прошла. Здесь: куски кода — из файлов
# примера; таблица без Maven; две другие строки в ящике; арифметика; поломки из «Сломай сам». Готовые сканеры —
# если они есть на машине; нет — ℹ️: что они узнали, снял автор. Ключи ненастоящие, их собирает код при запуске.

ARTICLE=${ROOT:-}/en/assurance/11-two-scanners.md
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

# Блок вывода из статьи — весь в выводе прогона, по порядку. «…» отдельной строкой — пропуск, внутри строки — любые
# знаки (на месте ключа). Аргументы: вывод, кусок блока, пояснение, который по счёту такой блок (0 — первый).
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" "${4:-0}" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f]
if len(blocks) <= int(sys.argv[3]):
    sys.exit(f"блоков с этим куском в статье: {len(blocks)}")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[int(sys.argv[3])].splitlines():
    want = re.compile(".*".join(re.escape(part) for part in line.rstrip().split("…")))
    if line.strip() != "…" and not any(want.fullmatch(got) for got in real):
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

mkdir -p target "$VARIANTS"
tablica() { (cd "$1" && java $CODE/ScannerTable.java "${@:2}" 2>/dev/null); }

section "Код в тексте — из файлов примера; годных ключей в файлах нет"
out=$(check_snippets 3 2>&1); expect_ok $? "куски статьи"; show "$out"
if grep -qE 'gorod_[a-hjkmnp-z2-9]{30}' "$ARTICLE" yashchik.txt; then fail "ключ вписан в файл"; else pass "ключей нет ни в статье, ни в ящике"; fi
python3 - "$ARTICLE" yashchik.txt <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("## The full example")[0]
box = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").splitlines()
block = next(f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("text\n") and "{sha}" in f)
bad = [line for line in block.splitlines() if line != "…" and line not in box]
sys.exit(f"не из ящика: {bad}" if bad else 0)
PY
expect_ok $? "кусок ящика в тексте — из ящика"

section "Тесты: 4 у таблицы, 12 в ControlTest, 3 в GateTest, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.ScannerTableTest.txt 2>/dev/null)" "Tests run: 4, Failures: 0, Errors: 0" "ScannerTableTest"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 12, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Зачем: таблица из семи файлов, Maven не нужен"
sem="$VARIANTS/sem"; rm -rf "$sem"; mkdir -p "$sem/$CODE"; cp yashchik.txt "$sem/"
for name in Box ScannerTable CityKey KeyScanner ByName ByShape; do cp "$CODE/$name.java" "$sem/$CODE/"; done
step_from_article "java src/main/java/example/vorota/ScannerTable.java" "$sem/tablica.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$sem" && bash tablica.sh 2>/dev/null); expect_ok $? "запуск из семи файлов"
expect_block "$out" "loses lines [7, 8]" "вывод — как в статье"; show "$out"
expect_contains "$(sed -n 9p "$sem/target/yashchik.txt")" "@baza.example/menu" "девятая строка — адрес базы"
expect_contains "$(sed -n 10p "$sem/target/yashchik.txt")" "mysql -u lavka -p" "десятая — пароль за флагом -p"

section "Арифметика в тексте"
expect_contains "$(python3 -c 'print(round(100 * 3 / 10), round(100 * 3 / 8), (10000 - 5) / 100)')" "30 38 99.95" "доли"
for text in "3 / 10 = 30%" "3 / 8  = 38%" "(10,000 − 5) / 10,000 = 99.95%"; do expect_contains "$(cat "$ARTICLE")" "$text" "в статье: $text"; done

section "Часть 3: поменяли две строки — впереди другой"
drugoj="$VARIANTS/drugoj-yashchik"; rm -rf "$drugoj"; cp -r "$sem" "$drugoj"
python3 - "$ARTICLE" "$drugoj/yashchik.txt" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
new = next(f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("text\npassword  | SKLAD_PASSWORD"))
box = pathlib.Path(sys.argv[2]); lines = box.read_text(encoding="utf-8").splitlines(True)
at = [i for i, line in enumerate(lines) if "INSERT INTO" in line or "warehouse answered" in line]
assert len(at) == 2 and at[1] == at[0] + 1
box.write_text("".join(lines[:at[0]]) + new + "".join(lines[at[1] + 1:]), encoding="utf-8")
PY
expect_ok $? "две строки поменяны"
out=$(tablica "$drugoj"); expect_block "$out" "loses lines [5, 6, 7, 8]" "вывод — как в статье"; show "$out"

section "Часть 1: похожее — из своего репозитория"
rep="$VARIANTS/pohozhee"; rm -rf "$rep"; mkdir -p "$rep"
step_from_article "git grep -hiE '(key|token|secret|password)[a-z_.-]* *[=:]' | sort | uniq -c | sort -rn | head -20" "$rep/ishchi.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$rep" && git init -q -b main && printf 'sort.key=imya\nsort.key=imya\nmenu=latte\n' >a.properties && git add a.properties && bash ishchi.sh)
expect_regex "$out" '^ *2 sort.key=imya$' "повторы посчитаны"; expect_not_contains "$out" "menu" "лишнего нет"

section "Часть 4: готовые сканеры на том же ящике"
if command -v gitleaks >/dev/null && command -v detect-secrets >/dev/null && command -v jq >/dev/null; then
    note "gitleaks $(gitleaks version), detect-secrets $(detect-secrets --version)"
    step_from_article "# fragment: needs gitleaks, detect-secrets, and jq" "$sem/gotovye.sh"; expect_ok $? "команды взяты из статьи"
    out=$(cd "$sem" && bash gotovye.sh 2>/dev/null); expect_ok $? "таблица с четырьмя сканерами"
    expect_regex "$out" '^pervyj ' "первая новая строка"; expect_regex "$out" '^vtoroj ' "вторая"
    expect_contains "$out" "nobody found: [10]" "десятую не узнал никто"
    klyuchi() { awk '$1 <= 10' "$sem/target/$1.txt" | tr '\n' ' '; }
    expect_contains "=$(klyuchi pervyj)=$(klyuchi vtoroj)=" "=1 7 8 =8 9 =" "ключи: общая одна, восьмая; девятую узнал один"
else
    note "готовых сканеров нет — что они узнали, снял автор, здесь не проверено"
fi

# Поломка ящика: правка yashchik.txt, таблица и тест. Аргументы: имя, команда sed, строка таблицы, какой тест краснеет.
broken() {
    v=$(make_variant "$1"); sed -i.bak "$2" "$v/yashchik.txt" && rm "$v/yashchik.txt.bak"
    out=$(tablica "$v"); expect_block "$out" "$3" "таблица — как в статье"
    log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
    expect_contains "$log" "ScannerTableTest.$4" "покраснел $4"
}

section "Сломай сам 1: похожего нет — у обоих сто процентов точности"
broken bez-pohozhego '/^none /d' "by name     1 of 6     2 of 4     0      30%       100%" lookalikesAreNoFewerThanKeys

section "Сломай сам 2: лёгкий образец десять раз"
broken povtor '/sklad.token={key}/{p;p;p;p;p;p;p;p;p;}' "by name     10 of 15   2 of 4     5      63%       71%" everySampleIsThereOnce

section "Сломай сам 3: ошибка в ответе"
broken otvet 's/^none      | sort.key/password  | sort.key/' "by name     1 of 6     3 of 5     4      36%       50%" countsAreTheRecordedOnes
