# Английская редакция статьи 20 серии «Фабрика данных» (en/data/20-raw-json.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 20) уже прошла. Здесь — дорога читателя: набор с сообщениями станций и новая
# база, беда, вычисляемый столбец, строгий и прощающий, json и jsonb, черта в файле для COPY. Команды SQL берутся
# из текста и идут в одно окно psql, как у читателя; вывод в тексте сверяется с прогоном целиком. Postgres — свой,
# временный: кластер в /tmp, порт 5820, после проверок останавливается. Нет Postgres на машине — проверены только код
# и тесты, и это сказано строкой. Не проверить здесь: Docker, Windows, другие версии Postgres.

ARTICLE=${LF:-${ROOT:-}}/en/data/20-raw-json.md                  # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
tag=$PWD
rm -rf ./out

# Два куска кода в тексте — из файлов песочницы, строка в строку: таблица из velo.sql и одна строка ColType.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, sys
body = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
blocks = body.split("```")[1::2]
table = [b[4:] for b in blocks if b.startswith("sql\nCREATE TABLE message (")]
java = [b[5:].strip() for b in blocks if b.startswith("java\n")]
ok = len(table) == 1 and table[0] in pathlib.Path("schema/velo.sql").read_text(encoding="utf-8") and len(java) == 1 \
    and java[0] in pathlib.Path("src/main/java/example/velo/schema/ColType.java").read_text(encoding="utf-8")
print(f"таблиц: {len(table)}, строк Java: {len(java)}")
sys.exit(0 if ok else 1)
PY
}

