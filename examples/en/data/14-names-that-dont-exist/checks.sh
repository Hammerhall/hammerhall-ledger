# Английская редакция статьи 14 серии «Фабрика данных» (en/data/14-names-that-dont-exist.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 14) уже прошла. Здесь — дорога читателя: набор статьи 13 без имён, три файла
# с именами, красные ожидания и freeze; поиск по сжатой папке; Pedalnik в SOURCE.md; случайные коды; проверка, которая
# забыла разжать; догадка по отпечатку. Команды берутся из текста статьи, вывод в тексте сверяется с прогоном.
# Что фамилии не встречаются в жизни, прогон не докажет: это прочитано глазами. Как проверяет имена hammerhall-data —
# по её README и DatasetContract, здесь не запускается.

ARTICLE=${LF:-${ROOT:-}}/en/data/14-names-that-dont-exist.md     # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo
VELO=(java -cp target/classes example.velo.Main)
export JAVA_TOOL_OPTIONS="${UTF8[*]}"                         # команды из статьи зовут java без настроек
step=target/shag.sh
rm -rf ./out

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа) есть
# в одном и том же файле. Блоки «// фрагмент:» и RandomCodes.java проверяются ниже по одному.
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
    if lang != "java" or block.startswith(("// fragment:", "// RandomCodes.java")):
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
# Собрать классы варианта без Maven: быстрее, а тестов здесь не нужно. Аргумент — папка.
classes() {
    mkdir -p "$1/target/classes" && cp -r "$1/src/main/resources/." "$1/target/classes/" \
        && (cd "$1" && find src/main/java -name '*.java' -print0 \
            | xargs -0 "${JAVA_HOME:+$JAVA_HOME/bin/}javac" -encoding UTF-8 -d target/classes) 2>/dev/null
}

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 156, все зелёные"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ s += $1 } END { print s }')
expect_same "$total" 156 "тестов"; in_article "with 156 tests in it" "число в тексте"

section "Статья 13: вместо имён — Rider 1"
old=$(make_variant after-13)                                  # песочница без имён и без их проверки
rm "${old:?}/${MAIN:?}/check/PublicNames.java"
rm "${old:?}/src/test/java/example/velo/check/PublicNamesTest.java"
rm "${old:?}/src/test/java/example/velo/names/NameGenTest.java"
edit "$old/$MAIN/Main.java" $'import example.velo.check.PublicNames;\n' ""
edit "$old/$MAIN/Main.java" 'PublicNames::orThrow' '(folder, text) -> { }'
if ! python3 - "$old/src/test/java/example/velo/release/ReleaseTest.java" <<'PY'
import pathlib, sys                                    # последний тест файла — о проверке, которой ещё нет
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
at = text.index("\n    /** The last check refused")
path.write_text(text[:at] + "}\n", encoding="utf-8")
PY
then fail "тест шага 14 не убран"; fi
edit "$old/$MAIN/Main.java" $'        System.out.println("no internal names");\n' ""
edit "$old/$MAIN/gen/Riders.java" 'names.name(id)' '"Rider " + id'
classes "$old"; expect_ok $? "вариант собран"
for p in small medium full; do                                # ожидания статьи 13 — от того же генератора
    (cd "$old" && rm -rf ./out && "${VELO[@]}" out $p freeze) >/dev/null 2>&1 || fail "freeze $p"
done
expect_contains "$(cat "$old/expected/velo-data-v1-small.tsv")" \
    $'rider\t69\t1c64dd1178bf692c4f8536f6e304cde5ae86ac97f41910b46094fee4b3054cf5' "ожидания — те же, что в статье 13"
step_from_article bash "gzip -dc out/rider.tsv.gz | head -4" "$old/$step"
out=$(cd "$old" && bash "$step" 2>/dev/null); expect_ok $? "команды"
expect_block "$out" $'1\tRider 1\t2025-10-01' "вывод — как в статье"

