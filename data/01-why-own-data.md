# Почему свои данные: лицензия чужого набора и слово NonCommercial

> «Как сделать свою базу данных» · статья 1 · читать минут 25
>
> **Для кого.** Тебе нужны данные: для проекта, для статьи или чтобы
> проверить запросы. Java и Maven ты знаешь, тесты на JUnit видел.
> О лицензиях и о том, как устроены наборы данных, знать ничего не нужно.
>
> **Что будет.** Три вопроса, которые задают лицензии раньше, чем нажать
> «скачать». Программа, которая не берёт чужие данные и говорит почему.
> И два файла, без которых твой собственный набор тоже никто не сможет
> взять.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем свои данные

Заказчик попросил показать отчёты для проката велосипедов. Своих поездок
у программы ещё нет, и ты нашёл в сети готовый набор: станции, велосипеды,
полмиллиона поездок. Загрузил, написал запросы, показал отчёты, получил
оплату. Через месяц понадобилось сослаться на источник. Ты открыл страницу
набора, дочитал её до последней строки и увидел слово, которого раньше
не заметил: NonCommercial. «Не для коммерции».

Отчёты придётся собирать заново: все числа в них — из этого набора. С ними
уйдут снимки экрана, примеры в описании и тесты, которые ждут столько-то
поездок за июль. Код останется, но показать его будет не на чем.

Если ты пришёл за одним ответом, вот он. Лицензию читают до скачивания
и задают ей три вопроса. Можно ли брать данные в платную работу? Надо ли
называть автора? Надо ли отдавать своё на тех же условиях? А если лицензии
на странице нет, данные не берут, пока не ответит автор.

**Набор данных** — это таблицы, которые собрали вместе, описали и отдали
другим. Взял чужой набор — живёшь по решениям его автора: какие там
столбцы, сколько строк, когда он что-нибудь поправит. Свой набор делают
под свою задачу. И делают его теми же руками и привычками, что и программу:

| у кода | у набора данных |
|---|---|
| лицензия в репозитории | лицензия набора и всего чужого, что в него вошло |
| версия, которую после выхода не правят | то же: новые данные — новая версия |
| сборка одной командой | программа, которая пишет таблицы, и каждый раз одни и те же |
| тесты | проверки: ссылки между таблицами целы, числа сошлись |

🔑 Набор данных — тот же код: у него есть лицензия, версия, сборка и тесты.

На этой мысли стоит весь цикл. К статье 13 у тебя будет готовая база
в Postgres, собранная своей программой, и проверка для того, кто её
скачает. Начинаем с лицензии: она решает раньше первой строки кода.

Статья показывает, как лицензию читает программист. Это не юридический
совет: со спорным случаем идут к юристу.

### Песочница

Данные серии — велопрокат города Ольховска: станции, велосипеды, клиенты
и поездки. Город, прокат и люди выдуманы. Велопроката в `hammerhall-data`
нет — это пример для статьи.

Программа, которая сделает эти данные, называется `velo`. Это маленький
проект Maven на Java 25, от статьи к статье он растёт. Создай папку `velo`
и положи в неё файлы из «Примера целиком», он в конце статьи. Там же
и строки `import`: в коротких кусках их нет. Собери:

```bash
mvn verify
```

```
[INFO] Tests run: 26, Failures: 0, Errors: 0, Skipped: 0
…
[INFO] BUILD SUCCESS
```

---

## Часть 1. Три вопроса к лицензии

### Лежит открыто — ещё не «бери»

**Лицензия** — это условия, на которых автор разрешает пользоваться своей
работой. Кнопка «скачать» — не разрешение, она только отдаёт файл.

А если о лицензии на странице ни слова? Для кода на это отвечает
[документация GitHub](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository).
Репозиторий без лицензии живёт по обычному авторскому
праву: смотреть можно, а взять к себе в проект, раздавать и переделывать —
нет. С чужими таблицами осторожнее поступать так же. Напиши автору или ищи
другой набор.

### Готовые условия

Сочинять условия самому не нужно, есть готовые. Для текстов, снимков
и данных их составила организация **Creative Commons**. Названия её
лицензий собраны из букв: BY значит «назови автора», NC — «не для
коммерции», SA — «делись так же». Отдельно стоит CC0, она почти ничего
не просит. Для баз данных есть ещё ODbL, а для программ — знакомая тебе
MIT.

Вот как они отвечают на три вопроса:

