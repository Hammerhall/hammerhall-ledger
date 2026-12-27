# Статья Б6 «От запуска до закрытия» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# «Что будет, если…» — варианты: набор без @Lazy, ленивый запуск, один стакан на двоих, холодные машины, опечатка
# в имени метода, остановка клавишами и силой, срок на прощание. Варианты собирает javac: библиотеки — из готового .jar.
# Сам PortionTest уже прогнал mvn verify: машину греет Spring; на холодной машине он падает — это отдельный вариант.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka
VENDOR=src/main/java/vendor/coffee
YML=src/main/resources/application.yml
APP=example.stoyka.StoykaApplication

section "Сборка дала один .jar"
expect_file "$JAR"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"

# Собрать вариант javac: build_variant <папка>
build_variant() {
    local dir=$1 files
    mkdir -p "$dir/out"
    mapfile -t files < <(find "$dir/src/main/java" -name '*.java')
    javac -parameters -encoding UTF-8 -cp "$LIB" -d "$dir/out" "${files[@]}" || return 99
    cp -r "$dir/src/main/resources/." "$dir/out/"
}

# Собрать и запустить: run_variant <папка> <класс> [ключи java]
run_variant() {
    local dir=$1 cls=$2
    shift 2
    build_variant "$dir" || return 99
    java "${UTF8[@]}" "$@" -cp "$dir/out:$LIB" "$cls" 2>&1
}

# Заменить тело main: set_main <папка> — новое тело приходит на вход
set_main() {
    python3 -c '
import sys
from pathlib import Path

file = Path(sys.argv[1])
text = file.read_text(encoding="utf-8")
head = text[:text.index("    public static void main")]
body = sys.stdin.buffer.read().decode("utf-8")
file.write_text(head + "    public static void main(String[] args) throws Exception {\n" + body + "    }\n}\n", encoding="utf-8")
' "$1/$PKG/StoykaApplication.java"
}

# Номер первой строки вывода с этим текстом; нет такой — 0
line_of() { grep -nF -m1 -- "$2" <<<"$1" | cut -d: -f1 | grep . || echo 0; }

# Строки вывода идут в этом порядке: expect_order <вывод> <что проверяем> <текст>...
expect_order() {
    local out=$1 what=$2 last=0 now text
    shift 2
    for text in "$@"; do
        now=$(line_of "$out" "$text")
        if [ "$now" -le "$last" ]; then
            fail "$what: «$text» не на своём месте (строка $now после $last)"
            return
        fi
        last=$now
    done
    pass "$what"
}

count() { grep -cF -- "$2" <<<"$1"; }
expect_count() {
    local got
    got=$(count "$1" "$2")
    if [ "$got" -eq "$3" ]; then pass "$4"; else fail "$4: «$2» — $got раз, ждали $3"; fi
}

# Впиши настройку первой строкой application.yml — как просит статья: first_line <папка> <строка>
first_line() { sed -i "1i $2" "$1/$YML"; }

no_lazy() { sed -i -e '/^@Lazy$/d' -e '/annotation\.Lazy;$/d' "$1/$PKG/TastingSet.java"; }
RUN='        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);'

section "Полный день: прогрели до «Started», промыли после main"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "java -jar"
expect_order "$out" "порядок дня" "Машина: прогрета" "Started StoykaApplication" "Дверь открыта" ", чёрный кофе, зерна 60 г" \
    "Касса: латте" ", латте, зерна 18 г" "Стакан: латте" "Стакан: чай" ", эспрессо, зерна 18 г" ", американо, зерна 18 г" \
    ", раф, зерна 18 г" "Набор: эспрессо, американо, раф — пробуйте" "Дверь закрыта" "Машина: промыта"
expect_count "$out" "Машина: прогрета" 2 "прогрели обе машины, каждую один раз"
expect_count "$out" "Машина: промыта" 2 "промыли обе машины, каждую один раз"
expect_not_contains "$out" "вода холодная" "холодных чашек нет"
show "$(sed -n '/Дверь открыта/,$p' <<<"$out")"

section "Часть 1: без @Lazy набор варится при запуске, хотя его не просили"
v=$(make_variant eager-set)
no_lazy "$v"
set_main "$v" <<JAVA
        System.out.println("до run");
