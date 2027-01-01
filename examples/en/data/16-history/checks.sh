# Английская редакция статьи 16 серии «Фабрика данных» (en/data/16-history.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 16) уже прошла. Здесь — дорога читателя: набор v2 и новая база, UPDATE поверх
# и тот же вопрос, история велосипеда, отказ на наложение, перевод одной транзакцией, дыра, на которую база молчит,
# и сборка, которая её находит. Команды берутся из текста статьи, вывод в тексте сверяется с прогоном. Postgres — свой,
# временный: кластер в /tmp, порт 54916, после проверок останавливается. Нет Postgres на машине — части 1–3 не
# проверены, и это сказано строкой. Не проверить здесь: PostgreSQL 18 и WITHOUT OVERLAPS (по документации).

ARTICLE=${LF:-${ROOT:-}}/en/data/16-history.md                   # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
rm -rf ./out

# Куски ```java и ```sql до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария) есть
# в одном и том же файле или начинает его строку. «// фрагмент:» и «-- фрагмент:» — не отсюда; SQL, за которым сразу
# стоит вывод, — команда, её выполняет sql_session. Первый UPDATE статьи (велосипед 59) проверен отдельно.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): flat(p.read_text(encoding="utf-8"))
         for p in [*pathlib.Path("src").rglob("*.java"), pathlib.Path("schema/velo.sql")]}
bad = seen = 0
parts = body.split("```")
for i in range(1, len(parts), 2):                      # текст между парами ``` — блоки
    lang, block = parts[i].split("\n", 1)
    if lang not in ("java", "sql") or " fragment:" in block.split("\n", 1)[0]:
        continue
    if lang == "sql" and (parts[i + 1].strip() == "" and parts[i + 2].startswith("\n") or "WHERE id = 59;" in block):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(any(k.startswith(line) for k in known) for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != 5 else 0)
PY
}

# Каждый ```sql, за которым сразу стоит вывод, — в базу, по порядку; вывод обязан совпасть целиком. Аргумент — база.
sql_session() {
    python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, subprocess, sys
body = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
parts, seen, bad = body.split("```"), 0, 0
def clean(text):
    return [line.rstrip() for line in text.strip("\n").splitlines() if line.strip()]
for i in range(1, len(parts) - 2, 2):
    if not parts[i].startswith("sql\n") or parts[i + 1].strip() or not parts[i + 2].startswith("\n"):
        continue
    seen += 1
    sql = parts[i][4:]
    run = subprocess.run(["psql", "-X", "-d", sys.argv[2]], input=sql, text=True, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT)
    if clean(run.stdout) != clean(parts[i + 2]):
        bad += 1
        print("вывод другой:", sql.splitlines()[0], run.stdout, sep="\n")
print(f"команд с выводом: {seen}, разошлись: {bad}")
sys.exit(1 if bad or seen != 6 else 0)
PY
}

# Блок вывода из статьи (первый, в котором есть эта строка) — весь в выводе прогона, по порядку. «…» — пропуск.
# Аргументы: вывод, строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f.splitlines()]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.strip() != "…" and line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок ```bash из статьи, в котором есть эта строка, — в файл. Аргументы: строка, файл.
step_from_article() {
    if python3 - "$ARTICLE" "$1" >"$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if len(found) != 1:
    sys.exit(f"блоков с такой строкой: {len(found)}")
print(found[0], end="")
PY
    then pass "шаг взят из статьи"; else fail "шага нет в статье: $1"; fi
}

# Блок правки из «Примера целиком» — уже в файле песочницы, строка за строкой. Аргументы: строка блока, файл.
expect_edit() {
    if python3 - "$ARTICLE" "$1" "$2" <<'PY'
import pathlib, sys
tail = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[1]
blocks = [f.split("\n", 1)[1] for f in tail.split("```")[1::2] if sys.argv[2] in f.splitlines()]
if len(blocks) != 1:
    sys.exit(f"блоков с такой строкой: {len(blocks)}")
known = [line.strip() for line in pathlib.Path(sys.argv[3]).read_text(encoding="utf-8").splitlines()]
for line in blocks[0].splitlines():
    if not line.startswith("// fragment:") and line.strip() not in known:
        sys.exit(f"нет строки: {line}")
PY
    then pass "правка из статьи — в $2"; else fail "правка из статьи не та: $2"; fi
}

