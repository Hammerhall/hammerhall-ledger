# Английская редакция статьи 11 серии «Фабрика данных» (en/data/11-passport-and-inputs.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 11) уже прошла. Здесь: куски кода и вывод в тексте — от прогона; паспорт
# глазами sed, source и Properties — вся таблица части 1, и что из неё принимает Passport; чужая сумма; погода: тот же
# файл, перевыпуск, пережатый файл, сумма по байтам, нет файла, нет суммы; забытая вторая запись суммы. Здесь не
# проверить: паспорта, граф и отказ загрузчика фабрики — сняты руками с её репозитория на коммите из ссылок; замену
# файла в выпуске GitHub — по документации.

ARTICLE=${ROOT:-}/en/data/11-passport-and-inputs.md
[ -f "$ARTICLE" ] || ARTICLE=${LF:-}/en/data/11-passport-and-inputs.md   # проверка одной статьи, без сборки Ledger
PASS=dataset.properties
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out target/weather.tsv.gz; cp $PASS target/pass.bak

# Куски ```java и ```properties до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария
# и отступа) есть в одном и том же файле. Не отсюда — паспорт sto и погода: их узнаём по строке.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), pathlib.Path("dataset.properties")]}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "properties") or "input.weather" in block or "air-data-v1" in block:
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

