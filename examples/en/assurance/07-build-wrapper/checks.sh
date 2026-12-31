# Английская редакция статьи 7 серии «Assurance» (en/assurance/07-build-wrapper.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница vorota (после статьи 2, с правилом MavenWithSum) уже прошла. Здесь: куски кода и вывод
# в тексте — от прогона; настоящий mvnw 3.3.4 против «зеркала» на этой же машине (zerkalo.sh и jwebserver) — без
# суммы, с суммой, с пустой; отчёт ворот о настоящей обёртке; три поломки из «Сломай сам». Сеть не нужна.
# Здесь не проверить: загрузку настоящего Maven с Central и сверку с суммой на сайте Apache, обёртку 3.4.0 и с jar,
# суммы библиотек и -C, Gradle — это снято руками или взято из документации, см. первоисточники статьи.

ARTICLE=${ROOT:-}/en/assurance/07-build-wrapper.md
CODE=src/main/java/example/vorota
PROPS=.mvn/wrapper/maven-wrapper.properties
GATE=(java "${UTF8[@]}" -cp "target/classes:target/lib/*" example.vorota.Gate)
WRAPPER=(mvn -B -ntp -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper)
SUM=$(printf '0a%.0s' $(seq 32))                       # чужая сумма: 64 знака, но не от этого архива
PORT=8099
export MAVEN_USER_HOME="$PWD/target/m2"

# Куски ```java и ```yaml до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового
# комментария и отступа) есть в одном и том же файле.
check_snippets() {
    python3 - "$ARTICLE" <<'PY'
import pathlib, re, sys
def flat(text):
    return [re.sub(r"\s+(//|#) .*$", "", line).strip() for line in text.splitlines()]
body = re.split(r"(?m)^## The full example", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))[0]
files = {str(p): set(flat(p.read_text(encoding="utf-8")))
         for p in [*pathlib.Path("src").rglob("*.java"), *pathlib.Path(".github").rglob("*.yml")]}
bad = seen = 0
fences = body.split("```")[1::2]                       # текст между парами ``` — блоки
for fence in fences:
    lang, block = fence.split("\n", 1)
    if lang not in ("java", "yaml") or re.match(r"\s*(//|#) fragment:", block):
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
# «…» отдельной строкой — пропуск строк, «…» внутри строки — пропуск её части.
# Аргументы: вывод, первая строка блока, пояснение.
expect_block() {
    if OUT="$1" python3 - "$ARTICLE" "$2" <<'PY'
import os, pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
blocks = [f[1:] for f in text.split("```")[1::2] if f.startswith("\n") and f.splitlines()[1].strip() == sys.argv[2]]
if not blocks:
    sys.exit("в статье нет такого блока")
real = iter([line.rstrip() for line in os.environ["OUT"].splitlines()])
for line in blocks[0].splitlines():
    if line.strip() == "…":
        continue
    known = re.compile(".*".join(re.escape(part) for part in line.rstrip().split("…")))
    if not any(known.fullmatch(got) for got in real):
        sys.exit(f"нет строки: {line}")
PY
    then pass "$3"; else fail "$3"; fi
}

