# Лицензия, которую никто не читал: чужой код в сборке Maven

> «Груз и ключи» · статья 9 · читать минут 25
>
> **Для кого.** Тебя попросили прислать список лицензий, а в `pom.xml` три
> строки, и условий никто не читал. Для частей 1 и 2 хватит JDK 25
> и Maven, для правила в части 3 нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Где у библиотеки записана лицензия и почему её там часто
> не видно; скрипт, который собирает список для всей сборки; правило,
> с которым библиотека без разрешения не пройдёт ворота.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем читать чужие условия

Заказчик прислал письмо: «Перед приёмкой пришлите список чужих библиотек
и лицензию каждой». Разработчик открыл `pom.xml`, увидел три зависимости
и пообещал ответить через пять минут. Потом спросил Maven, что на самом
деле берёт сборка:

```bash
mvn dependency:list
```

```
[INFO] The following files have been resolved:
[INFO]    org.yaml:snakeyaml:jar:2.7:compile…
[INFO]    org.junit.jupiter:junit-jupiter:jar:6.1.3:test…
[INFO]    org.junit.jupiter:junit-jupiter-api:jar:6.1.3:test…
…
[INFO]    net.bytebuddy:byte-buddy:jar:1.18.17:test…
```

Строк вышло двенадцать. Это песочница `vorota`, маленький проект, который
просит только SnakeYAML, JUnit и AssertJ. Остальные девять библиотек
привели с собой эти три, такие зависимости зовут **транзитивными**.
У сервиса с веб-сервером и базой счёт идёт на десятки.

У каждой из двенадцати есть автор, и у каждого автора свои условия.
Стража у городских ворот смотрит, что везут. Но на возу лежит ещё
и **накладная**: чей товар, сколько и на каких условиях отдан. Без неё
воз могут пропустить, а через год придёт хозяин товара.

🔑 Скачалось — не значит разрешили. Maven Central отдаёт файл любому,
а можно ли им пользоваться, решает автор. Не написал ничего — разрешения
нет.

Короткий ответ на письмо такой. Лицензия записана в POM библиотеки,
а если там пусто, то у её родителя. Собрать список для всей сборки умеет
готовый плагин:

```bash
mvn org.codehaus.mojo:license-maven-plugin:2.10.1:add-third-party
```

Он положит список в `target/generated-sources/license/THIRD-PARTY.txt`,
и для одного письма этого хватит. Но завтра кто-то добавит библиотеку,
и список устареет, а новые условия снова никто не прочтёт. Поэтому дальше
соберём такой список сами, положим его в git и научим ворота
в него смотреть.

Какие лицензии подходят твоему проекту, решает тот, кто отвечает
за договоры. Статья его не заменит, она о том, чтобы
вопрос вообще задали. Строк `import` в коротких примерах нет, полные
файлы — в конце. На Windows команды запускай в Git Bash.

---

## Часть 1. Где записано разрешение

### Раздел licenses в POM

Вместе с каждым jar Maven скачивает его **POM** — такой же `pom.xml`,
только чужой. Оба лежат на твоём диске, в `~/.m2/repository`. Там автор
и пишет, на каких условиях отдаёт код. Песочницы нет — подставь в путь
любую библиотеку из своего списка:

```bash
m2=~/.m2/repository
grep -A 3 '<license>' $m2/org/yaml/snakeyaml/2.7/snakeyaml-2.7.pom
```

```
        <license>
            <name>Apache License, Version 2.0</name>
            <url>http://www.apache.org/licenses/LICENSE-2.0.txt</url>
            <distribution>repo</distribution>
```

`name` называет лицензию, `url` ведёт к полному тексту. Слово `repo`
говорит, что файл можно брать из репозитория Maven, и к условиям
отношения не имеет.

### Пусто — смотри родителя

У ByteBuddy, которую привёл AssertJ, та же команда не найдёт ничего.
Посчитай строки в её POM, а потом загляни в POM её родителя:

```bash
grep -c '<license>' $m2/net/bytebuddy/byte-buddy/1.18.17/byte-buddy-1.18.17.pom
grep -A 1 '<license>' $m2/net/bytebuddy/byte-buddy-parent/1.18.17/byte-buddy-parent-1.18.17.pom
```

```
0
        <license>
            <name>Apache License, Version 2.0</name>
```

