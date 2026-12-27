# Статья Б3 «Две кофемашины: какую получит бариста» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# «Что будет, если…» — варианты: машина одна, машин две без имени, никто не просит, одно имя, опечатка,
# два конструктора без пометки, пустой конструктор. Варианты собирает javac: библиотеки — из готового .jar.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka

section "Сборка дала один .jar"
expect_file "$JAR"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"

# Собрать вариант javac и запустить: run_variant <папка> <класс>
run_variant() {
    local out="$1/out" files
    mkdir -p "$out"
    mapfile -t files < <(find "$1/src/main/java" -name '*.java')
    javac -parameters -encoding UTF-8 -cp "$LIB" -d "$out" "${files[@]}" || return 99
    java "${UTF8[@]}" -cp "$out:$LIB" "$2" 2>&1
}

# Бариста из начала статьи: одна машина, один конструктор. simple_barista <папка> <параметр конструктора>
simple_barista() {
    cat > "$1/$PKG/Barista.java" <<JAVA
package example.stoyka;

import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Component;
import vendor.coffee.CoffeeMachine;

@Component
public class Barista {

    private final CoffeeMachine machine;

    public Barista($2 machine) {
        this.machine = machine;
    }

    public String make(String drink) {
        return machine.brew(drink);
    }
}
JAVA
    sed -i '/fillThermos/d' "$1/$PKG/StoykaApplication.java"
}

section "Обе машины заняты своим делом"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "java -jar"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, латте, зерна 18 г$' "латте — на первой машине"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, чёрный кофе, зерна 60 г$' "термос — на капельной"
show "$(tail -n 4 <<<"$out")"

section "Часть 1: машина одна — бариста просит её без имени"
v=$(make_variant one-machine)
simple_barista "$v" "CoffeeMachine"
python3 - "$v/$PKG/StoykaConfig.java" <<'PY'
import sys
from pathlib import Path

file = Path(sys.argv[1])
text = file.read_text(encoding="utf-8")
file.write_text(text[:text.index("    @Bean\n    public CoffeeMachine dripMachine")].rstrip() + "\n}\n", encoding="utf-8")
PY
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "одна машина"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, латте, зерна 18 г$' "латте сварен"

section "Часть 1: машин две, бариста просит одну — приложение не запускается и называет обе"
v=$(make_variant two-machines)
simple_barista "$v" "CoffeeMachine"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "две машины без имени"
expect_contains "$out" "Parameter 0 of constructor in example.stoyka.Barista required a single bean, but 2 were found:" "текст из статьи"
expect_contains "$out" "- coffeeMachine: defined by method 'coffeeMachine' in class path resource [example/stoyka/StoykaConfig.class]" "первая названа"
expect_contains "$out" "- dripMachine: defined by method 'dripMachine' in class path resource [example/stoyka/StoykaConfig.class]" "вторая названа"
expect_contains "$out" "Consider marking one of the beans as @Primary, updating the consumer to accept multiple beans, or using @Qualifier to identify the bean that should be consumed" "три совета"
expect_contains "$out" "'-parameters' flag" "строки про флаг компилятора, о которых предупреждает статья"
show "$(sed -n '/APPLICATION FAILED TO START/,$p' <<<"$out")"

section "Часть 1: машин две, никто их не просит — приложение запускается"
v=$(make_variant nobody-asks)
rm "${v:?}/$PKG/Barista.java" "${v:?}/$PKG/Practice.java"
sed -i '/[Bb]arista/d' "$v/$PKG/StoykaApplication.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "две машины, просьбы нет"
expect_contains "$out" "Started StoykaApplication in" "Boot поднялся"

section "Часть 2: @Qualifier называет машину по имени"
v=$(make_variant one-name)
simple_barista "$v" '@Qualifier("coffeeMachine") CoffeeMachine'
rm "${v:?}/$PKG/Practice.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "имя названо"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, латте, зерна 18 г$' "латте снова на 18 граммах"

section "Часть 2: опечатку в имени видно при запуске, а не при сборке"
v=$(make_variant typo)
sed -i 's/@Qualifier("dripMachine")/@Qualifier("dripMashine")/' "$v/$PKG/Barista.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
if [ "$code" -eq 99 ]; then fail "компилятор не пропустил опечатку"; else pass "компилятор опечатки не заметил"; fi
expect_failed "$code" "запуск с опечаткой"
expect_contains "$out" "Parameter 1 of constructor in example.stoyka.Barista required a bean of type 'vendor.coffee.CoffeeMachine' that could not be found." "текст из статьи"
expect_contains "$out" '- @org.springframework.beans.factory.annotation.Qualifier("dripMashine")' "ошибка показывает имя"

section "Часть 3: Practice работает без Spring на одной машине"
out=$(run_variant "$(make_variant practice)" example.stoyka.Practice); code=$?
expect_ok "$code" "Practice"
expect_regex "$out" '^Машина: [0-9]{2}:[0-9]{2}, капучино, зерна 18 г$' "капучино на единственной машине"
expect_not_contains "$out" "Spring Boot" "контейнер не поднимался"
show "$out"

section "Часть 3: два конструктора без @Autowired — нет пустого, приложение падает"
v=$(make_variant no-autowired)
sed -i '/^    @Autowired$/d' "$v/$PKG/Barista.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "пометки нет"
expect_contains "$out" "Failed to instantiate [example.stoyka.Barista]: No default constructor found" "текст из статьи"
expect_not_contains "$out" "APPLICATION FAILED TO START" "блока с Description в этот раз нет"

section "Часть 3: среди двух конструкторов есть пустой — Spring молча берёт его"
v=$(make_variant empty-constructor)
rm "${v:?}/$PKG/Practice.java"
python3 - "$v/$PKG/Barista.java" <<'PY'
import sys
from pathlib import Path

file = Path(sys.argv[1])
text = file.read_text(encoding="utf-8").replace("    @Autowired\n", "")
old = "    public Barista(CoffeeMachine only) {\n        this(only, only);\n"
new = ("    public Barista() {\n        this(new CoffeeMachine(java.time.Clock.systemUTC(), 7),"
       " new CoffeeMachine(java.time.Clock.systemUTC(), 7));\n")
if text.count(old) != 1:
    sys.exit("конструктор с одной машиной не найден")
file.write_text(text.replace(old, new), encoding="utf-8")
PY
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "пустой конструктор"
expect_regex "$out" 'латте, зерна 7 г$' "машина у бариста своя, а не из приложения"