| лицензия | в платную работу | назвать автора | делиться так же |
|---|---|---|---|
| [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt) | да | нет | нет |
| [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en) | да | да | нет |
| [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en) | да | да | да |
| [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) | да | да | да |
| [MIT](https://opensource.org/license/mit) | да | да | нет |
| [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/legalcode.en) | **нет** | да | нет |
| [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.en) | **нет** | да | да |

**Платная работа.** В тексте CC BY-NC 4.0 некоммерческим названо то, что
«not primarily intended for or directed towards commercial advantage or
monetary compensation»: главная цель — не выгода и не оплата. Creative
Commons
[поясняет](https://wiki.creativecommons.org/NonCommercial_interpretation):
смотреть надо на дело, а не на того, кто его делает. Компании такой набор
закрыт не всегда. А одиночке с платным заказом он не подойдёт.

**Автор.** Главное, о чём просит CC BY: назвать автора, дать ссылку
на лицензию и сказать, менял ли ты данные. Форма свободная, лишь бы
разумная. MIT проще, но строже к форме: её текст вместе со строкой
об авторе кладут в каждую копию.

**Делись так же.** По-английски это share-alike. Ты переделал чужой набор
и раздаёшь то, что получилось. Тогда и отдавать его придётся под той же
лицензией или под той, которую она считает совместимой.

⚠️ CC BY и CC BY-NC на странице набора отличаются двумя буквами, а ответ
на первый вопрос у них противоположный. Читай название до конца.

### Код вместо названия

Одну и ту же лицензию пишут по-разному: «CC BY 4.0», «Attribution 4.0
International», а у справочника городов
[GeoNames](https://www.geonames.org/export/) — «cc-by licence». Человек
догадается, программа — нет.

Поэтому есть **SPDX** — список распространённых лицензий, где у каждой
короткий код: `CC-BY-4.0`, `ODbL-1.0`, `MIT`. Номер версии входит в код,
потому что у версий разные тексты. В песочнице по этому коду находят
значение перечисления:

```java
CC_BY_4_0("CC-BY-4.0", "CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/",
        true, true, false),                              // платная работа — да, автор — да, так же — нет
…
public static License bySpdx(String spdx) {
    for (License l : values()) {
        if (l.spdx.equals(spdx)) return l;
    }
    throw new IllegalArgumentException("незнакомая лицензия: " + spdx);
}
```

На `CC-BY-3.0` метод бросит исключение, хотя рядом лежит похожая
`CC-BY-4.0`. Вернуть похожую — значит ответить за текст, которого никто
не открывал. Нужна новая лицензия — открой её, ответь на три вопроса
и допиши строку в перечисление и в таблицу теста.

### Зачем ответы записаны дважды

Те же семь строк стоят в `LicenseTest`, в таблице `@CsvSource`: так JUnit
получает по одному прогону теста на строку. Повтор нарочный. Три
`true` и `false` подряд легко перепутать, и на глаз ошибку не видно.
Попробуй: в `License.java`, у `CC_BY_NC_4_0`, поменяй первый `false`
на `true` и собери.

```
[ERROR]   InputCheckTest.acceptsOrRefuses:36
Expecting code to raise a throwable.
[ERROR]   LicenseTest.flagsFromLicenseText:28 [коммерция]
expected: false
 but was: true
```

Второй тест называет вопрос, на который ответили неверно: коммерция.
Первый, о нём в части 2, ждал отказа и не дождался.

Одно слово в коде — и программа впустила бы набор из начала статьи.
Верни `false` на место и собери: `mvn -q compile`.

---

## Часть 2. Отказ раньше кода

### Вход и выпуск

**Выпуск** — папка, которую ты отдаёшь другим: таблицы, описание
и лицензия. Всё чужое, что в неё попадает, назовём **входом**:

```java
public record Input(String name, String origin, License license) {   // что и чьё, откуда, на каких условиях
```

Запись (`record`) — класс, который хранит данные: поля перечислены
в скобках, остальное Java пишет сама.

У велопроката вход один. Станции город публикует сам, на портале открытых
данных, под CC BY 4.0. Портал тоже выдуманный, а лицензия настоящая.
Велосипеды, клиентов и поездки взять негде, их придумает программа.
Таблицы в папке `release` появятся в следующих статьях, а пока там два
текста: `LICENSE` и `SOURCE.md`.

### Под чем отдавать своё

Без лицензии твой набор окажется там же, где набор без единого слова об
условиях: скачать можно, брать нельзя. Для `velo` выбрана CC0 1.0. Кто её
ставит, отказывается от своих прав на работу, насколько позволяет закон, и
отдельной строкой там названы права на базы данных. Такую таблицу можно
положить в платную работу и никого не называть.

Почему не MIT, привычная по коду? Её текст написан для программ, там
везде «the Software». И уведомление об авторе должно ехать с каждой копией,
даже если копия — это таблица в чужих тестах. Но выбрать MIT никто
не мешает. В `hammerhall-data`, фабрике открытых наборов, под ней отдают
многое из того, что целиком сделала программа. Условия там записаны
в паспорте набора, файле с его описанием (о нём —
[статья 11](https://hammerhall.io/ledger/data/11-passport-and-inputs)).
У набора магазина это строка
[`license=MIT`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/sto/dataset.properties#L10).

### Два отказа

Теперь сама проверка. Она знает лицензию выпуска и спрашивает о каждом
входе:

```java
public Input accept(Input in) {
    License l = in.license();
    if (!l.commercial()) {                               // мы обещаем «бери куда угодно» — а тут нельзя
        throw new IllegalArgumentException("вход «%s» не берём: %s запрещает коммерческое использование"
                .formatted(in.name(), l.title()));
    }
    // «делись так же» не мешает, только если выпуск — под той же лицензией
    if (l.shareAlike() && l != release) {
        throw new IllegalArgumentException("вход «%s» не берём: %s требует делиться так же, "
                .formatted(in.name(), l.title()) + "а выпуск — под " + release.title());
    }
    return in;
}
```

Спросим о трёх входах. Поездки и карта выдуманы для пробы, станции — наши.
Сохрани рядом с `pom.xml` файл `CheckInputs.java`:

```java
// CheckInputs.java
import example.velo.source.*;

void main() {
    var check = new InputCheck(InputCheck.VELO_RELEASE);                    // выпуск — под CC0 1.0
    var inputs = List.of(
            new Input("Поездки проката «Колесо»", "https://koleso.example.org/rides", License.CC_BY_NC_4_0),
            new Input("Карта улиц", "https://map.example.org/streets", License.ODBL_1_0),
            new Input("«Станции велопроката», портал открытых данных Ольховска",
                    "https://opendata.example.org/olkhovsk/bike-stations", License.CC_BY_4_0));
    for (Input in : inputs) {
        try {
            IO.println("берём: " + check.accept(in).name());
        } catch (IllegalArgumentException e) {
            IO.println(e.getMessage());
        }
    }
}
```

Это файл целиком. В Java 25 маленькую программу запускают прямо
из исходника, а класс вокруг `main` писать не нужно. `-cp target/classes`
показывает ей классы песочницы:

```bash
java -cp target/classes CheckInputs.java
```

```
вход «Поездки проката «Колесо»» не берём: CC BY-NC 4.0 запрещает коммерческое использование
вход «Карта улиц» не берём: ODbL 1.0 требует делиться так же, а выпуск — под CC0 1.0
берём: «Станции велопроката», портал открытых данных Ольховска
```

Если вместо русских букв видишь кракозябры, напиши сразу после `java` флаг
`-Dstdout.encoding=UTF-8`.

В начале статьи на это ушёл месяц, здесь ответ приходит при первом
запуске. Почему исключение, а не строка в логе? Предупреждение прочтут,
когда отчёты уже собраны. После исключения собирать нечего. Поэтому
в статье 2 программа сначала позовёт `accept` и только потом откроет файл
станций.

### Почему нельзя и «делись так же»

С картой улиц отказ удивляет. Коммерцию ODbL пускает, автора назвать
не жалко. Но под ней пришлось бы выпускать и то, что из карты сделано.
А мы обещали CC0: бери и ничего не должен. Два обещания сразу не выполнить.

Значит, ответ зависит от обеих лицензий, входа и выпуска:

| выпуск | вход | ответ |
|---|---|---|
| CC0 1.0 | CC0, CC BY, MIT | берём |
| CC0 1.0 | CC BY-SA, ODbL | нет: требуют делиться так же |
| CC0 1.0 | CC BY-NC, CC BY-NC-SA | нет: не для коммерции |
| ODbL 1.0 | ODbL | берём |
| ODbL 1.0 | CC BY-SA | нет: «так же» — это под CC BY-SA |

Эта таблица построчно лежит в `InputCheckTest`. Удали из `accept` второй
`if` вместе с комментарием над ним, и покраснеют три её строки: две
для CC0 и последняя.

```
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[4] …
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[5] …
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[9] …
[ERROR] Tests run: 26, Failures: 3, Errors: 0, Skipped: 0
```

Вывод сокращён, а число в квадратных скобках — номер строки в таблице
теста. Во всех трёх ждали отказа, а вход прошёл.

Верни `if` на место. Без него пропажу заметил бы не ты, а автор карты.

Честно о границах: для ODbL проверка строже самой лицензии. Лицензия
отличает базу, сделанную из чужой, от сборника, где чужая база лежит рядом
нетронутой. Сборник целиком переводить под ODbL не нужно, под ней
остаётся только чужая часть. `InputCheck` этой разницы не видит: он знает
лицензию входа, но не знает, что программа сделает со строками. Он
останавливает, а дальше решает человек.

---

## Часть 3. Чужое в своём выпуске

### LICENSE: где своё, а где нет

Станции мы взяли. Стали ли они от этого нашими? Нет, и файл лицензии
говорит об этом первым делом:

```
Таблицы bike, rider и ride сделаны генератором velo. Насколько позволяет закон, их авторы
отказываются от всех авторских и смежных прав на них по CC0 1.0 Universal — текст ниже.

Таблица station — не наша: это «Станции велопроката», портал открытых данных Ольховска,
https://opendata.example.org/olkhovsk/bike-stations, лицензия CC BY 4.0
```

Дальше идёт полный текст CC0. В нём тоже есть оговорка: за чужие права
на ту же работу автор отказа не отвечает. Иначе говоря, своей лицензией
можно отдать только своё.

⚠️ Самая тихая ошибка — собрать выпуск из чужих таблиц и положить рядом
один файл `LICENSE` на всё. Программа не упадёт, тесты зелёные. А каждый,
кто скачает, поверит, что станции тоже ничьи, и автора не назовёт. Условия
нарушит он, а подвёл его ты.

### SOURCE.md: откуда и что изменили

Второй файл отвечает на вопрос «откуда это». В нём записано, что
сгенерировано, что взято и меняли ли взятое. У нас так: «Станции взяты
из открытых данных города без изменений».

Ссылку на автора составляет программа. Метод берёт из входа всё, о чём
просит CC BY:

```java
public static String attribution(Input in) {
    License l = in.license();
    return "%s — %s; лицензия %s (%s)".formatted(in.name(), in.origin(), l.title(), l.url());
}
```

```
«Станции велопроката», портал открытых данных Ольховска — https://opendata.example.org/olkhovsk/bike-stations; лицензия CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)
```

Эта строка и стоит в `SOURCE.md`, в разделе «Ссылки на авторов». Для
нескольких входов есть `attributions`: он пропустит те, чья лицензия
ссылки не просит. «Без изменений» программа не допишет, это знаешь
только ты.

### Тест, который читает документы

Лицензия выпуска названа трижды: в коде, в `LICENSE` и в `SOURCE.md`.
Поправят одно место — разойдутся все три. Поэтому `ReleaseFilesTest`
открывает оба файла и сверяет их с кодом. Поменяй в `InputCheck` лицензию
выпуска на `License.MIT` и собери:

```
[ERROR]   ReleaseFilesTest.licenseFileIsTheReleaseLicense:20
expected: CC0_1_0
 but was: MIT
[ERROR]   ReleaseFilesTest.sourceFileNamesTheReleaseLicense:28
…
but could not find:
  ["MIT"]
```

На месте многоточия Maven печатает весь `SOURCE.md`: искали там «MIT»
и не нашли.

Верни `License.CC0_1_0`. Тест не понимает смысла, он ищет в файлах
название лицензии. Ошибку в самих условиях он пропустит, а забытый файл —
нет.

### Как это в `hammerhall-data`

Справочник стран и городов в той же фабрике поначалу собирали из четырёх
источников. Его лицензия тогда — строка
[в паспорте набора](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/dataset.properties#L7):

```
license=GeoNames и World Bank — CC BY 4.0, Unicode CLDR — Unicode License v3, Wikidata — CC0
```

Источников четыре, лицензий три, и выполнить надо каждую. Одним словом
«CC BY» тут не обойтись. Теперь источников семь, и строка стала длиннее.
В каждом выпуске фабрики рядом с таблицами лежат те же два файла,
`LICENSE` и `SOURCE.md`.

### Чем платим

Свой набор снимает вопрос о чужой лицензии почти целиком: остались одни
станции. Но у него есть цена:

* **о настоящем мире он молчит.** По выдуманным поездкам видно, верно ли
  считает запрос. Как катаются люди, по ним не узнать. Для этого нужен
  настоящий набор, и лицензию придётся читать;
* **его надо сделать.** Числа должны быть похожи на правду, ссылки между
  таблицами — целы, а второй запуск обязан дать то же, что первый. Об этой
  цене остальные четырнадцать статей.

Проверить запросы, показать программу, написать статью — здесь свои данные
выгоднее. Их можно отдать вместе с кодом и ни у кого не спрашивать.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. На странице набора есть кнопка «скачать», а о лицензии ни слова. Что
   это значит и что делать?
2. Чем для тебя отличаются CC BY и CC BY-NC, если за работу платят?
   А если не платят?
3. Почему `bySpdx` на `CC-BY-3.0` бросает исключение, а не возвращает
   `CC-BY-4.0`?
4. Выпуск отдают под ODbL. Возьмёт ли `InputCheck` вход под CC BY-SA?
   А под CC BY-NC?
5. Почему на выпуск со станциями нельзя положить один файл с CC0 на всё?
6. О чём просит CC BY, кроме имени автора? Что из этого программа
   не сможет написать сама?
7. Когда выдуманные данные не помогут, как бы хорошо их ни сделали?

---

## Что дальше

Станциям мы сказали «берём», но где они лежат? На живом сайте, и завтра
там могут поправить строку.
[Статья 2 «Снимок источника»](https://hammerhall.io/ledger/data/2-source-snapshot):
почему прошлый отчёт перестаёт сходиться и как закрепить чужие
данные так, чтобы этого не случилось.

## Первоисточники

* [CC BY 4.0: полный текст](https://creativecommons.org/licenses/by/4.0/legalcode.en) —
  раздел 3: что именно просят указать;
* [CC BY-NC 4.0: полный текст](https://creativecommons.org/licenses/by-nc/4.0/legalcode.en) —
  раздел 1, определение NonCommercial;
* [CC0 1.0: полный текст](https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt) —
  от каких прав отказываются и за что автор не отвечает;
* [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) — разделы 4.4
  и 4.5: что выпускать под той же лицензией, а что нет;
* [SPDX License List](https://spdx.org/licenses/) — коды лицензий и ссылки
  на их тексты.

---

## Пример целиком

Это песочница `velo` после статьи 1. Нужны JDK 25 и Maven. Проверь: в ответе
`mvn -version` должна быть Java 25, иначе сборка упадёт с `release version 25
not supported`. Создай папку `velo` и разложи файлы по путям из первых строк.
Начни с `pom.xml`:

```xml
<!-- pom.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<!-- Песочница velo: генератор данных выдуманного велопроката на чистой Java.
     Зависимости только тестовые: сам генератор запускается без них (java -cp target/classes). -->
<project xmlns="http://maven.apache.org/POM/4.0.0" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>example</groupId>
    <artifactId>velo</artifactId>
    <version>0.1.0-SNAPSHOT</version>

    <properties>
        <!-- Компилируем под Java 25: записи, switch со стрелками, текстовые блоки. -->
        <maven.compiler.release>25</maven.compiler.release>
        <!-- Исходники, ресурсы и выпуск — в UTF-8 на любой ОС: имена станций — кириллица. -->
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
    </properties>

    <dependencyManagement>
        <dependencies>
            <!-- BOM: одна версия на все модули JUnit, чтобы они не разъехались. -->
            <dependency>
                <groupId>org.junit</groupId>
                <artifactId>junit-bom</artifactId>
                <version>6.1.3</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>
        </dependencies>
    </dependencyManagement>

    <dependencies>
        <!-- JUnit 6: тесты, в том числе по таблице (@CsvSource). Версия — из BOM. -->
        <dependency>
            <groupId>org.junit.jupiter</groupId>
            <artifactId>junit-jupiter</artifactId>
            <scope>test</scope>
        </dependency>
        <!-- AssertJ: проверки вида assertThat(x).isEqualTo(y). -->
        <dependency>
            <groupId>org.assertj</groupId>
            <artifactId>assertj-core</artifactId>
            <version>3.27.7</version>
            <scope>test</scope>
        </dependency>
    </dependencies>

    <build>
        <!-- Версии плагинов закреплены: сборка не зависит от того, какой Maven стоит у читателя. -->
        <pluginManagement>
            <plugins>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-resources-plugin</artifactId>
                    <version>3.5.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-compiler-plugin</artifactId>
                    <version>3.16.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-surefire-plugin</artifactId>
                    <version>3.7.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-jar-plugin</artifactId>
                    <version>3.5.1</version>
                </plugin>
            </plugins>
        </pluginManagement>
    </build>
</project>
```

Если держишь песочницу в git, собранное в него не клади:

`.gitignore`:

```
target/
```

Лицензии и проверка входа:

```java
// src/main/java/example/velo/source/License.java
package example.velo.source;

/**
 * Лицензии, под которыми публикуют открытые данные, и три вопроса к каждой. Ответы — из текстов лицензий
 * (адрес — {@link #url()}). Код — идентификатор SPDX: им лицензия записана в описании снимка (статья 2).
 *
 * <ul>
 *   <li>{@code commercial} — можно ли в работу, за которую платят. У «NC» (NonCommercial) — нельзя.</li>
 *   <li>{@code attribution} — надо ли называть автора. У MIT — оставить уведомление об авторе.</li>
 *   <li>{@code shareAlike} — «делись так же»: производное выпускают только под той же лицензией.</li>
 * </ul>
 */
public enum License {
    CC0_1_0("CC0-1.0", "CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/",
            true, false, false),
    CC_BY_4_0("CC-BY-4.0", "CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/",
            true, true, false),
    CC_BY_SA_4_0("CC-BY-SA-4.0", "CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/",
            true, true, true),
    ODBL_1_0("ODbL-1.0", "ODbL 1.0", "https://opendatacommons.org/licenses/odbl/1-0/",
            true, true, true),
    MIT("MIT", "MIT", "https://opensource.org/license/mit",
            true, true, false),
    CC_BY_NC_4_0("CC-BY-NC-4.0", "CC BY-NC 4.0", "https://creativecommons.org/licenses/by-nc/4.0/",
            false, true, false),
    CC_BY_NC_SA_4_0("CC-BY-NC-SA-4.0", "CC BY-NC-SA 4.0",
            "https://creativecommons.org/licenses/by-nc-sa/4.0/", false, true, true);

    private final String spdx;
    private final String title;
    private final String url;
    private final boolean commercial;
    private final boolean attribution;
    private final boolean shareAlike;

    License(String spdx, String title, String url, boolean commercial, boolean attribution,
            boolean shareAlike) {
        this.spdx = spdx;
        this.title = title;
        this.url = url;
        this.commercial = commercial;
        this.attribution = attribution;
        this.shareAlike = shareAlike;
    }

    /** Лицензия по коду SPDX ({@code CC-BY-4.0}); незнакомый код — исключение, а не догадка. */
    public static License bySpdx(String spdx) {
        for (License l : values()) {
            if (l.spdx.equals(spdx)) return l;
        }
        throw new IllegalArgumentException("незнакомая лицензия: " + spdx);
    }

    public String spdx() {
        return spdx;
    }

    /** Название для людей: {@code CC BY 4.0}. */
    public String title() {
        return title;
    }

    /** Где лежит текст лицензии. */
    public String url() {
        return url;
    }

    /** Можно ли в коммерцию. */
    public boolean commercial() {
        return commercial;
    }

    /** Нужна ли ссылка на автора. */
    public boolean attribution() {
        return attribution;
    }

    /** «Делись так же»: производное — только под этой же лицензией. */
    public boolean shareAlike() {
        return shareAlike;
    }
}
```

```java
// src/main/java/example/velo/source/Input.java
package example.velo.source;

import java.util.Objects;

/**
 * Вход набора — чужие данные, которые мы берём в выпуск.
 *
 * @param name    что это и чьё: так оно попадёт в ссылку на автора в {@code SOURCE.md}
 * @param origin  откуда взято — адрес
 * @param license под какой лицензией автор их отдал
 */
public record Input(String name, String origin, License license) {
    public Input {
        Objects.requireNonNull(name, "name");
        Objects.requireNonNull(origin, "origin");
        Objects.requireNonNull(license, "license");
        if (name.isBlank()) throw new IllegalArgumentException("вход без имени");
        if (origin.isBlank()) throw new IllegalArgumentException("вход «" + name + "»: не сказано откуда");
    }
}
```

```java
// src/main/java/example/velo/source/InputCheck.java
package example.velo.source;

import java.util.List;
import java.util.Objects;

/**
 * Можно ли взять вход в наш выпуск. Проверка идёт раньше кода, который вход читает: лицензия решает
 * до первой строки.
 *
 * <p>Наш выпуск открыт для любого дела, в том числе платного. Вход отклоняется, если его лицензия:
 * <ul>
 *   <li>не пускает в коммерцию — тогда мы не сможем пообещать «бери куда угодно»;</li>
 *   <li>требует «делись так же», а лицензия выпуска другая — пришлось бы менять лицензию всего выпуска.</li>
 * </ul>
 * Остальные входы берутся; если лицензия входа требует ссылку на автора, она идёт в {@code SOURCE.md}.
 */
public final class InputCheck {
    /** Лицензия выпуска velo: сгенерированное — в общественное достояние, см. {@code release/LICENSE}. */
    public static final License VELO_RELEASE = License.CC0_1_0;

    private final License release;

    /** @param release лицензия нашего выпуска (у velo — {@link #VELO_RELEASE}) */
    public InputCheck(License release) {
        this.release = Objects.requireNonNull(release, "release");
    }

    /** Вернуть вход, если его можно брать; иначе — исключение с причиной словами. */
    public Input accept(Input in) {
        License l = in.license();
        if (!l.commercial()) {
            throw new IllegalArgumentException("вход «%s» не берём: %s запрещает коммерческое использование"
                    .formatted(in.name(), l.title()));
        }
        // «делись так же» не мешает, только если выпуск — под той же лицензией
        if (l.shareAlike() && l != release) {
            throw new IllegalArgumentException("вход «%s» не берём: %s требует делиться так же, "
                    .formatted(in.name(), l.title()) + "а выпуск — под " + release.title());
        }
        return in;
    }

    /** Ссылки на авторов для {@code SOURCE.md} — у входов, чья лицензия их требует, в порядке входов. */
    public static List<String> attributions(List<Input> inputs) {
        return inputs.stream()
                .filter(in -> in.license().attribution())
                .map(InputCheck::attribution)
                .toList();
    }

    /** Одна ссылка на автора: что и чьё, откуда, под какой лицензией и где её текст. */
    public static String attribution(Input in) {
        License l = in.license();
        return "%s — %s; лицензия %s (%s)".formatted(in.name(), in.origin(), l.title(), l.url());
    }
}
```

Записи для четырёх будущих таблиц. Станция проверяет себя строго, потому что
приходит из чужих данных. Поездка нарочно пропускает даже конец раньше начала,
зачем — в статье 10.

```java
// src/main/java/example/velo/model/Station.java
package example.velo.model;

import java.util.Objects;

/**
 * Станция проката: где стоят велосипеды. Станции не генерируются — они приходят снимком из открытых данных
 * города (статья 2), поэтому конструктор проверяет вход строже, чем у прочих записей.
 *
 * @param id    номер станции у источника, больше нуля
 * @param name  название
 * @param lat   широта, градусы
 * @param lon   долгота, градусы
 * @param docks сколько велосипедов вмещает стойка
 */
public record Station(int id, String name, double lat, double lon, int docks) {
    public Station {
        if (id <= 0) throw new IllegalArgumentException("номер станции должен быть > 0: " + id);
        Objects.requireNonNull(name, "name");
        // isBlank — пустая строка или одни пробелы: у станции без названия источник что-то потерял
        if (name.isBlank()) throw new IllegalArgumentException("станция без названия");
        // широта — от −90 до 90, долгота — от −180 до 180: иначе в снимке перепутаны столбцы
        if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
            String where = lat + ", " + lon;
            throw new IllegalArgumentException("станция " + id + ": координаты вне Земли: " + where);
        }
        if (docks <= 0) {
            throw new IllegalArgumentException("станция %d: мест должно быть > 0: %d".formatted(id, docks));
        }
    }
}
```

```java
// src/main/java/example/velo/model/BikeKind.java
package example.velo.model;

import java.util.Locale;

/** Вид велосипеда. */
public enum BikeKind {
    CLASSIC, ELECTRIC;

    /** Как вид пишется в выпуске: строчными, {@code classic} или {@code electric}. */
    public String code() {
        // Locale.ROOT — правила языка не влияют: у турецкой локали «I» стала бы «ı»
        return name().toLowerCase(Locale.ROOT);
    }
}
```

```java
// src/main/java/example/velo/model/Bike.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * Велосипед.
 *
 * @param id          номер велосипеда, больше нуля
 * @param kind        обычный или электро
 * @param homeStation станция, к которой велосипед приписан
 * @param since       с какого дня велосипед в прокате
 */
public record Bike(long id, BikeKind kind, int homeStation, LocalDate since) {
    public Bike {
        if (id <= 0) throw new IllegalArgumentException("номер велосипеда должен быть > 0: " + id);
        Objects.requireNonNull(kind, "kind");
        Objects.requireNonNull(since, "since");
    }
}
```

```java
// src/main/java/example/velo/model/Rider.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * Клиент проката. Имя выдуманное (как их придумывать, не задевая настоящих людей, — статья 14).
 *
 * @param id     номер клиента, больше нуля
 * @param name   имя
 * @param joined день регистрации
 */
public record Rider(long id, String name, LocalDate joined) {
    public Rider {
        if (id <= 0) throw new IllegalArgumentException("номер клиента должен быть > 0: " + id);
        Objects.requireNonNull(name, "name");
        if (name.isBlank()) throw new IllegalArgumentException("клиент без имени");
        Objects.requireNonNull(joined, "joined");
    }
}
```

```java
// src/main/java/example/velo/model/Ride.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * Поездка: взял велосипед на одной станции, вернул на другой.
 *
 * <p>Конструктор ловит только то, чего нельзя даже записать: нет значения, номер ≤ 0. Правила дела
 * (конец позже начала, цена не меньше нуля) он нарочно не проверяет: в статье 10 в набор закладывают грязь,
 * например поездки, которые кончаются раньше начала, и модель должна её удержать. Правила дела проверяет
 * отдельная проверка набора.
 *
 * @param id          номер поездки, больше нуля
 * @param bikeId      велосипед
 * @param riderId     клиент
 * @param fromStation станция, где взяли
 * @param toStation   станция, где вернули
 * @param startedAt   момент начала (UTC)
 * @param endedAt     момент конца (UTC); порядок с началом не проверяется
 * @param priceKop    цена в копейках
 */
public record Ride(long id, long bikeId, long riderId, int fromStation, int toStation,
                   Instant startedAt, Instant endedAt, long priceKop) {
    public Ride {
        if (id <= 0) throw new IllegalArgumentException("номер поездки должен быть > 0: " + id);
        Objects.requireNonNull(startedAt, "startedAt");
        Objects.requireNonNull(endedAt, "endedAt");
        // нет проверки endedAt.isAfter(startedAt) — см. javadoc записи
    }
}
```

Файлы выпуска. `LICENSE` создают две команды из корня проекта: первая пишет
начало, вторая дописывает полный текст CC0 с сайта Creative Commons. Забудешь
вторую — покраснеет `licenseFileIsTheReleaseLicense`. На Windows запускай
их в Git Bash.

```bash
mkdir -p release
cat > release/LICENSE <<'EOF'
Лицензия выпуска velo

Таблицы bike, rider и ride сделаны генератором velo. Насколько позволяет закон, их авторы
отказываются от всех авторских и смежных прав на них по CC0 1.0 Universal — текст ниже.

Таблица station — не наша: это «Станции велопроката», портал открытых данных Ольховска,
https://opendata.example.org/olkhovsk/bike-stations, лицензия CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/). Пользуясь ею, называйте автора — см. SOURCE.md.

----------------------------------------------------------------------------------------------------

EOF
curl -fsS https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt >> release/LICENSE
```

```markdown
<!-- release/SOURCE.md -->
# velo — данные велопроката Ольховска

Набор-пример: станции, велосипеды, клиенты и поездки городского проката. Город, прокат, люди и имена —
выдуманные; совпадения случайны.

## Что внутри

| файл | что | откуда |
|---|---|---|
| `station.tsv.gz` | станции проката | вход: открытые данные города, снимок |
| `bike.tsv.gz` | велосипеды | генератор `velo` |
| `rider.tsv.gz` | клиенты | генератор `velo` |
| `ride.tsv.gz` | поездки | генератор `velo` |

## Откуда данные

Всё, кроме станций, сделал генератор `velo` — программа, а не чужие базы и не живые люди.
Станции взяты из открытых данных города без изменений. Сборка читает их только со снимка в репозитории
и в сеть не ходит.

## Ссылки на авторов

- «Станции велопроката», портал открытых данных Ольховска — https://opendata.example.org/olkhovsk/bike-stations; лицензия CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)

## Лицензия

Сгенерированное (`bike`, `rider`, `ride`) — CC0 1.0: бери куда угодно, в том числе в платную работу,
ссылаться на нас не нужно. Станции (`station`) — CC BY 4.0 их автора: пользуясь ими, называй автора,
как выше. Текст — в `LICENSE`.
```

Тесты:

```java
// src/test/java/example/velo/source/LicenseTest.java
package example.velo.source;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class LicenseTest {

    /** Три вопроса к каждой лицензии — ответы из её текста. */
    @ParameterizedTest(name = "{0}: коммерция {1}, автор {2}, делись так же {3}")
    @CsvSource(textBlock = """
            # SPDX,         коммерция, ссылка на автора, делись так же
            CC0-1.0,          true,      false,            false
            CC-BY-4.0,        true,      true,             false
            CC-BY-SA-4.0,     true,      true,             true
            ODbL-1.0,         true,      true,             true
            MIT,              true,      true,             false
            CC-BY-NC-4.0,     false,     true,             false
            CC-BY-NC-SA-4.0,  false,     true,             true
            """)
    void flagsFromLicenseText(String spdx, boolean commercial, boolean attribution, boolean shareAlike) {
        License l = License.bySpdx(spdx);

        assertThat(l.commercial()).as("коммерция").isEqualTo(commercial);
        assertThat(l.attribution()).as("ссылка на автора").isEqualTo(attribution);
        assertThat(l.shareAlike()).as("делись так же").isEqualTo(shareAlike);
    }

    @Test
    void unknownLicenseIsRefusedNotGuessed() {
        assertThatThrownBy(() -> License.bySpdx("CC-BY-3.0"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("незнакомая лицензия: CC-BY-3.0");
    }
}
```

```java
// src/test/java/example/velo/source/InputCheckTest.java
package example.velo.source;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class InputCheckTest {

    /** Лицензия выпуска × лицензия входа → берём или почему нет. */
    @ParameterizedTest(name = "выпуск {0}, вход {1} → {2}")
    @CsvSource(textBlock = """
            # выпуск,  вход,             итог
            CC0-1.0,   CC0-1.0,          берём
            CC0-1.0,   CC-BY-4.0,        берём
            CC0-1.0,   MIT,              берём
            CC0-1.0,   CC-BY-SA-4.0,     требует делиться так же, а выпуск — под CC0 1.0
            CC0-1.0,   ODbL-1.0,         требует делиться так же, а выпуск — под CC0 1.0
            CC0-1.0,   CC-BY-NC-4.0,     запрещает коммерческое использование
            CC0-1.0,   CC-BY-NC-SA-4.0,  запрещает коммерческое использование
            ODbL-1.0,  ODbL-1.0,         берём
            ODbL-1.0,  CC-BY-SA-4.0,     требует делиться так же, а выпуск — под ODbL 1.0
            """)
    void acceptsOrRefuses(String release, String input, String verdict) {
        InputCheck check = new InputCheck(License.bySpdx(release));
        Input in = new Input("Пробный вход", "https://data.example.org/try", License.bySpdx(input));

        if (verdict.equals("берём")) {
            assertThat(check.accept(in)).isSameAs(in);
        } else {
            assertThatThrownBy(() -> check.accept(in))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageStartingWith("вход «Пробный вход» не берём: ")
                    .hasMessageContaining(verdict);
        }
    }

    @Test
    void attributionsOnlyWhereLicenseAsks() {
        List<Input> inputs = List.of(
                new Input("Улицы", "https://a.example.org/streets", License.CC0_1_0),
                new Input("«Станции», портал Ольховска", "https://b.example.org/st", License.CC_BY_4_0),
                new Input("Тарифы", "https://c.example.org/fares", License.MIT));

        assertThat(InputCheck.attributions(inputs)).containsExactly(
                "«Станции», портал Ольховска — https://b.example.org/st; "
                        + "лицензия CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)",
                "Тарифы — https://c.example.org/fares; лицензия MIT (https://opensource.org/license/mit)");
    }
}
```

```java
// src/test/java/example/velo/source/ReleaseFilesTest.java
package example.velo.source;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

/** Файлы выпуска {@code release/} говорят о лицензии то же, что код. */
class ReleaseFilesTest {

    @Test
    void licenseFileIsTheReleaseLicense() throws IOException {
        // тесты Maven идут из корня проекта, поэтому путь — от него
        String license = Files.readString(Path.of("release/LICENSE"));

        assertThat(InputCheck.VELO_RELEASE).isEqualTo(License.CC0_1_0);
        assertThat(license).contains("CC0 1.0 Universal", "Statement of Purpose");
    }

    @Test
    void sourceFileNamesTheReleaseLicense() throws IOException {
        String source = Files.readString(Path.of("release/SOURCE.md"));

        assertThat(source).contains("## Ссылки на авторов", InputCheck.VELO_RELEASE.title());
    }
}
```

```java
// src/test/java/example/velo/model/ModelTest.java
package example.velo.model;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ModelTest {

    /** Станция — вход из чужих данных: битую строку снимка конструктор не пропускает. */
    @ParameterizedTest(name = "{0}, {1}, {2}, {3}, {4} → {5}")
    @CsvSource(textBlock = """
            # id, название,          широта, долгота, мест, ошибка
            0,    Вокзальная,        58.0,   35.0,    10,   номер станции должен быть > 0
            1,    ' ',               58.0,   35.0,    10,   станция без названия
            1,    Вокзальная,        135.0,  58.0,    10,   координаты вне Земли
            1,    Вокзальная,        58.0,   35.0,    0,    мест должно быть > 0
            """)
    void brokenStationIsRefused(int id, String name, double lat, double lon, int docks, String error) {
        assertThatThrownBy(() -> new Station(id, name, lat, lon, docks))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining(error);
    }

    @Test
    void rideMayEndBeforeItStarts() {
        // нарочно: такую грязь заложит статья 10, и модель должна её удержать
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 1, 2, start, start.minusSeconds(60), 9900);

        assertThat(ride.endedAt()).isBefore(ride.startedAt());
    }

    @Test
    void bikeKindCodeIsLowercase() {
        assertThat(BikeKind.ELECTRIC.code()).isEqualTo("electric");
    }
}
```
