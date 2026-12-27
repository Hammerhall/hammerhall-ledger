# Статья Б2 «Как сделать бином чужой класс» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# «Что будет, если…» — варианты: без бина часов, стоячие часы, часы компьютера в UTC, @Import кофемашины,
# имена бинов, чужая конфигурация и класс во внутреннем пакете. Варианты собирает javac: библиотеки — из готового .jar.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka
STAMP='[0-9]{2}\.[0-9]{2}\.[0-9]{4} [0-9]{2}:[0-9]{2}'

section "Сборка дала один .jar"
expect_file "$JAR"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"

# Собрать вариант javac и запустить: run_variant <папка> <класс> [ключи java]
run_variant() {
    local dir=$1 cls=$2 out="$1/out" files
    shift 2
    mkdir -p "$out"
    mapfile -t files < <(find "$dir/src/main/java" -name '*.java')
    javac -parameters -encoding UTF-8 -cp "$LIB" -d "$out" "${files[@]}" || return 99
    java "${UTF8[@]}" "$@" -cp "$out:$LIB" "$cls" 2>&1
}

section "Касса ставит на чек время, машина и кофемолка работают"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "java -jar"
expect_regex "$out" "^Касса: латте — 250 ₽, чек пробит $STAMP\$" "чек с датой и временем"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, латте, зерна 18 г$' "машина: 18 граммов"
expect_regex "$out" '^Кофемолка: [0-9]{2}:[0-9]{2}, смолото 18 г$' "кофемолка"
show "$(tail -n 3 <<<"$out")"

section "Часть 1: касса просит часы, а бина часов нет"
v=$(make_variant no-clock)
sed -i -e '/^@Configuration$/d' -e '/^@Import/d' "$v/$PKG/StoykaConfig.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "запуск без часов"
expect_contains "$out" "Parameter 2 of constructor in example.stoyka.CashBox required a bean of type 'java.time.Clock' that could not be found." "текст из статьи"

section "Часть 1: часы компьютера на сервере в UTC отстают от московских на три часа"
v=$(make_variant utc-server)
sed -i 's|Clock.system(ZoneId.of("Europe/Moscow"))|Clock.fixed(java.time.Instant.parse("2026-12-25T22:19:00Z"), ZoneId.systemDefault())|' "$v/$PKG/StoykaConfig.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication -Duser.timezone=UTC); code=$?
expect_ok "$code" "пояс компьютера — UTC"
expect_contains "$out" "чек пробит 25.12.2026 22:19" "вчерашнее число"
out=$(run_variant "$v" example.stoyka.StoykaApplication -Duser.timezone=Europe/Moscow)
expect_contains "$out" "чек пробит 26.12.2026 01:19" "тот же миг по-московски"

section "Часть 2: одна строка в конфигурации — и время другое у всех"
v=$(make_variant fixed-clock)
sed -i 's|Clock.system(ZoneId.of("Europe/Moscow"))|Clock.fixed(java.time.Instant.parse("2026-12-26T05:40:00Z"), ZoneId.of("Europe/Moscow"))|' "$v/$PKG/StoykaConfig.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "стоячие часы"
expect_contains "$out" "Касса: латте — 250 ₽, чек пробит 26.12.2026 08:40" "касса"
expect_contains "$out" "Машина: 08:40, латте, зерна 18 г" "машина"
expect_contains "$out" "Кофемолка: 08:40, смолото 18 г" "кофемолка"
show "$(tail -n 3 <<<"$out")"

section "Части 2 и 3: имена бинов, внутренний пакет, чужая конфигурация через @Import"
v=$(make_variant names)
mkdir -p "$v/$PKG/report"
cat > "$v/$PKG/report/DayReport.java" <<'JAVA'
package example.stoyka.report;

import org.springframework.stereotype.Component;

@Component("eveningReport")
public class DayReport {
}
JAVA
cat > "$v/src/main/java/vendor/coffee/VendorConfig.java" <<'JAVA'
package vendor.coffee;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class VendorConfig {

    @Bean("descaler")
    public StringBuilder cleaning() {
        return new StringBuilder("средство от накипи");
    }
}
JAVA
sed -i 's/@Import(Grinder.class)/@Import({Grinder.class, vendor.coffee.VendorConfig.class})/' "$v/$PKG/StoykaConfig.java"
cat > "$v/$PKG/Names.java" <<'JAVA'
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.context.ApplicationContext;

public class Names {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);
        for (String name : new String[] {"clock", "coffeeMachine", "cashBox", "stopList",
                "vendor.coffee.Grinder", "eveningReport", "descaler"}) {
            System.out.println("ИМЯ " + name + ": " + context.containsBean(name));
        }
        System.out.println("часов: " + context.getBeansOfType(java.time.Clock.class).size());
    }
}
JAVA
out=$(run_variant "$v" example.stoyka.Names); code=$?
expect_ok "$code" "имена"
for name in clock coffeeMachine cashBox stopList vendor.coffee.Grinder eveningReport descaler; do
    expect_contains "$out" "ИМЯ $name: true" "бин $name на месте"
done
expect_contains "$out" "часов: 1" "часы одни"

section "Часть 3: @ComponentScan включает поиск и без @SpringBootApplication"
cat > "$v/$PKG/OnlyScan.java" <<'JAVA'
package example.stoyka;

import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.context.annotation.ComponentScan;
import org.springframework.context.annotation.Configuration;

public class OnlyScan {

    @Configuration
    static class NoScan {
    }

    @Configuration
    @ComponentScan
    static class WithScan {
    }

    public static void main(String[] args) {
        for (Class<?> config : new Class<?>[] {NoScan.class, WithScan.class}) {
            try (var context = new AnnotationConfigApplicationContext(config)) {
                System.out.println(config.getSimpleName() + ": касса есть — " + context.containsBean("cashBox"));
            }
        }
    }
}
JAVA
out=$(run_variant "$v" example.stoyka.OnlyScan); code=$?
expect_ok "$code" "голый контейнер"
expect_contains "$out" "NoScan: касса есть — false" "без @ComponentScan классов не ищут"
expect_contains "$out" "WithScan: касса есть — true" "с @ComponentScan касса нашлась"

section "Часть 3: @Import кофемашины — числу взяться неоткуда"
v=$(make_variant import-machine)
python3 - "$v/$PKG/StoykaConfig.java" <<'PY'
import sys
from pathlib import Path

file = Path(sys.argv[1])
text = file.read_text(encoding="utf-8").replace("@Import(Grinder.class)", "@Import({Grinder.class, CoffeeMachine.class})")
file.write_text(text[:text.index("    @Bean\n    public CoffeeMachine")] + "}\n", encoding="utf-8")
PY
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "@Import(CoffeeMachine.class)"
expect_contains "$out" "Parameter 1 of constructor in vendor.coffee.CoffeeMachine required a bean of type 'int' that could not be found." "текст из статьи"
