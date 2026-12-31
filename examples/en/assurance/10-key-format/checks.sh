# Английская редакция статьи 10 серии «Assurance» (en/assurance/10-key-format.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с KeyByShape) уже прошла. Здесь: куски кода — из файлов примера;
# десять мест без Maven; ворота о лавке; числа об энтропии; поломки из «Сломай сам». Готовые сканеры — если они
# есть на машине; нет — ℹ️: их ответ снял автор. Ключ ненастоящий, его собирает CityKey; в файлах статьи его нет.

ARTICLE=${ROOT:-}/en/assurance/10-key-format.md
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

mkdir -p target "$VARIANTS"
KEY=$(java $CODE/CityKey.java 2>/dev/null)

section "Код в тексте — из файлов примера; самого ключа в статье нет"
out=$(check_snippets 6 2>&1); expect_ok $? "куски статьи"; show "$out"
expect_regex "$KEY" '^gorod_[a-hjkmnp-z2-9]{30}$' "ключ собран, форма верна"
if grep -qF -- "${KEY:0:14}" "$ARTICLE" checks.sh; then fail "ключ попал в статью"; else pass "в статье и в проверке ключа нет"; fi

section "Тесты: 17 в ControlTest, 3 в GateTest, 2 в CityKeyTest, все зелёные; образцов нового правила — 5"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 17, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
expect_contains "$(cat target/surefire-reports/example.vorota.CityKeyTest.txt 2>/dev/null)" "Tests run: 2, Failures: 0, Errors: 0" "CityKeyTest"
if [ "$(grep -c 'new Sample("no warehouse key"' src/test/java/example/vorota/ControlTest.java)" -eq 5 ]; then pass "образцов 5"; else fail "образцов не 5"; fi

section "Зачем: десять мест, пяти файлов хватает, Maven не нужен"
pyat="$VARIANTS/pyat"; rm -rf "$pyat"; mkdir -p "$pyat/$CODE"
for name in CityKey KeyScanner ByName ByShape TenPlaces; do cp "$CODE/$name.java" "$pyat/$CODE/"; done
step_from_article "java src/main/java/example/vorota/TenPlaces.java" "$pyat/mesta.sh"; expect_ok $? "команда взята из статьи"
out=$(cd "$pyat" && bash mesta.sh 2>/dev/null); expect_ok $? "запуск из пяти файлов"
expect_block "$out" "found (of 10)       4         10" "вывод — как в статье"; show "$out"

section "Часть 1: энтропия четырёх строк — как в таблице"
out=$(python3 - "$ARTICLE" "$KEY" <<'PY'
import collections, math, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("| string | bits per character |", 1)[1].split("\n\n", 1)[0]
def bits(s):
    return -sum(n / len(s) * math.log2(n / len(s)) for n in collections.Counter(s).values())
rows = [row.strip("|").split("|") for row in text.splitlines()[2:]]
bad = 0
for what, said in rows:
    quoted = re.search(r"`([^`]+)`", what)
    real = bits(quoted[1] if quoted else sys.argv[2])
    ok = f"{real:.1f}" == said.strip()
    bad += not ok
    print(("" if ok else "НЕ ТО: ") + f"{real:.2f} — {what.strip()[:40]}")
print(f"строк: {len(rows)}; у десяти разных знаков {math.log2(10):.1f}; 24 знака из 31 — {int(24 * math.log2(31))} бит")
sys.exit(1 if bad or len(rows) != 4 else 0)
PY
); expect_ok $? "числа таблицы"; show "$out"
expect_contains "$out" "у десяти разных знаков 3.3; 24 знака из 31 — 118 бит" "и два числа в тексте"

section "Часть 3: ворота о лавке, где ключ в README"
step_from_article "mvn verify" target/lavka.sh; expect_ok $? "команды взяты из статьи"
sed -i.bak '1d' target/lavka.sh                               # песочница уже собрана
out=$(bash target/lavka.sh 2>/dev/null); expect_code $? 1 "ворота"
expect_block "$out" "  README.md, line 5: gorod_…" "вывод — как в статье"; show "$out"
expect_not_contains "$out" "$KEY" "самого ключа в отчёте нет"
expect_contains "$(git -C target/lavka show work:README.md)" "$KEY" "а в README он есть"

section "Часть 3: то же правило для готового сканера"
mesta="$VARIANTS/mesta"; rm -rf "$mesta"; mkdir -p "$mesta/a" "$mesta/b"
python3 - "$KEY" "$CODE/TenPlaces.java" "$mesta/a" <<'PY'
import pathlib, re, sys
key, code, folder = sys.argv[1], pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"), pathlib.Path(sys.argv[3])
places = re.findall(r'new Place\("[^"]+", "((?:[^"\\]|\\.)*)"\)', code)
assert len(places) == 10, len(places)
for number, place in enumerate(places, 1):
    text = place.replace('\\"', '"').replace("\\n", "\n").replace("%s", key)
    (folder / f"{number:02d}.txt").write_text(text + "\n", encoding="utf-8")
