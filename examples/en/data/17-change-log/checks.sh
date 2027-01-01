# Английская редакция статьи 17 серии «Фабрика данных» (en/data/17-change-log.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочницы velo (после статьи 17) уже прошла. Здесь — дорога читателя: каждый шаг ```bash взят из текста
# статьи и выполнен по порядку, вывод в тексте сверен с прогоном; потом — то, что статья обещает словами. Postgres —
# свой, временный: кластер в /tmp, порт 5617 (на минуту — второй, 5627), после проверок остановлен и удалён. Нет
# Postgres 16 или новее — статья не проверена, и это сказано строкой. Размеры журнала сверяем только порядком,
# lsn — никак. Не проверить здесь: Docker, Windows, источник и копию на разных машинах.

ARTICLE=${LF:-${ROOT:-}}/en/data/17-change-log.md               # LF — проверка одной статьи, ROOT — вся сборка Ledger
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
rm -rf ./out

# Куски ```java и сверка db_sums.sh до «Примера целиком» — из файлов песочницы: каждая строка есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [line.strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [*pathlib.Path("src").rglob("*.java"), pathlib.Path("tools/db_sums.sh")]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in paths}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if not (lang == "java" and not block.startswith("// fragment:") or block.startswith("for t in station")):
        continue
    seen += 1
    lines = [line for line in flat(block) if line]
    if not any(all(line in known for line in lines) for known in files.values()):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != 2 else 0)
PY
}

# Блок вывода из статьи (первый после команды, в котором есть эта строка) — весь в выводе прогона, по порядку.
# «…» — пропуск; пробелы и переносы не в счёт; размеры журнала сверяются без чисел. Аргументы: вывод, строка, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
def flat(text):
    text = re.sub(r'"(wal_level|logical)"', r"\1", text)          # кавычки у имён настроек — с 17-й версии
    return " ".join(re.sub(r"\b\d+ (?=[kM]B\b)", "N ", re.sub(r"[-+]{5,}", "", text)).split())
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f.splitlines()]
if not blocks:
    sys.exit("в статье нет такого блока")
real, at = flat(os.environ["OUT"]), 0
for piece in re.split(r"(?m)^…$", blocks[0]):
    found = real.find(flat(piece), at)
    if found < 0:
        sys.exit(f"нет в выводе: {flat(piece)[:300]}")
    at = found + len(flat(piece))
PY
    then pass "$3"; else fail "$3"; show "$1"; fi
}

# Шаг из статьи: блок ```bash, в котором есть эта строка, — выполнить здесь же, чтобы переменные SEE и SLOTS дожили
# до следующих шагов. Паузы читателя заменяет ожидание: медленная машина не покраснеет зря. Вывод — в $out.
run_step() {
    if ! python3 - "$ARTICLE" "$1" >"$step" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if len(found) != 1:
    sys.exit(f"блоков с такой строкой: {len(found)}")
print(found[0], end="")
PY
    then fail "шага нет в статье: $1"; out=""; return; fi
    sed -i '/^mvn verify$/d; s/^sleep [0-9]*$/caught_up/; s/^sudo systemctl restart postgresql$/restart_pg/' "$step"
    # shellcheck disable=SC1090
    . "$step" >target/shag.txt 2>&1
    out=$(cat target/shag.txt)
}

