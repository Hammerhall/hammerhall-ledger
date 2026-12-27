# Статья Б1 «Кто создаёт объекты, если не ты» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
# «Что будет, если…» — варианты: сборка руками с двумя стоп-листами и с одним, говорящие конструкторы,
# Menu без @Component, стоп-лист в соседнем пакете. Варианты собирает javac: библиотеки — из готового .jar, без Maven.

JAR=target/stoyka-0.0.1-SNAPSHOT.jar
PKG=src/main/java/example/stoyka

section "Сборка дала один .jar"
expect_file "$JAR"
mkdir -p target/unpacked
(cd target/unpacked && jar xf "../stoyka-0.0.1-SNAPSHOT.jar" BOOT-INF/lib)
LIB="$PWD/target/unpacked/BOOT-INF/lib/*"

# Собрать вариант javac и запустить класс: run_variant <папка> <класс>
run_variant() {
    local out="$1/out" files
    mkdir -p "$out"
    mapfile -t files < <(find "$1/src/main/java" -name '*.java')
    javac -parameters -encoding UTF-8 -cp "$LIB" -d "$out" "${files[@]}" || return 99
    java "${UTF8[@]}" -cp "$out:$LIB" "$2" 2>&1
}

section "Программа собрана Spring: стоп-лист один, касса круассан не продаёт"
out=$(run_jar "$JAR"); code=$?
expect_ok "$code" "java -jar"
expect_contains "$out" "Started StoykaApplication in" "Boot поднялся"
expect_contains "$out" "Экран: круассан — сегодня нет" "экран"
expect_contains "$out" "Касса: круассан — не продаём" "касса отказала"
expect_contains "$out" "Касса: латте — 250 ₽, чек пробит" "латте продан"
expect_not_contains "$out" "Tomcat" "веб-сервера нет: программа сделала дело и завершилась"
show "$(tail -n 3 <<<"$out")"

section "Часть 1: касса завела свой стоп-лист — продаёт круассан, которого нет"
v=$(make_variant hand-two-lists)
sed -i -e '/^@Component$/d' -e '/^import org.springframework/d' "$v/$PKG"/{Menu,StopList,MenuBoard}.java
rm "${v:?}/$PKG/StoykaApplication.java"
cat > "$v/$PKG/CashBox.java" <<'JAVA'
package example.stoyka;

public class CashBox {

    private final Menu menu = new Menu();
    private final StopList stopList = new StopList();

    public String sell(String name) {
        if (stopList.contains(name)) {
            return "Касса: " + name + " — не продаём";
        }
        return "Касса: " + name + " — " + menu.price(name) + " ₽, чек пробит";
    }
}
JAVA
cat > "$v/$PKG/HandMade.java" <<'JAVA'
package example.stoyka;

public class HandMade {

    public static void main(String[] args) {
        Menu menu = new Menu();
        StopList stopList = new StopList();
        MenuBoard board = new MenuBoard(menu, stopList);
        CashBox cashBox = new CashBox();

        stopList.add("круассан");
        System.out.println(board.line("круассан"));
        System.out.println(cashBox.sell("круассан"));
    }
}
JAVA
out=$(run_variant "$v" example.stoyka.HandMade); code=$?
expect_ok "$code" "HandMade с двумя стоп-листами"
expect_contains "$out" "Экран: круассан — сегодня нет" "экран верен"
expect_contains "$out" "Касса: круассан — 180 ₽, чек пробит" "касса продала то, чего нет"
show "$out"

section "Часть 1: касса просит стоп-лист в конструкторе — один на двоих"
h=$(make_variant hand-one-list)
sed -i -e '/^@Component$/d' -e '/^import org.springframework/d' "$h/$PKG"/{Menu,StopList,MenuBoard,CashBox}.java
rm "${h:?}/$PKG/StoykaApplication.java"
sed 's/new CashBox()/new CashBox(menu, stopList)/' "$v/$PKG/HandMade.java" > "$h/$PKG/HandMade.java"
out=$(run_variant "$h" example.stoyka.HandMade); code=$?
expect_ok "$code" "HandMade с одним стоп-листом"
expect_contains "$out" "Касса: круассан — не продаём" "касса отказала"
show "$out"

section "Часть 2: бины появляются при запуске, по одному, раньше кода main"
v=$(make_variant loud)
python3 - "$v/$PKG" <<'PY'
import sys
from pathlib import Path

pkg = Path(sys.argv[1])
for name in ("Menu", "StopList"):
    file = pkg / f"{name}.java"
    text = file.read_text(encoding="utf-8").rstrip()
    say = f'\n    public {name}() {{\n        System.out.println("создан {name}");\n    }}\n}}\n'
    file.write_text(text[:-1] + say, encoding="utf-8")
for name in ("MenuBoard", "CashBox"):
    file = pkg / f"{name}.java"
    line = "        this.stopList = stopList;\n"
    say = f'        System.out.println("создан {name}");\n'
    file.write_text(file.read_text(encoding="utf-8").replace(line, line + say), encoding="utf-8")
file = pkg / "StoykaApplication.java"
line = "        StopList stopList = context"
text = file.read_text(encoding="utf-8")
file.write_text(text.replace(line, '        System.out.println("дальше мой код");\n' + line), encoding="utf-8")
PY
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_ok "$code" "говорящие конструкторы"
short=$(grep -oE '^создан .*|^дальше мой код|Started StoykaApplication' <<<"$out")
expected=$'создан Menu\nсоздан StopList\nсоздан CashBox\nсоздан MenuBoard\nStarted StoykaApplication\nдальше мой код'
if [ "$short" = "$expected" ]; then pass "порядок строк — как в статье"; else fail "порядок строк другой"; fi
show "$short"

section "Часть 3: Menu без @Component — приложение не запускается"
v=$(make_variant no-component)
sed -i '/^@Component$/d' "$v/$PKG/Menu.java"
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "запуск без пометки"
expect_contains "$out" "APPLICATION FAILED TO START" "заголовок блока"
expect_contains "$out" "Parameter 0 of constructor in example.stoyka.CashBox required a bean of type 'example.stoyka.Menu' that could not be found." "текст из статьи"
expect_contains "$out" "Consider defining a bean of type 'example.stoyka.Menu' in your configuration." "совет из статьи"
show "$(sed -n '/APPLICATION FAILED TO START/,$p' <<<"$out")"

section "Часть 3: помеченный класс в соседнем пакете example.tools Spring не видит"
v=$(make_variant next-door)
mkdir -p "$v/src/main/java/example/tools"
sed 's/^package example.stoyka;/package example.tools;/' "$v/$PKG/StopList.java" > "$v/src/main/java/example/tools/StopList.java"
rm "${v:?}/$PKG/StopList.java"
sed -i 's/^package example.stoyka;/package example.stoyka;\n\nimport example.tools.StopList;/' "$v/$PKG"/{MenuBoard,CashBox,StoykaApplication}.java
out=$(run_variant "$v" example.stoyka.StoykaApplication); code=$?
expect_failed "$code" "стоп-лист в соседнем пакете"
expect_contains "$out" "required a bean of type 'example.tools.StopList' that could not be found." "бина нет, хотя пометка на месте"
