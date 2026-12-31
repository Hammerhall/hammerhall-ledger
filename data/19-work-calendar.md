# Производственный календарь: почему рабочую субботу нельзя вычислить

> «Когда данные меняются» · статья 19 · читать минут 25
>
> **Для кого.** Отчёт сам решает, какой день рабочий: будни минус праздники.
> И ошибается. Чтобы повторить, нужны JDK 25, Maven, Python 3, `velo` после
> [статьи 18](https://hammerhall.io/ledger/data/18-one-database)
> и Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть).
>
> **Что будет.** Двенадцать дней, в которых ошибается простое правило,
> и у каждого сказано, кто его назначил. Таблица, где у дня есть страна, вид
> и основание. И календарь, который однажды кончается: что отвечать о дне,
> которого в нём нет.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем отчёту календарь

Сколько раз велосипеды брали в рабочие дни ноября 2025 года? Запрос ответил:
968. Какой день рабочий, он решал сам: будни минус праздник 4 ноября. Таких
дней вышло 19. Проверили по **производственному календарю**, списку дней
года с пометкой, работают в этот день или нет. Там тоже 19. Число сошлось,
отчёт отдали.

А дни в двух списках разные. Суббота 1 ноября в том году была рабочей,
понедельник 3 ноября — выходным. Правило одну дату потеряло, другую взяло
лишней, и в сумме этого не видно. Верный ответ — 973 поездки.

Ни неделя, ни список праздников не скажут, что эта суббота рабочая. Так
решило правительство, больше чем за год до неё.

Если ты пришёл за одним ответом, вот он:

1. Рабочий день не вычисляют. Его назначают закон и постановление
   правительства, на каждый год заново.
2. Возьми список праздников и переносов готовым и сохрани копию, с датой
   и суммой. Сделай из неё таблицу, строка на каждый день.
3. У календаря есть последний день. О том, что дальше, он отвечает
   «не знаю», а не «рабочий».

Проверим это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. Велопроката в `hammerhall-data` нет — это пример для статьи.
Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Где ошибается простое правило

### Девятнадцать и девятнадцать

Возьми файлы из «Примера целиком» и положи их в `velo`. Там же сказано,
какие три файла поправить руками. Таблиц в наборе станет шесть, новая
называется `calendar`. Обнови описание базы, запиши ожидания всех трёх
размеров и собери проект:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

`Ddl` пишет файл `velo.sql` с командами `CREATE TABLE`. Слово `freeze`
записывает **ожидания**: сколько в каждой таблице строк и какова сумма
её содержимого
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).
Сборка зелёная, в ней 197 тестов.

В папке `out` остался полный набор, он собирался последним. Проверь его
и загрузи в новую базу. База `velo` могла остаться от прошлых статей,
и `dropdb` удалит её без вопросов. Держишь под этим именем своё — возьми
другое:

```bash
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv | tail -1
dropdb --if-exists velo
createdb velo
psql -q -d velo -v out=out -v profile=full -f schema/load.psql
```

```
ВЫПУСК В ПОРЯДКЕ
…
 home     |      294 |    294
 calendar |      638 |    638
(6 rows)
…
База готова.
```

Теперь повтори отчёт. Один и тот же ноябрь посчитаем двумя способами,
по правилу и по календарю:

```bash
psql -d velo -c "SELECT count(*) FILTER (WHERE extract(isodow FROM day) < 6 AND kind <> 'holiday') AS by_rule,
    count(*) FILTER (WHERE kind IN ('working', 'working_weekend')) AS by_calendar
  FROM ride JOIN calendar ON day = (started_at AT TIME ZONE INTERVAL '3 hours')::date
  WHERE country = 'RU' AND day BETWEEN '2025-11-01' AND '2025-11-30'"
```

```
 by_rule | by_calendar
---------+-------------
     968 |         973
(1 row)
```

`isodow` — номер дня недели, от 1 у понедельника до 7 у воскресенья. `FILTER`
оставляет счётчику только подходящие строки. День поездки взят по времени
Ольховска, как и в прошлых отчётах. Условие на `country` говорит, чей
календарь спрашиваем. Страна в таблице пока одна, но ляжет рядом вторая,
и без условия каждая поездка посчитается дважды.

Первый счётчик и есть простое правило. Праздники он знает, четвёртое ноября
не посчитал. Подвели его первое и третье.

### Шесть дней, пять видов

Посмотри на эти дни в самой таблице:

```bash
psql -d velo -c "SELECT day, extract(isodow FROM day) AS dow, kind, basis FROM calendar
  WHERE day BETWEEN '2025-10-31' AND '2025-11-05' ORDER BY day"
```

```
    day     | dow |      kind       |               basis
------------+-----+-----------------+------------------------------------
 2025-10-31 |   5 | working         |
 2025-11-01 |   6 | working_weekend | постановление от 04.10.2024 № 1335
 2025-11-02 |   7 | weekend         |
 2025-11-03 |   1 | day_off         | постановление от 04.10.2024 № 1335
 2025-11-04 |   2 | holiday         | ТК РФ, ст. 112, ч. 1
 2025-11-05 |   3 | working         |
(6 rows)
```

В `basis` записано основание: кто сделал этот день таким. У обычного дня там
пусто. Видов у дня пять, и здесь попались все:

| вид | что это | работают |
|---|---|---|
| `working` | обычный будний день | да |
| `weekend` | обычные суббота и воскресенье | нет |
| `holiday` | праздник | нет |
| `day_off` | будний день, на который перенесли выходной | нет |
| `working_weekend` | суббота или воскресенье, чей выходной отдали | да |

Одного столбца «рабочий: да или нет» отчёту хватило бы. Но по нему
не видно, почему суббота вдруг рабочая. А спросят именно об этом.

### Двенадцать дней

Вид `day_off` или `working_weekend` есть у тех дней, о которых простое
правило говорит неправду. Выпиши их за весь период набора, это год и девять
месяцев:

```bash
psql -d velo -c "SELECT day, extract(isodow FROM day) AS dow, kind, basis FROM calendar
  WHERE kind IN ('day_off', 'working_weekend') ORDER BY day"
```