section "Часть 1: имена появились, ExpectedTest покраснел"
cp "$MAIN/gen/Riders.java" "$old/$MAIN/gen/Riders.java"       # три файла статьи: NameGen и VeloData уже на месте
log=$(cd "$old" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$log" $'  rider\t69\t1c64dd1178bf692c4f8536f6e304cde5ae86ac97f41910b46094fee4b3054cf5' "вывод — как в статье"
expect_contains "$log" "Tests run: 142, Failures: 1, Errors: 0" "упал один тест из 142"
step_from_article bash "gzip -dc out/rider.tsv.gz | head -6" "$old/$step"
out=$(cd "$old" && sed '/^mvn /d' "$step" | bash 2>/dev/null); expect_ok $? "команды"
expect_block "$out" $'5\tAnna Huboflight\t2025-10-01' "вывод — как в статье"

section "freeze: в каждом файле ожиданий сменилась одна строка, rider"
cp -r "$old/expected" "$old/target/expected-13"
step_from_article bash 'for profile in small medium full; do' "$old/$step"
(cd "$old" && bash "$step" >/dev/null 2>&1); expect_ok $? "команды"
for p in small medium full; do
    f=velo-data-v1-$p.tsv
    expect_same "$(diff "$old/target/expected-13/$f" "$old/expected/$f" | grep '^>' | cut -f1)" "> rider" "$p: только rider"
    if cmp -s "$old/expected/$f" "expected/$f"; then pass "$p: как в примере"; else fail "$p: ожидания не те"; fi
done

section "Имена и тёзки: таблица, 936 сочетаний, 72 фамилии"
mkdir -p target/opyt && cat >target/opyt/Tyozki.java <<'JAVA'
import example.velo.names.NameGen;
import example.velo.random.Streams;

void main() {
    NameGen names = new NameGen(new Streams(42));
    for (int n : new int[]{69, 688, 6875}) {
        Map<String, Integer> by = new TreeMap<>();
        for (long id = 1; id <= n; id++) by.merge(names.name(id), 1, Integer::sum);
        long twins = by.values().stream().filter(k -> k > 1).mapToInt(k -> k).sum();
        IO.println(n + " | " + by.size() + " | " + twins);
    }
}
JAVA
out=$(java -cp target/classes target/opyt/Tyozki.java 2>/dev/null); show "$out"
while IFS= read -r row; do in_article "| $row |" "строка таблицы: $row"; done <<<"$out"
expect_same "$(wc -l <<<"$out")" 3 "строк таблицы"
expect_same "$(python3 -c 'print(13*12*6, 12*6, 69*68//2, round(69*68/2/936, 1))')" "936 72 2346 2.5" "счёт в тексте"

section "grep по папке выпуска молчит, а фамилия в таблице есть"
step_from_article bash 'grep -r Spokoplay out; echo $?' "$step"
out=$(bash "$step" 2>/dev/null); expect_ok $? "команды"
expect_same "$(tail -n 2 <<<"$out")" $'1\n2' "код grep — 1, строк в таблице — 2"

section "Разных слов в full — 137 на 118 727 строк"
rm -rf ./out && "${VELO[@]}" out full >/dev/null 2>&1; expect_ok $? "full собран"
out=$(python3 - <<'PY'
import glob, gzip, re
words, rows = set(), 0
for t in ("station", "bike", "rider", "ride"):
    parts = sorted(glob.glob(f"out/{t}.tsv.gz*"))
    text = gzip.decompress(b"".join(open(p, "rb").read() for p in parts)).decode("utf-8")
    lines = text.splitlines(); rows += len(lines)
    words.update(re.findall(r"[^\W\d_]+", text))
print(rows, len(words))
PY
)
expect_same "$out" "118727 137" "строк с заголовками и слов"
in_article "118,727 lines" "строк — в тексте"; in_article "only 137 different words" "слов — в тексте"

section "Отпечаток: printf — тот, echo — другой"
step_from_article bash 'printf velo | sha256sum | cut -c1-16' "$step"
expect_same "$(bash "$step")" cd1e45e8b94d27b2 "printf"; in_article cd1e45e8b94d27b2 "он же в тексте"
expect_same "$(echo velo | sha256sum | cut -c1-16)" 0ef5ac59b62d797b "echo"; in_article 0ef5ac59b62d797b "он же в тексте"

section "Pedalnik в SOURCE.md: сборка встала, слова в выводе нет, манифеста тоже"
v=$(make_variant pedalnik); mkdir -p "$v/target" && cp -r target/classes "$v/target/"
step_from_article bash 'echo "Built by Pedalnik." >> release/SOURCE.md' "$v/$step"
out=$(cd "$v" && bash "$step" 2>&1); expect_code $? 1 "сборка"
expect_block "$out" 'Exception in thread "main" java.lang.IllegalStateException: internal names in the release, by file: {SOURCE.md=1}' \
    "вывод — как в статье"
if grep -qi pedalnik <<<"$out"; then fail "имя попало в вывод"; else pass "имени в выводе нет"; fi
expect_file "$v/out/SOURCE.md"
if [ -e "$v/out/manifest.json" ]; then fail "манифест записан у негодного выпуска"; else pass "манифеста нет"; fi
step_from_article bash 'rm -rf out && cp target/SOURCE.md release/SOURCE.md' "$v/$step"
(cd "$v" && bash "$step"); expect_ok $? "вернуть"
if cmp -s "$v/release/SOURCE.md" release/SOURCE.md; then pass "описание прежнее"; else fail "описание не вернулось"; fi

section "Манифест раньше проверки: краснеет refusedReleaseHasNoManifest"
v=$(make_variant manifest-first)
first="        last.orThrow(dir, m.toJson()); // if it refuses, there is no manifest: the release is unfinished"
second="        m.write(dir);"
edit "$v/$MAIN/release/Release.java" "$first"$'\n'"$second" "$second"$'\n'"$first"
log=$(cd "$v" && mvn -B -ntp test -Dtest=ReleaseTest 2>&1); expect_failed $? "ReleaseTest"
expect_contains "$log" "ReleaseTest.refusedReleaseHasNoManifest" "краснеет он"
expect_contains "$log" "Tests run: 5, Failures: 1, Errors: 0" "и только он"

section "Таблица совпадений — из теста; кусков в superzebras — 28"
t=src/test/java/example/velo/check/PublicNamesTest.java
for word in 'Zebra' 'superzebras' 'СуперZebraПро' 'Ёжик в тумане'; do
    expect_regex "$(cat $t)" "\"$word, +true\"" "$word: да"; in_article "| \`$word\` | yes |" "$word: в статье — да"
done
for word in 'zeb ra' 'ёжики' 'Ёжиков'; do
    expect_regex "$(cat $t)" "\"$word, +false\"" "$word: нет"; in_article "| \`$word\` | no |" "$word: в статье — нет"
done
expect_same "$(python3 -c 's="superzebras"; print(sum(1 for a in range(len(s)) for b in range(a+5, len(s)+1)))')" 28 "кусков от пяти букв"

section "Случайные коды: на маленьком — ноль, на ста миллионах — 22"
step_from_article java '// RandomCodes.java — how many times a random code will spell a word' target/opyt/RandomCodes.java
out=$(java -cp target/classes target/opyt/RandomCodes.java 2>/dev/null); expect_ok $? "RandomCodes.java"
expect_block "$out" "100000000 rows: 22" "вывод — как в статье"; show "$out"
expect_same "$(python3 -c 'print(26**5, round(100e6 * 2 / 26**5))')" "11881376 17" "счёт в тексте"

section "Проверка, которая забыла разжать: выпуск собирается, тест краснеет"
v=$(make_variant no-gunzip)
in_article "InputStream in = raw;  " "сломанная строка в статье"
edit "$v/$MAIN/check/PublicNames.java" 'InputStream in = name.endsWith(".gz") ? new GZIPInputStream(raw) : raw;' "InputStream in = raw;"
log=$(cd "$v" && mvn -B -ntp test -Dtest=PublicNamesTest 2>&1); expect_failed $? "PublicNamesTest"
expect_block "$log" "[ERROR]   PublicNamesTest.scanReadsGzipAndPartsButDoesNotPrintWords:59" "вывод — как в статье"
out=$(cd "$v" && rm -rf ./out && "${VELO[@]}" out small 2>/dev/null); expect_ok $? "выпуск собран"
expect_same "$(tail -n 1 <<<"$out")" "no internal names" "и проверка довольна"

section "Догадка: pedalnik — первый отпечаток в коде"
step_from_article bash 'printf pedalnik | sha256sum | cut -c1-16' "$step"
expect_same "$(bash "$step")" 1d61cc1eedad292a "отпечаток"
expect_contains "$(cat $MAIN/check/PublicNames.java)" 'LATIN = Set.of("1d61cc1eedad292a"' "он стоит в коде первым"
cat >target/opyt/Million.java <<'JAVA'
import example.velo.check.PublicNames;

void main() {
    long start = System.nanoTime();
    int sum = 0;
    for (int i = 0; i < 1_000_000; i++) sum += PublicNames.fingerprint("slovo" + i).charAt(0);
    IO.println("миллион отпечатков: " + (System.nanoTime() - start) / 1_000_000 + " мс" + (sum == 0 ? "!" : ""));
}
JAVA
note "$(java -cp target/classes target/opyt/Million.java 2>/dev/null)"   # время — у каждой машины своё
rm -rf ./out