Ничего странного тут нет. Проект из нескольких модулей пишет общее
один раз, в родительском POM, и Maven передаёт детям вместе с версиями
и лицензию. Родитель бывает и не один: у `slf4j-api` 2.0.20 лицензию
найдёшь только через два шага вверх.

Случай частый. В кеше Maven, на котором снят вывод этой статьи, лежало
3 408 POM, и у 1 360 своей лицензии не было.

### Нет нигде

Бывает, что пусто до самого верха. Рука тянется решить, что раз условий
нет, то можно всё. На деле наоборот. Права на код с самого начала
принадлежат автору, и сайт choosealicense.com объясняет: нет лицензии —
как правило, нет и разрешения пользоваться, менять и передавать дальше.
То, что код открыто лежит на GitHub, дела не меняет. Условия GitHub
позволяют посмотреть его и сделать форк, но не взять в свой проект.

Выходов там же названо три:

* попросить автора добавить лицензию: чаще всего о ней просто забыли;
* взять другую библиотеку;
* договориться с автором отдельно, уже с юристом.

⚠️ «Лицензии нет» и «лицензию не прочли» — разные ответы. Если файл
не скачался или программа не разобрала XML, об условиях ты ещё ничего
не знаешь. Запишешь это как «не указана» — и начнёшь менять хорошую
библиотеку на худшую. Скрипт в части 2 в таком случае останавливается.

### Что там бывает написано

| в POM | коротко | где спотыкаются |
|---|---|---|
| MIT, Apache-2.0 | пользуйся и продавай, но сохрани текст лицензии и имена авторов | отдали jar, а тексты не приложили |
| GPL-3.0 | продавать тоже можно, но вместе с программой отдаёшь исходники, под той же лицензией | взяли в закрытый код, который отдают заказчику |
| BUSL-1.1 | исходники открыты, а для боевой работы может понадобиться отдельное разрешение | «лежит на GitHub» приняли за «можно» |

Поэтому на вопрос «можно ли GPL в коммерческом проекте» одним словом
не ответить. Брать деньги она не запрещает. Вопрос в том, готов ли ты
отдать вместе с программой её исходники, и задать его лучше до того, как
библиотека попала в сборку.

---

## Часть 2. Накладная на всю сборку

### Одна лицензия, восемнадцать имён

Прочесть `name` мало, его ещё надо понять. В том же кеше Maven одна
и та же Apache 2.0 записана восемнадцатью способами. Вот пять:

```
Apache-2.0
Apache License, Version 2.0
The Apache Software License, Version 2.0
AL 2.0
ASLv2
```

Человек узнает все, а для программы это пять разных строк. Поэтому есть
**SPDX** — общий список лицензий, где у каждой одно короткое имя:
`Apache-2.0`, `EPL-2.0`, `MIT`. Справочник Maven советует писать
в `name` именно его, но старые POM никто не перепишет. Чужие имена
придётся приводить к коротким самому, таблицей.

⚠️ Угадывать нельзя. Лицензию Business Source License часто зовут BSL,
а в списке SPDX имя `BSL-1.0` носит Boost Software License, совсем другая.
Нужная там записана как `BUSL-1.1`. А имя `Apache License` без номера
не говорит, о какой версии речь, и ответ надо искать в `url`.

### Лицензий несколько

У `logback-parent` 1.6.8, родителя всем известного Logback, в разделе две
строки: `EPL-2.0` и `LGPL-2.1-only`. Соблюдать обе сразу не нужно.
По справочнику Maven, если лицензий несколько, тот, кто берёт библиотеку,
выбирает любую. Значит, хватит одной подходящей.

Это договорённость о том, как читать POM, а автор мог о ней и не знать.
Если сомневаешься, открой файл `LICENSE` в его репозитории: там обычно
сказано, на выбор даны лицензии или каждая для своей части кода.

### Скрипт `nakladnaya.sh`

Список библиотек знает Maven, а их POM уже лежат на диске. Осталось
соединить одно с другим. Возьми из «Примера целиком» файлы `nakladnaya.sh`
и `Pom.java` и положи по путям из их первых строк. Главное в скрипте:

```bash
mvn -q dependency:list -DoutputFile=target/spisok.txt     # и те, кого привели другие библиотеки
java -Dstdout.encoding=UTF-8 "$here/src/main/java/example/vorota/Pom.java" "$store" target/spisok.txt |
    LC_ALL=C sort >target/postavki.txt
mv target/postavki.txt postavki.txt                       # дошли сюда — прочитали каждый POM
```

