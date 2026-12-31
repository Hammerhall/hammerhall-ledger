# Английская редакция статьи 15 серии «Фабрика данных» (en/data/15-spec-code-reconcile.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 15) уже прошла. Здесь: каждая поломка описания и паспорта краснеет своим
# тестом; перевёрнутый порядок виден только на full; слова под таблицей не проверяет никто; medium — отдельной командой;
# база в Postgres, дамп и копия из него. Команды берутся из текста статьи, вывод в тексте сверяется с прогоном.
# Postgres — свой, временный: кластер в /tmp, порт 54915, после проверок останавливается. Нет Postgres на машине —
# часть 4 не проверена, и это сказано строкой. Как устроен договор hammerhall-data — по её коду, здесь не запускается.

ARTICLE=${LF:-${ROOT:-}}/en/data/15-spec-code-reconcile.md    # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
rm -rf ./out

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа) есть
# в одном и том же файле. Блоки «// фрагмент:» проверяются ниже по одному.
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
    if lang != "java" or block.startswith("// fragment:"):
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

# Блок из статьи, в котором есть эта строка, — в файл. Аргументы: язык блока, строка, файл.
step_from_article() {
    if python3 - "$ARTICLE" "$1" "$2" >"$3" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2]
         if f.startswith(sys.argv[2] + "\n") and sys.argv[3] in f.splitlines()]
if not found:
    sys.exit("в статье нет такого блока")
print(found[0], end="")
PY
    then pass "шаг взят из статьи"; else fail "шага нет в статье: $2"; fi
}

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }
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
# Договор и ExpectedTest в варианте. Аргумент — папка.
contract() { (cd "$1" && mvn -B -ntp test -Dtest='VeloContractTest,ExpectedTest' 2>&1); }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 161, все зелёные; перепись обещаний называет настоящие тесты"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 161 "тестов"; in_article "with 161 tests in it" "число в тексте"
for t in DdlTest LoadFileTest InputFilesTest ExpectedTest ReleaseFilesTest; do
    in_article "\`$t\`" "$t в статье"; expect_same "$(find src/test -name "$t.java" | wc -l)" 1 "$t есть"
done
note "VeloContractTest: $(sed -n 's/.*Time elapsed: \([0-9.]*\) s.*/\1/p' target/surefire-reports/example.velo.VeloContractTest.txt) с"
expect_block "$(cat release/SOURCE.md)" '| `ride` | 1209 | 11875 | 111632 |' "таблица размеров — как в файле"

section "Старое число 1203: краснеет sizesInTheDescriptionAreReal"
v=$(make_variant old-size); edit "$v/release/SOURCE.md" '| `ride` | 1209 |' '| `ride` | 1203 |'
log=$(contract "$v"); expect_failed $? "договор"
expect_block "$log" "[ERROR]   VeloContractTest.sizesInTheDescriptionAreReal:73" "вывод — как в статье"
expect_contains "$log" "Tests run: 6, Failures: 1, Errors: 0" "упал он один"

section "Из паспорта убрали medium"
v=$(make_variant no-medium); edit "$v/dataset.properties" "profiles=small medium full" "profiles=small full"
log=$(contract "$v"); expect_failed $? "договор"
expect_block "$log" "[ERROR]   VeloContractTest.passportSaysWhatTheCodeDoes:45" "вывод — как в статье"

section "В описании — файл, которого нет; и наоборот"
v=$(make_variant helmet)
edit "$v/release/SOURCE.md" '| `ride.tsv.gz` | rides | the `velo` generator |' \
    $'| `ride.tsv.gz` | rides | the `velo` generator |\n| `helmet.tsv.gz` | helmets | the `velo` generator |'
log=$(contract "$v"); expect_failed $? "лишний файл"
expect_block "$log" "[ERROR]   VeloContractTest.descriptionNamesEveryTable:55" "вывод — как в статье"
v=$(make_variant no-ride)
edit "$v/release/SOURCE.md" $'| `ride.tsv.gz` | rides | the `velo` generator |\n' ""
log=$(contract "$v"); expect_failed $? "забытый файл"
expect_contains "$log" "VeloContractTest.descriptionNamesEveryTable" "краснеет тот же тест"