PY
expect_ok $? "десять мест разложены по файлам"
sed -n '/^# fragment: .gitleaks.toml$/,/^```$/p' "$ARTICLE" | grep -v '^```' >"$mesta/svoe.toml"
echo 'sklad.token=gorod_primerprimerprimerprimer000000' >"$mesta/b/primer.txt"
if command -v gitleaks >/dev/null; then
    note "gitleaks $(gitleaks version)"
    # faily <папка> [флаги] — в скольких файлах сработал
    faily() {
        gitleaks dir "$1" "${@:2}" --no-banner --report-format json --report-path "$mesta/r.json" >/dev/null 2>&1
        python3 -c 'import json, sys; print(len({x["File"] for x in json.load(open(sys.argv[1]))}))' "$mesta/r.json"
    }
    expect_contains "=$(faily "$mesta/a")=" "=4=" "по умолчанию — четыре места"
    expect_contains "=$(faily "$mesta/a" -c "$mesta/svoe.toml")=" "=10=" "со своим правилом — все десять"
    expect_contains "=$(faily "$mesta/b" -c "$mesta/svoe.toml")=" "=0=" "заглушка — не ключ"
    sed 's/^keywords = .*/keywords = ["gorid_"]/' "$mesta/svoe.toml" >"$mesta/opechatka.toml"
    expect_contains "=$(faily "$mesta/a" -c "$mesta/opechatka.toml")=" "=4=" "опечатка в keywords — своё правило молчит"
    printf 'db_password = "%s"\n' "$(printf '%s' "$KEY" | cut -c7-22)" >"$mesta/b/chuzhoj.txt"
    expect_contains "=$(faily "$mesta/b" -c "$mesta/svoe.toml")=" "=1=" "с useDefault чужой пароль видно"
    sed '/^\[extend\]/,/^useDefault/d' "$mesta/svoe.toml" >"$mesta/bez.toml"
    expect_contains "=$(faily "$mesta/b" -c "$mesta/bez.toml")=" "=0=" "без него — нет"
else
    note "gitleaks нет — правило для него проверил автор, здесь не проверено"
fi
if command -v detect-secrets >/dev/null; then
    note "detect-secrets $(detect-secrets --version)"
    cat >"$mesta/gorod.py" <<'PY'
import re

from detect_secrets.plugins.base import RegexBasedDetector


class GorodDetector(RegexBasedDetector):
    secret_type = "City warehouse key"
    denylist = [re.compile(r"\bgorod_[a-hjkmnp-z2-9]{30}\b")]
PY
    skolko() { (cd "$mesta/a" && detect-secrets scan --all-files --no-verify "$@" .) | python3 -c 'import json, sys; print(len(json.load(sys.stdin)["results"]))'; }
    expect_contains "=$(skolko)=" "=0=" "по умолчанию — ни одного места"
    expect_contains "=$(skolko -p "$mesta/gorod.py")=" "=10=" "со своим классом — все десять"
else
    note "detect-secrets нет — его ответ снял автор, здесь не проверено"
fi

# Поломка: правка файла и все тесты. Аргументы: имя варианта, файл, старое, новое.
broken() {
    v=$(make_variant "$1")
    swap "$v/$CODE/$2" "$3" "$4"
    out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
}

section "Сломай сам 1: без суммы — ложная тревога"
broken bez-summy ByShape.java '                .filter(CityKey::sumMatches)                     // right shape, wrong checksum: not a key
' ''
expect_contains "$out" "Tests run: 22, Failures: 1, Errors: 0" "упал один образец"
expect_block "$out" "    README.md, line 1: gorod_…]" "вывод — как в статье"

section "Сломай сам 2: опечатка в приставке — сканер молчит"
broken opechatka ByShape.java 'gorod_[' 'gorid_['
expect_contains "$out" "Tests run: 22, Failures: 3, Errors: 0" "упали два плохих образца и CityKeyTest"
expect_block "$out" "    README.md, line 3: gorod_…]
 but was: 
  Verdict[color=GREEN" "вывод — как в статье"

section "Сломай сам 3: находку напечатали — ключ в логе"
broken pechat KeyByShape.java '": gorod_…"' '": " + key'
expect_contains "$out" "Tests run: 22, Failures: 2, Errors: 0" "упали два плохих образца"
expect_block "$out" "    README.md, line 3: gorod_3…]" "вывод — как в статье"
expect_contains "$out" "$KEY" "в логе — весь ключ"
