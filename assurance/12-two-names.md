# Сканер не узнал библиотеку: имя внутри jar и координаты Maven

> «Груз и ключи» · статья 12 · читать минут 25
>
> **Для кого.** Версия библиотеки ровно из списка уязвимых, а скан
> зелёный. Для первых опытов хватит JDK 25 и bash, для настоящего списка
> и тестов нужны Maven и песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Где у библиотеки записано имя и почему внутри jar оно
> бывает прежним; программа, которая кладёт рядом два имени и ищет
> известия по обоим; чего не видит каждый из двух взглядов.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем спрашивать имя дважды

В чат прислали ссылку на свежую уязвимость в Hibernate. Разработчик
открыл `pom.xml`: версия ровно из списка. А скан библиотек сегодня
зелёный, и вчера был зелёный.

У городских ворот это выглядит так. На ящике с весами старое клеймо
«Артель». Артель давно стала заводом, и в розыскном списке записан завод.
Стражник прочёл клеймо, прочёл список и пропустил ящик.

Повтори это у себя. Возьми из «Примера целиком» четыре файла: `zerno.sh`,
`izvestiya.txt`, `TwoNames` и `Verdict`. Положи их по путям из первых строк
в папку `vorota`, а если песочницы нет — в пустую. Скрипт соберёт два
маленьких jar, а программа поищет их среди известий об уязвимостях:

```bash
bash zerno.sh
java src/main/java/example/vorota/TwoNames.java target/jars izvestiya.txt
```

```
Готово: target/jars, файлов: 2
зелёное · chek-3.0.jar
  внутри:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  у Maven: не спрашивали
зелёное · vesy-1.9.jar
  внутри:  example.artel:vesy:1.9
  у Maven: не спрашивали
Итог: зелёное
```

А теперь загляни в `izvestiya.txt`. Там есть строка о весах:

```text
example.zavod:vesy = 1.10
```

Беду в библиотеке `vesy` исправили в версии 1.10, а в папке лежит 1.9.
Программа прочла и файл, и известие, но промолчала. Имя `vesy` у них общее,
а группа разная: в файле `example.artel`, в известии `example.zavod`.

Если ты пришёл за одним ответом, вот он. Скан молчит, а версия уязвима —
сверь имя внутри jar с координатами Maven:

```bash
# фрагмент: подставь свою библиотеку и путь к её jar
mvn dependency:list | grep hibernate-core
unzip -p hibernate-core-7.4.18.Final.jar META-INF/MANIFEST.MF | grep '^Implementation'
```

Группы разошлись — ищи уязвимость по той, которую назвал Maven. Под ней
библиотеку выпускают сейчас.

🔑 Сканер ищет не библиотеку, а имя. Не узнал имя — промолчал.

Библиотеки в опыте выдуманные, на складе их нет. Строк `import`
в коротких кусках кода нет, полные файлы — в «Примере целиком».
На Windows команды запускай в Git Bash.

---

## Часть 1. Как библиотеку зовут

### Адрес на складе

У библиотеки на складе (статья 7) есть адрес из трёх частей: группа, имя,
версия. Вместе их зовут **координатами** Maven:

```text
org.yaml:snakeyaml:2.7
```

Группа говорит, кто выпускает, имя — что именно. По этим двум частям
библиотеку находит Maven, и на них же базы записывают уязвимость. Рядом
стоят версии, в которых она есть.

Скачанный файл называется `snakeyaml-2.7.jar`. Имя и версия в нём есть,
а группа потерялась: она осталась в названии папки на складе.

### Записка внутри

Чтобы jar помнил свой адрес, Maven при сборке кладёт в него записку,
файл `pom.properties`. Собери песочницу и загляни в её собственный jar:

```bash
mvn verify
unzip -p target/vorota-0.0.1-SNAPSHOT.jar META-INF/maven/example/vorota/pom.properties
```

```
…
artifactId=vorota
groupId=example
version=0.0.1-SNAPSHOT
```

Здесь весь адрес, гадать не о чем. Но Maven — не единственный сборщик,
а другие класть записку не обязаны.

### Записки нет

Тогда остаётся **манифест**, файл `META-INF/MANIFEST.MF` со списком полей.
Посмотри, что сказано в манифесте JUnit из той же песочницы:

```bash
m2=~/.m2/repository
unzip -p $m2/org/junit/jupiter/junit-jupiter-api/6.1.3/junit-jupiter-api-6.1.3.jar META-INF/MANIFEST.MF |
    grep '^Implementation'
```

```
Implementation-Title: junit-jupiter-api
Implementation-Vendor: junit.org
Implementation-Version: 6.1.3
```

