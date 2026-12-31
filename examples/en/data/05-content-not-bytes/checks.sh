# Английская редакция статьи 5 серии «Фабрика данных» (en/data/05-content-not-bytes.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo уже прошла. Здесь: команды берутся из текста статьи и запускаются. Два сжатия одной
# таблицы — разные файлы, одно содержимое; в заголовке разошёлся один байт; обрывок файла; \r\n вместо \n; порядок
# строк и порядок Set.of. Суммы сжатых файлов зависят от gzip и zlib машины: разошлись со статьёй — заметка.
# Случай с базой поясов (на девять строк больше) здесь не повторить: он — из описания коммита hammerhall-data.

ARTICLE=${LF:-${ROOT:-}}/en/data/05-content-not-bytes.md     # LF — проверка одной статьи, ROOT — вся сборка Ledger
CODE=src/main/java/example/velo
PROGRAMS=$PWD/target

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. Свои программы и цитаты (`// фрагмент:`, `// hammerhall-data:`) не в счёт.
check_snippets() {
    python3 - "$ARTICLE" "$@" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+// .*$", "", line).strip() for line in text.splitlines()]
body = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
files = [set(flat(p.read_text(encoding="utf-8"))) for p in pathlib.Path("src/main/java").rglob("*.java")]
skip = re.compile(r"// (?:fragment:|hammerhall-data:|" + "|".join(map(re.escape, sys.argv[2:])) + ")")
bad = seen = 0
for fence in body.split("```")[1::2]:
    lang, block = fence.split("\n", 1)
    if lang != "java" or skip.match(block):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known for line in lines) for known in files):
        bad += 1
        print("кусок не из песочницы:", lines[0])
print(f"кусков: {seen}, чужих: {bad}")
sys.exit(1 if bad or not seen else 0)
PY
}

# Блок вывода из статьи (первый, что начинается с этой строки) — весь в выводе прогона, по порядку; «…» — пропуск.
# Аргументы: вывод, первая строка блока, пояснение, какой по счёту такой блок (по умолчанию первый).
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" "${4:-1}" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:].splitlines() for f in text.split("```")[1::2] if f.startswith("\n")]
blocks = [b for b in blocks if b and b[0].strip() == sys.argv[2].strip()]
if len(blocks) < int(sys.argv[3]):
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[int(sys.argv[3]) - 1]:
    if line.strip() != "…" and line.rstrip() not in real:
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; show "$1"; fi
}

# Программа из статьи — в файл target/<имя>: рядом с pom.xml её кладёт читатель, а здесь это лишний файл.
program_from_article() {
    python3 - "$ARTICLE" "$1" >"$PROGRAMS/$1" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith(f"java\n// {sys.argv[2]} — ")]
if len(found) != 1:
    sys.exit(f"программ {sys.argv[2]} в статье: {len(found)}")
print(found[0], end="")
PY
}

# Блок ```bash из статьи, который начинается с этой строки, — запустить как есть, из корня песочницы.
run_from_article() {
    local step
    step=$(python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2] if f.startswith("bash\n" + sys.argv[2] + "\n")]
if not found:
    sys.exit(f"нет блока «{sys.argv[2]}»")
print(found[-1], end="")
PY
    ) || return 99
    (cd "${2:-.}" && bash -c "$step" 2>&1)
}

content() { gunzip -c "$1" | sha256sum | cut -d ' ' -f 1; }
file_sum() { sha256sum "$1" | cut -d ' ' -f 1; }

# Сумма сжатого файла зависит от версии gzip и zlib: разошлась со статьёй — это заметка, а не ошибка.
note_sum() { if grep -qF "$1" "$ARTICLE"; then pass "$2 — как в статье"; else note "$2: здесь ${1:0:8}…, в статье другая"; fi; }

SNAPSHOT=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets TwoSums.java Zones.java 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 64, из них 6 новых"
expect_contains "$(cat target/surefire-reports/example.velo.io.TsvGzWriterTest.txt 2>/dev/null)" "Tests run: 6, Failures: 0, Errors: 0" "TsvGzWriterTest"

section "Часть 1: сжали дважды — файлы разные, содержимое одно"
out=$(run_from_article "mkdir -p target"); expect_ok $? "команды статьи"; show "$out"
first=target/first.tsv.gz second=target/second.tsv.gz
if [ "$(file_sum $first)" != "$(file_sum $second)" ]; then pass "суммы файлов разные"; else fail "суммы файлов равны"; fi
note_sum "$(file_sum $first)" "сумма first"; note_sum "$(file_sum $second)" "сумма second"
out=$(run_from_article "gunzip -c first.tsv.gz | sha256sum" target); expect_block "$out" "$SNAPSHOT  -" "содержимое — как в статье"

section "Часть 1: заголовок — различается один байт, время"
out=$(run_from_article "od -An -tx1 -N 10 first.tsv.gz" target); expect_block "$out" "1f 8b 08 08 90 8c 0e 6b 00 03" "вывод — как в статье"
if [ "$(cmp -l $first $second | wc -l)" -eq 1 ]; then pass "во всём файле разошёлся один байт"; else fail "разошёлся не один байт"; fi
if [ $((0xcc - 0x90)) -eq 60 ]; then pass "cc − 90 = 60 секунд"; fi

