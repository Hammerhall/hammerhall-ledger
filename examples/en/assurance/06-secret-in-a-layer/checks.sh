# Английская редакция статьи 6 серии «Assurance» (en/assurance/06-secret-in-a-layer.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с правилом NoPasswordInLayer) уже прошла, Docker ей не нужен.
# Здесь — настоящий Docker: команды берутся из текста статьи и запускаются, вывод сверяется с текстом. Файл
# лежит в слое после rm; ARG виден в docker history и в логе; первая ступень остаётся в кеше; секрет сборки
# следа не оставляет; таблица .dockerignore; поиск по слоям — красное, зелёное и «не проверено»; «Сломай сам».
# Готовые действия Docker для GitHub и чужой реестр здесь не проверить: про них в статье «по документации».
# База — busybox с Docker Hub, по digest из статьи. Где Docker Hub закрыт, свою базу даёт LAVKA_BUSYBOX. В CI её нет.

ARTICLE=${ROOT:-}/en/assurance/06-secret-in-a-layer.md
CODE=src/main/java/example/vorota
HUB=$(grep -m 1 '^FROM ' obraz/arg.Dockerfile | cut -d' ' -f2)
OSNOVA=${LAVKA_BUSYBOX:-$HUB}
IMAGES=(lavka:1 lavka:2 lavka:3 lavka:5 lavka:arg lavka:build lavka:proba)
export PR_TITLE="Menu in an image" PR_DESCRIPTION="The shop prints its menu"
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

# Куски кода до «Примера целиком»: java — из src, dockerfile — из obraz и lavka-obraz.sh, bash с кодом скриптов —
# из *.sh. Каждая строка куска (без хвостового комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {"java": [*pathlib.Path("src").rglob("*.java")],
         "dockerfile": [*pathlib.Path("obraz").glob("*"), pathlib.Path("lavka-obraz.sh")],
         "bash": [pathlib.Path("sloi.sh"), pathlib.Path("poisk.sh")]}
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang not in files or lang == "bash" and not block.startswith(("docker save", "secret=")):
        continue
    seen += 1
    lines = [line.rstrip(",") for line in flat(block) if line and line != "…"]
    known = [{line.rstrip(",") for line in flat(p.read_text(encoding="utf-8"))} for p in files[lang]]
    if not any(all(line in k for line in lines) for k in known):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or seen < 9 else 0)
PY
}