Имя есть, версия есть. А группа на складе — `org.junit.jupiter`, и её тут
нет: `junit.org` говорит о поставщике.

Случай обычный. Песочница берёт двенадцать библиотек, и у девяти внутри
нет ни записки, ни группы. В части 4 ты посчитаешь их сам.

⚠️ Поля манифеста заполняет автор сборки. Совпадать с адресом на складе
они не обязаны.

---

## Часть 2. Как имя угадывают

### Порядок

Сканеру дали готовый jar. `pom.xml` рядом нет, спросить не у кого. Код
Trivy открыт, и порядок в нём такой:

1. Есть записка о самом этом файле — берут её.
2. Записки нет — читают манифест. Группу берут из поля
   `Implementation-Vendor-Id`, имя — из `Implementation-Title`.
3. Спрашивают у базы, бывает ли вообще библиотека с такой группой
   и таким именем. Бывает — ответ готов.

Есть у него и запасные способы, но до них доходит, только если такой пары
не нашлось. Похоже поступает Syft, который составляет список библиотек:
сначала записка, потом `pom.xml` внутри jar, потом манифест. Код обоих
прочитан 31 декабря 2026 года.

Порядок разумный: у девяти библиотек из двенадцати записки нет, а манифест
есть. Но в нём имя записано со слов автора, и слова эти бывают прежними.

### Hibernate

Раньше `hibernate-core` выпускали в группе `org.hibernate`, теперь —
в `org.hibernate.orm`. Вот манифест версии 7.4.18:

```bash
mvn dependency:get -Dartifact=org.hibernate.orm:hibernate-core:7.4.18.Final -Dtransitive=false
unzip -p $m2/org/hibernate/orm/hibernate-core/7.4.18.Final/hibernate-core-7.4.18.Final.jar \
    META-INF/MANIFEST.MF | grep '^Implementation'
```

```
Implementation-Title: hibernate-core
Implementation-Url: https://hibernate.org/orm
Implementation-Vendor: Hibernate.org
Implementation-Vendor-Id: org.hibernate
Implementation-Version: 7.4.18.Final
```

Повторять не обязательно, в jar пятнадцать мегабайт. Записки
`pom.properties` внутри нет, а в `Implementation-Vendor-Id` стоит прежняя
группа. То же самое в 7.4.1 и 7.4.5.

Третий шаг ошибки не заметит. Пара `org.hibernate:hibernate-core`
настоящая, в базе GitLab на неё записано три уязвимости.

Теперь известие. CVE-2026-133442 — это внедрение SQL в Hibernate,
исправили его в 7.2.26, 7.4.17 и 8.0.0.CR2. База Mend записала его
на `org.hibernate.orm:hibernate-core`. А на странице GitLab о прежнем имени
этой записи не было, копия страницы — от 25 декабря 2026 года.

Сложи всё вместе. Версия 7.4.5 уязвима, а в её jar сканер прочтёт
`org.hibernate`. Он спросит базу об этом имени и услышит, что такой беды
у библиотеки нет.

⚠️ Так выходит по коду Trivy и по манифесту. Сам сканер для этой статьи
не запускали. Базу могли с тех пор дополнить прежним именем, поэтому свой
случай проверь двумя командами из начала статьи.

### Почему никто не споткнулся

| | прежнее имя | нынешнее имя |
|---|---|---|
| где записано | в манифесте jar | в `pom.xml`, на складе, в известии |
| настоящее ли | да, под ним библиотеку выпускали | да, под ним выпускают сейчас |
| что знает о нём база | прежние уязвимости | новую |

Окажись имя выдуманным, сканер перешёл бы к запасным способам. Здесь
каждый шаг сработал верно, и ошибки в логе искать негде. Её видно, только
если положить оба имени рядом.

---

## Часть 3. Спросить того, кто собирал

### Почему не таблица переездов

Напрашивается способ попроще: завести таблицу «прежняя группа — нынешняя»
и подменять. С Hibernate он сработает. Но в таблицу попадёт только тот
переезд, о котором ты уже знаешь, а беда как раз в том, о котором
не знаешь. И библиотекам вроде JUnit она не поможет: группы внутри нет,
подменять нечего.

Координаты точно знает тот, кто этот jar принёс. О переездах ему помнить
не нужно, он скачал файл по нынешнему адресу.

### Список от Maven

Статья 9 уже брала у Maven список библиотек, нужна та же команда:

```bash
mvn -q dependency:list -DincludeScope=runtime -DoutputFile=target/lib.txt
cat target/lib.txt
```

```
The following files have been resolved:
   org.yaml:snakeyaml:jar:2.7:compile -- module org.yaml.snakeyaml
```