expect_same() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3: $1 и $2"; fi; }
expect_differ() { if [ "$1" != "$2" ]; then pass "$3"; else fail "$3: одно и то же — $1"; fi; }
expect_between() { if [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; then pass "$4"; else fail "$4: $1 — не от $2 до $3"; fi; }
in_article() { if grep -qF -- "$1" "$ARTICLE"; then pass "$2"; else fail "$2: в статье нет «$1»"; fi; }
ask() { psql -d "$1" -Atc "$2"; }
quiet() { psql -q -d "$1" -v ON_ERROR_STOP=1 -c "$2" >/dev/null; }

section "Код в тексте — из «Примера целиком»; тестов 179, все зелёные; числа начала статьи"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 179 "тестов"; in_article "The build has 179 tests" "число в тексте"
expect_same "$(awk 'NR > 1 { s += $2 } END { print s }' expected/velo-data-v2-full.tsv)" 119017 "строк в полном наборе — 119 тысяч"

section "Из db_sums.sh убрали home: краснеет LoadFileTest"
v=$(make_variant no-home); sed -i 's/ride home; do/ride; do/' "$v/tools/db_sums.sh"
if cmp -s "$v/tools/db_sums.sh" tools/db_sums.sh; then fail "правка не легла"; fi
log=$(cd "$v" && mvn -B -ntp test -Dtest=LoadFileTest 2>&1); expect_failed $? "mvn test"
expect_contains "$log" "LoadFileTest.everyTableIsSummed" "назван тот тест"

section "Свой Postgres"
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }   # root Postgres не пускает
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || [ "$(basename "$(dirname "$PG_BIN")")" -lt 16 ]; then
    note "Postgres 16 или новее на этой машине нет: статья НЕ проверена"
