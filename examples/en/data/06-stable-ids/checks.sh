# Английская редакция статьи 6 серии «Фабрика данных» (en/data/06-stable-ids.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 6) уже прошла. Здесь: куски кода — из «Примера целиком»; ExtendPeriod.java
# из текста печатает то, что показано; числа таблиц и абзацев — из маленьких программ на том же наборе; каждая
# поломка из статьи меняет то, что статья обещает. Чужой код (hammerhall-data) здесь не собирается: цитаты —
# по закреплённому коммиту, ссылки в статье.

ARTICLE=${LF:-${ROOT:-}}/en/data/06-stable-ids.md               # LF — проверка одной статьи, ROOT — вся сборка Ledger
GEN=src/main/java/example/velo/gen
PROBE=$PWD/target/probe; rm -rf "$PROBE" && mkdir -p "$PROBE"

# Куски ```java до «Примера целиком» — из файлов песочницы: каждая строка (без хвостового комментария и отступа)
# есть в одном и том же файле. Блоки «// фрагмент:» и программы читателя (первая строка — имя файла) не в счёт.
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
    if lang != "java" or re.match(r"// (fragment:|\w+\.java)", block):
        continue
    seen += 1
    lines = [line for line in flat(block) if line and line != "…"]
    if not any(all(line in known or len(line) > 30 and any(k.startswith(line) for k in known) for line in lines)
               for known in files.values()):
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

# Блок статьи на этом языке, в котором есть эта строка, — в файл. Аргументы: язык, строка, файл.
take_block() {
    python3 - "$ARTICLE" "$1" "$2" >"$3" <<'PY'
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").split("\n## The full example")[0]
found = [f.split("\n", 1)[1] for f in text.split("```")[1::2]
         if f.startswith(sys.argv[2] + "\n") and sys.argv[3] in f.splitlines()]
if len(found) != 1:
    sys.exit(f"блоков с такой строкой: {len(found)}")
print(found[0], end="")
PY
}

expect_same() { if [ "$1" = "$2" ]; then pass "$3 — $2"; else fail "$3: вышло «$1», в статье «$2»"; fi; }

# Копия песочницы с одной правкой: sed по файлу; правка обязана лечь. Аргументы: имя, файл, выражение sed.
broken() {
    local dir; dir=$(make_variant "$1")
    sed -i "$3" "$dir/$2"
    if cmp -s "$2" "$dir/$2"; then fail "правка «$1» не легла" >&2; fi
    echo "$dir"
}
# Собрать основной код копии без Maven. Аргумент — папка.
build() {
    mkdir -p "$1/target/classes" && cp -r src/main/resources/. "$1/target/classes/"
    find "$1/src/main/java" -name '*.java' -print0 | xargs -0 javac -encoding UTF-8 -d "$1/target/classes"
}
run() { java -Xmx512m "${UTF8[@]}" -cp "$1/target/classes" "${@:2}" 2>&1; }

section "Код в тексте — из «Примера целиком»; тестов 69"
out=$(check_snippets 2>&1); expect_ok $? "куски статьи"; show "$out"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ n += $1 } END { print n }')
expect_same "$total" 69 "зелёных тестов"

section "Посчитай сдвиг: ExtendPeriod.java из текста"
take_block java "// ExtendPeriod.java" "$PROBE/ExtendPeriod.java"; expect_ok $? "программа взята из статьи"
out=$(run . "$PROBE/ExtendPeriod.java"); expect_ok $? "ExtendPeriod.java"
expect_block "$out" "bike by bike" "вывод — как в статье"
show "$out"

section "Собери и проверь: четыре таблицы"
out=$(run . example.velo.Main "$PROBE/out"); expect_ok $? "Main"
expect_block "$out" "ride.tsv.gz      266912 rows  content 4929ee6050aca570…" "вывод — как в статье"
RIDES=$(grep '^ride\.' <<<"$out")

# Числа из абзацев и таблиц — одной программой. Аргументов у неё нет, строка вывода — «имя: значение».
cat >"$PROBE/Facts.java" <<'JAVA'
import example.velo.gen.*;
import example.velo.model.*;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;

List<Ride> rides(Period period, UnaryOperator<List<Bike>> order) {
    var streams = new Streams(42); var ids = new Ids(); var stations = StationSource.stations();
    var bikes = Bikes.generate(streams, ids, stations, period);
    return new Rides(streams, ids, stations, order.apply(bikes), Riders.generate(ids, period)).generate(period);
}
int changed(List<Ride> a, List<Ride> b) {
    int n = 0;
    for (int i = 0; i < Math.min(a.size(), b.size()); i++) if (!a.get(i).equals(b.get(i))) n++;
    return n;
}
void ranges(String name, List<Ride> rides) {
    long from = 1;
    var text = new StringBuilder(name + ":");
    for (long bike = 1; bike <= 4; bike++) {
        long id = bike, n = rides.stream().filter(r -> r.bikeId() == id).count();
        text.append(" ").append(from).append("–").append(from + n - 1);
        from += n;
    }
    System.out.println(text);
}
void main() {
    Period velo = Period.VELO;
    var march = VeloData.generate(42, velo.withNow(LocalDate.of(2026, 3, 1)));
    var april = VeloData.generate(42, velo.withNow(LocalDate.of(2026, 4, 1)));
    ranges("март", march.rides());
    ranges("апрель", april.rides());
    System.out.println("клиентов: " + march.riders().size() + " → " + april.riders().size());
    System.out.println("старые поездки изменились: " + changed(march.rides(), april.rides()));
    System.out.println("клиенты поездки 5000: " + march.rides().get(4999).riderId() + " → " + april.rides().get(4999).riderId());
    System.out.println("клиент 1653 записался: " + march.riders().get(1652).joined());
    var all = rides(velo, l -> l);
    System.out.println("велосипеды с конца: " + changed(all, rides(velo, List::reversed)));
    System.out.println("общих секунд: " + all.stream().collect(Collectors.groupingBy(Ride::startedAt,
            Collectors.counting())).values().stream().filter(n -> n > 1).count());
    System.out.println("через полночь: " + all.stream().filter(r -> !r.startedAt().atOffset(Period.ZONE).toLocalDate()
            .equals(r.endedAt().atOffset(Period.ZONE).toLocalDate())).count());
    System.out.println("первый выезд 149: " + all.stream().filter(r -> r.bikeId() == 149).findFirst().orElseThrow()
            .startedAt().atOffset(Period.ZONE).toLocalTime().truncatedTo(java.time.temporal.ChronoUnit.MINUTES));
    for (int day : new int[]{24, 25})
        System.out.println(day + " декабря: " + rides(velo.withNow(LocalDate.of(2026, 12, day)), l -> l).size());
    System.out.println("начало раньше: " + changed(all, rides(new Period(velo.from().minusDays(1), velo.to(), velo.now()), l -> l)));
}
JAVA

