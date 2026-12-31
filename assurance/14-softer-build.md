# Сборка зелёная, а тесты не шли: `skipTests`, порог и строка в `pom.xml`

> «Когда сборка врёт» · статья 14 · читать минут 25
>
> **Для кого.** В логе `BUILD SUCCESS`, а тесты, оказывается,
> не запускались. Или тебе на ревью пришла правка `pom.xml`. Для частей 1
> и 2 хватит JDK 25, Maven и любого проекта с тестами, для правила
> в части 3 нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Одна строка, с которой сборка зелёная над сломанным
> кодом, и где её искать; почему сделать проверку мягче бывает честно;
> правило, которое сравнивает «было» и «стало» и просит назвать причину.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем сравнивать «было» и «стало»

Две буквы поменялись местами, и ворота перестали замечать файл с паролем.
Тесты поймали опечатку сразу. Потом в `pom.xml` дописали строку, и сборка
снова стала зелёной, хотя опечатка на месте.

Повтори это сам. Открой в песочнице `NoEnvFile.java` и в последнем методе
поменяй `name.equals(".env")` на `name.equals(".evn")`. Песочницы нет —
испорти в своём проекте любую строку, за которой следит тест, только
числа в выводе будут свои. Запусти сборку:

```bash
mvn verify
```

```
…
[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0
…
[ERROR] BUILD FAILURE
…
```

Maven до версии 3.10 ставит перед `BUILD FAILURE` метку `[INFO]`, слова
те же.

Теперь допиши в `pom.xml`, в раздел `<properties>`, одно свойство:

```xml
<!-- фрагмент: pom.xml, внутри <properties> -->
<skipTests>true</skipTests>
```

Код больше не трогай и запусти то же самое:

```bash
mvn verify
```

```
…
[INFO] Tests are skipped.
…
[INFO] BUILD SUCCESS
…
```

Опечатка никуда не делась. Спроси ворота о **лавке** — маленьком
git-репозитории для опытов. Её собирает скрипт `lavka.sh` из статьи 2,
и в ветке `work` там лежит `.env` с паролем. Смотри на строку о нём,
а без песочницы — просто на вывод:

```bash
bash lavka.sh
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
Готово: target/lavka, ветки main и work
зелёное · без файла .env — просмотрено файлов: 3
…
```

Файл с паролем проехал мимо ворот, собранных «успешно».

🔑 Зелёное после смягчённой проверки — уже другое зелёное. Слово в конце
лога прежнее, но раньше оно значило «собралось и работает», а теперь
только «собралось».

Если ты пришёл за одним ответом, вот он. `BUILD SUCCESS` говорит, что
ни один шаг Maven не упал. Шли ли тесты, видно выше: там должно стоять
`Tests run:`. Стоит `Tests are skipped` — их кто-то выключил. Ищи
выключатель в `pom.xml`, в файле `.mvn/maven.config`, в команде, которой
сборку зовёт CI, и в родительском POM. А если нет ни той строки,
ни другой, Maven не нашёл тестов: скажем, класс назвали `MenuProverka`,
а не `MenuTest`.

Песочница пока сломана, вернём её в конце части 1. Строк `import`
в коротких примерах нет, полные файлы — в конце статьи. На Windows
запускай команды в Git Bash.

---

## Часть 1. Одна строка

### Что напечатал Maven

В логе этой сборки меньше сорока строк, и о том, что тесты не шли,
сказано в одной: `Tests are skipped.` Это обычное сообщение,
не предупреждение. В CI такой шаг зелёный, как вчера, и открывать его
лог незачем.

Тесты в Maven запускает плагин **Surefire**. Перед запуском он смотрит
на свойство `skipTests`, и `true` для него значит «собери тесты,
но не запускай». На своей машине так иногда торопятся:
`mvn verify -DskipTests`. Флаг живёт одну команду и касается одного
человека. Строка в `pom.xml` действует на всех и живёт, пока её
не уберут.

### Та же строка в другом файле

Убери `skipTests` из `pom.xml` и запиши его в другое место:

```bash
mkdir -p .mvn
echo "-DskipTests" >.mvn/maven.config
mvn verify
```

```
…
[INFO] Tests are skipped.
…
[INFO] BUILD SUCCESS
…
```

В `.mvn/maven.config` лежат флаги, которые Maven добавляет к каждой своей
команде. Обычно там безобидное: `-T3` или `--fail-at-end`. Папка
начинается с точки, `ls` её не показывает, а `pom.xml` в таком
пул-реквесте не изменился вовсе. Поэтому ищи сразу везде:

```bash
grep -rnE 'skipTests|skipITs|maven\.test\.' pom.xml .mvn .github
```

```
.mvn/maven.config:1:-DskipTests
```

⚠️ У файла менялся формат. С Maven 3.9.0 каждый аргумент стоит на своей
строке, а с 3.9.3 строки с `#` считаются комментариями. Напишешь
`-B -DskipTests` в одну строку — Maven 3.9 остановится
с `Unrecognized maven.config file entries`.

### Что сильнее

Настройка может стоять в нескольких местах, и значения спорят. Страница
Maven об этом файле порядка не называет, поэтому он снят прогоном,
на Maven 3.9.11:

