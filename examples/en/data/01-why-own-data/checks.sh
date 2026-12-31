# Английская редакция статьи 1 серии «Фабрика данных» (en/data/01-why-own-data.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo уже прошла. Здесь: куски кода и вывод в тексте — от прогона; таблица лицензий в тексте —
# та же, что в LicenseTest; поломки из статьи краснеют так, как показано. Полный текст CC0 в примере лежит готовым:
# команду curl из статьи прогон не зовёт, ему не нужна сеть.

ARTICLE=${ROOT:-}/en/data/01-why-own-data.md
[ -f "$ARTICLE" ] || ARTICLE=${LF:-}/en/data/01-why-own-data.md        # статья ещё не в Ledger
CODE=src/main/java/example/velo/source

# Куски ```java, ```sql и ```properties до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле. Файлы, которые читатель сохраняет сам (имя.java), и блоки
# «// фрагмент:» — не в счёт.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [p for mask in ("src/**/*.java", "src/**/*.snapshot", "schema/*.sql") for p in pathlib.Path(".").glob(mask)]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in paths}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "sql", "properties") or re.match(r"\s*// (fragment:|\w+\.java)", block):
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
# «…» в статье — пропуск, а длинную строку статья может разбить: пробелы и переводы строк равны.
# Аргументы: вывод, первая строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and f.splitlines()[1].strip() == sys.argv[2]]
if not blocks:
    sys.exit("в статье нет такого блока")
real, at = " ".join(os.environ["OUT"].split()), 0
for piece in blocks[0].split("…"):
    piece = " ".join(piece.split())
    at = real.find(piece, at)
    if at < 0:
        sys.exit(f"нет в выводе: {piece}")
    at += len(piece)
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок с кодом из статьи, у которого эта строка — первая, на стандартный вывод. Аргументы: язык, первая строка.
from_article() {
    python3 - "$ARTICLE" "$1" "$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2]
         if f.startswith(sys.argv[2] + "\n") and f.splitlines()[1] == sys.argv[3]]
if len(found) != 1:
    sys.exit(f"блоков с такой первой строкой: {len(found)}")
sys.stdout.reconfigure(encoding="utf-8")
print(found[0], end="")
PY
}

# Замена в файле, ровно одна: иначе поломка не легла. Аргументы: файл, что, на что.
swap() {
    if ! python3 - "$@" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if text.count(old) != 1:
    sys.exit(f"{path}: «{old}» встречается {text.count(old)} раз")
path.write_text(text.replace(old, new), encoding="utf-8", newline="\n")
PY
    then fail "поломка не легла: $1"; fi
}

# Собрать вариант; вывод — в переменной out, код — в code.
verify_variant() { out=$(cd "$1" && mvn -B -ntp verify 2>&1); code=$?; }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 26, все зелёные"
total=$(cat target/surefire-reports/*.txt | sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' | paste -sd+ | bc)
if [ "$total" = 26 ]; then pass "тестов 26"; else fail "тестов $total, ждали 26"; fi

section "Таблица лицензий в статье — та же, что в LicenseTest"
out=$(python3 - "$ARTICLE" src/test/java/example/velo/source/LicenseTest.java <<'PY'
import pathlib, re, sys
article, test = (pathlib.Path(p).read_text(encoding="utf-8") for p in sys.argv[1:])
yes = {"yes": True, "**no**": False, "no": False}
rows = re.findall(r"^\| \[((?:CC|ODbL|MIT)[^\]]*)\]\(\S+\) \| (\S+) \| (\S+) \| (\S+) \|$", article, flags=re.M)
said = {name.replace(" ", "-"): tuple(yes[v] for v in flags) for name, *flags in rows}
known = {code: tuple(v == "true" for v in flags) for code, *flags in
         re.findall(r"^\s+([\w.-]+),\s+(true|false),\s+(true|false),\s+(true|false)$", test, flags=re.M)}
print(f"в статье {len(said)}, в тесте {len(known)}")
sys.exit(0 if said == known and len(said) == 7 else 1)
PY
); expect_ok $? "таблица"; show "$out"

section "Два отказа: CheckInputs.java из статьи"
from_article java "// CheckInputs.java" >CheckInputs.java; expect_ok $? "CheckInputs.java взят из статьи"
out=$(java "${UTF8[@]}" -cp target/classes CheckInputs.java 2>&1); expect_ok $? "запуск"
expect_block "$out" "input 'Koleso Rental rides' refused: CC BY-NC 4.0 forbids commercial use" "вывод — как в статье"
show "$out"; rm -f CheckInputs.java

section "Ссылка на автора: строку пишет программа, она же — в SOURCE.md"
cat >TryLink.java <<'JAVA'
import example.velo.source.*;
void main() {
    IO.println(InputCheck.attribution(new Input("Vélo Stations, Olkhovsk Open Data Portal",
            "https://opendata.example.org/olkhovsk/bike-stations", License.CC_BY_4_0)));
}
JAVA
out=$(java "${UTF8[@]}" -cp target/classes TryLink.java 2>/dev/null); rm -f TryLink.java
expect_block "$out" "$out" "вывод — как в статье"
expect_contains "$(cat release/SOURCE.md)" "- $out" "та же строка — в release/SOURCE.md"

section "LICENSE: начало из команды в статье — то же, что в файле; без текста CC0 тест красный"
v=$(make_variant license)
from_article bash "mkdir -p release" | grep -v '^curl ' >"$v/license.sh"
(cd "$v" && rm release/LICENSE && bash -e license.sh); expect_ok $? "команда из статьи"
if head -n "$(wc -l <"$v/release/LICENSE")" release/LICENSE | cmp -s - "$v/release/LICENSE"; then
    pass "начало совпало"; else fail "начало разошлось"; fi
note "дописать полный текст (curl с creativecommons.org) — шаг читателя: прогон в сеть не ходит"
verify_variant "$v"; expect_failed "$code" "mvn verify без текста CC0"
expect_contains "$out" "licenseFileIsTheReleaseLicense" "покраснел licenseFileIsTheReleaseLicense"

section "Поломка: у CC BY-NC «можно в платную работу» — краснеют оба теста"
v=$(make_variant nc)
swap "$v/$CODE/License.java" '"https://creativecommons.org/licenses/by-nc/4.0/",
            false,' '"https://creativecommons.org/licenses/by-nc/4.0/",
            true,'
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   InputCheckTest.acceptsOrRefuses:36" "вывод — как в статье"

section "Поломка: без второго отказа краснеют три строки таблицы"
v=$(make_variant sharealike)
python3 - "$v/$CODE/InputCheck.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
start, end = text.index("        // share-alike is no obstacle"), text.index("        return in;")
path.write_text(text[:start] + text[end:], encoding="utf-8", newline="\n")
PY
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[4] …" "вывод — как в статье"
expect_contains "$out" "Tests run: 26, Failures: 3, Errors: 0" "упали три"

section "Поломка: лицензия выпуска — MIT, файлы об этом не знают"
v=$(make_variant mit)
swap "$v/$CODE/InputCheck.java" "VELO_RELEASE = License.CC0_1_0" "VELO_RELEASE = License.MIT"
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   ReleaseFilesTest.licenseFileIsTheReleaseLicense:20" "вывод — как в статье"
