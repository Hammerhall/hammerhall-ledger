# Английская редакция статьи 2 серии «Фабрика данных» (en/data/02-source-snapshot.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 2) уже прошла. Здесь: снимок, созданный командой из статьи, — тот же файл;
# суммы, вывод и куски кода в тексте — от прогона; curl с -f и без него — на сервере этой машины; git с
# core.autocrlf — на маленьком репозитории; поломки из статьи краснеют так, как показано. Портал Ольховска выдуман:
# скачивать с него нечего.

ARTICLE=${ROOT:-}/en/data/02-source-snapshot.md
[ -f "$ARTICLE" ] || ARTICLE=${LF:-}/en/data/02-source-snapshot.md        # статья ещё не в Ledger
CODE=src/main/java/example/velo
SOURCE=src/main/resources/source
OLD=stations-2026-12-01.tsv
NEW=stations-2026-12-08.tsv

# Куски ```java, ```sql и ```properties до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле. Файлы, которые читатель сохраняет сам (имя.java), и блоки
# «// фрагмент:» — не в счёт.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
paths = [p for mask in ("src/**/*.java", "src/**/*.snapshot", "schema/*.sql") for p in pathlib.Path(".").glob(mask)]
files = {str(p): set(flat(p.read_text(encoding="utf-8"))) for p in paths}
bad = seen = 0
for fence in body.split("```")[1::2]:                  # текст между парами ``` — блоки
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "sql", "properties") or re.match(r"\s*// (fragment:|\w+\.java)", block):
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

# Блок вывода из статьи (первый, что начинается с этой строки) — весь в выводе прогона, по порядку.
# «…» в статье — пропуск, а длинную строку статья может разбить: пробелы и переводы строк равны.
# Аргументы: вывод, первая строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and f.splitlines()[1].strip() == sys.argv[2]]
if not blocks:
    sys.exit("в статье нет такого блока")
real, at = " ".join(os.environ["OUT"].split()), 0
for piece in blocks[0].split("…"):
    piece = " ".join(piece.split())
    at = real.find(piece, at)
    if at < 0:
        sys.exit(f"нет в выводе: {piece}")
    at += len(piece)
PY
    then pass "$3"; else fail "$3"; fi
}

# Блок с кодом из статьи, у которого эта строка — первая, на стандартный вывод. Аргументы: язык, первая строка.
from_article() {
    python3 - "$ARTICLE" "$1" "$2" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2]
         if f.startswith(sys.argv[2] + "\n") and f.splitlines()[1] == sys.argv[3]]
if len(found) != 1:
    sys.exit(f"блоков с такой первой строкой: {len(found)}")
sys.stdout.reconfigure(encoding="utf-8")
print(found[0], end="")
PY
}

# Замена в файле, ровно одна: иначе поломка не легла. Аргументы: файл, что, на что.
swap() {
    if ! python3 - "$@" <<'PY'
import pathlib, sys
path, old, new = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if text.count(old) != 1:
    sys.exit(f"{path}: «{old}» встречается {text.count(old)} раз")
path.write_text(text.replace(old, new), encoding="utf-8", newline="\n")
PY
    then fail "поломка не легла: $1"; fi
}

# Собрать вариант; вывод — в переменной out, код — в code.
verify_variant() { out=$(cd "$1" && mvn -B -ntp verify 2>&1); code=$?; }

section "Код в тексте — из «Примера целиком»; кусок «сначала» компилируется"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
first="// fragment: the stations change, and you don't know about it"
{ echo 'import java.nio.charset.StandardCharsets;'; echo 'void main() throws Exception {'
  from_article java "$first" | sed 's/^ *…$//'; echo '}'; } >target/Url.java
javac -d target/url target/Url.java >/dev/null 2>&1; expect_ok $? "javac"

