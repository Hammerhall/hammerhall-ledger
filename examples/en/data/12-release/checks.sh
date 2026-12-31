# Английская редакция статьи 12 серии «Фабрика данных» (en/data/12-release.md). Те же проверки, что у русской,
# со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 12) уже прошла. Здесь — дорога читателя: три команды с первого экрана,
# сборка выпуска, склейка, одна часть без другой, другой предел, недособранная папка, старая папка. Команды берутся
# из текста статьи, вывод в тексте сверяется с прогоном. Сжатые байты зависят от zlib машины: где вывод статьи стоит на
# них, сверяется смысл, а знак в знак — только если сумма та же, что в статье. Что делают GitHub (пределы, выпуск,
# неизменяемость), PowerShell и copy на Windows, здесь не проверить: это по документации, см. первоисточники статьи.

ARTICLE=${LF:-${ROOT:-}}/en/data/12-release.md                # LF — проверка одной статьи, ROOT — вся сборка Ledger
RELEASE=src/main/java/example/velo/release
VELO=(java "${UTF8[@]}" -cp target/classes example.velo.Main)
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
rm -rf out out-8k out-medium out-full out-broken SOURCE.bak

# Куски ```java до «Примера целиком» — из файлов песочницы, ```json — из манифеста, который собрала статья: каждая
# строка (без хвостового комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" "$@" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *map(pathlib.Path, sys.argv[2:])]}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "json"):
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
sum_of() { sha256sum | cut -d' ' -f1; }
# Сумма файла поездок из манифеста. Аргумент — папка выпуска.
ride_sum() { python3 -I -c 'import json,sys; print([f["sha256"] for f in json.load(open(sys.argv[1]))["files"] if f["table"]=="ride"][0])' "$1/manifest.json"; }

step=target/shag.sh

section "Тесты: 139, все зелёные; из них 9 — о выпуске"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ n += $1 } END { print n }')
expect_same "$total" 139 "тестов 139"
for pair in ReleaseTest:4 PartsTest:3 ManifestTest:2; do
    expect_contains "$(cat "target/surefire-reports/example.velo.release.${pair%:*}.txt" 2>/dev/null)" "Tests run: ${pair#*:}, Failures: 0, Errors: 0" "${pair%:*}"
done

section "Попробуй у себя: выпуск small"
step_from_article "mvn verify" "$step"; expect_ok $? "команды из статьи"
sed -i '/^mvn verify$/d' "$step"                              # она уже прошла
out=$(bash -e "$step" 2>&1); expect_ok $? "сборка"
expect_block "$out" "velo-data-v1: inputs checked 1" "вывод — как в статье"
show "$out"
out=$(check_snippets out/manifest.json 2>&1); code=$?; show "$out"

section "Склейка: сумма частей — та, что в манифесте"
step_from_article 'cat out/ride.tsv.gz.??? | sha256sum' "$step"; expect_ok $? "команды из статьи"
out=$(bash -e "$step" 2>&1); show "$out"
want=$(ride_sum out)
expect_same "$(cat out/ride.tsv.gz.??? | sum_of)" "$want" "сумма склеенного и сумма в манифесте"
SAME_ZLIB=0
if [ "$want" = cbdd76f5a98c294e8095b05889192cab54d81be227aab0cfb47e5fa5bb773dd8 ]; then
    SAME_ZLIB=1
    expect_block "$out" "$want  -" "вывод — как в статье"
    expect_ok "$code" "куски статьи — из песочницы и из манифеста"
else
    note "сжатые байты на этой машине другие: суммы в статье — не отсюда, и это в ней сказано"
fi
expect_differ "$(cat out/ride.tsv.gz.002 out/ride.tsv.gz.001 | sum_of)" "$want" "части задом наперёд — другой файл"

section "Три команды с первого экрана — на файле поездок, предел 16 КиБ вместо 1900 МиБ"
step_from_article 'cat big.tsv.gz.??? > big.tsv.gz                                    # put them back together' "$step"; expect_ok $? "команды из статьи"
rm -rf target/big && mkdir target/big && cat out/ride.tsv.gz.??? >target/big/big.tsv.gz
(cd target/big && sed -n '1s/1900M/16K/p' "../../$step" | bash -e && rm big.tsv.gz); expect_ok $? "split"
expect_same "$(cd target/big && echo big.tsv.gz.*)" "big.tsv.gz.001 big.tsv.gz.002" "части .001 и .002"
for n in 001 002; do
    if cmp -s "target/big/big.tsv.gz.$n" "out/ride.tsv.gz.$n"; then pass "часть $n — та же, что у Parts.split"; else fail "часть $n другая"; fi