expect_same() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3: $1 и $2"; fi; }
in_article() { if grep -qF -- "$1" "$ARTICLE"; then pass "$2"; else fail "$2: в статье нет «$1»"; fi; }
# Правка файла варианта, которая обязана лечь ровно один раз. Аргументы: файл, было, стало.
edit() {
    if ! python3 - "$@" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
if text.count(sys.argv[2]) != 1:
    sys.exit(f"правка не легла: {sys.argv[2]!r} встречается {text.count(sys.argv[2])} раз")
path.write_text(text.replace(sys.argv[2], sys.argv[3]), encoding="utf-8")
PY
    then fail "$1: правка не легла"; fi
}

section "Код в тексте — из «Примера целиком»; правки на месте"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
expect_edit 'version=velo-data-v2' dataset.properties
expect_edit '| `home.tsv.gz` | where each bike belonged, and when | the `velo` generator |' release/SOURCE.md
expect_edit '| `home` | 294 | 294 | 294 |' release/SOURCE.md
expect_edit 'in `medium` a tenth.' release/SOURCE.md
expect_edit 'Generated data (`bike`, `rider`, `ride`, `home`) is CC0 1.0: use it anywhere, paid work included, with no need' release/SOURCE.md
expect_edit '        .orElseThrow();' src/test/java/example/velo/release/ReleaseTest.java
expect_edit 'for (String same : List.of("station", "bike", "home")) {' src/test/java/example/velo/VeloContractTest.java

section "Тесты: 175, все зелёные"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 175 "тестов"; in_article "with 175 tests in it" "число в тексте"

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || ! command -v psql >/dev/null; then
    note "Postgres на этой машине нет: части 1–3 статьи НЕ проверены"