section "Автор станций назван не слово в слово"
v=$(make_variant author); edit "$v/release/SOURCE.md" "Olkhovsk Open Data Portal — https" "Olkhovsk Portal — https"
log=$(contract "$v"); expect_failed $? "договор"
expect_contains "$log" "VeloContractTest.descriptionNamesTheAuthor" "краснеет descriptionNamesTheAuthor"

section "Порядок при равном времени наоборот: ExpectedTest зелёный, краснеет полный прогон"
v=$(make_variant order)
line=$(python3 - "$ARTICLE" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print(next(f for f in text.split("```")[1::2] if f.startswith("java\n// fragment: Rides.java")).splitlines()[2])
PY
)
edit "$v/$MAIN/gen/Rides.java" "drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));" "$line"
log=$(contract "$v"); expect_failed $? "договор"
expect_block "$log" "[ERROR]   VeloContractTest.fullIsWhatTheRepositoryExpects:86" "вывод — как в статье"
expect_contains "$log" "Tests run: 6, Failures: 1, Errors: 0" "ExpectedTest зелёный"

section "«Thousandth» вместо «hundredth»: все 161 зелёные"
v=$(make_variant words); edit "$v/release/SOURCE.md" "a hundredth of" "a thousandth of"
log=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_ok $? "mvn verify"
expect_contains "$log" "Tests run: 161, Failures: 0, Errors: 0" "все 161"

section "medium — отдельной командой"
step_from_article bash 'python3 -I tools/check_release.py out expected/velo-data-v1-medium.tsv | tail -1' "$step"
out=$(bash "$step" 2>/dev/null); expect_ok $? "команды"
expect_same "$(tail -n 1 <<<"$out")" "RELEASE IS OK" "вывод — как в статье"

section "Часть 4: своя база в Postgres, дамп и копия"
as_pg() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }   # root Postgres не пускает
PG_BIN=$(find /usr/lib/postgresql -maxdepth 2 -name bin 2>/dev/null | sort -V | tail -1)
if [ -z "$PG_BIN" ]; then
    note "Postgres на этой машине нет: часть 4 статьи НЕ проверена"
else
    pg=$(mktemp -d /tmp/velo-pg15.XXXXXX); [ "$(id -u)" != 0 ] || chown postgres "$pg"
    export PGHOST=127.0.0.1 PGPORT=54915 PGUSER=postgres
    as_pg "$PG_BIN/initdb" -D "$pg/data" -U postgres -E UTF8 --locale=C.UTF-8 -A trust >/dev/null 2>&1
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -o "-p $PGPORT -k $pg -c listen_addresses=127.0.0.1" -l "$pg/log" -w start >/dev/null
    expect_ok $? "временный Postgres"; note "$(pg_dump --version)"
    step_from_article bash 'psql -q -d velo_full -v out=out -v profile=full -f schema/load.psql' "$step"
    out=$(sed '/^mvn /d' "$step" | bash -e 2>/dev/null); expect_ok $? "команды: выпуск и загрузка"   # mvn verify уже прошла
    expect_block "$out" " ride    |   111632 | 111632" "вывод — как в статье"
    step_from_article bash 'pg_dump -Fc -d velo_full -f target/velo-data-v1-full.dump' "$step"
    out=$(bash -e "$step" 2>&1); expect_ok $? "команды: дамп и копия"
    expect_block "$out" " 111632 | 26407455.85" "вывод — как в статье"
    for t in station bike rider ride; do
        expect_same "$(psql -d velo_copy -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum)" \
            "$(psql -d velo_full -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum)" "$t: в копии то же"
    done
    expect_same "$(psql -d velo_copy -Atc "SELECT obj_description('ride'::regclass)")" "Rides" "комментарии доехали"
    expect_same "$(psql -d velo_copy -Atc "SELECT count(*) FROM pg_constraint WHERE contype = 'f'")" 5 "ключи доехали"
    sleep 1; pg_dump -Fc -d velo_full -f target/vtoroj.dump
    if cmp -s target/velo-data-v1-full.dump target/vtoroj.dump; then fail "два дампа одинаковы"; else pass "два дампа одной базы — разные файлы"; fi
    as_pg "$PG_BIN/pg_ctl" -D "$pg/data" -m fast stop >/dev/null; rm -rf "${pg:?}"
fi
rm -rf ./out
