# Английская редакция статьи 7 серии «Фабрика данных» (en/data/07-plausible-data.md). Те же проверки, что
# у русской, со строками программы и кусками текста по-английски.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# mvn verify песочница velo (после статьи 7) уже прошла. Здесь: куски кода — из «Примера целиком»; команды из текста
# печатают то, что показано; числа таблиц и абзацев — из маленькой программы на том же наборе; четыре поломки —
# без сезона, ставка одним числом, старый файл схемы, деление без округления — красят тесты. Набор «до», из статьи 6,
# здесь — та же песочница с выключенным сезоном: поездок в ней столько же. Ставка налога и правило округления
# в Postgres — по документам, ссылки в статье.

ARTICLE=${LF:-${ROOT:-}}/en/data/07-plausible-data.md           # LF — проверка одной статьи, ROOT — вся сборка Ledger
MAIN=src/main/java/example/velo
PROBE=$PWD/target/probe; rm -rf "$PROBE" out && mkdir -p "$PROBE"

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

section "Код в тексте — из «Примера целиком»; тестов 101"
out=$(check_snippets 2>&1); show "$out"
expect_contains "$out" "кусков: 8, чужих: 1" "чужой кусок один — месяцы кинотеатра из hammerhall-data"
expect_contains "$out" "кусок не из песочницы: /** The month: winter is higher, July is a slump. */" "и это он"
total=$(sed -n 's/^Tests run: \([0-9]*\), Failures: 0, Errors: 0.*/\1/p' target/surefire-reports/*.txt | awk '{ n += $1 } END { print n }')
expect_same "$total" 101 "зелёных тестов"

section "Почему не выбросить лишнее: набор без сезона, из января — каждая двадцатая"
flat=$(broken flat "$MAIN/gen/Rides.java" 's/(PER_BIKE \* Season.share(day))/PER_BIKE/'); build "$flat"
out=$(run "$flat" example.velo.Main "$flat/out"); expect_contains "$out" "ride.tsv.gz      266912 rows" "поездок — как в статье 6"
months() { gzip -dc "$1/ride.tsv.gz" | awk -F'\t' 'NR > 1 { n[substr($6, 1, 7)]++ } END { print n["2026-01"], n["2026-07"] }'; }
expect_same "$(months "$flat/out")" "18002 20280" "январь и июль без сезона"
take_block bash "  END { print jumps \" of \" n }'" "$PROBE/jumps.sh"; expect_ok $? "команда из статьи"
out=$(cd "$flat" && bash "$PROBE/jumps.sh"); expect_block "$out" "796 of 900" "вывод — как в статье"

section "Посмотри на месяцы"
out=$(run . example.velo.schema.Ddl "$PROBE/velo.sql"); expect_ok $? "Ddl"; show "$out"
if cmp -s "$PROBE/velo.sql" schema/velo.sql; then pass "schema/velo.sql — тот, что пишет Ddl"; else fail "schema/velo.sql другой"; fi
out=$(run . example.velo.Main out); expect_ok $? "Main"
expect_block "$out" "ride.tsv.gz      111099 rows  content dfa4e58f12e5079b…" "вывод — как в статье"
take_block bash "  NR > 1 { m = substr(\$6, 1, 7); n[m]++; sum[m] += \$8 }" "$PROBE/months.sh"; expect_ok $? "команда из статьи"
out=$(bash "$PROBE/months.sh"); expect_block "$out" "2026-07  17775 237.31" "вывод — как в статье"
show "$out"

section "Спроси о том, чего не положили: часы"
take_block bash "  NR > 1 { n[substr(\$6, 12, 2) + 3]++ }" "$PROBE/hours.sh"; expect_ok $? "команда из статьи"
out=$(bash "$PROBE/hours.sh"); expect_block "$out" "6 6647" "вывод — как в статье"

cat >"$PROBE/Facts.java" <<'JAVA'
import example.velo.gen.*;
import example.velo.model.*;
import example.velo.money.*;
import example.velo.time.Period;

long part(long a, long num, long den, boolean round) { return round ? Money.mulDiv(a, num, den) : a * num / den; }

long price(BikeKind kind, long seconds, int rate, boolean round) {
    long net = 4900 + part(kind == BikeKind.ELECTRIC ? 800 : 500, seconds, 60, round);
    return net + part(net, rate, 100, round);
}
void main() {
    var data = VeloData.generate(42, Period.VELO);
    var kinds = data.bikes().stream().collect(Collectors.toMap(Bike::id, Bike::kind));
    long n25 = 0, sum25 = 0, sum25new = 0, cut = 0, cutKop = 0, total = 0;
    var busy = new HashSet<String>();
    var count = new TreeMap<YearMonth, Long>();
    for (Ride r : data.rides()) {
        LocalDate day = r.startedAt().atOffset(Period.ZONE).toLocalDate();
        long seconds = Duration.between(r.startedAt(), r.endedAt()).toSeconds();
        BikeKind kind = kinds.get(r.bikeId());
        busy.add(r.bikeId() + " " + day);
        count.merge(YearMonth.from(day), 1L, Long::sum);
        total += r.priceKop();
        if (day.getYear() == 2025) { n25++; sum25 += r.priceKop(); sum25new += price(kind, seconds, 22, true); }
        long truncated = price(kind, seconds, Vat.ratePct(day), false);
        if (truncated != r.priceKop()) { cut++; cutKop += r.priceKop() - truncated; }
    }
    System.out.println("2025 год: " + n25 + " поездок, " + Money.format(sum25) + " → " + Money.format(sum25new));
    System.out.println("без округления: другая цена у " + cut + ", разница " + Money.format(cutKop) + " из " + Money.format(total));
    for (var month : List.of(YearMonth.of(2026, 1), YearMonth.of(2026, 7))) {
        double share = month.atDay(1).datesUntil(month.plusMonths(1).atDay(1)).mapToDouble(Season::share).average().orElse(0);
        long bikes = data.bikes().stream().filter(b -> !b.since().isAfter(month.atDay(1))).count();
        System.out.printf(Locale.ROOT, "%s: велосипедов %d, ждали %.2f, вышло %.2f%n", month, bikes, 4 * share,
                1.0 * count.get(month) / bikes / month.lengthOfMonth());
    }
    long all = 0, idle = 0;
    for (LocalDate day : Period.VELO.pastDays()) {
        if (Math.abs(Season.share(day) - 0.04) > 1e-9) continue;
        for (Bike b : data.bikes()) {
            if (b.since().isAfter(day)) continue;
            all++;
            if (!busy.contains(b.id() + " " + day)) idle++;
        }
    }
    System.out.println("доля 0,04: простоев на семь дней " + Math.round(7.0 * idle / all));
}
JAVA

section "Числа из текста"
facts=$(run . "$PROBE/Facts.java"); show "$facts"
fact() { expect_same "$(sed -n "s/^$1: //p" <<<"$facts")" "$2" "$1"; }
fact "2025 год" "9051 поездок, 2093427.36 → 2128323.68"
fact "без округления" "другая цена у 72368, разница 920.28 из 26279305.35"
fact "2026-01" "велосипедов 160, ждали 0.18, вышло 0.18"
fact "2026-07" "велосипедов 180, ждали 3.48, вышло 3.19"
fact "доля 0,04" "простоев на семь дней 6"

section "Без сезона: коридор красный"
out=$(cd "$flat" && mvn -B -ntp test -Dtest=RidesTest 2>&1); expect_failed $? "mvn test"
expect_block "$out" "[ERROR]   RidesTest.summerIsBusierThanWinter:42" "вывод — как в статье"

section "Ставка одним числом: красные тесты цены, а не коридор"
v=$(broken rate "$MAIN/money/Vat.java" 's/return day.isBefore(RATE_22_FROM) ? 20 : 22;/return 22;/')
out=$(cd "$v" && mvn -B -ntp test -Dtest='RidesTest,VatTest' 2>&1); expect_failed $? "mvn test"
expect_contains "$out" "RidesTest.priceByKindTimeAndDay" "цена 31 декабря"
expect_contains "$out" "VatTest.rateByDay" "ставка"
expect_not_contains "$out" "RidesTest.summerIsBusierThanWinter" "коридор этого не видит"

section "Файл схемы не обновили: тест подсказывает команду"
v=$(broken ddl schema/velo.sql 's/price numeric(12,2)/price_kop bigint/')
out=$(cd "$v" && mvn -B -ntp test -Dtest=DdlTest 2>&1); expect_failed $? "mvn test"
expect_block "$out" "[update it: java -cp target/classes example.velo.schema.Ddl]" "вывод — как в статье"

section "Деление без округления: красный MoneyTest"
v=$(broken cut "$MAIN/money/Money.java" '/if (r >= den - r)/d')
out=$(cd "$v" && mvn -B -ntp test -Dtest=MoneyTest 2>&1); expect_failed $? "mvn test"
expect_contains "$out" "MoneyTest.mulDivRoundsHalfUp" "таблица округлений"
