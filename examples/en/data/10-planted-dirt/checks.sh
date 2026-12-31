# Английская редакция статьи 10 серии «Фабрика данных» (en/data/10-planted-dirt.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 10) уже прошла. Здесь: куски кода и вывод в тексте — от прогона; отчёт
# из статьи на чистом наборе и на наборе с ошибками; исправленный отчёт на обоих; четыре поломки части 3; ошибка
# в тарифе, которой Invariants не видит, а RidesTest видит; доли на трёх размерах; отказ Postgres — если он есть
# на машине. Чистый набор статьи 9 собирает вариант с нулевыми долями: его ride — тот же до байта содержимого.

ARTICLE=${ROOT:-}/en/data/10-planted-dirt.md
[ -f "$ARTICLE" ] || ARTICLE=${LF:-}/en/data/10-planted-dirt.md          # проверка одной статьи, без сборки Ledger
CODE=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out-9 out-10 out-medium out-full Report.java

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. Report.java — не из песочницы: его проверяет запуск.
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
    if lang != "java" or block.startswith("// Report.java"):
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

# build <папка> [размер] — две команды статьи: классы и набор; код выхода — у набора.
build() { (cd "$1" && mvn -B -ntp -q compile && java -cp target/classes example.velo.Main out-lom "${2:-small}" 2>&1); }
fact() { if [ "$1" = "$2" ]; then pass "$3: $2"; else fail "$3: $1, в статье $2"; fi; }
rows() { gzip -dc "$1/ride.tsv.gz" | tail -n +2; }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Чистый набор — как в статье 9: доли нулевые, сверка выключена"
clean=$(make_variant clean)
replace "$clean/$CODE/gen/Planted.java" '"end before start", 0.010' '"end before start", 0'
replace "$clean/$CODE/gen/Planted.java" '"recorded twice", 0.005' '"recorded twice", 0'
replace "$clean/$CODE/Main.java" '        invariants.orThrow();' ''
out=$(build "$clean"); expect_ok $? "набор собран"
expect_contains "$out" "ride.tsv.gz        1203 rows  content d2daf1e563ec4bad…" "ride — тот же, что в статье 9"
mv "$clean/out-lom" out-9

section "Отчёт из статьи: на чистом верен, на грязном ошибается молча"
python3 - "$ARTICLE" <<'PY'; expect_ok $? "Report.java взят из статьи"
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("java\n// Report.java")]
if len(found) != 1:
    sys.exit(f"блоков: {len(found)}")