# Каждый ```sql, за которым сразу стоит вывод, — в базу, по порядку и в одном окне psql: SET из первого действует
# до конца. Вывод обязан совпасть целиком, кроме пробелов в конце строк. Аргументы: база, сколько команд ждём.
sql_session() {
    python3 - "$ARTICLE" "$1" "$2" <<'PY'
import pathlib, subprocess, sys
body = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
parts, seen, bad = body.split("```"), 0, 0
psql = subprocess.Popen(["psql", "-X", "-d", sys.argv[2]], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, text=True, encoding="utf-8")
def clean(lines):
    return [line.rstrip() for line in lines if line.strip()]
for i in range(1, len(parts) - 2, 2):
    if not parts[i].startswith("sql\n") or parts[i + 1].strip() or not parts[i + 2].startswith("\n"):
        continue
    seen += 1
    psql.stdin.write(parts[i][4:] + "\n\\echo __KONEC__\n")
    psql.stdin.flush()
    real = []
    for line in psql.stdout:
        if line.strip() == "__KONEC__":
            break
        real.append(line)
    if clean(real) != clean(parts[i + 2].splitlines()):
        bad += 1
        print("вывод другой:", parts[i].splitlines()[1], "".join(real), sep="\n")
psql.stdin.close()
psql.wait()
print(f"команд с выводом: {seen}, разошлись: {bad}")
sys.exit(1 if bad or seen != int(sys.argv[3]) else 0)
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

# Блок ```bash из статьи, в котором есть эта строка, — в файл $step. Аргумент: строка.
take() {
    if python3 - "$ARTICLE" "$1" >"$step" <<'PY'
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

section "Код в тексте — из песочницы; правки руками на месте; тестов 205"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
expect_edit '| `message.tsv.gz` | what the stations said about themselves, whole JSON | the `velo` generator |' release/SOURCE.md
expect_edit '| `message` | 6816 | 6816 | 6816 |' release/SOURCE.md
expect_edit 'Stations with their messages, bikes, home stations, and the calendar are the same in every size; riders and rides in `small` are about a hundredth of `full`,' release/SOURCE.md
expect_edit 'Generated data (`bike`, `rider`, `ride`, `home`, `calendar`, `message`) is CC0 1.0: use it anywhere, paid work included, with no need' release/SOURCE.md
expect_edit 'for (String same : List.of("station", "bike", "home", "calendar", "message")) {' src/test/java/example/velo/VeloContractTest.java
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 205 "тестов"; in_article "The build has 205 tests" "число в тексте"

section "Черту не удвоили: краснеет backslashInJsonIsDoubled; столбец спорит с телом: columnsRepeatTheBody"
bad=$(make_variant one-backslash); edit "$bad/$MAIN/schema/ColType.java" '.replace("\\", "\\\\")' ''
log=$(cd "$bad" && mvn -B -ntp test -Dtest=TableTest 2>&1); expect_failed $? "TableTest"
expect_contains "$log" "TableTest.backslashInJsonIsDoubled" "краснеет он"
v=$(make_variant two-answers); edit "$v/$MAIN/gen/Messages.java" 'body.put("faulty", faulty);' 'body.put("faulty", faulty > 0 ? 1 : 0);'
log=$(cd "$v" && mvn -B -ntp test -Dtest=MessagesTest 2>&1); expect_failed $? "MessagesTest"
expect_contains "$log" "MessagesTest.columnsRepeatTheBody" "краснеет он"

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || [ "$(basename "$(dirname "$PG_BIN")")" -lt 16 ]; then
    note "Postgres 16 или новее на этой машине нет: всё, кроме кода и тестов, НЕ проверено"
else
    pg=$(mktemp -d /tmp/velo-pg20.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=5820 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1" -l "$pg/log" -w start >/dev/null
    expect_ok $? "временный Postgres"; note "PostgreSQL $(psql -X -d postgres -Atc 'show server_version' 2>&1)"
    db=velo_raw
    ask() { PGTZ=UTC psql -X -d "$db" -Atc "$1" 2>&1; }
    put() { ask "INSERT INTO message (id, station_id, received_at, faulty, body) VALUES (6817, ${2:-7}, now(), 0, '$1')"; }

    section "Набор с сообщениями — в новую базу"
    rm -rf target/expected-was; cp -r expected target/expected-was; cp schema/velo.sql target/velo-was.sql
    take "createdb velo_raw"; sed -i '/^mvn /d' "$step"        # mvn verify уже прошла
    out=$(bash -e "$step" 2>&1); expect_ok $? "команды из статьи"
    expect_block "$out" "schema/velo.sql: tables 7" "вывод — как в статье"
    if diff -r expected target/expected-was >/dev/null && cmp -s schema/velo.sql target/velo-was.sql; then
        pass "схема и ожидания — те же, что в репозитории"; else fail "Ddl или freeze написали другое"; fi

    section "Числа из текста"
    expect_same "$(ask "SELECT count(*), count(DISTINCT station_id), count(DISTINCT received_at::date) FROM message")" \
        "6816|16|426" "сообщений, станций, дней"
    expect_same "$(ask "SELECT count(*), min(received_at)::date, max(received_at)::date FROM message WHERE body->>'battery' IS NOT NULL")" \
        "2448|2026-07-01|2026-11-30" "заряд — с 1 июля, в 2448 сообщениях"
    expect_same "$(ask "SELECT string_agg(station_id || ' ' || received_at::date, ', ' ORDER BY id) FROM message WHERE id IN (4358, 4380)")" \
        "7 2026-06-30, 7 2026-07-01" "два утра станции 7"
    expect_same "$(ask "SELECT min(extract(hour FROM received_at + interval '3 hours')), max(extract(hour FROM received_at + interval '3 hours')) FROM message")" \
        "5|5" "приходят в шестом часу утра"

    section "Команды SQL статьи, в одном окне psql: вывод совпал целиком"
    out=$(sql_session velo_raw 10 2>&1); expect_ok $? "сеанс psql"; show "$out"

    section "Чего ждать от прощающего столбца — и чего нет"
    expect_same "$(ask "SELECT count(*), count(battery) FROM message")" "6816|2448" "пробное сообщение убрано, заряд на месте"
    for body in '{"station":7,"battery":null}' '{"station":7}'; do
        expect_same "$(put "$body")" "INSERT 0 1" "принято: $body"
        expect_same "$(ask "SELECT battery IS NULL FROM message WHERE id = 6817")" t "столбец пуст"
        ask "DELETE FROM message WHERE id = 6817" >/dev/null
    done
    expect_contains "$(put '{"battery":8700000000}')" "integer out of range" "число больше двух миллиардов — отказ"
    out=$(ask "BEGIN; ALTER TABLE message DROP COLUMN battery; ALTER TABLE message ADD COLUMN battery numeric GENERATED ALWAYS AS
        (CASE WHEN jsonb_typeof(body->'battery') = 'number' THEN (body->'battery')::numeric END) STORED;
        INSERT INTO message (id, station_id, received_at, faulty, body) VALUES (6817, 7, now(), 0, '{\"battery\":8700000000}')
        RETURNING battery; ROLLBACK")
    expect_contains "$out" "8700000000" "numeric его принял"
    expect_contains "$(put '{}' 99)" "message_station_id_fkey" "станции 99 нет — внешний ключ"
    expect_contains "$(put '[]')" '"message_object"' "список вместо объекта — отказ"
    expect_contains "$(put '5')" '"message_object"' "число вместо объекта — отказ"
    expect_same "$(ask "BEGIN; UPDATE message SET faulty = 9 WHERE id = 6816; ROLLBACK" | sed -n 2p)" "UPDATE 1" "faulty поправить можно"

    section "Тот же файл — в таблицу с вычисляемым столбцом; один знак процента в файле"
    strict="ALTER TABLE message DROP COLUMN battery; ALTER TABLE message ADD COLUMN battery integer GENERATED ALWAYS AS ((body->>'battery')::integer) STORED"
    load() { printf '%s\n' "BEGIN;" "$strict;" "TRUNCATE message;" "\\copy message FROM PROGRAM '$1' WITH (FORMAT text, HEADER true)" \
        "SELECT count(*), count(battery) FROM message;" "ROLLBACK;" | psql -X -At -d "$db" 2>&1; }
    expect_contains "$(load 'gzip -dc out/message.tsv.gz')" "6816|2448" "загрузился, шестой столбец посчитан"
    gzip -dc out/message.tsv.gz | sed '4381s/"battery":50/"battery":"50%"/' >target/procent.tsv
    out=$(load 'cat target/procent.tsv')
    expect_contains "$out" 'invalid input syntax for type integer: "50%"' "одно значение — отказ"
    expect_not_contains "$out" "COPY 6" "не загружено ни строки"

    section "Столбец переписывает таблицу и запирает её; место"
    was=$(ask "SELECT pg_relation_filenode('message')")
    out=$(ask "BEGIN; $strict; SELECT 'lock ' || mode FROM pg_locks WHERE relation = 'message'::regclass; SELECT 'file ' || pg_relation_filenode('message'); ROLLBACK")
    expect_contains "$out" "lock AccessExclusiveLock" "таблица заперта"
    expect_not_contains "$out" "file $was" "файл таблицы — новый"
    createdb size; psql -X -q -d size -v out=out -v profile=small -f schema/load.psql >/dev/null; db=size
    ask "CREATE TABLE message_short AS SELECT id, station_id, received_at, faulty FROM message" >/dev/null
    sizes=$(ask "SELECT round(pg_table_size('message') / 1048576.0, 1), round(pg_table_size('message_short') / 1048576.0, 1)")
    expect_same "$sizes" "1.3|0.5" "с телом и без, МБ"; dropdb size; db=velo_raw

    section "Время без пояса — разное в разных окнах; json и text терпимее, чем jsonb"
    at() { PGTZ=$1 psql -X -d "$db" -Atc "SELECT extract(epoch FROM '2026-07-01 05:00'::timestamptz)::bigint"; }
    if [ "$(at UTC)" != "$(at Europe/Moscow)" ]; then pass "5 утра — два момента"; else fail "пояс соединения не при чём"; fi
    expect_same "$(ask "SELECT '{\"note\":\"\\u0000\"}'::json")" '{"note":"\u0000"}' "json знак с номером ноль пропустил"

    section "Часть 4. Две черты в файле, одна в базе"
    take "gzip -dc out/message.tsv.gz | sed -n '3p' | cut -d, -f5"
    out=$(bash "$step" 2>&1); expect_block "$out" "$out" "строка файла — как в статье"
    expect_contains "$out" '\\"sticks\\"' "черт две"
    expect_contains "$(ask "SELECT body FROM message WHERE id = 2")" 'the lock \"sticks\"' "в базе — одна"

    section "Порча без ошибки"
    take "cat > target/note.tsv <<'EOF'"
    out=$(bash -e "$step" 2>&1); expect_ok $? "загрузка без ошибки"
    expect_block "$out" ' {"note": "dock 4 wonu2019t open"}' "вывод — как в статье"
    sed -i 's/\\/\\\\/' target/note.tsv
    psql -X -q -d "$db" -c "TRUNCATE note" -c "\copy note FROM 'target/note.tsv'"
    expect_same "$(ask "SELECT body->>'note' FROM note")" "dock 4 won’t open" "с двумя чертами — «№»"
    expect_same "$(ask "TRUNCATE note; INSERT INTO note VALUES ('{\"note\":\"dock 4 won\\u2019t open\"}'); SELECT body->>'note' FROM note" | tail -1)" \
        "dock 4 won’t open" "через INSERT — с одной"

    section "Черту не удвоили: выпуск в порядке, загрузка встала"
    take "createdb velo_bad"
    out=$(cd "$bad" && bash "$tag/$step" 2>&1); expect_failed $? "загрузка"
    expect_block "$out" "psql:schema/load.psql:25: ERROR:  invalid input syntax for type json" "вывод — как в статье"
    expect_same "$(psql -X -d velo_bad -Atc "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")" 0 "таблиц в базе нет"
    release() { (cd "$bad" && python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv | tail -1); }
    expect_same "$(release)" "RELEASE FAILED THE CHECK" "прежние ожидания помогли бы"
    (cd "$bad" && rm -rf out && java -cp target/classes example.velo.Main out small freeze >/dev/null 2>&1)
    expect_same "$(release)" "RELEASE IS OK" "записанные той же ошибкой — нет"

    section "Уборка из статьи"
    line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
print(re.search(r"`(dropdb velo_raw[^`]*)`", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")).group(1))
PY
)
    bash -c "$line"; expect_ok $? "$line"
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out
