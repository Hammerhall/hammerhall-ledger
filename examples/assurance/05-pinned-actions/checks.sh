# Статья 5 «Действия только по SHA — и lock-файл GitHub» серии «Assurance» — утверждения статьи, которые
# проверяет прогон. Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (статья 2 и правило ActionsLocked) уже прошла. Здесь: куски кода и вывод в тексте —
# от прогона; действие внутри действия и передвинутая метка — на местных репозиториях privoz.sh, раннер заменяет
# zapusk.sh; ворота на лавке; что правило видит в YAML; три поломки из «Сломай сам». Что делает сам GitHub —
# lock-файл, расширение gh actions-lock, Dependabot, настройка «полный SHA», — здесь не проверить: это по документации.

ARTICLE=${ROOT:-}/assurance/05-pinned-actions.md
CODE=src/main/java/example/vorota
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
export PR_TITLE="Меню на сайт" PR_DESCRIPTION="Больше не выкладываем руками" SITE_TOKEN=primer
VITRINA=target/privoz/master/vitrina
VYKLADKA=target/privoz/pomoshnik/vykladka

# Куски ```java и ```yaml до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
article = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
body = re.split(r"(?m)^## Пример целиком", article)[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml")]}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml") or re.match(r"\s*(//|#) фрагмент:", block):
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

# Блок вывода из статьи (первый, где есть эта строка) — весь в выводе прогона, по порядку.
# «…» в статье — пропуск. Аргументы: вывод, строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:].splitlines() for f in text.split("```")[1::2] if f.startswith("\n")]
blocks = [b for b in blocks if sys.argv[2].rstrip() in (line.rstrip() for line in b)]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0]:
    if line.strip() != "…" and line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

# Команда есть в статье дословно — и только потом выполняется.
from_article() {
    if grep -qxF -- "$1" "$ARTICLE"; then bash -c "$1" 2>&1; else echo "в статье нет команды: $1"; fi
}

# Ворота на одном workflow: он лежит в ветке work маленькой лавки. Аргумент: текст файла. Печатает строки правила.
ask_about() {
    local repo="$VARIANTS/odin-workflow"
    rm -rf "$repo" && mkdir -p "$repo/.github/workflows"
    (
        cd "$repo" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
            && git config commit.gpgsign false && git commit -q --allow-empty -m "Пусто" && git switch -q -c work \
            && printf '%s\n' "$1" >.github/workflows/odin.yml && git add .github && git commit -q -m "Workflow"
    ) || echo "лавка не собрана"
    java -cp "target/classes:target/lib/*" example.vorota.Gate "$repo" main work 2>/dev/null | grep -A5 'чужие действия'
}

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 19 в ControlTest, 3 в GateTest, все зелёные"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 19, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Зачем: SHA снаружи тот же, метку внутри передвинули — выполняется другой код"
bash privoz.sh >/dev/null; expect_ok $? "privoz.sh"
sha=$(git -C "$VITRINA" rev-parse v1.2.0); sha13=$(git -C "$VITRINA" rev-parse v1.3.0)
helper=$(git -C "$VYKLADKA" rev-parse v1.2.0); evil=$(git -C "$VYKLADKA" rev-parse pravka)
call="bash zapusk.sh master/vitrina@$sha"
out=$(from_article "$call"); show "$out"
expect_block "$out" "pomoshnik/vykladka@v1 → коммит ${helper:0:7}" "до подмены — как в статье"
expect_not_contains "$out" "токен" "до подмены токен никто не трогает"
out=$(from_article "git -C target/privoz/pomoshnik/vykladka tag -f v1 pravka"; from_article "$call"); show "$out"
expect_block "$out" "Updated tag 'v1' (was ${helper:0:7})" "после подмены — как в статье"
expect_contains "$out" "→ коммит ${evil:0:7}" "под меткой — другой коммит"
if [ "$(git -C "$VITRINA" rev-parse v1.2.0)" = "$sha" ]; then pass "master/vitrina не менялось"; else fail "master/vitrina изменилось"; fi

section "Часть 1: по метке — чужой код, по SHA — прежний; ls-remote; action.yml закреплённого коммита"
expect_contains "$(bash zapusk.sh pomoshnik/vykladka@v1)" "токен" "по метке — чужой код"
out=$(from_article "bash zapusk.sh pomoshnik/vykladka@$helper"); show "$out"
expect_block "$out" "pomoshnik/vykladka@$helper → коммит ${helper:0:7}" "вывод — как в статье"
expect_block "$(from_article 'git ls-remote "file://$PWD/target/privoz/pomoshnik/vykladka" v1.2.0')" "$helper"$'\t'"refs/tags/v1.2.0" "git ls-remote"
expect_block "$(from_article "git -C target/privoz/master/vitrina show v1.2.0:action.yml")" "    - uses: pomoshnik/vykladka@v1" "внутри — метка"

section "Часть 3: ворота на лавке — две причины, код 1; master/vitrina проходит, хотя внутри метка"
bash lavka-sait.sh >/dev/null; expect_ok $? "lavka-sait.sh"
expect_contains "$(cat target/lavka/.github/workflows/sait.yml)" "master/vitrina@$sha   # v1.2.0" "в лавке — тот же SHA, что в статье"
GATE='java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work'
out=$(from_article "$GATE" | grep -v '^Picked up'); show "$out"
expect_block "$out" "красное · чужие действия закреплены — исправить: 2" "вывод — как в статье"
expect_not_contains "$out" "master/vitrina" "про master/vitrina — ни слова"
bash -c "$GATE" >/dev/null 2>&1; code=$?
if [ "$code" -eq 1 ]; then pass "код 1"; else fail "код $code, ждали 1"; fi
expect_not_contains "$(git -C target/lavka diff --name-only main...work)" "testy.yml" "testy.yml пул-реквест не менял"