В строке пять полей: группа, имя, вид файла, версия и область, то есть
где библиотека нужна. Хвост после `--` называет модуль Java, программе он
не понадобится. Из имени и версии складывается имя файла,
`snakeyaml-2.7.jar`. По нему строка списка и находит свой jar в папке.

Флаг `-DincludeScope=runtime` оставляет то, что нужно программе в работе.
Остальные одиннадцать библиотек нужны только тестам.

Выдуманных `vesy` и `chek` у Maven нет, поэтому список для них пишет
`zerno.sh`, в том же виде. Отдай его программе вторым:

```bash
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt; echo $?
```

```
зелёное · chek-3.0.jar
  внутри:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  у Maven: example.chek:chek:3.0
красное · vesy-1.9.jar — example.zavod:vesy:1.9, исправлено в 1.10
  внутри:  example.artel:vesy:1.9
  у Maven: example.zavod:vesy:1.9
Итог: красное
1
```

Jar тот же, известия те же. Прибавилось второе имя, и `vesy` покраснела.
Последняя строка — код выхода, он такой же, как у ворот: 0, 1 или 2.

### Как это считает код

Имена изнутри собирает `insideJar`. Сначала записки, все, какие найдёт:

```java
for (JarEntry entry : Collections.list(jar.entries())) {
    if (entry.getName().endsWith("/pom.properties")) {
        Properties pom = new Properties();
        pom.load(jar.getInputStream(entry));
        found.add(new Library(pom.getProperty("groupId") + ":" + pom.getProperty("artifactId"),
                pom.getProperty("version")));
    }
}
```

Не нашлось ни одной — читает три поля манифеста. Нет хотя бы одного
из них, и файл остаётся без имени.

Известия лежат в карте `Map`: имя и версия, в которой исправили. Искать
в ней умеет `look`, и ему всё равно, откуда имена взялись:

```java
if (names.isEmpty()) {
    return Verdict.notChecked("не опознана");                    // имени нет — искать нечего
}
List<String> bad = names.stream()
        .filter(library -> news.containsKey(library.name()))        // об этом имени есть известие
        .filter(library -> library.isBefore(news.get(library.name())))
```

Безымянный файл здесь не зелёный. Искать было нечего, значит, и проверки
не было. А обе стороны сходятся в одном методе:

```java
static Verdict bothLooks(List<Library> inside, List<Library> maven, Map<String, String> news) {
    List<Library> names = new ArrayList<>(inside);
    names.addAll(maven);
    Verdict verdict = look(names, news);
    if (verdict.color() == Color.GREEN && maven.isEmpty()) {
        return Verdict.notChecked("в списке Maven этого файла нет");
    }
    return verdict;
}
```

* имена изнутри и от Maven ложатся в один список, и для красного хватит
  одного совпадения;
* какое из двух имён верное, метод не решает. Выбери он одно, и беда,
  записанная на другое, снова прошла бы молча;
* файл, которого Maven не знает, зелёным не станет.

### Сравнить версии

```java
boolean isBefore(String fixed) {
    return Version.parse(version).compareTo(Version.parse(fixed)) < 0;
}
```

`Version` взят из самого JDK, из пакета `java.lang.module`. Он делит
версию на части и числа сравнивает как числа, поэтому 1.9 у него раньше,
чем 1.10. Обычное сравнение строк решило бы наоборот. Версию вроде `v1`
он не прочтёт, и программа ответит «не проверено».

⚠️ Исправленную версию пиши в известии целиком, как её пишет автор. Для
`Version` предварительная 8.0.0.CR1 идёт раньше, чем 8.0.0.Final, но позже,
чем просто 8.0.0. С коротким номером уязвимая версия снова окажется
зелёной.

### Вчерашний список

Список рассказывает о той сборке, которая его написала. Состарь его: пусть
вчера в проекте была `vesy` 1.8.

```bash
sed -i.bak 's/vesy:jar:1.9/vesy:jar:1.8/' target/spisok.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt; echo $?
```

```
…
не проверено · vesy-1.9.jar — в списке Maven этого файла нет
  внутри:  example.artel:vesy:1.9
  у Maven: в списке нет
Итог: не проверено
2
```

Программа ищет в списке файл по имени и версии. В списке 1.8, в папке 1.9,
значит, список о чём-то другом. Второго имени нет, а с одним ответ уже
был зелёным, и зря.

«Не проверено» останавливает слияние так же, как красное (статья 1).
Верни список: `bash zerno.sh`.

---

## Часть 4. Почему нужны оба взгляда

### Чужой код внутри jar