done
out=$(cd target/big && sed 1d "../../$step" | bash -e); expect_contains "$out" "$want  big.tsv.gz" "собрали обратно, сумма та же"

section "Гибибайты и гигабайты"
expect_same "$((2 * 1024 * 1024 * 1024)) $((1900 * 1024 * 1024))" "2147483648 1992294400" "2 ГиБ и 1900 МиБ"
if [ $((1900 * 1024 * 1024)) -lt 2000000000 ]; then pass "1900 МиБ меньше 2 ГБ"; else fail "1900 МиБ не меньше 2 ГБ"; fi

section "Одна часть без другой"
step_from_article 'gzip -dc < out/ride.tsv.gz.001 | tail -n 2' "$step"
out=$(bash "$step" 2>&1); show "$out"
expect_contains "$out" "gzip: stdin: unexpected end of file" "первая часть обрывается"
if [ "$SAME_ZLIB" = 1 ]; then expect_block "$out" "gzip: stdin: unexpected end of file" "вывод — как в статье"; fi
step_from_article 'gzip -dc < out/ride.tsv.gz.002' "$step"
out=$(bash "$step" 2>&1); expect_failed $? "вторая часть"
expect_block "$out" "gzip: stdin: not in gzip format" "вывод — как в статье"
expect_same "$(cat out/ride.tsv.gz.??? | gzip -dc | wc -l | tr -d ' ')" 1210 "на лету — 1209 поездок и заголовок"
first=$(grep -m1 -abo $'\x1a' out/ride.tsv.gz.001 | cut -d: -f1 | head -1)
if [ -n "$first" ]; then pass "байт 26 в первой части есть, место $first"; else fail "байта 26 в первой части нет"; fi

section "Другой предел: в манифесте меняется одна строка"
v=$(make_variant limit-8k); cp -r out "$v/"
sed -i 's/DEFAULT_LIMIT = 16 \* 1024/DEFAULT_LIMIT = 8 * 1024/' "$v/$RELEASE/Parts.java"
expect_contains "$(cat "$v/$RELEASE/Parts.java")" "DEFAULT_LIMIT = 8 * 1024" "правка легла"
step_from_article 'diff out/manifest.json out-8k/manifest.json' "$step"
out=$(cd "$v" && bash "$OLDPWD/$step" 2>&1); expect_block "$out" "41c41" "вывод — как в статье"
expect_same "$(cat "$v"/out-8k/ride.tsv.gz.??? | sum_of)" "$want" "склеенный файл — тот же"