section "Тесты: 35, все зелёные"
total=$(cat target/surefire-reports/*.txt | sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' | paste -sd+ | bc)
if [ "$total" = 35 ]; then pass "тестов 35"; else fail "тестов $total, ждали 35"; fi

section "Снимок из команды в статье — байт в байт тот же; начало файла в тексте — из него"
v=$(make_variant heredoc); rm -r "${v:?}/$SOURCE"
from_article bash "mkdir -p $SOURCE" >"$v/snimok.sh"
(cd "$v" && bash -e snimok.sh); expect_ok $? "команда из статьи"
if cmp -s "$SOURCE/$OLD" "$v/$SOURCE/$OLD"; then pass "файлы совпали"; else fail "файлы разошлись"; fi
expect_block "$(cat "$SOURCE/$OLD")" "$(head -1 "$SOURCE/$OLD")" "начало файла"

section "Суммы: файл, копия с одной другой цифрой"
expect_block "$(cd "$SOURCE" && sha256sum "$OLD")" "$(cd "$SOURCE" && sha256sum "$OLD")" "sha256sum"
step=$(from_article bash "sed '2s/30\$/31/' $OLD | sha256sum -")
out=$(cd "$SOURCE" && bash -c "$step"); expect_block "$out" "$out" "сумма копии с 31"
expect_contains "$(cat "$SOURCE/stations.snapshot")" "sha256=$(sha256sum <"$SOURCE/$OLD" | cut -d' ' -f1)" "сумма — та, что в описании"

section "curl: без -f страница с ошибкой попадает в файл, с -f — команда падает"
mkdir -p target/site
python3 -u -m http.server 0 --bind 127.0.0.1 --directory target/site >target/http.log 2>&1 &
server=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q port target/http.log && break; sleep 0.5; done
url="http://127.0.0.1:$(sed -n 's/.*port \([0-9]*\).*/\1/p' target/http.log | head -1)/bike-stations"
curl -sS --noproxy '*' -o target/bez-f.tsv "$url"; expect_ok $? "curl без -f"
expect_contains "$(cat target/bez-f.tsv)" "<html" "в файле — HTML"
out=$(curl -fsS --noproxy '*' -o target/s-f.tsv "$url" 2>&1); expect_failed $? "curl -f"
expect_block "$out" "curl: (22) The requested URL returned error: 404" "вывод — как в статье"
kill "$server"

section "CountDocks.java из статьи: 16 станций, 294 места"
from_article java "// CountDocks.java" >CountDocks.java; expect_ok $? "CountDocks.java взят из статьи"
out=$(java "${UTF8[@]}" -cp target/classes CountDocks.java 2>&1); expect_ok $? "запуск"
expect_block "$out" "stations 16, docks 294" "вывод — как в статье"; show "$out"

section "Поломка: load(InputStream) портит букву é"
v=$(make_variant latin1)
swap "$v/$CODE/snapshot/Snapshot.java" "new InputStreamReader(open(resource), StandardCharsets.UTF_8)" "open(resource)"
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   SnapshotTest.descriptionSaysWhatWhenAndFromWhere:19" "вывод — как в статье"

section "Поломка: в снимке 30 → 31"
v=$(make_variant digit); sed -i '2s/30$/31/' "$v/$SOURCE/$OLD"
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:21 » SnapshotMismatch" "вывод — как в статье"
expect_contains "$out" "Tests run: 35, Failures: 0, Errors: 3" "упали три"

section "git: core.autocrlf меняет сумму, .gitattributes — нет"
lab=$PWD/target/git; rm -rf "$lab"; mkdir -p "$lab/repo/$SOURCE"; cp "$SOURCE"/* "$lab/repo/$SOURCE/"
(
    cd "$lab/repo" && git init -q -b main && git config user.name x && git config user.email x@example.invalid
    git config commit.gpgsign false; git add . && git commit -q -m "Snapshot"
    git -c core.autocrlf=true clone -q . ../bez
    from_article "" "$SOURCE/* -text" >.gitattributes && git add . && git commit -q -m "Leave the line endings alone"
    git -c core.autocrlf=true clone -q . ../s
) 2>/dev/null
want=$(sha256sum <"$SOURCE/$OLD" | cut -d' ' -f1)
out=$(echo "$want  $OLD"; cd "$lab/bez/$SOURCE" && sha256sum "$OLD")
expect_contains "$(cat "$ARTICLE")" "$out" "обе суммы стоят в статье рядом"
expect_contains "$(cd "$lab/s/$SOURCE" && sha256sum "$OLD")" "$want" "с .gitattributes сумма прежняя"
expect_contains "$(cat .gitattributes)" "$(from_article "" "$SOURCE/* -text")" "та же строка — в .gitattributes примера"

section "Новый снимок: новый файл, три строки описания; три теста просят новых чисел"
v=$(make_variant new); sed '2s/30$/31/' "$SOURCE/$OLD" >"$v/$SOURCE/$NEW"
sum=$(sha256sum <"$v/$SOURCE/$NEW" | cut -d' ' -f1)
sed -i "s/^date=.*/date=2026-12-08/; s/^file=.*/file=$NEW/; s/^sha256=.*/sha256=$sum/" "$v/$SOURCE/stations.snapshot"
changed=$(diff "$SOURCE/stations.snapshot" "$v/$SOURCE/stations.snapshot" | grep -c '^>')
if [ "$changed" -eq 3 ]; then pass "в описании — три строки"; else fail "в описании строк: $changed"; fi
verify_variant "$v"; expect_failed "$code" "mvn verify"
expect_block "$out" "[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:25" "вывод — как в статье"
expect_contains "$out" "Tests run: 35, Failures: 3, Errors: 0" "упали три"
out=$(java "${UTF8[@]}" -cp "$v/target/classes" CountDocks.java 2>&1)
expect_contains "$out" "stations 16, docks 295" "по новому снимку — 295"
rm -f CountDocks.java