Раз Maven знает адрес точно, хочется спрашивать только его. Но посмотри
на `chek-3.0.jar`: внутри два имени, а Maven назвал одно. Автор `chek`
вложил библиотеку `shtrih` прямо в свой файл, вместе с её запиской. Пусть
теперь пришло известие о ней:

```bash
echo "example.shtrih:shtrih = 2.0" >>izvestiya.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
grep -c shtrih target/spisok.txt
```

```
красное · chek-3.0.jar — example.shtrih:shtrih:1.4, исправлено в 2.0
  внутри:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  у Maven: example.chek:chek:3.0
…
0
```

В списке Maven о `shtrih` ни строчки, последний ноль об этом. Для Maven это
не зависимость, а часть чужого файла. Нашёл её взгляд внутрь.

Чинят такое новой версией `chek`: вложенную библиотеку из своего `pom.xml`
не обновить. Дописанную строку из `izvestiya.txt` убери.

### Кто что видит

| случай | внутрь jar | список Maven |
|---|---|---|
| записка на месте | узнал | узнал |
| в манифесте прежняя группа | назвал прежнюю | **узнал** |
| ни записки, ни группы | не узнал | **узнал** |
| чужая библиотека вложена с запиской | **узнал** | не узнал |
| чужая библиотека вложена без записки | не узнал | не узнал |

Последнюю строку не закрывает ни один из двух взглядов. Зелёный ответ
такого кода не исключает, и помнить об этом придётся тебе.

Из второй строки не следует, что сканеры врут. Библиотека переехала,
а поле в манифесте осталось, и по одному jar этого не узнать.

### Нашёл — что дальше

Обнови библиотеку. Если в `pom.xml` её нет, сначала узнай, кто её привёл:
`mvn dependency:tree` (статья 9). Потом спроси о двух именах всю папку,
а не одну эту библиотеку. Переехать могла не только она.

И напиши тем, кто ведёт базу, или авторам библиотеки. Строка в базе или
поле в манифесте исправят промах сразу у всех, а твоя программа — только
у тебя.

### На своей сборке

Возьми остальные файлы из «Примера целиком» и собери песочницу. Потом
спроси обо всех её библиотеках, вместе с тестовыми:

```bash
mvn verify
mvn -q dependency:copy-dependencies -DoutputDirectory=target/vse
mvn -q dependency:list -DoutputFile=target/vse.txt
java src/main/java/example/vorota/TwoNames.java target/vse target/vse.txt izvestiya.txt >target/otvet.txt
tail -n 4 target/otvet.txt
grep -c "имени нет" target/otvet.txt
```

```
…
зелёное · snakeyaml-2.7.jar
  внутри:  org.yaml:snakeyaml:2.7
  у Maven: org.yaml:snakeyaml:2.7
Итог: зелёное
9
```

Вот они, девять безымянных. Без списка Maven программа ответила бы о них
«не опознана».

Своему проекту назови свою папку с jar. Если сборка складывает всё в один
большой файл, сначала распакуй его: во вложенные jar программа
не заходит.

### Образцы

`TwoNamesTest` собирает jar сам, во временной папке, и спрашивает
об ответе:

| образец | ответ |
|---|---|
| имена совпали | зелёное |
| версия новее исправленной | зелёное |
| в имени файла есть ещё и платформа | зелёное |
| имя внутри прежнее | красное |
| уязвимая без манифеста | красное |
| уязвимая вложена в чужой jar | красное |
| в списке Maven другая версия | не проверено |
| не узнал никто | не проверено |

В `Gate` новой строки нет. Правила ворот читают git, а jar в git не лежат,
поэтому программу зовёт отдельный шаг:

```yaml
# фрагмент: новый шаг в check.yml, сразу после сборки ворот
      - name: Спросить два имени
        run: |
          mvn -q dependency:list -DincludeScope=runtime -DoutputFile=target/lib.txt
          java src/main/java/example/vorota/TwoNames.java target/lib target/lib.txt izvestiya.txt
```

Стоит у тебя правило из статьи 4 — допиши ему строку:
`new Need("Спросить два имени", Map.of(), "Maven не спрашивает GitHub")`.

### Чем платим

* **Списком.** Его пишет та же сборка, что и jar, на том же коммите.
  Накладная из статьи 9 сюда не годится: она лежит в git и может отстать.
* **Временем.** Это ещё один вызов Maven. На машине, где снят вывод, он
  занял около четырёх секунд.
* **Лишней тревогой.** `Version` считает, что 33.4.0-jre вышла раньше, чем
  33.4.0, а Maven — что позже. В таких случаях программа краснеет зря.