* `java` с именем файла `.java` собирает и запускает его сразу, отдельной
  сборки не нужно;
* `$store` — папка, где Maven держит скачанное, `~/.m2/repository`;
* `sort` ставит строки всегда в одном порядке, иначе в diff попадёт
  перестановка;
* список пишется в `target` и переезжает на место последней строкой.
  Споткнулись на полпути — прежний `postavki.txt` цел.

Поход к родителю в `Pom.java` выглядит так:

```java
if (!names.isEmpty()) {
    return names;                                          // сказано в самом POM
}
List<Element> parent = children(project, "parent");
if (parent.isEmpty()) {
    return List.of(NONE);                                  // дошли до верха, и там пусто
}
return licenses(store, text(parent.getFirst(), "groupId"),
        text(parent.getFirst(), "artifactId"), text(parent.getFirst(), "version"));
```

Метод зовёт сам себя с именем родителя, пока не найдёт раздел
или не кончатся родители. XML читает разборщик из JDK, а не регулярное
выражение: закомментированный `<license>` он за лицензию не примет.
Запусти:

```bash
bash nakladnaya.sh
cat postavki.txt
```

```
Готово: postavki.txt, строк: 12
net.bytebuddy:byte-buddy:1.18.17 = Apache License, Version 2.0
org.apiguardian:apiguardian-api:1.1.2 = The Apache License, Version 2.0
org.assertj:assertj-core:3.27.7 = Apache-2.0
…
org.junit.jupiter:junit-jupiter:6.1.3 = Eclipse Public License v2.0
…
org.yaml:snakeyaml:2.7 = Apache License, Version 2.0
```

У ByteBuddy лицензия нашлась, хотя в его собственном POM пусто. Если
у библиотеки лицензий две, строк тоже будет две. Имена записаны так, как
их написал автор: накладная повторяет чужие слова, а толковать их будет
правило.

Песочницы нет — назови скрипту папку своего проекта:
`bash nakladnaya.sh ~/code/kassa`. Список ляжет туда же.

В проекте из нескольких модулей скрипт прочтёт только корень, запусти его
для каждого модуля. А если тебе нужны одни лишь библиотеки, которые
уедут к заказчику, добавь к `dependency:list` флаг
`-DincludeScope=runtime`: он уберёт тестовые.

---

## Часть 3. Правило для ворот

### Почему накладная лежит в git

Можно было бы собирать список на каждом пул-реквесте и сразу проверять,
файла не заводя. Но у файла в git есть три преимущества:

* правилу не нужны ни Maven, ни сеть, оно читает текст из ветки;
* видно, кто, когда и зачем привёз библиотеку: `git log postavki.txt`;
* новая лицензия становится строкой в diff, и ревьюер её прочтёт.

Поэтому закоммить `postavki.txt` рядом с `pom.xml`.

### Два вопроса

Правило `KnownLicense` спрашивает о двух вещах. Все ли лицензии
из списка? И нет ли в `pom.xml` библиотеки, о которой накладная молчит?

```java
supplies.forEach((library, licenses) -> {
    if (licenses.stream().noneMatch(KnownLicense::allowed)) {       // из нескольких хватит одной
        found.add(library + " — " + String.join(", ", licenses));
    }
});
for (String dependency : Pom.of(request.text("pom.xml")).dependencies()) {
    if (supplies.keySet().stream().noneMatch(library -> library.startsWith(dependency + ":"))) {
        found.add(dependency + " — нет в накладной");
    }
}
```

`supplies` — карта `Map`: библиотека и все её лицензии. `noneMatch` верно
отвечает и там, где лицензий две: красным станет только то, где
не подошла ни одна.

Второй вопрос ловит забывчивость. Новую зависимость дописали, накладную
не пересобрали, и первый вопрос о ней даже не прозвучит.

### Имена и список

```java
/** Список для примера: ровно то, что нужно песочнице. Свой составит тот, кто отвечает за договоры. */
private static final Set<String> ALLOWED = Set.of("Apache-2.0", "EPL-2.0", "MIT");

/** Как лицензию зовут авторы → короткое имя SPDX. */
private static final Map<String, String> NAMES = Map.of(
        "Apache License, Version 2.0", "Apache-2.0",
        "The Apache License, Version 2.0", "Apache-2.0",
…
private static boolean allowed(String license) {
    return ALLOWED.contains(NAMES.getOrDefault(license, license));
}
```

