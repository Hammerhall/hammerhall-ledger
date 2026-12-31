# База в тесте не поднялась за срок: виноват код или раннер

> «Когда сборка врёт» · статья 13 · читать минут 25
>
> **Для кого.** Тесты с базой краснеют через раз, в логе `Could not
> initialize class …` или `Timed out waiting for log output`. Непонятно,
> чинить код или перезапустить сборку. Для опытов хватит JDK 25 и Maven,
> Docker нужен только в части 4, а песочница `vorota` — в «Сломай сам».
>
> **Что будет.** Как из восьми красных тестов достать одну причину
> и понять, чья она: кода или машины, на которой шли тесты. Когда повтор
> честный, а когда он прячет ошибку. Почему тестовая база не успевает
> подняться и какие две настройки это меняют.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем искать первое падение

В пул-реквесте одна правка: новый текст на вывеске лавки. Сборка
красная, и в логе список:

```
[ERROR] Errors:
[ERROR]   KassaTest.emptyOrder » ExceptionInInitializer
[ERROR]   KassaTest.latteWithCroissant » NoClassDefFound Could not initialize class example.lavka.KassaTest
[ERROR]   KassaTest.oneLatte » NoClassDefFound Could not initialize class example.lavka.KassaTest
[ERROR]   MenuTest.lattePrice » NoClassDefFound Could not initialize class example.lavka.WithBase
[ERROR]   MenuTest.noTeaToday » NoClassDefFound Could not initialize class example.lavka.MenuTest
[ERROR]   MenuTest.threeItems » NoClassDefFound Could not initialize class example.lavka.MenuTest
[ERROR]   VyveskaTest.signFitsTheBoard » NoClassDefFound Could not initialize class example.lavka.WithBase
[ERROR]   VyveskaTest.signShowsThePrice » NoClassDefFound Could not initialize class example.lavka.VyveskaTest
[INFO]
[ERROR] Tests run: 8, Failures: 0, Errors: 8, Skipped: 0
```

Кассу и меню никто не трогал, а красные и они. Подвести мог код, а мог
и **раннер** — машина, на которой шла сборка. Начнёшь чинить код,
который прав, — потеряешь день. Перезапустишь не глядя — однажды так
проедет настоящая ошибка.

🔑 Красное говорит, что тест не прошёл. Кто виноват, оно не говорит.

Если ты пришёл за одним ответом, вот он. `Could not initialize class …`
— это следствие: общий класс тестов не поднялся раньше, в другом тесте.
Листай лог вверх до первого падения с другими словами и прочти в нём
строки `Caused by`. Если там вышел срок ожидания базы, скорее всего,
не успела машина, и сборку можно перезапустить один раз. Если не сошлась
проверка, чини код.

Дальше то же самое сделает программа `FirstFailure`. Она прочтёт отчёты
тестов, отбросит следствия и назовёт причину. Строк `import` в коротких
кусках кода нет, полные файлы — в «Примере целиком».

---

## Часть 1. Восемь красных, причина одна

### Повтори у себя

Возьми из «Примера целиком» шесть файлов папки `opyt` и `FirstFailure`.
Положи их по путям из первых строк в папку `vorota`, а если песочницы
нет — в пустую. `opyt` — отдельный маленький проект: вывеска и касса
лавки, три класса тестов, всего восемь тестов. Запусти его дважды:

```bash
mvn -f opyt test
MASHINA=zanyata mvn -f opyt test
```

Первый раз всё зелёное. Во второй раз в конце лога тот самый список
из восьми строк, хотя в коде между запусками не изменилось ни буквы.

Все три класса тестов наследуют один общий, и цены лежат в его
статическом поле:

```java
abstract class WithBase {

    static final Map<String, Integer> PRICES = startBase();       // один раз, при первом обращении к классу

    private static Map<String, Integer> startBase() {
        if ("zanyata".equals(System.getenv("MASHINA"))) {         // машина занята, база не успела за срок
            throw new IllegalStateException("Container startup failed for image postgres:17-alpine",
                    new IllegalStateException("Timed out waiting for log output matching "
                            + "'.*database system is ready to accept connections.*\\s'"));
        }
        return Map.of("латте", 250, "эспрессо", 150, "круассан", 180);
    }
}
```