$RUN
        System.out.println("после run");
JAVA
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "набор без @Lazy"
expect_order "$out" "три чашки — до «Started»" "до run" "Starting StoykaApplication" ", эспрессо, зерна 18 г" \
    ", американо, зерна 18 г" ", раф, зерна 18 г" "Started StoykaApplication" "после run"

section "Часть 1: настройки прочитаны, список бинов есть, а объектов ещё нет"
v=$(make_variant steps)
no_lazy "$v"
cat > "$v/$PKG/Steps.java" <<'JAVA'
package example.stoyka;

import org.springframework.beans.factory.config.BeanFactoryPostProcessor;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

@Configuration
public class Steps {

    @Bean
    static BeanFactoryPostProcessor afterList(Environment settings) {
        return beans -> {
            System.out.println("НАСТРОЙКА имя: " + settings.getProperty("spring.application.name"));
            for (String name : new String[] {"menu", "cashBox", "coffeeMachine", "tastingSet"}) {
                System.out.println("БИН " + name + ": в списке — " + beans.containsBeanDefinition(name)
                        + ", создан — " + beans.containsSingleton(name));
            }
        };
    }
}
JAVA
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "взгляд между вторым и третьим шагом"
expect_contains "$out" "НАСТРОЙКА имя: stoyka" "настройки уже прочитаны"
for name in menu cashBox coffeeMachine tastingSet; do
    expect_contains "$out" "БИН $name: в списке — true, создан — false" "$name описан, но не создан"
done

section "Часть 2: @Lazy — после запуска, по первой просьбе, один раз"
v=$(make_variant lazy-set)
set_main "$v" <<JAVA
$RUN
        System.out.println("после run");
        TastingSet set = context.getBean(TastingSet.class);
        System.out.println(set.serve());
        System.out.println(context.getBean(TastingSet.class).serve());
JAVA
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "набор с @Lazy"
expect_order "$out" "сварили, когда попросили" "Started StoykaApplication" "после run" ", эспрессо, зерна 18 г" "Набор:"
expect_count "$out" "Машина: " 7 "чашек три: остальные четыре строки — прогрев и промывка двух машин"
expect_count "$out" "Набор: эспрессо, американо, раф — пробуйте" 2 "подали дважды"

section "Часть 2: spring.main.lazy-initialization — при запуске ни одного своего бина"
v=$(make_variant lazy-all)
first_line "$v" "spring.main.lazy-initialization: true"
set_main "$v" <<JAVA
$RUN
        var beans = context.getAutowireCapableBeanFactory();
        var single = (org.springframework.beans.factory.config.SingletonBeanRegistry) beans;
        String[] names = {"cashBox", "menu", "stopList", "clock", "menuBoard", "barista", "coffeeMachine", "dripMachine",
                "receiptPrinter", "vendor.coffee.Grinder"};
        for (String name : names) {
            System.out.println("ДО " + name + ": " + single.containsSingleton(name));
        }
        context.getBean(CashBox.class);
        for (String name : names) {
            System.out.println("ПОСЛЕ " + name + ": " + single.containsSingleton(name));
        }
JAVA
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "ленивый запуск"
for name in cashBox menu stopList clock; do
    expect_contains "$out" "ДО $name: false" "$name: при запуске нет"
    expect_contains "$out" "ПОСЛЕ $name: true" "$name: появился вместе с кассой"
done
for name in menuBoard barista coffeeMachine dripMachine receiptPrinter vendor.coffee.Grinder; do
    expect_contains "$out" "ДО $name: false" "$name: при запуске нет"
    expect_contains "$out" "ПОСЛЕ $name: false" "$name: не понадобился"
done
v=$(make_variant lazy-last-line)
printf '\nspring.main.lazy-initialization: true\n' >> "$v/$YML"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "настройка — последней строкой"
expect_order "$out" "в конце файла она не действует: машины созданы при запуске" "Машина: прогрета" "Started StoykaApplication"