section "Имена без нулей: двенадцать частей по алфавиту; на medium склеится другой файл"
rm -rf target/imena && mkdir target/imena && (cd target/imena && touch ride.tsv.gz.{1..12})
out=$(cd target/imena && echo ride.tsv.gz.*)
expect_contains "$out" "ride.tsv.gz.1 ride.tsv.gz.10 ride.tsv.gz.11 ride.tsv.gz.12 ride.tsv.gz.2 ride.tsv.gz.3" "порядок — как в статье"
expect_contains "$(cat "$ARTICLE")" "ride.tsv.gz.1 ride.tsv.gz.10 ride.tsv.gz.11 ride.tsv.gz.12 ride.tsv.gz.2 ride.tsv.gz.3 …" "и в тексте — он"
"${VELO[@]}" out-medium medium >/dev/null 2>&1; expect_ok $? "medium"
rm -f target/imena/*; n=0; for f in out-medium/ride.tsv.gz.???; do n=$((n + 1)); cp "$f" "target/imena/ride.tsv.gz.$n"; done
expect_same "$(cat out-medium/ride.tsv.gz.??? | sum_of)" "$(ride_sum out-medium)" "с нулями, частей $n: сумма сошлась"
expect_differ "$(cat target/imena/ride.tsv.gz.* | sum_of)" "$(ride_sum out-medium)" "без нулей: сумма другая"

section "full: частей больше ста; маска .0* берёт 99, маска .??? — все"
"${VELO[@]}" out-full full >/dev/null 2>&1; expect_ok $? "full"
all=(out-full/ride.tsv.gz.???); zero=(out-full/ride.tsv.gz.0*)
bytes=$(python3 -I -c 'import json,sys; print([f["bytes"] for f in json.load(open(sys.argv[1]))["files"] if f["table"]=="ride"][0])' out-full/manifest.json)
expect_same "${#all[@]} ${#zero[@]}" "$(((bytes + 16383) / 16384)) 99" "частей всего — по размеру файла, и с нуля"
if [ "${#all[@]}" -gt 100 ]; then pass "частей больше ста: ${#all[@]}"; else fail "частей ${#all[@]}, а в статье — больше ста"; fi
expect_same "$(cat out-full/ride.tsv.gz.??? | sum_of)" "$(ride_sum out-full)" ".??? — сумма сошлась"
expect_differ "$(cat out-full/ride.tsv.gz.0* | sum_of)" "$(ride_sum out-full)" ".0* — сумма другая"
rm -rf out-full

section "Египетская локаль: %03d — другие цифры"
printf 'void main() { System.out.println(String.format(java.util.Locale.forLanguageTag("ar-EG"), "%%03d", 1)); }\n' >target/Cifry.java
expect_contains "$(java target/Cifry.java 2>/dev/null)" "٠٠١" "три цифры — как в статье"

section "Манифест — последним: без SOURCE.md папка похожа на готовую, но манифеста нет"
step_from_article 'mv release/SOURCE.md SOURCE.bak' "$step"; expect_ok $? "команды из статьи"
out=$(LC_ALL=C bash "$step" 2>&1); expect_block "$out" "Exception in thread \"main\" java.nio.file.NoSuchFileException: release/SOURCE.md" "вывод — как в статье"
expect_not_contains "$(ls out-broken)" "manifest.json" "манифеста нет"
expect_file release/SOURCE.md

section "Папка не пуста — отказ; лишняя часть портит сумму, а gzip только предупреждает"
out=$("${VELO[@]}" out small 2>&1); expect_code $? 1 "вторая сборка в out"
expect_block "$out" "Exception in thread \"main\" java.lang.IllegalStateException: folder not empty: out" "вывод — как в статье"
cp out-medium/ride.tsv.gz.003 out/
expect_differ "$(cat out/ride.tsv.gz.??? | sum_of)" "$want" "с лишней частью сумма другая"
out=$(cat out/ride.tsv.gz.??? | gzip -dc 2>&1 >target/lishnyaya.tsv); show "$out"
expect_contains "$out" "trailing garbage ignored" "gzip предупредил"
expect_same "$(wc -l <target/lishnyaya.tsv | tr -d ' ')" 1210 "а строки вернул все"
rm out/ride.tsv.gz.003

section "Дата сборки в манифесте — twoBuildsGiveTheSameRelease краснеет; кавычка без черты — quotesWhatJsonNeeds"
v=$(make_variant with-date)
sed -i 's|"\\"seed\\": " + seed,|"\\"seed\\": " + seed, "\\"built\\": " + System.nanoTime(),|' "$v/$RELEASE/Manifest.java"
sed -i "s/if (c == '\"' || c == '\\\\\\\\') sb/if (c == '\\\\\\\\') sb/" "$v/$RELEASE/Manifest.java"
expect_contains "$(cat "$v/$RELEASE/Manifest.java")" 'System.nanoTime()' "дата вписана"
expect_not_contains "$(cat "$v/$RELEASE/Manifest.java")" "if (c == '\"' ||" "кавычку больше не прячут"
out=$(cd "$v" && mvn -B -ntp test -Dtest='ReleaseTest,ManifestTest' 2>&1); expect_failed $? "mvn test"
expect_contains "$out" "ReleaseTest.twoBuildsGiveTheSameRelease" "покраснел twoBuildsGiveTheSameRelease"
expect_contains "$out" "ManifestTest.quotesWhatJsonNeeds" "покраснел quotesWhatJsonNeeds"

section "О заложенном в текстах выпуска — ни слова; раздел «Осторожно» — как в статье"
expect_not_contains "$(cat out/manifest.json out/SOURCE.md out/LICENSE)" "before start" "видов ошибок нет"
caution=$(sed -n '/^## Careful$/,/^## Attribution/p' release/SOURCE.md | sed '1,2d;/^$/,$d')
if [ -n "$caution" ] && [[ $(cat "$ARTICLE") == *"$caution"* ]]; then pass "текст раздела один"; else fail "текст раздела в статье другой"; fi

section "gh: флаги из статьи есть в справке"
if command -v gh >/dev/null; then
    help=$(gh release create --help 2>&1)
    for flag in --draft --verify-tag --title --notes-file; do expect_contains "$help" "$flag" "gh release create $flag"; done
else
    note "gh не установлен — флаги не сверены"
fi
rm -rf out out-medium out-broken