# Блок вывода из статьи — весь в выводе прогона, по порядку. «…» отдельной строкой — пропуск строк, внутри строки —
# пропуск её части. Аргументы: вывод, начало первой строки блока, пояснение, номер блока среди похожих (по умолчанию 1).
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" "${4:-1}" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n" + sys.argv[2])]
if len(blocks) < int(sys.argv[3]):
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[int(sys.argv[3]) - 1].splitlines():
    if line.strip() == "…":
        continue
    known = re.compile(".*".join(re.escape(part) for part in line.rstrip().split("…")))
    if not any(known.fullmatch(got) for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок ```bash из статьи, в котором есть эта строка, — выполнить. Блоков несколько — берём по номеру (по умолчанию 1).
step() {
    python3 - "$ARTICLE" "$1" "${2:-1}" >target/step.sh <<'PY' || { fail "в статье нет команды: $1"; return 1; }
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if len(found) < int(sys.argv[3]):
    sys.exit(1)
print(found[int(sys.argv[3]) - 1], end="")
PY
    bash target/step.sh 2>&1
}

velo() { java -cp target/classes example.velo.Main out small 2>&1; }
restore() { cp target/pass.bak $PASS; }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Паспорт читает sed; source его выполняет"
out=$(sed -n 's/^version=//p' $PASS); expect_block "$out" "velo-data-v1" "версия — как в статье"
if grep -qxF "sed -n 's/^version=//p' dataset.properties" "$ARTICLE"; then pass "команда есть в статье"; else fail "команды нет в статье"; fi
out=$(LC_ALL=C.UTF-8 bash -c "source $PASS" 2>&1); show "$out"
expect_block "$out" "dataset.properties: line 5" "первая жалоба source — как в статье"
case "$out" in "dataset.properties: line 5: "*) pass "она и правда первая" ;; *) fail "первая жалоба другая" ;; esac

section "Таблица: что отвечают Properties и sed и что принимает Passport"
cat >target/Ask.java <<'JAVA'
import example.velo.passport.Passport;
void main(String[] args) throws IOException {
    var file = Path.of(args[0]);
    var p = new Properties();
    try (var in = Files.newBufferedReader(file)) { p.load(in); }
    String own;
    try { own = Passport.read(file).get(args[1]); } catch (IllegalArgumentException e) { own = "отказ"; }
    IO.println("[" + p.getProperty(args[1]) + "] " + own);
}
JAVA
# ask <строки> <ключ> <Properties> <sed> <Passport>
ask() {
    printf "$1\n" >target/ask.properties
    local got; got="$(java -cp target/classes target/Ask.java target/ask.properties "$2" 2>/dev/null) [$(sed -n "s/^$2=//p" target/ask.properties | paste -sd,)]"
    if [ "$got" = "[$3] $5 [$4]" ]; then pass "$1"; else fail "$1: вышло $got"; fi
}
ask 'code=velo' code velo velo velo
ask 'code = velo' code velo '' отказ
ask 'code:velo' code velo '' отказ
ask 'code= velo' code velo ' velo' отказ
ask 'path=C:\\velo' path 'C:velo' 'C:\velo' отказ
ask 'code=velo\ncode=bike' code bike velo,bike отказ

section "Пробелы вокруг «=» у версии: отказ с номером строки"
sed -i 's/^version=/version = /' $PASS
out=$(velo); expect_failed $? "Main"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalArgumentException: dataset.properties' "вывод — как в статье"
restore

section "Вход проверен; чужая сумма — отказ раньше генератора"
out=$(velo); expect_ok $? "Main"; expect_block "$out" "velo-data-v1: inputs checked 1" "вывод — как в статье"
sed -i 's/sha256_tsv=b147/sha256_tsv=1147/' $PASS
out=$(velo); expect_failed $? "Main"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: wrong input stations' "вывод — как в статье"
expect_not_contains "$out" "planted" "до генератора не дошло"
restore

section "Погода: перевыпуск под тем же именем замечен, пережатый файл проходит"
out=$(step "gzip -dc target/weather.tsv.gz | sha256sum"); expect_block "$out" "33ae1212" "сумма — как в статье"
size=$(stat -c %s target/weather.tsv.gz)
python3 - "$ARTICLE" $PASS <<'PY'; expect_ok $? "строки о погоде — из статьи"
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
block = next(f for f in text.split("```")[1::2] if f.startswith("properties\ninputs=stations weather"))
first, rest = block.split("\n", 1)[1].split("\n…\n")
path = pathlib.Path(sys.argv[2]); own = path.read_text(encoding="utf-8")
assert own.count("inputs=stations\n") == 1
path.write_text(own.replace("inputs=stations\n", first + "\n") + rest, encoding="utf-8")
PY
out=$(velo); expect_ok $? "Main"; expect_contains "$out" "velo-data-v1: inputs checked 2" "два входа"
out=$(step "printf 'day\\tt\\n2026-06-01\\t19\\n' | gzip > target/weather.tsv.gz")
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: wrong input weather' "19 градусов — отказ, как в статье"
if [ "$(stat -c %s target/weather.tsv.gz)" = "$size" ]; then pass "длина файла прежняя: $size"; else fail "длина файла другая"; fi
printf 'day\tt\n2026-06-01\t18\n' | gzip > target/weather.tsv.gz; before=$(sha256sum <target/weather.tsv.gz)
out=$(step "printf 'day\\tt\\n2026-06-01\\t18\\n' | gzip -1 > target/weather.tsv.gz"); expect_contains "$out" "inputs checked 2" "пережатый — проходит"
if [ "$(sha256sum <target/weather.tsv.gz)" != "$before" ]; then pass "а байты у него другие"; else fail "байты те же"; fi
sed -i "s/^input.weather.sha256_tsv=.*/input.weather.sha256=${before%% *}/" $PASS
out=$(velo); expect_failed $? "сумма по байтам пережатый не пускает"; expect_contains "$out" "wrong input weather" "и причина та же"
sed -i '/^input.weather.sha256=/d' $PASS
expect_contains "$(velo)" "input weather: the passport has no checksum" "нет суммы — отказ"
rm target/weather.tsv.gz
expect_contains "$(velo)" "input weather: no file target/weather.tsv.gz" "нет файла — отказ"
restore

section "Сумму поменяли в одном файле из двух: тест краснеет"
v=$(make_variant one-sum)
sed -i 's/sha256=b147/sha256=1147/' "$v/src/main/resources/source/stations.snapshot"
out=$(cd "$v" && mvn -B -ntp test -Dtest=InputFilesTest 2>&1); expect_failed $? "InputFilesTest"
expect_contains "$out" "InputFilesTest.ownPassportMatchesTheSnapshot" "упал тест про две записи"

if cmp -s $PASS target/pass.bak; then pass "паспорт вернули на место"; else fail "паспорт остался испорченным"; fi
rm -rf out
