# Английская редакция статьи 4 серии «Фабрика данных» (en/data/04-repeatable-randomness.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo уже прошла. Здесь: куски кода — из «Примера целиком»; три программы взяты из текста
# и напечатали то же, что в статье; одна очередь сдвигает всех, адрес — никого; заряд перед станцией сдвигает
# электрические велосипеды; опечатку в mix ловит один тест; часы вместо адреса — два. Обещания документации JDK
# (что формула Random не изменится, а Math.log вправе отличаться) прогоном не проверить: см. первоисточники статьи.

ARTICLE=${LF:-${ROOT:-}}/en/data/04-repeatable-randomness.md     # LF — проверка одной статьи, ROOT — вся сборка Ledger
CODE=src/main/java/example/velo
PROGRAMS=$PWD/target

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. Свои программы и цитаты (`// fragment:`, `// hammerhall-data:`) не в счёт.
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

# Фрагмент из статьи: блок, у которого первая строка — этот комментарий; сам код — без неё.
fragment_from_article() {
    python3 - "$ARTICLE" "$1" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
found = [f.split("\n", 2)[2] for f in text.split("```")[1::2] if f.startswith("java\n" + sys.argv[2] + "\n")]
if len(found) != 1:
    sys.exit(f"фрагментов «{sys.argv[2]}»: {len(found)}")
print(found[0].rstrip("\n"))
PY
}

# Собрать вариант без Maven: классы и ресурсы — туда же, куда их кладёт он.
compile_here() {
    (cd "$1" && mkdir -p target/classes && find src/main/java -name '*.java' -print0 \
        | xargs -0 javac -encoding UTF-8 -d target/classes && cp -r src/main/resources/. target/classes/) >/dev/null 2>&1
    expect_ok $? "вариант $(basename "$1") собран"
}

# Вариант Bikes с лишней строкой. Аргументы: имя, строка, перед какой строкой её поставить.
bikes_with() {
    local dir
    dir=$(make_variant "$1")
    LINE="$2" python3 - "$dir/$CODE/gen/Bikes.java" "$3" <<'PY'
import os, pathlib, sys
path = pathlib.Path(sys.argv[1]); text = path.read_text(encoding="utf-8")
assert text.count(sys.argv[2]) == 1
path.write_text(text.replace(sys.argv[2], os.environ["LINE"] + "\n" + sys.argv[2]), encoding="utf-8")
PY
    echo "$dir"
}

bikes() { (cd "$1" && java "${UTF8[@]}" -cp target/classes "$PROGRAMS/ShowBikes.java" "$2" 2>&1); }

# Велосипеды варианта — те же, что у песочницы. Пустой вывод — не «те же»: строк обязано быть 160.
expect_same_bikes() {
    local now
    now=$(bikes "$1" 160)
    if [ "$(wc -l <<<"$now")" -eq 160 ] && [ "$now" = "$all" ]; then pass "$2"; else fail "$2 — нет"; show "$(head -n 5 <<<"$now")"; fi
}

section "Код в тексте — из «Примера целиком»"
out=$(check_snippets OneQueue.java Neighbors.java ShowBikes.java 2>&1); expect_ok $? "куски статьи"; show "$out"

section "Тесты: 58, из них 13 новых"
for t in random.SplitMix64Test:4 random.StreamsTest:6 gen.BikesTest:3; do
    expect_contains "$(cat "target/surefire-reports/example.velo.${t%:*}.txt" 2>/dev/null)" "Tests run: ${t#*:}, Failures: 0, Errors: 0" "${t%:*}"
done

section "Часть 1: понедельник и вторник из одной очереди"
for f in OneQueue.java Neighbors.java ShowBikes.java; do program_from_article "$f"; expect_ok $? "$f взят из статьи"; done
out=$(java "${UTF8[@]}" "$PROGRAMS/OneQueue.java" 2>&1); expect_ok $? "понедельник"
expect_block "$out" "1: classic, station 11" "вывод — как в статье"
out=$(java "${UTF8[@]}" "$PROGRAMS/OneQueue.java" charge 2>&1); expect_ok $? "вторник"
expect_block "$out" "1: classic, station 11" "вывод — как в статье" 2

section "Часть 2: seed подряд — первые числа почти одинаковые, электрических ни одного"
out=$(java "${UTF8[@]}" "$PROGRAMS/Neighbors.java" 2>&1); expect_ok $? "Neighbors.java"
expect_block "$out" "1: 0.7308781907032909" "вывод — как в статье"
cat >"$PROGRAMS/Probe.java" <<'JAVA'
import example.velo.random.SplitMix64;