pathlib.Path("Report.java").write_text(found[0], encoding="utf-8")
PY
expect_block "$(java Report.java out-9 2>/dev/null)" "rides 1203" "на чистом — как в статье"
out=$(java -cp target/classes example.velo.Main out-10 small 2>/dev/null); expect_ok $? "набор статьи 10"
expect_block "$out" "planted:" "лог сборки — как в статье"
expect_block "$(java Report.java out-10 2>/dev/null)" "rides 1209" "на грязном — как в статье, код 0"
expect_block "$(rows out-10)" "170" "строки ride — как в статье"
if zgrep -l "planted" out-10/* >/dev/null; then fail "о заложенном сказано в папке набора"; else pass "в папке набора о заложенном ни слова"; fi

section "Исправленный отчёт: на обоих наборах один ответ, время — без десяти поездок"
sed -e 's|^    long seconds = 0;|    long seconds = 0; int n = 0, timed = 0; var seen = new HashSet<String>();|' \
    -e 's|^        money = money.add|        if (!seen.add(r[1] + " " + r[5])) continue;\n        n++;\n&|' \
    -e 's|^        seconds += \(.*\);$|        long s = \1; if (s > 0) { seconds += s; timed++; }|' \
    -e 's|rides.size(), money, seconds / rides.size()|n, money, seconds / timed|' Report.java >target/Fixed.java
expect_contains "$(java target/Fixed.java out-9 2>/dev/null)" "rides 1203, revenue 283399.90 ₽, average 1490 s" "на чистом — тот же, что у первого"
expect_contains "$(java target/Fixed.java out-10 2>/dev/null)" "rides 1203, revenue 283399.90 ₽, average 1488 s" "на грязном — верный"

section "Чистое не задето: без номеров и повторов разошлись только десять поездок"
rows out-9 | cut -f2- >target/clean.txt; rows out-10 | cut -f2- | uniq >target/dirty.txt
fact "$(diff target/clean.txt target/dirty.txt | grep -c '^>')" 10 "строк с другим временем"
fact "$(diff <(cut -f1-5,7- target/clean.txt) <(cut -f1-5,7- target/dirty.txt) | wc -l)" 0 "разницы без столбца конца"

section "Три размера: сколько чего заложено"
for size in medium full; do
    java -cp target/classes example.velo.Main "out-$size" "$size" >"target/$size.log" 2>/dev/null; expect_ok $? "$size"
done
expect_contains "$(cat target/medium.log)" "planted: end before start — 109 (0.92 %), recorded twice — 66 (0.56 %)" "medium"
expect_contains "$(cat target/medium.log)" "ride.tsv.gz       11875 rows" "medium, поездок"
expect_contains "$(cat target/full.log)" "planted: end before start — 1071 (0.96 %), recorded twice — 533 (0.48 %)" "full"
expect_contains "$(cat target/full.log)" "ride.tsv.gz      111632 rows" "full, поездок"
fact "$(python3 -c 'print(round(100 * 0.999 ** 1203))')" 30 "ни одной при доле 0,1 %, процентов"

section "Починили заложенную: сборка стоит, на диске пусто"
v=$(make_variant repaired)
replace "$v/$CODE/gen/Planted.java" 'r.startedAt().minus(time)' 'r.endedAt()'
out=$(build "$v"); expect_failed $? "набор"
start='Exception in thread "main" java.lang.IllegalStateException: end before start: not planted'
expect_block "$out" "$start" "вывод — как в статье"
if [ -e "$v/out-lom" ]; then fail "папка набора появилась"; else pass "ни одного файла"; fi
replace "$v/$CODE/check/Invariants.java" 'if (!extra.isEmpty() || !lost.isEmpty()) {' 'if (!extra.isEmpty()) {'
replace "$v/$CODE/check/Invariants.java" 'if (found.get(k).isEmpty()) throw' 'if (false) throw'
out=$(build "$v"); expect_ok $? "проверка только на лишнее починки не замечает"

section "Ошибка в генераторе: велосипед прыгает"
v=$(make_variant jump)
replace "$v/$CODE/gen/Rides.java" '            place.put(bike.id(), to);' ''
out=$(build "$v"); expect_failed $? "набор"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: violations' "вывод — как в статье"

section "Испорчена сама проверка: то же сообщение, что у починки"
v=$(make_variant blind)
replace "$v/$CODE/check/Invariants.java" '!r.endedAt().isAfter(r.startedAt())' 'r.endedAt().equals(r.startedAt())'
out=$(build "$v"); expect_failed $? "набор"
expect_block "$out" "$start" "вывод — как в статье" 2

section "Слишком редкая ошибка: none in the dataset"
v=$(make_variant rare)
replace "$v/$CODE/gen/Planted.java" '"end before start", 0.010' '"end before start", 0.001'
out=$(build "$v"); expect_failed $? "набор"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: end before start: none in the dataset' "вывод — как в статье"

section "Ошибка в тарифе: Invariants молчит, краснеет RidesTest"
v=$(make_variant tariff)
replace "$v/$CODE/gen/Rides.java" 'kind == BikeKind.ELECTRIC ? 8 : 5' '8'
out=$(build "$v"); expect_ok $? "набор собран"
expect_contains "$out" "planted: end before start — 10 (0.83 %), recorded twice — 6 (0.50 %)" "в логе то же «заложено»"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$out" "RidesTest.priceByKindTimeAndDay" "краснеет RidesTest"
expect_not_contains "$out" "InvariantsTest." "InvariantsTest молчит"

section "CHECK в Postgres такой набор не пускает"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -n 1)
if [ -z "$bin" ]; then
    note "Postgres на этой машине нет — отказ CHECK снят руками на 16.15"
else
    pg=$(mktemp -d); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }      # root Postgres не пускает
    sql() { psql -X -h "$pg" -U postgres "$@" 2>&1; }
    as_pg "$bin/initdb" -D "$pg/data" -U postgres --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$bin/pg_ctl" -D "$pg/data" -o "-k $pg -c listen_addresses=''" -l "$pg/log" -w start >/dev/null
    note "$(sql -Atc 'SHOW server_version')"
    sql -q -f schema/velo.sql
    for t in station bike rider ride; do
        [ "$t" = ride ] && sql -q -c "ALTER TABLE ride ADD CHECK (ended_at > started_at)"
        out=$(sql -c "\\copy $t FROM PROGRAM 'gzip -dc out-10/$t.tsv.gz' WITH (FORMAT text, HEADER true)")
    done
    expect_block "$out" "ERROR:" "отказ — как в статье"
    expect_contains "$out" "Failing row contains (291," "остановилась на поездке 291"
    fact "$(sql -Atc 'SELECT count(*) FROM ride')" 0 "строк в ride"
    as_pg "$bin/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "$pg"
fi
rm -rf out-9 out-10 out-medium out-full Report.java
