# Статья Б5 «Профиль для теста: число, которое не меняется» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# Сам PortionTest уже прогнал mvn verify; здесь — первая версия теста без профиля (зелёная при 18 и красная при 19),
# тест с профилем при 19 в общем файле, граммы в коде, заслонённый application.yml и запуски программы со словами.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka
YML=src/main/resources/application.yml
TEST=src/test/java/example/stoyka/PortionTest.java
TEST_YML=src/test/resources/application-test.yml

# Вывод Maven: in_maven <папка> <цель>
in_maven() { (cd "$1" && mvn -B -ntp "$2" 2>&1); }

# Первая версия теста из части 1: без слова запуска, ждёт 18 граммов
first_version() {
    sed -i -e '/ActiveProfiles/d' -e 's/зерна 15 г/зерна 18 г/' "$1/$TEST"
    rm "${1:?}/$TEST_YML"
}

section "mvn verify: два теста зелёные, файл теста в программу не попал"
expect_file "$JAR"
expect_contains "$(cat target/surefire-reports/example.stoyka.PortionTest.txt)" "Tests run: 1, Failures: 0, Errors: 0" "PortionTest"
names=$(jar tf "$JAR")
expect_contains "$names" "BOOT-INF/classes/application.yml" "общий файл — в .jar"
expect_not_contains "$names" "application-test.yml" "файла теста в .jar нет"
expect_not_contains "$names" "PortionTest" "теста в .jar нет"

section "Часть 1: тест без профиля, в файле 18 — проходит"
v=$(make_variant first-18)
first_version "$v"
out=$(in_maven "$v" test); code=$?
expect_ok "$code" "в файле 18, тест ждёт 18"
expect_regex "$out" 'Tests run: 2, Failures: 0, Errors: 0, Skipped: 0$' "итог двух тестов"

section "Часть 1: тот же тест, в файле 19 — падает, и новой программы нет"
v=$(make_variant first-19)
first_version "$v"
sed -i 's/^  grams: 18$/  grams: 19/' "$v/$YML"
out=$(in_maven "$v" package); code=$?
expect_failed "$code" "в файле 19, тест ждёт 18"
expect_regex "$out" '^  "Машина: [0-9]{2}:[0-9]{2}, латте, зерна 19 г"$' "что пришло"
expect_contains "$out" 'to end with:' "AssertJ говорит, чего ждал"
expect_contains "$out" '  "зерна 18 г"' "чего ждали"
if [ -f "$v/$JAR" ]; then fail "тест упал, а .jar собран"; else pass "тест упал — .jar не собран"; fi
show "$(grep -m 1 -A 4 'Expecting actual:' <<<"$out")"

section "Часть 2: тест со словом test, в общем файле 19 — проходит"
v=$(make_variant profile-19)
sed -i 's/^  grams: 18$/  grams: 19/' "$v/$YML"
out=$(in_maven "$v" test); code=$?
expect_ok "$code" "в общем файле 19, у теста 15"
expect_contains "$out" 'The following 1 profile is active: "test"' "слово в логе теста"

section "Часть 2: граммы вписали обратно в код — тест падает"
v=$(make_variant grams-in-code)
sed -i 's/new CoffeeMachine(clock, grams)/new CoffeeMachine(clock, 18)/' "$v/$PKG/StoykaConfig.java"
out=$(in_maven "$v" test); code=$?
expect_failed "$code" "число в коде"
expect_contains "$out" '  "зерна 15 г"' "тест ждал своё число"

section "Часть 2: application.yml в папке тестов заслоняет настоящий"
v=$(make_variant shadow)
mv "$v/$TEST_YML" "$v/src/test/resources/application.yml"
cat > "$v/$TEST" <<'JAVA'
package example.stoyka;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.core.env.Environment;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
class PortionTest {

    @Autowired
    Environment settings;

