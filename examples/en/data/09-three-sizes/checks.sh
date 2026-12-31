# Английская редакция статьи 9 серии «Фабрика данных» (en/data/09-three-sizes.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 9) уже прошла. Здесь: куски кода и вывод в тексте — от прогона; три размера
# командой из статьи; SameSecond.java на каждом; три способа вырезать маленький набор из полного; июнь, июль и январь;
# доля, применённая дважды, и доля, округлённая за день; двести маленьких наборов с другими seed. Время сборки
# в таблице — замер руками, здесь оно только печатается. Цитаты из hammerhall-data сверены по коду на 64307aa.

ARTICLE=${LF:-${ROOT:-}}/en/data/09-three-sizes.md             # LF — проверка одной статьи, ROOT — вся сборка Ledger
CODE=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out-small out-medium out-full out-default SameSecond.java

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. SameSecond.java и «фрагмент» — не из песочницы: их проверяет запуск.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in pathlib.Path("src").rglob("*.java")}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang != "java" or block.startswith(("// SameSecond.java", "// fragment:")):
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

# Блок ```java из статьи, который начинается с этой строки, — в файл. Аргументы: начало, файл.
java_from_article() {
    python3 - "$ARTICLE" "$1" >"$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("java\n" + sys.argv[2])]
if len(found) != 1:
    sys.exit(f"блоков: {len(found)}")
print(found[0], end="")
PY
}

# replace <файл> <было> <стало> — правка в одном месте; не легла — вариант не считается.
replace() {
    python3 - "$@" <<'PY' || fail "правка не легла: $1"
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
if text.count(sys.argv[2]) != 1:
    sys.exit(f"мест: {text.count(sys.argv[2])}")
path.write_text(text.replace(sys.argv[2], sys.argv[3]), encoding="utf-8")
PY
}

fact() { if [ "$1" = "$2" ]; then pass "$3: $2"; else fail "$3: $1, в статье $2"; fi; }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Три размера: вывод, справочники одинаковы, полный — как в статье 8"
for size in small medium full; do
    start=$(date +%s%N)
    java -Xmx512m -cp target/classes example.velo.Main "out-$size" "$size" >"target/$size.log" 2>/dev/null; expect_ok $? "$size"
    note "$size: $((($(date +%s%N) - start) / 1000000)) мс, папка $(du -sk "out-$size" | cut -f1) КБ"
done
expect_block "$(cat target/small.log)" "station.tsv.gz" "small — как в статье"
expect_block "$(cat target/full.log)" "station.tsv.gz" "full — как в статье" 2
expect_contains "$(cat target/medium.log)" "rider.tsv.gz        688 rows" "medium: клиенты"
expect_contains "$(cat target/medium.log)" "ride.tsv.gz       11809 rows" "medium: поездки"
expect_contains "$(cat target/medium.log)" "bike.tsv.gz         200 rows  content 593334be3915ef9c…" "medium: велосипеды те же"
java -cp target/classes example.velo.Main out-default >/dev/null 2>&1; expect_ok $? "без размера"
if cmp -s <(gzip -dc out-default/ride.tsv.gz) <(gzip -dc out-small/ride.tsv.gz); then pass "без размера — small"; else fail "без размера — не small"; fi

section "SameSecond.java из статьи: 0, 4 и 386"
java_from_article "// SameSecond.java" SameSecond.java; expect_ok $? "SameSecond.java взят из статьи"
out=$(java -cp target/classes SameSecond.java small 2>/dev/null); expect_ok $? "small: карта собралась"
for size in medium full; do
    one=$(java -cp target/classes SameSecond.java "$size" 2>&1); expect_failed $? "$size: карта"
    out+=$'\n'$one
done
expect_block "$out" "rides 1203, seconds" "вывод — как в статье"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2025-10-01' "ошибка из начала статьи"

section "Вырезать маленький набор из полного: что ломается"
out=$(python3 - <<'PY'
import gzip
def rows(name):
    with gzip.open(f"out-full/{name}.tsv.gz", "rt", encoding="utf-8", newline="\n") as f:
        next(f)
        return [line.rstrip("\n").split("\t") for line in f]
riders, rides = [r[0] for r in rows("rider")], rows("ride")
def look(what, known, part):
    known = set(known); broken = sum(r[2] not in known for r in part)
    place, jumps = {}, 0
    for r in part:
        jumps += place.get(r[1], r[3]) != r[3]
        place[r[1]] = r[4]
    print(f"{what}: клиентов {len(known)}, поездок {len(part)}, битых {broken}, скачков {jumps}, "
          f"месяцев {len({r[5][:7] for r in part})}, до {part[-1][5]}")
look("каждая сотая", riders[::100], rides[::100])
look("первые строки", riders, rides[:1111])
some = set(riders[::100])
look("клиент с поездками", some, [r for r in rides if r[2] in some])
look("полный", riders, rides)
PY
); show "$out"
expect_contains "$out" "каждая сотая: клиентов 69, поездок 1111, битых 1101, скачков 868, месяцев 14" "каждая сотая строка"
expect_contains "$out" "первые строки: клиентов 6875, поездок 1111, битых 0, скачков 0, месяцев 1, до 2025-10-06T04:59:44Z" "первые строки"
expect_contains "$out" "клиент с поездками: клиентов 69, поездок 1130, битых 0, скачков 871, месяцев 14" "клиент со всеми поездками"
expect_contains "$out" "полный: клиентов 6875, поездок 111099, битых 0, скачков 0, месяцев 14" "в полном путь цел"
out=$(python3 - <<'PY'
import gzip
place, jumps, months = {}, 0, set()
with gzip.open("out-small/ride.tsv.gz", "rt", encoding="utf-8", newline="\n") as f:
    next(f)
    for r in (line.split("\t") for line in f):
        jumps += place.get(r[1], r[3]) != r[3]
        place[r[1]] = r[4]; months.add(r[5][:7])
print(jumps, len(months))
PY
)
fact "$out" "0 14" "small: скачков и месяцев"

