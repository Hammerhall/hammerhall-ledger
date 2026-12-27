# Статья Б4 «Первая настройка: сколько граммов на порцию» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# «Что будет, если…» — варианты: число в файле другое, настройки нет, нет пробела, табуляция, два файла настроек,
# забытый args, запись без @ConfigurationPropertiesScan и с @Component. Варианты собирает javac: библиотеки — из готового .jar.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka
YML=src/main/resources/application.yml
APP=example.stoyka.StoykaApplication

section "Сборка дала один .jar, внутри него — application.yml"
expect_file "$JAR"
names=$(jar tf "$JAR")
expect_contains "$names" "BOOT-INF/classes/application.yml" "файл настроек лежит в программе"
expect_not_contains "$names" "application.properties" "старого файла нет"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"

# Собрать вариант javac, положить рядом его настройки и запустить: run_variant <папка> [аргументы программы]
run_variant() {
    local dir=$1 out="$1/out" files
    shift
    mkdir -p "$out"
    mapfile -t files < <(find "$dir/src/main/java" -name '*.java')
    javac -parameters -encoding UTF-8 -cp "$LIB" -d "$out" "${files[@]}" || return 99
    cp -r "$dir/src/main/resources/." "$out/"
    java "${UTF8[@]}" -cp "$out:$LIB" "$APP" "$@" 2>&1
}

section "Части 1 и 3: число — из файла, чек — из раздела receipt"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "java -jar"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, латте, зерна 18 г$' "18 граммов из файла"
expect_regex "$out" '^Кофейня «Наковальня»$' "верх чека: название подставлено"
expect_regex "$out" '^Касса: латте — 250 ₽, чек пробит [0-9]{2}\.[0-9]{2}\.[0-9]{4} [0-9]{2}:[0-9]{2}$' "строка кассы"
expect_regex "$out" '^«Наковальня» ждёт вас снова$' "низ чека: название подставлено"
expect_regex "$out" '^[^ ]+ +INFO ' "уровень строки лога — сразу после времени"
show "$(tail -n 4 <<<"$out")"

section "Часть 2: аргумент сильнее переменной, переменная сильнее файла"
out=$(run_jar "$JAR" --machine.grams=20)
expect_contains "$out" "зерна 20 г" "файл 18, аргумент 20 → 20"
out=$(MACHINE_GRAMS=19 run_jar "$JAR")
expect_contains "$out" "зерна 19 г" "файл 18, переменная 19 → 19"
out=$(MACHINE_GRAMS=19 run_jar "$JAR" --machine.grams=20)
expect_contains "$out" "зерна 20 г" "файл 18, переменная 19, аргумент 20 → 20"

section "Часть 3: cafe.name поменяли в одном месте — изменились обе строки чека"
out=$(run_jar "$JAR" --cafe.name=Zarya)
expect_contains "$out" "Кофейня «Zarya»" "верх чека"
expect_contains "$out" "«Zarya» ждёт вас снова" "низ чека"

section "Часть 4: настройки самого Boot"
out=$(run_jar "$JAR" --logging.level.root=warn); code=$?
expect_ok "$code" "logging.level.root=warn"
expect_not_contains "$out" " INFO " "строк INFO нет"
expect_contains "$out" ":: Spring Boot ::" "заставка осталась"
expect_contains "$out" "зерна 18 г" "строки программы на месте"
out=$(SPRING_MAIN_BANNERMODE=off run_jar "$JAR" --logging.level.root=warn)
expect_not_contains "$out" ":: Spring Boot ::" "переменная SPRING_MAIN_BANNERMODE убрала заставку"
out=$(run_jar "$JAR" --logging.level.root=warn --logging.level.example.stoyka=info)
expect_contains "$out" "Started StoykaApplication in" "у пакета example.stoyka — свой уровень"