    @Test
    void seesOnlyTheFileOfTests() {
        assertThat(settings.getProperty("machine.grams")).isEqualTo("15");
        assertThat(settings.getProperty("cafe.name")).isNull();
        assertThat(settings.getProperty("receipt.header")).isNull();
        assertThat(settings.getProperty("spring.application.name")).isNull();
    }
}
JAVA
out=$(in_maven "$v" test); code=$?
expect_ok "$code" "граммы — из файла тестов, остальных настроек нет"

section "Часть 3: слова запуска"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "без слов"
expect_contains "$out" 'No active profile set, falling back to 1 default profile: "default"' "строка лога из статьи"
expect_contains "$out" "зерна 18 г" "обычные 18 граммов"
expect_contains "$out" "«Наковальня» ждёт вас снова" "обычный низ чека"
out=$(run_jar "$JAR" --spring.profiles.active=decaf)
expect_contains "$out" 'The following 1 profile is active: "decaf"' "слово decaf"
expect_contains "$out" "зерна 20 г" "граммы — из части для decaf"
expect_contains "$out" "«Наковальня» ждёт вас снова" "чек прежний"
show "$(tail -n 4 <<<"$out")"
out=$(SPRING_PROFILES_ACTIVE=decaf run_jar "$JAR")
expect_contains "$out" "зерна 20 г" "слово — переменной окружения"
out=$(run_jar "$JAR" --spring.profiles.active=decaf,feedback)
expect_contains "$out" "зерна 20 г" "два слова: граммы"
expect_contains "$out" "Напишите нам, что понравилось" "два слова: низ чека"
out=$(run_jar "$JAR" --spring.profiles.active=wednesday)
expect_contains "$out" 'The following 3 profiles are active: "wednesday", "decaf", "feedback"' "группа: одно слово — три профиля"
expect_contains "$out" "зерна 20 г" "группа: граммы"
expect_contains "$out" "Напишите нам, что понравилось" "группа: низ чека"
show "$(tail -n 4 <<<"$out")"

section "Часть 3: default и include"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"
# Запустить собранные классы с настройками варианта: with_yml <папка варианта> [аргументы]
with_yml() {
    local dir=$1
    shift
    mkdir -p "$dir/out"
    cp -r target/classes/. "$dir/out/"
    cp "$dir/$YML" "$dir/out/application.yml"
    java "${UTF8[@]}" -cp "$dir/out:$LIB" example.stoyka.StoykaApplication "$@" 2>&1
}
v=$(make_variant default-part)
printf -- '---\nspring.config.activate.on-profile: default\n\nreceipt:\n  footer: Слов не назвали\n' >> "$v/$YML"
expect_contains "$(with_yml "$v")" "Слов не назвали" "без слов действует часть для default"
v=$(make_variant include)
sed -i 's/^  profiles:$/  profiles:\n    include: feedback/' "$v/$YML"
out=$(with_yml "$v")
expect_contains "$out" 'The following 1 profile is active: "feedback"' "include: без слов — feedback"
out=$(with_yml "$v" --spring.profiles.active=decaf)
expect_contains "$out" "зерна 20 г" "include: названное слово действует"
expect_contains "$out" "Напишите нам, что понравилось" "include: добавленное слово тоже"

section "Часть 3: @Profile над классом"
v=$(make_variant profile-bean)
cat > "$v/$PKG/GuestBook.java" <<'JAVA'
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

@Component
@Profile("feedback")
public class GuestBook {

    public static void main(String[] args) {
        System.out.println("книга отзывов: "
                + SpringApplication.run(StoykaApplication.class, args).containsBean("guestBook"));
    }
}
JAVA
mkdir -p "$v/out"
mapfile -t files < <(find "$v/src/main/java" -name '*.java')
javac -parameters -encoding UTF-8 -cp "$LIB" -d "$v/out" "${files[@]}"
cp "$v/$YML" "$v/out/"
expect_contains "$(java "${UTF8[@]}" -cp "$v/out:$LIB" example.stoyka.GuestBook 2>&1)" "книга отзывов: false" "без слова бина нет"
expect_contains "$(java "${UTF8[@]}" -cp "$v/out:$LIB" example.stoyka.GuestBook --spring.profiles.active=feedback 2>&1)" "книга отзывов: true" "со словом feedback бин есть"