* **Базой.** `izvestiya.txt` — модель на две строки. У настоящей записи
  бывает несколько исправленных версий: у Hibernate их три, по одной
  на линию. Базу бери готовую, а отсюда — привычку спрашивать о двух
  именах.

Если твой сканер читает `pom.xml`, координаты у него уже есть. Второе имя
нужно там, где смотрят на готовые jar.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. Во всех поломках меняется
только `TwoNames`. Перед каждой запусти `bash zerno.sh`, а после каждой
верни файл как было.

**1. Не спроси о втором имени.** Сотри в `bothLooks` строку
`names.addAll(maven);` и повтори команду с тремя файлами:

```bash
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
```

```
…
зелёное · vesy-1.9.jar
  внутри:  example.artel:vesy:1.9
  у Maven: example.zavod:vesy:1.9
Итог: зелёное
```

Оба имени напечатаны, а ответ прежний, зелёный. Показать второе имя мало,
о нём надо спросить. `mvn verify` это заметит, на образце «имя внутри
прежнее»:

```
expected: Verdict[color=RED, reason=example.zavod:vesy:1.9, исправлено в 1.10]
 but was: Verdict[color=GREEN, reason=]
```

**2. Прости незнакомый файл.** Сотри в `bothLooks` всё условие, где
спрашивают `maven.isEmpty()`, это три строки. Состарь список и повтори
команду:

```bash
sed -i.bak 's/vesy:jar:1.9/vesy:jar:1.8/' target/spisok.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
```

```
…
зелёное · vesy-1.9.jar
  внутри:  example.artel:vesy:1.9
  у Maven: в списке нет
Итог: зелёное
```

Вчерашний список снова всё одобрил. Краснеет образец «в списке Maven другая
версия»:

```
expected: Verdict[color=NOT_CHECKED, reason=в списке Maven этого файла нет]
 but was: Verdict[color=GREEN, reason=]
```

**3. Сравни версии как строки.** В `isBefore` оставь
`return version.compareTo(fixed) < 0;` и повтори команду из первой поломки.
`vesy` опять зелёная. Строки сравнивают знак за знаком: после `1.` у одной
версии стоит `9`, у другой `1`, и 1.9 оказывается новее. В `mvn verify`
покраснеют три теста: два образца с версией 1.9 и `versionsAreNumbers`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Из каких трёх частей состоит адрес библиотеки и какой из них нет
   в имени файла?
2. Чем записка `pom.properties` надёжнее манифеста?
3. Почему проверка «бывает ли такая библиотека» не помогла с Hibernate?
4. Скан зелёный, а версия уязвима. Какие два имени ты сравнишь и где
   возьмёшь каждое?
5. В списке от Maven нет файла, который лежит в папке. Почему ответ
   не зелёный?
6. Какую библиотеку не назовёт Maven, но покажет взгляд внутрь jar?
7. Почему накладная из git не заменит список от этой же сборки?
8. Что ответит программа, если сравнивать 1.9 и 1.10 как строки?

---

## Что дальше

Библиотеку узнали, о беде сказали вслух. Дальше серия — о самой сборке:
восемь тестов красные, а в правке один новый текст на вывеске. Чьё это
красное — кода или машины, на которой шли тесты?

## Первоисточники