else
    pg=$(mktemp -d /tmp/velo-pg16.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=54916 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1" -l "$pg/log" -w start >/dev/null
    expect_ok $? "временный Postgres"; note "PostgreSQL $(psql -Atc 'show server_version' 2>&1)"
    db=velo_v2
    ask() { psql -X -d "$db" -Atc "$1" 2>&1; }

    section "Набор v2 — в новую базу"
    cp -r expected target/expected-was; cp schema/velo.sql target/velo-was.sql
    step_from_article "createdb velo_v2" "$step"
    out=$(bash -e "$step" 2>&1); expect_ok $? "команды из статьи"
    expect_block "$out" "home records 294: no gaps, no overlaps" "вывод — как в статье"
    if diff -r expected target/expected-was >/dev/null && cmp -s schema/velo.sql target/velo-was.sql; then
        pass "схема и ожидания — те же, что в репозитории"; else fail "Ddl или freeze написали другое"; fi
    expect_same "$(ask "SELECT name FROM station WHERE id = 15")" "Tech Park" "станция 15"
    expect_same "$(ask "SELECT string_agg(station_id || ' from ' || valid_from, ', ' ORDER BY id) FROM home WHERE bike_id = 59")" \
        "4 from 2025-10-01, 15 from 2025-11-01" "велосипед 59 перевели 1 ноября"
    expect_same "$(gzip -dc out/home.tsv.gz | sed -n '253p')" $'252\t12\t10\t2026-07-01\t\\N' "пустой конец в файле — \\N"
    in_article "gzip -dc out/home.tsv.gz | sed -n '253p'" "команда в тексте"
    in_article $'252\t12\t10\t2026-07-01\t\\N' "строка файла в тексте"
    expect_same "$(ask "SELECT pg_relation_size('home_once') / 1024 || ' and ' || pg_relation_size('home') / 1024")" "24 and 16" \
        "индекс правила и таблица, КБ"

    section "Числа из текста"
    on="daterange(valid_from, valid_to) @> DATE"
    expect_same "$(ask "SELECT count(*) FILTER (WHERE $on '2026-07-01'), count(*) FILTER (WHERE $on '2026-12-01') FROM home WHERE station_id = 15")" \
        "2|6" "«Технопарк» 1 июля и 1 декабря"
    expect_same "$(ask "SELECT count(*) FILTER (WHERE valid_to IS NULL), count(*) FILTER (WHERE $on '2026-12-01') FROM home")" \
        "200|180" "без конца и в прокате"
    expect_same "$(ask "SELECT count(*), min(valid_from), max(valid_from) FROM home WHERE valid_from > DATE '2026-12-01'")" \
        "20|2027-04-01|2027-04-01" "двадцать приедут 1 апреля 2027 года"
    expect_same "$(ask "SELECT count(*) FILTER (WHERE $on '2026-11-01'), count(*) FILTER (WHERE daterange(valid_from, valid_to, '[]') @> DATE '2026-11-01'), count(*) FILTER (WHERE valid_to = DATE '2026-11-01') FROM home")" \
        "180|193|13" "1 ноября: конец не входит, входит, переведено"
    expect_same "$(ask "SELECT daterange('2026-04-01', '2026-06-01'), daterange('2026-04-01', NULL)")" \
        "[2026-04-01,2026-06-01)|[2026-04-01,)" "скобки по умолчанию и пустая граница"
    expect_same "$(ask "BEGIN; UPDATE bike SET home_station_id = 15 WHERE id = 59; ROLLBACK" | sed -n 2p)" "UPDATE 1" "первый UPDATE статьи"

    section "Команды SQL статьи, по порядку: вывод совпал целиком"
    out=$(sql_session velo_v2 2>&1); expect_ok $? "сеанс psql"; show "$out"
    expect_same "$(ask "SELECT count(*) FROM bike WHERE home_station_id = 15")" "0" "ROLLBACK вернул станции"
    expect_same "$(ask "SELECT count(*) FROM home WHERE bike_id = 12 AND $on '2026-12-07'")" "0" "дыра: 7 декабря велосипеда нет нигде"
    expect_contains "$(ask "UPDATE home SET valid_to = DATE '2026-12-01' WHERE id = 295")" '"home_days"' "end before start — отказ"
    expect_same "$(ask "UPDATE home SET valid_from = DATE '2026-12-05' WHERE id = 295")" "UPDATE 1" "5 декабря вернули"
    expect_contains "$(ask "INSERT INTO home VALUES (296, 12, 99, DATE '2020-01-01', DATE '2020-02-01')")" \
        "home_station_id_fkey" "станции 99 нет — внешний ключ"

    section "Сначала INSERT, потом UPDATE; UNIQUE вместо EXCLUDE"
    out=$(ask "BEGIN; INSERT INTO home VALUES (296, 12, 3, DATE '2026-12-20', NULL); UPDATE home SET valid_to = DATE '2026-12-20' WHERE id = 295; COMMIT")
    expect_contains "$out" '"home_once"' "порядок наоборот — отказ"
    out=$(ask "CREATE TEMP TABLE u (bike_id bigint, valid_from date, valid_to date, UNIQUE (bike_id, valid_from, valid_to)); INSERT INTO u VALUES (12, '2026-07-01', NULL), (12, '2026-12-05', NULL)")
    expect_contains "$out" "INSERT 0 2" "UNIQUE наложение пропустил"

    section "Пустота вместо \\N: дата — отказ, текст — молча пустая строка"
    out=$(printf '%s\n' 'CREATE TEMP TABLE t (d date);' "\\copy t FROM PROGRAM 'echo'" | psql -X -d "$db" 2>&1)
    expect_contains "$out" 'invalid input syntax for type date: ""' "дата"
    out=$(printf '%s\n' 'CREATE TEMP TABLE t (s text);' "\\copy t FROM PROGRAM 'echo'" "SELECT s = '' AS pusto FROM t;" | psql -X -At -d "$db" 2>&1)
    expect_same "$(tail -n 1 <<<"$out")" "t" "текст"

    section "Расширение: без него таблицы нет; права суперпользователя не нужны; в дамп попадает"
    createdb bez; db=bez
    out=$(grep -v '^CREATE EXTENSION' schema/velo.sql | psql -X -d bez 2>&1)
    expect_block "$out" 'ERROR:  data type bigint has no default operator class for access method "gist"' "вывод — как в статье"
    ask "CREATE ROLE prokat LOGIN; GRANT CREATE ON DATABASE bez TO prokat; GRANT CREATE ON SCHEMA public TO prokat" >/dev/null
    expect_same "$(PGUSER=prokat psql -X -d bez -Atc 'CREATE EXTENSION btree_gist WITH SCHEMA public' 2>&1)" "CREATE EXTENSION" "хватило CREATE на базу"
    createdb kopiya; db=kopiya
    pg_dump -Fc -d velo_v2 -f target/velo16.dump && pg_restore --no-owner --exit-on-error -d kopiya target/velo16.dump
    expect_ok $? "дамп развернулся"
    expect_same "$(ask "SELECT string_agg(conname, ' ' ORDER BY conname) FROM pg_constraint WHERE conrelid = 'home'::regclass AND contype IN ('c', 'x')")" \
        "home_days home_once" "оба правила доехали"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi

section "Стык на день раньше: сборка встала, выпуска нет"
v=$(make_variant gap); tag=$PWD
line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print(next(f for f in text.split("```")[1::2] if f.startswith("java\n// fragment: Homes.java")).splitlines()[2])
PY
)
edit "$v/$MAIN/gen/Homes.java" "out.set(i, old.closed(day));" "$line"
step_from_article "rm -rf out && java -cp target/classes example.velo.Main out small" "$step"
out=$(cd "$v" && bash -e "$tag/$step" 2>&1); expect_failed $? "сборка"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: home station history: errors 76, first: bike 5: gap from 2026-07-31 to 2026-08-01' "вывод — как в статье"
if [ -e "$v/out/manifest.json" ]; then fail "выпуск записан"; else pass "выпуска нет"; fi