else
    pg=$(mktemp -d /tmp/velo-pg17.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=5617 PGUSER=postgres       # их же видит сервер: CONNECTION 'dbname=velo' ведёт к нему
    start_pg() { as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1 $*" -l "$pg/log" -w start >/dev/null 2>&1; }
    restart_pg() { as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast -w stop >/dev/null; start_pg; }
    # Все подписчики подключены и подтвердили всё, что записано к этой минуте; новые таблицы перевезены.
    caught_up() {
        local lsn; lsn=$(ask velo "SELECT pg_current_wal_lsn()")
        for _ in $(seq 240); do
            [ "$(ask velo "SELECT count(*) FROM pg_replication_slots WHERE NOT active OR confirmed_flush_lsn < '$lsn'")" = 0 ] \
                && [ "$(ask velo_copy "SELECT count(*) FROM pg_subscription_rel WHERE srsubstate <> 'r'")" = 0 ] && return
            sleep 0.5
        done
        fail "подписка не догнала за две минуты"
    }
    in_log() {   # строка в логе сервера, до минуты ожидания: подписка повторяет попытку раз в несколько секунд
        for _ in $(seq 120); do if sed -E 's/"(wal_level|logical)"/\1/g' "$pg/log" | grep -F -- "$1" >/dev/null; then pass "$2"; return; fi; sleep 0.5; done
        fail "$2: в логе нет «$1»"
    }
    behind() { ask velo "SELECT pg_wal_lsn_diff(pg_current_wal_lsn(), confirmed_flush_lsn)::bigint FROM pg_replication_slots WHERE slot_name = 'velo_copy'"; }
    sums() { bash tools/db_sums.sh "$1"; }

    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    start_pg; expect_ok $? "временный Postgres"; note "PostgreSQL $(ask postgres "SHOW server_version")"
    major=$(($(ask postgres "SHOW server_version_num") / 10000))                 # статья называет, чем отличаются 17, 18 и 19

    section "Часть 1. Две базы: число строк сходится, сумма содержимого — нет"
    run_step "dropdb --if-exists velo_copy"
    expect_contains "$out" "RELEASE IS OK" "выпуск"; expect_same "$(grep -c '^The database is ready.$' <<<"$out")" 2 "загрузок две"
    expect_same "$(sums velo)" "$(sums velo_copy)" "базы одинаковы"
    run_step "for b in velo velo_copy; do psql -d \$b -Atc \"SELECT count(*), sum(price) FROM ride\"; done"
    expect_block "$out" "111632|26407371.05" "вывод — как в статье"
    out=$(diff <(sums velo) <(sums velo_copy)); expect_block "$out" "4c4" "сверка назвала ride"
    run_step 'psql -q -d velo -c "UPDATE ride SET price = 284.80 WHERE id = 2"'
    expect_block "$out" "the copy is the same" "цену вернули — копия та же"
    expect_differ "$(ask velo "COPY ride TO STDOUT" | sha256sum)" "$(ask velo_copy "COPY ride TO STDOUT" | sha256sum)" "без ORDER BY суммы разные"
    run_step "head -5 target/day.sql"
    expect_block "$out" "BEGIN;" "день — как в статье"
    expect_same "$(grep -cE '^(UPDATE|INSERT)' target/day.sql)" 60 "строк за день — 60"
    expect_same "$(grep -cE '^(BEGIN|INSERT INTO ri)' target/day.sql)" 54 "транзакций — 54"

    section "Часть 2. Журнал глазами"
    run_step "psql -d velo -c \"SELECT pg_create_logical_replication_slot('look', 'test_decoding')\""
    if [ "$major" -ge 19 ]; then
        expect_contains "$out" "(look," "с 19-й версии перевод включился сам"
        in_article "SELECT pg_drop_replication_slot('look')" "закладку велено удалить"; quiet velo "SELECT pg_drop_replication_slot('look')"
    else expect_block "$out" "ERROR:  logical decoding requires wal_level >= logical" "без настройки — отказ"; fi
    run_step 'psql -d velo -c "ALTER SYSTEM SET wal_level = logical"'
    expect_same "$(ask velo "SHOW wal_level")" replica "до перезапуска — прежняя"
    run_step 'psql -d velo -Atc "SHOW wal_level"'; expect_block "$out" "logical" "после — logical"
    psql -d velo -c "SELECT pg_sleep(9)" >/dev/null & sleep 1
    expect_contains "$(createdb -T velo zanyata 2>&1)" "is being accessed by other users" "к velo подключены — -T отказал"; wait $!
    run_step "createdb -T velo look"; expect_block "$out" "look" "закладка"
    run_step 'SEE="SELECT data FROM pg_logical_slot_get_changes('"'look'"', NULL, NULL,'
    expect_block "$out" "table public.home: INSERT: id[bigint]:295 bike_id[bigint]:27 station_id[integer]:14" "перевод — как в статье"
    expect_same "$(ask look "$SEE")" "" "второй раз — пусто"
    quiet look "INSERT INTO rider VALUES (7000, 'Trial', '2026-12-01')"
    peek=${SEE/get_changes/peek_changes}
    expect_same "$(ask look "$peek")" "$(ask look "$peek")" "peek закладку не двигает"; expect_contains "$(ask look "$SEE")" "7000" "get потом прочёл то же"
    run_step 'psql -d look -c "BEGIN" -c "DELETE FROM home WHERE id = 1" -c "ROLLBACK"'
    expect_same "$out" $'BEGIN\nDELETE 1\nROLLBACK' "отменённого в журнале нет"
    run_step 'psql -q -d look -c "ALTER TABLE home REPLICA IDENTITY FULL"'
    expect_block "$out" "table public.home: DELETE: id[bigint]:295" "DEFAULT — ключ, FULL — вся строка"
    run_step "dropdb look"; expect_same "$(ask velo "SELECT count(*) FROM pg_replication_slots")" 0 "закладка ушла вместе с базой"

    section "Часть 3. Закладка, день, подписка — копия та же"
    run_step 'psql -d velo -c "CREATE PUBLICATION velo FOR ALL TABLES"'; expect_block "$out" "CREATE PUBLICATION" "вывод — как в статье"
    run_step "psql -q -d velo -f target/day.sql"; expect_block "$out" "3,5c3,5" "копия отстала на день"
    run_step 'SLOTS="SELECT slot_name, active,'; expect_block "$out" " velo_copy | f      | 311 kB" "вывод — как в статье"
    expect_between "$(behind)" 100000 3000000 "отставание — сотни килобайт: $(behind)"
    run_step 'psql -d velo_copy -c "CREATE SUBSCRIPTION velo_copy CONNECTION '"'dbname=velo'"' PUBLICATION velo'
    expect_block "$out" "CREATE SUBSCRIPTION" "копия та же"

    section "Закладка после дня: подписка жива, а дня нет"
    run_step "createdb late"; expect_contains "$out" "CREATE SUBSCRIPTION" "подписка создана"
    run_step 'for b in velo velo_copy late; do psql -d $b -Atc "SELECT price FROM ride WHERE id = 2"; done'
    expect_block "$out" "200.00" "свежая правка доехала до обеих копий"
    out=$(diff <(sums velo) <(sums late)); expect_block "$out" "< ride      111665  82c48d589f8f06c4…" "дня нет"
    expect_same "$(ask late "SELECT subenabled FROM pg_subscription WHERE subname = 'late'")" t "подписка включена"
    expect_same "$(ask late "SELECT apply_error_count FROM pg_stat_subscription_stats WHERE subname = 'late'")" 0 "ошибок нет"
    expect_same "$(sums velo)" "$(sums velo_copy)" "первая копия та же"
    run_step "dropdb late"; expect_block "$out" "DROP SUBSCRIPTION" "вывод — как в статье"
    expect_same "$(ask velo "SELECT string_agg(slot_name, ' ') FROM pg_replication_slots")" velo_copy "закладка late снята"

    section "Закладка раньше публикации; подписка сама ставит закладку на своём же сервере"
    createdb a; createdb b; quiet a "CREATE TABLE t (id int PRIMARY KEY)"; quiet b "CREATE TABLE t (id int PRIMARY KEY)"
    quiet a "SELECT pg_create_logical_replication_slot('early', 'pgoutput')"
    quiet a "INSERT INTO t VALUES (1)"; quiet a "CREATE PUBLICATION early FOR ALL TABLES"
    quiet b "CREATE SUBSCRIPTION early CONNECTION 'dbname=a' PUBLICATION early WITH (slot_name = 'early', create_slot = false, copy_data = false)"
    if [ "$major" -ge 18 ]; then
        in_log 'skipped loading publication "early"' "с 18-й версии — только предупреждение"; quiet a "INSERT INTO t VALUES (2)"
        for _ in $(seq 60); do [ -z "$(ask b "SELECT id FROM t WHERE id = 2")" ] || break; sleep 0.5; done
        expect_same "$(ask b "SELECT string_agg(id::text, ' ') FROM t")" 2 "строки, вписанной до публикации, в копии нет"
    else in_log 'publication "early" does not exist' "подписка встала"; fi
    quiet b "ALTER SUBSCRIPTION early DISABLE"; quiet b "ALTER SUBSCRIPTION early SET (slot_name = NONE)"; quiet b "DROP SUBSCRIPTION early"
    for _ in $(seq 60); do ask a "SELECT pg_drop_replication_slot('early')" >/dev/null 2>&1 && break; sleep 0.5; done
    out=$(PGOPTIONS='-c statement_timeout=5s' psql -d b -c "CREATE SUBSCRIPTION s CONNECTION 'dbname=a options=-cstatement_timeout=0' PUBLICATION early" 2>&1)
    expect_contains "$out" "statement timeout" "не ответила за пять секунд"
    out=$(psql -d a -c "CREATE TABLE note (body text)" -c "INSERT INTO note VALUES ('a')" -c "UPDATE note SET body = 'b'" 2>&1)
    expect_contains "$out" 'cannot update table "note" because it does not have a replica identity' "без ключа отказал источник"
    expect_contains "$out" "INSERT 0 1" "а INSERT прошёл"
    dropdb --force b; dropdb --force a
    for _ in $(seq 60); do [ "$(ask velo "SELECT count(*) FROM pg_replication_slots")" = 1 ] && break; sleep 0.5; done
    expect_same "$(ask velo "SELECT string_agg(slot_name, ' ') FROM pg_replication_slots")" velo_copy "лишних закладок нет"

    section "Два сервера, одна команда без WITH: пишем до неё, во время и после"
    export PG2=5627; mkdir "$pg/two"; [ "$(id -u)" != 0 ] || chown postgres "$pg/two"
    as_pg "$PG_BIN/initdb" -D "$pg/two/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/two/data" -o "-p $PG2 -k $pg/two -c listen_addresses=127.0.0.1" -l "$pg/two/log" -w start >/dev/null
    createdb -p "$PG2" velo_copy; pg_dump -s --no-publications -d velo | psql -q -p "$PG2" -d velo_copy >/dev/null
    touch target/pishem
    ( n=0; while [ -e target/pishem ]; do n=$((n + 1)); echo "UPDATE ride SET price = price + 0.01 WHERE id = $((n % 5000 + 10));"; done | psql -q -d velo ) &
    writer=$!; sleep 1
    before=$(ask velo "SELECT sum(price) FROM ride")
    out=$(psql -p "$PG2" -d velo_copy -c "CREATE SUBSCRIPTION two CONNECTION 'host=127.0.0.1 port=$PGPORT dbname=velo user=postgres' PUBLICATION velo" 2>&1)
    expect_contains "$out" 'created replication slot "two" on publisher' "закладку поставила сама"
    for _ in $(seq 120); do [ "$(psql -p "$PG2" -d velo_copy -Atc "SELECT count(*) FROM pg_subscription_rel WHERE srsubstate <> 'r'")" = 0 ] && break; sleep 0.5; done
    after=$(ask velo "SELECT sum(price) FROM ride"); expect_differ "$before" "$after" "пока копировала, цены менялись"
    sleep 1; rm target/pishem; wait "$writer"; caught_up
    expect_same "$(PGPORT=$PG2 sums velo_copy)" "$(sums velo)" "копия на втором сервере — та же"
    psql -q -p "$PG2" -d velo_copy -c "DROP SUBSCRIPTION two" >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/two/data" -m fast -w stop >/dev/null; rm -rf "${pg:?}/two"
    expect_same "$(sums velo)" "$(sums velo_copy)" "и первая копия та же"

    section "Часть 4. Забытая закладка держит журнал"
    run_step 'psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy DISABLE"'; expect_block "$out" " velo_copy | f      | 69 MB" "вывод — как в статье"
    expect_between "$(behind)" 40000000 200000000 "журнала — десятки мегабайт: $(behind)"
    run_step 'psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy ENABLE"'
    for _ in $(seq 240); do [ "$(behind)" -le 100000 ] && break; sleep 0.5; done      # догоняя, копия сама пишет журнал того же сервера
    expect_contains "$out" "| t " "читатель вернулся"; expect_between "$(behind)" 0 100000 "догнал: осталось $(behind) байт"
    expect_same "$(sums velo)" "$(sums velo_copy)" "копия та же"

    section "Новая таблица: строки не приехали, ошибки нет; REFRESH PUBLICATION"
    run_step "    psql -q -d \$b -c \"CREATE TABLE note (id int PRIMARY KEY, body text)\""; expect_same "$out" 0 "в копии пусто"
    if grep -q 'public.note' "$pg/log"; then fail "в логе есть слово о note"; else pass "в логе о note ни слова"; fi
    expect_same "$(sums velo)" "$(sums velo_copy)" "сверка тоже молчит"
    run_step 'psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy REFRESH PUBLICATION"'; expect_same "$out" $'ALTER SUBSCRIPTION\n1' "после REFRESH строка на месте"

    section "Что останавливает копию: столбец, запись руками; внешний ключ копия не проверяет"
    quiet velo "ALTER TABLE rider ADD COLUMN phone text"; quiet velo "INSERT INTO rider VALUES (6891, 'Anna Spokoplay', '2026-12-02', '+7 900 000-00-00')"
    in_log 'logical replication target relation "public.rider" is missing replicated column: "phone"' "нет столбца — копия встала"
    expect_same "$(ask velo_copy "SELECT count(*) FROM rider WHERE id = 6891")" 0 "строки нет"
    quiet velo_copy "ALTER TABLE rider ADD COLUMN phone text"; caught_up
    expect_same "$(ask velo_copy "SELECT count(*) FROM rider WHERE id = 6891")" 1 "добавили столбец — догнала сама"
    quiet velo_copy "INSERT INTO rider VALUES (6892, 'Stray Record', '2026-12-02')"; quiet velo "INSERT INTO rider VALUES (6892, 'Boris Hubochase', '2026-12-02')"
    if [ "$major" -ge 18 ]; then in_log 'conflict=insert_exists' "запись руками — копия встала"
    else in_log 'duplicate key value violates unique constraint "rider_pkey"' "запись руками — копия встала"; fi
    quiet velo_copy "DELETE FROM rider WHERE id = 6892"; caught_up; expect_same "$(sums velo)" "$(sums velo_copy)" "лишнее убрали — догнала"
    quiet velo_copy "DELETE FROM rider WHERE id = 6892"
    quiet velo "INSERT INTO ride VALUES (111666, 1, 6892, 1, 2, '2026-12-02T09:00:00Z', '2026-12-02T09:05:00Z', 74)"; caught_up
    expect_same "$(ask velo_copy "SELECT count(*) FROM ride WHERE id = 111666")" 1 "поездка без клиента легла в копию молча"

    section "Убери за собой; предел журнала; wal_level при живой закладке"
    run_step 'psql -d velo_copy -c "DROP SUBSCRIPTION velo_copy"'; expect_block "$out" "DROP PUBLICATION" "вывод — как в статье"
    quiet velo "SELECT pg_create_logical_replication_slot('velo_copy', 'pgoutput')"; quiet velo "CREATE PUBLICATION velo FOR ALL TABLES"
    expect_same "$(ask velo "SHOW max_slot_wal_keep_size")" -1 "по умолчанию предела нет"
    quiet velo "ALTER SYSTEM SET max_slot_wal_keep_size = '32MB'"; quiet velo "SELECT pg_reload_conf()"
    for _ in 1 2 3; do quiet velo "UPDATE ride SET price = price"; done; quiet velo CHECKPOINT
    quiet velo_copy "CREATE SUBSCRIPTION velo_copy CONNECTION 'dbname=velo' PUBLICATION velo WITH (slot_name = 'velo_copy', create_slot = false, copy_data = false)"
    if [ "$major" -ge 18 ]; then in_log 'ERROR:  can no longer access replication slot "velo_copy"' "сервер пожертвовал копией"
    else in_log 'ERROR:  can no longer get changes from replication slot "velo_copy"' "сервер пожертвовал копией"; fi
    psql -q -d velo_copy -c "DROP SUBSCRIPTION velo_copy" >/dev/null 2>&1
    quiet velo "SELECT pg_create_logical_replication_slot('x', 'pgoutput')"; quiet velo "ALTER SYSTEM RESET wal_level"
    if [ "$major" -ge 19 ]; then restart_pg; expect_ok $? "с 19-й версии запустился и с закладкой"
    else
        restart_pg; expect_failed $? "перезапуск с забытой закладкой"
        in_log 'FATAL:  logical replication slot "x" exists, but wal_level < logical' "причина — в логе"; start_pg -c wal_level=logical
    fi
    quiet velo "SELECT pg_drop_replication_slot('x')"; restart_pg; expect_ok $? "закладку сняли — запустился"

    section "Сервер упал: журнал вернул подтверждённое"
    quiet velo CHECKPOINT; quiet velo "UPDATE ride SET price = 201 WHERE id = 2"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m immediate -w stop >/dev/null; start_pg
    expect_same "$(ask velo "SELECT price FROM ride WHERE id = 2")" 201.00 "правка на месте"
    expect_contains "$(cat "$pg/log")" "redo starts" "сервер перечитал журнал"

    section "Уборка из статьи"
    line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
print(re.search(r"`(dropdb velo &&[^`]*)`", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")).group(1))
PY
)
    bash -c "$line"; expect_ok $? "$line"
    expect_same "$(ask postgres "SELECT count(*) FROM pg_database WHERE datname LIKE 'velo%' OR datname IN ('look', 'late')")" 0 "баз статьи не осталось"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast -w stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out
