# Английская редакция статьи 15 серии «Assurance» (en/assurance/15-past-migrations.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (статья 2 и правило PastUntouched) уже прошла. Здесь: команды из статьи, по порядку и
# слово в слово; таблица «пять правок»; repair; переименования в git; возврат файла; три поломки из «Сломай сам».
# Базы поднимает dve-istorii.sh: нужны Docker, postgres:17-alpine и свободный порт 5433.
# Здесь не проверить: пробное слияние самого GitHub — его повторяет ветка proba.

ARTICLE=${ROOT:-}/en/assurance/15-past-migrations.md
CODE=src/main/java/example/vorota
LAVKA=$PWD/target/lavka
export M=src/main/resources/db/migration                      # в статье её задаёт блок с веткой pravka
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
export PR_TITLE="Price column" PR_DESCRIPTION="The name had a typo"

# Куски кода до «Примера целиком» — из файлов примера: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. Смотрим java и кусок dve-istorii.sh. Аргумент: сколько кусков должно быть.
check_snippets() {
    python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [*pathlib.Path("src").rglob("*.java"), pathlib.Path("dve-istorii.sh")]
files = [set(flat(p.read_text(encoding="utf-8"))) for p in paths]
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang != "java" and not block.startswith("migrate stend"):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files):
        bad += 1
        print("кусок не из примера:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen != int(sys.argv[2]) else 0)
PY
}

# Блок ```bash из статьи, в котором есть эта строка, — выполнить. Песочница уже собрана: строку mvn verify пропускаем.
run_block() {
    python3 - "$ARTICLE" "$1" >target/blok.sh <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and sys.argv[2] in f.splitlines()]
if len(found) != 1:
    sys.exit(f"блоков со строкой «{sys.argv[2]}»: {len(found)}")
print(found[0].replace("mvn verify\n", ""), end="")
PY
    expect_ok $? "команды взяты из статьи"
    OUT=$(bash target/blok.sh 2>target/blok.err); CODE_OUT=$?
    show "$OUT"
}