| что спорит | что победило |
|---|---|
| свойство в `pom.xml` и флаг в команде | флаг |
| свойство в `pom.xml` и строка в `maven.config` | строка |
| строка в `maven.config` и флаг в команде | флаг |
| значение внутри `<configuration>` плагина и флаг | значение в плагине |

Отсюда проверка на одну минуту. Попроси тесты вслух:

```bash
mvn verify -DskipTests=false
```

```
…
[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0
…
[ERROR] BUILD FAILURE
…
```

Флаг перебил файл, и опечатка снова видна.

⚠️ С последней строкой таблицы этот приём не сработает. Значение,
записанное прямо в настройке плагина, флагом не заменить: Maven опять
ответит `Tests are skipped.`

### У интеграционных тестов свой выключатель

Тесты с настоящей базой обычно запускает другой плагин, **Failsafe**.
Раньше `skipTests` выключал и его. С версии 3.6.0 это свойство касается
только Surefire, а у Failsafe осталось своё, `skipITs`. Обоих разом
останавливает `maven.test.skip`: с ним тесты даже не компилируются.

⚠️ Версию плагина ты мог и не выбирать. Boot 4.1.4 даёт Failsafe 3.5.6,
а Boot 4.2.1 — уже 3.6.1. После такого обновления прежняя строка
в `pom.xml` выключает не то, что выключала.

### Верни как было

В `NoEnvFile` снова напиши `.env`. Свойства в `pom.xml` уже нет, осталось
убрать файл:

```bash
rm .mvn/maven.config
mvn verify
```

```
…
[INFO] Tests run: 15, Failures: 0, Errors: 0, Skipped: 0
…
[INFO] BUILD SUCCESS
…
```

Проверяй не по последней строке, а по `Tests run`. Последняя была такой
и у сломанной песочницы.

---

## Часть 2. Когда мягче — это честно

### Пять правок

Выключить тесты — самый заметный способ сделать сборку мягче. Вот
он рядом с остальными:

| что поменяли | что видно в логе | когда это по делу |
|---|---|---|
| выключили тесты: `skipTests`, `maven.test.skip` | `Tests are skipped.` | тесты переехали в отдельную задачу CI |
| упавший тест не роняет сборку: `maven.test.failure.ignore` | `There are test failures.`, ниже `BUILD SUCCESS` | сборка собирает отчёты, а судит по ним следующий шаг |
| опустили порог покрытия | ничего нового | удалили старый код, который был покрыт лучше всего |
| добавили исключение | ничего нового | в проекте появился код, который пишет генератор |
| отключили тест: `@Disabled` | `Skipped: 1` | ждём правку в чужой библиотеке, срок известен |

Две строки из пяти в логе не видны совсем. И у каждой в последнем столбце
стоит причина, с которой согласится любой ревьюер.

### Порог, который упал сам

**Покрытие** — доля кода, через которую прошли тесты. Плагин вроде JaCoCo
считает её и роняет сборку, если она ниже **порога**. Число удобно
держать свойством, тогда в настройке плагина остаётся ссылка:

```xml
<!-- фрагмент: настройка JaCoCo; в <properties> лежит <coverage.min>60</coverage.min> -->
<minimum>${coverage.min}%</minimum>
```

Имя `coverage.min` и число 60 выбраны для примера. Теперь представь
проект из двух частей:

| часть | строк | покрыто тестами |
|---|--:|--:|
| старый склад | 1000 | 850 |
| касса | 1000 | 350 |
| вместе | 2000 | 1200 |

Покрыто 1200 строк из 2000, это 60 процентов, и сборка проходит впритык.
Склад удалили вместе с его тестами. Осталась касса, у неё 35 процентов.
Никто не написал ничего плохого, а сборка красная. Порог здесь надо
опустить до 35, иначе старый код останется жить ради цифры.

Точно так же, `60` на `35`, выглядит и другая правка: новый код написали
без тестов, а до выпуска час. В diff их не различить.

### Почему не запретить совсем

Запрет остановит обе правки. Первую останавливать незачем, и команда
скоро выключит такое правило целиком.

Программа видит, что сборка стала мягче, но не знает почему. Поэтому
работу делят. Правило замечает перемену и требует назвать причину вслух,
а годится ли причина, решает человек. Хватит одной строки в описании
пул-реквеста:

```text
Мягче: старый склад удалили вместе с его тестами
```

Её прочтёт ревьюер сегодня и тот, кто через год спросит, откуда взялось
число 35.

---

## Часть 3. Правило `SameStrictness`

### С чем сравнивать

Правило читает настройки сборки дважды: какими они были и какими станут.
«Стало» — это голова ветки, а на GitHub пробное слияние (статья 1).
За «было» надо сходить к коммиту, от которого ветка отошла:

```java
String start = Git.run(request.repo(), "merge-base", request.base(), request.head()).strip();
List<String> poms = poms(request);
Set<String> softer = new LinkedHashSet<>();
for (String pom : poms) {
    Strictness was = read(request.repo(), start, pom);               // когда ветка отошла от main
    Strictness now = read(request.repo(), request.head(), pom);      // что вольют
    softer.addAll(now.softerThan(was));
}
```