section "Часть 4: ожидания трёх размеров — те же; прежние таблицы не тронуты"
step_from_article 'for profile in small medium full; do' "$step"
v=$(make_variant freeze); rm "$v"/expected/velo-data-v2-*.tsv; mkdir "$v/target"; cp -r target/classes "$v/target/"
(cd "$v" && sed '/^mvn /d' "$tag/$step" | bash -e >/dev/null 2>&1); expect_ok $? "freeze трижды"          # mvn verify уже прошла
if diff -r "$v/expected" expected >/dev/null; then pass "шесть файлов ожиданий — те же"; else fail "ожидания другие"; fi
expect_same "$(cat expected/velo-data-v2-*.tsv | grep -c "^home	294	a5de2a83bd688fce")" 3 "home во всех размерах одна"

section "Тесты части 4 краснеют: прежняя таблица другая; у старой записи поменялся не только конец"
v=$(make_variant old-tables); sed -i 's/^ride	1209/ride	1210/' "$v/expected/velo-data-v2-small.tsv"
log=$(cd "$v" && mvn -B -ntp test -Dtest=OldTablesTest 2>&1); expect_failed $? "OldTablesTest"
expect_contains "$log" "OldTablesTest.firstVersionIsTheBeginningOfTheSecond" "краснеет он"
v=$(make_variant other-field)
edit "$v/$MAIN/gen/Homes.java" "out.set(i, old.closed(day));" "out.set(i, new Home(old.id(), old.bikeId(), 1, old.from(), day));"
log=$(cd "$v" && mvn -B -ntp test -Dtest=HomesTest 2>&1); expect_failed $? "HomesTest"
expect_contains "$log" "HomesTest.longerPeriodOnlyClosesOldRecords" "краснеет он"
rm -rf ./out
