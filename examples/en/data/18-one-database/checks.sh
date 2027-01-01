# Английская редакция статьи 18 серии «Фабрика данных» (en/data/18-one-database.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 18) уже прошла. Здесь — дорога читателя, шаг за шагом: сосед не встаёт в базу
# проката; ключ не пересекает базы; две схемы одной командой; порядок в search_path; связь — отказ, NOT VALID, имя;
# набор выпустили заново, и связь пропала; дамп одной схемы без расширения. Команды берутся из текста статьи, вывод
# в тексте сверяется с прогоном. Postgres — свой, временный: кластер в /tmp, порт 5718, после проверок
# останавливается. Нет Postgres на машине — проверен один тест, и это сказано строкой. Не проверить здесь: Docker,
# Windows, другие версии Postgres. Общая база hammerhall-data — по её файлам, здесь не запускается.

ARTICLE=${LF:-${ROOT:-}}/en/data/18-one-database.md              # LF — проверка одной статьи, ROOT — вся сборка Ledger
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
LINK=x_tram_station_bike_station_id__velo_station
rm -rf ./out

# Куски ```sql до «Примера целиком» — из файлов песочницы: каждая строка есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {p: set(pathlib.Path(p).read_text(encoding="utf-8").splitlines()) for p in ("schema/base.psql", "schema/links.sql")}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang != "sql":
        continue
    seen += 1
    lines = [line for line in block.splitlines() if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or not seen else 0)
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

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }
expect_same() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3: $1 и $2"; fi; }
ask() { psql -d "$1" -Atc "$2" 2>&1; }