```
    day     | dow |      kind       |               basis
------------+-----+-----------------+------------------------------------
 2025-11-01 |   6 | working_weekend | постановление от 04.10.2024 № 1335
 2025-11-03 |   1 | day_off         | постановление от 04.10.2024 № 1335
 2025-12-31 |   3 | day_off         | постановление от 04.10.2024 № 1335
 2026-01-09 |   5 | day_off         | постановление от 24.09.2025 № 1466
 2026-03-09 |   1 | day_off         | ТК РФ, ст. 112, ч. 2
 2026-05-11 |   1 | day_off         | ТК РФ, ст. 112, ч. 2
 2026-12-31 |   4 | day_off         | постановление от 24.09.2025 № 1466
 2027-02-20 |   6 | working_weekend | постановление от 17.09.2026 № 1187
 2027-02-22 |   1 | day_off         | постановление от 17.09.2026 № 1187
 2027-05-03 |   1 | day_off         | ТК РФ, ст. 112, ч. 2
 2027-05-10 |   1 | day_off         | ТК РФ, ст. 112, ч. 2
 2027-06-14 |   1 | day_off         | ТК РФ, ст. 112, ч. 2
(12 rows)
```

Смотри на последний столбец. Закон здесь один,
[статья 112 Трудового кодекса](https://www.consultant.ru/document/cons_doc_LAW_34683/98ef2900507766e70ff29c0b9d8e2353ea80a1cf/).
В ней пять частей, и нам нужны три:

* **первая** перечисляет праздники, четырнадцать дат. От года к году они
  не меняются, их простое правило и знает;
* **вторая** говорит, что делать, когда праздник выпал на выходной. Этот
  выходной достаётся ближайшему рабочему дню после праздника. Отсюда пять
  дней из двенадцати;
* **пятая** разрешает правительству переносить выходные своим решением.
  Январь ему отдан ещё второй частью: два выходных, совпавших с новогодними
  праздниками, оно ставит на другие дни года. Отсюда остальные семь дней.

Пять дней вычислить можно, в законе есть правило. Для семи правила нет, есть
решение. Рабочая суббота была одна в 2025 году, ни одной в 2026-м
и снова одна в 2027-м. Из этих чисел следующий год не вывести.

🔑 Рабочий день не вычисляют, его назначают. Поэтому календарь приходит
в набор снаружи, готовым списком, как и станции.

Но и те пять дней мы вычислять не стали. Иначе половину календаря писала бы
программа, половину — человек, и о каждом спорном дне пришлось бы выяснять,
чей он. Поэтому список один на все двенадцать, и у каждого есть основание.

---

## Часть 2. Календарь приходит снимком

### Что в снимке

**Снимок** — копия источника на день, с датой и суммой sha256
([статья 2](https://hammerhall.io/ledger/data/2-source-snapshot)). Так
в `velo` с самого начала приходят станции, теперь так же приходит
и календарь. Станции выдуманы, клиенты тоже, а календарь настоящий,
российский: отдельного постановления для Ольховска никто не писал.

Вот начало файла:

```
day	kind	moved_from	basis
2025-11-03	day_off	2025-11-01	постановление от 04.10.2024 № 1335
2025-11-04	holiday	\N	ТК РФ, ст. 112, ч. 1
2025-12-31	day_off	2025-01-05	постановление от 04.10.2024 № 1335
```

В `moved_from` записано, у какого дня забрали выходной. Знак `\N` значит
«пусто»: праздник ниоткуда не переносили. Строк в файле 41, это 29 праздников
и 12 перенесённых выходных, до конца 2027 года. С двенадцатью днями выше
число совпало случайно: там выходных десять, а ещё две рабочие субботы.
Обычных дней в файле нет. Их даёт неделя, хозяин ей не нужен.

Закон и постановления — это текст, в таблицу мы перевели его руками. Поэтому
основание стоит в каждой строке: открой постановление с этим номером
и сверь. Раздавать такой список можно,
[законы и постановления](https://www.consultant.ru/document/cons_doc_LAW_64629/be05678dc42ddc67aae5be9ba9beebd367fb9a3f/)
авторским правом не охраняются.

Сумму файла держит паспорт набора. Поменяют в снимке хоть одну дату,
и сборка не начнётся
([статья 11](https://hammerhall.io/ledger/data/11-passport-and-inputs)).

### Один перенос — два дня

Поищи в снимке субботу 1 ноября. Отдельной строки у неё нет, она стоит
только в столбце `moved_from`, у понедельника. Рабочей её делает программа,
в классе `Calendar`:

```java
Special s = named.get(day);          // что о дне сказано в снимке
DayKind kind = CalendarSource.weekend(day) ? DayKind.WEEKEND : DayKind.WORKING;
String basis = null;
if (s != null) {
    kind = s.kind();
    basis = s.basis();
} else if (given.containsKey(day)) { // выходной отдали, праздника в этот день нет — работают
    kind = DayKind.WORKING_WEEKEND;
    basis = given.get(day).basis();
}
```

`named` — карта `Map` с днями из снимка. `given` — такая же карта с днями,
у которых выходной забрали.

Можно было записать перенос двумя строками: понедельник отдыхает, суббота
работает. Но две строки однажды разойдутся, одну из них забудут. Здесь
перенос — одна строка, и забыть его можно только целиком.

⚠️ Отдать выходной ещё не значит выйти на работу. 3 января 2026 года —
и суббота, и праздник. Выходной этой субботы достался пятнице 9 января,
а праздник остался на месте. Поэтому программа сначала смотрит, что сказано о самом
дне, и только потом — не отдали ли его выходной. Мы поменяли две проверки
местами, и на работу вышли девять праздников, среди них 9 мая.

### Как это в `hammerhall-data`

Там календарь России — класс `RuCalendar`, и рабочие субботы в нём
[записаны руками](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/time/RuCalendar.java#L53-L56):

```java
// фрагмент: hammerhall-data, RuCalendar.java
/** Рабочие субботы (перенос постановлением): 2024 — № 1314, 2025 — № 1335, 2027 — № 1187. */
private static final Set<LocalDate> WORKING_WEEKEND = new TreeSet<>(List.of(
        LocalDate.of(2024, 4, 27), LocalDate.of(2024, 11, 2), LocalDate.of(2024, 12, 28),
        LocalDate.of(2025, 11, 1), LocalDate.of(2027, 2, 20)));
```

Пять дат за четыре года, и рядом — номера постановлений. Формулы нет
и там.

Набор `wld`, в нём собраны страны и города мира, публикует этот календарь
таблицей, день за днём до конца 2030 года. Постановления есть только
до 2027-го, поэтому у каждого дня [отмечено](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/wld/README.md?plain=1#L186-L192),
официальный это год или прогноз. В `velo` прогноза нет: чего не назначили,
того в таблице не найдёшь.

---

## Часть 3. Таблица, у которой есть хозяин

### Страна и день

Вот правила таблицы, как их записал в `velo.sql` класс `Ddl`:

```sql
    CONSTRAINT calendar_once UNIQUE (country, day),
    CONSTRAINT calendar_country CHECK (country ~ '^[A-Z]{2}$'),
    CONSTRAINT calendar_kind CHECK (kind IN ('working', 'weekend', 'holiday', 'day_off', 'working_weekend'))
```

Страна в `velo` одна, а столбец под неё есть. Без него таблица молчала бы
о том, чей это календарь. И второй календарь положить рядом было бы некуда:
1 ноября в нём тоже есть.

Попробуй добавить субботу 1 ноября ещё раз, сначала для России, потом для
страны `ZZ`:

```bash
psql -d velo -c "INSERT INTO calendar VALUES (639, 'RU', DATE '2025-11-01', 'weekend', NULL)"
psql -d velo -c "INSERT INTO calendar VALUES (639, 'ZZ', DATE '2025-11-01', 'weekend', NULL)"
```

```
ERROR:  duplicate key value violates unique constraint "calendar_once"
DETAIL:  Key (country, day)=(RU, 2025-11-01) already exists.
INSERT 0 1
```

Второй вид у того же дня база не приняла. А в другой стране это обычная
суббота, и строка встала.

### Код, а не название

Теперь напиши страну словом:

```bash
psql -d velo -c "INSERT INTO calendar VALUES (640, 'Россия', DATE '2025-11-01', 'weekend', NULL)"
```

```
ERROR:  new row for relation "calendar" violates check constraint "calendar_country"
DETAIL:  Failing row contains (640, Россия, 2025-11-01, weekend, null).
```

Слово каждый пишет по-своему: «Россия», «РФ», Russia. Для базы это три
страны, и правило `calendar_once` их не остановит. Поэтому берут код.
Международный список **ISO 3166-1** даёт каждой стране две латинские буквы,
у России это `RU`. Часть кодов отдана тем, кому нужно завести что-то своё,
и `ZZ` среди них. Настоящей страны под ним нет, для опыта он и годится.

⚠️ Правило `calendar_country` проверяет форму, а не страну. Две любые
заглавные буквы оно пропустит. Пока страна одна, этого хватает. Станет
больше — заведи таблицу стран и сошлись на неё внешним ключом.

Убери лишнюю строку:

```bash
psql -d velo -c "DELETE FROM calendar WHERE country = 'ZZ'"
```

```
DELETE 1
```

### Три вопроса к чужому списку

Календарь и список стран — **справочники**. Так зовут чужой список,
на который опираются твои данные. Сам ты его не правишь, но меняться
он будет. Прежде чем взять справочник, задай ему три вопроса:

| вопрос | что отвечает календарь |
|---|---|
| Кто хозяин? | закон и правительство, номер стоит в `basis` |
| Чем названа запись? | кодом страны и днём |
| До какого дня он верен? | до 31 декабря 2027 года |

О третьем вопросе вспоминают, когда список уже разошёлся с соседним.
В `wld` основную валюту страны сверили по двум справочникам, и они
[не сошлись в двух странах](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/wld/README.md?plain=1#L165),
в Болгарии и Лесото. Верят там тому, у которого при каждой валюте стоят
даты.

### Дня нет — и ответа нет

Таблица кончается 30 июня 2027 года, этим днём кончается и весь набор.
Спроси о следующем:

```bash
psql -d velo -c "SELECT kind FROM calendar WHERE day = DATE '2027-07-01'"
```

```
 kind
------
(0 rows)
```

Это не «рабочий» и не «выходной», а «не знаю».

⚠️ В отчёте не будет видно и этого. Обычный `JOIN` оставляет только строки,
которым нашлась пара. Поездки за июль 2027 года выпали бы из ответа,
а ошибки не было бы. Поэтому сначала сравни последний день календаря
с последним днём отчёта и только потом соединяй.

Генератор о конце календаря говорит сам. В классе `Period` поставь
последним днём набора `LocalDate.of(2028, 1, 31)` и собери:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalArgumentException:
    календарь известен с 2025-10-01 по 2027-12-31, а нужен с 2025-10-01 по 2028-01-31:
    нового года в нём нет, пока его не назначили
…
```

Длинную строку мы разбили. Верни в `Period` 30 июня 2027 года,
`LocalDate.of(2027, 6, 30)`.

Последний день снимка записан в коде, константой `UNTIL`. Из самого файла
его не узнать. Последняя строка там о 31 декабря 2027 года, а дальше пусто.
То ли праздников нет, то ли о них ещё не известно.

Когда эта граница сдвинется, известно заранее. Постановление о переносах
на следующий год обязаны опубликовать не позже чем за месяц до него. Значит,
2028 год появится к декабрю 2027-го.

---

## Часть 4. Чем платим

### Число, которое считали не мы

Сумма доказывает, что снимок тот же. Что он верен, она не докажет,
а набирал его человек. Представь, что один перенос пропустили: с субботы
12 июня на понедельник 14 июня 2027 года. Сделай это в копии проекта
и честно пересчитай сумму там, где она записана:

```bash
cp -r . ../velo-lost && cd ../velo-lost
snapshot=src/main/resources/source/calendar-ru-2026-12-01.tsv
was=$(sha256sum $snapshot | cut -c1-64)
sed -i '/^2027-06-14/d' $snapshot
now=$(sha256sum $snapshot | cut -c1-64)
sed -i "s/$was/$now/" dataset.properties src/main/resources/source/calendar-ru.snapshot
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
mvn test -Dtest=CalendarTest
```

```
velo-data-v2: входов проверено 2
…
calendar.tsv.gz      638 строк, частей 0, содержимое 1063b419e6dbd946…
…
Expected size: 247 but was: 248 in:
…
[ERROR] Tests run: 7, Failures: 2, Errors: 0, Skipped: 0
…
```

Набор собрался и ничего не заметил. Покраснели два теста, но цена у них
разная.

Один помнит те самые двенадцать дней. Их мы посчитали по этому же снимку.
Пропусти перенос с самого начала, и в тесте стояло бы одиннадцать. Он был бы
зелёным и ничего бы не сказал.

Второй держит число 247. Столько рабочих дней в 2027 году насчитала
справочная система
[КонсультантПлюс](https://www.consultant.ru/law/ref/calendar/proizvodstvennye/2027/),
и нашей ошибки она не повторила. У нас вышло 248.

🔑 Список, набранный руками, сверяй с числом, которое считал кто-то другой.

Ловит такое число не всё. Запиши перенос на вторник вместо понедельника,
и рабочих дней останется столько же. Так было и в ноябре 2025 года: 19 и 19.
Поэтому тестам нужны оба, и число, и список дней.

Вернись в свой проект командой `cd -`.

### Почему `calendar` лежит в `velo`

[Статья 18](https://hammerhall.io/ledger/data/18-one-database) советует дать
общему справочнику свою схему, а наш лежит среди таблиц проката. Причина
в том, что общим он пока не стал. Спрашивает его один прокат, и календарь
едет с ним: тот же выпуск, те же ожидания, та же команда загрузки.
Понадобится соседу — переедет:

```bash
psql -d velo -c "CREATE SCHEMA ref" -c "ALTER TABLE calendar SET SCHEMA ref"
```

```
CREATE SCHEMA
ALTER TABLE
```

Строки, ключ и все три правила переехали вместе с таблицей.

⚠️ Выпуск о переезде не знает. Загрузи набор заново, и календарей в базе
станет два: прежний в `ref`, новый снова рядом с прокатом. Когда соседей
наберётся двое-трое, календарю пора в отдельный набор, со своей версией.

### Прокат живёт по старому правилу

Сколько поездок придётся на день, в `velo` решает класс `Season`
([статья 7](https://hammerhall.io/ledger/data/7-plausible-data)). Список
праздников в нём упрощён, а переносов нет вовсе. Для него 1 ноября осталось
обычной субботой.

Теперь календарь есть, а `Season` прежний, и это нарочно. Поправь его,
и поездки сменятся, а старые таблицы обещаны байт в байт
([статья 16](https://hammerhall.io/ledger/data/16-history)). Поэтому 968
и 973 говорят, какие дни попали в отчёт. Катаются ли люди в рабочую субботу
иначе, по этим данным не узнать.

### Что ещё в счёте

* **Каждую осень — новый снимок.** Старый не правят, на нём стоят прежние
  выпуски. Перенести выходной закон разрешает и посреди года, если объявить
  об этом хотя бы за два месяца.
* **Неделя здесь пятидневная.** Кто работает шесть дней, тому нужен другой
  календарь.
* **О часах таблица молчит.** Накануне праздника рабочий день короче
  на час, это уже
  [статья 95](https://www.consultant.ru/document/cons_doc_LAW_34683/86287a710c97a09cdcebbbf1434ea8ee3f5cdf50/)
  того же кодекса. В `wld` такие дни отмечены, в `velo` — нет.

Убери за собой: `dropdb velo && rm -rf ../velo-lost`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Рабочих дней в ноябре 2025 года 19 и по правилу, и по календарю. Почему
   отчёт всё равно неверен?
2. Пять дней из двенадцати можно вычислить, а семь — нельзя. Чем они
   отличаются?
3. О субботе 1 ноября в снимке нет отдельной строки. Откуда программа знает,
   что она рабочая?
4. Выходной 3 января 2026 года отдали девятому. Почему третье не стало
   рабочим?
5. Почему страну пишут кодом и чего правило `calendar_country`
   не проверяет?
6. Запрос о 1 июля 2027 года вернул ноль строк. Что это значит и что
   случится с поездками за этот день в отчёте?
7. Перенос пропустили, а суммы честно пересчитали. Какой из двух тестов
   поймал бы это, даже если бы ошибка была с первого дня?
8. Когда календарю пора переехать из схемы проката в свою?

---

## Что дальше

У календаря каждый столбец был известен заранее. Чужая программа так
не обещает: сегодня она шлёт четыре поля, завтра пять, а о пятом спросят
через пять месяцев.
[Статья 20 «Сырой ответ в JSONB»](https://hammerhall.io/ledger/data/20-raw-json):
что хранить целиком, а что — столбцами.

## Первоисточники

* [Трудовой кодекс, статья 112](https://www.consultant.ru/document/cons_doc_LAW_34683/98ef2900507766e70ff29c0b9d8e2353ea80a1cf/) —
  праздники, перенос по закону и перенос решением;
* постановления правительства о переносах:
  [№ 1335 от 04.10.2024](https://rg.ru/documents/2024/10/08/pravitelstvo-post1335-site-dok.html),
  [№ 1466 от 24.09.2025](https://www.consultant.ru/document/cons_doc_LAW_515170/),
  [№ 1187 от 17.09.2026](https://www.consultant.ru/law/hotdocs/95680.html) —
  каждое на полстраницы, сверь даты сам;
* [Производственный календарь на 2027 год](https://www.consultant.ru/law/ref/calendar/proizvodstvennye/2027/) —
  те самые 247 дней, посчитанные не нами;
* [ISO 3166: словарь терминов](https://www.iso.org/glossary-for-iso-3166.html) —
  какие коды отданы для своих нужд;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html) —
  что переезжает вместе с таблицей при `SET SCHEMA`.

---

## Пример целиком

Это песочница `velo` после статьи 19. Нужны JDK 25, Maven, Python 3, `gzip`
и Postgres 16 или новее вместе с `contrib`. Команды прогнаны на Linux
с PostgreSQL 16.15 и 17.12, а те, что для базы, — ещё и на Windows,
в Docker, образ `postgres:17-alpine`. Остальные файлы —
из [статей 1–18](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются.

Новых файлов восемь, ещё пять замени целиком. Файлов `schema/velo.sql`
и `expected/velo-data-v2-*.tsv` здесь нет: первый пишет `Ddl`, остальные —
`freeze`. Три файла правят на месте, с них и начнём.

В `release/SOURCE.md` впиши таблицу в список файлов и в размеры, каждую
строку — последней:

```
| `calendar.tsv.gz` | производственный календарь, день за днём | вход: закон и постановления, снимок |
```

```
| `calendar` | 638 | 638 | 638 |
```

В конец раздела «Откуда данные» добавь абзац:

```
Календарь — настоящий, российский: праздники из статьи 112 Трудового кодекса и переносы из постановлений
правительства № 1335 (2025 год), № 1466 (2026) и № 1187 (2027). Основание стоит у каждого такого дня. Список
особых дней составлен для этого набора, снимок — 1 декабря 2026 года; на 2028 год переносов в нём ещё нет.
```

Там же поправь фразу под размерами и первую строку раздела «Лицензия»:

```
Станции, велосипеды, их приписки и календарь во всех размерах одни; клиентов и поездок в `small` — примерно сотая часть от `full`,
в `medium` — десятая.
```

```
Сгенерированное (`bike`, `rider`, `ride`, `home`, `calendar`) — CC0 1.0: бери куда угодно, в том числе в платную работу,
```

В `VeloContractTest` добавь `calendar` к таблицам, одинаковым во всех
размерах:

```java
// фрагмент: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home", "calendar")) {
```

В `InputFilesTest` подключи `example.velo.source.CalendarSource` и замени
последний тест: входов у набора стало два.

```java
// фрагмент: InputFilesTest.java, вместо прежнего ownPassportMatchesTheSnapshot
/** Паспорт самого velo: входы на месте, и сумма каждого — та же, что в описании снимка. */
@Test
void ownPassportMatchesTheSnapshot() throws IOException {
    Passport velo = Passport.read(Path.of(Passport.FILE));

    assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(2);
    assertThat(velo.inputs()).extracting(Passport.Input::sha256Tsv).containsExactly(
            Snapshot.load(StationSource.SNAPSHOT).sha256(),
            Snapshot.load(CalendarSource.SNAPSHOT).sha256());
}
```

Снимок календаря создаёт команда, запусти её из корня проекта. Поля здесь
разделены чертой, а `tr` меняет её на табуляцию: при копировании
со страницы табуляция часто превращается в пробелы.

```bash
tr '|' '\t' > src/main/resources/source/calendar-ru-2026-12-01.tsv <<'EOF'
day|kind|moved_from|basis
2025-11-03|day_off|2025-11-01|постановление от 04.10.2024 № 1335
2025-11-04|holiday|\N|ТК РФ, ст. 112, ч. 1
2025-12-31|day_off|2025-01-05|постановление от 04.10.2024 № 1335
2026-01-01|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-02|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-03|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-04|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-05|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-06|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-07|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-08|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-01-09|day_off|2026-01-03|постановление от 24.09.2025 № 1466
2026-02-23|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-03-08|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-03-09|day_off|2026-03-08|ТК РФ, ст. 112, ч. 2
2026-05-01|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-05-09|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-05-11|day_off|2026-05-09|ТК РФ, ст. 112, ч. 2
2026-06-12|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-11-04|holiday|\N|ТК РФ, ст. 112, ч. 1
2026-12-31|day_off|2026-01-04|постановление от 24.09.2025 № 1466
2027-01-01|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-02|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-03|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-04|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-05|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-06|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-07|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-01-08|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-02-22|day_off|2027-02-20|постановление от 17.09.2026 № 1187
2027-02-23|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-03-08|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-05-01|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-05-03|day_off|2027-05-01|ТК РФ, ст. 112, ч. 2
2027-05-09|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-05-10|day_off|2027-05-09|ТК РФ, ст. 112, ч. 2
2027-06-12|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-06-14|day_off|2027-06-12|ТК РФ, ст. 112, ч. 2
2027-11-04|holiday|\N|ТК РФ, ст. 112, ч. 1
2027-11-05|day_off|2027-01-02|постановление от 17.09.2026 № 1187
2027-12-31|day_off|2027-01-03|постановление от 17.09.2026 № 1187
EOF
```

Описание снимка и паспорт набора, в нём теперь два входа:

```
# src/main/resources/source/calendar-ru.snapshot
# Снимок календаря: праздники и переносы России с 2025-10-01 по 2027-12-31.
# Город выдуман, а календарь — настоящий.
# Список составлен по закону и трём постановлениям, они названы в столбце basis; опубликованы на origin.
# Осенью выйдет постановление на 2028 год — будет новый файл с новой датой и новая сумма. Старый не правят.
name=«Праздники и переносы выходных», по ТК РФ и постановлениям правительства
date=2026-12-01
origin=http://publication.pravo.gov.ru
license=CC0-1.0
file=calendar-ru-2026-12-01.tsv
sha256=9a35dc02103261852c1f727dc1c2729a9ed2e214770a716c871fdf4d89583df7
```

```
# dataset.properties
# Паспорт набора: что это, под какой лицензией, какие бывают размеры и что нужно на вход.
# Формат — «ключ=значение»: без пробелов вокруг «=», комментарий — отдельной строкой.
# Тогда файл одинаково читают bash, Python и Java.
code=velo
title=Велопрокат Ольховска
version=velo-data-v2
license=CC0-1.0
profiles=small medium full

# Входы — чужие данные. Сумма считается по содержимому: сожмут файл иначе — вход тот же, поменяют
# хоть одну строку — сборка не начнётся.
inputs=stations calendar
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
input.calendar.file=src/main/resources/source/calendar-ru-2026-12-01.tsv
input.calendar.sha256_tsv=9a35dc02103261852c1f727dc1c2729a9ed2e214770a716c871fdf4d89583df7
```

День, его вид, чтение снимка и сам календарь — новые файлы:

```java
// src/main/java/example/velo/model/DayKind.java
package example.velo.model;

import java.util.Locale;

/** Каким бывает день: по неделе, по закону или по переносу. */
public enum DayKind {
    /** Будний, работают. */
    WORKING(true),
    /** Обычные суббота и воскресенье. */
    WEEKEND(false),
    /** Праздник: его назвал закон. */
    HOLIDAY(false),
    /** Будний, на который перенесли выходной. */
    DAY_OFF(false),
    /** Суббота или воскресенье, чей выходной отдали другому дню: работают. */
    WORKING_WEEKEND(true);

    private final boolean works;

    DayKind(boolean works) {
        this.works = works;
    }

    /** Работают ли в такой день. */
    public boolean works() {
        return works;
    }

    /** Как вид пишется в файле и в базе: {@code day_off}. */
    public String code() {
        return name().toLowerCase(Locale.ROOT);
    }

    /** Вид по записи в файле; незнакомый — исключение. */
    public static DayKind parse(String code) {
        for (DayKind k : values()) if (k.code().equals(code)) return k;
        throw new IllegalArgumentException("вид дня неизвестен: " + code);
    }
}
```

```java
// src/main/java/example/velo/model/CalendarDay.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * День производственного календаря.
 *
 * @param id      номер строки, больше нуля
 * @param country страна двумя буквами по ISO 3166-1: календарь у каждой свой
 * @param day     день
 * @param kind    каким он был или будет
 * @param basis   чем это назначено; {@code null} — ничем, день обычный
 */
public record CalendarDay(long id, String country, LocalDate day, DayKind kind, String basis) {
    public CalendarDay {
        if (id <= 0) throw new IllegalArgumentException("номер дня должен быть > 0: " + id);
        if (!country.matches("[A-Z]{2}")) {
            throw new IllegalArgumentException("страна — две буквы ISO 3166-1, а не " + country);
        }
        Objects.requireNonNull(day, "day");
        Objects.requireNonNull(kind, "kind");
    }
}
```

```java
// src/main/java/example/velo/source/CalendarSource.java
package example.velo.source;

import example.velo.model.DayKind;
import example.velo.snapshot.Snapshot;

import java.nio.charset.StandardCharsets;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/**
 * Особые дни календаря — из снимка, как и станции. В нём только то, что кто-то назначил: праздники
 * и переносы. Обычные будни и выходные в снимок не пишут, их даёт неделя.
 */
public final class CalendarSource {
    public static final String SNAPSHOT = "source/calendar-ru.snapshot";
    public static final String COUNTRY = "RU";
    /** С какого дня по какой снимок говорит обо всех назначениях. Дальше он не молчит, а не знает. */
    public static final LocalDate FROM = LocalDate.of(2025, 10, 1);
    public static final LocalDate UNTIL = LocalDate.of(2027, 12, 31);
    static final String HEADER = "day\tkind\tmoved_from\tbasis";

    private CalendarSource() {
    }

    /**
     * Назначенный день.
     *
     * @param movedFrom с какого дня взяли этот выходной; у праздника — {@code null}
     * @param basis     закон или постановление
     */
    public record Special(LocalDate day, DayKind kind, LocalDate movedFrom, String basis) {
    }

    /** Особые дни из снимка: лицензия проверена, сумма совпала. */
    public static List<Special> days() {
        Snapshot snapshot = Snapshot.load(SNAPSHOT);
        new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());
        return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
    }

    static List<Special> parse(String file, String text) {
        List<String> lines = text.lines().toList();
        if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
            throw new IllegalArgumentException(file + ": заголовок не тот, ждали " + HEADER);
        }
        List<Special> out = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            String[] f = lines.get(i).split("\t", -1);
            String where = file + ":" + (i + 1) + ": ";
            if (f.length != 4) {
                throw new IllegalArgumentException(where + "полей " + f.length + ", ждали 4");
            }
            LocalDate from = f[2].equals("\\N") ? null : LocalDate.parse(f[2]);
            Special s = new Special(LocalDate.parse(f[0]), DayKind.parse(f[1]), from, f[3]);
            String error = error(s);
            if (error != null) throw new IllegalArgumentException(where + error);
            out.add(s);
        }
        return List.copyOf(out);
    }

    /** Опечатку в дате сумма не заметит, если её посчитали после опечатки; кое-что заметит неделя. */
    private static String error(Special s) {
        if (s.kind() == DayKind.HOLIDAY) return s.movedFrom() == null ? null : "праздник не переносят";
        if (s.kind() != DayKind.DAY_OFF) return "в снимке — праздники и переносы, а не " + s.kind().code();
        if (weekend(s.day())) return s.day() + " — и так выходной";
        if (s.movedFrom() == null || !weekend(s.movedFrom())) {
            return "перенесли не выходной: " + s.movedFrom();
        }
        return null;
    }

    /** Суббота или воскресенье. */
    public static boolean weekend(LocalDate day) {
        return day.getDayOfWeek().compareTo(DayOfWeek.SATURDAY) >= 0;
    }
}
```

```java
// src/main/java/example/velo/gen/Calendar.java
package example.velo.gen;

import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.source.CalendarSource;
import example.velo.source.CalendarSource.Special;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Календарь день за днём: неделя даёт обычные дни, снимок — всё, что назначили поверх неё. */
public final class Calendar {
    private Calendar() {
    }

    /** Все дни от {@code from} до {@code to}, оба входят. */
    public static List<CalendarDay> generate(LocalDate from, LocalDate to, List<Special> specials) {
        if (from.isBefore(CalendarSource.FROM) || to.isAfter(CalendarSource.UNTIL)) {
            throw new IllegalArgumentException("календарь известен с " + CalendarSource.FROM + " по "
                    + CalendarSource.UNTIL + ", а нужен с " + from + " по " + to
                    + ": нового года в нём нет, пока его не назначили");
        }
        Map<LocalDate, Special> named = new HashMap<>(); // день → что о нём сказано
        Map<LocalDate, Special> given = new HashMap<>(); // день, чей выходной отдали → кому и почему
        for (Special s : specials) {
            if (named.put(s.day(), s) != null) throw new IllegalArgumentException(s.day() + " назван дважды");
            if (s.movedFrom() != null) given.put(s.movedFrom(), s);
        }
        List<CalendarDay> out = new ArrayList<>();
        for (LocalDate day = from; !day.isAfter(to); day = day.plusDays(1)) {
            Special s = named.get(day);
            DayKind kind = CalendarSource.weekend(day) ? DayKind.WEEKEND : DayKind.WORKING;
            String basis = null;
            if (s != null) {
                kind = s.kind();
                basis = s.basis();
            } else if (given.containsKey(day)) { // выходной отдали, праздника в этот день нет — работают
                kind = DayKind.WORKING_WEEKEND;
                basis = given.get(day).basis();
            }
            out.add(new CalendarDay(out.size() + 1, CalendarSource.COUNTRY, day, kind, basis));
        }
        return out;
    }
}
```

Схема, сборка выпуска, загрузка и сверка баз — замени:

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
import static example.velo.schema.ColType.MOMENT;
import static example.velo.schema.ColType.MONEY;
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
            Column.of("home_station_id", INT, "Станция приписки в день покупки", Bike::homeStation)
                    .ref("station"),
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
            Column.of("price", MONEY, "Цена с НДС, рубли", Ride::priceKop)));

    public static final Table<Home> HOME = new Table<>("home", "История приписок", List.of(
            Column.of("id", BIGINT, "Номер записи", Home::id),
            Column.of("bike_id", BIGINT, "Велосипед", Home::bikeId).ref("bike"),
            Column.of("station_id", INT, "За какой станцией числится", Home::station).ref("station"),
            Column.of("valid_from", DATE, "Первый день, входит", Home::from),
            Column.of("valid_to", DATE, "День конца, не входит; пусто — конца нет", Home::to)
                    .orNull()),
            List.of(
                    Rule.of("home_days", "CHECK (valid_to > valid_from)"),
                    // у одного велосипеда сроки не пересекаются
                    Rule.of("home_once", "EXCLUDE USING gist (bike_id WITH =,"
                            + " daterange(valid_from, valid_to) WITH &&)").with("btree_gist")));

    public static final Table<CalendarDay> CALENDAR = new Table<>("calendar",
            "Производственный календарь", List.of(
            Column.of("id", BIGINT, "Номер строки", CalendarDay::id),
            Column.of("country", TEXT, "Страна, ISO 3166-1, две буквы", CalendarDay::country),
            Column.of("day", DATE, "День", CalendarDay::day),
            Column.of("kind", TEXT, "Вид дня: " + dayKinds(", "), d -> d.kind().code()),
            Column.of("basis", TEXT, "Чем назначен; пусто — день обычный", CalendarDay::basis).orNull()),
            List.of(
                    Rule.of("calendar_once", "UNIQUE (country, day)"),
                    Rule.of("calendar_country", "CHECK (country ~ '^[A-Z]{2}$')"),
                    Rule.of("calendar_kind", "CHECK (kind IN ('" + dayKinds("', '") + "'))")));

    /** Виды дня через разделитель: из перечисления, а не руками. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. Новые — в конце: первые четыре
     * те же, что в {@code velo-data-v1}, до последней строки.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR);
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.HistoryCheck;
import example.velo.check.Invariants;
import example.velo.check.PublicNames;
import example.velo.gen.Calendar;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.CalendarDay;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.source.CalendarSource;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/**
 * Собрать выпуск: {@code java -cp target/classes example.velo.Main ПАПКА [small|medium|full] [freeze]}.
 * С {@code freeze} — ещё и записать ожидания в репозиторий: так фиксируют нарочное изменение набора.
 */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        boolean freeze = args.length == 3 && args[2].equals("freeze");
        if (args.length < 1 || args.length > 2 && !freeze) {
            System.err.println("запуск: … example.velo.Main ПАПКА [small|medium|full] [freeze]");
            System.exit(2);
        }
        // не сказали какой — берём маленький: он собирается за секунду
        Manifest m = build(Path.of(args[0]), args.length > 1 ? Profile.parse(args[1]) : Profile.SMALL);
        if (freeze) System.out.println("ожидания: " + Expected.write(m));
    }

    /** Весь путь: входы → данные → правила дела → файлы → манифест. Запускать из корня проекта. */
    public static Manifest build(Path out, Profile profile) throws IOException {
        Passport passport = Passport.read(Path.of(Passport.FILE));
        int inputs = InputFiles.check(Path.of(""), passport); // чужой вход — сборка не начнётся
        System.out.println(passport.get("version") + ": входов проверено " + inputs);

        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("заложено: " + invariants.report());
        HistoryCheck.orThrow(data.bikes(), data.homes());
        System.out.println("приписок " + data.homes().size() + ": без дыр и наложений");
        // календарь не случаен и от размера не зависит: он один и тот же, какой бы набор ни собирали
        List<CalendarDay> calendar = Calendar.generate(Period.VELO.from(), Period.VELO.to(),
                CalendarSource.days());

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
        System.out.println("ссылок проверено " + release.checkedRefs());
        // имена — последними: проверяем всё, что увидит скачавший
        Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
        System.out.println("внутренних имён нет");
        return manifest;
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-16s %7d строк, частей %d, содержимое %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

```sql
-- schema/load.psql
-- Собранный выпуск velo — в пустую базу Postgres:
--
--   createdb velo
--   psql -q -d velo -v out=out -v profile=small -f schema/load.psql
--
-- Запуск из корня проекта; out — папка выпуска. Сначала tools/check_release.py: он склеит части.
-- Нужен gzip. Всё идёт одной транзакцией: ошибка в любом месте — и база осталась пустой.
\set ON_ERROR_STOP 1
SET client_encoding = 'UTF8';
-- \copy не подставляет переменные psql, поэтому пути отдаём программе через окружение
\setenv OUT :out
\setenv EXPECTED expected/velo-data-v2-:profile.tsv

BEGIN;
\ir velo.sql

-- порядок — как в схеме: сначала те, на кого ссылаются
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy home FROM PROGRAM 'gzip -dc "$OUT/home.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy calendar FROM PROGRAM 'gzip -dc "$OUT/calendar.tsv.gz"' WITH (FORMAT text, HEADER true)

-- ожидания из репозитория — рядом, во временную таблицу
CREATE TEMP TABLE expected (name text, rows bigint, sha256_tsv text) ON COMMIT DROP;
\copy expected FROM PROGRAM 'cat "$EXPECTED"' WITH (FORMAT text, HEADER true)
CREATE TEMP TABLE total (
    name text, expected bigint NOT NULL, loaded bigint NOT NULL,
    CONSTRAINT all_rows_loaded CHECK (loaded = expected)
) ON COMMIT DROP;

-- Запрос 1. Всё ли загрузилось? Не сойдётся хоть одно число — CHECK остановит загрузку.
INSERT INTO total
SELECT e.name, e.rows, l.rows
FROM expected e LEFT JOIN (
    SELECT 'station' AS name, count(*) AS rows FROM station
    UNION ALL SELECT 'bike', count(*) FROM bike
    UNION ALL SELECT 'rider', count(*) FROM rider
    UNION ALL SELECT 'ride', count(*) FROM ride
    UNION ALL SELECT 'home', count(*) FROM home
    UNION ALL SELECT 'calendar', count(*) FROM calendar) l ON l.name = e.name
RETURNING *;
COMMIT;

-- Запрос 2. Похоже ли на прокат? Поездки, выручка, первый и последний день по времени города.
-- INTERVAL, а не '+03': у пояса-строки знак обратный, и вышло бы на шесть часов раньше.
SELECT count(*) AS rides, sum(price) AS revenue,
       (min(started_at) AT TIME ZONE INTERVAL '3 hours')::date AS first_day,
       (max(started_at) AT TIME ZONE INTERVAL '3 hours')::date AS last_day
FROM ride;
\echo 'База готова.'
```

```bash
#!/usr/bin/env bash
# tools/db_sums.sh
# Суммы таблиц в базе: сколько строк и sha256 содержимого по порядку номеров. Те же строки — та же сумма,
# в какой бы базе они ни лежали. Запуск: bash tools/db_sums.sh БАЗА
set -euo pipefail
export PGTZ=UTC PGCLIENTENCODING=UTF8          # иначе моменты и кириллица зависели бы от настроек машины
for t in station bike rider ride home calendar; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Тесты — новые:

```java
// src/test/java/example/velo/gen/CalendarTest.java
package example.velo.gen;

import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.source.CalendarSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CalendarTest {
    private static List<CalendarDay> days(LocalDate from, LocalDate to) {
        return Calendar.generate(from, to, CalendarSource.days());
    }

    private static DayKind kind(String day) {
        LocalDate d = LocalDate.parse(day);
        return days(d, d).getFirst().kind();
    }

    @Test
    void everyDayOnceAndInOrder() {
        List<CalendarDay> all = days(Period.VELO.from(), Period.VELO.to());

        assertThat(all).extracting(CalendarDay::day)
                .isEqualTo(Period.VELO.from().datesUntil(Period.VELO.to().plusDays(1)).toList());
        assertThat(all).extracting(CalendarDay::id).startsWith(1L, 2L, 3L);
    }

    /** Перенос двигает сразу два дня: суббота 1 ноября стала рабочей, а понедельник 3 ноября — выходным. */
    @Test
    void transferChangesBothDays() {
        assertThat(kind("2025-11-01")).isEqualTo(DayKind.WORKING_WEEKEND);
        assertThat(kind("2025-11-02")).isEqualTo(DayKind.WEEKEND);
        assertThat(kind("2025-11-03")).isEqualTo(DayKind.DAY_OFF);
        assertThat(kind("2025-11-04")).isEqualTo(DayKind.HOLIDAY);
        assertThat(kind("2025-11-05")).isEqualTo(DayKind.WORKING);
    }

    /** Выходной 3 января отдали девятому, но рабочим третье не стало: оно ещё и праздник. */
    @Test
    void holidayStaysHolidayWhenItsWeekendIsGivenAway() {
        assertThat(kind("2026-01-03")).isEqualTo(DayKind.HOLIDAY);
        assertThat(kind("2026-01-09")).isEqualTo(DayKind.DAY_OFF);
    }

    /** Где врёт простое правило «суббота, воскресенье и праздник» — то самое, по которому живёт Season. */
    @Test
    void simpleRuleIsWrongOnTwelveDays() {
        assertThat(days(Period.VELO.from(), Period.VELO.to()))
                .filteredOn(d -> d.kind().works() == simplyOff(d.day()))
                .extracting(d -> d.day().toString())
                .containsExactly("2025-11-01", "2025-11-03", "2025-12-31", "2026-01-09", "2026-03-09",
                        "2026-05-11", "2026-12-31", "2027-02-20", "2027-02-22", "2027-05-03", "2027-05-10",
                        "2027-06-14");
    }

    private static boolean simplyOff(LocalDate day) {
        return CalendarSource.weekend(day) || Season.isHoliday(day);
    }

    /** Число из чужого источника: столько рабочих дней в году насчитали и другие. Выдаст забытый перенос. */
    @ParameterizedTest
    @ValueSource(ints = {2026, 2027})
    void yearHasAsManyWorkingDaysAsPublished(int year) {
        assertThat(days(LocalDate.of(year, 1, 1), LocalDate.of(year, 12, 31)))
                .filteredOn(d -> d.kind().works()).hasSize(247);
    }

    @Test
    void unknownYearIsRefused() {
        LocalDate to = LocalDate.of(2028, 1, 31);

        assertThatThrownBy(() -> days(Period.VELO.from(), to))
                .hasMessage("календарь известен с 2025-10-01 по 2027-12-31, а нужен с 2025-10-01"
                        + " по 2028-01-31: нового года в нём нет, пока его не назначили");
    }
}
```

```java
// src/test/java/example/velo/source/CalendarSourceTest.java
package example.velo.source;

import example.velo.model.DayKind;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CalendarSourceTest {

    @Test
    void everySpecialDayHasItsBasis() {
        assertThat(CalendarSource.days()).hasSize(41).allSatisfy(s -> {
            assertThat(s.basis()).startsWith(s.kind() == DayKind.HOLIDAY ? "ТК РФ, ст. 112, ч. 1" : "")
                    .isNotBlank();
            assertThat(s.day()).isBetween(CalendarSource.FROM, CalendarSource.UNTIL);
        });
        assertThat(CalendarSource.days()).filteredOn(s -> s.day().equals(LocalDate.of(2025, 11, 3)))
                .singleElement().satisfies(s -> {
                    assertThat(s.movedFrom()).isEqualTo(LocalDate.of(2025, 11, 1));
                    assertThat(s.basis()).isEqualTo("постановление от 04.10.2024 № 1335");
                });
    }

    /** Опечатки в датах: часть из них выдаёт день недели. */
    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "2025-11-03 day_off 2025-11-10     | перенесли не выходной: 2025-11-10",
            "2025-11-02 day_off 2025-11-01     | 2025-11-02 — и так выходной",
            "2025-11-03 day_off \\N            | перенесли не выходной: null",
            "2025-11-04 holiday 2025-11-01     | праздник не переносят",
            "2025-11-01 working_weekend \\N    | в снимке — праздники и переносы, а не working_weekend"})
    void typoIsRefusedWithTheLine(String line, String why) {
        String text = CalendarSource.HEADER + "\n" + line.replace(' ', '\t') + "\tпостановление\n";

        assertThatThrownBy(() -> CalendarSource.parse("calendar.tsv", text))
                .hasMessage("calendar.tsv:2: " + why);
    }
}
```