* [Trivy: разбор jar](https://github.com/aquasecurity/trivy/blob/main/pkg/dependency/parser/java/jar/parse.go) —
  функции `resolveArtifact` и `determineGroupID`: порядок и поля манифеста;
* [Syft: разбор jar](https://github.com/anchore/syft/blob/main/syft/pkg/cataloger/java/archive_parser.go) —
  тот же вопрос у другого инструмента, порядок записан в комментарии
  к `discoverNameVersionLicense`;
* [Mend: CVE-2026-133442](https://www.mend.io/vulnerability-database/CVE-2026-133442/) —
  на какие координаты сделана запись и где исправлено;
* [GitLab: org.hibernate/hibernate-core](https://advisories.gitlab.com/pkg/maven/org.hibernate/hibernate-core/) —
  что записано на прежнее имя.

---

## Пример целиком

Это песочница `vorota` после статьи 2 и программа рядом с ней. `Gate`
и `ControlTest` не меняются. `Verdict` тот же, что в статье 2: он здесь
для тех, кто начал с пустой папки.

Два jar и список к ним:

```bash
#!/usr/bin/env bash
# zerno.sh — собирает в target/jars две выдуманные библиотеки, а в target/spisok.txt — их список, как у Maven
set -euo pipefail

rm -rf target/jars target/zerno target/spisok.txt
mkdir -p target/jars target/zerno/vesy target/zerno/chek

pom() {                                          # папка, группа, имя, версия: записка, какую кладёт Maven
    mkdir -p "$1/META-INF/maven/$2/$3"
    printf '%s\n' "groupId=$2" "artifactId=$3" "version=$4" >"$1/META-INF/maven/$2/$3/pom.properties"
}

cat >target/zerno/vesy.mf <<'MF'
Implementation-Title: vesy
Implementation-Version: 1.9
Implementation-Vendor-Id: example.artel
MF
echo "весы" >target/zerno/vesy/vesy.txt
jar --create --file target/jars/vesy-1.9.jar --manifest target/zerno/vesy.mf -C target/zerno/vesy .

pom target/zerno/chek example.chek chek 3.0
pom target/zerno/chek example.shtrih shtrih 1.4           # чужая библиотека, вложенная внутрь
jar --create --file target/jars/chek-3.0.jar -C target/zerno/chek .

cat >target/spisok.txt <<'LIST'

The following files have been resolved:
   example.zavod:vesy:jar:1.9:compile
   example.chek:chek:jar:3.0:compile

LIST
echo "Готово: target/jars, файлов: $(find target/jars -name '*.jar' | grep -c .)"
```

Известия:

```text
# izvestiya.txt — известия об уязвимостях: группа:имя = версия, в которой исправили
example.zavod:vesy = 1.10
example.chek:chek = 2.1
```

Программа:

```java
// src/main/java/example/vorota/TwoNames.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.lang.module.ModuleDescriptor.Version;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Properties;
import java.util.jar.Attributes;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import example.vorota.Verdict.Color;

/** Два имени каждой библиотеки: из самого jar и из списка Maven. Известия ищем по обоим. */
public class TwoNames {

    /** Библиотека: имя — это группа и имя через двоеточие. */
    record Library(String name, String version) {

        /** Числа сравниваются как числа: 1.9 раньше, чем 1.10. */
        boolean isBefore(String fixed) {
            return Version.parse(version).compareTo(Version.parse(fixed)) < 0;
        }

        @Override
        public String toString() {
            return name + ":" + version;
        }
    }

    /** Один взгляд: есть ли среди имён то, о котором пришло известие. */
    static Verdict look(List<Library> names, Map<String, String> news) {
        if (names.isEmpty()) {
            return Verdict.notChecked("не опознана");                    // имени нет — искать нечего
        }
        List<String> bad = names.stream()
                .filter(library -> news.containsKey(library.name()))        // об этом имени есть известие
                .filter(library -> library.isBefore(news.get(library.name())))
                .map(library -> library + ", исправлено в " + news.get(library.name()))
                .distinct()
                .toList();
        return bad.isEmpty() ? Verdict.green() : Verdict.red(String.join("; ", bad));
    }

    /** Оба взгляда: имена изнутри и имена от Maven. Зелёное — только если Maven этот файл знает. */
    static Verdict bothLooks(List<Library> inside, List<Library> maven, Map<String, String> news) {
        List<Library> names = new ArrayList<>(inside);
        names.addAll(maven);
        Verdict verdict = look(names, news);
        if (verdict.color() == Color.GREEN && maven.isEmpty()) {
            return Verdict.notChecked("в списке Maven этого файла нет");
        }
        return verdict;
    }

    /** Имена внутри jar: все pom.properties, а если их нет — поля манифеста. */
    static List<Library> insideJar(Path file) throws IOException {
        List<Library> found = new ArrayList<>();
        try (JarFile jar = new JarFile(file.toFile())) {
            for (JarEntry entry : Collections.list(jar.entries())) {
                if (entry.getName().endsWith("/pom.properties")) {
                    Properties pom = new Properties();
                    pom.load(jar.getInputStream(entry));
                    found.add(new Library(pom.getProperty("groupId") + ":" + pom.getProperty("artifactId"),
                            pom.getProperty("version")));
                }
            }
            if (found.isEmpty() && jar.getManifest() != null) {
                Attributes fields = jar.getManifest().getMainAttributes();
                String group = fields.getValue("Implementation-Vendor-Id");
                String name = fields.getValue("Implementation-Title");
                String version = fields.getValue("Implementation-Version");
                if (group != null && name != null && version != null) {
                    found.add(new Library(group + ":" + name, version));
                }
            }
        }
        return found;
    }

    /** Список от dependency:list: имя файла → библиотеки с таким файлом. */
    static Map<String, List<Library>> mavenList(List<String> lines) {
        return lines.stream()
                .map(line -> line.strip().split(" ")[0].split(":"))      // группа:имя:jar:версия:область
                .filter(part -> part.length >= 5)                        // заголовок и пустые строки — мимо
                .collect(Collectors.groupingBy(TwoNames::fileName,
                        Collectors.mapping(TwoNames::library, Collectors.toList())));
    }

    private static Library library(String[] part) {
        return new Library(part[0] + ":" + part[1], part[part.length - 2]);
    }

    /** Полей бывает и шесть: группа:имя:jar:linux:версия:область, а файл — имя-версия-linux.jar. */
    private static String fileName(String[] part) {
        String platform = part.length > 5 ? "-" + part[3] : "";
        return part[1] + "-" + part[part.length - 2] + platform + ".jar";
    }

    /** Известия: группа:имя → версия, в которой исправили. */
    static Map<String, String> news(List<String> lines) {
        Map<String, String> news = lines.stream()
                .filter(line -> !line.isBlank() && !line.startsWith("#"))
                .map(line -> line.split("\\s*=\\s*", 2))
                .collect(Collectors.toMap(part -> part[0].strip(), part -> part[1].strip()));
        if (news.isEmpty()) {
            throw new IllegalStateException("известий нет, искать нечего");
        }
        return news;
    }

    /** Аргументы: папка с jar, список от Maven, файл известий. Без списка — один взгляд, внутрь jar. */
    static Color run(String[] args, PrintStream out) throws IOException {
        boolean both = args.length == 3;
        Map<String, List<Library>> list = both ? mavenList(Files.readAllLines(Path.of(args[1]))) : Map.of();
        Map<String, String> news = news(Files.readAllLines(Path.of(args[args.length - 1])));
        List<Path> jars;
        try (Stream<Path> files = Files.list(Path.of(args[0]))) {
            jars = files.filter(file -> file.toString().endsWith(".jar")).sorted().toList();
        }
        List<Color> answers = new ArrayList<>();
        for (Path jar : jars) {
            List<Library> inside = insideJar(jar);
            List<Library> maven = list.getOrDefault(jar.getFileName().toString(), List.of());
            Verdict verdict = both ? bothLooks(inside, maven, news) : look(inside, news);
            answers.add(verdict.color());
            out.println(verdict.color().word + " · " + jar.getFileName() + verdict.tail());
            out.println("  внутри:  " + words(inside, "имени нет"));
            out.println("  у Maven: " + (both ? words(maven, "в списке нет") : "не спрашивали"));
        }
        if (answers.contains(Color.RED)) {
            return Color.RED;
        }
        return answers.isEmpty() || answers.contains(Color.NOT_CHECKED) ? Color.NOT_CHECKED : Color.GREEN;
    }

    private static String words(List<Library> names, String none) {
        List<String> words = names.stream().map(Library::toString).toList();
        return words.isEmpty() ? none : String.join(", ", words);
    }

    public static void main(String[] args) {
        Color total = Color.NOT_CHECKED;
        try {
            total = run(args, System.out);
        } catch (IOException | RuntimeException e) {                 // не прочитали — значит, не проверили
            System.out.println("не проверено · " + e);
        }
        System.out.println("Итог: " + total.word);
        System.exit(total.code);
    }
}
```

```java
// src/main/java/example/vorota/Verdict.java
package example.vorota;

/** Ответ одного правила: цвет и причина словами. */
public record Verdict(Color color, String reason) {

    /** Три ответа. У каждого — слово для отчёта и код выхода для GitHub. */
    public enum Color {
        GREEN("зелёное", 0),
        RED("красное", 1),
        NOT_CHECKED("не проверено", 2);

        final String word;
        final int code;

        Color(String word, int code) {
            this.word = word;
            this.code = code;
        }
    }

    static Verdict green() {
        return green("");
    }

    /** Зелёное, которое говорит, что оно смотрело. */
    static Verdict green(String seen) {
        return new Verdict(Color.GREEN, seen);
    }

    static Verdict red(String reason) {
        return new Verdict(Color.RED, reason);
    }

    static Verdict notChecked(String reason) {
        return new Verdict(Color.NOT_CHECKED, reason);
    }

    /** Хвост строки отчёта: причина, если она есть. */
    String tail() {
        return reason.isEmpty() ? "" : " — " + reason;
    }
}
```

Образцы к ней:

```java
// src/test/java/example/vorota/TwoNamesTest.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.jar.JarOutputStream;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import example.vorota.TwoNames.Library;
import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** Образцы для двух имён. Каждый jar тест собирает сам, во временной папке. */
class TwoNamesTest {

    /** Образец: что лежит внутри jar, какой у него файл, что сказал Maven и какой ответ обязаны получить. */
    record Sample(String cargo, Map<String, String> inside, String file, String maven, Verdict expected) {

        @Override
        public String toString() {
            return cargo;
        }
    }

    private static final PrintStream SILENT = new PrintStream(PrintStream.nullOutputStream());
    private static final Map<String, String> NEWS = TwoNames.news(List.of(
            "# известия для образцов", "example.zavod:vesy = 1.10", "example.shtrih:shtrih = 2.0"));

    static final List<Sample> SAMPLES = List.of(
            new Sample("имена совпали", pom("example.chek", "chek", "3.0"),
                    "chek-3.0.jar", "   example.chek:chek:jar:3.0:compile",
                    Verdict.green()),
            new Sample("версия новее исправленной", manifest("example.artel", "vesy", "1.11"),
                    "vesy-1.11.jar", "   example.zavod:vesy:jar:1.11:compile",
                    Verdict.green()),
            new Sample("в имени файла есть ещё и платформа", Map.of(),
                    "vesy-1.10-linux.jar", "   example.zavod:vesy:jar:linux:1.10:runtime -- module vesy",
                    Verdict.green()),
            new Sample("имя внутри прежнее", manifest("example.artel", "vesy", "1.9"),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.9:compile",
                    Verdict.red("example.zavod:vesy:1.9, исправлено в 1.10")),
            new Sample("уязвимая без манифеста", Map.of(),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.9:compile",
                    Verdict.red("example.zavod:vesy:1.9, исправлено в 1.10")),
            new Sample("уязвимая вложена в чужой jar", pom("example.shtrih", "shtrih", "1.4"),
                    "chek-3.0.jar", "   example.chek:chek:jar:3.0:compile",
                    Verdict.red("example.shtrih:shtrih:1.4, исправлено в 2.0")),
            new Sample("в списке Maven другая версия", manifest("example.artel", "vesy", "1.9"),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.8:compile",
                    Verdict.notChecked("в списке Maven этого файла нет")),
            new Sample("не узнал никто", Map.of(),
                    "vesy-1.9.jar", "The following files have been resolved:",
                    Verdict.notChecked("не опознана")));

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample, @TempDir Path dir) throws IOException {
        List<Library> inside = TwoNames.insideJar(jar(dir.resolve(sample.file()), sample.inside()));
        List<Library> maven = TwoNames.mavenList(List.of(sample.maven()))
                .getOrDefault(sample.file(), List.of());

        assertThat(TwoNames.bothLooks(inside, maven, NEWS)).isEqualTo(sample.expected());
    }

    @Test
    void oneLookMissesTheOldName(@TempDir Path dir) throws IOException {
        Path jar = jar(dir.resolve("vesy-1.9.jar"), manifest("example.artel", "vesy", "1.9"));

        assertThat(TwoNames.look(TwoNames.insideJar(jar), NEWS)).isEqualTo(Verdict.green());
    }

    @Test
    void versionsAreNumbers() {
        assertThat(new Library("example.zavod:vesy", "1.9").isBefore("1.10")).isTrue();
        assertThat(new Library("example.zavod:vesy", "1.10").isBefore("1.9")).isFalse();
        assertThat(new Library("example.zavod:vesy", "8.0.0.CR1").isBefore("8.0.0.Final")).isTrue();
        assertThat(new Library("example.zavod:vesy", "8.0.0.CR1").isBefore("8.0.0")).isFalse();
    }

    @Test
    void emptyFolderIsNotChecked(@TempDir Path dir) throws IOException {
        Path news = Files.writeString(dir.resolve("izvestiya.txt"), "example.zavod:vesy = 1.10\n");
        Path jars = Files.createDirectory(dir.resolve("jars"));

        assertThat(TwoNames.run(new String[] {jars.toString(), news.toString()}, SILENT))
                .isEqualTo(Color.NOT_CHECKED);
    }

    private static Map<String, String> pom(String group, String name, String version) {
        return Map.of("META-INF/maven/" + group + "/" + name + "/pom.properties",
                "groupId=%s\nartifactId=%s\nversion=%s\n".formatted(group, name, version));
    }

    private static Map<String, String> manifest(String group, String name, String version) {
        return Map.of(JarFile.MANIFEST_NAME, """
                Manifest-Version: 1.0
                Implementation-Vendor-Id: %s
                Implementation-Title: %s
                Implementation-Version: %s
                """.formatted(group, name, version));
    }

    private static Path jar(Path file, Map<String, String> content) throws IOException {
        try (JarOutputStream out = new JarOutputStream(Files.newOutputStream(file))) {
            for (Map.Entry<String, String> entry : content.entrySet()) {
                out.putNextEntry(new JarEntry(entry.getKey()));
                out.write(entry.getValue().getBytes(StandardCharsets.UTF_8));
            }
        }
        return file;
    }
}
```
