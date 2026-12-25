# Нарочная грязь: зачем портить тестовые данные и как не испортить лишнего

> «Как сделать свою базу данных» · статья 10 · читать минут 20
>
> **Для кого.** Отчёт верен на тестовых данных и врёт на настоящих.
> Чтобы повторить, нужны JDK 25, Maven и песочница `velo` после
> [статьи 9](https://hammerhall.io/ledger/data/9-three-sizes).
>
> **Что будет.** Отчёт, который ошибается на 1426,80 ₽ и молчит. Две
> ошибки, которые генератор делает нарочно и записывает. Проверка, которая
> ищет их сама и останавливает сборку, если нашла не ровно их.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем портить хорошие данные

Попросили отчёт о велопрокате: сколько было поездок, какая выручка,
сколько в среднем едут. Программу написали за полчаса, проверили
на тестовом наборе, и всё сошлось. Потом её запустили на настоящих данных,
и выручка вышла больше, чем в кассе.

Велопроката в фабрике `hammerhall-data` нет — это пример для статьи.
А отчёт запустим на самом деле. Возьми песочницу после статьи 9 и собери
маленький набор в папку `out-9`:

```bash
mvn verify
java -cp target/classes example.velo.Main out-9 small
```

Рядом с `pom.xml` сохрани сам отчёт:

```java
// Report.java — отчёт о поездках: java Report.java ПАПКА
void main(String[] args) throws IOException {
    List<String[]> rides;                                        // столбцы — как в schema/velo.sql
    try (var in = new GZIPInputStream(Files.newInputStream(Path.of(args[0], "ride.tsv.gz")))) {
        rides = new String(in.readAllBytes(), StandardCharsets.UTF_8).lines()
                .skip(1).map(line -> line.split("\t")).toList(); // первая строка — заголовок
    }
    BigDecimal money = BigDecimal.ZERO;
    long seconds = 0;
    for (String[] r : rides) {
        money = money.add(new BigDecimal(r[7]));
        seconds += Duration.between(Instant.parse(r[5]), Instant.parse(r[6])).toSeconds();
    }
    IO.println("поездок %d, выручка %s ₽, в среднем %d с"
            .formatted(rides.size(), money, seconds / rides.size()));
}
```

В Java 25 маленькую программу запускают прямо из исходника. Ни класс
вокруг `main`, ни `import` ей не нужны: всё, что лежит в основном модуле
`java.base`, видно сразу.

```bash
java Report.java out-9
```

```
поездок 1203, выручка 283399.90 ₽, в среднем 1490 с
```

Кракозябры, а вместо ₽ знак «?» — запусти так:
`java -Dstdout.encoding=UTF-8 Report.java out-9`. Флаг — до имени файла.

Числа верные, а в программе две ошибки. Она верит, что каждая поездка
записана один раз и что конец всегда позже начала. На этом наборе так
и есть. Исправленный отчёт ответил бы то же самое, до копейки.

В жизни станция теряет связь и отправляет поездку дважды, а часы на ней
отстают. Набор, где такого не бывает, хвалит и верный отчёт, и ошибочный.
Значит, эти ошибки надо положить в него самому.

Просто испортить пару строк мало. Через месяц никто не вспомнит, где
сломано нарочно, а где случайно.

Если ты пришёл за одним ответом, вот он. Пусть генератор портит строку
по правилу и записывает её номер. А перед выпуском отдельная проверка ищет
ошибки заново и сравнивает с записанным.

🔑 Нашлось обязано ровно заложенное: ни одной ошибкой больше и ни одной
меньше.

---

## Часть 1. Заложить ошибку

### Какая ошибка полезна

**Заложенная ошибка** — та, которую генератор сделал нарочно и о которой
помнит: какая строка испорчена и чем.

Мусор вместо времени не годится. На нём отчёт упадёт при разборе строки,
и это увидят сразу. Полезна другая ошибка: отчёт дочитал файл до конца,
ничего не сказал и ответил неверно. Такие берут из жизни.

| вид | что случилось в прокате | что сделает отчёт |
|---|---|---|
| `BACKWARDS`, конец раньше начала | на станции, куда вернули велосипед, отстали часы | время поездки уйдёт в минус и занизит среднее |
| `TWICE`, записана дважды | станция не дождалась ответа и отправила поездку ещё раз | поездка и деньги посчитаются дважды |

Причина нужна не для красоты, она подсказывает вид ошибки. Повтор
из-за связи — это та же поездка целиком: велосипед, клиент, секунда
начала, цена. Другой у неё только номер, потому что номер выдают позже.

Виды и доли держит перечисление в новом классе `Planted`. Полные файлы —
в «Примере целиком» в конце. Там же строки `import`: в коротких кусках
их нет.

```java
/** Вид ошибки и доля поездок с ней. */
public enum Kind {
    /** Часы на станции врали: конец записан раньше начала. */
    BACKWARDS("конец раньше начала", 0.010),
    /** Станция отправила поездку дважды: вторая запись — та же, номер другой. */
    TWICE("записана дважды", 0.005);
    …
}
```

Доли выдуманы: одна поездка из ста и одна из двухсот. Почему не реже,
увидим в части 3.

### Какую поездку испортить

Решает случай, но повторяемый: при том же seed, начальном числе
генератора, портятся те же поездки. Помнишь,
в [статье 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)
каждая строка брала случайные числа из своего потока и по своему адресу.
У ошибок теперь тоже свой поток, `planted`:

```java
/** Что испортить в поездке, или {@code null} — ничего. */
private Kind kind(Ride r) {
    // адрес поездки — секунда начала и велосипед: номеров меньше тысячи, адреса не совпадут
    SplitMix64 random = stream.at(r.startedAt().getEpochSecond() * 1000 + r.bikeId());
    double x = random.nextDouble();
    for (Kind k : Kind.values()) {
        if (x < k.share) return k;
        x -= k.share;
    }
    return null;
}
```

На поездку — один бросок, число от 0 до 1. Первая сотая часть отрезка
отдана одной ошибке, следующие пять тысячных — другой, остальное чистое.
Поэтому двух ошибок сразу у поездки не бывает.

Свой поток нужен, чтобы грязь не задела чистое. Возьми это число
из потока поездок, и у велосипеда сдвинулся бы весь остаток дня: другие
минуты, другие станции, другие клиенты.

Адресом мог бы стать номер поездки, но он не стоит на месте. Каждая
повторная запись занимает номер, и все следующие съезжают на единицу.
Секунда начала и велосипед от соседних ошибок не зависят.

### Испортить и записать

Раньше `Rides` сам выдавал номер черновику поездки. Теперь он отдаёт
черновик в `Planted`, а тот решает, что положить в набор:

```java
void put(Ride draft, Ids next, List<Ride> out) {
    Kind kind = kind(draft);
    Ride ride = withId(draft, next.next("ride"));
    if (kind == Kind.BACKWARDS) {
        ride = backwards(ride);
        ids.get(kind).add(ride.id());
    }
    out.add(ride);
    if (kind == Kind.TWICE) {
        Ride again = withId(draft, next.next("ride"));
        ids.get(kind).add(again.id()); // испорчена вторая запись: первая — настоящая
        out.add(again);
    }
}
```

Важнее всего здесь две строки с `ids.get(kind).add`. Без них вышла бы
просто испорченная таблица, а с ними у каждой ошибки есть запись. Список
уходит в новое поле `planted` у `VeloData` и живёт только в памяти:
в таблицы он не попадает.

Возьми файлы из «Примера целиком», их семь, положи их в `velo` поверх
прежних и собери набор в другую папку:

```bash
mvn verify
java -cp target/classes example.velo.Main out-10 small
```

```
заложено: конец раньше начала — 10 (0.83 %), записана дважды — 6 (0.50 %)
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz         69 строк  содержимое 807e4d29112cd682…
ride.tsv.gz        1209 строк  содержимое 31be23ec3a39c546…
ссылок проверено 5036, номера заняли 824 байт
```

Последний столбец — сумма содержимого
([статья 5](https://hammerhall.io/ledger/data/5-content-not-bytes)): одни
и те же строки дают одну и ту же сумму. У станций, велосипедов и клиентов
она прежняя, как в статье 9, а поездок стало на шесть больше.

Вот как заложенное выглядит в `ride`. Столбцы по порядку: номер, велосипед,
клиент, откуда, куда, начало, конец, цена.

```
170	80	28	3	8	2026-04-11T05:17:48Z	2026-04-11T05:54:31Z	283.75
171	80	28	3	8	2026-04-11T05:17:48Z	2026-04-11T05:54:31Z	283.75
…
291	39	11	6	15	2026-05-12T15:55:07Z	2026-05-12T15:40:21Z	203.90
```

Поездки 170 и 171 — одна и та же. Поездка 291 кончилась за четверть часа
до того, как началась.

### Тот же отчёт ещё раз

```bash
java Report.java out-10
```

```
поездок 1209, выручка 284826.70 ₽, в среднем 1464 с
```

Программа не упала, и числа похожи на правду. Но шесть поездок лишние,
выручка завышена на 1426,80 ₽, а средняя поездка стала короче на 26
секунд. На настоящих данных сравнить было бы не с чем.

Исправь отчёт сам: пропусти повтор и не считай время там, где конец раньше
начала. Верный ответ — 1203 поездки, 283399.90 ₽ и 1488 секунд. Секунд
на две меньше, чем на чистом наборе: у десяти поездок время неизвестно,
и в среднее они не вошли. На `out-9` исправленный отчёт обязан ответить
то же, что и прежний.

---

## Часть 2. Найти самому и сравнить

### Правила, которые верны всегда

Грязь заложена. Откуда знать, что испорчено только то, что хотели?

**Инвариант** — правило, которое обязано быть верным для каждой строки
готового набора. У поездок таких правил четыре:

* конец позже начала;
* один велосипед не берут дважды в одну секунду;
* велосипед берут на той станции, где его оставили;
* цена равна тарифу.

Первые два нарушены нарочно и по списку. Два других не должны нарушаться
никогда. Все четыре проверяет новый класс `Invariants`.

Правило про станцию раньше держал тест в `VeloDataTest`, и теперь этого
теста нет. Тест смотрел один набор, собранный для него. `Invariants`
смотрит каждый набор, который кто-нибудь собирает.

### Проверка не знает, что заложено

```java
for (Ride r : data.rides()) {
    if (r.startedAt().equals(last.put(r.bikeId(), r.startedAt()))) {
        found.get(Planted.Kind.TWICE).add(r.id());
        continue; // остальное уже проверено на первой записи
    }
    if (!r.endedAt().isAfter(r.startedAt())) found.get(Planted.Kind.BACKWARDS).add(r.id());

    int stood = place.put(r.bikeId(), r.toStation());
    if (r.fromStation() != stood) {
        other.add("поездка " + r.id() + ": взяли на станции " + r.fromStation()
                + ", а стоял на " + stood);
    }
    …
}
```

Карта `last` помнит, когда велосипед взяли в прошлый раз, карта `place` —
где он стоит. Метод `put` кладёт новое значение и возвращает прежнее,
на этом держатся оба сравнения. Поездки идут по времени начала
([статья 6](https://hammerhall.io/ledger/data/6-stable-ids)), поэтому хватает
одного прохода.

⚠️ В список заложенного этот код не заглядывает. Проще было бы взять
номера из списка и убедиться, что поездки и правда испорчены. Такая
проверка подтверждала бы саму себя: ошибку, которой в списке нет, она бы
не искала.

Нарушения двух последних правил копятся отдельно, в `other`. Их никто
не закладывал, поэтому хватит одного, чтобы остановить сборку.

### Сравнить в обе стороны

```java
for (Planted.Kind k : Planted.Kind.values()) {
    Set<Long> extra = minus(found.get(k), data.planted().get(k));
    Set<Long> lost = minus(data.planted().get(k), found.get(k));
    if (!extra.isEmpty() || !lost.isEmpty()) {
        throw new IllegalStateException(k.about() + ": не заложены, а нашлись " + extra
                + "; заложены, а не нашлись " + lost);
    }
    if (found.get(k).isEmpty()) throw new IllegalStateException(k.about() + ": в наборе ни одной");
}
```

Множество `extra` — лишнее, `lost` — недостача. Сравниваются номера,
а не количества: десять нашлось и десять заложено ещё не значит, что это
те же десять.

| | проверка нашла | проверка не нашла |
|---|---|---|
| **заложено** | порядок | сломана закладка или сама проверка |
| **не заложено** | ошибся генератор | поездка чистая или ошибка нам незнакома |

Про лишнее вспоминают все. Недостачу забывают, хотя она стережёт саму
проверку. Сломайся та и перестань искать, лишнего не найдётся никогда,
и сборка будет зелёной каждый день. Заложенные ошибки не дают ей замолчать:
их обязаны находить заново на каждой сборке.

💡 Так же проверяют тесты. **Мутационное тестирование** нарочно портит код
и смотрит, покраснеет ли хоть один тест. Не покраснел — значит, эту ошибку
он пропустит и в жизни.

### До первой записи на диск

В `Main` проверка стоит сразу после генератора и раньше таблиц:

```java
VeloData data = VeloData.generate(SEED, Period.VELO, profile);
Invariants invariants = new Invariants(data);
invariants.orThrow();
System.out.println("заложено: " + invariants.report());
```

Не сошлось — ни одного файла не появится. А строка «заложено…» идёт только
в лог сборки. Тому, кто скачает набор, она испортила бы всю работу.

---

## Часть 3. Сломать с четырёх сторон

Каждая поломка — одна строка. После правки собери классы и набор,
посмотри на ответ и верни всё как было:

```bash
mvn -q compile
java -cp target/classes example.velo.Main out-lom small
```

В выводах ниже — первая строка ошибки, длинный список номеров сокращён.

### «Починить» заложенную ошибку

Новый человек читает `Planted`, видит поездку, у которой конец раньше
начала, и решает, что это баг. В методе `backwards` он ставит `r.endedAt()`
вместо `r.startedAt().minus(time)`:

```
Exception in thread "main" java.lang.IllegalStateException: конец раньше начала: не заложены, а нашлись []; заложены, а не нашлись [291, 552, 707, …]
```

Проверка, которая ищет только лишнее, этого бы не заметила: лишнего
и правда нет. Вышел бы набор, где время всегда в порядке, и ошибку отчёта
со временем снова никто бы не увидел.

### Ошибиться в генераторе

Удали из `Rides.bikeDay` строку `place.put(bike.id(), to);`. Генератор
забудет, где велосипед оставили, и каждый раз будет выдавать его
с домашней станции:

```
Exception in thread "main" java.lang.IllegalStateException: нарушений 973, первое — поездка 18: взяли на станции 7, а стоял на 8
```

Такого никто не закладывал, поэтому хватает и первого. По номеру поездки
и двум станциям место в генераторе находится быстро.

### Испортить саму проверку

В `Invariants` замени условие `!r.endedAt().isAfter(r.startedAt())`
на `r.endedAt().equals(r.startedAt())`. Проверка станет искать поездки
нулевой длины, а таких в наборе нет:

```
Exception in thread "main" java.lang.IllegalStateException: конец раньше начала: не заложены, а нашлись []; заложены, а не нашлись [291, 552, 707, …]
```

Сообщение то же, что в первой поломке. Сравнение видит, что списки
разошлись, но не знает, какой из них верный. Смотреть придётся оба файла,
и начать проще с того, который меняли последним.

### Взять слишком редкую ошибку

Поставь в `Kind` для `BACKWARDS` долю 0.001 вместо 0.010:

```
Exception in thread "main" java.lang.IllegalStateException: конец раньше начала: в наборе ни одной
```

В маленьком наборе 1203 настоящие поездки. При доле в одну тысячную
в среднем выйдет одна испорченная, но это в среднем. Вероятность, что
не выпадет ни одной, — 0,999 в степени 1203, около 30 %.

Списки при этом сошлись: пусто с одной стороны и пусто с другой. Поэтому
пустой вид — отдельный отказ. Иначе набор обещал бы ошибку, которой
в нём нет. С долями из статьи запаса хватает всем трём размерам:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| поездок в `ride` | 1209 | 11 875 | 111 632 |
| конец раньше начала | 10 | 109 | 1071 |
| записана дважды | 6 | 66 | 533 |

---

## Часть 4. Где приём кончается

### Проверка считает тем же методом

Замени в `Rides.price` выражение `kind == BikeKind.ELECTRIC ? 8 : 5`
на `8`. Обычный велосипед подорожает до электрического. `Main` соберёт
набор как ни в чём не бывало, и в логе будет то же «заложено».

`Invariants` проверяет цену, но берёт её из того же `Rides.price`. Обе
стороны ошиблись одинаково и сошлись. Инвариант здесь ловит другое:
что цену поездки не потеряли и не перепутали по дороге.

Сам тариф держит `RidesTest`
из [статьи 7](https://hammerhall.io/ledger/data/7-plausible-data): там ответ
записан числом, 118,80 ₽ за десять минут 31 декабря. На этой поломке
`mvn verify` покраснеет.

⚠️ Проверка, которая зовёт проверяемый код, сравнивает его с ним самим.
Хотя бы один ответ должен быть посчитан отдельно.

### Знакомые ошибки и незнакомые

Заложить можно только ту ошибку, о которой подумал. В правой нижней клетке
таблицы из части 2 лежат вперемешку и чистые поездки, и ошибки, которых
никто не ждал. Отличить их сборка не умеет. Встретил в настоящих данных
новую ошибку — добавь вид в `Kind` и правило в `Invariants`, оба сразу. Без вида
правило нечем проверить, а без правила закладка не найдётся.

### База такое не пустит

В Postgres у таблицы бывают свои правила. Напиши при создании `ride`
`CHECK (ended_at > started_at)`, и база не примет строку, где это неверно.
Для рабочей базы это хорошо, а наш набор она не загрузит:

```
ERROR:  new row for relation "ride" violates check constraint "ride_check"
```

Вывод снят на Postgres 16.15. Загрузка остановилась на поездке 291,
и таблица осталась пустой: команда берёт все строки или ни одной. Как
загружать — [статья 13](https://hammerhall.io/ledger/data/13-check-after-download).

Поэтому в `schema/velo.sql` таких правил нет, и сделано это нарочно ещё
в [статье 3](https://hammerhall.io/ledger/data/3-one-schema). Ссылки между
таблицами база проверит, а правила самого проката держит `Invariants`. Это
цена приёма: защиты в базе у такого набора меньше.

### О грязи предупреждают

Человек скачал набор, нашёл поездку, которая кончилась раньше начала,
и решил, что генератор сломан. Чтобы он не тратил вечер, в описании набора
одной строкой говорят: ошибки заложены нарочно. Какие и сколько, не пишут,
иначе искать будет нечего. О `velo` ты знаешь всё, но он и написан для
статьи. Там эта строка появится в
[статье 12](https://hammerhall.io/ledger/data/12-release) вместе с выпуском.

У грязи есть и другая цена. Каждый, кто считает по такому набору, сначала
убирает её, даже если вопрос у него о другом.

В наборах фабрики грязь тоже есть — какая, не скажем: её ищут.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. В отчёте две ошибки, а на наборе из статьи 9 он ответил верно. Почему?
2. Чем полезная заложенная ошибка отличается от мусора вместо даты?
3. Зачем ошибкам свой поток случайности и почему адрес поездки — секунда
   и велосипед, а не номер?
4. Почему `Invariants` не заглядывает в список заложенного, пока ищет?
5. Нашлось десять ошибок, заложено десять. Почему этого мало?
6. Кто-то «починил» метод `backwards`. Что было бы, если бы проверка
   искала только лишнее?
7. Доля ошибки — 0,1 %, в наборе 1203 поездки. Сколько ошибок выйдет
   в среднем и почему сборка всё равно может встать?
8. В тарифе ошибка, а `Invariants` молчит. Почему и какой тест её поймает?

---

## Что дальше

[Статья 11 «Паспорт, входы и граф наборов»](https://hammerhall.io/ledger/data/11-passport-and-inputs):
свои ошибки мы теперь считаем поштучно. А станции пришли со стороны, и их
могли подменить под тем же именем.

## Первоисточники

* [PostgreSQL: Constraints](https://www.postgresql.org/docs/current/ddl-constraints.html) —
  что проверяет `CHECK` и когда;
* [PIT: What is mutation testing?](https://pitest.org/) — тот же приём для
  тестов: ошибку сеют в код и смотрят, кто её заметит;
* [Java 25: Compact Source Files](https://docs.oracle.com/en/java/javase/25/language/compact-source-files-instance-main-methods.html) —
  почему `Report.java` обходится без `class` и `import`;
* [Java 25: Map](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Map.html) —
  что возвращает метод `put`, когда ключ уже есть.

---

## Пример целиком

Это песочница `velo` после статьи 10. Новых файлов три: `Planted`,
`Invariants` и тест `InvariantsTest`. Остальные четыре ниже замени целиком,
всё прочее остаётся от статьи 9. `Report.java` из начала статьи сюда
не входит: он живёт рядом с проектом, а не в нём.

Виды ошибок, доли, решение и запись о каждой испорченной поездке:

```java
// src/main/java/example/velo/gen/Planted.java
package example.velo.gen;

import example.velo.model.Ride;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.Duration;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * Ошибки, которые закладывают в поездки нарочно: на них проверяют запросы и отчёты. Какая поездка испорчена,
 * решает свой поток случайности, поэтому остальные поездки от этого не меняются.
 */
public final class Planted {
    /** Вид ошибки и доля поездок с ней. */
    public enum Kind {
        /** Часы на станции врали: конец записан раньше начала. */
        BACKWARDS("конец раньше начала", 0.010),
        /** Станция отправила поездку дважды: вторая запись — та же, номер другой. */
        TWICE("записана дважды", 0.005);

        private final String about;
        private final double share;

        Kind(String about, double share) {
            this.about = about;
            this.share = share;
        }

        public String about() {
            return about;
        }
    }

    private final Streams.Stream stream;
    private final Map<Kind, Set<Long>> ids = new EnumMap<>(Kind.class);

    public Planted(Streams streams) {
        stream = streams.stream("planted");
        for (Kind k : Kind.values()) ids.put(k, new TreeSet<>());
    }

    /** Что испортить в поездке, или {@code null} — ничего. */
    private Kind kind(Ride r) {
        // адрес поездки — секунда начала и велосипед: номеров меньше тысячи, адреса не совпадут
        SplitMix64 random = stream.at(r.startedAt().getEpochSecond() * 1000 + r.bikeId());
        double x = random.nextDouble();
        for (Kind k : Kind.values()) {
            if (x < k.share) return k;
            x -= k.share;
        }
        return null;
    }

    /** Выдать поездке номер и положить в набор — как есть или с ошибкой; ошибку запомнить. */
    void put(Ride draft, Ids next, List<Ride> out) {
        Kind kind = kind(draft);
        Ride ride = withId(draft, next.next("ride"));
        if (kind == Kind.BACKWARDS) {
            ride = backwards(ride);
            ids.get(kind).add(ride.id());
        }
        out.add(ride);
        if (kind == Kind.TWICE) {
            Ride again = withId(draft, next.next("ride"));
            ids.get(kind).add(again.id()); // испорчена вторая запись: первая — настоящая
            out.add(again);
        }
    }

    /** Номера испорченных поездок по видам. */
    public Map<Kind, Set<Long>> ids() {
        return ids;
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }

    private static Ride backwards(Ride r) {
        Duration time = Duration.between(r.startedAt(), r.endedAt());
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.startedAt().minus(time), r.priceKop());
    }
}
```

Правила дела и сравнение с заложенным:

```java
// src/main/java/example/velo/check/Invariants.java
package example.velo.check;

import example.velo.gen.Planted;
import example.velo.gen.Rides;
import example.velo.gen.VeloData;
import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.StringJoiner;
import java.util.TreeSet;

/**
 * Правила дела на готовом наборе. Проверка не знает, что заложено, — она ищет сама, а потом сравнивает:
 * нашлось обязано ровно заложенное. Лишнее — ошибка генератора, недостача — ошибка проверки или закладки.
 */
public final class Invariants {
    private final VeloData data;
    private final Map<Planted.Kind, Set<Long>> found = new EnumMap<>(Planted.Kind.class);
    /** Нарушения, которых не закладывали: таких в наборе быть не должно. */
    private final List<String> other = new ArrayList<>();

    public Invariants(VeloData data) {
        this.data = data;
        for (Planted.Kind k : Planted.Kind.values()) found.put(k, new TreeSet<>());
        look();
    }

    private void look() {
        Map<Long, Bike> bikes = new HashMap<>();
        Map<Long, Integer> place = new HashMap<>();  // где велосипед стоит
        Map<Long, Instant> last = new HashMap<>();   // когда его взяли в прошлый раз
        for (Bike b : data.bikes()) {
            bikes.put(b.id(), b);
            place.put(b.id(), b.homeStation());
        }
        for (Ride r : data.rides()) {
            if (r.startedAt().equals(last.put(r.bikeId(), r.startedAt()))) {
                found.get(Planted.Kind.TWICE).add(r.id());
                continue; // остальное уже проверено на первой записи
            }
            if (!r.endedAt().isAfter(r.startedAt())) found.get(Planted.Kind.BACKWARDS).add(r.id());

            int stood = place.put(r.bikeId(), r.toStation());
            if (r.fromStation() != stood) {
                other.add("поездка " + r.id() + ": взяли на станции " + r.fromStation()
                        + ", а стоял на " + stood);
            }
            int seconds = (int) Duration.between(r.startedAt(), r.endedAt()).abs().toSeconds();
            LocalDate day = r.startedAt().atOffset(Period.ZONE).toLocalDate();
            long price = Rides.price(bikes.get(r.bikeId()).kind(), seconds, day);
            if (r.priceKop() != price) {
                other.add("поездка " + r.id() + ": цена " + r.priceKop() + ", а по тарифу " + price);
            }
        }
    }

    /** Остановить сборку, если нашлось не ровно то, что заложили. */
    public void orThrow() {
        if (!other.isEmpty()) {
            throw new IllegalStateException("нарушений " + other.size() + ", первое — " + other.getFirst());
        }
        for (Planted.Kind k : Planted.Kind.values()) {
            Set<Long> extra = minus(found.get(k), data.planted().get(k));
            Set<Long> lost = minus(data.planted().get(k), found.get(k));
            if (!extra.isEmpty() || !lost.isEmpty()) {
                throw new IllegalStateException(k.about() + ": не заложены, а нашлись " + extra
                        + "; заложены, а не нашлись " + lost);
            }
            if (found.get(k).isEmpty()) throw new IllegalStateException(k.about() + ": в наборе ни одной");
        }
    }

    private static Set<Long> minus(Set<Long> a, Set<Long> b) {
        Set<Long> out = new TreeSet<>(a);
        out.removeAll(b);
        return out;
    }

    /** Сколько чего заложено — строкой для лога сборки. В выпуск она не идёт. */
    public String report() {
        StringJoiner out = new StringJoiner(", ");
        found.forEach((kind, ids) -> out.add(String.format(Locale.ROOT, "%s — %d (%.2f %%)",
                kind.about(), ids.size(), 100.0 * ids.size() / data.rides().size())));
        return out.toString();
    }
}
```

В `Rides` новое — поле `planted`: номера теперь выдаёт он. Метод `price` стал открытым, его зовёт проверка:

```java
// src/main/java/example/velo/gen/Rides.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.money.Money;
import example.velo.money.Vat;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Поездки: день за днём, внутри дня — велосипед за велосипедом. Номера выдаются в конце дня, когда
 * его поездки встали по времени начала.
 */
public final class Rides {
    /** Прокат работает с 6:00 до 23:00 по времени города. */
    static final LocalTime OPEN = LocalTime.of(6, 0);
    static final int OPEN_SECONDS = 17 * 3600;
    /** Сколько поездок у велосипеда в пиковый день, в среднем; в прочие дни — доля {@link Season#share}. */
    static final double PER_BIKE = 4;

    private final double perBike; // с долей профиля: она учтена здесь и больше нигде
    private final Streams.Stream stream;
    private final Ids ids;
    private final List<Station> stations;
    private final List<Bike> bikes;
    private final List<Rider> riders;
    private final Planted planted;
    /** Где велосипед стоит сейчас: следующая поездка начнётся там, где кончилась прошлая. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders,
                 Planted planted, Profile profile) {
        this.perBike = PER_BIKE * profile.scale();
        this.stream = streams.stream("ride");
        this.ids = ids;
        this.stations = stations;
        this.bikes = bikes;
        this.riders = riders;
        this.planted = planted;
        for (Bike b : bikes) place.put(b.id(), b.homeStation());
    }

    /** Поездки всех прошедших дней. */
    public List<Ride> generate(Period period) {
        List<Ride> out = new ArrayList<>();
        int known = 0; // сколько клиентов уже зарегистрировалось: они лежат в начале списка
        for (LocalDate day : period.pastDays()) {
            while (known < riders.size() && !riders.get(known).joined().isAfter(day)) known++;
            out.addAll(day(day, known));
        }
        return out;
    }

    private List<Ride> day(LocalDate day, int known) {
        List<Ride> drafts = new ArrayList<>();
        for (Bike bike : bikes) {
            if (!bike.since().isAfter(day)) drafts.addAll(bikeDay(bike, day, known));
        }
        // начались в одну секунду — решает номер велосипеда: порядок обязан быть одним и тем же всегда
        drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));
        List<Ride> out = new ArrayList<>();
        for (Ride d : drafts) planted.put(d, ids, out); // номер — и, изредка, ошибка
        return out;
    }

    /** День одного велосипеда: ждёт клиента, едет, снова ждёт — и так до закрытия. */
    private List<Ride> bikeDay(Bike bike, LocalDate day, int known) {
        List<Ride> out = new ArrayList<>();
        SplitMix64 r = stream.at(bike.id(), day);
        Instant open = day.atTime(OPEN).toInstant(Period.ZONE);
        // среднее ожидание, секунд: в тихий день клиентов меньше — ждать дольше
        double pause = OPEN_SECONDS / (perBike * Season.share(day));
        int at = (int) r.exponential(pause);
        while (at < OPEN_SECONDS) {
            int seconds = r.between(5 * 60, 45 * 60);
            long rider = riders.get(r.between(0, known - 1)).id();
            int from = place.get(bike.id());
            int to = stations.get(r.between(0, stations.size() - 1)).id();
            Instant start = open.plusSeconds(at);
            Instant end = start.plusSeconds(seconds);
            // номер пока временный: настоящий поездка получит, когда день встанет по порядку
            out.add(new Ride(1, bike.id(), rider, from, to, start, end,
                    price(bike.kind(), seconds, day)));
            place.put(bike.id(), to);
            at += seconds + (int) r.exponential(pause);
        }
        return out;
    }

    /**
     * 49 ₽ за старт и поминутно: 5 ₽ обычный, 8 ₽ электро; сверху НДС по ставке дня поездки. Округляем
     * дважды, как в чеке: сумму без налога и налог.
     */
    public static long price(BikeKind kind, int seconds, LocalDate day) {
        long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);
        long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);
        return Vat.gross(net, day);
    }
}
```

У `VeloData` пятое поле — номера испорченных поездок:

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;

import java.util.List;
import java.util.Map;
import java.util.Set;

/** Весь набор в памяти. Зависит только от аргументов {@link #generate}: ни часов, ни сети внутри нет. */
public record VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides,
                       Map<Planted.Kind, Set<Long>> planted) {

    /** Полный набор. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        return new VeloData(stations, bikes, riders, rides, planted.ids());
    }
}
```

`Main` проверяет набор раньше, чем пишет его на диск:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/** Собрать набор: {@code java -cp target/classes example.velo.Main ПАПКА [small|medium|full]}. */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("запуск: java -cp target/classes example.velo.Main ПАПКА [small|medium|full]");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        // не сказали какой — берём маленький: он собирается за секунду
        Profile profile = args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL;
        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("заложено: " + invariants.report());
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("ссылок проверено %d, номера заняли %d байт%n", refs.checked(), refs.bytes());
    }

    /** Сначала проверить таблицу, потом записать: набор с битой ссылкой до диска не доходит. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d строк  содержимое %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

Тест портит чистую поездку, чинит испорченную и считает доли:

```java
// src/test/java/example/velo/check/InvariantsTest.java
package example.velo.check;

import example.velo.gen.Planted;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;
import java.util.function.UnaryOperator;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.withinPercentage;

class InvariantsTest {
    private static final VeloData SMALL = VeloData.generate(42, Period.VELO, Profile.SMALL);

    /** Набор, в котором поправили одну поездку. */
    private static Invariants with(long id, UnaryOperator<Ride> change) {
        List<Ride> rides = new ArrayList<>(SMALL.rides());
        rides.set((int) id - 1, change.apply(rides.get((int) id - 1)));
        return new Invariants(
                new VeloData(SMALL.stations(), SMALL.bikes(), SMALL.riders(), rides, SMALL.planted()));
    }

    private static Ride priced(Ride r, long kop) {
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(), r.startedAt(),
                r.endedAt(), kop);
    }

    private static Ride minutes(Ride r, int minutes) {
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(), r.startedAt(),
                r.startedAt().plusSeconds(minutes * 60L), r.priceKop());
    }

    private static long clean() {
        return SMALL.rides().stream().map(Ride::id)
                .filter(id -> SMALL.planted().values().stream().noneMatch(ids -> ids.contains(id)))
                .findFirst().orElseThrow();
    }

    @Test
    void onlyPlantedErrorsAreFound() {
        assertThatCode(() -> new Invariants(SMALL).orThrow()).doesNotThrowAnyException();
    }

    /** Ошибка в чистой поездке — уже не «заложено», а поломка генератора. */
    @Test
    void anyOtherErrorStopsTheBuild() {
        assertThatThrownBy(() -> with(clean(), r -> priced(r, 1)).orThrow())
                .hasMessageContaining("цена 1, а по тарифу");
        assertThatThrownBy(() -> with(clean(), r -> minutes(r, -5)).orThrow())
                .isInstanceOf(IllegalStateException.class);
    }

    /** Кто-то «починил» заложенную ошибку: искать стало нечего — сборка тоже стоит. */
    @Test
    void repairedPlantedErrorIsNoticed() {
        long id = SMALL.planted().get(Planted.Kind.BACKWARDS).iterator().next();
        Ride broken = SMALL.rides().get((int) id - 1);
        int seconds = (int) (broken.startedAt().getEpochSecond() - broken.endedAt().getEpochSecond());

        assertThatThrownBy(() -> with(id, r -> new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(),
                r.toStation(), r.startedAt(), r.startedAt().plusSeconds(seconds), r.priceKop())).orThrow())
                .hasMessage("конец раньше начала: не заложены, а нашлись []; "
                        + "заложены, а не нашлись [" + id + "]");
    }

    @Test
    void sharesAreAsPlanned() {
        VeloData full = VeloData.generate(42, Period.VELO);
        int rides = full.rides().size();

        assertThat(full.planted().get(Planted.Kind.BACKWARDS).size())
                .isCloseTo(rides / 100, withinPercentage(10));
        assertThat(full.planted().get(Planted.Kind.TWICE).size())
                .isCloseTo(rides / 200, withinPercentage(10));
    }
}
```

Из `VeloDataTest` ушёл тест про станцию, его работу делает `Invariants`:

```java
// src/test/java/example/velo/gen/VeloDataTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class VeloDataTest {
    private static final VeloData MARCH = until(LocalDate.of(2026, 3, 1));
    private static final VeloData APRIL = until(LocalDate.of(2026, 4, 1));

    private static VeloData until(LocalDate now) {
        return VeloData.generate(42, Period.VELO.withNow(now));
    }

    /** Набор продлили на месяц: всё, что уже было, осталось на своих местах, новое — в хвосте. */
    @Test
    void longerPeriodOnlyAddsATail() {
        assertThat(APRIL.rides()).hasSizeGreaterThan(MARCH.rides().size());
        assertThat(APRIL.rides().subList(0, MARCH.rides().size())).isEqualTo(MARCH.rides());
        assertThat(APRIL.riders().subList(0, MARCH.riders().size())).isEqualTo(MARCH.riders());
        assertThat(APRIL.bikes()).isEqualTo(MARCH.bikes()); // планы закупок те же
    }

    /** Как было бы, выдавай мы номера велосипед за велосипедом: у второго велосипеда всё бы съехало. */
    @Test
    void numberingByBikeWouldShift() {
        assertThat(firstPlaceOfBike2(APRIL.rides())).isGreaterThan(firstPlaceOfBike2(MARCH.rides()));
    }

    private static int firstPlaceOfBike2(List<Ride> rides) {
        return rides.stream()
                .sorted(Comparator.comparing(Ride::bikeId).thenComparing(Ride::startedAt))
                .map(Ride::bikeId).toList().indexOf(2L);
    }

    @Test
    void numbersFollowTime() {
        List<Ride> rides = MARCH.rides();
        for (int i = 0; i < rides.size(); i++) assertThat(rides.get(i).id()).isEqualTo(i + 1);

        assertThat(rides).isSortedAccordingTo(Comparator.comparing(Ride::startedAt));
    }

    /** Весенняя партия уже в списке велосипедов, но ездить на ней ещё некому. */
    @Test
    void plannedBikesHaveNoRides() {
        List<Long> planned = MARCH.bikes().stream()
                .filter(b -> b.since().isAfter(LocalDate.of(2026, 3, 1))).map(Bike::id).toList();

        assertThat(planned).hasSize(40);
        assertThat(MARCH.rides()).extracting(Ride::bikeId).doesNotContainAnyElementsOf(planned);
    }
}
```