Так часто живёт и настоящая база для тестов: контейнер в статическом
поле, один на весь прогон. Поднимает его **Testcontainers** —
библиотека, которая из кода тестов запускает контейнеры Docker. Как
с ней писать тесты, рассказано в статье
[«Тест с настоящей базой»](https://hammerhall.io/ledger/testing/7-real-database).

В опыте настоящей базы нет. Вместо неё карта с ценами, занятую машину
изображает переменная `MASHINA`, а слова отказа взяты у Testcontainers
2.0.5.

### Почему красные и остальные семь

Java готовит класс к работе один раз: заполняет его статические поля
и больше к ним не возвращается. Если на этом шаге вылетело исключение,
она помечает класс негодным и второй раз не пробует. Так велит
спецификация языка.

Поэтому настоящую ошибку видит только первый, кто обратился к классу.
Ему достаётся `ExceptionInInitializerError` с причиной внутри. Все
следующие получают `NoClassDefFoundError` со словами
`Could not initialize class`. Восемь красных тестов — это одна попытка
поднять базу.

⚠️ Имя `NoClassDefFoundError` сбивает с толку. Оно зовёт искать
пропавшую библиотеку, а класс на месте. Смотри на слова после имени.

Так же отвечают и другие инструменты, когда первая попытка уже
провалилась:

* Spring — `ApplicationContext failure threshold (1) exceeded`: контекст
  не поднялся в одном из прошлых тестов;
* Testcontainers —
  `Previous attempts to find a Docker environment failed`: Docker уже
  искали и не нашли.

Увидел одну из трёх строк — первое падение стоит выше.

### Где оно лежит

В списке внизу лога у первого падения слов нет, там одно
`ExceptionInInitializer`. Слова выше, под именем теста. Лог здесь
сокращён, стек убран:

```
[ERROR] example.lavka.KassaTest.emptyOrder -- Time elapsed: … s <<< ERROR!
java.lang.ExceptionInInitializerError
…
Caused by: java.lang.IllegalStateException: Container startup failed for image postgres:17-alpine
…
Caused by: java.lang.IllegalStateException: Timed out waiting for log output matching '.*database system is ready to accept connections.*\s'
```

Каждое `Caused by` отвечает на вопрос «а это почему?». Контейнер
не поднялся, потому что вышел срок, за который база должна была написать
в лог «готова». У настоящих Testcontainers между этими двумя строками
есть ещё две, `Retry limit hit with exception`
и `Could not create/start container`. Нового они не говорят.

Кто упадёт первым, решает порядок классов. В `opyt/pom.xml` он задан
по алфавиту, чтобы у всех вывод совпал. Без этой настройки Surefire,
плагин Maven для тестов, берёт порядок файлов на диске, а он на разных
машинах может быть разным. Тогда одна и та же беда сегодня красит
`KassaTest`, завтра `MenuTest`, и кажется, что тесты падают где попало.

### Пусть найдёт программа

После каждого прогона Surefire кладёт в `target/surefire-reports`
отчёты, по файлу `TEST-*.xml` на класс. Там всё то же, но в полях: имя
теста, исключение, стек. Отдай эту папку программе:

```bash
java src/main/java/example/vorota/FirstFailure.java opyt/target/surefire-reports
```

```
отчётов: 3, красных тестов: 8, следствий: 7
машина · KassaTest.emptyOrder
    Timed out waiting for log output matching '.*database system is ready to accept connections.*\s'
Итог: машина
```

Семь следствий отброшены, осталась одна строка. Вывеска ни при чём.

Тесты с базой часто гоняет другой плагин, Failsafe. Его отчёты в том
же виде лежат в `target/failsafe-reports`.

---

## Часть 2. Чьё оно

### Признаки

Первое падение найдено, теперь надо решить, чьё оно. Хватает одного
вопроса: успел ли тест спросить код?

| что в первом падении | чьё | почему |
|---|---|---|
| проверка не сошлась, `expected: … but was: …` | код | база поднялась, код ответил, и ответ неверный |
| `Timed out waiting for …` | машина | база не успела, до кода дело не дошло |
| `Could not find a valid Docker environment` | машина | Docker не запущен |
| `No space left on device` | машина | на диске нет места |
| `Wait strategy failed. Container exited with code 1` | не понял | контейнер запустился и упал сам |
| всё остальное | не понял | решает человек |

### Когда виноват код

Теперь ошибись по-настоящему. В `Lavka.total` замени `total +=`
на `total =`, и касса запомнит только последнюю покупку. Запусти тесты
без `MASHINA`, потом программу:

```bash
mvn -f opyt test
java src/main/java/example/vorota/FirstFailure.java opyt/target/surefire-reports
```

```
отчётов: 3, красных тестов: 1, следствий: 0
код · KassaTest.latteWithCroissant
    expected: 430 but was: 180
Итог: код
```

База поднялась, латте с круассаном посчитали и ошиблись на 250 рублей.
Повторять такое незачем. Верни `total +=`.

### Как решает программа

```java
static Reason explain(Failure failure) {
    if (failure.assertion()) {
        return new Reason(Answer.CODE, failure.test(), words(failure.deepest()));
    }
    for (Sign sign : SIGNS) {
        for (String exception : failure.chain()) {
            if (exception.contains(sign.words())) {
                return new Reason(sign.answer(), failure.test(), words(exception));
            }
        }
    }
    return new Reason(Answer.UNCLEAR, failure.test(), words(failure.deepest()));
}
```

* `assertion` — проверка ли не сошлась. В отчёте это видно без догадок:
  такое падение Surefire записывает как `<failure>`, а любое другое
  исключение как `<error>`. Спрашивают об этом первым. Тест может сам
  сравнивать тексты, где есть `Timed out`, и машина тут ни при чём.
* `chain` — исключение теста и все его `Caused by`.
* `SIGNS` — признаки из таблицы, по порядку. Подошёл первый, остальные
  не спрашивают.

### Контейнер, который упал сам

Порядок признаков нужен вот зачем. Команду базы написали с опечаткой,
`max_conections` вместо `max_connections`. Настоящие Testcontainers
2.0.5 ответили так (стек убран, образ — местный Postgres 16):

```text
Caused by: org.testcontainers.containers.ContainerLaunchException: Container startup failed …
Caused by: org.rnorth.ducttape.RetryCountExceededException: Retry limit hit with exception
Caused by: org.testcontainers.containers.ContainerLaunchException: Could not create/start container
Caused by: java.lang.IllegalStateException: Wait strategy failed. Container exited with code 1
Caused by: org.testcontainers.containers.ContainerLaunchException: Timed out waiting for log output …
```

⚠️ Внизу тот же вышедший срок, что и у занятой машины. Но строкой выше
сказано, что контейнер вышел с кодом 1 и ждать было уже некого. Повтор
упадёт точно так же, потому что опечатка никуда не денется. Поэтому
упавший контейнер программа ищет раньше, чем срок. Отвечает она
«не понял»: почему он упал, знает только его собственный лог.

### «Не понял» — тоже ответ

«Не понял» — родня «не проверено»
из [статьи 2](https://hammerhall.io/ledger/assurance/2-check-that-never-fails).
Программа не угадывает, а зовёт человека. Когда причин несколько,
«машина» в итоге стоит, только если других ответов нет: своя ошибка
рядом со сбоем важнее сбоя.

Цвета программа не меняет: при любом красном она выходит с кодом 1, даже
если виновата машина. В workflow её ставят отдельным шагом, сразу после
тестов:

```yaml
# фрагмент: шаг после mvn verify
- name: Чьё красное
  if: failure()                                   # только если раньше что-то упало
  run: java src/main/java/example/vorota/FirstFailure.java target/surefire-reports
```

По документации GitHub, `failure()` верно, когда упал любой из прошлых
шагов. Задача при этом остаётся красной, и ворота закрыты. Программа
только подписывает, почему. Стоит у тебя правило из статьи 4 — допиши ему
строку: `new Need("Чьё красное", Map.of(), "программа читает отчёты с диска")`.

Ошибиться она может. Проверка «ответ пришёл за две секунды» не сойдётся
и на медленной машине, а программа скажет «код». Зато это ошибка
в безопасную сторону: код лишний раз перечитают, но не повторят вслепую.

---

## Часть 3. Один повтор

### Что доказывает повтор

На странице прогона есть кнопка «Re-run jobs», в терминале то же делает
`gh run rerun` с флагом `--failed`. По документации GitHub, повтор берёт
тот же коммит, что и первый прогон. Код прежний, поэтому зелёное после
повтора говорит о нём: на этом коммите все проверки дошли до конца
и сошлись.

Верно это, только если первый прогон до проверки не дошёл и ответа
о коде у тебя ещё не было. Если ответ был, повтор его не отменяет.

### Можно — нельзя

| что случилось | повтор | почему |
|---|---|---|
| первое падение — «машина» | один раз | ответа о коде ещё нет |
| проверка не сошлась | нельзя | ответ есть, и он красный |
| «не понял» | нельзя, пока не прочёл | там может быть что угодно |
| «машина», а правка меняет саму базу: образ, команду, миграцию | нельзя | срок мог выйти из-за правки |
| повтор упал с теми же словами | нельзя | это уже не случай, ищи причину: часть 4 |

Вторая строка самая важная. Тест, который на одном коммите то красный,
то зелёный, обычно нашёл ошибку, просто она видна не каждый раз.
Например, два потока пишут в одно поле, и обгоняет то один, то другой.

🔴 Повторять, пока не позеленеет, нельзя. Редкая ошибка однажды
промолчит, и зелёное будет значить только то, что попыток хватило.
Красное, которое нашло ошибку, лечат правкой.

### Запиши случай

До повтора скопируй три вещи: день, ссылку на прогон и первую строку
причины.

```text
2026-12-30 | https://github.example/gorod/lavka/actions/runs/1 | Timed out waiting for log output
```

Записывают до, потому что после повтора красное уходит с глаз. GitHub
показывает последнюю попытку, а прежняя прячется в списке «Latest».
Хватит файла или одной общей задачи, куда дописывают строки.

Одна строка ничего не значит. Три одинаковых за месяц — уже не случай,
а задача: у машины есть причина, и её пора убрать. Числа взяты
для примера, выбери свои.

### Чего не делать

* **Растягивать срок.** Вместо минуты прогон будет стоять три, и только
  потом покраснеет. Причина останется, а каждая настоящая поломка базы
  тоже подорожает втрое.
* **Ставить `@Disabled`.** Тест перестанет мешать, потому что перестанет
  проверять. Сборка зелёная, а касса без присмотра.
* **Повторять упавший тест внутри сборки.** Сборка позеленеет сама,
  и о редкой ошибке никто не узнает.

У всех трёх одна беда: красное исчезает, а причина нет.

---

## Часть 4. Почему база не успела

### Она ждёт диск

Записать на диск — значит отдать данные системе. Та складывает
их в память и пишет, когда ей удобно. Пропадёт питание — пропадёт и то,
что не успело лечь. Поэтому Postgres после каждой транзакции зовёт
**`fsync`**: просит систему дождаться, пока записанное окажется
на диске, и сам стоит и ждёт. Так же он поступает с новыми файлами,
когда заводит базу.

Настоящей базе без этого нельзя. А тестовая живёт, пока идут тесты.
Восстанавливать её никто не будет, но диск она ждёт так же честно.

### Сколько раз

До готовности Testcontainers дают базе 60 секунд и ждут, пока строка
«ready to accept connections» появится в логе дважды. Дважды потому, что
официальный образ сначала создаёт пустую базу программой `initdb`. Потом
он поднимает сервер для себя, заводит пользователя, останавливает сервер
и запускает его уже для всех.

Сколько раз за это время база ждёт диск, можно посчитать, если
подставить вместо `fsync` свой вызов со счётчиком. Для последнего
столбца подставной вызов ещё и медлил по 10 мс. Снято на Postgres 16
со сценарием запуска из официального образа, время — середина из трёх
запусков на этой машине:

| как запустили | ждала диск, раз | поднялась, если диск медлит |
|---|--:|--:|
| `postgres` | около 1 330 | за 18 с |
| `postgres -c fsync=off` | 995 | за 14 с |
| она же и `--no-sync` для `initdb` | 0 | за 2 с |

Раздели 60 секунд на 1 330 просьб, выйдет 45 мс на каждую. Пока диск
отвечает быстрее, база успевает. Стал отвечать медленнее — срок вышел,
а в коде не изменилось ни буквы.

Вторая строка показывает ещё одно. `fsync=off` действует на сервер,
а `initdb` — отдельная программа, и её 995 просьб остаются. Ей нужен
свой флаг `--no-sync`. В документации Postgres о нём сказано, что
он полезен для тестов и не годится для рабочей базы.

### Настройка, которая пропала молча

Testcontainers всё это знают и запускают базу командой
`postgres -c fsync=off`. Но вот тестам понадобилось больше соединений,
и в коде появилась своя команда:

```java
// фрагмент: так fsync=off пропадает
new PostgreSQLContainer("postgres:17-alpine")
        .withCommand("postgres -c max_connections=200")
```

`withCommand` не дополняет прежнюю команду, а заменяет её целиком.
Ошибки нет, предупреждения тоже, тесты зелёные. База просто снова ждёт
диск.

Посмотри, сколько это стоит. Нужен Docker, а из «Примера целиком» —
`dve-bazy.sh`. Он поднимает базу дважды, спрашивает у неё `SHOW fsync`
и делает 2 000 записей, каждую своей транзакцией:

```bash
bash dve-bazy.sh
```

```
postgres -c max_connections=200
on
Time: 243.711 ms
postgres -c fsync=off -c max_connections=200
off
Time: 34.929 ms
```

Время — середина из трёх запусков на этой машине, на Postgres 16. Диск
у неё быстрый, у тебя числа будут свои. Смотри на две вещи: `on` против
`off` и во сколько раз отличается время.

На медленном диске от этой строки зависит, успеет ли база вообще. Диск
задержали на 50 мс и подняли базу настоящими Testcontainers, снова
трижды. С командой по умолчанию она встала за 56 секунд, впритык.
С командой про `max_connections` срок вышел, и в логе появилось то самое
`Timed out waiting for log output`. А так хватило 5 секунд:

```java
// фрагмент: своя команда вместе с тем, что ставили за тебя
new PostgreSQLContainer("postgres:17-alpine")
        .withCommand("postgres", "-c", "fsync=off", "-c", "max_connections=200")
        .withEnv("POSTGRES_INITDB_ARGS", "--no-sync")
```

Чтобы настройка не пропала снова, спроси о ней тестом. Строка
для проекта, где есть `JdbcTemplate`:

```java
// фрагмент: проверка в любом тесте с базой
assertThat(jdbc.queryForObject("SHOW fsync", String.class)).isEqualTo("off");
```

### Чем платим

По документации Postgres, если без `fsync` упадёт сама база, данные
останутся целы. А после внезапного сбоя системы они могут испортиться
так, что базу уже не починить. Поэтому выключать `fsync` там советуют,
только если всю базу легко создать заново.

🔴 Обе настройки — для базы, которая живёт один прогон тестов. На стенде
и в бою `fsync` не выключают, даже если медленно.

Лечит это только ожидание диска. Образ всё равно надо скачать,
а контейнер запустить. Если срок снова вышел, а `SHOW fsync` отвечает
`off`, причина в чём-то другом, и искать её надо на самой машине.

---

## Сломай сам

Нужна песочница `vorota` после
[статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
Возьми из «Примера целиком» остальные файлы и собери её через
`mvn verify`: она зелёная целиком, а `opyt` при этом не запускается.
Во всех трёх поломках портится `FirstFailure`, а в первой ещё и сам опыт.
После каждой верни всё как было.

**1. Прими «не понял» за машину.** В последней строке `explain` замени
`Answer.UNCLEAR` на `Answer.MACHINE`. Теперь пусть в базе товар
переименовали, а кассе не сказали: в `WithBase` напиши `"круасан"`
с одной «с» и запусти `mvn -f opyt test`, потом программу:

```
отчётов: 3, красных тестов: 1, следствий: 0
машина · KassaTest.latteWithCroissant
    Cannot invoke "java.lang.Integer.intValue()" because the return value of "java.util.Map.get(Object)" is null
Итог: машина
```

Касса сломана, а её отправляют на повтор. `mvn verify` поломку заметит:
покраснеют два образца, пятый и шестой, «остались одни следствия»
и «незнакомое исключение».

**2. Возьми последнее падение вместо первого.** Первую строку метода
`reasons` замени на `List<Failure> first = List.of(red.getLast());`.
Снова запусти `opyt` с `MASHINA=zanyata`, и программа ответит так:

```
отчётов: 3, красных тестов: 8, следствий: 7
не понял · VyveskaTest.signShowsThePrice
    Exception java.lang.NoClassDefFoundError: Could not initialize class example.lavka.WithBase [in thread "main"]
Итог: не понял
```

Имя вывески, той самой, что правили в пул-реквесте, и ни слова о базе.
По такому ответу пойдут чинить невиновного.

**3. Забудь про упавший контейнер.** Удали из `SIGNS` строку
`Wait strategy failed. Container`. В `mvn verify` краснеет один образец:

```
expected:
  "не понял · KassaTest.t0
      Wait strategy failed. Container exited with code 1
  Итог: не понял
  "
 but was:
  "машина · KassaTest.t0
      Timed out waiting for log output
  Итог: машина
  "
```

Опечатка в команде базы притворилась медленной машиной, и повторять
её можно вечно.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Восемь тестов красные, а базу поднимали один раз. Откуда взялись
   остальные семь падений?
2. Почему `NoClassDefFoundError` зовёт искать не там?
3. Вчера первым упал `KassaTest`, сегодня `MenuTest`, причина та же. Что
   поменялось?
4. Чем `<failure>` в отчёте отличается от `<error>` и почему о нём
   спрашивают первым?
5. В самом низу цепочки `Timed out waiting for log output`. Когда
   виновата всё-таки не машина?
6. Почему зелёное после повтора говорит о коде? Когда оно не говорит
   ничего?
7. Диск отвечает за 50 мс, база просит его 1 330 раз. Успеет ли она
   за 60 секунд? А если просьб 995?
8. Команду контейнера написали свою, и тесты зелёные. Что могло пропасть
   и чем это проверить?

---

## Что дальше

Здесь тесты краснели, хотя код был прав. Бывает и наоборот: сборка
зелёная, а тесты в ней не запускались. Какие строки `pom.xml` так умеют —
в следующей статье.

## Первоисточники

* [Java Language Specification, 12.4.2](https://docs.oracle.com/javase/specs/jls/se25/html/jls-12.html#jls-12.4.2)
  — по шагам, как готовят класс и почему второй попытки нет;
* [PostgreSQL: Non-Durable Settings](https://www.postgresql.org/docs/current/non-durability.html)
  — что ещё выключают ради скорости и чем это грозит;
* [PostgreSQL: initdb](https://www.postgresql.org/docs/current/app-initdb.html)
  — флаг `--no-sync` и для чего он;
* [Сценарий запуска образа Postgres](https://github.com/docker-library/postgres/blob/master/docker-entrypoint.sh)
  — где база поднимается дважды и куда попадает `POSTGRES_INITDB_ARGS`;
* [GitHub: Re-running workflows and jobs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs)
  — сколько дней доступен повтор и где лежит прошлая попытка.

---

## Пример целиком

Это песочница `vorota` после статьи 2 и программа рядом с ней. `Gate`
и `ControlTest` не меняются: программа читает отчёты тестов,
а не пул-реквест. Папка `opyt` — отдельный проект, `mvn verify`
песочницы её не видит.

Программа, она живёт без песочницы и без библиотек:

```java
// src/main/java/example/vorota/FirstFailure.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.stream.Stream;

import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/** Читает отчёты тестов, отбрасывает следствия и говорит, чьё первое падение: кода или машины. */
public class FirstFailure {

    /** Чьё красное. Порядок важен: «машина» отвечает, только если других причин нет. */
    enum Answer {
        CODE("код"), UNCLEAR("не понял"), MACHINE("машина");

        final String word;

        Answer(String word) {
            this.word = word;
        }
    }

    /** Красный тест: имя, не сошлась ли проверка, и исключения от верхнего до самого глубокого. */
    record Failure(String test, boolean assertion, List<String> chain) {

        String deepest() {
            return chain.getLast();
        }

        boolean isConsequence() {
            return chain.stream().anyMatch(FirstFailure::isConsequence);
        }
    }

    /** Причина: чья она, в каком тесте и какими словами. */
    record Reason(Answer answer, String test, String words) {
    }

    /** Признак и ответ. */
    record Sign(String words, Answer answer) {
    }

    private static final List<String> CONSEQUENCES = List.of(
            "Could not initialize class ",                            // Java: класс уже не поднялся
            "Previous attempts to find a Docker environment failed",  // Testcontainers: Docker уже искали
            "ApplicationContext failure threshold ");                 // Spring: контекст уже не поднялся

    private static final List<Sign> SIGNS = List.of(                  // по порядку, первый подошедший — ответ
            new Sign("Wait strategy failed. Container", Answer.UNCLEAR),   // контейнер упал сам
            new Sign("Timed out waiting for", Answer.MACHINE),
            new Sign("Could not find a valid Docker environment", Answer.MACHINE),
            new Sign("No space left on device", Answer.MACHINE));

    static Reason explain(Failure failure) {
        if (failure.assertion()) {
            return new Reason(Answer.CODE, failure.test(), words(failure.deepest()));
        }
        for (Sign sign : SIGNS) {
            for (String exception : failure.chain()) {
                if (exception.contains(sign.words())) {
                    return new Reason(sign.answer(), failure.test(), words(exception));
                }
            }
        }
        return new Reason(Answer.UNCLEAR, failure.test(), words(failure.deepest()));
    }

    static List<Reason> reasons(List<Failure> red) {
        List<Failure> first = red.stream().filter(failure -> !failure.isConsequence()).toList();
        if (first.isEmpty()) {                                        // первого падения нет, но след остался
            first = red.stream().filter(failure -> !isConsequence(failure.deepest())).limit(1).toList();
        }
        List<Reason> reasons = new ArrayList<>();
        for (Reason reason : first.stream().map(FirstFailure::explain).toList()) {
            if (reasons.stream().noneMatch(known -> known.words().equals(reason.words()))) {
                reasons.add(reason);                                  // одинаковые слова — одна причина
            }
        }
        reasons.sort(Comparator.comparing(Reason::answer));
        return reasons;
    }

    /** Печатает причины. Цвета не меняет, код выхода: 0 — красных нет, 1 — есть, 2 — отчётов нет. */
    static int run(Path reports, PrintStream out) throws Exception {
        List<Path> files = files(reports);
        if (files.isEmpty()) {
            out.println("не проверено: нет отчётов TEST-*.xml в " + reports);
            return 2;
        }
        List<Failure> red = new ArrayList<>();
        for (Path file : files) {
            red.addAll(read(file));
        }
        long consequences = red.stream().filter(Failure::isConsequence).count();
        out.println("отчётов: " + files.size() + ", красных тестов: " + red.size()
                + ", следствий: " + consequences);
        if (red.isEmpty()) {
            return 0;
        }
        List<Reason> reasons = reasons(red);
        for (Reason reason : reasons) {
            out.println(reason.answer().word + " · " + reason.test());
            out.println("    " + reason.words());
        }
        out.println("Итог: " + (reasons.isEmpty() ? Answer.UNCLEAR : reasons.getFirst().answer()).word);
        return 1;
    }

    private static List<Path> files(Path reports) throws IOException {
        if (!Files.isDirectory(reports)) {
            return List.of();
        }
        try (Stream<Path> files = Files.list(reports)) {
            return files.filter(file -> file.getFileName().toString().matches("TEST-.+\\.xml"))
                    .sorted().toList();
        }
    }

    /** Красные тесты одного отчёта: failure — проверка не сошлась, error — любое другое исключение. */
    private static List<Failure> read(Path file) throws Exception {
        DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
        factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        Document report = factory.newDocumentBuilder().parse(file.toFile());
        List<Failure> red = new ArrayList<>();
        for (String tag : List.of("failure", "error")) {
            NodeList found = report.getElementsByTagName(tag);
            for (int i = 0; i < found.getLength(); i++) {
                Element test = (Element) found.item(i).getParentNode();
                String type = test.getAttribute("classname").replaceFirst(".*\\.", "");
                String name = test.getAttribute("name");
                red.add(new Failure(name.isEmpty() ? type : type + "." + name, tag.equals("failure"),
                        chain(found.item(i).getTextContent())));
            }
        }
        return red;
    }

    /** Из текста отчёта — только исключения, без стека: первое и все «Caused by». */
    private static List<String> chain(String text) {
        return Arrays.stream(text.strip().split("\\RCaused by: "))
                .map(part -> part.split("\\R\\s+(at |\\.\\.\\. \\d)", 2)[0])
                .map(part -> part.replaceAll("\\s+", " ").strip())
                .toList();
    }

    private static boolean isConsequence(String exception) {
        return CONSEQUENCES.stream().anyMatch(exception::contains);
    }

    /** Слова исключения без имени его класса. */
    private static String words(String exception) {
        return exception.replaceFirst("^[\\w.$]+: ", "");
    }

    public static void main(String[] args) throws Exception {
        System.exit(run(Path.of(args[0]), System.out));
    }
}
```

Её образцы:

```java
// src/test/java/example/vorota/FirstFailureTest.java
package example.vorota;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import static org.assertj.core.api.Assertions.assertThat;

/** Образцы: отчёт пишет сам тест, а программа обязана назвать причину ровно этими словами. */
class FirstFailureTest {

    private static final String ASSERTION = """
            <failure><![CDATA[org.opentest4j.AssertionFailedError:

            expected: 430
             but was: 180
            \tat example.lavka.KassaTest.latteWithCroissant(KassaTest.java:17)
            ]]></failure>""";

    private static final String DEADLINE = """
            <error><![CDATA[java.lang.ExceptionInInitializerError
            \tat java.base/java.lang.reflect.Constructor.newInstance(Constructor.java:483)
            Caused by: java.lang.IllegalStateException: Container startup failed
            \tat example.lavka.WithBase.startBase(WithBase.java:12)
            \t... 8 more
            Caused by: java.lang.IllegalStateException: Timed out waiting for log output
            \t... 10 more
            ]]></error>""";

    private static final String CRASHED = """
            <error><![CDATA[java.lang.IllegalStateException: Container startup failed
            \tat example.lavka.WithBase.startBase(WithBase.java:12)
            Caused by: java.lang.IllegalStateException: Wait strategy failed. Container exited with code 1
            \t... 10 more
            Caused by: java.lang.IllegalStateException: Timed out waiting for log output
            \t... 10 more
            ]]></error>""";

    private static final String CONSEQUENCE = """
            <error><![CDATA[java.lang.NoClassDefFoundError: Could not initialize class WithBase
            \tat java.base/java.lang.reflect.Constructor.newInstance(Constructor.java:483)
            Caused by: java.lang.ExceptionInInitializerError: Exception Container startup failed
            \t... 8 more
            ]]></error>""";

    private static final String NO_DOCKER = error("Could not find a valid Docker environment. See logs");

    /** Образец: какие падения в отчёте и что программа обязана напечатать под первой строкой. */
    record Sample(String name, List<String> failures, String answer) {

        @Override
        public String toString() {
            return name;
        }
    }

    static final List<Sample> SAMPLES = List.of(
            new Sample("проверка не сошлась", List.of(ASSERTION), """
                    код · KassaTest.t0
                        expected: 430 but was: 180
                    Итог: код
                    """),
            new Sample("срок вышел, остальное следствия", List.of(CONSEQUENCE, DEADLINE, CONSEQUENCE), """
                    машина · KassaTest.t1
                        Timed out waiting for log output
                    Итог: машина
                    """),
            new Sample("Docker не запущен", List.of(NO_DOCKER, NO_DOCKER), """
                    машина · KassaTest.t0
                        Could not find a valid Docker environment. See logs
                    Итог: машина
                    """),
            new Sample("контейнер упал сам", List.of(CRASHED), """
                    не понял · KassaTest.t0
                        Wait strategy failed. Container exited with code 1
                    Итог: не понял
                    """),
            new Sample("остались одни следствия", List.of(CONSEQUENCE, CONSEQUENCE), """
                    не понял · KassaTest.t0
                        Exception Container startup failed
                    Итог: не понял
                    """),
            new Sample("незнакомое исключение", List.of(error("Column 'price' not found")), """
                    не понял · KassaTest.t0
                        Column 'price' not found
                    Итог: не понял
                    """),
            new Sample("сбой машины и своя ошибка", List.of(DEADLINE, CONSEQUENCE, ASSERTION), """
                    код · KassaTest.t2
                        expected: 430 but was: 180
                    машина · KassaTest.t0
                        Timed out waiting for log output
                    Итог: код
                    """));

    @TempDir
    Path reports;

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample) throws Exception {
        write(sample.failures());

        Printed printed = ask();

        assertThat(printed.text().split("\n", 2)[1]).isEqualTo(sample.answer());
        assertThat(printed.code()).as("красное остаётся красным").isEqualTo(1);
    }

    @Test
    void allGreen() throws Exception {
        write(List.of("", ""));                                       // два теста, оба без падений

        assertThat(ask()).isEqualTo(new Printed("отчётов: 1, красных тестов: 0, следствий: 0\n", 0));
    }

    @Test
    void noReportsMeansNotChecked() throws Exception {
        assertThat(ask().code()).isEqualTo(2);
    }

    /** Что напечатала программа и с каким кодом вышла. */
    record Printed(String text, int code) {
    }

    private Printed ask() throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        int code = FirstFailure.run(reports, new PrintStream(out, true, StandardCharsets.UTF_8));
        return new Printed(out.toString(StandardCharsets.UTF_8).replace("\r\n", "\n"), code);
    }

    private static String error(String words) {
        return "<error><![CDATA[IllegalStateException: " + words + "\n\tat A.b(A.java:1)]]></error>";
    }

    /** Отчёт в том же виде, что у Surefire: тесты t0, t1, … и под каждым его падение. */
    private void write(List<String> failures) throws IOException {
        StringBuilder xml = new StringBuilder("<testsuite>\n");
        for (int i = 0; i < failures.size(); i++) {
            xml.append("<testcase name=\"t").append(i).append("\" classname=\"example.lavka.KassaTest\">")
                    .append(failures.get(i)).append("</testcase>\n");
        }
        Files.writeString(reports.resolve("TEST-kassa.xml"), xml.append("</testsuite>\n"));
    }
}
```

Опыт, проект `opyt`:

```xml
<!-- opyt/pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- только ради версий библиотек и плагинов -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>opyt</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <properties>
        <java.version>25</java.version>
        <surefire.runOrder>alphabetical</surefire.runOrder>   <!-- порядок классов у всех один -->
    </properties>
    <dependencies>
        <dependency>
            <groupId>org.junit.jupiter</groupId>
            <artifactId>junit-jupiter</artifactId>
            <scope>test</scope>
        </dependency>
        <dependency>
            <groupId>org.assertj</groupId>
            <artifactId>assertj-core</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>
</project>
```

```java
// opyt/src/main/java/example/lavka/Lavka.java
package example.lavka;

import java.util.Map;

/** Лавка: вывеска и касса. Цены приходят из базы. */
final class Lavka {

    private Lavka() {
    }

    static String sign(Map<String, Integer> prices) {
        return "Кофе у городских ворот, латте " + prices.get("латте") + " ₽";
    }

    static int total(Map<String, Integer> prices, String... items) {
        int total = 0;
        for (String item : items) {
            total += prices.get(item);
        }
        return total;
    }
}
```

```java
// opyt/src/test/java/example/lavka/WithBase.java
package example.lavka;

import java.util.Map;

/** Общий класс тестов: одна «база» на весь прогон. Она не настоящая, слова отказа — у Testcontainers. */
abstract class WithBase {

    static final Map<String, Integer> PRICES = startBase();       // один раз, при первом обращении к классу

    private static Map<String, Integer> startBase() {
        if ("zanyata".equals(System.getenv("MASHINA"))) {         // машина занята, база не успела за срок
            throw new IllegalStateException("Container startup failed for image postgres:17-alpine",
                    new IllegalStateException("Timed out waiting for log output matching "
                            + "'.*database system is ready to accept connections.*\\s'"));
        }
        return Map.of("латте", 250, "эспрессо", 150, "круассан", 180);
    }
}
```

```java
// opyt/src/test/java/example/lavka/KassaTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class KassaTest extends WithBase {

    @Test
    void oneLatte() {
        assertThat(Lavka.total(PRICES, "латте")).isEqualTo(250);
    }

    @Test
    void latteWithCroissant() {
        assertThat(Lavka.total(PRICES, "латте", "круассан")).isEqualTo(430);
    }

    @Test
    void emptyOrder() {
        assertThat(Lavka.total(PRICES)).isZero();
    }
}
```

```java
// opyt/src/test/java/example/lavka/MenuTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class MenuTest extends WithBase {

    @Test
    void lattePrice() {
        assertThat(PRICES).containsEntry("латте", 250);
    }

    @Test
    void threeItems() {
        assertThat(PRICES).hasSize(3);
    }

    @Test
    void noTeaToday() {
        assertThat(PRICES).doesNotContainKey("чай");
    }
}
```

```java
// opyt/src/test/java/example/lavka/VyveskaTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class VyveskaTest extends WithBase {

    @Test
    void signShowsThePrice() {
        assertThat(Lavka.sign(PRICES)).contains("250 ₽");
    }

    @Test
    void signFitsTheBoard() {
        assertThat(Lavka.sign(PRICES)).hasSizeLessThan(40);
    }
}
```

База в двух видах, нужен Docker:

```bash
#!/usr/bin/env bash
# dve-bazy.sh — одна и та же база дважды: ждёт диск после каждой записи и не ждёт. Нужен Docker
set -euo pipefail
IMAGE=${IMAGE:-postgres:17-alpine}
trap 'docker rm -fv vorota-opyt >/dev/null 2>&1 || true' EXIT

baza() {                                                     # аргументы — команда контейнера
    docker rm -fv vorota-opyt >/dev/null 2>&1 || true
    docker run -d --name vorota-opyt -e POSTGRES_PASSWORD=vorota-local "$IMAGE" "$@" >/dev/null
    for _ in $(seq 120); do                                  # ждём до минуты
        docker exec vorota-opyt pg_isready -q -h 127.0.0.1 && break
        sleep 0.5
    done
    echo "$*"
    docker exec -i vorota-opyt psql -U postgres -qAt <<'SQL'
SHOW fsync;
CREATE TABLE zapis (n int);
\timing on
DO $$ BEGIN FOR i IN 1..2000 LOOP INSERT INTO zapis VALUES (i); COMMIT; END LOOP; END $$;
SQL
}

baza postgres -c max_connections=200                         # своя команда, о fsync забыли
baza postgres -c fsync=off -c max_connections=200            # своя команда, fsync на месте
```
