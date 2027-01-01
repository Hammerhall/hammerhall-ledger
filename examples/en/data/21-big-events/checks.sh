# Английская редакция статьи 21 серии «Фабрика данных» (en/data/21-big-events.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 21) уже прошла. Здесь — дорога читателя: ожидания, отсчёты списком и потоком
# в 64 МБ, обход на один раз, слишком много частей, база по месяцам, первое декабря, ключ, убрать месяц тремя способами,
# выпуск velo-data-v2, общая база, дамп и копия. Команды берутся из текста, вывод в тексте сверяется с прогоном. Два числа
# сравниваются с допуском: частей (сжатие зависит от сборки Java) и мегабайт в базе. Postgres — свой, временный: кластер
# в /tmp, порт 5821, после проверок останавливается. Нет Postgres на машине — части 2–4 не проверены, и это сказано
# строкой. Не проверить здесь: сто миллионов строк (в статье это расчёт), Docker, Windows, другие версии Postgres.

ARTICLE=${LF:-${ROOT:-}}/en/data/21-big-events.md                # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo/Main.java
export JAVA_TOOL_OPTIONS="${UTF8[*]}" PGTZ=UTC                # команды из статьи зовут java без настроек
tag=$PWD
step=$tag/target/shag.sh
vars=$tag/target/vars.sh
rm -rf ./out ./out-full

# Куски ```java и ```sql до «Примера целиком» — из файлов песочницы. Кусок между «…» обязан стоять в одном файле подряд;
# переносы строк не важны: длинную строку статья переносит и говорит об этом. «// фрагмент:» — не отсюда.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return " ".join(text.split())
body = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
files = [flat(p.read_text(encoding="utf-8")) for p in [*pathlib.Path("src/main").rglob("*.java"), pathlib.Path("schema/velo.sql")]]
bad = seen = 0
for block in body.split("```")[1::2]:
    lang, code = block.split("\n", 1)
    if lang not in ("java", "sql") or code.startswith("// fragment:"):
        continue
    seen += 1
    pieces = [flat(piece) for piece in re.split(r"(?m)^\s*…\s*$", code)]
    if not any(all(piece in known for piece in pieces) for known in files):
        bad += 1
        print("кусок не из песочницы:", code.splitlines()[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != 4 else 0)
PY
}