# Блок вывода из статьи — весь в выводе прогона, по порядку. «…» отдельной строкой — пропуск, внутри строки — любые
# знаки. Аргументы: вывод, кусок блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and sys.argv[2] in f]
if len(blocks) != 1:
    sys.exit(f"блоков с этим куском в статье: {len(blocks)}")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    want = re.compile(".*".join(re.escape(part) for part in line.rstrip().split("…")))
    if line.strip() != "…" and not any(want.fullmatch(got) for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

expect_code() { if [ "$1" -eq "$2" ]; then pass "$3: код $2"; else fail "$3: код $1, ждали $2"; fi; }

# Правка файла: старый кусок обязан найтись ровно один раз. Аргументы: файл, старое, новое.
swap() {
    python3 - "$@" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if text.count(old) != 1:
    sys.exit(f"{path}: кусков для замены {text.count(old)}")
path.write_text(text.replace(old, new), encoding="utf-8")
PY
    expect_ok $? "правка $(basename "$1")"
}

gate() { java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka "$@" 2>/dev/null; }
statuses() { git -C "$LAVKA" "$@" --name-status "main...imya" | sed "s#$M/##g"; }     # без папок, как в статье
half() { sed -n "/── $1/,/columns/p" <<<"$2"; }                                       # часть вывода об одной базе

# Новая ветка от main с правкой; команда выполняется в папке миграций. Аргументы: ветка, команда.
branch() {
    git -C "$LAVKA" switch -q -c "$1" main && (cd "$LAVKA/$M" && bash -c "$2") &&
        git -C "$LAVKA" add -A && git -C "$LAVKA" commit -q -m "$1"
}

mkdir -p target
section "Код в тексте — из файлов примера"
out=$(check_snippets 3 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 21 в ControlTest, 3 в GateTest, все зелёные; образцов нового правила — 9"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 21, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
if [ "$(grep -c 'new Sample("past untouched"' src/test/java/example/vorota/ControlTest.java)" -eq 9 ]; then pass "образцов 9"; else fail "образцов не 9"; fi

section "Зачем: одна папка, две базы, два ответа"
run_block "bash lavka-migracii.sh"; expect_code "$CODE_OUT" 1 "стенд не поднялся"
expect_block "$OUT" "── empty database, migrations from work" "вывод — как в статье"
expect_block "$(sed 's/^\[ERROR\] //' target/istorii/maven.log)" "Either revert the changes to the migration" "совет Flyway — как в части 4"
note "$(grep -o 'PostgreSQL [0-9.]*' target/istorii/maven.log | head -n 1), $(grep -o 'flyway:[0-9.]*' target/istorii/maven.log | head -n 1)"

section "Часть 1: git видит правку без базы; коммиты, где прошлое переписали"
run_block "git -C target/lavka diff --name-status main...work"
expect_block "$OUT" $'M\tsrc/main/resources/db/migration/V1__menu.sql' "вывод — как в статье"
run_block "git -C target/lavka log --oneline --diff-filter=MDR work -- src/main/resources/db/migration"
expect_block "$OUT" "… Typo in the price column" "вывод — как в статье"
expect_contains "=$(git -C "$LAVKA" log --oneline --diff-filter=MDR main -- $M)=" "==" "а в main таких коммитов нет"

section "Часть 1: остальные строки таблицы — пустая база приняла всё"
branch kommentarij "echo '-- price in rubles' >>V1__menu.sql"
branch imya "mv V1__menu.sql V1__prices.sql"
branch bez-v1 "rm V1__menu.sql"
branch otchet "echo '-- report for the accountant' >>R__sales.sql"
stroka() { # ветка, что сказала база с историей
    out=$(bash dve-istorii.sh main "$1" 2>&1)
    expect_contains "$(half "empty" "$out")" "Successfully applied" "$1: пустая база приняла"
    expect_contains "$(half "database with a history" "$out")" "$2" "$1: база с историей — «$2»"
}
stroka kommentarij "Migration checksum mismatch"
stroka imya "Migration description mismatch"
stroka bez-v1 "Detected applied migration not resolved locally"
stroka otchet "Successfully applied 1 migration "

section "Часть 2: переименование git угадывает, --no-renames — нет"
expect_block "$(statuses diff)" $'R100\tV1__menu.sql' "вывод — как в статье"
expect_contains "$(statuses diff --no-renames | paste -sd' ')" $'D\tV1__menu.sql A\tV1__prices.sql' "--no-renames: пропал и появился"
expect_contains "$(statuses -c diff.renames=false diff | paste -sd' ')" $'D\tV1__menu.sql A\tV1__prices.sql' "diff.renames=false: то же"
git -C "$LAVKA" switch -q imya
printf 'CREATE TABLE menu (\n    name  TEXT    PRIMARY KEY,\n    price INTEGER NOT NULL,\n    size  TEXT    NOT NULL,\n    note  TEXT\n);\n' >"$LAVKA/$M/V1__prices.sql"
git -C "$LAVKA" commit -q -a -m "Rewrote more of it"
expect_contains "$(statuses diff | paste -sd' ')" $'D\tV1__menu.sql A\tV1__prices.sql' "сходства меньше половины: две строки и без флага"

section "Часть 2: ворота — красное о work, зелёное о pravka; обе базы сошлись"
run_block 'export PR_TITLE="Price column" PR_DESCRIPTION="The name had a typo"'; expect_code "$CODE_OUT" 1 "ворота"
expect_block "$OUT" "red · past untouched — rewritten: V1__menu.sql" "вывод — как в статье"
run_block "git switch -q -c pravka main"; expect_code "$CODE_OUT" 0 "ворота и стенд"
expect_block "$OUT" "── database with a history, migrations from pravka" "вывод — как в статье"

section "Часть 2: скачан один коммит, без fetch-depth: 0 — не проверено; миграций нет — ноль и ноль"
rm -rf target/melko; git clone -q --depth 1 -b work "file://$LAVKA" target/melko
expect_contains "$(java -cp "target/classes:target/lib/*" example.vorota.Gate target/melko origin/main HEAD 2>/dev/null)" "not checked · past untouched" "правило не судит о том, чего не видит"
mv target/lavka target/lavka-migracii; bash lavka.sh >/dev/null
expect_contains "$(gate main work)" "green · past untouched — new migrations: 0, total: 0" "папки миграций нет"
rm -rf target/lavka; mv target/lavka-migracii target/lavka

section "Часть 3: NOT NULL в таблице, где уже есть строка; с умолчанием — проходит"
run_block "git switch -q -c stakan main"; expect_code "$CODE_OUT" 1 "стенд не поднялся"
expect_block "$OUT" "── database with a history, migrations from stakan" "вывод — как в статье"
expect_contains "$(gate main stakan)" "green · past untouched — new migrations: 1, total: 4" "правило такой ошибки не видит"
run_block "git commit -q -a --amend --no-edit"; expect_code "$CODE_OUT" 0 "обе базы"
if [ "$(grep -c 'now at version v3' <<<"$OUT")" -eq 2 ]; then pass "обе дошли до v3"; else fail "до v3 дошли не обе"; fi

section "Часть 3: номер заняли двое — видит только пробное слияние"
run_block "git -C target/lavka merge -q pravka"; expect_code "$CODE_OUT" 0 "ветка сама по себе"
expect_contains "$OUT" "green · past untouched — new migrations: 1, total: 4" "вывод — как в статье"
run_block "git -C target/lavka switch -q -c proba main"; expect_code "$CODE_OUT" 1 "пробное слияние"
expect_block "$OUT" "number taken: V3__cup.sql, V3__price.sql" "вывод — как в статье"
out=$(bash dve-istorii.sh main proba 2>&1)
expect_contains "$(sed -n '/── empty/,/── database with/p' <<<"$out")" "Found more than one migration with version 3" "Flyway остановился и на пустой базе"
git -C "$LAVKA" switch -q stakan && git -C "$LAVKA" mv "$M/V3__cup.sql" "$M/V4__cup.sql" && git -C "$LAVKA" commit -q --amend --no-edit
git -C "$LAVKA" switch -q -C proba main && git -C "$LAVKA" merge -q -m "Test merge" stakan
expect_contains "$(gate main proba)" "green · past untouched — new migrations: 1, total: 5" "свой файл переименовали в V4 — зелёное"

section "Часть 3: одно подчёркивание и afterMigrate.sql — новых миграций: 0"
branch imena "echo 'ALTER TABLE menu ADD note TEXT;' >V5_note.sql; echo 'CREATE TABLE posle (id INTEGER);' >afterMigrate.sql"
expect_contains "$(gate main imena)" "green · past untouched — new migrations: 0, total: 4" "правило их не считает"
out=$(bash dve-istorii.sh main imena 2>&1); expect_ok $? "Flyway доволен"
expect_not_contains "$(cat target/istorii/maven.log)" "V5_note" "о файле с одним подчёркиванием не сказал ничего"
expect_contains "$(half "empty" "$out")" "Successfully applied 4 migrations" "миграций по-прежнему четыре"
expect_contains "$(half "empty" "$out")" "menu columns: name, price" "столбца note нет"

section "Часть 4: repair переписал сумму, а не таблицу"
mkdir -p target/remont/staroe target/remont/novoe
git -C "$LAVKA" show "work~1:$M/V1__menu.sql" >target/remont/staroe/V1__menu.sql
git -C "$LAVKA" show "work:$M/V1__menu.sql" >target/remont/novoe/V1__menu.sql
docker run -d --name dve-istorii -e POSTGRES_PASSWORD=vorota-local -p 127.0.0.1:5433:5432 postgres:17-alpine >/dev/null
for _ in $(seq 240); do docker exec dve-istorii pg_isready -q -h 127.0.0.1 && break; sleep 0.5; done
rm -rf target/istorii; mkdir -p target/istorii; cp -r target/remont/* target/istorii/
flyway() { mvn -B -ntp -f flyway-pom.xml "flyway:$1" -Dbaza=postgres -Dvetka="$2" 2>&1; }
flyway migrate staroe >/dev/null; expect_ok $? "V1 с опечаткой выполнена"
flyway migrate novoe >/dev/null; expect_failed $? "исправленная V1"
flyway repair novoe >/dev/null; expect_ok $? "repair"
flyway migrate novoe >/dev/null; expect_ok $? "после repair Flyway доволен"
expect_contains "$(docker exec dve-istorii psql -At -U postgres -c "SELECT string_agg(column_name, ', ' ORDER BY ordinal_position) FROM information_schema.columns WHERE table_name = 'menu'")" "name, prise" "а столбец всё ещё prise"
docker rm -fv dve-istorii >/dev/null

section "Часть 4: вернуть файл из истории; правило на возврате краснеет; базы между правкой и возвратом"
git -C "$LAVKA" switch -q -c vozvrat work
grep -F "git restore --source <commit> -- src/main/resources/db/migration/V1__menu.sql" "$ARTICLE" | sed "s/<commit>/work~1/" >target/vozvrat.sh
(cd "$LAVKA" && bash "$OLDPWD/target/vozvrat.sh" && git commit -q -a -m "Put V1 back"); expect_ok $? "команда из статьи"
if git -C "$LAVKA" diff --quiet work~1 vozvrat -- "$M/V1__menu.sql"; then pass "файл прежний, буква в букву"; else fail "файл не прежний"; fi
expect_contains "$(gate work vozvrat)" "red · past untouched — rewritten: V1__menu.sql" "правило краснеет и на возврате"
out=$(bash dve-istorii.sh work vozvrat 2>&1); expect_failed $? "база, созданная между правкой и возвратом"
expect_contains "$(half "database with a history" "$out")" "Migration checksum mismatch" "она помнит исправленный файл"

section "Часть 4: git revert — стенд поднялся, но столбец не тот; ворота краснеют"
run_block "git -C target/lavka switch -q -c otkat main"; expect_code "$CODE_OUT" 0 "Flyway не упал"
expect_block "$OUT" "that is newer than the latest available migration (2) !" "вывод — как в статье"
OUT=$(gate main otkat); expect_code $? 1 "ворота"
expect_contains "$(cat "$ARTICLE")" 'example.vorota.Gate target/lavka main otkat' "команда есть в статье"
expect_block "$OUT" "red · past untouched — missing: V3__price.sql" "вывод — как в статье"

# Поломка: правка правила и все тесты. Аргументы: имя варианта, старое, новое, сколько образцов краснеет, кусок вывода.
broken() {
    v=$(make_variant "$1")
    swap "$v/$CODE/PastUntouched.java" "$2" "$3"
    out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
    expect_contains "$out" "Tests run: 24, Failures: $4, Errors: 0" "краснеет образцов: $4"
    expect_block "$out" "$5" "вывод — как в статье"
}

section "Сломай сам 1: без удалённых — молчат два плохих образца"
broken bez-udalennyh '"--no-renames", ' '"--no-renames", "--diff-filter=d", ' 2 "expected: Verdict[color=RED, reason=missing: V2__orders.sql]"

section "Сломай сам 2: две точки — чужая миграция выглядит пропавшей"
broken dve-tochki '"..."' '".."' 1 " but was: Verdict[color=RED, reason=missing: V3__price.sql]"

section "Сломай сам 3: без R__ — ложная тревога"
broken bez-r 'default -> {
                    if (!file.startsWith("R__")) {                  // a repeatable one is edited in place
                        found.add("rewritten: " + file);
                    }
                }' 'default -> found.add("rewritten: " + file);' 1 " but was: Verdict[color=RED, reason=rewritten: R__sales.sql]"