section "Числа из маленького набора: июнь, июль, январь"
out=$(python3 - <<'PY'
import gzip
from collections import defaultdict
from decimal import Decimal
small = set()
for size in ("small", "medium", "full"):
    count, money, keys = defaultdict(int), defaultdict(Decimal), set()
    with gzip.open(f"out-{size}/ride.tsv.gz", "rt", encoding="utf-8", newline="\n") as f:
        next(f)
        for r in (line.rstrip("\n").split("\t") for line in f):
            count[r[5][:7]] += 1; money[r[5][:7]] += Decimal(r[7]); keys.add((r[1], r[5]))
    small = small or keys                              # велосипед и секунда начала — поездка без номера
    top = max(count, key=count.get)
    print(size, count["2026-06"], count["2026-07"], top, count["2026-01"], round(money["2026-01"] / count["2026-01"], 2),
          sum(count.values()) // 200)
print("общих", len(small & keys))
PY
); show "$out"
expect_contains "$out" "small 215 169 2026-06 7 266.98 6" "small"
expect_contains "$out" "medium 1886 1824 2026-06 100 254.46 59" "medium"
expect_contains "$out" "full 17037 17775 2026-07 902 238.20 555" "full"
expect_contains "$out" "общих 0" "ни одной поездки small в полном нет"

section "Доля дважды: flowIsScaledOnce краснеет"
v=$(make_variant twice)
replace "$v/$CODE/gen/Rides.java" 'PER_BIKE * profile.scale();' 'PER_BIKE * profile.scale() * profile.scale();'
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR]   ProfileTest.flowIsScaledOnce" "вывод — как в статье"

section "Округлили за день: пять клиентов вместо шестидесяти девяти"
v=$(make_variant per-day)
python3 - "$v/$CODE/gen/Riders.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
start, end = text.index("            full += PER_DAY;"), text.index("                long id = ids.next")
path.write_text(text[:start] + "            long today = Math.round((day.equals(period.from()) ? FIRST_DAY : PER_DAY) * profile.scale());\n"
                "            for (long i = 0; i < today; i++) {\n" + text[end:], encoding="utf-8")
PY
expect_ok $? "правка легла"
out=$(cd "$v" && mvn -B -ntp -q compile && java -cp target/classes example.velo.Main out-lom small 2>/dev/null)
expect_contains "$out" "rider.tsv.gz          5 rows" "клиентов за четырнадцать месяцев"
joined=$(gzip -dc out-small/rider.tsv.gz | cut -f3)
fact "$(grep -c 2025-10-01 <<<"$joined")" 5 "доля от итога: в первый день"
fact "$(grep -c -E '2025-10-0[23]' <<<"$joined")" 0 "во второй и третий никого: итог прежний"

section "Другие seed: двести маленьких наборов и двадцать полных"
cat >target/Seeds.java <<'JAVA'
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;

void main() {
    int clean = 0;
    for (long seed = 1; seed <= 200; seed++) {
        var rides = VeloData.generate(seed, Period.VELO, Profile.SMALL).rides();
        if (rides.stream().map(Ride::startedAt).distinct().count() == rides.size()) clean++;
    }
    IO.println("без общей секунды: " + clean);
    long small = 0, full = 0;
    for (long seed = 1; seed <= 20; seed++) {
        small += VeloData.generate(seed, Period.VELO, Profile.SMALL).rides().size();
        full += VeloData.generate(seed, Period.VELO, Profile.FULL).rides().size();
    }
    IO.println("small от сотой части полного, %: " + Math.round(small * 10_000.0 / full));
}
JAVA
out=$(java -Xmx700m -cp target/classes target/Seeds.java 2>/dev/null); expect_ok $? "Seeds.java"
expect_contains "$out" "без общей секунды: 187" "из двухсот"
expect_contains "$out" "small от сотой части полного, %: 107" "в среднем на 7 % больше сотой"
rm -rf out-small out-medium out-full out-default SameSecond.java