# Блок вывода из статьи (первый, что начинается с этой строки; «…» в начале не считается) — весь в выводе
# прогона, по порядку. «…» в статье — пропуск. Аргументы: вывод, первая строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:].splitlines() for f in text.split("```")[1::2] if f.startswith("\n")]
blocks = [[line for line in b if line.strip() != "…"] for b in blocks]
blocks = [b for b in blocks if b and b[0].strip() == sys.argv[2].strip()]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0]:
    if line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок ```bash из статьи, который начинается с этой строки, — запустить как есть. Аргументы: первая строка, папка.
run_from_article() {
    local step
    step=$(python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n") and f.splitlines()[1] == sys.argv[2]]
if not found or len(set(found)) != len(found) and len(found) > 2:
    sys.exit(f"блоков с такой первой строкой: {len(found)}")
print(found[0], end="")
PY
    ) || { echo "нет блока «$1»"; return 99; }
    (cd "${2:-.}" && bash -c "$step" 2>&1)
}

# Собрать образ lavka:proba из текста Dockerfile на входе; контекст — папка из первого аргумента.
build_probe() { local dir=$1; shift; docker build -q -t lavka:proba -f - "$@" "$dir" 2>&1; }

# Код выхода и вывод poisk.sh. Аргументы: образ, файл, ждём код, пояснение.
expect_search() {
    local out code
    out=$(bash poisk.sh "$1" "$2" 2>/dev/null); code=$?
    if [ "$code" -eq "$3" ]; then pass "$4: код $3"; else fail "$4: код $code, ждали $3"; show "$out"; fi
}

run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

sed -i "s|$HUB|$OSNOVA|" lavka-obraz.sh obraz/*.Dockerfile

section "Тесты: 19 в ControlTest, семь новых образцов зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 19, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Зачем: ворота статьи 2 на лавке с Dockerfile — зелёные"
old=$(make_variant after-2)
rm -rf "$old/src/main/java" && mkdir -p "$old/target/classes"
javac -encoding UTF-8 -d "$old/target/classes" "../02-check-that-never-fails/$CODE"/*.java 2>/dev/null; expect_ok $? "ворота статьи 2 собраны"
out=$(run_from_article "bash lavka-obraz.sh" "$old"); expect_ok $? "код"
expect_block "$out" "Done: target/lavka, branches main and work" "вывод — как в статье"

section "Новые ворота: красное на том же, зелёное — после .dockerignore"
bash lavka-obraz.sh >/dev/null; expect_ok $? "lavka-obraz.sh"
gate() { java -cp "target/classes:target/lib/*" example.vorota.Gate "$1" main work 2>/dev/null; }
out=$(gate target/lavka); code=$?
if [ "$code" -eq 1 ]; then pass "код 1"; else fail "код $code, ждали 1"; fi
# Блоков с той же первой строкой два: второй кончается красным — ищем его последние строки сами.
expect_contains "$out" "red · no passwords in layers — .dockerignore has no line **/.env*; .dockerignore has no line **/*.key" "причина — как в статье"
expect_contains "$(cat "$ARTICLE")" "$(tail -n 2 <<<"$out")" "и этот вывод стоит в статье"
cp -r target/lavka target/chisto
(
    cd target/chisto && printf '.git\n**/.env*\n**/*.key\n' >.dockerignore && sed -i '/^RUN rm .env$/d' Dockerfile \
        && git add .dockerignore Dockerfile && git commit -q -m "Close the door"
); expect_ok $? "дверь закрыта"
out=$(gate target/chisto); expect_ok $? "ворота"
expect_contains "$out" "green · no passwords in layers — Dockerfile instructions checked: 4" "зелёное — как в статье"

section "Docker"
if ! docker version --format 'Docker {{.Server.Version}}' >/dev/null 2>&1; then
    fail "Docker не отвечает — опыты статьи не проверены"       # нет инструмента — это не зелёное
    # shellcheck disable=SC2317
    return 0 2>/dev/null || exit "$FAILED"
fi
note "$(docker version --format 'Docker {{.Server.Version}}'), $(docker info --format 'образы держит {{.Driver}}' 2>/dev/null)"
docker image rm -f "${IMAGES[@]}" >/dev/null 2>&1

section "Зачем: в контейнере .env нет"
out=$(run_from_article "docker build -q -t lavka:1 target/lavka"); expect_ok $? "сборка и ls"
expect_block "$out" ".git" "вывод — как в статье"
expect_not_contains "$out" ".env" "в контейнере .env нет"
note "база: $OSNOVA"

section "Часть 1: .env целый в третьем слое, записка — в четвёртом"
out=$(run_from_article "bash sloi.sh lavka:1"); expect_ok $? "sloi.sh"
expect_block "$out" "layers: 4" "вывод — как в статье"
if [ ! -s target/sloi/4/app/.wh..env ]; then pass "записка пустая"; else fail "записка не пустая"; fi
build_probe target/lavka <<<"FROM $OSNOVA"$'\nRUN cp /etc/passwd /k && rm /k' >/dev/null
bash sloi.sh lavka:proba >/dev/null
if [ -z "$(find target/sloi/2 -name '*k' -type f)" ]; then pass "создал и стёр в одной RUN — в слое пусто"; else fail "файл в слое есть"; fi

section "Часть 2: ARG — в docker history и в логе; ENV — ещё и в контейнере"
out=$(run_from_article 'docker build -q -t lavka:arg -f obraz/arg.Dockerfile \'); expect_ok $? "сборка и история"
expect_block "$out" 'CMD ["cat" "zerno.txt"]' "вывод — как в статье"
bash sloi.sh lavka:arg >/dev/null
if grep -rqa primer-ne-klyuch target/sloi/[0-9]*; then fail "ключ нашёлся файлом в слое"; else pass "ни в одном слое файла с ключом нет"; fi
out=$(docker build --no-cache --progress=plain -f obraz/arg.Dockerfile --build-arg SKLAD_KEY=primer-ne-klyuch target/lavka 2>&1); expect_ok $? "сборка с ARG, хотя есть предупреждение"
expect_contains "$out" 'RUN test -n "primer-ne-klyuch" &&' "значение в логе сборки"
expect_contains "$out" 'SecretsUsedInArgOrEnv: Do not use ARG or ENV instructions for sensitive data (ARG "SKLAD_KEY") (line 3)' "предупреждение — как в статье"
expect_contains "$(cat "$ARTICLE")" 'SecretsUsedInArgOrEnv: Do not use ARG or ENV instructions for sensitive data (ARG "SKLAD_KEY") (line 3)' "и оно стоит в статье"
{ echo '# check=error=true'; cat obraz/arg.Dockerfile; } | docker build -q -f - target/lavka >/dev/null 2>&1; expect_failed $? "check=error=true"
out=$(sed 's/SKLAD_KEY/SKLAD_PROPUSK/g' obraz/arg.Dockerfile | docker build --check -f - target/lavka 2>&1); expect_ok $? "SKLAD_PROPUSK: Docker молчит"
build_probe target/lavka <<<"FROM $OSNOVA"$'\nENV DB_PASSWORD=primer' >/dev/null
expect_contains "$(docker run --rm lavka:proba env)" "DB_PASSWORD=primer" "ENV — в контейнере"
expect_contains "$(docker history --no-trunc lavka:proba)" "ENV DB_PASSWORD=primer" "ENV — в истории"

section "Часть 2: итоговый образ чист, а первая ступень — в кеше"
out=$(run_from_article "docker build -q -t lavka:2 -f obraz/stupeni.Dockerfile target/lavka"); expect_ok $? "сборка и поиск"
expect_block "$out" "layers: 3" "вывод — как в статье"
out=$(run_from_article "docker build -q --target build -t lavka:build -f obraz/stupeni.Dockerfile target/lavka"); expect_ok $? "ступень по имени"
expect_block "$out" "DB_PASSWORD=primer" "вывод — как в статье"
out=$(docker build --progress=plain --target build -f obraz/stupeni.Dockerfile target/lavka 2>&1)
if [ "$(grep -c CACHED <<<"$out")" -ge 3 ]; then pass "шаги ступени — из кеша"; else fail "шаги ступени не из кеша"; show "$out"; fi

# Сколько файлов выгруженного кеша содержат пароль: слои в нём сжаты, поэтому каждый распаковать. grep здесь
# без -q: с ним он вышел бы на первой находке, оборвал cat, и pipefail превратил бы находку в «не нашёл».
cache_hits() {
    local blob hits=0
    for blob in "$1"/blobs/sha256/*; do
        if { tar -xOf "$blob" 2>/dev/null; cat "$blob"; } | grep -aF DB_PASSWORD=primer >/dev/null; then hits=$((hits + 1)); fi
    done
    echo "$hits"
}
# Кеш выгружает не всякий Docker: прежний способ держать образы этого не умеет — тогда здесь не проверить.
# Метка времени в контексте — чтобы ступень собралась заново: слои, уже ушедшие в образ, min выгрузит тоже.
cp -r target/lavka target/kesh-lavka; date +%s%N >target/kesh-lavka/metka.txt
if docker buildx build --cache-to type=local,dest=target/kesh-min,mode=min -f obraz/stupeni.Dockerfile target/kesh-lavka >target/kesh.log 2>&1; then
    docker buildx build -q --cache-to type=local,dest=target/kesh-max,mode=max -f obraz/stupeni.Dockerfile target/kesh-lavka >/dev/null 2>&1
    if [ "$(cache_hits target/kesh-min)" -eq 0 ]; then pass "mode=min: пароля в кеше нет"; else fail "mode=min: пароль в кеше"; fi
    if [ "$(cache_hits target/kesh-max)" -gt 0 ]; then pass "mode=max: пароль в кеше"; else fail "mode=max: пароля в кеше нет"; fi
elif grep -qF "Cache export is not supported" target/kesh.log; then
    note "выгрузку кеша этот Docker не умеет — min и max здесь не проверены"
else
    fail "кеш не выгрузился"; show "$(tail -n 5 target/kesh.log)"
fi

# ARG в первой ступени: в истории нет, в подробном паспорте сборки есть.
probe="FROM $OSNOVA AS build"$'\nARG SKLAD_KEY\nRUN test -n "$SKLAD_KEY" && echo x >/z.txt\nFROM '"$OSNOVA"$'\nCOPY --from=build /z.txt /'
if out=$(build_probe target/lavka --provenance=mode=max --build-arg SKLAD_KEY=primer-ne-klyuch <<<"$probe"); then
    expect_not_contains "$(docker history --no-trunc lavka:proba)" "primer-ne-klyuch" "в docker history ключа нет"
    expect_search lavka:proba target/sklad.key 1 "подробный паспорт сборки: ключ в описании"
elif grep -qiF "attestation" <<<"$out"; then
    note "паспорт сборки этот Docker не прикладывает — mode=max здесь не проверен"
else
    fail "сборка с паспортом"; show "$out"
fi

section "Часть 3: секрет сборки следа не оставляет"
out=$(run_from_article "docker build -q -t lavka:3 -f obraz/sekret.Dockerfile --secret id=sklad,src=target/sklad.key target/lavka"); expect_ok $? "сборка и история"
expect_contains "$out" "RUN /bin/sh -c test -s /run/secrets/sklad" "в истории — путь"
expect_not_contains "$out" "primer-ne-klyuch" "а не ключ"
expect_contains "$(cat "$ARTICLE")" "$(grep '^RUN /bin/sh' <<<"$out")" "и эта строка стоит в статье"
docker run --rm lavka:3 ls /run/secrets/sklad >/dev/null 2>&1; expect_failed $? "в контейнере файла нет"
build_probe target/lavka --secret id=maven,src=target/sklad.key <<<"FROM $OSNOVA"$'\nRUN --mount=type=secret,id=maven,required=true,target=/root/.m2/settings.xml test -s /root/.m2/settings.xml' >/dev/null; expect_ok $? "target= кладёт секрет туда, где Maven ищет настройки"
expect_search lavka:proba target/sklad.key 0 "и в образе его нет"
out=$(docker build --no-cache -f obraz/sekret.Dockerfile target/lavka 2>&1); expect_failed $? "без --secret"
expect_block "$(sed 's/\x1b\[[0-9;]*m//g' <<<"$out")" "ERROR: failed to build: failed to solve: secret sklad: not found" "ошибка — как в статье"
echo "drugoj-klyuch" >target/novyj.key
out=$(docker build --progress=plain -f obraz/sekret.Dockerfile --secret id=sklad,src=target/novyj.key target/lavka 2>&1)
expect_contains "$(grep -A 1 'RUN --mount' <<<"$out")" "CACHED" "новый ключ — шаг всё равно из кеша"
SKLAD_KEY=primer-ne-klyuch docker build -q --no-cache -f obraz/sekret.Dockerfile --secret id=sklad,env=SKLAD_KEY target/lavka >/dev/null 2>&1; expect_ok $? "ключ из переменной"

section "Часть 4: таблица .dockerignore"
mkdir -p target/tablica/config
for file in .env .env.prod config/.env; do echo "DB_PASSWORD=primer" >"target/tablica/$file"; done
for row in '.env|`.env.prod`, `config/.env`' '.env*|`config/.env`' '**/.env|`.env.prod`' '**/.env*|nothing'; do
    pattern=${row%%|*}; want=${row#*|}
    echo "$pattern" >target/tablica/.dockerignore
    build_probe target/tablica <<<"FROM $OSNOVA"$'\nWORKDIR /app\nCOPY . .' >/dev/null
    got=$(docker run --rm lavka:proba find . -name '.env*' -type f | sed 's#^\./##' | LC_ALL=C sort | sed 's/.*/`&`/' | paste -sd, | sed 's/,/, /g')
    if [ "${got:-nothing}" = "$want" ]; then pass "$pattern — $want"; else fail "$pattern — ${got:-nothing}, в статье $want"; fi
    expect_contains "$(cat "$ARTICLE")" "| \`$pattern\` | $want |" "строка есть в таблице"
done
git -C target/lavka check-ignore -q config/.env; expect_ok $? ".gitignore: .env закрывает и config/.env"
(cd target/chisto && printf 'FROM %s\nWORKDIR /app\nCOPY . .\nRUN rm .env\n' "$OSNOVA" | docker build -q -f - . >/dev/null 2>&1); expect_failed $? "дверь закрыта — RUN rm .env падает"
docker build -q -t lavka:proba target/chisto >/dev/null 2>&1; expect_search lavka:proba target/lavka/.env 0 "с закрытой дверью пароля в образе нет"

section "Часть 4: poisk.sh — красное, красное, зелёное; не проверено"
out=$(run_from_article "bash poisk.sh lavka:1 target/lavka/.env")
expect_block "$out" "red · image lavka:1 — the secret is here:" "вывод — как в статье"
expect_search lavka:1 target/lavka/.env 1 "плохой образец"
expect_search lavka:3 target/sklad.key 0 "хороший образец"
expect_not_contains "$(bash poisk.sh lavka:1 target/lavka/.env)" "primer" "секрета в отчёте нет"
: >target/pusto
expect_search lavka:3 target/pusto 2 "пустой файл"
expect_search lavka:3 target/netu 2 "файла нет"
expect_search lavka:netu target/sklad.key 2 "образа нет"
bash sloi.sh lavka:1 >/dev/null; grep -rlaF -f target/pusto target/sloi >/dev/null; code=$?
if [ "$code" -eq 1 ]; then pass "голый grep с пустым файлом: «не нашёл», код 1"; else fail "голый grep с пустым файлом: код $code"; fi
mkdir -p target/jar && cp target/lavka/.env target/jar/application.properties && base64 target/lavka/.env >target/jar/base64.txt
jar -cf target/jar/app.jar -C target/jar application.properties 2>/dev/null
build_probe target/jar <<<"FROM $OSNOVA"$'\nCOPY app.jar base64.txt /' >/dev/null
expect_search lavka:proba target/lavka/.env 0 "граница: в app.jar и в base64 поиск не видит"
build_probe target/lavka <<<"FROM $OSNOVA"$'\nENV TZ=UTC' >/dev/null
printf 'DB_PASSWORD=primer\nTZ=UTC\n' >target/ves.env
expect_search lavka:proba target/ves.env 1 "граница: безобидная строка из .env — тоже находка"

section "Сломай сам 1: команда скопировала ключ — правило зелёное, поиск красный"
sed 's#test -s /run/secrets/sklad#cp /run/secrets/sklad .#' obraz/sekret.Dockerfile >target/kopiya.Dockerfile
docker build -q -t lavka:5 -f target/kopiya.Dockerfile --secret id=sklad,src=target/sklad.key target/lavka >/dev/null 2>&1; expect_ok $? "сборка"
out=$(run_from_article "bash poisk.sh lavka:5 target/sklad.key"); expect_failed $? "поиск"
expect_block "$out" "red · image lavka:5 — the secret is here:" "вывод — как в статье"
cp target/kopiya.Dockerfile target/chisto/Dockerfile && git -C target/chisto commit -q -am "Keep the key"
expect_contains "$(gate target/chisto)" "green · no passwords in layers" "правило пропускает"

section "Сломай сам 2: искать в нераспакованном архиве"
v=$(make_variant arhiv); mkdir -p "$v/target"; cp -r target/lavka "$v/target/"
sed -i '/grep -rlaF/s#target/sloi#target/arhiv#' "$v/poisk.sh"
out=$(run_from_article "bash poisk.sh lavka:1 target/lavka/.env" "$v"); code=$?
layer=$(sed 's/.*"Layers":\["\([^"]*\)".*/\1/' "$v/target/arhiv/manifest.json")
if gzip -t "$v/target/arhiv/$layer" 2>/dev/null; then
    out=$(cd "$v" && bash poisk.sh lavka:1 target/lavka/.env); expect_ok $? "слои сжаты: ложное зелёное"
    expect_block "$out" "green · image lavka:1 — no secret, layers: 4" "вывод — как в статье"
else
    expect_contains "$out" "red · image lavka:1" "слои не сжаты: красное, как сказано в статье"
    note "ложное зелёное на сжатых слоях здесь не проверено"
fi

section "Сломай сам 3: не склеивать перенос строки"
v=$(make_variant bez-skleiki)
python3 - "$v/$CODE/NoPasswordInLayer.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
glue = r'.replaceAll("\\\\[ \\t]*\\n", " ")'
assert text.count(glue) == 1
path.write_text(text.replace(glue, ""), encoding="utf-8")
PY
expect_ok $? "склейка убрана"
expect_contains "$(cat "$ARTICLE")" '`.replaceAll("\\\\[ \\t]*\\n", " ")`' "это место названо в статье"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_block "$out" "expected: Verdict[color=GREEN, reason=Dockerfile instructions checked: 5]" "вывод — как в статье"
expect_contains "$out" "Tests run: 22, Failures: 2, Errors: 0" "покраснели два образца из девятнадцати"

section "Убрать за собой"
docker image rm lavka:proba >/dev/null 2>&1
run_from_article "docker image rm lavka:1 lavka:2 lavka:3 lavka:5 lavka:arg lavka:build" >/dev/null; expect_ok $? "образы удалены"
unset JAVA_TOOL_OPTIONS
