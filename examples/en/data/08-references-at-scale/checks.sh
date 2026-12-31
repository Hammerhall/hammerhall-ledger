# Английская редакция статьи 8 серии «Фабрика данных» (en/data/08-references-at-scale.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 8) уже прошла. Здесь: куски кода и вывод в тексте — от прогона; клиент 7
# потерян — сборка встаёт, а два способа счёта расходятся на 36 поездок; порядок таблиц; MeasureMemory.java из статьи;
# граница карты и (int); add и contains вперемежку; повтор номера; картинка слияния; отказ Postgres — если он есть
# на машине. Память меряет сама программа, поэтому числа сверяются с допуском. Цитаты из hammerhall-data и 8 ГБ
# кучи у набора об авиаперевозках здесь не проверить: они сверены по коду на 64307aa.

ARTICLE=${LF:-${ROOT:-}}/en/data/08-references-at-scale.md     # LF — проверка одной статьи, ROOT — вся сборка Ledger
CODE=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out out-7 MeasureMemory.java

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. MeasureMemory.java и «фрагмент» — не из песочницы: их проверяет запуск.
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
    if lang != "java" or block.startswith(("// MeasureMemory.java", "// fragment:")):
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

# build <папка> <папка набора> — две команды статьи: классы и набор; код выхода — у набора.
build() { (cd "$1" && mvn -B -ntp -q compile && java -cp target/classes example.velo.Main "$2" 2>&1); }
fact() { if [ "$1" = "$2" ]; then pass "$3: $2"; else fail "$3: $1, в статье $2"; fi; }
# near <сколько вышло> <сколько в статье> <допуск, %> <пояснение>
near() {
    if [ -n "$1" ] && [ $((100 * $1)) -ge $(((100 - $3) * $2)) ] && [ $((100 * $1)) -le $(((100 + $3) * $2)) ]
    then pass "$4: $1, в статье $2"; else fail "$4: «$1», в статье $2 ± $3 %"; fi
}

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Набор собран, все ссылки целы"
out=$(java -cp target/classes example.velo.Main out 2>/dev/null); expect_ok $? "набор"
expect_block "$out" "station.tsv.gz" "вывод — как в статье"
fact $((200 + 4 * 111099)) 444596 "по одной ссылке у велосипеда, по четыре у поездки"

section "Клиент 7 потерян: сборка встаёт на ride, три таблицы уже записаны"
v=$(make_variant lost)
java_from_article "// fragment: rider 7 was deleted" target/line.txt; expect_ok $? "строка взята из статьи"
replace "$v/$CODE/Main.java" 'table(out, refs, VeloSchema.RIDER, data.riders());' "$(sed 1d target/line.txt)"
out=$(build "$v" out-7); expect_failed $? "набор"
expect_block "$out" "station.tsv.gz" "вывод — как в статье" 2
fact "$(cd "$v/out-7" && echo *)" "bike.tsv.gz rider.tsv.gz station.tsv.gz" "в папке"

section "Два способа посчитать: все поездки и поездки известных клиентов"
out=$(python3 - <<'PY'
import gzip
from decimal import Decimal
def rows(name):
    with gzip.open(f"out/{name}.tsv.gz", "rt", encoding="utf-8", newline="\n") as f:
        next(f)
        return [line.rstrip("\n").split("\t") for line in f]
known = {r[0] for r in rows("rider")} - {"7"}
rides = rows("ride")
kept = [r for r in rides if r[2] in known]
total, by_rider = (sum(Decimal(r[7]) for r in part) for part in (rides, kept))
print(len(rides), total, len(kept), by_rider, len(rides) - len(kept), total - by_rider)
PY
)
fact "$out" "111099 26279305.35 111063 26270900.50 36 8404.85" "таблица из начала статьи"

section "Порядок таблиц: ссылка раньше цели — отказ словами"
v=$(make_variant order)
replace "$v/$CODE/Main.java" '        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());' '        table(out, refs, VeloSchema.RIDE, data.rides());
        table(out, refs, VeloSchema.RIDER, data.riders());'
out=$(build "$v" out-lom); expect_failed $? "набор"
expect_contains "$out" "ride: table rider is not checked yet" "сообщение — как в статье"

section "MeasureMemory.java: сколько весит номер (куча 512 МБ, $(nproc) процессора)"
java_from_article "// MeasureMemory.java" MeasureMemory.java; expect_ok $? "MeasureMemory.java взят из статьи"
kb() { java -Xmx512m -cp target/classes MeasureMemory.java "$@" 2>/dev/null | sed -n "s/^ids $2, KB used: //p"; }
near "$(kb hashset 5000000)" 306783 10 "HashSet<Long>, 5 млн, КБ"
near "$(kb idset 5000000)" 1537 40 "IdSet, 5 млн, КБ"
near "$(kb dates 5000000)" 66049 10 "номера из даты и счётчика, 5 млн, КБ"
near "$(kb idset 100000000)" 16897 15 "IdSet, 100 млн, КБ"
out=$(java -Xmx512m -cp target/classes MeasureMemory.java hashset 100000000 2>&1); expect_failed $? "HashSet<Long>, 100 млн"
expect_contains "$out" 'java.lang.OutOfMemoryError: Java heap space' "не поместился"

section "Граница карты: один большой номер, (int) и чередование add с contains"
cat >target/Edges.java <<'JAVA'
import example.velo.check.IdSet;

