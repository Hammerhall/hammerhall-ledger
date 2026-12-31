# Английская редакция статьи 13 серии «Фабрика данных» (en/data/13-check-after-download.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 13) уже прошла. Здесь — дорога читателя: проверка скачанного скриптом,
# испорченный байт, пропавшая часть, seed 43 под тем же именем, ожидания, ExpectedTest и freeze, загрузка в Postgres
# и три её поломки. Команды берутся из текста статьи, вывод в тексте сверяется с прогоном. Postgres — свой, временный:
# кластер в /tmp, порт 54913, после проверок останавливается. Нет Postgres на машине — часть 3 не проверена, и это
# сказано строкой. Не проверить здесь: Windows и отказ Postgres старше 15 (по документации, см. первоисточники).

ARTICLE=${LF:-${ROOT:-}}/en/data/13-check-after-download.md   # LF — проверка одной статьи, ROOT — вся сборка Ledger
CHECK=(python3 -I tools/check_release.py)
SMALL=expected/velo-data-v1-small.tsv
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out out43 out-new out-medium out-full bad short

# Куски ```python и ```sql до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария
# и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(#|--) .*$", "", line).strip().rstrip(",") for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {p: set(flat(pathlib.Path(p).read_text(encoding="utf-8"))) for p in ("tools/check_release.py", "schema/load.psql")}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("python", "sql"):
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
    python3 - "$ARTICLE" "$1" >"$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if len(found) != 1:
    sys.exit(f"блоков с такой строкой: {len(found)}")
print(found[0], end="")
PY
}

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }
expect_same() { if [ "$1" = "$2" ]; then pass "$3"; else fail "$3: $1 и $2"; fi; }
expect_differ() { if [ "$1" != "$2" ]; then pass "$3"; else fail "$3: одно и то же — $1"; fi; }

step=target/shag.sh

section "Тесты: 142, все зелёные; код в тексте — из «Примера целиком»"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ n += $1 } END { print n }')
expect_same "$total" 142 "тестов 142"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
if [[ $(cat "$ARTICLE") == *"$(cat "$SMALL")"* ]]; then pass "файл ожиданий small — в тексте целиком"; else fail "файл ожиданий small в тексте другой"; fi

section "Доехало ли: свежий выпуск в порядке"
step_from_article "python3 -I tools/check_release.py out" "$step"; expect_ok $? "команды из статьи"
sed -i '/^mvn verify$/d' "$step"                              # она уже прошла
out=$(bash -e "$step" 2>&1); expect_ok $? "проверка"
expect_block "$out" "release velo-data-v1, profile small, seed 42" "вывод — как в статье"

section "Флаг -I: чужой json.py рядом со скриптом не выполнится"
mkdir -p target/chuzhoj && cp tools/check_release.py target/chuzhoj/
echo 'print("чужой json"); from sys import exit; exit(9)' >target/chuzhoj/json.py
python3 -I target/chuzhoj/check_release.py out >/dev/null 2>&1; expect_code $? 0 "с -I"
expect_contains "$(python3 target/chuzhoj/check_release.py out 2>&1)" "чужой json" "без -I выполнился чужой"

section "Один байт; пропавшая часть; не та папка"
step_from_article "cp -r out bad" "$step"
out=$(bash "$step" 2>&1); expect_code $? 1 "испорчен байт"
expect_block "$out" "FAIL ride.tsv.gz: file sha256 differs — a broken download?" "вывод — как в статье"
"${CHECK[@]}" bad "$SMALL" >/dev/null 2>&1; expect_code $? 1 "то же с ожиданиями"
step_from_article "rm bad/ride.tsv.gz bad/ride.tsv.gz.001" "$step"
out=$(bash "$step" 2>&1); expect_code $? 1 "нет части"
expect_block "$out" "FAIL ride.tsv.gz: missing parts: ride.tsv.gz.001" "вывод — как в статье"
"${CHECK[@]}" bad "$SMALL" >/dev/null 2>&1; expect_code $? 1 "то же с ожиданиями"
"${CHECK[@]}" schema >/dev/null 2>&1; expect_code $? 2 "папка без манифеста"

section "seed 43 под тем же именем: по манифесту зелёное, по ожиданиям красное"
v=$(make_variant seed-43); tag=$PWD
sed -i 's/SEED = 42;/SEED = 43;/' "$v/src/main/java/example/velo/Main.java"
expect_contains "$(cat "$v/src/main/java/example/velo/Main.java")" "SEED = 43;" "правка легла"
step_from_article "java -cp target/classes example.velo.Main out43 small" "$step"
out=$(cd "$v" && bash -e "$tag/$step" 2>&1); expect_code $? 0 "без ожиданий"
expect_block "$out" "OK   ride.tsv.gz — 1160 rows" "вывод — как в статье"
step_from_article "python3 -I tools/check_release.py out43 expected/velo-data-v1-small.tsv" "$step"
out=$(cd "$v" && bash "$tag/$step" 2>&1); expect_code $? 1 "с ожиданиями"
expect_block "$out" "FAIL bike.tsv.gz: content is not what the repository expects" "вывод — как в статье"

