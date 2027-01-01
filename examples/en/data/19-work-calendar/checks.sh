# Английская редакция статьи 19 серии «Фабрика данных» (en/data/19-work-calendar.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 19) уже прошла. Здесь — дорога читателя, шаг за шагом: описание базы
# и ожидания пишет программа; ноябрь по правилу и по календарю; двенадцать дней; второй вид у дня, страна словом;
# дня нет в таблице; календарь кончился; перенос пропустили, а суммы пересчитали; переезд в свою схему. Команды
# берутся из текста статьи, вывод в тексте сверяется с прогоном. Postgres — свой, временный: кластер в /tmp,
# порт 5819, после проверок останавливается. Нет Postgres на машине — проверено только то, что без базы, и это
# сказано строкой. Не проверить здесь: Docker, Windows, другие версии Postgres. Даты переносов сверены
# с постановлениями глазами: сети у проверки нет.

ARTICLE=${LF:-${ROOT:-}}/en/data/19-work-calendar.md             # LF — проверка одной статьи, ROOT — вся сборка Ledger
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
SNAP=src/main/resources/source/calendar-ru-2026-12-01.tsv
step=target/shag.sh
tag=$PWD
rm -rf ./out

# Куски ```java и ```sql до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария)
# есть в одном и том же файле. «// фрагмент:» — не отсюда.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = [set(flat(p.read_text(encoding="utf-8"))) for p in [*pathlib.Path("src").rglob("*.java"), pathlib.Path("schema/velo.sql")]]
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "sql") or " fragment:" in block.split("\n", 1)[0]:
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != 2 else 0)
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

# Блок правки из «Примера целиком» — уже в файле песочницы, строка за строкой. Аргументы: строка блока, файл.
expect_edit() {
    if python3 - "$ARTICLE" "$1" "$2" <<'PY'
import pathlib, sys
tail = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[1]
blocks = [f.split("\n", 1)[1] for f in tail.split("```")[1::2] if sys.argv[2] in map(str.strip, f.splitlines())]
if len(blocks) != 1:
    sys.exit(f"блоков с такой строкой: {len(blocks)}")
known = [line.strip() for line in pathlib.Path(sys.argv[3]).read_text(encoding="utf-8").splitlines()]
for line in blocks[0].splitlines():
    if not line.startswith("// fragment:") and line.strip() not in known:
        sys.exit(f"нет строки: {line}")
PY
    then pass "правка из статьи — в $2"; else fail "правка из статьи не та: $2"; fi
}

# Правка файла, которая обязана лечь ровно один раз. Аргументы: файл, было, стало.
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

expect_same() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3: $1 и $2"; fi; }
expect_file_same() { if cmp -s "$1" "$2"; then pass "$3: байт в байт"; else fail "$3: файл другой"; fi; }
in_article() { if grep -qF -- "$1" "$ARTICLE"; then pass "$2"; else fail "$2: в статье нет «$1»"; fi; }
ask() { psql -d "$1" -Atc "$2" 2>&1; }
days() { gzip -dc "$1/calendar.tsv.gz"; }

section "Код в тексте — из «Примера целиком»; правки на месте; снимок — тот, что создаёт команда"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
expect_edit '| `calendar.tsv.gz` | work calendar, day by day | input: the law and government resolutions, a snapshot |' release/SOURCE.md
expect_edit '| `calendar` | 638 | 638 | 638 |' release/SOURCE.md
expect_edit 'names its basis. The list was made for this dataset, as of December 1, 2026; 2028 has no moved days in it yet.' release/SOURCE.md
expect_edit 'in `medium` a tenth.' release/SOURCE.md
expect_edit 'Generated data (`bike`, `rider`, `ride`, `home`, `calendar`) is CC0 1.0: use it anywhere, paid work included, with no need' release/SOURCE.md
expect_edit 'for (String same : List.of("station", "bike", "home", "calendar")) {' src/test/java/example/velo/VeloContractTest.java
expect_edit 'assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(2);' src/test/java/example/velo/passport/InputFilesTest.java
take "2027-12-31|day_off|2027-01-03|resolution No. 1187 of 2026-09-17"
v=$(make_variant tsv); rm -f "${v:?}/${SNAP:?}"
(cd "$v" && bash -e "$tag/$step"); expect_ok $? "команда из статьи"
expect_file_same "$v/$SNAP" "$SNAP" "снимок"
expect_same "$(tail -n +2 "$SNAP" | wc -l)/$(grep -c holiday "$SNAP")/$(grep -c day_off "$SNAP")" 41/29/12 "строк, праздников, переносов"
expect_same "$(grep holiday "$SNAP" | cut -c6-10 | sort -u | wc -l)" 14 "дат у праздников — четырнадцать"
expect_same "$(grep -c '^2025-11-01' "$SNAP")" 0 "своей строки у субботы нет"
expect_block "$(head -4 "$SNAP")" "day	kind	moved_from	basis" "начало файла — как в статье"