section "Часть 3: один стакан на двоих, а с @Scope(\"prototype\") — два"
v=$(make_variant one-cup)
sed -i -e '/^@Scope("prototype")$/d' -e '/annotation\.Scope;$/d' "$v/$PKG/Cup.java"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "стакан без @Scope"
expect_regex "$out" '^Стакан: латте [0-9]{2}:[0-9]{2}, чай [0-9]{2}:[0-9]{2}$' "второму достался стакан первого"
out=$(run_jar "$JAR")
expect_regex "$out" '^Стакан: чай [0-9]{2}:[0-9]{2}$' "с @Scope у второго свой"

section "Части 2 и 3: стакана при запуске нет; пометки над методом @Bean"
v=$(make_variant over-bean)
sed -i 's/^        this.clock = clock;$/&\n        System.out.println("создан стакан");/' "$v/$PKG/Cup.java"
cat > "$v/$PKG/More.java" <<'JAVA'
package example.stoyka;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Lazy;
import org.springframework.context.annotation.Scope;

@Configuration
public class More {

    record Tray() {
    }

    record Poster() {
    }

    @Bean
    @Scope("prototype")
    public Tray tray() {
        System.out.println("создан поднос");
        return new Tray();
    }

    @Bean
    @Lazy
    public Poster poster() {
        System.out.println("создана афиша");
        return new Poster();
    }
}
JAVA
set_main "$v" <<JAVA
$RUN
        System.out.println("после run");
        for (int i = 0; i < 2; i++) {
            context.getBean(Cup.class);
            context.getBean(More.Tray.class);
            context.getBean(More.Poster.class);
        }
JAVA
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "пометки над методом"
expect_order "$out" "стакан — только по просьбе" "Started StoykaApplication" "после run" "создан стакан"
expect_order "$out" "поднос и афиша — только по просьбе" "после run" "создан поднос" "создана афиша"
expect_count "$out" "создан стакан" 2 "стаканов два"
expect_count "$out" "создан поднос" 2 "@Scope над методом: метод вызван дважды"
expect_count "$out" "создана афиша" 1 "@Lazy над методом: метод вызван один раз"

section "Часть 4: холодные машины; греть в main поздно; Spring греет вовремя"
v=$(make_variant cold)
sed -i 's/@Bean(initMethod = "warmUp", destroyMethod = "rinse")/@Bean/' "$v/$PKG/StoykaConfig.java"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "машины никто не прогрел"
expect_contains "$out" ", чёрный кофе, зерна 60 г, вода холодная" "термос холодный"
expect_contains "$out" ", латте, зерна 18 г, вода холодная" "первый латте холодный"
expect_not_contains "$out" "Машина: промыта" "и вечером не промыли"
test_log=$(cd "$v" && mvn -B -ntp test 2>&1); code=$?
expect_failed "$code" "PortionTest на холодной машине"
expect_regex "$test_log" '^  "Машина: [0-9]{2}:[0-9]{2}, латте, зерна 15 г, вода холодная"$' "строка кончается не граммами"
no_lazy "$v"
set_main "$v" <<JAVA
$RUN
        context.getBeansOfType(vendor.coffee.CoffeeMachine.class).values().forEach(machine -> machine.warmUp());
        System.out.println(context.getBean(Barista.class).make("латте"));
JAVA
out=$(run_variant "$v" "$APP")
expect_order "$out" "набор сварили раньше, чем main прогрел машину" "раф, зерна 18 г, вода холодная" "Машина: прогрета"
v=$(make_variant warm-set)
no_lazy "$v"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "набор без @Lazy, машину греет Spring"
expect_order "$out" "машину отдали уже прогретой" "Машина: прогрета" ", эспрессо, зерна 18 г" "Started StoykaApplication"
expect_not_contains "$out" "вода холодная" "холодных чашек нет"

section "Часть 4: опечатку в имени метода находит запуск"
v=$(make_variant typo)
sed -i '0,/"warmUp"/s//"warmup"/' "$v/$PKG/StoykaConfig.java"
out=$(run_variant "$v" "$APP"); code=$?
expect_failed "$code" "initMethod с опечаткой"
expect_contains "$out" "Could not find an init method named 'warmup' on bean with name 'coffeeMachine'" "текст из статьи"