void main() {
    int electric = 0;
    for (int id = 1; id <= 160; id++) if (new Random(id).nextDouble() < 0.3) electric++;
    IO.println("электрических при new Random(id): " + electric);
    IO.println("Aa и BB: " + "Aa".hashCode() + " " + "BB".hashCode());
    IO.println("SplittableRandom: " + new SplittableRandom(42).nextLong() + ", свой: " + new SplitMix64(42).nextLong());
    long bits = 0;                                         // первое число от seed n — это mix(n + GOLDEN)
    var random = new Random(7);
    for (int i = 0; i < 64_000; i++) {
        long x = random.nextLong();
        bits += Long.bitCount(new SplitMix64(x).nextLong() ^ new SplitMix64(x ^ 1L << i % 64).nextLong());
    }
    IO.println("сменилось битов из 64: " + Math.round(bits / 64_000.0));
    double x = 0.6558092834763625;
    IO.println("StrictMath.log   " + StrictMath.log(x));
    IO.println("Math.log         " + Math.log(x));
    int other = 0;
    var r = new SplitMix64(42);
    for (int i = 0; i < 1_000_000; i++) {
        double y = 1 - r.nextDouble();
        if (Math.log(y) != StrictMath.log(y)) other++;
    }
    IO.println("логарифмы разошлись, на тысячу: " + other / 1000);
}
JAVA
out=$(java "${UTF8[@]}" -cp target/classes "$PROGRAMS/Probe.java" 2>&1); expect_ok $? "сверка чисел из текста"; show "$out"
expect_contains "$out" "электрических при new Random(id): 0" "ни одного электрического из 160"
expect_contains "$out" "Aa и BB: 2112 2112" "хеш у Aa и BB один"
expect_contains "$out" "SplittableRandom: -4767286540954276203, свой: -4767286540954276203" "сегодня числа совпали"
expect_contains "$out" "сменилось битов из 64: 32" "один бит на входе — половина на выходе"
expect_contains "$out" "StrictMath.log   -0.4218852587151469" "StrictMath — как в статье, на любой машине"
if grep -qF "Math.log         -0.42188525871514687" <<<"$out"; then pass "Math — как в статье"
else note "Math.log здесь дал другой последний знак, чем в статье: это она и обещает"; fi

section "Часть 2: велосипеды по адресу — было три, стало пять"
out=$(bikes . 3); expect_ok $? "ShowBikes.java 3"
expect_block "$out" "1	classic	11	2025-10-01" "вывод — как в статье"
five=$(bikes . 5); expect_ok $? "ShowBikes.java 5"
expect_block "$five" "1	classic	11	2025-10-01" "вывод — как в статье" 2
all=$(bikes . 160)
if [ "$(wc -l <<<"$all")" -eq 160 ]; then pass "велосипедов 160"; else fail "велосипедов не 160"; fi
if [ "$(grep -c electric <<<"$all")" -eq 40 ]; then pass "электрических 40"; else fail "электрических не 40"; fi

section "Часть 2: заряд последним — никто не сдвинулся; перед станцией — сдвинулись электрические; свой поток — никто"
charge=$(fragment_from_article "// fragment: one more number, drawn last"); expect_ok $? "строка взята из статьи"
v=$(bikes_with charge-last "$charge" "            out.add(new Bike("); compile_here "$v"
expect_same_bikes "$v" "все 160 прежние, электрических те же 40"
v=$(bikes_with charge-first "$charge" "            Station home ="); compile_here "$v"
expect_block "$(bikes "$v" 5)" "1	classic	11	2025-10-01" "вывод — как в статье" 3
moved=$(diff <(echo "$all") <(bikes "$v" 160) | grep '^<')
expect_contains "$moved" "electric" "электрические сдвинулись"
expect_not_contains "$moved" "classic" "обычные велосипеды не сдвинулись"
own=$(fragment_from_article "// fragment: the charge has its own stream, so the order of lines no longer matters"); expect_ok $? "строка взята из статьи"
v=$(bikes_with charge-own "$own" "            Station home ="); compile_here "$v"
expect_same_bikes "$v" "свой поток: все 160 прежние"

section "Часть 3: доля 0,35 вместо 0,3 — изменились 8 велосипедов, и только вид"
v=$(make_variant share); sed -i 's/ELECTRIC = 0.3;/ELECTRIC = 0.35;/' "$v/$CODE/gen/Bikes.java"; compile_here "$v"
now=$(bikes "$v" 160)
if [ "$(diff <(echo "$all") <(echo "$now") | grep -c '^<')" -eq 8 ]; then pass "строк изменилось 8"; else fail "изменилось не 8 строк"; fi
if [ "$(cut -f 1,3,4 <<<"$all")" = "$(cut -f 1,3,4 <<<"$now")" ]; then pass "станции прежние"; else fail "станции сдвинулись"; fi

section "Часть 3: опечатка в mix — краснеет один тест из 58"
v=$(make_variant typo); sed -i 's/z >>> 30/z >>> 31/' "$v/$CODE/random/SplitMix64.java"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_block "$out" "[ERROR] Failures:" "вывод — как в статье"

section "Часть 3: часы вместо адреса — краснеют оба названных теста"
v=$(make_variant clock)
sed -i 's/return new SplitMix64(join(base, key));/return new SplitMix64(System.nanoTime());/' "$v/$CODE/random/Streams.java"
out=$(cd "$v" && mvn -B -ntp verify 2>&1); expect_failed $? "mvn verify"
expect_contains "$out" "StreamsTest.orderOfCallsDoesNotMatter" "orderOfCallsDoesNotMatter"
expect_contains "$out" "BikesTest.moreBikesDoNotChangeTheOldOnes" "moreBikesDoNotChangeTheOldOnes"
expect_contains "$out" "Tests run: 58, Failures: 2, Errors: 0" "и больше никто"