section "Код в тексте — из «Примера целиком»; файлы соседа — те, что создаёт команда"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
take "mkdir -p tram"
v=$(make_variant tsv); tag=$PWD; rm -f "$v"/tram/*.tsv
(cd "$v" && bash -e "$tag/$step"); expect_ok $? "команда из статьи"
for f in line station; do
    if cmp -s "$v/tram/$f.tsv" "tram/$f.tsv"; then pass "$f.tsv: байт в байт"; else fail "$f.tsv: файл другой"; fi
done
expect_same "$(tail -n +2 tram/line.tsv | wc -l)/$(tail -n +2 tram/station.tsv | wc -l)" "3/14" "3 маршрута, 14 остановок"
expect_same "$(awk -F '\t' '$2 == "Boatyard" { print $4 }' tram/station.tsv)" 17 "у «Затона» — станция 17"

section "Прокат лёг бы в схему соседа: краснеет everySetGoesToItsOwnSchema"
v=$(make_variant tram-first); sed -i 's/^SET search_path = velo;$/SET search_path = tram;/' "$v/schema/base.psql"
expect_not_contains "$(cat "$v/schema/base.psql")" "SET search_path = velo;" "правка легла"
take "mvn test -Dtest=BaseFilesTest"
out=$(cd "$v" && bash "$tag/$step" 2>&1); expect_failed $? "mvn test"
expect_block "$out" "[ERROR]   BaseFilesTest.everySetGoesToItsOwnSchema:61" "вывод — как в статье"
expect_contains "$out" "Tests run: 5, Failures: 1, Errors: 0" "упал он один"

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || ! command -v psql >/dev/null; then
    note "Postgres на этой машине нет: всё, кроме теста, НЕ проверено"
else
    pg=$(mktemp -d /tmp/velo-pg18.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=5718 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1" -l "$pg/log" -w start >/dev/null
    expect_ok $? "временный Postgres"; note "$(ask postgres 'show server_version')"

    section "Часть 1. Сосед не встаёт в базу проката"
    take "createdb proba"; sed -i '/^mvn verify$/d' "$step"   # она уже прошла
    out=$(bash "$step" 2>&1); expect_code $? 3 "вторая загрузка"
    expect_block "$out" "The database is ready." "вывод — как в статье"
    expect_same "$(ask proba "SELECT to_regclass('line') IS NULL")" t "маршрутов в базе не осталось"
    expect_same "$(ask proba "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")" 5 "прокат целиком — в public"

    section "Ключ не пересекает базы"
    take "createdb apart"; out=$(bash "$step" 2>&1); expect_failed $? "ключ в чужую базу"
    expect_block "$out" 'ERROR:  cross-database references are not implemented: "proba.public.station"' "вывод — как в статье"

    section "Часть 2. Два набора одной командой"
    take "createdb olkhovsk"; out=$(bash -e "$step" 2>&1); expect_ok $? "base.psql"
    expect_block "$out" "The shared database is ready." "вывод — как в статье"
    take "  && echo 'the dataset is the same'"; expect_same "$(bash "$step" 2>&1)" "the dataset is the same" "суммы пяти таблиц равны"
    take 'psql -d olkhovsk -c "\dn+ velo|tram"'
    expect_block "$(bash "$step" 2>&1)" " velo | postgres |                   | velo-data-v2, small" "подписи — как в статье"
    take "  FROM tram.station t JOIN velo.station v ON v.id = t.bike_station_id WHERE t.id = 5\""
    expect_block "$(bash "$step" 2>&1)" " Tech Park | Tech Park |    28" "отчёт на одной остановке — как в статье"

    section "Один запрос, два ответа — и отказ"
    take 'psql -d olkhovsk -c "SELECT count(*) FROM station"'
    out=$(bash "$step" 2>&1); expect_code $? 1 "короткое имя без списка"
    expect_same "$out" "$(python3 - "$ARTICLE" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print(next(f for f in text.split("```")[1::2] if f.startswith("\nSET\n16\n"))[1:], end="")
PY
)" "вывод — как в статье, целиком"
    expect_same "$(ask olkhovsk 'SHOW search_path')" '"$user", public' "список по умолчанию"

    section "Часть 3. Ключ не встал: «Затон» ведёт на станцию 17"
    take '  ADD FOREIGN KEY (bike_station_id) REFERENCES velo.station (id)"'
    out=$(bash "$step" 2>&1); expect_failed $? "обычный ключ"
    expect_block "$out" 'DETAIL:  Key (bike_station_id)=(17) is not present in table "station".' "вывод — как в статье"

    section "NOT VALID: новую строку не пустит; станцию, на которую смотрят, не отдаст"
    take "psql -d olkhovsk -c \"INSERT INTO tram.station VALUES (15, 'New Stop', 3, 99)\""
    out=$(bash "$step" 2>&1); expect_failed $? "остановка со станцией 99"
    expect_block "$out" 'DETAIL:  Key (bike_station_id)=(99) is not present in table "station".' "вывод — как в статье"
    out=$(psql -d olkhovsk -c BEGIN -c "INSERT INTO velo.station VALUES (17, 'Boatyard', 58.39, 36.26, 12)" \
        -c "DELETE FROM velo.station WHERE id = 17" -c ROLLBACK 2>&1)
    expect_contains "$out" "violates foreign key constraint \"$LINK\"" "станцию 17 удалить не дали"
    take 'psql -d olkhovsk -c "\d tram.station"'
    expect_block "$(bash "$step" 2>&1)" "Foreign-key constraints:" "NOT VALID видно в описании таблицы"
    out=$(psql -d olkhovsk -c "CREATE TEMP TABLE $(printf 'a%.0s' {1..70}) (id integer)" 2>&1)
    expect_contains "$out" "will be truncated to \"$(printf 'a%.0s' {1..63})\"" "имя длиннее 63 байт обрезано, об этом — NOTICE"

    section "Часть 4. Что уйдёт вместе со схемой"
    take 'psql -d olkhovsk -c "DROP SCHEMA velo"'
    out=$(bash "$step" 2>&1); expect_failed $? "без CASCADE"
    expect_block "$out" "HINT:  Use DROP ... CASCADE to drop the dependent objects too." "вывод — как в статье"
    expect_same "$(ask olkhovsk 'SELECT count(*) FROM velo.station')" 16 "ничего не удалено"

    section "Набор выпустили заново: связь пропала, 99 прошло"
    take 'psql -d olkhovsk -c "DROP SCHEMA velo CASCADE"'
    out=$(bash -e "$step" 2>&1); expect_ok $? "удалить, загрузить, вставить"
    expect_block "$out" "INSERT 0 1" "вывод — как в статье"
    links() { ask olkhovsk "SELECT count(*) FROM pg_constraint WHERE conname = '$LINK'"; }
    expect_same "$(links)" 0 "связи нет"
    expect_same "$(ask olkhovsk "SELECT obj_description('velo'::regnamespace) IS NULL")" t "подписи нет"
    psql -q -d olkhovsk -f schema/links.sql; expect_ok $? "links.sql при остановке 99 встаёт молча"
    psql -q -d olkhovsk -c "ALTER TABLE tram.station DROP CONSTRAINT $LINK"
    take 'psql -d olkhovsk -f schema/links.sql'
    out=$(bash -e "$step" 2>&1); expect_ok $? "вернуть, как было"
    expect_block "$out" "DELETE 1" "вывод — как в статье"
    expect_same "$(links)" 1 "связь на месте"
    expect_same "$(ask olkhovsk "SELECT obj_description('velo'::regnamespace)")" "velo-data-v2, small" "подпись на месте"

    section "Расширение: в чужой схеме уходит вместе с ней; дамп одной схемы его не везёт"
    out=$(createdb ext && psql -d ext -c "CREATE SCHEMA velo" -c "CREATE SCHEMA tram" -c "SET search_path = velo" \
        -c "CREATE EXTENSION btree_gist" -c "SET search_path = tram, velo" \
        -c "CREATE TABLE t (n integer, d daterange, CONSTRAINT once EXCLUDE USING gist (n WITH =, d WITH &&))" \
        -c "DROP SCHEMA velo CASCADE" 2>&1)
    expect_contains "$out" "extension btree_gist" "без WITH SCHEMA легло в velo и ушло"
    expect_contains "$out" "constraint once on table t" "а с ним — правило соседа"
    take "pg_dump -Fc -n velo -d olkhovsk -f target/velo.dump"
    out=$(bash "$step" 2>&1); expect_failed $? "дамп схемы в пустую базу"
    expect_block "$out" 'pg_restore: error: could not execute query: ERROR:  data type bigint has no default operator class for access method "gist"' "вывод — как в статье"
    expect_same "$(ask moved 'SELECT count(*) FROM velo.home')" 294 "строки доехали"
    expect_same "$(ask moved "SELECT count(*) FROM pg_constraint WHERE conname = 'home_once'")" 0 "правила нет"
    take 'psql -d moved -c "CREATE EXTENSION btree_gist"'
    out=$(bash -e "$step" 2>&1); expect_ok $? "сначала расширение"
    expect_same "$(ask moved "SELECT count(*) FROM pg_constraint WHERE conname = 'home_once'")" 1 "правило на месте"
    createdb whole; pg_dump -Fc -d olkhovsk -f target/whole.dump
    pg_restore --no-owner --exit-on-error -d whole target/whole.dump; expect_ok $? "дамп всей базы, без подготовки"
    expect_same "$(ask whole "SELECT count(*) FROM pg_constraint WHERE conname IN ('home_once', '$LINK')")" 2 "и правило, и связь на месте"
    createdb tramvai; pg_dump -Fc -n tram -d olkhovsk -f target/tram.dump
    out=$(pg_restore --no-owner --exit-on-error -d tramvai target/tram.dump 2>&1); expect_failed $? "дамп схемы tram"
    expect_contains "$out" 'schema "velo" does not exist' "споткнулся о связь"

    section "Связь сорвалась — наборы остались: общая база — не одна транзакция"
    v=$(make_variant strict); sed -i 's/ NOT VALID;$/;/' "$v/schema/links.sql"; cp -r out "$v/"
    createdb strict; out=$(cd "$v" && psql -q -d strict -v out=out -v profile=small -f schema/base.psql 2>&1)
    expect_code $? 3 "base.psql без NOT VALID"
    expect_contains "$out" "Key (bike_station_id)=(17)" "сорвалась связь"
    expect_same "$(ask strict 'SELECT count(*) FROM velo.station')/$(ask strict 'SELECT count(*) FROM tram.station')" "16/14" "оба набора в базе"

    section "Уборка из статьи"
    line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
print(re.search(r"`(dropdb proba[^`]*)`", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")).group(1))
PY
)
    bash -c "$line"; expect_ok $? "$line"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out