section "Числа из текста"
facts=$(run . "$PROBE/Facts.java"); show "$facts"
fact() { expect_same "$(sed -n "s/^$1: //p" <<<"${3:-$facts}")" "$2" "$1"; }
fact "март" "1–525 526–1079 1080–1634 1635–2200"
fact "апрель" "1–650 651–1321 1322–1974 1975–2668"
fact "клиентов" "2750 → 3215"
fact "старые поездки изменились" 0
fact "общих секунд" 1420
fact "велосипеды с конца" 0
fact "через полночь" 0
fact "первый выезд 149" 06:00
fact "24 декабря" 281907
fact "25 декабря" 282569
fact "начало раньше" 257959

section "Клиент из всего списка: номера на месте, а 88013 поездок другие, и тест красный"
v=$(broken riders "$GEN/Rides.java" 's/r.between(0, known - 1)/r.between(0, riders.size() - 1)/'); build "$v"
out=$(run "$v" "$PROBE/ExtendPeriod.java"); expect_contains "$out" "  a different ride under the same id: 0 of 88103" "номера не сдвинулись"
out=$(run "$v" "$PROBE/Facts.java")
fact "старые поездки изменились" 88013 "$out"
fact "клиенты поездки 5000" "1653 → 1932" "$out"
fact "клиент 1653 записался" 2025-12-17 "$out"
(cd "$v" && mvn -B -ntp test -Dtest=VeloDataTest) >"$PROBE/riders.log" 2>&1; expect_failed $? "mvn test"
out=$(grep '^\[ERROR\]   ' "$PROBE/riders.log")               # остальное — оба списка поездок, мегабайты
expect_block "$out" "[ERROR]   VeloDataTest.longerPeriodOnlyAddsATail:29" "строка — как в статье"

section "Без сортировки внутри дня: продление цело, порядок времени — нет"
v=$(broken sort "$GEN/Rides.java" '/drafts.sort(/d'); build "$v"
out=$(run "$v" "$PROBE/ExtendPeriod.java"); expect_contains "$out" "  a different ride under the same id: 0 of 88103" "ExtendPeriod.java"
run "$v" example.velo.Main "$PROBE/out-sort" >/dev/null
expect_contains "$(gzip -dc "$PROBE/out-sort/ride.tsv.gz" | sed -n 2p | cut -f1,2,6)" $'1\t1\t2025-10-01T06:27:09Z' "номер 1 — у велосипеда 1, 9:27 по Ольховску"
out=$(cd "$v" && mvn -B -ntp test -Dtest=VeloDataTest 2>&1); expect_failed $? "mvn test"
expect_contains "$out" "VeloDataTest.numbersFollowTime" "покраснел numbersFollowTime"

section "Без второго ключа: сегодня то же самое, а с обходом с конца — 2840 чужих номеров"
v=$(broken key "$GEN/Rides.java" 's/\.thenComparing(Ride::bikeId))/)/'); build "$v"
expect_same "$(run "$v" example.velo.Main "$PROBE/out-key" | grep '^ride\.')" "$RIDES" "набор тот же"
fact "велосипеды с конца" 2840 "$(run "$v" "$PROBE/Facts.java")"

section "«Сегодня» от часов: набор зависит от дня сборки"
v=$(broken now src/main/java/example/velo/time/Period.java 's/LocalDate.of(2026, 12, 1))/LocalDate.now())/'); build "$v"
out=$(run "$v" example.velo.Main "$PROBE/out-now" | grep -E '^ride\.|IllegalArgument'); show "$out"
if [ "$out" != "$RIDES" ]; then pass "набор другой"; else fail "набор тот же, а в статье — другой"; fi

section "Партия в середине плана: номера последней съехали на десять"
v=$(broken party "$GEN/Bikes.java" 's/^\( *\)new Delivery(LocalDate.of(2027, 4, 1), 20)/\1new Delivery(LocalDate.of(2026, 9, 1), 10),\n&/'); build "$v"
run "$v" example.velo.Main "$PROBE/out-party" >/dev/null
first() { gzip -dc "$1/bike.tsv.gz" | awk -F'\t' -v day="$2" '$4 == day { print $1; exit }'; }
expect_same "$(first "$PROBE/out" 2027-04-01)" 181 "партия 2027 года начиналась с номера"
expect_same "$(first "$PROBE/out-party" 2026-09-01)" 181 "теперь этот номер — у осенней"
expect_same "$(first "$PROBE/out-party" 2027-04-01)" 191 "а партия 2027 года — с номера"
