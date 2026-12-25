# Одно описание схемы: CREATE TABLE, файл TSV и тест, который не даёт им разойтись

> «Как сделать свою базу данных» · статья 3 · читать минут 20
>
> **Для кого.** Столбец добавили в базу, а в файл с данными забыли, или
> наоборот. Чтобы повторить, нужны JDK 25, Maven и песочница `velo` после
> [статьи 2](https://hammerhall.io/ledger/data/2-source-snapshot). Ставить
> базу для этой статьи не надо.
>
> **Что будет.** Где на самом деле записаны столбцы таблицы и как эти
> записи расходятся. Описание на Java, из которого программа пишет
> и `CREATE TABLE`, и строки файла. И тест, который краснеет, если файл
> схемы отстал от описания.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем описывать таблицу один раз

Попросили новый столбец: сколько на станции стоек с зарядкой. Его дописали
в базу, одной строкой. На следующий день в пустую базу загружали свежий
набор, и загрузка встала:

```
ERROR:  missing data for column "electric_docks"
CONTEXT:  COPY station, line 2: "1	Вокзальная площадь	58.41262	36.23518	30"
```

База ждёт шесть столбцов, а в файле их пять. Программа, которая пишет
файл, о новом столбце не знала. Не знали и описание набора, и заголовок
файла. Столбцы одной таблицы записаны в нескольких местах, а поправили
одно.

Сообщение напечатал Postgres 16. Это база данных, в которую набор ляжет
в конце цикла, а `COPY` — её команда для загрузки файлов, о ней
[статья 13](https://hammerhall.io/ledger/data/13-check-after-download).

Если ты пришёл за одним ответом, вот он. Опиши таблицу один раз, в коде:
имя столбца, тип, пояснение и откуда взять значение. Команду
`CREATE TABLE`, заголовок файла и каждую его строку пусть пишет программа.

🔑 Описание одно, остальное из него пишет программа.

Пример прежний, велопрокат выдуманного города Ольховска: станции,
велосипеды, клиенты, поездки. Велопроката в `hammerhall-data` нет — это
пример для статьи.

### Песочница

Возьми новые файлы из «Примера целиком» и положи их в `velo` поверх
прежних. Там же строки `import`: в коротких кусках их нет. Одного файла
не хватает нарочно, его напишет программа:

```bash
mkdir schema
mvn compile
java -cp target/classes example.velo.schema.Ddl
```

```
schema/velo.sql: таблиц 4
```

Теперь есть что проверять. Собери с тестами, их 45, и все зелёные:

```bash
mvn verify
```

---

## Часть 1. Один столбец, несколько записей

### В файле: TSV

Набор отдают файлами, по одному на таблицу. Простой формат для
этого — **TSV** (tab-separated values), «значения через табуляцию».
Строка файла — строка таблицы, первая — названия столбцов. Так записан
и снимок станций из статьи 2.

Почему не CSV, где поля разделяет запятая? Запятая бывает в самом тексте,
и такое поле берут в кавычки. А если в тексте есть и кавычки, нужны
правила для кавычек. Табуляция в названии станции не встречается почти
никогда. TSV её внутри поля просто запрещает, и других правил
не требуется.

### В базе: DDL

**Схема** — это перечень таблиц: какие в них столбцы, какого типа и как
таблицы связаны. Базе её объясняют командами, которые называют **DDL**
(data definition language), «язык описания данных». Главная из них —
`CREATE TABLE`:

```sql
CREATE TABLE bike (
    id bigint PRIMARY KEY,
    kind text NOT NULL,
    home_station_id integer NOT NULL REFERENCES station (id),
    since date NOT NULL
);
COMMENT ON TABLE bike IS 'Велосипеды';
COMMENT ON COLUMN bike.id IS 'Номер велосипеда';
…
```

* `bigint`, `text`, `date` — типы: большое целое, текст, день;
* `PRIMARY KEY` — первичный ключ, номер строки. Он не повторяется и не
  бывает пустым;
* `NOT NULL` — пустого значения в столбце не будет;
* `REFERENCES station (id)` — ссылка. Велосипед со станции 99 база
  не примет, если такой станции нет;
* `COMMENT` кладёт пояснение прямо в базу. Его увидит каждый, кто
  посмотрит на таблицу, искать описание отдельно не придётся.

### Как расходятся

Сначала обычно пишут так:

```java
// фрагмент: три списка столбцов, и каждый правят отдельно
String ddl = "CREATE TABLE station (id integer, name text, lat double precision, lon double precision, …)";
String header = "id\tname\tlat\tlon\tdocks";
String line = s.id() + "\t" + s.name() + "\t" + s.lat() + "\t" + s.lon() + "\t" + s.docks();
```

`\t` — та самая табуляция. На день написания все три списка верны. Дальше
их правят по отдельности:

| что сделали | что скажет база |
|---|---|
| добавили столбец только в базу | `missing data for column "electric_docks"` |
| добавили только в файл | `extra data after last expected column` |
| переставили два столбца только в базе | ничего |
| забыли поправить пояснение | ничего |

В первых двух случаях загрузка упала, и это удача. Третий хуже. В
`CREATE TABLE` поменяли местами `lat` и `lon`, широту и долготу. Файл
прежний, загрузка прошла, все 16 станций на месте. Вот первая:

```
 id |        name        |   lat    |   lon    
----+--------------------+----------+----------
  1 | Вокзальная площадь | 36.23518 | 58.41262
```

Имён `COPY` не сверял. Ему велели пропустить первую строку, а поля он
раскладывает по порядку. Оба столбца — дроби, база и не заметила. А
Ольховск переехал почти на три тысячи километров, в Иран.

💡 Сверить заголовок с таблицей `COPY` умеет, если попросить:
`HEADER MATCH`. Перестановку это поймает, но уже при загрузке, у того, кто
скачал набор. Лучше, чтобы её не было вовсе.

---

## Часть 2. Описание, из которого пишут всё

### Столбец знает о себе всё

Соберём в одну запись всё, что о столбце надо знать:

```java
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value) {
```

Имя, тип, таблица, на которую он ссылается, и пояснение словами. Последнее
поле, `value`, самое важное: это функция, которая достаёт значение. Дай ей
станцию, и она вернёт, скажем, число мест. `T` — запись, из которой берут:
`Station`, `Bike`, `Ride`.

Таблица — это имя, пояснение и список столбцов. Вот станции целиком:

```java
public static final Table<Station> STATION = new Table<>("station", "Станции проката", List.of(
        Column.of("id", INT, "Номер станции у источника", Station::id),
        Column.of("name", TEXT, "Название", Station::name),
        Column.of("lat", DOUBLE, "Широта, градусы", Station::lat),
        Column.of("lon", DOUBLE, "Долгота, градусы", Station::lon),
        Column.of("docks", INT, "Сколько велосипедов вмещает стойка", Station::docks)));
```

`Station::docks` — та самая функция: «возьми у станции `docks`». У таблиц
со ссылками в конце строки стоит `.ref("station")`. Все четыре таблицы
лежат рядом, в классе `VeloSchema`.

Заголовок и строка файла теперь обходят один и тот же список:

```java
public String header() {
    return columns.stream().map(Column::name).collect(Collectors.joining("\t"));
}

public String line(T row) {
    return columns.stream().map(c -> c.text(row)).collect(Collectors.joining("\t"));
}
```

Для первой станции эти два метода дают:

```
id	name	lat	lon	docks
1	Вокзальная площадь	58.41262	36.23518	30
```

Точно так начинается снимок из статьи 2. Станцию прочли из файла, сделали
из неё запись `Station` и снова превратили в строку, и по дороге ничего
не потерялось. За этим следит тест `stationLinesMatchTheSource`, скоро
он пригодится.

Переставь столбцы в описании, и они переедут везде сразу. Разойтись
заголовку и строке больше не с чем.

### Тип отвечает дважды

Число мест в базе — `integer`, а в файле — цифры. День в базе — `date`,
а в файле — `2026-06-01`. Если записать эти ответы в разных местах, они
однажды разойдутся. Поэтому на оба вопроса отвечает одно перечисление,
`ColType`. Имя типа в базе стоит рядом со значением, `INT("integer")`,
а текст для файла даёт метод:

```java
public String text(Object value) {
    return switch (this) {
        // Locale.ROOT: в русской локали вместо точки была бы запятая
        case DOUBLE -> String.format(Locale.ROOT, "%.5f", (Double) value);
        case TEXT -> clean((String) value);
        // числа — цифрами, LocalDate — 2026-06-01, Instant — 2026-06-01T09:00:00Z
        case INT, BIGINT, DATE, MOMENT -> value.toString();
    };
}
```

Вид значения можно выбрать и другой. Начало поездки у нас пишется как
`2026-06-01T09:00:00Z`, буква Z в конце значит UTC, всемирное время.
В `hammerhall-data` на том же месте стоит число: сколько секунд прошло
с 1970 года. Базе оно непонятно, и при загрузке его переводят в дату. Годится
и то и другое, пока вид в файле и тип в базе записаны рядом, у одного
значения `ColType`.

⚠️ Смотри на `Locale.ROOT`. **Локаль** — настройки языка и страны, их Java
берёт у системы. На компьютере с русскими настройками `String.format` без
локали напишет дробь через запятую. Убери `Locale.ROOT` и собери:

```
[ERROR]   TableTest.localeOfTheMachineDoesNotMatter:44
expected: "58.41262"
 but was: "58,41262"
```

База такой файл не примет:

```
ERROR:  invalid input syntax for type double precision: "58,41262"
```

Тест нарочно включает русскую локаль, поэтому краснеет на любой машине.
Без него ошибка жила бы только у части команды. Верни `Locale.ROOT`.

### Чего в файл не пишут

Метод `clean` не пропускает в текст табуляцию, перевод строки, обратную
косую черту и пустую строку. С первыми двумя понятно: строка файла
развалилась бы. Обратная черта хитрее. Для `COPY` она начинает особую
запись, и «Речной\порт» загрузился бы без единой ошибки как «Речнойпорт».

Можно было бы научиться такие знаки прятать, у `COPY` для этого есть
правила. Но название станции с табуляцией внутри — почти наверняка
испорченный источник. Лучше остановиться и посмотреть на него.

---

## Часть 3. Файл схемы, который не отстаёт

### CREATE TABLE пишет программа

Класс `Ddl` проходит по тем же столбцам и собирает команду:

```java
for (Column<?> c : t.columns()) {
    // первый столбец — ключ; пустых значений в наборе нет, поэтому остальные — NOT NULL
    String rule = lines.isEmpty() ? " PRIMARY KEY" : " NOT NULL";
    String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
    lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
    comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
}
```

Порядок таблиц тоже важен. Поездка ссылается на велосипед. Создашь поездки
раньше — и база ответит `relation "bike" does not exist`. `Ddl` проверяет
это сам, до всякой базы. Поставь в `VeloSchema.tables()` поездки сразу после
станций, и он откажется писать файл:

```
ride.bike_id: таблица bike не описана выше
```

Сообщение исключения Java пишет не туда, куда обычный вывод, а в поток ошибок.
Если там кракозябры, к флагу из статьи 1, `-Dstdout.encoding=UTF-8`, добавь
второй: `-Dstderr.encoding=UTF-8`.

Верни порядок на место. Файл, который написал `Ddl`, ты уже видел:
`schema/velo.sql`, из него взята команда для велосипедов в части 1. Всего
в нём четыре таблицы и пояснение к каждому столбцу.

⚠️ Файл пишет сама программа. Можно было бы печатать на экран
и сохранять через `>`, но в консоли Windows так легко получить файл
в другой кодировке.

### Зачем хранить то, что пишет программа

Файл можно получить в любую минуту, и всё же он лежит в репозитории.
По нему создают базу, а для этого не нужны ни Java, ни Maven. Его читают
те, кто знает SQL и не знает Java. И когда схему меняют, в коммите видно
саму команду, а не только правку в классе.

Платим за это риском: файл может отстать. Описание поправили, запустить
`Ddl` забыли, и столбец снова записан не везде. Поэтому рядом стоит тест:

```java
@Test
void schemaFileIsUpToDate() throws IOException {
    assertThat(Files.readString(Ddl.FILE))
            .as("обнови: java -cp target/classes example.velo.schema.Ddl")
            .isEqualTo(Ddl.script(VeloSchema.tables()));
}
```

Он пишет схему заново, в память, и сравнивает с файлом знак в знак. Строка
в `as` попадёт в сообщение: покраснел — вот команда, которая починит.

### Добавь столбец

Добавим столбец с зарядкой ещё раз, но теперь в описание. В `VeloSchema`,
в таблице `STATION`, замени последнюю строку на две:

```java
// фрагмент: стоек с зарядкой в Ольховске пока ни одной, поэтому у всех ноль
        Column.of("docks", INT, "Сколько велосипедов вмещает стойка", Station::docks),
        Column.of("electric_docks", INT, "Сколько стоек с зарядкой", s -> 0)));
```

Этот ноль настоящий: мы знаем, что стоек нет. С «нет данных» из статьи 2
его не путай. Собери:

```
[ERROR]   DdlTest.schemaFileIsUpToDate:20 [обнови: java -cp target/classes example.velo.schema.Ddl]
expected:
  "-- Схема набора velo. Написана программой Ddl по описанию VeloSchema: руками не править.
…
      electric_docks integer NOT NULL
…
[ERROR]   TableTest.stationLinesMatchTheSource:35
expected: "1	Вокзальная площадь	58.41262	36.23518	30"
 but was: "1	Вокзальная площадь	58.41262	36.23518	30	0"
```

Первый тест печатает обе схемы целиком, здесь они сокращены. Он говорит,
что в файле схемы столбца нет, и подсказывает команду. Второй показывает,
что строка файла с данными уже новая, с нулём в конце. Её никто
не правил: она выросла вслед за описанием.

Выполни команду из подсказки и собери ещё раз:

```bash
java -cp target/classes example.velo.schema.Ddl
mvn verify
```

```
[ERROR]   TableTest.stationLinesMatchTheSource:35
expected: "1	Вокзальная площадь	58.41262	36.23518	30"
 but was: "1	Вокзальная площадь	58.41262	36.23518	30	0"
…
[ERROR] Tests run: 45, Failures: 1, Errors: 0, Skipped: 0
```

Схема догнала описание: в `velo.sql` появились и столбец, и пояснение
к нему. Красным остался тест, где строка станции записана руками.
Так и надо. Набор изменился, и человек должен это подтвердить, дописав
в тесте ноль.

Одна строка в описании поменяла `CREATE TABLE`, пояснение, заголовок
и каждую строку файла. В начале статьи на это нужны были четыре правки,
и три из них забыли.

Верни описание как было и собери классы, `mvn -q compile`. Потом ещё раз
запусти `Ddl` и `mvn verify`: песочница снова зелёная. Столбца с зарядкой в следующих статьях не будет.

### Опечатка — тоже расхождение

Тест не считает таблицы и не ищет в файле имена столбцов. Он сравнивает
весь текст, поэтому видит и мелочь. Поправь в описании одно пояснение,
а `Ddl` не запускай, — покраснеет тот же `schemaFileIsUpToDate`. Пояснения
читают люди, и старое пояснение к новому столбцу обманет их вернее, чем
никакого.

---

## Часть 4. Что ещё пишут из описания

### Как это в `hammerhall-data`

В `hammerhall-data` описание устроено так же, только таблиц больше:
в наборе магазина их больше сорока. Вот что о нём сказано
[в самом коде](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/schema/Table.java#L9-L10):

```
Описание таблицы — единственное: из него пишутся TSV (порядок и типы полей), DDL, ER-диаграмма и поля в
SOURCE.md.
```

DDL там выходит двумя файлами. Первый создаёт таблицы, второй добавляет
ключи и ссылки, а загрузка идёт между ними. У `velo` файл один: таблицы
маленькие, и ссылки проверяются сразу, на каждой строке.

ER-диаграмма — это картинка схемы: таблицы и линии между ними. Её тоже
рисует программа, и правило для линий пришлось записать словами. На общую
таблицу, вроде справочника городов, ссылаются почти все. Если рисовать
каждую связь на каждой картинке, вокруг такой таблицы, как сказано
[в комментарии](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/schema/SchemaDot.java#L204-L207),
соберётся «пучок чужих линий». Поэтому картинка группы таблиц показывает
только те связи, которые от этой группы идут. Человек сделал бы так
не задумываясь, а программе надо сказать.

За свежестью картинок следит тот же приём, что у нас. В каждой записана
сумма текста, из которого её нарисовали. Описание поменяли, картинку
забыли — суммы разошлись, и тест красный.

### Чем платим

* **Схему теперь правят в Java.** Кто знает только SQL, сам столбец
  не добавит. Для чтения у него есть `velo.sql`.
* **Программа умеет то, чему её научили.** Новый тип — это новое
  значение в `ColType` и ответ на оба его вопроса.
* **Описание беднее самого SQL.** Правил вроде «поездка кончается позже,
  чем началась» в нём нет. Это нарочно:
  в [статье 10](https://hammerhall.io/ledger/data/10-planted-dirt) мы заложим
  в набор ошибки, и база с такими правилами не приняла бы его.

Для одной таблицы из трёх столбцов всё это лишнее, там хватит трёх строк
руками. Описание окупается, когда об одном столбце должны знать двое:
база и файл. У набора данных так с первого дня.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Столбец добавили в базу, а в файл нет. Что скажет загрузка? А если
   наоборот?
2. Почему перестановка `lat` и `lon` загрузилась без ошибки? С какими
   двумя столбцами станции так не выйдет?
3. Зачем в описании столбца лежит функция, а не только имя и тип?
4. У тебя тесты зелёные, а у коллеги файл с запятыми вместо точек. Где
   искать?
5. Почему `clean` отказывает обратной черте, хотя строку файла она
   не ломает?
6. Файл `velo.sql` можно получить в любой момент. Зачем он в репозитории
   и кто следит, чтобы он не отстал?
7. Ты добавил столбец, и покраснели два теста. Какой чинит команда,
   а какой правят руками? Почему?

---

## Что дальше

Станции есть, схема есть, а остальные три таблицы пусты. Велосипеды,
клиентов и поездки придумает программа, и придумывать она должна каждый
раз одно и то же.
[Статья 4 «Случайность, которая повторяется»](https://hammerhall.io/ledger/data/4-repeatable-randomness):
почему одно лишнее случайное число меняет весь набор.

## Первоисточники

* [PostgreSQL: CREATE TABLE](https://www.postgresql.org/docs/current/sql-createtable.html) —
  типы, ключи и ссылки;
* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html) —
  раздел «Text Format»: табуляция, обратная косая черта и `HEADER`;
* [PostgreSQL: COMMENT](https://www.postgresql.org/docs/current/sql-comment.html) —
  пояснения внутри базы и как их посмотреть;
* [IANA: text/tab-separated-values](https://iana.org/assignments/media-types/text/tab-separated-values) —
  весь формат TSV на одной странице;
* [Graphviz: DOT Language](https://graphviz.org/doc/info/lang.html) —
  язык, на котором в `hammerhall-data` описывают картинки схемы.

---

## Пример целиком

Это песочница `velo` после статьи 3: только новые и изменённые файлы. Разложи
их по путям из первых строк. Файл `.gitattributes` замени: в нём прибавилось
правило для файла схемы.

Самого `schema/velo.sql` здесь нет нарочно: его напишет твой `Ddl`. Команды —
в начале статьи.

`.gitattributes`:

```
# Снимок входа — байты под суммой sha256: git не должен менять в нём концы строк (core.autocrlf на Windows).
src/main/resources/source/* -text
# Файл схемы тест сверяет знак в знак — концы строк в нём одни на всех машинах.
schema/*.sql text eol=lf
```

```java
// src/main/java/example/velo/schema/ColType.java
package example.velo.schema;

import java.util.Locale;

/**
 * Тип столбца: как он называется в базе и как значение пишется в файл TSV. Оба ответа — в одном месте:
 * иначе база ждала бы одно, а файл приносил другое.
 */
public enum ColType {
    INT("integer"),
    BIGINT("bigint"),
    DOUBLE("double precision"),
    TEXT("text"),
    DATE("date"),
    MOMENT("timestamptz");

    private final String sql;

    ColType(String sql) {
        this.sql = sql;
    }

    /** Тип в Postgres. */
    public String sql() {
        return sql;
    }

    /** Значение — текстом для TSV. */
    public String text(Object value) {
        return switch (this) {
            // Locale.ROOT: в русской локали вместо точки была бы запятая
            case DOUBLE -> String.format(Locale.ROOT, "%.5f", (Double) value);
            case TEXT -> clean((String) value);
            // числа — цифрами, LocalDate — 2026-06-01, Instant — 2026-06-01T09:00:00Z
            case INT, BIGINT, DATE, MOMENT -> value.toString();
        };
    }

    /** Табуляция и перевод строки сломали бы файл, обратная косая черта — загрузку в Postgres. */
    private static String clean(String s) {
        if (s.isEmpty() || s.contains("\t") || s.contains("\n") || s.contains("\\")) {
            throw new IllegalArgumentException("такой текст в TSV не записать: «" + s + "»");
        }
        return s;
    }
}
```

```java
// src/main/java/example/velo/schema/Column.java
package example.velo.schema;

import java.util.function.Function;

/**
 * Столбец таблицы — всё, что о нём надо знать, в одном месте.
 *
 * @param <T>   запись, из которой берётся значение: {@code Ride}, {@code Bike}…
 * @param name  имя в базе и в заголовке файла
 * @param type  тип
 * @param ref   таблица, на которую столбец ссылается, или {@code null}
 * @param about что это, словами — попадёт в базу комментарием
 * @param value как достать значение из записи
 */
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value) {

    /** Обычный столбец, без ссылки. */
    public static <T> Column<T> of(String name, ColType type, String about, Function<T, Object> value) {
        return new Column<>(name, type, null, about, value);
    }

    /** Тот же столбец, но со ссылкой на номер в таблице {@code table}. */
    public Column<T> ref(String table) {
        return new Column<>(name, type, table, about, value);
    }

    /** Значение столбца в этой записи — текстом для TSV. */
    String text(T row) {
        return type.text(value.apply(row));
    }
}
```

```java
// src/main/java/example/velo/schema/Table.java
package example.velo.schema;

import java.util.List;
import java.util.stream.Collectors;

/**
 * Описание таблицы: из него пишутся и {@code CREATE TABLE}, и заголовок файла, и каждая его строка.
 * Первый столбец — номер строки, первичный ключ.
 */
public record Table<T>(String name, String about, List<Column<T>> columns) {
    public Table {
        columns = List.copyOf(columns);
    }

    /** Первая строка файла TSV: имена столбцов. */
    public String header() {
        return columns.stream().map(Column::name).collect(Collectors.joining("\t"));
    }

    /** Строка файла TSV: значения в том же порядке, что и в заголовке. */
    public String line(T row) {
        return columns.stream().map(c -> c.text(row)).collect(Collectors.joining("\t"));
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.List;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
import static example.velo.schema.ColType.MOMENT;
import static example.velo.schema.ColType.TEXT;

/** Схема велопроката — единственное место, где записано, какие в наборе таблицы и столбцы. */
public final class VeloSchema {
    private VeloSchema() {
    }

    public static final Table<Station> STATION = new Table<>("station", "Станции проката", List.of(
            Column.of("id", INT, "Номер станции у источника", Station::id),
            Column.of("name", TEXT, "Название", Station::name),
            Column.of("lat", DOUBLE, "Широта, градусы", Station::lat),
            Column.of("lon", DOUBLE, "Долгота, градусы", Station::lon),
            Column.of("docks", INT, "Сколько велосипедов вмещает стойка", Station::docks)));

    public static final Table<Bike> BIKE = new Table<>("bike", "Велосипеды", List.of(
            Column.of("id", BIGINT, "Номер велосипеда", Bike::id),
            Column.of("kind", TEXT, "Вид: classic или electric", b -> b.kind().code()),
            Column.of("home_station_id", INT, "Станция приписки", Bike::homeStation).ref("station"),
            Column.of("since", DATE, "С какого дня в прокате", Bike::since)));

    public static final Table<Rider> RIDER = new Table<>("rider", "Клиенты", List.of(
            Column.of("id", BIGINT, "Номер клиента", Rider::id),
            Column.of("name", TEXT, "Имя, выдуманное", Rider::name),
            Column.of("joined", DATE, "День регистрации", Rider::joined)));

    public static final Table<Ride> RIDE = new Table<>("ride", "Поездки", List.of(
            Column.of("id", BIGINT, "Номер поездки", Ride::id),
            Column.of("bike_id", BIGINT, "Велосипед", Ride::bikeId).ref("bike"),
            Column.of("rider_id", BIGINT, "Клиент", Ride::riderId).ref("rider"),
            Column.of("from_station_id", INT, "Где взяли", Ride::fromStation).ref("station"),
            Column.of("to_station_id", INT, "Где вернули", Ride::toStation).ref("station"),
            Column.of("started_at", MOMENT, "Начало, UTC", Ride::startedAt),
            Column.of("ended_at", MOMENT, "Конец, UTC", Ride::endedAt),
            Column.of("price_kop", BIGINT, "Цена, копейки", Ride::priceKop)));

    /** Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE);
    }
}
```

```java
// src/main/java/example/velo/schema/Ddl.java
package example.velo.schema;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * {@code CREATE TABLE} из описания схемы. Обновить файл в репозитории:
 * {@code java -cp target/classes example.velo.schema.Ddl schema/velo.sql}
 */
public final class Ddl {
    /** Где файл схемы лежит в репозитории. */
    public static final Path FILE = Path.of("schema", "velo.sql");

    private Ddl() {
    }

    public static void main(String[] args) throws IOException {
        Path file = args.length > 0 ? Path.of(args[0]) : FILE;
        // пишем файл сами, а не через «>»: на Windows консоль сменила бы кодировку
        Files.writeString(file, script(VeloSchema.tables()));
        System.out.println(file + ": таблиц " + VeloSchema.tables().size());
    }

    /** Весь файл схемы: таблицы в порядке описания. */
    public static String script(List<Table<?>> tables) {
        StringBuilder sql = new StringBuilder("""
                -- Схема набора velo. Написана программой Ddl по описанию VeloSchema: руками не править.
                """);
        Set<String> known = new HashSet<>();
        for (Table<?> t : tables) {
            known.add(t.name()); // таблица может ссылаться и на себя
            for (Column<?> c : t.columns()) {
                if (c.ref() != null && !known.contains(c.ref())) {
                    throw new IllegalArgumentException(
                            t.name() + "." + c.name() + ": таблица " + c.ref() + " не описана выше");
                }
            }
            sql.append('\n').append(createTable(t));
        }
        return sql.toString();
    }

    /** Одна таблица и пояснения к ней. */
    static String createTable(Table<?> t) {
        List<String> lines = new ArrayList<>();
        List<String> comments = new ArrayList<>();
        comments.add("COMMENT ON TABLE %s IS '%s';\n".formatted(t.name(), t.about()));
        for (Column<?> c : t.columns()) {
            // первый столбец — ключ; пустых значений в наборе нет, поэтому остальные — NOT NULL
            String rule = lines.isEmpty() ? " PRIMARY KEY" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n);\n"
                + String.join("", comments);
    }
}
```

```java
// src/test/java/example/velo/schema/TableTest.java
package example.velo.schema;

import example.velo.model.Ride;
import example.velo.model.Station;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Instant;
import java.util.Locale;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TableTest {

    @Test
    void headerAndLineKeepTheSameOrder() {
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 2, 5, start, start.plusSeconds(600), 9900);

        assertThat(VeloSchema.RIDE.header()).isEqualTo(
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice_kop");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t9900");
    }

    /** Станции прошли через запись и вернулись теми же строками, что лежат в снимке. */
    @Test
    void stationLinesMatchTheSource() {
        Station first = StationSource.stations().getFirst();

        assertThat(VeloSchema.STATION.line(first)).isEqualTo("1\tВокзальная площадь\t58.41262\t36.23518\t30");
    }

    /** В русской локали дробь пишут через запятую; в файле она всегда через точку. */
    @Test
    void localeOfTheMachineDoesNotMatter() {
        Locale before = Locale.getDefault();
        try {
            Locale.setDefault(Locale.of("ru", "RU"));
            assertThat(ColType.DOUBLE.text(58.41262)).isEqualTo("58.41262");
        } finally {
            Locale.setDefault(before); // локаль — одна на всю программу, вернуть обязательно
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "Речной\tпорт", "Речной\nпорт", "Речной\\порт"})
    void textThatWouldBreakTheFileIsRefused(String name) {
        assertThatThrownBy(() -> ColType.TEXT.text(name))
                .hasMessageStartingWith("такой текст в TSV не записать");
    }
}
```

```java
// src/test/java/example/velo/schema/DdlTest.java
package example.velo.schema;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class DdlTest {

    /** Поправил описание — обнови файл: он в репозитории, и по нему создают базу. */
    @Test
    void schemaFileIsUpToDate() throws IOException {
        assertThat(Files.readString(Ddl.FILE))
                .as("обнови: java -cp target/classes example.velo.schema.Ddl")
                .isEqualTo(Ddl.script(VeloSchema.tables()));
    }

    @Test
    void createTableComesFromTheDescription() {
        Table<Integer> table = new Table<>("shift", "Смены", List.of(
                Column.of("id", ColType.INT, "Номер", n -> n),
                Column.<Integer>of("station_id", ColType.INT, "Где", n -> n).ref("station")));

        assertThat(Ddl.createTable(table)).isEqualTo("""
                CREATE TABLE shift (
                    id integer PRIMARY KEY,
                    station_id integer NOT NULL REFERENCES station (id)
                );
                COMMENT ON TABLE shift IS 'Смены';
                COMMENT ON COLUMN shift.id IS 'Номер';
                COMMENT ON COLUMN shift.station_id IS 'Где';
                """);
    }

    @Test
    void referenceToUnknownTableIsRefused() {
        // поездки ссылаются на велосипеды, а их в списке нет
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: таблица bike не описана выше");
    }
}
```