section "Описание базы и ожидания пишет программа: те же файлы; тестов 197"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 197 "тестов"; in_article "with 197 tests in it" "число в тексте"
v=$(make_variant freeze); rm -f "${v:?}/schema/velo.sql" "${v:?}"/expected/velo-data-v2-*.tsv
take "java -cp target/classes example.velo.schema.Ddl"; sed -i '/^mvn verify$/d' "$step"     # она уже прошла
(cd "$v" && bash -e "$tag/$step" >/dev/null 2>&1); expect_ok $? "Ddl и freeze трёх размеров"
expect_file_same "$v/schema/velo.sql" schema/velo.sql "velo.sql"
for p in small medium full; do expect_file_same "$v/expected/velo-data-v2-$p.tsv" "expected/velo-data-v2-$p.tsv" "ожидания $p"; done
mv "$v/out" ./out                                             # полный набор — для базы

section "Календарь кончился: сборка встаёт"
v=$(make_variant period); rm -rf "${v:?}/out"
edit "$v/src/main/java/example/velo/time/Period.java" 'LocalDate.of(2027, 6, 30)' 'LocalDate.of(2028, 1, 31)'
take "rm -rf out && java -cp target/classes example.velo.Main out small"
out=$(cd "$v" && bash "$tag/$step" 2>&1); expect_failed $? "набор до 31.01.2028"
expect_block "$(sed 's/IllegalArgumentException: /IllegalArgumentException:\n    /; s/is needed: /is needed:\n    /' <<<"$out")" \
    "    a new year is not in it until it is decreed" "вывод — как в статье"

section "Две проверки местами: на работу вышли девять праздников"
v=$(make_variant swap); rm -rf "${v:?}/out"
edit "$v/src/main/java/example/velo/gen/Calendar.java" 'if (s != null) {
                kind = s.kind();
                basis = s.basis();
            } else if (given.containsKey(day)) { // the day off was given away, no holiday: people work
                kind = DayKind.WORKING_WEEKEND;
                basis = given.get(day).basis();
            }' 'if (given.containsKey(day)) {
                kind = DayKind.WORKING_WEEKEND;
                basis = given.get(day).basis();
            } else if (s != null) {
                kind = s.kind();
                basis = s.basis();
            }'
(cd "$v" && mvn -q compile && java -cp target/classes example.velo.Main out small) >/dev/null 2>&1; expect_ok $? "набор собран"
wrong=$(comm -12 <(days "$v/out" | awk -F '\t' '$4 == "working_weekend" { print $3 }') <(grep holiday "$SNAP" | cut -f1))
expect_same "$(wc -l <<<"$wrong")" 9 "рабочих праздников"; show "$wrong"
expect_contains "$wrong" 2026-05-09 "среди них 9 мая"
expect_same "$(days out | awk -F '\t' '$3 == "2026-01-03" || $3 == "2026-01-09" { print $4 }' | paste -sd ' ')" "holiday day_off" \
    "в настоящем наборе 3 января — праздник, 9-е — выходной"

section "Перенос пропустили, суммы пересчитали: выдаёт число со стороны"
v=$(make_variant proekt); rm -rf "${v:?}/out" "${VARIANTS:?}/velo-lost"
take "sed -i '/^2027-06-14/d' \$snapshot"
out=$(cd "$v" && bash "$tag/$step" 2>&1); expect_failed $? "mvn test"
expect_block "$out" "Expected size: 247 but was: 248 in:" "вывод — как в статье"
expect_contains "$out" "CalendarTest.simpleRuleIsWrongOnTwelveDays" "второй красный — двенадцать дней"
expect_same "$(tail -n +2 "$VARIANTS/velo-lost/$SNAP" | wc -l)" 40 "пропала одна строка"
expect_same "$(days out | awk -F '\t' '$3 ~ /^2026/ && $4 ~ /^working/' | wc -l)" 247 "а в настоящем снимке за 2026 год — 247"

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || ! command -v psql >/dev/null; then
    note "Postgres на этой машине нет: всё, что в базе, НЕ проверено"