section "Часть 1: число поменяли в файле, классы те же"
v=$(make_variant file-20)
sed -i 's/^  grams: 18$/  grams: 20/' "$v/$YML"
printf '\nspring.main.banner-mode: off\n' >> "$v/$YML"
out=$(run_variant "$v"); code=$?
expect_ok "$code" "в файле 20"
expect_contains "$out" "зерна 20 г" "машина взяла 20"
expect_not_contains "$out" ":: Spring Boot ::" "banner-mode: off в файле убирает заставку"

section "Часть 1: @Value в конструкторе своего класса; тип параметра решает, чем станет текст"
v=$(make_variant own-class)
printf '\nupload:\n  limit: 10MB\n' >> "$v/$YML"
cat > "$v/$PKG/Limit.java" <<'JAVA'
package example.stoyka;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.util.unit.DataSize;

@Component
public class Limit {

    public Limit(@Value("${upload.limit}") DataSize limit, @Value("${upload.limit}") String text) {
        System.out.println("ПРЕДЕЛ " + limit.toBytes() + " из текста " + text);
    }
}
JAVA
out=$(run_variant "$v"); code=$?
expect_ok "$code" "свой класс с настройкой"
expect_contains "$out" "ПРЕДЕЛ 10485760 из текста 10MB" "DataSize прочёл размер, String — текст как есть"

section "Часть 1: настройки нет — приложение не поднимается"
NO_GRAMS="Could not resolve placeholder 'machine.grams' in value \"\${machine.grams}\""
v=$(make_variant no-grams)
sed -i '/^  grams: 18$/d' "$v/$YML"
out=$(run_variant "$v"); code=$?
expect_failed "$code" "строки grams нет"
last=$(grep '^Caused by' <<<"$out" | tail -n 1)
expect_contains "$last" "$NO_GRAMS" "последняя строка Caused by — как в статье"
show "$last"
v=$(make_variant no-space)
sed -i 's/^  grams: 18$/  grams:18/' "$v/$YML"
out=$(run_variant "$v"); code=$?
expect_failed "$code" "нет пробела после двоеточия"
expect_contains "$out" "$NO_GRAMS" "та же ошибка"
v=$(make_variant tab)
sed -i 's/^  grams: 18$/\tgrams: 18/' "$v/$YML"
out=$(run_variant "$v"); code=$?
expect_failed "$code" "табуляция вместо пробелов"
expect_contains "$out" "found character '\\t(TAB)'" "YAML не принимает табуляцию"

section "Часть 1: файлов настроек два — сильнее application.properties"
v=$(make_variant two-files)
echo 'machine.grams=25' > "$v/src/main/resources/application.properties"
out=$(run_variant "$v")
expect_contains "$out" "зерна 25 г" "число из application.properties"

section "Часть 2: в run забыли args — аргументов программа не слышит"
v=$(make_variant no-args)
sed -i 's/StoykaApplication.class, args)/StoykaApplication.class)/' "$v/$PKG/StoykaApplication.java"
out=$(run_variant "$v" --machine.grams=20); code=$?
expect_ok "$code" "запуск без args"
expect_contains "$out" "зерна 18 г" "аргумент не услышан, число из файла"

section "Часть 3: запись с настройками, о которой Spring не знает"
v=$(make_variant no-scan)
sed -i '/^@ConfigurationPropertiesScan$/d' "$v/$PKG/StoykaApplication.java"
out=$(run_variant "$v"); code=$?
expect_failed "$code" "нет @ConfigurationPropertiesScan"
expect_contains "$out" "Parameter 0 of constructor in example.stoyka.ReceiptPrinter required a bean of type 'example.stoyka.ReceiptSettings' that could not be found." "текст из статьи"
v=$(make_variant component)
sed -i 's/^@ConfigurationProperties("receipt")$/@org.springframework.stereotype.Component\n&/' "$v/$PKG/ReceiptSettings.java"
out=$(run_variant "$v"); code=$?
expect_failed "$code" "@Component над записью"
expect_contains "$out" "required a bean of type 'java.lang.String' that could not be found." "Spring ищет бин String"