Имя, которого нет в таблице, правило оставляет как есть и в списке
не находит. Значит, незнакомое написание краснеет, даже если лицензия
та же самая. Так и задумано: человек один раз откроет `url`, прочтёт
условия и допишет строку в `NAMES`. Обратная ошибка тихая: чужая лицензия
проходит за свою, и узнают об этом от хозяина кода.

В списке перечислено то, что можно. Список запрещённого выглядит
короче, но всё, о чём в нём забыли, он пропустит. А новые лицензии
придумывают и сейчас.

### Образцы

Без плохих образцов ворота правило не примут (статья 2). Их у него семь:

| что привезли | ответ |
|---|---|
| лицензия из списка, но полным именем | зелёное |
| лицензий две, в списке только вторая | зелёное |
| в репозитории нет `pom.xml` | зелёное, и оно об этом говорит |
| лицензии нет в списке | красное |
| лицензия не указана | красное |
| новую библиотеку забыли в накладной | красное |
| накладной нет вовсе | не проверено |

В последней строке правило не краснеет: о лицензиях оно ничего не узнало.
Слияние это остановит так же, но причина будет честной.

Возьми остальные файлы из «Примера целиком» и собери ворота:

```bash
mvn verify
```

---

## Часть 4. Новая версия — другие условия

### Akka: один номер версии

Лицензию прочли один раз, когда брали библиотеку. Но условия относятся
к версии, а не к имени. 7 сентября 2022 года авторы Akka, известной
библиотеки для параллельных программ, объявили, что меняют Apache 2.0
на Business Source License. Для боевой работы теперь нужна коммерческая
лицензия. Компаниям с выручкой меньше 25 миллионов долларов в год обещали
давать её бесплатно. Через три года после выхода каждая версия
возвращается к Apache 2.0.

В POM на Maven Central это выглядит буднично. У `akka-actor` 2.6.21
записано `Apache-2.0`, у 2.7.0 — `BUSL-1.1`. Собрать проект можно с обеими,
тесты разницы не увидят, а в пул-реквесте поменяется одна строка
`pom.xml`.

### Что увидит ревьюер

С накладной строк станет две. Скрипт `lavka-postavki.sh` создаёт лавку,
то есть маленький git-репозиторий, где в ветке `work` приехала новая
версия выдуманной библиотеки `pochta`. Сначала посмотри глазами:

```bash
bash lavka-postavki.sh
git -C target/lavka diff main work -- postavki.txt
```

```
…
 org.example:pismo:1.1 = MIT
-org.example:pochta:2.6 = Apache-2.0
+org.example:pochta:2.7 = BUSL-1.1
```

А теперь спроси ворота:

```bash
export PR_TITLE="pochta 2.7" PR_DESCRIPTION="Письма уходят быстрее"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
зелёное · без файла .env — просмотрено файлов: 2
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
красное · лицензии из списка — исправить: 1
  org.example:pochta:2.7 — BUSL-1.1
Итог: красное
```

Это красное не говорит «нельзя». Оно говорит «прочти и реши»: остаться
на старой версии, купить лицензию, поискать замену. Если решили взять,
лицензию дописывают в `ALLOWED`, и у решения появляются автор и дата.

⚠️ Дописать её может и сам автор пул-реквеста, и ворота тут же позеленеют.
Поэтому правку списка обязательно смотрит тот, кто отвечает за договоры.

### Кто её привёл

Чаще всего красной окажется библиотека, которой в `pom.xml` нет вовсе:
её привела другая. Кто именно, скажет дерево зависимостей. Спроси
о ByteBuddy и читай снизу вверх:

```bash
mvn dependency:tree -Dincludes=net.bytebuddy
```

```
…
[INFO] example:vorota:jar:0.0.1-SNAPSHOT
[INFO] \- org.assertj:assertj-core:jar:3.27.7:test
[INFO]    \- net.bytebuddy:byte-buddy:jar:1.18.17:test
```