# Блок вывода из статьи (первый, в котором есть эта строка) — весь в выводе прогона, по порядку. «…» — пропуск.
# Число частей и мегабайт здесь не сверяется: для них проверки отдельные. Аргументы: вывод, строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
def soft(line):
    return re.sub(r"\d+ MB", "N MB", re.sub(r"parts \d+", "parts N", line)).rstrip()
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f.splitlines()]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([soft(line) for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.strip() != "…" and soft(line) not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Первый блок ```bash из статьи, в котором есть эта строка, — в файл. Аргумент: строка.
take() {
    if python3 - "$ARTICLE" "$1" >"$step" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if not found:
    sys.exit("в статье нет такого блока")
print(found[0], end="")
PY
    then pass "шаг взят из статьи"; else fail "шага нет в статье: $1"; fi
}

# Переменные, которые читатель завёл раньше в том же окне: SIZE и SUMMER.
take_vars() {
    python3 - "$ARTICLE" >"$vars" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print("\n".join(re.findall(r'(?m)^[A-Z]+="[^"]+"$', text)))
PY
    expect_same "$(grep -c '^[A-Z]*="' "$vars")" 2 "переменных в статье"
}

# Поменять в копии примера строку Main про PING на «фрагмент» из статьи. Аргументы: папка, начало фрагмента.
edit_main() {
    if python3 - "$ARTICLE" "$1/$MAIN" "$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
code = [f[5:] for f in text.split("```")[1::2] if f.startswith("java\n" + sys.argv[3])]
path = pathlib.Path(sys.argv[2])
main = path.read_text(encoding="utf-8")
line = "        print(release.table(VeloSchema.PING, new Pings(new Streams(SEED), data.rides())));\n"
if len(code) != 1 or main.count(line) != 1:
    sys.exit("правка не легла")
path.write_text(main.replace(line, code[0]), encoding="utf-8")
PY
    then pass "правка из статьи легла"; else fail "правка из статьи не легла"; fi
}

run_step()    { (cd "${1:-$tag}" && bash -c '. "$0"; . "$1"' "$vars" "$step" 2>&1); }
expect_same() { if [ "$1" = "$2" ]; then pass "$3: $2"; else fail "$3: $1, ждали $2"; fi; }
expect_near() {   # Аргументы: число, от, до, пояснение.
    if [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; then pass "$4: $1"; else fail "$4: $1, ждали от $2 до $3"; fi
}
ask() { psql -d "$1" -Atc "$2" 2>&1; }
mb()  { ask velo "SELECT round(sum(pg_total_relation_size($1)) / 1048576.0) $2"; }

section "Код в тексте — из файлов песочницы"
expect_same "$(grep -ho 'Tests run: [0-9]*' target/surefire-reports/*.txt | awk '{ n += $3 } END { print n }')" 211 "тестов в сборке"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
take_vars

section "Часть 1. Схема и ожидания: программа пишет то же, что лежит в примере"
v=$(make_variant svoi)
take "java -cp target/classes example.velo.schema.Ddl"; sed -i '/^mvn verify$/d' "$step"      # она уже прошла
rm -f "$v"/expected/velo-data-v2-*.tsv "$v/schema/velo.sql"
out=$(run_step "$v"); expect_ok $? "Ddl и freeze трёх размеров"
if diff -r expected "$v/expected" && diff schema/velo.sql "$v/schema/velo.sql"; then pass "файлы те же"; else fail "файлы другие"; fi
take "cat out/ping.tsv.gz.??? | gzip -dc | sed -n '1,3p;22,24p'"
expect_block "$(run_step "$v")" "22	2	2025-10-01T03:07:59Z	220" "начало таблицы — как в статье"
cat "$v"/out/ping.tsv.gz.??? | gzip -dc >target/ping.tsv
expect_same "$(awk '$2 == 2' target/ping.tsv | wc -l)" 37 "отсчётов у поездки 2"
expect_near "$(python3 -c 'print(100 * 2741539 // 111632)')" 2400 2500 "отсчётов на сто поездок"
expect_near "$(cat "$v"/out/* | wc -c)" 24000000 27000000 "выпуск full, байт"
expect_near "$(find "$v/out" -type f ! -name 'ping.*' -exec cat {} + | wc -c)" 2350000 2449999 "без отсчётов, байт"
python3 - "$ARTICLE" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
for name in ("small", "medium", "full"):
    rows = dict(l.split("\t")[:2] for l in pathlib.Path(f"expected/velo-data-v2-{name}.tsv").read_text().splitlines()[1:])
    nice = [f"{int(rows[t]):,}" if int(rows[t]) > 9999 else rows[t] for t in ("ride", "ping")]
    if f"| `{name}` | {nice[0]} | {nice[1]} |" not in text:
        sys.exit(f"{name}: в статье другие числа, ждали {nice}")
PY
expect_ok $? "таблица размеров — по ожиданиям"
rm -rf "$v/out" target/ping.tsv

section "Отсчёты списком: в 64 МБ — OutOfMemoryError, в 512 проходит; строка весит около 70 байт"
v=$(make_variant spisok); edit_main "$v" "// fragment: Main.java, the pings as a list"
take "rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full"
out=$(run_step "$v"); expect_failed $? "список в 64 МБ"
expect_block "$out" 'Exception in thread "main" java.lang.OutOfMemoryError: Java heap space' "вывод — как в статье"
if [ -e "$v/out/manifest.json" ]; then fail "манифест есть"; else pass "манифеста нет: выпуск не собран"; fi
rm -rf "$v/out"; (cd "$v" && java -Xmx512m -cp target/classes example.velo.Main out full >/dev/null 2>&1)
expect_ok $? "список в 512 МБ"; rm -rf "$v/out"
cat >target/Ves.java <<'JAVA'
import example.velo.gen.*;
import example.velo.model.Ping;
import example.velo.random.Streams;
import example.velo.time.Period;

void main() {
    var rides = VeloData.generate(42, Period.VELO, Profile.FULL).rides();
    long before = used();
    var all = new ArrayList<Ping>();
    for (Ping p : new Pings(new Streams(42), rides)) all.add(p);
    long bytes = used() - before;
    IO.println(bytes / all.size());
}

long used() {
    System.gc();
    var jvm = Runtime.getRuntime();
    return jvm.totalMemory() - jvm.freeMemory();
}
JAVA
expect_near "$(java -Xmx1g -cp target/classes target/Ves.java 2>/dev/null)" 64 76 "байт на строку списка"

section "Потоком — в те же 64 МБ"
out=$(run_step); expect_ok $? "поток в 64 МБ"
expect_block "$out" "no internal names" "вывод — как в статье"
expect_contains "$out" "content 607f3196f051e2c5…" "сумма поездок — та, что названа в статье"
expect_near "$(find out -name 'ping.tsv.gz.*' | wc -l)" 22 24 "частей у отсчётов"
expect_same "$(find out -name 'ride.tsv.gz.*' | wc -l)" 3 "частей у поездок"
rm -rf ./out

section "Обход на один раз: ссылки сошлись, файл пуст, заметили только ожидания"
v=$(make_variant raz); edit_main "$v" "// fragment: Main.java, one iterator"
take "rm -rf out && java -cp target/classes example.velo.Main out small"
out=$(run_step "$v"); expect_ok $? "сборка довольна"
expect_block "$out" "references checked 41900" "вывод — как в статье"
take "python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv"
out=$(run_step "$v"); expect_failed $? "сверка с ожиданиями"
expect_block "$out" "RELEASE FAILED THE CHECK" "вывод — как в статье"

section "Предел части прежний, 16 КиБ: имён не хватило"
v=$(make_variant chasti); sed -i 's/profile == Profile.FULL ? 1024 \* 1024 : Parts.DEFAULT_LIMIT/Parts.DEFAULT_LIMIT/' "$v/$MAIN"
expect_not_contains "$(cat "$v/$MAIN")" "1024 * 1024" "правка легла"; compile_variant "$v"
out=$(cd "$v" && java -cp target/classes example.velo.Main out full 2>&1); expect_failed $? "full по 16 КиБ"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalArgumentException: out/ping.tsv.gz: parts 1410 — more than 999' "вывод — как в статье"
expect_near "$(grep -oP 'parts \K\d+(?= — more)' <<<"$out")" 1380 1440 "частей вышло бы"
expect_near "$(find "$v/out" -name 'ride.tsv.gz.*' | wc -l)" 132 138 "поездки по 16 КиБ, частей"
rm -rf "$v/out"

section "Часть 4. «Что нового» называет ровно новые таблицы"
v=$(make_variant novoe); sed -i 's/^New: `home`, `calendar`, `message`, and `ping`\./New: `home`, `calendar`, and `message`./' "$v/release/SOURCE.md"
out=$(cd "$v" && mvn -B -ntp test -Dtest=VeloContractTest 2>&1); expect_failed $? "ping вычеркнут"
expect_block "$out" "[ERROR]   VeloContractTest.descriptionNamesWhatIsNew:89 [ping]" "вывод — как в статье"
cp release/SOURCE.md "$v/release/"; sed -i 's/^New: `home`,/New: `ride`, `home`,/' "$v/release/SOURCE.md"
out=$(cd "$v" && mvn -B -ntp test -Dtest=VeloContractTest#descriptionNamesWhatIsNew 2>&1); expect_failed $? "ride — будто новая"
expect_contains "$out" "descriptionNamesWhatIsNew:89 [ride]" "краснеет и в другую сторону"

section "Полный набор для выкладки: ни одна таблица не лежит дважды"
take "rm -rf out-full && java -Xmx64m -cp target/classes example.velo.Main out-full full"
run_step >/dev/null; expect_ok $? "сборка в out-full"; expect_file out-full/ping.tsv.gz.001
if [ -e out-full/ping.tsv.gz ]; then fail "рядом с частями целый файл"; else pass "целого файла рядом с частями нет"; fi
rm -rf ./out-full

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || ! command -v psql >/dev/null; then
    note "Postgres на этой машине нет: части 2–4 проверены только тестами"
else
    pg=$(mktemp -d /tmp/velo-pg21.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=5821 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -l "$pg/log" -w \
        -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1 -c max_wal_size=256MB" start >/dev/null
    expect_ok $? "временный Postgres"; note "$(ask postgres 'show server_version')"

    section "Часть 2. Одна таблица, четырнадцать секций"
    take "psql -q -d velo -v out=out -v profile=full -f schema/load.psql"
    out=$(run_step); expect_ok $? "полный набор в базе"
    expect_block "$out" "The database is ready." "вывод — как в статье"
    if [ -e out/ping.tsv.gz ] && [ -e out/ping.tsv.gz.001 ]; then pass "check_release.py оставил и части, и целый файл"; else fail "в out не то"; fi
    rm -rf ./out
    take '    GROUP BY 1 ORDER BY 1 LIMIT 4"'
    expect_block "$(run_step)" " ping_2025_10 | 162654" "где лежат строки — как в статье"
    expect_same "$(ask velo 'SELECT count(*) FROM ONLY ping')" 0 "строк в самой ping"
    take 'psql -d velo -c "$SIZE"'
    expect_block "$(run_step)" "    14 | 244 MB" "секций — как в статье"
    IN="WHERE inhparent = 'ping'::regclass"
    expect_near "$(mb inhrelid "FROM pg_inherits $IN")" 230 260 "мегабайт в базе"
    expect_near "$(ask velo "SELECT sum(pg_total_relation_size(inhrelid)) / 2741539 * 100 / 1000 FROM pg_inherits $IN" | cut -d. -f1)" 8 10 "гигабайт на сто миллионов строк"

    section "Первое декабря: секции нет; завели — приняла"
    take "psql -d velo -c \"INSERT INTO ping VALUES (2741540, 1, '2026-12-01 09:00+03', 200)\""
    out=$(run_step); expect_failed $? "отсчёт 1 декабря"
    expect_block "$out" 'ERROR:  no partition of relation "ping" found for row' "вывод — как в статье"
    take "    FOR VALUES FROM ('2026-12-01T00:00+03:00') TO ('2027-01-01T00:00+03:00')\""
    out=$(run_step); expect_ok $? "секция и та же вставка"
    expect_block "$out" "INSERT 0 1" "вывод — как в статье"

    section "Ключ: только по номеру нельзя, а повтор номера в другом месяце база примет"
    take '    PARTITION BY RANGE (at)"'
    out=$(run_step); expect_failed $? "ключ по номеру"
    expect_block "$out" "ERROR:  unique constraint on partitioned table must include all partitioning columns" "вывод — как в статье"
    take 'psql -d velo -Atc "SELECT count(*) FROM ping WHERE id = 1"'
    expect_same "$(run_step)" "INSERT 0 1"$'\n'"2" "номер 1 — дважды"
    expect_contains "$(ask velo 'CREATE TABLE alarm (ping_id bigint REFERENCES ping (id))')" "no unique constraint matching given keys" "сослаться одним номером нельзя"
    take 'psql -d velo -c "DROP TABLE ping_2026_12"'; run_step >/dev/null
    expect_same "$(ask velo 'SELECT count(*) FROM ping')" 2741539 "снова ровно набор"
    expect_same "$(ask velo 'EXPLAIN SELECT * FROM ping WHERE ride_id = 2' | grep -c 'Scan on ping_')" 14 "за одной поездкой — во все секции"

    section "Часть 3. DELETE и VACUUM: строк меньше, размер тот же, место — новым строкам"
    take 'psql -d velo -c "VACUUM summer"'
    out=$(run_step); expect_ok $? "лето без июля"
    expect_block "$out" "DELETE 439020" "вывод — как в статье"
    was=$(grep -oP '1282451 \| \K\d+ MB' <<<"$out"); now=$(grep -oP '843431 \| \K\d+ MB' <<<"$out")
    expect_same "$now" "$was" "размер до и после"; expect_near "${was% MB}" 70 80 "мегабайт"
    expect_same "$(ask velo "INSERT INTO summer SELECT * FROM ping WHERE at >= '2026-10-01T00:00+03:00' AND at < '2026-11-01T00:00+03:00'")" \
        "INSERT 0 186464" "дописали октябрь"
    expect_same "$(mb "'summer'" '')" "${was% MB}" "таблица не выросла, МБ"

    section "Секцию снимают целиком; вынутая цела; о пропаже база молчит"
    before=$(mb inhrelid "FROM pg_inherits $IN"); july=$(mb "'ping_2026_07'" '')
    take 'psql -d velo -c "DROP TABLE ping_2026_07"'
    expect_block "$(run_step)" "    13 | 206 MB" "вывод — как в статье"
    after=$(mb inhrelid "FROM pg_inherits $IN"); expect_near "$((before - after - july))" -1 1 "место июля ($july МБ) вернулось, разница"
    take 'psql -d velo -c "ALTER TABLE ping DETACH PARTITION ping_2026_08"'
    expect_block "$(run_step)" "425471" "вывод — как в статье"
    expect_same "$(ask velo "SELECT count(*) FROM ping WHERE at >= '2026-06-01T00:00+03:00' AND at < '2026-09-01T00:00+03:00'")" 417960 "лето по ping — один июнь"
    ask velo "ALTER TABLE ping ATTACH PARTITION ping_2026_08 FOR VALUES FROM ('2026-08-01T00:00+03:00') TO ('2026-09-01T00:00+03:00')" >/dev/null
    expect_same "$(ask velo 'SELECT count(*) FROM ping')" 2302519 "август вернулся на место"

    section "Часть 4. Последняя цепочка: набор, сосед, дамп, копия"
    take "pg_dump -Fc -d olkhovsk -f target/olkhovsk.dump"
    out=$(run_step); expect_ok $? "цепочка"
    expect_block "$out" "The shared database is ready." "вывод — как в статье"
    take "unset PGOPTIONS"
    expect_block "$(run_step)" "the copy is the same" "восемь сумм — как в статье"
    expect_same "$(ask olkhovsk_copy "SELECT count(*) FROM pg_inherits WHERE inhparent = 'velo.ping'::regclass")" 14 "секций в копии"
    expect_same "$(ask olkhovsk_copy "SELECT count(*) FROM pg_constraint WHERE conname LIKE 'x\_tram\_%'")" 1 "связь с трамваями в копии"

    section "Уборка из статьи"
    line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
print(re.search(r"`(dropdb velo &&[^`]*)`", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")).group(1))
PY
)
    bash -c "$line"; expect_ok $? "$line"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out ./out-full target/olkhovsk.dump