* `git merge-base` находит последний общий коммит двух веток;
* `poms` — все файлы `pom.xml` в ветке: в проекте из модулей их много;
* `Strictness` — настройки сборки на одном коммите.

Почему не взять за «было» верхушку `main`? Пока ты писал, порог там могли
поднять до 70. В твоей ветке по-прежнему 60, и правило решит, что опустил
его ты.

Есть и второе следствие. Выключатель, который давно лежит в `main`,
попадёт и в «было», и в «стало». Чужой пул-реквест из-за него
не покраснеет, и это правильно: за старое не должен отвечать тот, кто
меняет цену латте.

### Как читать настройки

`pom.xml` читает разборщик XML, а не `grep`: закомментированный
выключатель он за выключатель не примет. `.mvn/maven.config` — обычные
строки, их раскладывают в карту `flags`: имя и значение. Дальше нужно
знать, кто кого перебьёт:

```java
/** Места, откуда Maven возьмёт значение: настройка плагина сильнее флага, флаг сильнее свойства. */
private List<Setting> find(String name) {
    List<Setting> found = new ArrayList<>();
    for (Element element : elements(name)) {
        boolean inPlugin = element.getParentNode().getNodeName().equals("configuration");
        if (inPlugin || !flags.containsKey(name)) {                      // свойство флаг перебил бы
            found.add(new Setting(value(element.getTextContent().strip()), file));
        }
    }
    if (flags.containsKey(name)) {
        found.add(new Setting(flags.get(name), CONFIG));
    }
    return found;
}
```

Это таблица «Что сильнее» из части 1, записанная кодом. Без неё правило
пропустит такой случай: в `pom.xml` стоит `true`, строка
`-DskipTests=false` в `maven.config` его отменяет, и вот эту строку
удалили. В `pom.xml` не изменилось ни буквы, а тесты больше не идут.

Метод `value` нужен для ссылок: вместо `true` в файле может стоять
`${bystro}`, а само значение — в свойстве с этим именем.

### Что считать смягчением

```java
for (String name : SWITCHES.keySet()) {
    if (off(name).isPresent() && before.off(name).isEmpty()) {       // раньше выключен не был
        found.add(SWITCHES.get(name) + " — " + name + " в " + off(name).get().file());
    }
}
BigDecimal was = before.minimum();
BigDecimal now = minimum();
if (was != null && (now == null || now.compareTo(was) < 0)) {        // сравниваем числа, а не строки
    found.add("порог: " + was + " → " + (now == null ? "нет" : now)
            + " — " + MINIMUM + " в " + (flags.containsKey(MINIMUM) ? CONFIG : file));
}
```

* `SWITCHES` — список выключателей. Их три: `skipTests`,
  `maven.test.skip` и `maven.test.failure.ignore`. Список короткий,
  он для примера, а свой ты допишешь;
* порога не стало вовсе (`now == null`) — это тоже «ниже»;
* третья проверка, на новые исключения, устроена так же: нашли
  `<exclude>`, которого раньше не было, — записали.

Нашлось хоть что-то — правило ищет в описании строку «Мягче: …». Есть
она — ответ зелёный, нет — красный. В обоих случаях он перечисляет, что
изменилось: ревьюеру это нужно и при зелёном.

### Образцы

Главные из шестнадцати:

| что привезли | ответ |
|---|---|
| порог вырос | зелёное |
| порог ниже, причина названа | зелёное, и оно называет «60 → 35» |
| тесты выключены давно, ещё в `main` | зелёное |
| пока писали, порог в `main` подняли | зелёное |
| выключатель стоит в комментарии | зелёное |
| свойство `skipTests` | красное |
| строка в `.mvn/maven.config` | красное |
| порог ниже, и об этом молчат | красное |
| новое исключение | красное |
| `pom.xml` оборван на середине | не проверено |

### Спросить ворота

Возьми остальные файлы из «Примера целиком» и собери ворота. Скрипт
`lavka-myagche.sh` создаст лавку с двумя ветками. В ветке `work` подняли
цену и заодно выключили тесты:

```bash
mvn verify
bash lavka-myagche.sh
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
Готово: target/lavka, ветки main, work и chistka
зелёное · без файла .env — просмотрено файлов: 2
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
красное · строгость сборки — стало мягче, а строки «Мягче: …» в описании нет
  тесты: шли → пропущены — skipTests в pom.xml
Итог: красное
```

В описании сказано про зерно, а в `pom.xml` привезли ещё кое-что.
Во второй ветке, `chistka`, порог опустили, потому что удалили склад,
и автор об этом пишет:

```bash
export PR_TITLE="Убрали старый склад"
export PR_DESCRIPTION="Мягче: старый склад удалили вместе с его тестами"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main chistka
```

```
…
зелёное · строгость сборки — стало мягче, причина названа: старый склад удалили вместе с его тестами
  порог: 60 → 35 — coverage.min в pom.xml
Итог: зелёное
```

Стоит у тебя правило о лицензиях — в итоге будет «не проверено»:
накладной в этой лавке нет.

Правило спрашивает git и не зависит от того, шли ли тесты. Поэтому
в `check.yml` статьи 1 ему хватает последнего шага: пул-реквест выключил
тесты, `mvn verify` позеленел, а ворота всё равно ответят красным.

---