section "Часть 1: флаг -n и таблица — три способа, содержимое одно"
gzip -nc target/station.tsv >target/n1.gz; TZ=UTC touch -t 202612010905 target/station.tsv; gzip -nc target/station.tsv >target/n2.gz
if cmp -s target/n1.gz target/n2.gz; then pass "с -n файлы одинаковые"; else fail "с -n файлы разные"; fi
gzip -1 -nc target/station.tsv >target/fast.gz
program_from_article TwoSums.java; expect_ok $? "TwoSums.java взят из статьи"
out=$(java "${UTF8[@]}" -cp target/classes "$PROGRAMS/TwoSums.java" target/out 2>&1); expect_ok $? "TwoSums.java"; show "$out"
java_file=target/out/station.tsv.gz
for f in target/n1.gz target/fast.gz $java_file; do
    if [ "$(content "$f")" = "$SNAPSHOT" ]; then pass "$f: содержимое то же"; else fail "$f: содержимое другое"; fi
    s=$(file_sum "$f"); size=$(wc -c <"$f")
    if grep -qF "| $size | \`${s:0:8}…\` |" "$ARTICLE"; then pass "$f: строка таблицы — как в статье"; else note "$f: здесь $size байтов и ${s:0:8}…"; fi
done
if [ "$(for f in target/n1.gz target/fast.gz $java_file; do file_sum "$f"; done | sort -u | wc -l)" -eq 3 ]; then pass "суммы файлов — три разные"; else fail "суммы файлов совпали"; fi

section "Часть 2: TwoSums печатает обе суммы; содержимое — сумма снимка"
expect_contains "$out" "rows 16, " "16 строк"
expect_contains "$out" "content  $SNAPSHOT" "содержимое — как в статье"
expect_contains "$out" "file     $(file_sum $java_file)" "сумма файла — та же, что у sha256sum"
expect_contains "$(cat src/main/resources/source/stations.snapshot)" "sha256=$SNAPSHOT" "она же — в описании снимка"

section "Часть 2: оборванный файл"
out=$(run_from_article "head -c 300 target/first.tsv.gz > target/broken.tsv.gz"); expect_ok $? "цепочка с обрывком: ошибку код выхода не показал"
expect_contains "$out" "unexpected end of file" "gunzip пожаловался"
if [ "$(file_sum target/broken.tsv.gz)" != "$(file_sum $first)" ]; then pass "сумма файла другая"; else fail "сумма файла та же"; fi
if [ "$(tail -n 1 <<<"$out")" != "$SNAPSHOT  -" ]; then pass "сумма обрывка посчитана и не та"; else fail "сумма обрывка равна целой"; fi
if [ "$(wc -c <$first)" -eq 408 ]; then expect_contains "$(cat "$ARTICLE")" "$(tail -n 1 <<<"$out")" "сумма обрывка — как в статье"; else note "first.tsv.gz здесь не 408 байтов"; fi

section "Часть 2: порядок строк — тоже содержимое"
{ head -n 1 target/station.tsv; tail -n +2 target/station.tsv | sort -r; } | gzip -nc >target/other-order.gz
if [ "$(content target/other-order.gz)" != "$SNAPSHOT" ]; then pass "строки в другом порядке — сумма другая"; else fail "сумма не заметила порядка"; fi

section "Часть 2: \\r\\n вместо \\n — краснеют два теста, лишних байтов 17"
v=$(make_variant crlf)
sed -i 's/table.header() + "\\n"/table.header() + "\\r\\n"/; s/table.line(row) + "\\n"/table.line(row) + "\\r\\n"/' "$v/$CODE/io/TsvGzWriter.java"
if [ "$(grep -c '+ "\\r\\n");' "$v/$CODE/io/TsvGzWriter.java")" -eq 2 ]; then pass "правка легла в обе строки"; else fail "правка не легла"; fi
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR]   TsvGzWriterTest.contentSumIsTheSnapshotSum:49" "вывод — как в статье"
(cd "$v" && java -cp target/classes "$PROGRAMS/TwoSums.java" target/out >/dev/null 2>&1)
extra=$(($(gunzip -c "$v/target/out/station.tsv.gz" | wc -c) - $(wc -c <target/station.tsv)))
if [ "$extra" -eq 17 ]; then pass "лишних байтов 17"; else fail "лишних байтов $extra"; fi

section "Часть 3: база поясов своей Java; порядок Set.of меняется от запуска к запуску"
program_from_article Zones.java; expect_ok $? "Zones.java взят из статьи"
out=$(java "$PROGRAMS/Zones.java" 2>&1); expect_ok $? "Zones.java"; show "$out"
expect_regex "$out" '^20[0-9][0-9][a-z]+$' "номер базы"
echo 'void main() { IO.println(Set.of("station", "bike", "rider", "ride")); }' >"$PROGRAMS/Order.java"
for _ in $(seq 20); do java "$PROGRAMS/Order.java"; done >target/order.txt 2>&1
if [ "$(sort -u target/order.txt | wc -l)" -gt 1 ]; then pass "порядков за 20 запусков: $(sort -u target/order.txt | wc -l)"; else fail "порядок все 20 раз один"; fi