else
    pg=$(mktemp -d /tmp/velo-pg19.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=5819 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1" -l "$pg/log" -w start >/dev/null
    expect_ok $? "временный Postgres"; note "$(ask postgres 'show server_version')"

    section "Часть 1. Полный набор в базе; 968 и 973"
    take "createdb velo"; out=$(bash -e "$step" 2>&1); expect_ok $? "проверить и загрузить"
    expect_block "$out" " calendar |      638 |    638" "вывод — как в статье"
    take "  WHERE country = 'RU' AND day BETWEEN '2025-11-01' AND '2025-11-30'\""
    expect_block "$(bash "$step" 2>&1)" "     968 |         973" "поездок — как в статье"
    psql -q -d velo -c "INSERT INTO calendar SELECT id + 1000, 'ZZ', day, kind, basis FROM calendar"; expect_ok $? "рядом лёг второй календарь"
    expect_block "$(bash "$step" 2>&1)" "     968 |         973" "со второй страной — те же числа"
    sed -i "s/country = 'RU' AND //" "$step"; expect_contains "$(bash "$step" 2>&1)" "1936 |        1946" "без условия на страну — вдвое больше"
    psql -q -d velo -c "DELETE FROM calendar WHERE country = 'ZZ'"
    expect_same "$(ask velo "SELECT count(*) FILTER (WHERE extract(isodow FROM day) < 6 AND kind <> 'holiday'),
        count(*) FILTER (WHERE kind IN ('working', 'working_weekend')) FROM calendar
        WHERE day BETWEEN '2025-11-01' AND '2025-11-30'")" "19|19" "рабочих дней в ноябре — поровну"

    section "Шесть дней, пять видов; двенадцать дней"
    take "  WHERE day BETWEEN '2025-10-31' AND '2025-11-05' ORDER BY day\""
    out=$(bash "$step" 2>&1)
    expect_block "$out" " 2025-10-31 |   5 | working         |" "вывод — как в статье"
    expect_same "$(ask velo "SELECT count(DISTINCT kind) FROM calendar")/$(ask velo "SELECT count(DISTINCT kind)
        FROM calendar WHERE day BETWEEN '2025-10-31' AND '2025-11-05'")" 5/5 "видов пять, здесь — все"
    take "  WHERE kind IN ('day_off', 'working_weekend') ORDER BY day\""
    out=$(bash "$step" 2>&1); expect_block "$out" "(12 rows)" "вывод — как в статье"
    expect_same "$(grep -c 'Labor Code' <<<"$out")/$(grep -c 'resolution' <<<"$out")" 5/7 "по закону — пять, решением — семь"
    expect_same "$(ask velo "SELECT string_agg(day::text, ' ' ORDER BY day) FROM calendar WHERE (kind IN ('working', 'working_weekend'))
        <> (extract(isodow FROM day) < 6 AND kind <> 'holiday')")" \
        "$(ask velo "SELECT string_agg(day::text, ' ' ORDER BY day) FROM calendar WHERE kind IN ('day_off', 'working_weekend')")" \
        "правило ошибается в эти дни и только в них"

    section "Часть 3. Страна и день; код, а не слово"
    take "psql -d velo -c \"INSERT INTO calendar VALUES (639, 'ZZ', DATE '2025-11-01', 'weekend', NULL)\""
    expect_block "$(bash "$step" 2>&1)" "INSERT 0 1" "вывод — как в статье"
    take "psql -d velo -c \"INSERT INTO calendar VALUES (640, 'Russia', DATE '2025-11-01', 'weekend', NULL)\""
    out=$(bash "$step" 2>&1); expect_failed $? "страна словом"
    expect_block "$out" 'ERROR:  new row for relation "calendar" violates check constraint "calendar_country"' "вывод — как в статье"
    expect_same "$(psql -d velo -q -Atc BEGIN -c "INSERT INTO calendar VALUES (640, 'QQ', DATE '2025-11-01', 'weekend', NULL) RETURNING country" -c ROLLBACK 2>&1)" \
        QQ "две любые буквы правило пропустит"
    take "psql -d velo -c \"DELETE FROM calendar WHERE country = 'ZZ'\""
    expect_block "$(bash "$step" 2>&1)" "DELETE 1" "лишнюю строку убрали"

    section "Дня нет — и поездок нет"
    take "psql -d velo -c \"SELECT kind FROM calendar WHERE day = DATE '2027-07-01'\""
    expect_block "$(bash "$step" 2>&1)" "(0 rows)" "вывод — как в статье"
    expect_same "$(ask velo "SELECT max(day) FROM calendar")" 2027-06-30 "последний день таблицы"
    out=$(ask velo "WITH r (started) AS (VALUES (DATE '2027-06-30'), (DATE '2027-07-01')) SELECT count(*) FROM r JOIN calendar ON day = started")
    expect_same "$out" 1 "JOIN молча потерял поездку первого июля"

    section "Часть 4. Переезд в свою схему — и после перевыпуска календарей два"
    take 'psql -d velo -c "CREATE SCHEMA ref" -c "ALTER TABLE calendar SET SCHEMA ref"'
    out=$(bash "$step" 2>&1); expect_ok $? "переезд"; expect_block "$out" "ALTER TABLE" "вывод — как в статье"
    expect_same "$(ask velo "SELECT string_agg(conname, ' ' ORDER BY conname) FROM pg_constraint WHERE conrelid = 'ref.calendar'::regclass")" \
        "calendar_country calendar_kind calendar_once calendar_pkey" "ключ и три правила — на месте"
    psql -q -d velo -c "DROP TABLE station, bike, rider, ride, home CASCADE" >/dev/null 2>&1
    out=$(psql -q -d velo -v out=out -v profile=full -f schema/load.psql 2>&1); expect_ok $? "набор загружен заново"
    expect_same "$(ask velo "SELECT string_agg(schemaname, ' ' ORDER BY schemaname) FROM pg_tables WHERE tablename = 'calendar'")" \
        "public ref" "календарей два"

    section "Уборка из статьи"
    line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
print(re.search(r"`(dropdb velo &&[^`]*)`", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")).group(1))
PY
)
    (cd "$VARIANTS/$(basename "$PWD")-proekt" && bash -c "$line"); expect_ok $? "$line"
    if [ -e "$VARIANTS/velo-lost" ]; then fail "копия осталась"; else pass "копии нет"; fi
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out