## Часть 4. Чего правило не увидит и чем платим

### Что проедет мимо

* **Проверку, убранную внутри теста.** Стёрли `assertThat` или повесили
  `@Disabled` — `pom.xml` прежний, и правило молчит. Первое видно в diff
  теста, второе — ещё и в логе, по слову `Skipped`. О тестах, которые
  ничего не проверяют, есть
  [отдельная статья](https://hammerhall.io/ledger/testing/5-test-that-checks-nothing).
* **Родительский POM.** Выключатель может прийти вместе с новой версией
  родителя, а в твоём файле сменится только её номер. Команда
  `mvn help:effective-pom` покажет `pom.xml` вместе со всем, что досталось
  от родителя.
* **Команду в CI.** Флаг в workflow сильнее свойства, а правило смотрит
  только два файла сборки. Команду `mvn` в `check.yml` читай глазами.
* **Число мимо свойства.** Правило следит за `coverage.min`. Впишут число
  прямо в `<minimum>`, и свойство останется прежним, хотя уже ничего
  не решает. В diff видно, что ссылка `${coverage.min}` пропала.
* **Другое имя.** Внутри настройки Surefire тот же выключатель зовётся
  иначе: `testFailureIgnore`, а не `maven.test.failure.ignore`. Правило
  ищет по имени, значит, в список нужны оба.

### Чем платим

**Списком.** Его ведут руками. У нового плагина свой выключатель, и пока
его не допишут, правило о нём не знает. Начни с двух строк: `skipITs`,
если у тебя есть Failsafe, и `testFailureIgnore`.

**Лишними вопросами.** `<exclude>` бывает не только у тестов. Spring Boot,
например, так убирает из jar библиотеку, нужную лишь при сборке. Правило
спросит и об этом. Ответ занимает одну строку, поэтому лишний вопрос
здесь дешевле пропуска.

**Доверием к словам.** «Мягче: так надо» правило примет. И строка нужна
одна на весь пул-реквест: объяснили порог, а рядом выключили тесты —
ответ зелёный. Перемены он назовёт обе, так что читай список под
зелёным, а не только цвет.

В маленьком проекте хватит и глаз, если показать им нужное:

```bash
git -C target/lavka diff main...work -- '*pom.xml' .mvn
```

```
…
+        <skipTests>true</skipTests>
…
```

Три точки сравнивают ветку с тем же общим коммитом, что и правило.
А само правило окупается, когда `pom.xml` правят разные люди и боты
и смотреть на каждую правку некому.

---

## Сломай сам

Начни с готовой песочницы: `mvn verify` зелёный, и тесты в нём идут.
После каждой поломки верни всё как было.

**1. Читай один `pom.xml`.** В `SameStrictness`, в методе `read`, вместо
`text(repo, commit, Strictness.CONFIG)` поставь `""` и запусти
`mvn verify`. Покраснеют два образца, оба о втором файле:

```
expected:
  Verdict[color=RED, reason=стало мягче, а строки «Мягче: …» в описании нет
    тесты: шли → пропущены — skipTests в .mvn/maven.config]
 but was:
  Verdict[color=GREEN, reason=не мягче, просмотрено pom.xml: 1]
```

Тесты выключены, а правило докладывает, что просмотрело `pom.xml`. Так
и есть: о втором файле в ответе ни слова.

**2. Сравни порог как строку.** В `softerThan` вместо
`now.compareTo(was) < 0` напиши
`now.toString().compareTo(was.toString()) < 0`:

```
expected:
  Verdict[color=RED, reason=стало мягче, а строки «Мягче: …» в описании нет
    порог: 60 → 9 — coverage.min в pom.xml]
 but was:
  Verdict[color=GREEN, reason=не мягче, просмотрено pom.xml: 1]
```

Строки сравнивают по буквам, а девятка больше шестёрки. Образец
с порогом 35 при этом зелёный, и с ним одним ошибку никто бы не нашёл.

**3. Забудь, что было.** Там же убери из условия
`&& before.off(name).isEmpty()`:

```
expected:
  Verdict[color=GREEN, reason=не мягче, просмотрено pom.xml: 1]
 but was:
  Verdict[color=RED, reason=стало мягче, а строки «Мягче: …» в описании нет
    тесты: шли → пропущены — skipTests в pom.xml]
```

Тесты в этой лавке выключили давно, а отвечать предложили тому, кто
привёз новую цену. После второго такого ответа правило выключат.

Верни всё как было и запусти `mvn verify` ещё раз. Посмотри
на `Tests run`: тестов должно быть столько же, сколько до поломок.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Что обещает `BUILD SUCCESS`, а чего не обещает? По какой строке лога
   видно, что тесты шли?
2. Чем `-DskipTests` в команде отличается от той же строки
   в `.mvn/maven.config`?
3. Тесты пропущены, и `mvn verify -DskipTests=false` не помог. Где искать
   выключатель?
4. Обновили Spring Boot, строку `skipTests` не трогали. Почему
   интеграционные тесты вдруг пошли?
5. Код стал не хуже, а порог покрытия пришлось опустить. Как так вышло?
6. Почему правило просит причину, а не запрещает?
7. За «было» взяли верхушку `main`. Кто покраснеет зря?
8. Правило ответило зелёным. Зачем читать, что написано под ним?

---

## Что дальше

Здесь зелёной была только сборка. Дальше — случай, где зелёное всё:
и тесты, и пул-реквест, а стенд после выкатки не поднялся. В старой
миграции исправили опечатку.

## Первоисточники

* [Maven: Configuring Apache Maven](https://maven.apache.org/configure.html) —
  что такое `.mvn/maven.config` и как менялся его формат;
* [Surefire: Skipping Tests](https://maven.apache.org/surefire/maven-surefire-plugin/examples/skipping-tests.html) —
  `skipTests`, `maven.test.skip` и как выключить тесты по умолчанию;
* [Failsafe: Skipping Tests](https://maven.apache.org/surefire/maven-failsafe-plugin/examples/skipping-tests.html) —
  `skipITs` и что изменилось в 3.6.0;
* [JaCoCo: check](https://www.jacoco.org/jacoco/trunk/doc/check-mojo.html) —
  как задают порог и исключения;
* [Git: merge-base](https://git-scm.com/docs/git-merge-base) —
  какой коммит считается общим.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

Новые файлы — `Strictness`, `SameStrictness` и `lavka-myagche.sh`.
Остальное, кроме `Gate` и `ControlTest`, — как после статьи 2.

```java
// src/main/java/example/vorota/Strictness.java
package example.vorota;

import java.io.IOException;
import java.io.StringReader;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeMap;

import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;
import org.xml.sax.SAXException;

/** Насколько строга сборка на одном коммите: выключатели, порог, исключения. */
final class Strictness {

    static final String CONFIG = ".mvn/maven.config";

    /** Выключатель → что он меняет. Список короткий, он для примера: допиши те, что есть у тебя. */
    private static final Map<String, String> SWITCHES = new TreeMap<>(Map.of(
            "skipTests", "тесты: шли → пропущены",
            "maven.test.skip", "тесты: шли → пропущены",
            "maven.test.failure.ignore", "упавший тест: останавливал сборку → не останавливает"));

    private static final String MINIMUM = "coverage.min";                    // порог; имя своё, для примера

    /** Значение настройки и файл, в котором оно стоит. */
    private record Setting(String value, String file) {
    }

    private final String file;
    private final Document pom;
    private final Map<String, String> flags;

    Strictness(String file, String pom, String config) {
        this.file = file;
        this.pom = parse(file, pom.isEmpty() ? "<project/>" : pom);
        this.flags = flags(config);
    }

    /** Чем эта сборка мягче прежней — строками «было → стало». */
    List<String> softerThan(Strictness before) {
        List<String> found = new ArrayList<>();
        for (String name : SWITCHES.keySet()) {
            if (off(name).isPresent() && before.off(name).isEmpty()) {       // раньше выключен не был
                found.add(SWITCHES.get(name) + " — " + name + " в " + off(name).get().file());
            }
        }
        BigDecimal was = before.minimum();
        BigDecimal now = minimum();
        if (was != null && (now == null || now.compareTo(was) < 0)) {        // сравниваем числа, а не строки
            found.add("порог: " + was + " → " + (now == null ? "нет" : now)
                    + " — " + MINIMUM + " в " + (flags.containsKey(MINIMUM) ? CONFIG : file));
        }
        for (String exclude : excludes()) {
            if (!before.excludes().contains(exclude)) {
                found.add("новое исключение: " + exclude + " в " + file);
            }
        }
        return found;
    }

    /** Где проверку выключили. Ссылка, которую не прочесть, тоже повод спросить. */
    private Optional<Setting> off(String name) {
        return find(name).stream()
                .filter(place -> place.value().equalsIgnoreCase("true") || place.value().startsWith("${"))
                .findFirst();
    }

    private BigDecimal minimum() {
        return find(MINIMUM).stream().map(Strictness::number).min(Comparator.naturalOrder()).orElse(null);
    }

    /** Места, откуда Maven возьмёт значение: настройка плагина сильнее флага, флаг сильнее свойства. */
    private List<Setting> find(String name) {
        List<Setting> found = new ArrayList<>();
        for (Element element : elements(name)) {
            boolean inPlugin = element.getParentNode().getNodeName().equals("configuration");
            if (inPlugin || !flags.containsKey(name)) {                      // свойство флаг перебил бы
                found.add(new Setting(value(element.getTextContent().strip()), file));
            }
        }
        if (flags.containsKey(name)) {
            found.add(new Setting(flags.get(name), CONFIG));
        }
        return found;
    }

    /** Вместо значения бывает ссылка: ${bystro}. Само значение тогда лежит в свойстве с этим именем. */
    private String value(String text) {
        if (!text.startsWith("${")) {
            return text;
        }
        String name = text.substring(2, text.length() - 1);
        String property = elements(name).stream()
                .filter(element -> element.getParentNode().getNodeName().equals("properties"))
                .map(element -> element.getTextContent().strip())
                .findFirst().orElse(text);
        return flags.getOrDefault(name, property);
    }

    private Set<String> excludes() {
        Set<String> found = new LinkedHashSet<>();
        for (Element element : elements("exclude")) {
            found.add(element.getTextContent().strip().replaceAll("\\s+", " "));
        }
        return found;
    }

    private List<Element> elements(String name) {
        NodeList nodes = pom.getElementsByTagName(name);
        List<Element> elements = new ArrayList<>();
        for (int i = 0; i < nodes.getLength(); i++) {
            elements.add((Element) nodes.item(i));
        }
        return elements;
    }

    /** Строки -Dимя и -Dимя=значение. Остальные флаги и комментарии правилу не нужны. */
    private static Map<String, String> flags(String config) {
        Map<String, String> flags = new HashMap<>();
        for (String line : config.lines().map(String::strip).toList()) {
            String[] parts = line.replaceFirst("^(-D|--define)[= ]*", "").split("=", 2);
            flags.put(parts[0].strip(), parts.length == 1 ? "true" : parts[1].strip());
        }
        return flags;
    }

    private static BigDecimal number(Setting setting) {
        try {
            return new BigDecimal(setting.value());
        } catch (NumberFormatException e) {
            throw new IllegalStateException(MINIMUM + " — не число: " + setting.value(), e);
        }
    }

    private static Document parse(String file, String pom) {
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);   // чужой XML
            return factory.newDocumentBuilder().parse(new InputSource(new StringReader(pom)));
        } catch (ParserConfigurationException | SAXException | IOException e) {
            throw new IllegalStateException("не прочитан " + file, e);
        }
    }
}
```

```java
// src/main/java/example/vorota/SameStrictness.java
package example.vorota;

import java.nio.file.Path;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;

/** Сборка не стала мягче, чем была. А если стала, автор сказал об этом в описании. */
public class SameStrictness implements Rule {

    private static final String REASON = "Мягче:";

    @Override
    public String name() {
        return "строгость сборки";
    }

    @Override
    public Verdict check(Request request) {
        if (request.description() == null) {
            return Verdict.notChecked("не передали описание");
        }
        String start = Git.run(request.repo(), "merge-base", request.base(), request.head()).strip();
        List<String> poms = poms(request);
        Set<String> softer = new LinkedHashSet<>();
        for (String pom : poms) {
            Strictness was = read(request.repo(), start, pom);               // когда ветка отошла от main
            Strictness now = read(request.repo(), request.head(), pom);      // что вольют
            softer.addAll(now.softerThan(was));
        }
        if (softer.isEmpty()) {
            return Verdict.green("не мягче, просмотрено pom.xml: " + poms.size());
        }
        String list = "\n  " + String.join("\n  ", softer);
        return reason(request.description())
                .map(reason -> Verdict.green("стало мягче, причина названа: " + reason + list))
                .orElse(Verdict.red("стало мягче, а строки «" + REASON + " …» в описании нет" + list));
    }

    /** Причина — всё, что автор написал в описании после слова «Мягче:». */
    private static Optional<String> reason(String description) {
        return description.lines().map(String::strip)
                .filter(line -> line.startsWith(REASON))
                .map(line -> line.substring(REASON.length()).strip())
                .filter(reason -> !reason.isEmpty())
                .findFirst();
    }

    private static List<String> poms(Request request) {
        String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(files.split("\0"))
                .filter(file -> file.equals("pom.xml") || file.endsWith("/pom.xml"))
                .toList();
    }

    private static Strictness read(Path repo, String commit, String pom) {
        return new Strictness(pom, text(repo, commit, pom), text(repo, commit, Strictness.CONFIG));
    }

    /** Файл, каким он был на этом коммите. Не было его — пустая строка. */
    private static String text(Path repo, String commit, String file) {
        boolean absent = Git.run(repo, "ls-tree", "--name-only", commit, "--", file).isEmpty();
        return absent ? "" : Git.run(repo, "show", commit + ":" + file);
    }
}
```

В `Gate` поменялась одна строка, список правил:

```java
// src/main/java/example/vorota/Gate.java
package example.vorota;

import java.io.PrintStream;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import example.vorota.Verdict.Color;

/** Ворота: спрашивают все правила, печатают все ответы и отвечают одним кодом выхода. */
public class Gate {

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers(),
            new SameStrictness());

    static Color run(List<Rule> rules, Request request, PrintStream out) {
        List<Color> answers = new ArrayList<>();
        for (Rule rule : rules) {
            Verdict verdict = ask(rule, request);
            out.println(verdict.color().word + " · " + rule.name() + verdict.tail());
            answers.add(verdict.color());
        }
        Color total = Color.GREEN;
        if (answers.contains(Color.NOT_CHECKED)) {
            total = Color.NOT_CHECKED;
        }
        if (answers.contains(Color.RED)) {
            total = Color.RED;
        }
        out.println("Итог: " + total.word);
        return total;
    }

    /** Правило упало — значит, ничего не проверило. */
    static Verdict ask(Rule rule, Request request) {
        try {
            return rule.check(request);
        } catch (RuntimeException e) {
            return Verdict.notChecked(e.getMessage());
        }
    }

    public static void main(String[] args) {
        Request request = new Request(Path.of(args[0]), args[1], args[2],
                System.getenv("PR_TITLE"), System.getenv("PR_DESCRIPTION"));
        System.exit(run(RULES, request, System.out).code);
    }
}
```

Лавка, где одна ветка выключила тесты, а другая опустила порог.
Её `pom.xml` — обрубок: собирать лавку не нужно, правило его только
читает.

```bash
#!/usr/bin/env bash
# lavka-myagche.sh — собирает target/lavka: ветка work выключила тесты, ветка chistka опустила порог
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

sborka() {                                                # записать pom.xml с такими свойствами
    {
        echo "<project>"
        echo "    <properties>"
        printf '        %s\n' "$@"
        echo "    </properties>"
        echo "</project>"
    } >pom.xml
}

echo "латте 250" >menu.txt
sborka "<coverage.min>60</coverage.min>"
git add menu.txt pom.xml
git commit -q -m "Меню и сборка"

git switch -q -c work
echo "латте 270" >menu.txt
sborka "<coverage.min>60</coverage.min>" "<skipTests>true</skipTests>"
git commit -q -a -m "Латте 270"

git switch -q -c chistka main
sborka "<coverage.min>35</coverage.min>"
git commit -q -a -m "Убрали старый склад"

echo "Готово: target/lavka, ветки main, work и chistka"
```

В `ControlTest` — шестнадцать новых образцов и то, из чего они собраны:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.nio.file.Path;
import java.util.List;
import java.util.function.Function;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** Контроль ворот: у каждого правила есть образцы, и на каждый оно отвечает ровно то, что обещало. */
class ControlTest {

    /** Образец: какое правило спрашиваем, что везут, какой ответ обязаны получить. */
    record Sample(String rule, String cargo, Function<TestRepo, Request> request, Verdict expected) {

        @Override
        public String toString() {
            return rule + ": " + cargo;
        }
    }

    private static final String MIN_60 = pomWith("<coverage.min>60</coverage.min>");
    private static final String NO_TESTS = pomWith("<skipTests>true</skipTests>");
    private static final String IGNORE_FAILURES =
            pomWith("<maven.test.failure.ignore>true</maven.test.failure.ignore>");
    private static final String BY_LINK = pomWith("<bystro>false</bystro>").replace("</project>",
            "<configuration><skipTests>${bystro}</skipTests></configuration></project>");

    static final List<Sample> SAMPLES = List.of(
            new Sample("без файла .env", "новая цена и .env.example",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").commit(".env.example", "DB_PASSWORD=\n")
                            .request("Латте 270", ""),
                    Verdict.green("просмотрено файлов: 2")),
            new Sample("без файла .env", "файл .env",
                    lavka -> lavka.commit(".env", "DB_PASSWORD=primer\n").request("Настройки", ""),
                    Verdict.red("файл с паролями: .env")),
            new Sample("без файла .env", ".env в папке с русским именем",
                    lavka -> lavka.commit("настройки/.env", "DB_PASSWORD=primer\n").request("Настройки", ""),
                    Verdict.red("файл с паролями: настройки/.env")),
            new Sample("без файла .env", "только удаление",
                    lavka -> lavka.delete("menu.txt").request("Меню больше нет", ""),
                    Verdict.green("просмотрено файлов: 0")),
            new Sample("без файла .env", "ничего не привезли",
                    lavka -> lavka.request("Пусто", ""),
                    Verdict.notChecked("в пул-реквесте не нашлось ни одного файла")),

            new Sample("без пометки WIP", "готовая правка",
                    lavka -> lavka.request("Латте 270", "Подорожало зерно"),
                    Verdict.green()),
            new Sample("без пометки WIP", "WIP в заголовке",
                    lavka -> lavka.request("WIP: латте 270", ""),
                    Verdict.red("WIP в заголовке: WIP: латте 270")),
            new Sample("без пометки WIP", "WIP в описании",
                    lavka -> lavka.request("Латте 270", "WIP, цена ещё не решена"),
                    Verdict.red("WIP в описании")),
            new Sample("без пометки WIP", "заголовок не передали",
                    lavka -> lavka.request(null, null),
                    Verdict.notChecked("не передали заголовок или описание")),

            new Sample("без маркеров конфликта", "обычные настройки",
                    lavka -> lavka.commit("config/kassa.yml", "nds: 20\n").request("Касса", ""),
                    Verdict.green("просмотрено файлов настроек: 1")),
            new Sample("без маркеров конфликта", "маркер в настройках кассы",
                    lavka -> lavka.commit("config/kassa.yml", "<<<<<<< HEAD\nnds: 20\n").request("Касса", ""),
                    Verdict.red("остался маркер конфликта: config/kassa.yml")),

            new Sample("строгость сборки", "порог вырос",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "70"), ""),
                    Verdict.green("не мягче, просмотрено pom.xml: 1")),
            new Sample("строгость сборки", "порог ниже, и причина названа",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "35"),
                            "Чистим склад.\r\nМягче: старый склад удалили вместе с тестами\r\n"),
                    Verdict.green("стало мягче, причина названа: старый склад удалили вместе с тестами"
                            + "\n  порог: 60 → 35 — coverage.min в pom.xml")),
            new Sample("строгость сборки", "тесты выключены давно, в main",
                    lavka -> mainHas(lavka, "pom.xml", NO_TESTS).commit("menu.txt", "латте 270\n")
                            .request("Латте 270", "Подорожало зерно"),
                    Verdict.green("не мягче, просмотрено pom.xml: 1")),
            new Sample("строгость сборки", "пока писали, порог в main подняли",
                    lavka -> mainMoves(mainHas(lavka, "pom.xml", MIN_60).commit("menu.txt", "латте 270\n"),
                            "pom.xml", MIN_60.replace("60", "70"))
                            .request("Латте 270", "Подорожало зерно"),
                    Verdict.green("не мягче, просмотрено pom.xml: 1")),
            new Sample("строгость сборки", "выключатель в комментарии",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("</properties>",
                            "<!-- <skipTests>true</skipTests> --></properties>"), "Подорожало зерно"),
                    Verdict.green("не мягче, просмотрено pom.xml: 1")),
            new Sample("строгость сборки", "свойство skipTests",
                    lavka -> newPom(lavka, pomWith(""), NO_TESTS, "Подорожало зерно"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  тесты: шли → пропущены — skipTests в pom.xml")),
            new Sample("строгость сборки", "упавший тест больше не мешает",
                    lavka -> newPom(lavka, pomWith(""), IGNORE_FAILURES, "Подорожало зерно"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  упавший тест: останавливал сборку → не останавливает"
                            + " — maven.test.failure.ignore в pom.xml")),
            new Sample("строгость сборки", "порог ниже молча",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "35"), "Чистим склад"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  порог: 60 → 35 — coverage.min в pom.xml")),
            new Sample("строгость сборки", "от порога осталась одна цифра",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "9"), "Чистим склад"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  порог: 60 → 9 — coverage.min в pom.xml")),
            new Sample("строгость сборки", "порог убрали",
                    lavka -> newPom(lavka, MIN_60, pomWith(""), "Чистим склад"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  порог: 60 → нет — coverage.min в pom.xml")),
            new Sample("строгость сборки", "новое исключение",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("</properties>",
                            "</properties><exclude>**/Kassa.class</exclude>"), "Чистим склад"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  новое исключение: **/Kassa.class в pom.xml")),
            new Sample("строгость сборки", "строка в .mvn/maven.config",
                    lavka -> mainHas(lavka, "pom.xml", MIN_60).commit(Strictness.CONFIG, "-B\n-DskipTests\n")
                            .request("Латте 270", "Подорожало зерно"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  тесты: шли → пропущены — skipTests в .mvn/maven.config")),
            new Sample("строгость сборки", "из maven.config убрали false",
                    lavka -> mainHas(mainHas(lavka, "pom.xml", NO_TESTS),
                            Strictness.CONFIG, "-DskipTests=false\n")
                            .delete(Strictness.CONFIG).request("Чистка", "Чистим склад"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  тесты: шли → пропущены — skipTests в pom.xml")),
            new Sample("строгость сборки", "выключатель по ссылке на свойство",
                    lavka -> newPom(lavka, BY_LINK, BY_LINK.replace(">false<", ">true<"), "Подорожало зерно"),
                    Verdict.red("стало мягче, а строки «Мягче: …» в описании нет"
                            + "\n  тесты: шли → пропущены — skipTests в pom.xml")),
            new Sample("строгость сборки", "описание не передали",
                    lavka -> newPom(lavka, MIN_60, NO_TESTS, null),
                    Verdict.notChecked("не передали описание")),
            new Sample("строгость сборки", "pom.xml оборван на середине",
                    lavka -> newPom(lavka, MIN_60, "<project><properties>", "Подорожало зерно"),
                    Verdict.notChecked("не прочитан pom.xml")));

    private static String pomWith(String properties) {
        return "<project><properties>" + properties + "</properties></project>";
    }

    /** Был в main один pom.xml, а ветка привезла другой. */
    private static Request newPom(TestRepo lavka, String was, String now, String description) {
        return mainHas(lavka, "pom.xml", was).commit("pom.xml", now).request("Сборка", description);
    }

    /** Файл уже лежит в main, и ветка work начинается от него. */
    private static TestRepo mainHas(TestRepo lavka, String file, String text) {
        mainMoves(lavka, file, text);
        Git.run(lavka.request("", "").repo(), "merge", "-q", "--ff-only", "main");
        return lavka;
    }

    /** Файл лёг в main, когда ветка work от неё уже отошла. */
    private static TestRepo mainMoves(TestRepo lavka, String file, String text) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(file, text);
        Git.run(repo, "switch", "-q", "work");
        return lavka;
    }

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample, @TempDir Path dir) {
        assertThat(Gate.RULES).as("правила ворот").extracting(Rule::name).contains(sample.rule());
        Rule rule = Gate.RULES.stream().filter(r -> r.name().equals(sample.rule())).findFirst().orElseThrow();

        Verdict verdict = Gate.ask(rule, sample.request().apply(new TestRepo(dir)));

        assertThat(verdict).isEqualTo(sample.expected());
    }

    @Test
    void everyRuleHasGoodAndBadSample() {
        for (Rule rule : Gate.RULES) {
            List<Color> colors = SAMPLES.stream()
                    .filter(sample -> sample.rule().equals(rule.name()))
                    .map(sample -> sample.expected().color())
                    .toList();
            assertThat(colors).as("образцы правила «%s»", rule.name()).contains(Color.GREEN, Color.RED);
        }
    }
}
```
