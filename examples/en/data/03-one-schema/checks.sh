# Английская редакция статьи 3 серии «Фабрика данных» (en/data/03-one-schema.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 3) уже прошла. Здесь: файл схемы, написанный с нуля командами из статьи, —
# тот же; куски кода и вывод в тексте — от прогона; поломки краснеют так, как показано. Ответы Postgres снимает
# временная база на этой машине; нет Postgres — раздел пропущен, и об этом сказано строкой.

ARTICLE=${ROOT:-}/en/data/03-one-schema.md
[ -f "$ARTICLE" ] || ARTICLE=${LF:-}/en/data/03-one-schema.md        # статья ещё не в Ledger
CODE=src/main/java/example/velo/schema
SNAPSHOT=src/main/resources/source/stations-2026-12-01.tsv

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

section "Тесты: 45, все зелёные"
total=$(cat target/surefire-reports/*.txt | sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' | paste -sd+ | bc)
if [ "$total" = 45 ]; then pass "тестов 45"; else fail "тестов $total, ждали 45"; fi

section "Файл схемы — с нуля, командами из статьи"
v=$(make_variant scratch); rm -r "${v:?}/schema"
from_article bash "mkdir schema" >"$v/schema.sh"
out=$(cd "$v" && JAVA_TOOL_OPTIONS="${UTF8[*]}" bash -e schema.sh 2>&1); expect_ok $? "команды из статьи"
expect_block "$out" "schema/velo.sql: tables 4" "вывод — как в статье"
if cmp -s schema/velo.sql "$v/schema/velo.sql"; then pass "файл — тот же, что в примере"; else fail "файл схемы другой"; fi

section "Заголовок и строка первой станции"
cat >target/TryLine.java <<'JAVA'
import example.velo.schema.VeloSchema;
import example.velo.source.StationSource;
void main() {
    IO.println(VeloSchema.STATION.header());
    IO.println(VeloSchema.STATION.line(StationSource.stations().getFirst()));
}
JAVA
out=$(java "${UTF8[@]}" -cp target/classes target/TryLine.java 2>/dev/null)
expect_block "$out" "$(head -1 "$SNAPSHOT")" "вывод — как в статье"
if [ "$out" = "$(head -2 "$SNAPSHOT")" ]; then pass "те же две строки — в снимке"; else fail "со снимком разошлось"; fi

section "Порядок таблиц: поездки раньше велосипедов — отказ"
cat >target/TryOrder.java <<'JAVA'
import example.velo.schema.*;
void main() {
    try {
        Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE, VeloSchema.BIKE, VeloSchema.RIDER));
    } catch (IllegalArgumentException e) {
        IO.println(e.getMessage());
    }
}
JAVA
out=$(java "${UTF8[@]}" -cp target/classes target/TryOrder.java 2>/dev/null)
expect_block "$out" "ride.bike_id: table bike is not described above" "вывод — как в статье"

section "Поломка: без Locale.ROOT дробь — через запятую"
v=$(make_variant locale); swap "$v/$CODE/ColType.java" 'String.format(Locale.ROOT, "%.5f"' 'String.format("%.5f"'
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   TableTest.localeOfTheMachineDoesNotMatter:44" "вывод — как в статье"

section "Столбец в описании: тест красный, Ddl чинит файл, строку станции в тесте правят руками"
v=$(make_variant column)
new=$(from_article java "// fragment: Olkhovsk has no docks with charging yet, so it's zero everywhere" | tail -n +2)
swap "$v/$CODE/VeloSchema.java" '        Column.of("docks", INT, "How many bikes the rack holds", Station::docks)));' "$new"
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   DdlTest.schemaFileIsUpToDate:20 [update it: java -cp target/classes example.velo.schema.Ddl]" "вывод — как в статье"
expect_contains "$out" "Tests run: 45, Failures: 2, Errors: 0" "упали два теста"
out=$(cd "$v" && java "${UTF8[@]}" -cp target/classes example.velo.schema.Ddl 2>&1); expect_ok $? "Ddl"
out=$(diff schema/velo.sql "$v/schema/velo.sql")
expect_contains "$out" "    electric_docks integer NOT NULL" "столбец — в CREATE TABLE"
expect_contains "$out" "COMMENT ON COLUMN station.electric_docks IS 'How many docks have charging';" "и пояснение к нему"
verify_variant "$v"; expect_failed "$code" "mvn verify после Ddl"
expect_block "$out" "[ERROR]   TableTest.stationLinesMatchTheSource:35" "вывод — как в статье"
expect_contains "$out" "Tests run: 45, Failures: 1, Errors: 0" "остался один"

section "Опечатка в пояснении — тоже красное"
v=$(make_variant about); swap "$v/$CODE/VeloSchema.java" '"Name, invented"' '"Name, invent"'
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_contains "$out" "DdlTest.schemaFileIsUpToDate" "покраснел schemaFileIsUpToDate"
expect_contains "$out" "Tests run: 45, Failures: 1, Errors: 0" "и только он"

section "Что говорит Postgres"
initdb=$(command -v initdb || find /usr/lib/postgresql -name initdb 2>/dev/null | sort -V | tail -1)
if [ -z "$initdb" ]; then
    note "Postgres на этой машине нет — ответы базы из статьи не сверены"
else
    bin=$(dirname "$initdb"); pg=$(mktemp -d /tmp/velo-pg.XXXXXX); me=()
    if [ "$(id -u)" -eq 0 ]; then chown postgres "$pg"; me=(runuser -u postgres --); fi      # от root база не встаёт
    "${me[@]}" "$bin/initdb" -D "$pg/data" -U postgres -A trust --encoding=UTF8 --locale=C >/dev/null 2>&1
    "${me[@]}" "$bin/pg_ctl" -D "$pg/data" -o "-c listen_addresses='' -k $pg" -l "$pg/log" -w start >/dev/null 2>&1
    sql() { local db=$1; shift; PGCLIENTENCODING=UTF8 "$bin/psql" -h "$pg" -U postgres -X -q -d "$db" "$@" 2>&1; }
    load() { sql "$1" -c "\\copy station FROM '$2' WITH (FORMAT text, HEADER $3)"; }
    for db in more less swap match comma slash refs; do sql postgres -c "CREATE DATABASE $db"; done

    sed 's/^    docks integer NOT NULL$/    docks integer NOT NULL,\n    electric_docks integer NOT NULL/' schema/velo.sql >target/more.sql
    sql more -f target/more.sql
    expect_block "$(load more "$SNAPSHOT" true)" 'ERROR:  missing data for column "electric_docks"' "столбец только в базе"

    sql less -f schema/velo.sql
    awk 'BEGIN { FS = OFS = "\t" } NR == 1 { print $0, "electric_docks"; next } { print $0, 0 }' "$SNAPSHOT" >target/less.tsv
    out=$(load less target/less.tsv true)
    expect_contains "$out" "extra data after last expected column" "столбец только в файле"

    python3 - schema/velo.sql target/swap.sql <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
lat, lon = "    lat double precision NOT NULL,\n", "    lon double precision NOT NULL,\n"
assert text.count(lat + lon) == 1
pathlib.Path(sys.argv[2]).write_text(text.replace(lat + lon, lon + lat), encoding="utf-8")
PY
    sql swap -f target/swap.sql; expect_not_contains "$(load swap "$SNAPSHOT" true)" "ERROR" "переставленные столбцы загрузились молча"
    out=$(sql swap -c "SELECT id, name, lat, lon FROM station ORDER BY id LIMIT 1")
    expect_block "$out" "id |      name      |   lat    |   lon" "широта и долгота поменялись"
    expect_contains "$(sql swap -At -c 'SELECT count(*) FROM station')" "16" "станций 16"
    sql match -f target/swap.sql
    expect_contains "$(load match "$SNAPSHOT" match)" "column name mismatch in header line" "HEADER MATCH перестановку ловит"

    sql comma -f schema/velo.sql; sed 's/58\.41262/58,41262/' "$SNAPSHOT" >target/comma.tsv
    expect_block "$(load comma target/comma.tsv true)" 'ERROR:  invalid input syntax for type double precision: "58,41262"' "дробь с запятой"

    sql slash -f schema/velo.sql; printf 'id\tname\tlat\tlon\tdocks\n1\tRiver\\Port\t58.4\t36.2\t5\n' >target/slash.tsv
    load slash target/slash.tsv true
    expect_contains "$(sql slash -At -c 'SELECT name FROM station')" "RiverPort" "обратная черта пропала молча"

    out=$(sql refs -c "CREATE TABLE ride (id bigint PRIMARY KEY, bike_id bigint NOT NULL REFERENCES bike (id))")
    expect_contains "$out" 'relation "bike" does not exist' "ссылка на таблицу, которой ещё нет"
    out=$(sql less -c "INSERT INTO station VALUES (1, 'Sunrise', 58.4, 36.2, 5)" -c "INSERT INTO bike VALUES (1, 'classic', 99, '2026-01-01')")
    expect_contains "$out" "violates foreign key constraint" "велосипед со станции 99"

    "${me[@]}" "$bin/pg_ctl" -D "$pg/data" -m immediate stop >/dev/null 2>&1; rm -rf "${pg:?}"
fi