section "Ожидания стерегут автора: ExpectedTest красный; freeze их переписал, и всё снова сходится"
step_from_article "mvn test -Dtest=ExpectedTest" "$step"
out=$(cd "$v" && bash "$tag/$step" 2>&1); expect_failed $? "mvn test"
expect_block "$out" "[an intended change? java -cp target/classes example.velo.Main FOLDER small freeze]" "вывод — как в статье"
step_from_article "java -cp target/classes example.velo.Main out-new small freeze" "$step"
(cd "$v" && bash -e "$tag/$step" >/dev/null 2>&1); expect_ok $? "freeze"
if cmp -s "$v/$SMALL" "$SMALL"; then fail "ожидания не изменились"; else pass "ожидания переписаны"; fi
(cd "$v" && "${CHECK[@]}" out43 "$SMALL" >/dev/null 2>&1); expect_code $? 0 "подменили и выпуск, и ожидания — сойдётся"

section "freeze на medium и full из «Примера целиком» — те же числа, что в статье"
v=$(make_variant freeze); rm "$v"/expected/*-medium.tsv "$v"/expected/*-full.tsv; cp -r target/classes "$v/classes"
step_from_article "java -cp target/classes example.velo.Main out-medium medium freeze" "$step"
(cd "$v" && mkdir target && mv classes target/ && bash -e "$tag/$step" >/dev/null 2>&1); expect_ok $? "обе команды"
for p in medium full; do
    if cmp -s "$v/expected/velo-data-v1-$p.tsv" "expected/velo-data-v1-$p.tsv"; then pass "$p: файл тот же"; else fail "$p: файл другой"; fi
done
expect_contains "$(cat "$v/expected/velo-data-v1-medium.tsv")" $'ride\t11875\t' "medium — 11 875 поездок"
expect_contains "$(cat "$v/expected/velo-data-v1-full.tsv")" $'ride\t111632\t' "full — 111 632 поездки"
rm -rf "$v"

# Свой Postgres: временный кластер. Под root его заводит пользователь postgres — root Postgres не пускает.
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ] || ! command -v psql >/dev/null; then
    note "Postgres на этой машине нет: часть 3 статьи НЕ проверена"
else
    pg=$(mktemp -d /tmp/velo-pg.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=54913 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-k $pg -c listen_addresses=127.0.0.1 -p $PGPORT" -l "$pg/log" -w start >/dev/null 2>&1
    section "Загрузка: $(psql -Atc 'show server_version' 2>&1)"
    tables() { psql -d "$1" -Atc "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'"; }
    load() { psql -q -d "$1" -v out="$2" -v profile=small -f "${3:-schema/load.psql}" 2>&1; }

    step_from_article "createdb velo" "$step"; expect_ok $? "команды из статьи"
    out=$(bash -e "$step" 2>&1); expect_code $? 0 "проверка и загрузка"
    expect_block "$out" "  1209 | 284826.70 | 2025-10-01 | 2026-11-30" "вывод — как в статье"
    expect_same "$(tables velo)" 4 "таблиц 4"

    section "Потеряли поездку: CHECK остановил, база пуста"
    step_from_article "createdb velo2" "$step"; expect_ok $? "команды из статьи"
    out=$(bash "$step" 2>&1); expect_code $? 3 "загрузка"
    expect_block "$out" "DETAIL:  Failing row contains (ride, 1209, 1208)." "вывод — как в статье"
    expect_same "$(tables velo2)" 0 "таблиц нет"

    section "Цена другая, строк столько же: загрузка довольна, сумма содержимого — нет"
    step_from_article "gzip -dc out/ride.tsv.gz | sed '2s/189\.20/999.20/' | gzip > short/ride.tsv.gz" "$step"; expect_ok $? "команды из статьи"
    out=$(bash "$step" 2>&1); expect_code $? 0 "загрузка"
    expect_block "$out" "  1209 | 285636.70 | 2025-10-01 | 2026-11-30" "вывод — как в статье"
    expect_not_contains "$(cat "$SMALL")" "$(gzip -dc short/ride.tsv.gz | sha256sum | cut -d' ' -f1)" "в ожиданиях такой суммы нет"

    section "Без ON_ERROR_STOP: ошибка, «The database is ready.» и код 0; ride выше rider — отказ; :out не подставится"
    gzip -dc out/ride.tsv.gz | sed '$d' | gzip >short/ride.tsv.gz
    v=schema/load-proba.psql
    sed '/ON_ERROR_STOP/d' schema/load.psql >$v; createdb proba1
    out=$(load proba1 short $v); expect_code $? 0 "без ON_ERROR_STOP"
    expect_contains "$out" "all_rows_loaded" "ошибка напечатана"; expect_contains "$out" "The database is ready." "а в конце — «The database is ready.»"
    expect_same "$(tables proba1)" 0 "таблиц нет"
    sed '/^\\copy rider /{h;d;};/^\\copy ride /{G;}' schema/load.psql >$v; createdb proba2
    out=$(load proba2 out $v); expect_code $? 3 "ride выше rider"
    expect_contains "$out" 'is not present in table "rider"' "Postgres проверил ссылку сразу"
    sed 's/\$OUT\/station/:out\/station/' schema/load.psql >$v; createdb proba3
    out=$(load proba3 out $v); expect_code $? 3 ":out в \\copy"
    expect_contains "$out" ":out/station.tsv.gz: No such file" ":out остался буквами"
    out=$(load velo out); expect_code $? 3 "вторая загрузка в ту же базу"
    rm -f $v
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null 2>&1; rm -rf "$pg"
fi
rm -rf out out43 bad short