Дальше выбирают. Можно взять версию AssertJ, которая обходится без неё,
или другую библиотеку вместо AssertJ. Можно вычеркнуть одну ByteBuddy
разделом `<exclusions>` у той зависимости, что её привела.

⚠️ Проект соберётся и без вычеркнутой библиотеки, а упадёт только там,
где она понадобится, уже во время работы. Поэтому `<exclusions>` ставят
вместе с тестом, который этот путь проходит.

### Свежая ли накладная

Остаётся дыра. Бот обновлений меняет версию в `pom.xml`, а накладную
не трогает: он о ней не знает. Имя библиотеки в ней есть, правило
довольно, а строка рассказывает о прошлой версии. То же бывает
с библиотекой, которую привела другая: в `pom.xml` её нет, и правило
её не хватится.

Лечится это одним шагом. Собери накладную заново и сравни с той, что
в git:

```yaml
# фрагмент: новый шаг в check.yml, сразу после сборки ворот
      - name: Сверить накладную
        run: bash nakladnaya.sh && git diff --exit-code postavki.txt
```

`--exit-code` просит `git diff` ответить кодом 1, если разница есть.
Проверь у себя. Закоммить песочницу, если она ещё не репозиторий, начни
с `git init -b main`. Потом состарь накладную и запусти то же, что
запустит шаг:

```bash
sed -i.bak 's/snakeyaml:2.7/snakeyaml:2.6/' postavki.txt
git commit -q -m "Старая накладная" postavki.txt
bash nakladnaya.sh && git diff --exit-code postavki.txt; echo $?
```

```
Готово: postavki.txt, строк: 12
…
-org.yaml:snakeyaml:2.6 = Apache License, Version 2.0
+org.yaml:snakeyaml:2.7 = Apache License, Version 2.0
1
```

Шаг заодно ловит и правку руками: дописал себе разрешение — пересборка
его сотрёт.

⚠️ О файле, которого в git нет, `git diff` молчит и выходит с нулём.
Забыли закоммитить накладную — шаг зелёный. Поэтому нужны оба: шаг следит,
что накладная свежая, а правило — что она есть.

Стоит у тебя правило из статьи 4 — новому шагу нужна строка в таблице
прав: `new Need("Сверить накладную", Map.of(), "Maven не спрашивает GitHub")`.

### Чем платим

Каждое обновление библиотеки теперь тянет за собой накладную. Пул-реквест
бота покраснеет, и кто-то должен запустить в его ветке скрипт
и закоммитить файл. Если такие пул-реквесты приходят каждый день, это
надоест, и файл лучше собирать отдельной задачей.

Чего правило не увидит вовсе:

* **ошибку автора.** В POM написано одно, в файле `LICENSE` другое.
  Правило верит POM;
* **то, чего нет в списке Maven.** Кто-то скопировал чужой класс прямо
  в `src`, а строчку о лицензии сверху стёр. Для накладной это твой код;
* **выполнены ли условия.** MIT просит приложить свой текст, а приложил ли
  ты его, ворота не знают.

💡 Свои ворота не пишешь — у GitHub есть действие
`dependency-review-action`. В его настройке `allow-licenses` перечисляют
разрешённые лицензии, теми же именами SPDX.

---

## Сломай сам

Начни с готовой песочницы: `mvn verify` зелёный, накладная свежая.

**1. Сравни имена буква в букву.** В `allowed` оставь
`ALLOWED.contains(license)` и запусти `mvn verify`. Покраснеет образец
«лицензия из списка, но полным именем»:

```
expected:
  Verdict[color=GREEN, reason=библиотек в накладной: 1]
 but was:
  Verdict[color=RED, reason=исправить: 1
    org.example:pochta:2.6 — Eclipse Public License v2.0]
```

Лицензия разрешена, а ворота её не узнали. На настоящей накладной
красными стали бы одиннадцать строк из двенадцати, и через неделю такое
правило кто-нибудь выключит.

**2. Не ходи к родителю.** В `Pom.java` замени `parent.isEmpty()`
на `true`, собери накладную и посмотри, что изменилось:

```bash
bash nakladnaya.sh
grep 'не указана' postavki.txt
```

```
Готово: postavki.txt, строк: 12
net.bytebuddy:byte-buddy:1.18.17 = не указана
```

