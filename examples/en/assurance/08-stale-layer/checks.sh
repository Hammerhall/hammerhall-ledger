# Английская редакция статьи 8 серии «Assurance» (en/assurance/08-stale-layer.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh. Нужен Docker.
#
# mvn verify песочница vorota (после статьи 2, с BaseByDigest) уже прошла. Здесь команды берутся из текста статьи
# и выполняются по порядку настоящим Docker, а их вывод сверяется с блоком под командой. «Склад» — jwebserver из JDK.
#
# Порт склада у каждого прогона свой: он стоит в тексте RUN, поэтому кеш прошлого прогона не подходит, и первая сборка
# всегда честная. Базы — alpine с Docker Hub, по digest из статьи. Где Docker Hub закрыт, свои базы дают переменными
# LAVKA_OLD и LAVKA_NEW: «имя:3.25.0@sha256:…» и «имя:3.25.1@sha256:…». В CI их нет.
# По документации, а не здесь: что бот меняет digest, что раннер GitHub каждый раз новый и что скан заглядывает в jar.

ARTICLE=${ROOT:-}/en/assurance/08-stale-layer.md
CODE=src/main/java/example/vorota
RULE="base image pinned and updated"
HUB_OLD=$(grep -m 1 '^FROM ' Dockerfile | cut -d' ' -f2)
HUB_NEW=$(grep -m 1 '^NEW=' "$ARTICLE" | cut -d= -f2)
OLD=${LAVKA_OLD:-$HUB_OLD}
NEW=${LAVKA_NEW:-$HUB_NEW}
SKLAD_PID=""
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек

cleanup() {
    [ -n "$SKLAD_PID" ] && kill "$SKLAD_PID" 2>/dev/null
    docker image rm -f lavka >/dev/null 2>&1
    return 0
}
trap cleanup EXIT

# Блок ```bash из статьи, в котором есть эта строка, — первый такой. С «вывод» вторым аргументом — блок вывода под ним.
block() {
    python3 - "$ARTICLE" "$1" "${2:-}" <<'PY'
import pathlib, sys
fences = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("```")[1::2]
blocks = [f.split("\n", 1) for f in fences]
for i, (lang, text) in enumerate(blocks):
    if lang == "bash" and sys.argv[2] in text.splitlines():
        if sys.argv[3]:
            lang, text = blocks[i + 1]
            if lang:
                sys.exit("под командой нет блока вывода")
        print(text, end="")
        break
else:
    sys.exit(f"в статье нет блока с этой строкой: {sys.argv[2]}")
PY
}

# Строки блока — все в выводе и по порядку. «…» в статье — пропуск. Аргументы: блок, вывод, пояснение.
expect_text() {
    if [ -n "$1" ] && WANT="$1" GOT="$2" python3 - <<'PY'
import os, sys
real = iter([line.rstrip() for line in os.environ["GOT"].splitlines()])
for line in os.environ["WANT"].splitlines():
    if line.strip() != "…" and line.rstrip().removeprefix("… ") not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; show "$2"; fi
}