section "Часть 4: Practice собирает машину без Spring — греет и промывает её сама"
out=$(run_variant "$(make_variant practice)" example.stoyka.Practice); code=$?
expect_ok "$code" "Practice"
expect_order "$out" "прогрели, сварили, промыли" "Машина: прогрета" ", капучино, зерна 18 г" "Машина: промыта"
expect_not_contains "$out" "вода холодная" "капучино горячий"
v=$(make_variant practice-cold)
sed -i -e '/machine.warmUp();/d' -e '/machine.rinse();/d' "$v/$PKG/Practice.java"
expect_contains "$(run_variant "$v" example.stoyka.Practice)" ", капучино, зерна 18 г, вода холодная" "без warmUp() греть некому"

section "Часть 4: Ctrl+C прощается с машинами, снятие силой — нет"
v=$(make_variant all-day)
set_main "$v" <<JAVA
$RUN
        System.out.println("Дверь открыта");
        Thread.sleep(120_000);
JAVA
build_variant "$v"
set -m                                                   # иначе фоновая программа не увидит Ctrl+C
for signal in INT KILL; do
    java "${UTF8[@]}" -cp "$v/out:$LIB" "$APP" >"$v/$signal.log" 2>&1 &
    pid=$!
    for ((i = 0; i < 240; i++)); do
        grep -qs "Дверь открыта" "$v/$signal.log" && break
        sleep 0.5
    done
    kill -s "$signal" "$pid"
    wait "$pid" 2>/dev/null
done
set +m
expect_count "$(cat "$v/INT.log")" "Машина: промыта" 2 "Ctrl+C: обе машины промыты"
expect_contains "$(cat "$v/KILL.log")" "Дверь открыта" "снятая силой успела открыться"
expect_not_contains "$(cat "$v/KILL.log")" "Машина: промыта" "снята силой: машины не промыл никто"

section "Часть 4: срок на прощание"
v=$(make_variant farewell)
sed -i 's/^        hot = false;$/&\n        try { Thread.sleep(2000); } catch (InterruptedException e) { return; }/' "$v/$VENDOR/CoffeeMachine.java"
cat > "$v/$PKG/Finisher.java" <<'JAVA'
package example.stoyka;

import org.springframework.context.SmartLifecycle;
import org.springframework.stereotype.Component;

/** Служба, которая при остановке доделывает начатое в своём потоке: шесть секунд. */
@Component
public class Finisher implements SmartLifecycle {

    private volatile boolean running;

    @Override
    public void start() {
        running = true;
    }

    @Override
    public void stop() {
        throw new IllegalStateException("здесь останавливают с ответом");
    }

    @Override
    public void stop(Runnable done) {
        Thread worker = new Thread(() -> {
            try {
                Thread.sleep(6000);
            } catch (InterruptedException e) {
                return;
            }
            running = false;
            System.out.println("служба: доделала");
            done.run();
        });
        worker.setDaemon(true);
        worker.start();
    }

    @Override
    public boolean isRunning() {
        return running;
    }
}
JAVA
set_main "$v" <<JAVA
        var context = SpringApplication.run(StoykaApplication.class, args);
        long start = System.nanoTime();
        context.close();
        System.out.println("закрывалось секунд: " + (System.nanoTime() - start) / 1_000_000_000);
JAVA
first_line "$v" "spring.lifecycle.timeout-per-shutdown-phase: 45s"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "срок 45s"
expect_order "$out" "службу дождались, потом промыли" "служба: доделала" "Машина: промыта" "закрывалось секунд:"
expect_regex "$out" '^закрывалось секунд: ([89]|[12][0-9])$' "6 секунд службы и две промывки по 2, а не 45"
sed -i 's/^spring.lifecycle.timeout-per-shutdown-phase: 45s$/spring.lifecycle.timeout-per-shutdown-phase: 1s/' "$v/$YML"
out=$(run_variant "$v" "$APP"); code=$?
expect_ok "$code" "срок 1s"
expect_order "$out" "службу не дождались, а промывку дождались" "Машина: прогрета" "Машина: промыта" "закрывалось секунд:"
expect_not_contains "$(sed '/Машина: промыта/,$d' <<<"$out")" "служба: доделала" "срок вышел раньше, чем служба доделала"