Разрешение у библиотеки есть, а накладная его потеряла. `mvn verify` при
этом зелёный: образцы получают накладную готовой и не знают, как её
собирали. Заметит ошибку шаг «Сверить накладную», ведь в git лежит
прежняя строка. А если скрипт был сломан с первого дня, сравнивать
не с чем, и вся надежда на того, кто прочтёт `postavki.txt` глазами.

**3. Впиши в список «не указана».** Соблазн понятен: библиотека нужна
сегодня, а автор не отвечает. Допиши в `ALLOWED` четвёртую строку,
`"не указана"`, и запусти `mvn verify`:

```
expected:
  Verdict[color=RED, reason=исправить: 1
    org.example:pismo:1.1 — не указана]
 but was:
  Verdict[color=GREEN, reason=библиотек в накладной: 2]
```

Образец «лицензия не указана» не дал открыть ворота сразу всем, кто
промолчал. Нужна одна библиотека — реши вопрос о ней, а не о молчании
вообще.

После каждой поломки верни всё как было и собери накладную заново.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. В `pom.xml` три зависимости, а в накладной двенадцать строк. Откуда
   остальные?
2. Библиотека лежит на Maven Central, а лицензии нет ни у неё,
   ни у родителя. Можно ли её взять? Какие есть выходы?
3. Почему «не указана» и «не прочли» нельзя записывать одним словом?
4. У библиотеки две лицензии, подходит вторая. Что ответит правило
   и почему?
5. Что случится, если в списке перечислить не разрешённые лицензии,
   а запрещённые?
6. Бот поднял версию библиотеки и не тронул накладную. Что скажет
   правило, а что — шаг «Сверить накладную»?
7. Почему шагу с `git diff` мало самого себя?
8. Прежняя версия была под Apache 2.0. Чем опасно решить, что и новая
   под ней же?

---

## Что дальше

Чужой груз с накладной. Дальше — ключи от складов: почему сканер секретов
узнаёт ключ в настройках и не видит его в README и как сделать свой ключ
таким, чтобы его узнавали везде.

## Первоисточники