section "Часть 3: обе строки лавки исправлены — зелёное и говорит, что вложенных не смотрело"
v=$(make_variant fixed)
pinned='actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1'
sed -i "s|actions/checkout@.*|$pinned|" "$v/lavka-sait.sh"
(cd "$v" && bash lavka-sait.sh >/dev/null)
out=$(java -cp "target/classes:target/lib/*" example.vorota.Gate "$v/target/lavka" main work 2>/dev/null); expect_ok $? "ворота открыты"
expect_block "$out" "зелёное · чужие действия закреплены — lock-файлом: 0, только своим SHA: 3" "вывод — как в статье"

section "Часть 3: шаг, а не слово uses: команда, вызов workflow, адрес строкой ниже, запись в одну строку"
expect_contains "$(ask_about $'on: push\njobs:\n  a:\n    steps:\n      - run: |\n          echo "uses: x/y@v1"')" "lock-файлом: 0, только своим SHA: 0" "uses в команде — не вызов"
expect_contains "$(ask_about $'on: push\njobs:\n  a:\n    uses: x/y/.github/workflows/z.yml@v1')" "lock-файлом: 0, только своим SHA: 0" "вызов чужого workflow — не это правило"
expect_contains "$(ask_about $'on: push\njobs:\n  a:\n    steps:\n      - uses:\n          x/y@v1')" "не закреплено: x/y@v1" "адрес строкой ниже — видно"
expect_contains "$(ask_about $'on: push\njobs:\n  a:\n    steps: [{uses: x/y@v1}]')" "не закреплено: x/y@v1" "запись в одну строку — видно"
expect_contains "$(ask_about $'on: push\njobs:\n  a:\n    steps:\n      - uses: docker://alpine:3.22')" "не закреплено: docker://alpine:3.22" "образ по метке"
expect_contains "$(ask_about "$(printf 'on: push\njobs:\n  a:\n    steps:\n      - uses: docker://alpine@sha256:%064d   # 3.22' 0)")" "lock-файлом: 0, только своим SHA: 1" "образ по digest"
expect_contains "$(ask_about $'on: push\njobs: [')" "не проверено" "сломанный YAML — не проверено"

section "check.yml песочницы проходит своё же правило; библиотеки — в команде"
expect_contains "$(ask_about "$(cat .github/workflows/check.yml)")" "lock-файлом: 0, только своим SHA: 2" "checkout и setup-java"
expect_contains "$(cat .github/workflows/check.yml)" 'java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD' "последняя строка"

section "Часть 4: diff версий мастера; по новому SHA передвинутая метка уже не страшна"
expect_block "$(from_article "git -C target/privoz/master/vitrina diff v1.2.0 v1.3.0")" "-    - uses: pomoshnik/vykladka@v1" "diff — как в статье"
out=$(from_article "bash zapusk.sh master/vitrina@$sha13"); show "$out"
expect_block "$out" "master/vitrina@$sha13 → коммит ${sha13:0:7}" "вывод — как в статье"
expect_not_contains "$out" "токен" "чужого кода нет, хотя v1 всё ещё передвинута"
expect_contains "$(git -C "$VYKLADKA" log -1 --format=%s v1)" "Мелкая правка" "как назывался коммит"
expect_contains "$(git -C "$VYKLADKA" diff v1.2.0 v1)" "SITE_TOKEN" "а в diff — SITE_TOKEN"

section "Сломай сам 1: короткий SHA сойдёт за полный — краснеет один образец"
v=$(make_variant short-sha)
sed -i 's/\[0-9a-f\]{40}/[0-9a-f]{7,40}/' "$v/$CODE/ActionsLocked.java"
expect_contains "$(cat "$v/$CODE/ActionsLocked.java")" "{7,40}" "правка легла"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "    .github/workflows/sait.yml:4 — не закреплено: master/vitrina@4f4407b]" "вывод — как в статье"
expect_contains "$out" "Tests run: 22, Failures: 1, Errors: 0" "упал один"

section "Сломай сам 2: без комментариев краснеет хороший образец"
v=$(make_variant no-comments)
sed -i '/options.setProcessComments(true);/d' "$v/$CODE/StepCall.java"
expect_not_contains "$(cat "$v/$CODE/StepCall.java")" "setProcessComments" "правка легла"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "    .github/workflows/sait.yml:4 — не подписана версия: master/vitrina]" "вывод — как в статье"
expect_contains "$out" "Tests run: 22, Failures: 1, Errors: 0" "упал один"

section "Сломай сам 3: версия в комментарии врёт — отчёт тот же, а ls-remote показывает другой номер"
before=$(bash -c "$GATE" 2>/dev/null)
v=$(make_variant lie)
sed -i 's/   # v1\.2\.0$/   # v1.3.0/' "$v/lavka-sait.sh"
(cd "$v" && bash lavka-sait.sh >/dev/null)
expect_contains "$(cat "$v/target/lavka/.github/workflows/sait.yml")" "$sha   # v1.3.0" "правка легла"
after=$(java -cp "target/classes:target/lib/*" example.vorota.Gate "$v/target/lavka" main work 2>/dev/null)
if [ -n "$before" ] && [ "$before" = "$after" ]; then pass "отчёт тот же"; else fail "отчёт другой: $after"; fi
expect_block "$(from_article 'git ls-remote "file://$PWD/target/privoz/master/vitrina" v1.3.0')" "$sha13"$'\t'"refs/tags/v1.3.0" "номер другой"