# Выполнить блок из статьи: порт склада и базы — этого прогона, ход сборки — построчно. Вывод — в OUT, код — в CODE_OUT.
run_block() {
    local text
    text=$(block "$1")$'\n' || { fail "$text"; return; }
    text=${text//8765/$PORT}
    text=${text//docker build /docker build --progress plain }
    text=${text//alpine:3.25.1$'\n'/${NEW%@*}$'\n'}            # docker buildx imagetools inspect alpine:3.25.1
    text=${text//$HUB_OLD/$OLD}; text=${text//$HUB_NEW/$NEW}
    text=${text//s\/\$OLD\/\$NEW\//s|\$OLD|\$NEW|}
    OUT=$(OLD="$OLD" NEW="$NEW" bash -e -c "$text" 2>&1); CODE_OUT=$?
    OUT=${OUT//$PORT/8765}
}

# Блок из статьи → его вывод под ним. Аргументы: строка блока, пояснение, код выхода (без него — 0).
expect_block() {
    local want
    run_block "$1"
    if [ "$CODE_OUT" -eq "${3:-0}" ]; then pass "$2: код выхода ${3:-0}"; else fail "$2: код выхода $CODE_OUT, ждали ${3:-0}"; fi
    want=$(block "$1" вывод)
    expect_text "$(grep -v '^ => ' <<<"$want")" "$OUT" "$2: вывод — как в статье"
    if grep -q '^ => ' <<<"$want"; then
        expect_steps "$want" "$2: шаги сборки — как в статье"
    fi
}

# Шаги « => CACHED [ступень 2/4] …»: в терминале Docker рисует их так, в построчном выводе — двумя строками.
expect_steps() {
    if WANT="$1" GOT="$OUT" python3 - <<'PY'
import os, re, sys
steps, cached = {}, set()
for line in os.environ["GOT"].splitlines():
    if m := re.match(r"#(\d+) (\[\w+ \d+/\d+\] .*)", line):
        steps[m[1]] = m[2]
    elif m := re.match(r"#(\d+) CACHED", line):
        cached.add(m[1])
real = {f" => {'CACHED ' if n in cached else ''}{text}" for n, text in steps.items()}
want = [line for line in os.environ["WANT"].splitlines() if line.startswith(" => ")]
missing = [line for line in want if line not in real]
sys.exit("нет шага: " + "; ".join(missing) if missing else 0)
PY
    then pass "$2"; else fail "$2"; show "$OUT"; fi
}

# Склад: jwebserver на свободном порту отдаёт target/sklad этой папки.
sklad_up() {
    local i
    for i in 1 2 3 4 5; do
        PORT=$((20000 + RANDOM % 20000))
        jwebserver -b 0.0.0.0 -p "$PORT" -d "$PWD/target/sklad" >>sklad.log 2>&1 &
        SKLAD_PID=$!
        if wait_http "http://127.0.0.1:$PORT/paket.txt" 10 >/dev/null; then
            sed -i "s/8765/$PORT/" Dockerfile
            sed -i "s|$HUB_OLD|$OLD|" Dockerfile
            visits >/dev/null                                 # свой вопрос «поднялся ли» — не в счёт
            return 0
        fi
        kill "$SKLAD_PID" 2>/dev/null
        echo "попытка $i: склад на порту $PORT не поднялся"
    done
    return 1
}
sklad_down() { kill "$SKLAD_PID" 2>/dev/null; wait "$SKLAD_PID" 2>/dev/null; SKLAD_PID=""; }

# Кто приходил на склад с прошлого вопроса: имена файлов через пробел, по алфавиту.
visits() {
    sleep 0.3
    grep -o 'GET /[^ ]*' sklad.log | cut -d/ -f2 | sort | paste -sd' '
    : >sklad.log
}
expect_visits() { local got; got=$(visits); if [ "$got" = "$1" ]; then pass "$2"; else fail "$2: на складе «$got», ждали «$1»"; fi; }

# Когда создан слой, в чьей команде есть этот текст.
layer_date() { docker history --no-trunc --format '{{.CreatedAt}}|{{.CreatedBy}}' lavka | grep -F -- "$1" | head -n 1 | cut -d'|' -f1; }

section "Код в тексте — из «Примера целиком»"
out=$(python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml"), pathlib.Path("Dockerfile")]
files = [set(flat(p.read_text(encoding="utf-8"))) for p in paths]
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml", "dockerfile") or re.match(r"\s*(//|#) fragment:", block):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or not seen else 0)
PY
); expect_ok $? "куски статьи"; show "$out"
out=$(block 'echo "package $1" >target/sklad/paket.txt               # always the same name')
expect_text "$out" "$(cat sklad.sh)" "две строки sklad.sh"

section "Тесты: 17 в ControlTest, 3 в GateTest, все зелёные; библиотека — в target/lib"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 17, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"
expect_text "$(block "ls target/lib" вывод)" "$(ls target/lib)" "ls target/lib — как в статье"

section "Склад и первая сборка"
note "$(docker version --format 'Docker {{.Server.Version}}'), базы: ${OLD%@*} и ${NEW%@*}"
MAIN=$PWD
cd "$(make_variant obraz)" || exit 1
bash sklad.sh 1.0 >/dev/null; expect_ok $? "sklad.sh 1.0"
sklad_up; expect_ok $? "jwebserver"
expect_block "docker build --add-host sklad=host-gateway -t lavka ." "первая сборка"
expect_visits "biblioteka-1.0.txt paket.txt" "на склад приходили за обоими"
package_date=$(layer_date "wget -qO /paket.txt")

section "На складе 1.1, поменяли цену: сборка с кешем отдаёт старый пакет"
sleep 1.1                                                     # чтобы даты слоёв различались
expect_block "bash sklad.sh 1.1" "сборка с кешем"
expect_visits "" "на склад никто не ходил"
expect_contains "$(docker run --rm lavka cat /menu.txt)" "latte 270" "а цена в образе новая"

section "docker history: слой пакета старый, верхний — новый"
run_block 'docker history --format "table {{.CreatedSince}}\t{{.CreatedBy}}" lavka'
expect_ok "$CODE_OUT" "docker history"; show "$OUT"
expect_text "$(block 'docker history --format "table {{.CreatedSince}}\t{{.CreatedBy}}" lavka' вывод | sed 's/^.*   *//')" \
    "$(sed 's/^.*   *//' <<<"$OUT")" "строки — как в статье, без дат"
if [ -n "$package_date" ] && [ "$(layer_date "wget -qO /paket.txt")" = "$package_date" ]; then
    pass "дата слоя пакета — от первой сборки"
else
    fail "дата слоя пакета: «$(layer_date "wget -qO /paket.txt")», у первой сборки — «$package_date»"
fi
if [ "$(layer_date "COPY menu.txt")" != "$package_date" ]; then pass "дата слоя с ценой — новая"; else fail "дата слоя с ценой старая"; fi

section "--no-cache: пакет новый, база и библиотека прежние"
expect_block "docker build --no-cache --add-host sklad=host-gateway -t lavka ." "--no-cache"
expect_visits "biblioteka-1.0.txt paket.txt" "на склад приходили за обоими"
expect_contains "$(docker build -q --add-host sklad=host-gateway -t lavka . && docker run --rm lavka)" "package 1.1" "обычная сборка после неё"
expect_visits "" "…взяла новый слой из кеша"

section "--no-cache-filter: только своя ступень; опечатку в имени Docker не замечает"
expect_block "docker build --no-cache-filter zapusk --add-host sklad=host-gateway -t lavka ." "--no-cache-filter zapusk"
got=$(grep -o '"GET .*' sklad.log)
expect_text "$(python3 - "$ARTICLE" <<'PY'
import pathlib, sys
print(next(f.strip() for f in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("```")[1::2] if '"GET ' in f))
PY
)" "$got" "во втором окне — строка из статьи"
expect_visits "paket.txt" "за библиотекой не приходили"
expect_block "docker build --no-cache-filter zapusc --add-host sklad=host-gateway -t lavka ." "опечатка в имени ступени"
expect_not_contains "$OUT" "WARN" "ни предупреждения"
expect_visits "" "на склад никто не ходил"

section "--pull: база по digest та же, RUN из кеша"
run_block "docker build --pull --add-host sklad=host-gateway -t lavka ."; expect_ok "$CODE_OUT" "--pull"
expect_text $'3.25.0\npackage 1.2\nlibrary 1.0' "$OUT" "те же три строки, как сказано в статье"
expect_visits "" "на склад никто не ходил"

section "Старая база: у неё свои пакеты; новый digest меняет и базу, и слой над ней"
expect_block 'docker run --rm "$OLD" apk list -I apk-tools' "apk у двух баз"
run_block "docker buildx imagetools inspect alpine:3.25.1"; expect_ok "$CODE_OUT" "imagetools inspect"
expect_regex "$OUT" '^Digest: +sha256:[0-9a-f]{64}$' "строка Digest:"
# shellcheck disable=SC2016  # строка статьи дословно
expect_block 'sed -i.bak "s/$OLD/$NEW/" Dockerfile' "новый digest"
expect_visits "biblioteka-1.0.txt paket.txt" "кеш к новой базе не подошёл"

section "Старая библиотека: новый номер"
run_block 'sed -i.bak "s/biblioteka-1.0/biblioteka-1.3/" Dockerfile'; expect_ok "$CODE_OUT" "новый номер библиотеки"
expect_text $'3.25.1\npackage 1.3\nlibrary 1.3' "$OUT" "свежие все три строки"
expect_visits "biblioteka-1.3.txt" "пакет — из кеша"
sklad_down

section "Таблица «Что чем чинится»: каждая строка — на образе, где старое всё"
cd "$MAIN" && cd "$(make_variant tablica)" || exit 1
bash sklad.sh 1.0 >/dev/null; sklad_up; expect_ok $? "jwebserver"
sed "s|$OLD|$NEW|" Dockerfile >novaya-baza
sed "s/biblioteka-1.0/biblioteka-2.0/" Dockerfile >novaya-biblioteka
build() { docker build -q --add-host sklad=host-gateway -t lavka "$@" . >/dev/null 2>&1; docker run --rm lavka | paste -sd'|'; }
row() { local want=$1 what=$2 got; shift 2; got=$(build "$@"); if [ "$got" = "$want" ]; then pass "$what — $got"; else fail "$what: «$got», ждали «$want»"; fi; }
row "3.25.0|package 1.0|library 1.0" "старое всё"
bash sklad.sh 2.0 >/dev/null
row "3.25.0|package 1.0|library 1.0" "собрали с кешем"
row "3.25.0|package 1.0|library 1.0" "--pull" --pull
row "3.25.0|package 1.0|library 2.0" "новый номер библиотеки" -f novaya-biblioteka
row "3.25.1|package 2.0|library 1.0" "новый digest" -f novaya-baza
row "3.25.0|package 2.0|library 1.0" "--no-cache-filter zapusk" --no-cache-filter zapusk
row "3.25.0|package 2.0|library 1.0" "--no-cache" --no-cache

section "Сломай сам 1: метку поменяли, digest забыли — внутри старая база"
sed -i "s|$NEW|$OLD|" Dockerfile
expect_block 'sed -i.bak "s/3.25.0@/3.25.1@/" Dockerfile' "метка без digest"
expect_not_contains "$OUT" "WARN" "ни предупреждения"
expect_contains "$(cat Dockerfile)" ":3.25.1@" "а в Dockerfile — 3.25.1"
sklad_down
cd "$MAIN" || exit 1

section "Ворота: базу закрепили, бота нет — красное"
expect_block "bash lavka.sh" "лавка с Dockerfile" 1
mkdir -p target/lavka/.github && cp .github/dependabot.yml target/lavka/.github/
sed -i "s/3.25.0@/3.25.1@/" target/lavka/Dockerfile
git -C target/lavka add -A && git -C target/lavka commit -q -m "Bot and a new tag"
out=$(PR_TITLE="Bot" PR_DESCRIPTION="" java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work 2>/dev/null)
expect_contains "$out" "green · $RULE — base images checked: 2" "с ботом — зелёное, и метка, которая врёт, ему не мешает"

section "Сломай сам 2: правило смотрит только привезённое"
run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }
# Какие образцы покраснели — по отчёту Surefire: там их номера в SAMPLES, с единицы.
red_samples() {
    python3 - "$1/target/surefire-reports/TEST-example.vorota.ControlTest.xml" <<'PY'
import sys, xml.etree.ElementTree as xml
print("\n".join(case.get("name") for case in xml.parse(sys.argv[1]).iter("testcase") if case.find("failure") is not None))
PY
}
article_red() { python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
print(next(f.strip("\n") for f in text.split("```")[1::2] if f.startswith("\nexpected:") and sys.argv[2] in f))
PY
}
v=$(make_variant only-changed)
sed -i 's/List<String> files = files(request);/List<String> files = request.changedFiles();/' "$v/$CODE/BaseByDigest.java"
expect_contains "$(cat "$v/$CODE/BaseByDigest.java")" "files = request.changedFiles();" "правка легла"
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_text "$(article_red "checked: 0")" "$out" "вывод — как в статье"
expect_contains "$out" "Tests run: 20, Failures: 1, Errors: 0" "краснеет один образец из пяти"
expect_contains "$(red_samples "$v")" "[16]" "…шестнадцатый: Dockerfile не трогали, поменяли меню"

section "Сломай сам 3: бота ищут по словам"
v=$(make_variant by-words)
python3 - "$v/$CODE/BaseByDigest.java" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
head, tail = text.split("        Map<String, Object> settings", 1)
path.write_text(head + '        return yaml.contains("package-ecosystem: docker");\n    }' + tail.split("\n    }", 1)[1], encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_text "$(article_red "checked: 1")" "$out" "вывод — как в статье"
expect_contains "$out" "Tests run: 20, Failures: 1, Errors: 0" "краснеет один образец"
expect_contains "$(red_samples "$v")" "[15]" "…пятнадцатый: docker закомментирован"

section "Песочница сама проходит своё правило"
v=$(make_variant self)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && git commit -q --allow-empty -m "Empty" && git switch -q -c work \
        && git add -A && git commit -q -m "Gate"
) || fail "вариант не собран"
out=$(PR_TITLE="Gate" PR_DESCRIPTION="" java -cp "target/classes:target/lib/*" example.vorota.Gate "$v" main work 2>/dev/null)
expect_contains "$out" "green · $RULE — base images checked: 2" "Dockerfile и dependabot.yml из статьи"