* [Maven: POM Reference](https://maven.apache.org/pom.html) — раздел
  `licenses` и что ребёнок получает от родителя;
* [Maven Model](https://maven.apache.org/ref/current/maven-model/maven.html) —
  как читать несколько лицензий сразу;
* [SPDX License List](https://spdx.org/licenses/) — короткие имена и полные
  тексты;
* [Choose a License: No License](https://choosealicense.com/no-permission/) —
  что значит отсутствие лицензии и что тогда делать;
* [Choose a License: Licenses](https://choosealicense.com/licenses/) — что
  разрешают и чего требуют MIT, Apache 2.0 и GPL;
* [Why We Are Changing the License for Akka](https://akka.io/blog/why-we-are-changing-the-license-for-akka) —
  как автор объясняет смену лицензии.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

Новые файлы — `Pom`, `KnownLicense`, `nakladnaya.sh`
и `lavka-postavki.sh`. Накладную `postavki.txt` соберёт скрипт. Остальное,
кроме `Gate` и `ControlTest`, — как после статьи 2.

`Pom` читает чужие и свои POM, а запущенный сам по себе печатает
накладную:

```java
// src/main/java/example/vorota/Pom.java
package example.vorota;

import java.io.IOException;
import java.io.StringReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;

import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.xml.sax.InputSource;
import org.xml.sax.SAXException;

/** Файл POM: лицензии и зависимости. Запущенный сам по себе, печатает накладную. */
public class Pom {

    static final String NONE = "не указана";

    private final Element project;

    private Pom(InputSource source) {
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            project = factory.newDocumentBuilder().parse(source).getDocumentElement();
        } catch (ParserConfigurationException | SAXException | IOException e) {
            throw new IllegalStateException("POM не прочитан: " + e.getMessage(), e);
        }
    }

    static Pom of(String text) {
        return new Pom(new InputSource(new StringReader(text)));
    }

    /** Зависимости, которые проект назвал сам: группа и имя через двоеточие. */
    List<String> dependencies() {
        return children(project, "dependencies").stream()
                .flatMap(list -> children(list, "dependency").stream())
                .map(dependency -> text(dependency, "groupId") + ":" + text(dependency, "artifactId"))
                .toList();
    }

    /** Лицензии библиотеки. Своего раздела нет — отвечает родитель, и так до самого верха. */
    static List<String> licenses(Path store, String group, String artifact, String version) {
        Path file = store.resolve(group.replace('.', '/')).resolve(artifact).resolve(version)
                .resolve(artifact + "-" + version + ".pom");
        if (!Files.exists(file)) {
            throw new IllegalStateException("нет файла " + file);
        }
        Element project = new Pom(new InputSource(file.toUri().toString())).project;
        List<String> names = children(project, "licenses").stream()
                .flatMap(list -> children(list, "license").stream())
                .map(license -> text(license, "name"))
                .toList();
        if (!names.isEmpty()) {
            return names;
        }
        List<Element> parent = children(project, "parent");
        if (parent.isEmpty()) {
            return List.of(NONE);
        }
        return licenses(store, text(parent.getFirst(), "groupId"),
                text(parent.getFirst(), "artifactId"), text(parent.getFirst(), "version"));
    }

    private static List<Element> children(Element parent, String name) {
        List<Element> found = new ArrayList<>();
        for (Node node = parent.getFirstChild(); node != null; node = node.getNextSibling()) {
            if (node instanceof Element element && element.getTagName().equals(name)) {
                found.add(element);
            }
        }
        return found;
    }

    private static String text(Element parent, String name) {
        List<Element> found = children(parent, name);
        return found.isEmpty() ? "" : found.getFirst().getTextContent().strip().replaceAll("\\s+", " ");
    }

    /** Аргументы: склад Maven на этой машине и список библиотек от dependency:list. */
    public static void main(String[] args) throws IOException {
        for (String line : Files.readAllLines(Path.of(args[1]))) {
            String[] part = line.strip().split(" ")[0].split(":");     // группа:имя:jar:версия:область
            if (part.length < 5) {
                continue;                                              // заголовок списка и пустые строки
            }
            String version = part[part.length - 2];
            for (String license : licenses(Path.of(args[0]), part[0], part[1], version)) {
                System.out.println(part[0] + ":" + part[1] + ":" + version + " = " + license);
            }
        }
    }
}
```

```java
// src/main/java/example/vorota/KnownLicense.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.stream.Collectors;

/** Чужой код берём, когда знаем, на каких условиях: лицензия из списка, и в накладной никто не забыт. */
public class KnownLicense implements Rule {

    static final String LIST = "postavki.txt";

    /** Список для примера: ровно то, что нужно песочнице. Свой составит тот, кто отвечает за договоры. */
    private static final Set<String> ALLOWED = Set.of("Apache-2.0", "EPL-2.0", "MIT");

    /** Как лицензию зовут авторы → короткое имя SPDX. */
    private static final Map<String, String> NAMES = Map.of(
            "Apache License, Version 2.0", "Apache-2.0",
            "The Apache License, Version 2.0", "Apache-2.0",
            "The Apache Software License, Version 2.0", "Apache-2.0",
            "AL 2.0", "Apache-2.0",
            "Eclipse Public License v2.0", "EPL-2.0",
            "MIT License", "MIT");

    @Override
    public String name() {
        return "лицензии из списка";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = List.of(
                Git.run(request.repo(), "ls-tree", "-z", "--name-only", request.head()).split("\0"));
        if (!files.contains("pom.xml")) {
            return Verdict.green("pom.xml в репозитории нет");
        }
        if (!files.contains(LIST)) {
            return Verdict.notChecked("нет накладной " + LIST + ", её собирает nakladnaya.sh");
        }
        Map<String, List<String>> supplies = supplies(request.text(LIST));
        List<String> found = new ArrayList<>();
        supplies.forEach((library, licenses) -> {
            if (licenses.stream().noneMatch(KnownLicense::allowed)) {       // из нескольких хватит одной
                found.add(library + " — " + String.join(", ", licenses));
            }
        });
        for (String dependency : Pom.of(request.text("pom.xml")).dependencies()) {
            if (supplies.keySet().stream().noneMatch(library -> library.startsWith(dependency + ":"))) {
                found.add(dependency + " — нет в накладной");
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("библиотек в накладной: " + supplies.size());
        }
        return Verdict.red("исправить: " + found.size() + "\n  " + String.join("\n  ", found));
    }

    private static boolean allowed(String license) {
        return ALLOWED.contains(NAMES.getOrDefault(license, license));
    }

    /** Накладная: библиотека → её лицензии. */
    private static Map<String, List<String>> supplies(String text) {
        return text.lines()
                .map(line -> line.split(" = ", 2))
                .collect(Collectors.groupingBy(part -> part[0], TreeMap::new,
                        Collectors.mapping(part -> part[1], Collectors.toList())));
    }
}
```

```bash
#!/usr/bin/env bash
# nakladnaya.sh — собирает postavki.txt: какие библиотеки берёт сборка и какая лицензия у каждой
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
store=${M2_REPO:-$HOME/.m2/repository}                    # сюда Maven складывает всё, что скачал
cd "${1:-$here}"                                          # папка проекта; без аргумента — эта

mvn -q dependency:list -DoutputFile=target/spisok.txt     # и те, кого привели другие библиотеки
java -Dstdout.encoding=UTF-8 "$here/src/main/java/example/vorota/Pom.java" "$store" target/spisok.txt |
    LC_ALL=C sort >target/postavki.txt
mv target/postavki.txt postavki.txt                       # дошли сюда — прочитали каждый POM

echo "Готово: postavki.txt, строк: $(grep -c '' postavki.txt)"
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
            new KnownLicense());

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

Лавка, где в ветке `work` приехала новая версия с другой лицензией:

```bash
#!/usr/bin/env bash
# lavka-postavki.sh — собирает target/lavka: в main накладная, в ветке work новая версия библиотеки pochta
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

pochta() {                                                # версия, лицензия: pom.xml и накладная к нему
    cat >pom.xml <<XML
<project>
    <dependencies>
        <dependency>
            <groupId>org.example</groupId>
            <artifactId>pochta</artifactId>
            <version>$1</version>
        </dependency>
    </dependencies>
</project>
XML
    printf '%s\n' "org.example:pismo:1.1 = MIT" "org.example:pochta:$1 = $2" >postavki.txt
}

pochta 2.6 Apache-2.0
git add pom.xml postavki.txt
git commit -q -m "Письма гостям"

git switch -q -c work
pochta 2.7 BUSL-1.1
git commit -q -a -m "pochta 2.7"

echo "Готово: target/lavka, ветки main и work"
```

В `ControlTest` — семь новых образцов и то, из чего они собраны:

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

    private static final String PROJECT = """
            <project>
                <dependencies>
                    <dependency><groupId>org.example</groupId><artifactId>pochta</artifactId></dependency>
                </dependencies>
            </project>
            """;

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

            new Sample("лицензии из списка", "лицензия из списка, но полным именем",
                    supplies("org.example:pochta:2.6 = Eclipse Public License v2.0\n"),
                    Verdict.green("библиотек в накладной: 1")),
            new Sample("лицензии из списка", "лицензий две, в списке только вторая",
                    supplies("org.example:pochta:2.6 = GPL-3.0-only\norg.example:pochta:2.6 = MIT\n"),
                    Verdict.green("библиотек в накладной: 1")),
            new Sample("лицензии из списка", "в репозитории нет pom.xml",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").request("Латте 270", ""),
                    Verdict.green("pom.xml в репозитории нет")),
            new Sample("лицензии из списка", "лицензии нет в списке",
                    supplies("org.example:pochta:2.7 = BUSL-1.1\n"),
                    Verdict.red("исправить: 1\n  org.example:pochta:2.7 — BUSL-1.1")),
            new Sample("лицензии из списка", "лицензия не указана",
                    supplies("org.example:pismo:1.1 = не указана\norg.example:pochta:2.6 = MIT\n"),
                    Verdict.red("исправить: 1\n  org.example:pismo:1.1 — не указана")),
            new Sample("лицензии из списка", "новую библиотеку забыли в накладной",
                    supplies("org.example:pismo:1.1 = MIT\n"),
                    Verdict.red("исправить: 1\n  org.example:pochta — нет в накладной")),
            new Sample("лицензии из списка", "накладной нет вовсе",
                    lavka -> lavka.commit("pom.xml", PROJECT).request("Письма гостям", ""),
                    Verdict.notChecked("нет накладной postavki.txt, её собирает nakladnaya.sh")));

    /** Пул-реквест с библиотекой pochta и такой накладной. */
    private static Function<TestRepo, Request> supplies(String list) {
        return lavka -> lavka.commit("pom.xml", PROJECT).commit(KnownLicense.LIST, list)
                .request("Письма гостям", "");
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