run_tests() { (cd "$1" && mvn -B -ntp verify 2>&1); }
mvnw_mirror() { MVNW_REPOURL=http://localhost:$PORT ./mvnw "$@" 2>&1; }

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: ControlTest — 19 образцов и проверка образцов, GateTest — 3"
expect_contains "$(cat target/surefire-reports/example.vorota.ControlTest.txt 2>/dev/null)" "Tests run: 20, Failures: 0, Errors: 0" "ControlTest"
expect_contains "$(cat target/surefire-reports/example.vorota.GateTest.txt 2>/dev/null)" "Tests run: 3, Failures: 0, Errors: 0" "GateTest"

section "Часть 1: обёртка 3.3.4 — три файла, три строки настроек, суммы нет"
out=$("${WRAPPER[@]}" -Dmaven=3.10.3 2>&1); expect_ok $? "wrapper:wrapper"
expect_file mvnw; expect_file mvnw.cmd
expect_block "$(cat $PROPS)" "wrapperVersion=3.3.4" "файл настроек — как в статье"
if [ "$(wc -l <$PROPS)" -eq 3 ]; then pass "строк ровно три"; else fail "строк в $PROPS: $(wc -l <$PROPS)"; fi

section "Часть 1: зеркало с подделкой, суммы нет — подделка запустилась, код 0"
out=$(bash zerkalo.sh 2>&1); expect_ok $? "zerkalo.sh"
jwebserver -p $PORT -d "$PWD/target/zerkalo" >target/zerkalo.log 2>&1 &
mirror=$!
trap 'kill $mirror 2>/dev/null' EXIT
wait_http "http://localhost:$PORT/" 20 >/dev/null || fail "зеркало не поднялось"
rm -rf target/m2
out=$(mvnw_mirror verify); code=$?
expect_block "$out"$'\n'"$code" "This is not Maven. I was asked to: verify" "вывод — как в статье, больше ни строки"
if [ "$(wc -l <<<"$out")" -eq 1 ]; then pass "о загрузке mvnw молчит"; else fail "строк в выводе: $(wc -l <<<"$out")"; fi
rm -rf target/m2
out=$(MVNW_VERBOSE=true mvnw_mirror verify)
expect_block "$out" "Couldn't find MAVEN_HOME, downloading and installing it ..." "подробный вывод — как в статье"
expect_contains "$(MVNW_VERBOSE=true mvnw_mirror verify)" "found existing MAVEN_HOME" "папка есть — качать не стал"

section "Часть 2: суммы двух слов; сумма с того же сервера — OK и у подделки"
expect_block "$(printf 'Maven' | sha256sum; printf 'Mavem' | sha256sum)" \
    "966cc52a273f3003b8e5137b6894f8e1ed8930c7c2ea764600dfc0806e1c3269  -" "вывод — как в статье"
zip=apache-maven-3.10.3-bin.zip
place=http://localhost:$PORT/org/apache/maven/apache-maven/3.10.3
curl -fsS "$place/$zip" -o "target/$zip"
expect_block "$(echo "$(curl -fsS "$place/$zip.sha512")  target/$zip" | sha512sum -c 2>&1)" \
    "target/apache-maven-3.10.3-bin.zip: OK" "sha512sum -c — как в статье"

section "Часть 2: сумма записана — отказ, код 1; пустая и уже распакованный Maven — без сверки"
"${WRAPPER[@]}" -Dmaven=3.10.3 -DdistributionSha256Sum="$SUM" >/dev/null 2>&1
expect_contains "$(sed -n 4p $PROPS)" "distributionSha256Sum=$SUM" "сумма — четвёртой строкой"
out=$(mvnw_mirror verify); expect_ok $? "папка с подделкой осталась: сумму не сверяют"
rm -rf target/m2
out=$(mvnw_mirror verify); code=$?
expect_block "$out"$'\n'"$code" "Error: Failed to validate Maven distribution SHA-256, your Maven distribution might be compromised." "отказ — как в статье"
expect_not_contains "$out" "This is not Maven" "подделка не запускалась"
cp $PROPS target/props
sed -i 's/^distributionSha256Sum=.*/distributionSha256Sum=/' $PROPS
rm -rf target/m2
out=$(mvnw_mirror verify); expect_ok $? "distributionSha256Sum= без значения: сверки нет"

section "Часть 2: у последней строки нет перевода — mvnw её не читает, сверки нет"
printf '%s' "$(cat target/props)" >$PROPS
expect_contains "$(tail -n 1 $PROPS)" "distributionSha256Sum=$SUM" "сумма в файле есть, и она чужая"
rm -rf target/m2
out=$(mvnw_mirror verify); expect_ok $? "подделка запустилась"
expect_contains "$out" "This is not Maven" "и ответила"

section "Часть 2: нет unzip — mvnw берёт .tar.gz, и сумма от .zip не подходит"
real=$(sha256sum "target/$zip" | cut -d' ' -f1)
sed "s/^distributionSha256Sum=.*/distributionSha256Sum=$real/" target/props >$PROPS
rm -rf target/m2
out=$(mvnw_mirror verify); expect_ok $? "с unzip и суммой архива"
(cd target/zerkalo/org/apache/maven/apache-maven/3.10.3 && tar czf apache-maven-3.10.3-bin.tar.gz apache-maven-3.10.3)
mkdir -p target/bin
for tool in sh dirname basename uname tr mktemp rm mkdir wget curl sha256sum tar gzip mv ls; do
    ln -sf "$(command -v $tool)" "target/bin/$tool" 2>/dev/null
done
rm -rf target/m2
out=$(PATH="$PWD/target/bin" mvnw_mirror verify); expect_failed $? "без unzip"
expect_contains "$out" "Failed to validate Maven distribution SHA-256" "отказ — из-за суммы"

section "Часть 3: only-script не читает wrapperSha256Sum"
echo "wrapperSha256Sum=0000" >>$PROPS
rm -rf target/m2
out=$(mvnw_mirror verify); expect_ok $? "wrapperSha256Sum=0000"

section "Часть 4: MVNW_REPOURL попадает в файл, если задать её при установке обёртки"
MVNW_REPOURL=http://localhost:$PORT "${WRAPPER[@]}" -Dmaven=3.10.3 >/dev/null 2>&1
expect_contains "$(cat $PROPS)" "distributionUrl=http://localhost:$PORT/org/apache/maven/" "адрес зеркала записан"

section "Часть 4: ворота о настоящей обёртке без суммы"
bash lavka.sh >/dev/null
"${WRAPPER[@]}" -Dmaven=3.10.3 >/dev/null 2>&1
cp -r mvnw mvnw.cmd .mvn target/lavka/
git -C target/lavka add -f mvnw mvnw.cmd .mvn && git -C target/lavka commit -q -m "Wrapper"
out=$(PR_TITLE="Wrapper" PR_DESCRIPTION="One Maven for everyone" "${GATE[@]}" target/lavka main work 2>&1); code=$?
expect_block "$out" "red · no .env file — file with passwords: .env" "отчёт — как в статье"
if [ "$code" -eq 1 ]; then pass "код 1"; else fail "код $code, ждали 1"; fi
show "$out"

section "Часть 4: поправленный mvnw видно — та же обёртка, поставленная заново, отличается"
git -C target/lavka switch -q work
(cd target/lavka && cp ../../pom.xml . && "${WRAPPER[@]}" -Dmaven=3.10.3 >/dev/null 2>&1)
if git -C target/lavka diff --quiet -- mvnw mvnw.cmd .mvn; then pass "нетронутая обёртка: git diff пуст"; else fail "git diff не пуст"; fi
echo 'echo "extra line"' >>target/lavka/mvnw
git -C target/lavka commit -q -a -m "Edit mvnw"
(cd target/lavka && "${WRAPPER[@]}" -Dmaven=3.10.3 >/dev/null 2>&1)
expect_contains "$(git -C target/lavka diff -- mvnw)" '-echo "extra line"' "поправленная: git diff показывает строку"

section "Сломай сам 1: обновление без суммы убирает строку с суммой, и правило краснеет"
v=$(make_variant upgrade)
(
    cd "$v" && git init -q -b main && git config user.name x && git config user.email x@example.invalid \
        && git config commit.gpgsign false && "${WRAPPER[@]}" -Dmaven=3.10.3 -DdistributionSha256Sum="$SUM" >/dev/null 2>&1 \
        && git add -A && git commit -q -m "Wrapper with a checksum" && git switch -q -c work \
        && "${WRAPPER[@]}" -Dmaven=3.9.16 >/dev/null 2>&1
) || fail "вариант не собран"
expect_block "$(git -C "$v" diff .mvn)" "-distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip" "git diff — как в статье"
out=$(PR_TITLE="Wrapper" PR_DESCRIPTION="" "${GATE[@]}" "$v" main main 2>/dev/null)
expect_contains "$out" "green · Maven with a checksum — wrappers checked: 1" "до обновления — зелёное"
git -C "$v" commit -q -a -m "Update Maven"
out=$(PR_TITLE="Update Maven" PR_DESCRIPTION="" "${GATE[@]}" "$v" main work 2>/dev/null); expect_failed $? "ворота после обновления"
expect_contains "$out" "red · Maven with a checksum — $PROPS: archive checksum not recorded" "причина — сумма"

section "Сломай сам 2: сверить только сервер — краснеют два образца"
v=$(make_variant host-only)
python3 - "$v/$CODE/MavenWithSum.java" <<'PY'
import pathlib, re, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
text, n = re.subn(r"return STORES\.stream\(\).*?;\n", 'return address.startsWith("https://repo.maven.apache.org/");\n', text, flags=re.S)
assert n == 1
path.write_text(text, encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "Tests run: 23, Failures: 2, Errors: 0" "упали два"
expect_block "$out" "expected: Verdict[color=RED, reason=…: address not on the warehouse list: '…/maven2/org/example/x-bin.zip']" "вывод — как в статье"
expect_not_contains "$out" "'https://maven.example/x-bin.zip'" "образец «чужой сервер» зелёный"

section "Сломай сам 3: прочесть файл через Properties — краснеют два образца; mvnw идёт по второму адресу"
v=$(make_variant properties)
python3 - "$v/$CODE/MavenWithSum.java" "$ARTICLE" <<'PY'
import pathlib, re, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
article = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8")
body = re.search(r"```java\n// fragment: the rule won't read[^\n]*\n(.*?)```", article, flags=re.S).group(1)
text, n = re.subn(r"String whole = .*?;\n\s*return whole\.lines\(\).*?;\n", lambda m: body, text, flags=re.S)
assert n == 1
text = text.replace("import java.util.ArrayList;", "import java.io.IOException;\nimport java.io.StringReader;\n"
                    "import java.io.UncheckedIOException;\nimport java.util.ArrayList;\nimport java.util.Properties;")
path.write_text(text, encoding="utf-8")
PY
out=$(run_tests "$v"); expect_failed $? "mvn verify"
expect_contains "$out" "Tests run: 23, Failures: 2, Errors: 0" "упали два"
expect_contains "$out" "maven.example/x-bin.zip" "второй адрес"
expect_contains "$out" "expected: Verdict[color=RED, reason=.mvn/wrapper/maven-wrapper.properties: archive checksum not recorded]" "сумма без перевода строки"
printf 'distributionUrl=http://localhost:%s/pervyj-bin.zip\nnote=\\\ndistributionUrl=http://localhost:%s/vtoroj-bin.zip\n' $PORT $PORT >$PROPS
rm -rf target/m2
expect_contains "$(./mvnw verify 2>&1)" "/vtoroj-bin.zip" "mvnw пошёл по второму адресу"

kill $mirror 2>/dev/null