void main() {
    long before = used();
    var bits = new BitSet();
    bits.set(2_000_000_000);
    IO.println("один номер, МБ: " + (used() - before) / 1024 / 1024 + ", единиц " + bits.cardinality());
    IO.println("(int) 5 млрд = " + (int) 5_000_000_000L);
    for (long count : new long[]{5_000_000, 100_000_000}) {
        int steps = 0;
        for (long left = count; left > 0; left /= 2) steps++;
        IO.println("шагов на " + count + ": " + steps);
    }
    long mixed = 0, inOrder = Long.MAX_VALUE;
    for (int round = 0; round < 3; round++) {                // первый круг — разогрев; «по порядку» — лучший: круг в миллисекунды занятая машина прерывает
        long t = System.nanoTime();
        var ids = new IdSet();
        for (int i = 1; i <= 40_000; i++) { ids.add(START + i); ids.contains(START + i / 2); }
        mixed = System.nanoTime() - t;
        t = System.nanoTime();
        ids = new IdSet();
        for (int i = 1; i <= 40_000; i++) ids.add(START + i);
        for (int i = 1; i <= 40_000; i++) ids.contains(START + i / 2);
        inOrder = Math.min(inOrder, System.nanoTime() - t);
    }
    IO.println("вперемежку мкс: " + mixed / 1000 + ", по порядку мкс: " + inOrder / 1000);
    IO.println("вперемежку дольше раз в тридцать: " + (mixed > 30 * inOrder));
}

final long START = 20_261_201_000_000_000L;

long used() {
    System.gc();
    var jvm = Runtime.getRuntime();
    return jvm.totalMemory() - jvm.freeMemory();
}
JAVA
out=$(java -Xmx512m -cp target/classes target/Edges.java 2>/dev/null); expect_ok $? "Edges.java"; show "$out"
near "$(sed -n 's/^один номер, МБ: \([0-9]*\), единиц 1$/\1/p' <<<"$out")" 238 2 "один номер, два миллиарда, МБ"
expect_contains "$out" "(int) 5 млрд = 705032704" "лишние биты отброшены молча"
expect_contains "$out" "шагов на 5000000: 23" "двоичный поиск"
expect_contains "$out" "шагов на 100000000: 27" "двоичный поиск"
expect_contains "$out" "вперемежку дольше раз в тридцать: true" "чередовать нельзя"

section "Убрали границу: карта отвечает «есть» про чужой номер, тест краснеет"
v=$(make_variant no-limit)
sed -i 's/if (id >= 0 \&\& id < DENSE_LIMIT)/if (id >= 0)/' "$v/$CODE/check/IdSet.java"
fact "$(grep -c 'if (id >= 0)' "$v/$CODE/check/IdSet.java")" 2 "правок легло"
cat >"$v/Ghost.java" <<'JAVA'
void main() {
    var ids = new example.velo.check.IdSet();
    ids.add(5_000_000_000L);
    IO.println("705032704: " + ids.contains(705_032_704));
}
JAVA
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$out" "IdSetTest.sparseIdsGoToSortedArray" "краснеет тест о больших номерах"
expect_contains "$(cd "$v" && java -cp target/classes Ghost.java 2>/dev/null)" "705032704: true" "номера не было, а карта говорит «есть»"

section "Повтор номера: без сверки числа строк его не видно"
v=$(make_variant twice)
replace "$v/$CODE/check/RefCheck.java" '        if (own.size() != count) error(' '        if (false) error('
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$out" "RefCheckTest.sameNumberTwiceIsNoticed" "краснеет тест о повторе"

section "Картинка слияния: отрезки отсортированы, итог — все двенадцать по порядку"
python3 - "$ARTICLE" <<'PY'; expect_ok $? "картинка"
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
block = next(f for f in text.split("```")[1::2] if f.startswith("\na chunk from memory"))
rows = [[int(n) for n in re.findall(r"\d+", line)] for line in block.splitlines() if "→" in line]
runs, merged = rows[:3], rows[3]
for run in runs:                                        # четыре числа порции, номер отрезка, четыре по порядку
    if sorted(run[:4]) != run[5:]:
        sys.exit(f"отрезок: {run}")
if merged != sorted(n for run in runs for n in run[5:]):
    sys.exit(f"слияние: {merged}")
PY

section "Postgres поездку без клиента не принимает"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -n 1)
if [ -z "$bin" ]; then
    note "Postgres на этой машине нет — отказ снят руками на 16.15"
else
    pg=$(mktemp -d); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }      # root Postgres не пускает
    sql() { psql -X -h "$pg" -U postgres "$@" 2>&1; }
    as_pg "$bin/initdb" -D "$pg/data" -U postgres --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$bin/pg_ctl" -D "$pg/data" -o "-k $pg -c listen_addresses=''" -l "$pg/log" -w start >/dev/null
    note "$(sql -Atc 'SHOW server_version')"
    sql -q -f schema/velo.sql
    gzip -dc out/rider.tsv.gz | grep -v -P '^7\t' | gzip >target/rider.tsv.gz      # клиента 7 потеряли
    for t in station bike rider ride; do
        file="$PWD/out/$t.tsv.gz"; [ "$t" = rider ] && file="$PWD/target/rider.tsv.gz"
        out=$(sql -c "\\copy $t FROM PROGRAM 'gzip -dc $file' WITH (FORMAT text, HEADER true)")
    done
    expect_block "$out" "ERROR:" "отказ — как в статье"
    sql -q -c "DELETE FROM rider WHERE id = 8"                                      # а теперь и восьмого
    out=$(sql -c "\\copy ride FROM PROGRAM 'gzip -dc $PWD/out/ride.tsv.gz' WITH (FORMAT text, HEADER true)")
    fact "$(grep -c 'is not present in table "rider"' <<<"$out")" 1 "потеряли двоих, названо"
    fact "$(sql -Atc 'SELECT count(*) FROM ride')" 0 "строк в ride"
    as_pg "$bin/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "$pg"
fi
rm -rf out MeasureMemory.java
