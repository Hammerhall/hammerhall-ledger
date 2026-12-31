# История изменений: почему `UPDATE` переписывает прошлое

> «Когда данные меняются» · статья 16 · читать минут 25
>
> **Для кого.** Строки в базе правят на месте, и отчёт за прошлый месяц
> сегодня отвечает другое. Чтобы повторить, нужны JDK 25, Maven, Python 3,
> `velo` после
> [статьи 15](https://hammerhall.io/ledger/data/15-spec-code-reconcile)
> и Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть).
>
> **Что будет.** Таблица, в которой прошлое остаётся на месте. Правило,
> по которому Postgres сам откажет второй записи на те же дни. И дыра
> в истории: её база не заметит, поэтому понадобится своя проверка.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем помнить, как было

Сколько велосипедов числилось за станцией «Технопарк» 15 октября 2025 года?
В тот день база отвечала: ни одного. Сегодня, через год с небольшим, тот же
запрос к той же базе говорит: пять.

Строк никто не терял, и ошибки в запросе нет. Но за этот год велосипеды
переводили со станции на станцию, и каждый перевод записывали так:

```sql
UPDATE bike SET home_station_id = 15 WHERE id = 59;
```

Пятнадцатая станция — это «Технопарк». Велосипед 59 перевели туда 1 ноября
того же года, и новая станция легла поверх старой. Где он числился раньше,
в базе больше не написано. Поэтому октябрьский отчёт берёт ноябрьскую
станцию и ничего об этом не говорит.

Если ты пришёл за одним ответом, вот он. Не меняй строку, а дописывай
рядом новую. У каждой пусть будет первый день и день конца: прежняя
кончается тогда же, когда начинается следующая. Вопрос «как было
15 октября» найдёт строку, которая действовала 15 октября. А следить, чтобы
две строки не спорили об одном дне, поручи самой базе.

Проверим это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. База проката из него уже собрана и загружена в Postgres
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).
Велопроката в `hammerhall-data` нет — это пример для статьи. Полные файлы —
в «Примере целиком» в конце. Там же строки `import`: в коротких кусках
их нет.

---

## Часть 1. Куда девается прошлое

### Набор, в котором велосипеды переводят

Станция, за которой велосипед числится, — его **приписка**. До сих пор
`velo` знал о каждом велосипеде одну: ту, что назначили в день покупки.
Теперь первого числа каждого месяца около четырёх велосипедов из ста
переписывают на другую станцию, и генератор помнит каждый перевод.

Возьми файлы из «Примера целиком» и положи их в `velo`.
В `dataset.properties` поставь `version=velo-data-v2`, о новой версии
расскажет часть 4. Потом собери набор и загрузи его в новую базу:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
rm -rf out && java -cp target/classes example.velo.Main out small freeze
python3 -I tools/check_release.py out
createdb velo_v2
psql -q -d velo_v2 -v out=out -v profile=small -f schema/load.psql
```

```
schema/velo.sql: таблиц 5
velo-data-v2: входов проверено 1
…
приписок 294: без дыр и наложений
…
home.tsv.gz          294 строк, частей 0, содержимое a5de2a83bd688fce…
…
ВЫПУСК В ПОРЯДКЕ
…
 home    |      294 |    294
(5 rows)
…
База готова.
```

Команды знакомы по первому циклу. `Ddl` переписал файл схемы, `freeze`
записал ожидания, то есть каким обязан быть набор новой версии. Скрипт
проверил папку `out`, а `load.psql` загрузил её в базу. Новая здесь пятая
таблица, `home`. Сумма содержимого
([статья 5](https://hammerhall.io/ledger/data/5-content-not-bytes)) у тебя
выйдет та же.

Открой рядом ещё одно окно терминала, а в нём базу: `psql velo_v2`. Команды
SQL вводи туда, под каждой — её вывод.

### Перепиши и спроси ещё раз

В таблице `bike` два нужных нам столбца. `since` — с какого дня велосипед
в прокате, а в `home_station_id` пока лежит станция, назначенная
при покупке. Поставим вместо неё нынешнюю. Ровно это и сделал бы год обычных
`UPDATE`. Правку обернём в транзакцию, и в конце `ROLLBACK` её отменит:

```sql
BEGIN;
SELECT count(*) FROM bike WHERE home_station_id = 15 AND since <= DATE '2025-10-15';

UPDATE bike SET home_station_id = home.station_id
FROM home
WHERE home.bike_id = bike.id AND home.valid_to IS NULL
  AND home.station_id <> bike.home_station_id;

SELECT count(*) FROM bike WHERE home_station_id = 15 AND since <= DATE '2025-10-15';
ROLLBACK;
```

```
BEGIN
 count
-------
     0
(1 row)

UPDATE 74
 count
-------
     5
(1 row)

ROLLBACK
```

Смотри на два счётчика. Запрос один и тот же, а ответов два: до правки 0,
после — 5. Нынешние станции взяты из таблицы `home`, до неё дойдём
в части 2.

⚠️ База не ошиблась и не предупредила. Для неё это 74 обычные правки.
Напечатанный год назад отчёт теперь спорит с базой, и доказать, что прав
он, нечем.

### Четыре способа обойтись со старым

Способы хранить то, что меняется, давно описаны, и у каждого есть номер.
Номера взяты у Ральфа Кимбалла, из работ о хранилищах данных:

| номер | что делают со старым значением | где это у нас |
|--:|---|---|
| 0 | хранят первое, новых не пишут | `bike.home_station_id`: станция в день покупки |
| 1 | пишут поверх | `UPDATE`, который мы отменили |
| 2 | оставляют, а новое дописывают строкой | таблица `home` |
| 3 | переносят в соседний столбец, «прежняя станция» | нигде |

Второй способ ищут по слову SCD2 (slowly changing dimension, второй тип).
Он и нужен, когда спрашивают о прошлом.

Остальные не ошибка. Нулевой честно отвечает, где велосипед начинал. Третий
помнит один шаг назад. А первый хорош, когда старое значение никогда
не было верным: опечатку в названии станции правят поверх, и хранить
её незачем.

🔑 Прошлое не переписывают — к нему дописывают.

---

## Часть 2. Запись со сроком

### Пять строк вместо одной

Посмотри, что `home` знает о велосипеде 12:

```sql
SELECT * FROM home WHERE bike_id = 12 ORDER BY id;
```

```
 id  | bike_id | station_id | valid_from |  valid_to
-----+---------+------------+------------+------------
  12 |      12 |          9 | 2025-10-01 | 2025-12-01
 207 |      12 |          8 | 2025-12-01 | 2026-04-01
 228 |      12 |         13 | 2026-04-01 | 2026-06-01
 241 |      12 |          5 | 2026-06-01 | 2026-07-01
 252 |      12 |         10 | 2026-07-01 |
(5 rows)
```

Купили его 1 октября 2025 года и приписали к станции 9. С тех пор перевели
четыре раза, и ни одна прежняя станция не пропала.

Каждая строка здесь — **версия**: станция и **срок**, с какого по какой день
она верна. `valid_from` — первый день, `valid_to` — день, когда срок
кончился. У последней строки конца нет, потому что следующий перевод ещё
не назначен. Велосипед один, а номеров в столбце `id` пять: номер
принадлежит версии.

В генераторе перевод занимает несколько строк, они в классе `Homes`:

```java
int i = open.get(b.id());
Home old = out.get(i);
out.set(i, old.closed(day));       // старая кончается в тот же день…
open.put(b.id(), out.size());
out.add(new Home(ids.next("home"), b.id(), other(stations, old.station(), r),
        day, null));               // …когда начинается новая
```

`open` — карта `Map`, она помнит, где в списке лежит последняя запись
велосипеда. Смотри на `day`: он стоит дважды, концом старой записи
и началом новой. Метод `closed` ставит записи конец. Это называется
**закрыть запись**, и больше в ней не меняется ничего.

### День конца не входит

1 июня 2026 года велосипед 12 перевели со станции 13 на станцию 5. Дата
`2026-06-01` попала в две строки. Где он числился в этот день?

На станции 5. Первый день в срок входит, а день конца — уже нет. Коротко это
пишут скобками: `[2026-04-01,2026-06-01)`. Квадратная значит «граница
входит», круглая — «не входит».

Напрашивается другая запись, привычная по отпускам: «по 31 мая
включительно». Но тогда на каждом стыке надо прибавлять день, и однажды
его забудут. С нашими сроками стык проверяют простым равенством.

⚠️ Договорись об этом один раз и для всех. Прочти мы день конца как входящий,
и 1 ноября 2026 года в прокате нашлось бы 193 велосипеда. А их 180:
тринадцать переведённых в этот день посчитались бы на обеих станциях.

### Тот же вопрос к истории

В Postgres для срока есть готовый тип, **диапазон** (range): обе границы
одним значением. Диапазон дат собирает функция `daterange`. Скобки у неё
по умолчанию такие же, как у нас, а пустую границу она понимает как «без
предела». Оператор `@>` проверяет, попал ли в диапазон день:

```sql
SELECT count(*) FROM home
WHERE station_id = 15 AND daterange(valid_from, valid_to) @> DATE '2025-10-15';
```

```
 count
-------
     0
(1 row)
```

Снова ни одного, как и отвечала база в октябре. Поставь в запрос 1 июля
2026 года — за «Технопарком» окажется 2 велосипеда, поставь 1 декабря —
6. Ответ зависит от дня, о котором спросили, а не от дня, когда спросили.

### Пусто — это не «сегодня»

⚠️ Пустой `valid_to` так и тянет прочесть как «действует сейчас». Проверим
на числах. «Сегодня» у набора — 1 декабря 2026 года: всё, что раньше, уже
случилось, всё, что позже, — планы. Записей без конца в нём 200,
а велосипедов в прокате 180. Ещё двадцать куплены и приписаны, но приедут
1 апреля 2027 года. Конец у их записей не назначен, а срок ещё не начался.

По этой же причине в `home` нет столбца «текущая». Кимбалл советует его
завести, и в `hammerhall-data` он встречается. Так устроена
[история комиссий криптобиржи](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/schema/schema-tables.sql#L207-L216):
сроки там тоже `[с, по)`, а рядом стоит `is_current`. Для выпуска это
верно и удобно, «сегодня» у него одно навсегда. В живой базе такая пометка
устаревает сама. Настанет 1 апреля, велосипеды приедут, а двадцать пометок
останутся прежними, пока их кто-нибудь не поправит.

### Пусто в файле

До сих пор пустых значений в `velo` не было вовсе, и схема всюду писала
`NOT NULL`. Теперь один столбец может остаться пустым. В описании схемы
([статья 3](https://hammerhall.io/ledger/data/3-one-schema)) об этом
говорит `orNull`:

```java
Column.of("valid_to", DATE, "День конца, не входит; пусто — конца нет", Home::to)
        .orNull()
```

В файле выпуска для пустого значения нужен свой знак. Команда `COPY`,
которой Postgres читает таблицы, ждёт `\N`. Вот последняя запись
велосипеда 12:

```bash
gzip -dc out/home.tsv.gz | sed -n '253p'
```

```
252	12	10	2026-07-01	\N
```

⚠️ Оставить между табуляциями пустоту нельзя. На дате загрузка встанет
с ошибкой `invalid input syntax for type date: ""`. С текстом хуже:
он загрузится молча, пустой строкой, и «неизвестно» превратится
в «известно, что пусто».

---

## Часть 3. Что держит база, а что нет

### Две записи на одни дни

5 декабря велосипед 12 переводят в «Технопарк». Новую запись вставили,
а старую закрыть забыли:

```sql
INSERT INTO home VALUES (295, 12, 15, DATE '2026-12-05', NULL);
```

```
ERROR:  conflicting key value violates exclusion constraint "home_once"
DETAIL:  Key (bike_id, daterange(valid_from, valid_to))=(12, [2026-12-05,)) conflicts with existing key (bike_id, daterange(valid_from, valid_to))=(12, [2026-07-01,)).
```

Postgres отказал и показал обе записи, новую и ту, с которой она столкнулась.
Правило `home_once` лежит в самой таблице, вот её конец из `velo.sql`:

```sql
    valid_from date NOT NULL,
    valid_to date,
    CONSTRAINT home_days CHECK (valid_to > valid_from),
    CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&)
);
```

`CHECK` смотрит на одну строку: конец обязан быть позже начала. Пустой конец
он пропускает, сравнивать там нечего.

**`EXCLUDE`** смотрит на пары строк. Прочти его так: не бывает двух строк,
у которых велосипед один и тот же (`=`), а сроки пересекаются (`&&`).
Привычный `UNIQUE` не помог бы. Он ловит равные значения, а здесь даты
разные, и всё равно обе записи претендуют на 6 декабря.

### Расширение `btree_gist`

Держится `EXCLUDE` на индексе вида GiST. Диапазоны такой индекс сравнивать
умеет, а обычные числа, вроде номера велосипеда, — нет. В новой, пустой
базе такую таблицу Postgres не создаст:

```
ERROR:  data type bigint has no default operator class for access method "gist"
```

Недостающее приносит **расширение** — дополнение к Postgres, которое
включают отдельно в каждой базе. Нам нужно `btree_gist`. Оно лежит
в `contrib`, наборе дополнений из поставки самого Postgres, и качать ничего
не придётся. Включает его первая команда в `velo.sql`:

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
```

Быть суперпользователем для этого не требуется, хватит права `CREATE`
на базу. В дамп
([статья 15](https://hammerhall.io/ledger/data/15-spec-code-reconcile))
расширение и оба правила попадают вместе с таблицей.

### Перевести как надо

Сначала закрой старую запись, потом открой новую:

```sql
BEGIN;
UPDATE home SET valid_to = DATE '2026-12-05' WHERE bike_id = 12 AND valid_to IS NULL;
INSERT INTO home VALUES (295, 12, 15, DATE '2026-12-05', NULL);
COMMIT;
SELECT * FROM home WHERE bike_id = 12 AND id >= 252 ORDER BY id;
```

```
BEGIN
UPDATE 1
INSERT 0 1
COMMIT
 id  | bike_id | station_id | valid_from |  valid_to
-----+---------+------------+------------+------------
 252 |      12 |         10 | 2026-07-01 | 2026-12-05
 295 |      12 |         15 | 2026-12-05 |
(2 rows)
```

`UPDATE` никуда не делся, но пишет он теперь в одно поле, и поле это было
пустым. Переставить команды местами нельзя. `EXCLUDE` проверяет каждую
сразу, не дожидаясь `COMMIT`, и на `INSERT` ответит той же ошибкой.

⚠️ Транзакция здесь обязательна. Оборвётся связь между двумя командами,
и без неё старая запись останется закрытой, а новой не будет. Велосипед
не числится нигде, и никто об этом не узнает. Почему не узнает, видно
из следующего опыта.

### Дыра

Представь опечатку: началом новой записи поставили 10 декабря вместо 5-го.

```sql
UPDATE home SET valid_from = DATE '2026-12-10' WHERE id = 295;
```

```
UPDATE 1
```

Прежняя запись кончилась 5 декабря, следующая началась 10-го. Пять дней
велосипеда нет ни на одной станции. А база ответила так же, как отвечает
на верную правку.

⚠️ `EXCLUDE` сравнивает строки между собой. Дыра — это место, где строки
нет, и сравнивать правилу нечего.

Верни 5 декабря той же командой. Такие ошибки в `velo` ищет сама сборка,
ещё до записи файлов. Класс `HistoryCheck` идёт по записям велосипеда
и требует, чтобы каждая начиналась в день, когда кончилась прежняя.
Проверим и его. В `Homes` закрой старую запись днём раньше:

```java
// фрагмент: Homes.java, «кончилась вчера, началась сегодня»
out.set(i, old.closed(day.minusDays(1)));
```

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalStateException: история приписок: ошибок 76, первая — велосипед 5: дыра с 2026-07-31 до 2026-08-01
```

Ошибка вышла у каждого велосипеда, который хоть раз переводили, их как раз
76. Выпуска с такой историей не будет. Верни строку и собери код ещё раз:
`mvn -q compile`.

В живой базе генератора нет. Сверять стыки там придётся отдельно,
по расписанию: сама база не напомнит. Вот кто за что отвечает:

| что случилось | кто заметит |
|---|---|
| конец раньше начала | база, `home_days` |
| две записи на один день | база, `home_once` |
| станции с таким номером нет | база, внешний ключ |
| дыра между записями | только `HistoryCheck` |
| велосипед увезли, а записать забыли | никто |

### Как это в `hammerhall-data`

Вместе с набором авиабилетов там лежит генератор демонстрационной базы
Postgres Pro (Postgres Professional, лицензия MIT). Срок в одной из её
таблиц хранят сразу диапазоном, в столбце `validity`, и
[держит его то же правило](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/air/gen/tables.sql#L366-L368):

```sql
-- фрагмент: hammerhall-data, air/gen/tables.sql
-- TODO: waiting for PG18
-- PRIMARY KEY (route_no, validity WITHOUT OVERLAPS)
EXCLUDE USING gist(route_no with =, validity with &&),
```

Авторы ждали PostgreSQL 18. В нём запрет наложений можно записать прямо
в первичном ключе, словами `WITHOUT OVERLAPS`. По документации такой ключ
ведёт себя как `EXCLUDE`, и `btree_gist` для обычных чисел нужен и там.
Мы на 18-й версии этого не запускали: `velo` должен работать и на 16-й.

---

## Часть 4. Набор вырос, старое на месте

### Новое встаёт в хвост

Раз появилась `home`, столбец со станцией в `bike` кажется лишним. Убрать
его нельзя. Первую версию набора уже скачали, на этом столбце стоят чужие
запросы и чужие проверки. Поэтому данные в нём прежние, уточнилось только
пояснение: «Станция приписки в день покупки».

Так и со всем набором. Новое пришло отдельной таблицей, последней в списке.
Случайные числа она берёт из своего потока
([статья 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)),
и остальные таблицы её не замечают. Держит это тест `OldTablesTest`:

```java
assertThat(v2).startsWith(v1); // те же таблицы, те же строки, те же суммы содержимого
```

`v1` и `v2` — файлы ожиданий двух версий
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).
В каждом по строке на таблицу: сколько в ней записей и какова сумма
содержимого. Новый файл обязан начинаться со старого, знак в знак.

В `hammerhall-data` набор криптобиржи расширили так же, новой таблицей.
В описании об этом
[сказано](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/README.md?plain=1#L12-L15):
«Прежние 27 таблиц — байт в байт те же».

Поправь описание набора, `release/SOURCE.md`: какие строки, сказано
в «Примере целиком». Потом запиши ожидания всех трёх размеров и запусти
тесты:

```bash
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

Сборка зелёная, в ней 175 тестов. База `velo_v2` больше не нужна: закрой
окно с `psql` и удали её командой `dropdb velo_v2`.

Прежние таблицы не изменились, а версия у набора другая, `velo-data-v2`.
У того, кто скачал первую, таблиц четыре, и под старым именем он ждёт
именно их.

### Одно поле прошлого всё-таки меняется

[Статья 6](https://hammerhall.io/ledger/data/6-stable-ids) обещала: продлили
набор — старые строки на месте. С историей это обещание надо уточнить.
Продли набор на месяц, и кого-то из велосипедов переведут. У его прежней
записи появится конец.

Номер у неё тот же, велосипед, станция и начало — тоже. Меняется только
`valid_to`, и только один раз: с пустого на дату. Это держит тест
`HomesTest`. Он сравнивает набор до 1 июня с набором до 1 июля, а любую
другую разницу считает ошибкой.

### Чем платим

* **Вопрос стал длиннее.** О дне приходится помнить в каждом запросе. Забудь
  о нём, и велосипед 12 попадёт в ответ пять раз.
* **Перевод — это две команды и транзакция.** Поручи их программе:
  человек однажды закроет запись и отвлечётся на телефон.
* **Правило занимает место.** Индекс под `home_once` весит 24 КБ, а сама
  таблица — 16. При каждой записи базе надо обновить и его.
* **Помнит таблица не всё.** Она знает, как было, но не знает, когда об этом
  узнали. Поправишь срок задним числом, и вчерашний отчёт снова
  не сойдётся с сегодняшним.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Отчёт за октябрь отвечает не то, что год назад, хотя ни одной строки
   не удалили. Что произошло?
2. Дата перевода стоит в двух записях сразу. Почему велосипед в этот день
   не числится дважды?
3. Записей без конца 200, а велосипедов в прокате 180. Откуда ещё двадцать?
4. Почему столбец «текущая» верен в готовом выпуске и врёт в живой базе?
5. Почему наложение ловит `EXCLUDE`, а `UNIQUE` пропустил бы?
6. В транзакции перевода команды поменяли местами: сначала `INSERT`, потом
   `UPDATE`. Что ответит Postgres?
7. Между двумя записями осталось пять дней. Почему база промолчала
   и кто в `velo` это найдёт?
8. Набор продлили на месяц. Какому полю старой записи можно измениться,
   а каким нельзя?

---

## Что дальше

Историю ведёт одна база, а отчёты часто считают в другой, в копии. Заливать
её заново каждую ночь долго, а сверять по числу строк ненадёжно.
[Статья 17 «Журнал изменений»](https://hammerhall.io/ledger/data/17-change-log):
как отдавать копии только то, что поменялось.

## Первоисточники

* [PostgreSQL: Range Types](https://www.postgresql.org/docs/current/rangetypes.html) —
  скобки, пустая граница и `EXCLUDE` на примере брони комнат;
* [PostgreSQL: btree_gist](https://www.postgresql.org/docs/current/btree-gist.html) —
  что добавляет расширение и кто вправе его включить;
* [PostgreSQL: CREATE TABLE](https://www.postgresql.org/docs/current/sql-createtable.html) —
  `CHECK`, `EXCLUDE` и `WITHOUT OVERLAPS`;
* [Kimball Group: Design Tip #152](https://www.kimballgroup.com/2013/02/design-tip-152-slowly-changing-dimension-types-0-4-5-6-7/) —
  все способы хранить меняющееся, с номерами;
* [hammerhall-data: tables.sql](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/air/gen/tables.sql#L366-L368) —
  то же правило в чужой схеме.

---

## Пример целиком

Это песочница `velo` после статьи 16. Нужны JDK 25, Maven, Python 3, `gzip`
и Postgres 16 или новее вместе с `contrib`. Команды прогнаны на Linux
с PostgreSQL 16.15 и 17.12, а те, что для базы, — ещё и на Windows,
в Docker, образ `postgres:17-alpine`. Как взять Postgres из Docker,
рассказано
в [статье 13](https://hammerhall.io/ledger/data/13-check-after-download).
Остальные файлы —
из [статей 1–15](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются.

Новых файлов семь, ещё девять замени целиком. Файлов `schema/velo.sql`
и `expected/velo-data-v2-*.tsv` здесь нет: первый пишет `Ddl`, остальные —
`freeze`. Четыре файла правят на месте.

В `dataset.properties` смени версию:

```
version=velo-data-v2
```

В `release/SOURCE.md` впиши таблицу в список файлов и в размеры, каждую
строку — последней:

```
| `home.tsv.gz` | за какой станцией велосипед числился и когда | генератор `velo` |
```

```
| `home` | 294 | 294 | 294 |
```

Там же поправь фразу под размерами и раздел «Лицензия»:

```
Станции, велосипеды и их приписки во всех размерах одни; клиентов и поездок в `small` — примерно сотая часть от `full`,
в `medium` — десятая.
```

```
Сгенерированное (`bike`, `rider`, `ride`, `home`) — CC0 1.0: бери куда угодно, в том числе в платную работу,
```

Тест `ReleaseTest` брал поездки как последнюю таблицу. Теперь последняя —
`home`, поэтому ищи по имени:

```java
// фрагмент: ReleaseTest.java, вместо строки с getLast()
// по имени, а не «последняя»: таблиц в наборе прибавляется
Manifest.TableFile rides = m.files().stream().filter(f -> f.table().equals("ride")).findFirst()
        .orElseThrow();
```

В `VeloContractTest` добавь `home` к таблицам, одинаковым во всех размерах:

```java
// фрагмент: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home")) {
```

Запись, её история и проверка — новые файлы:

```java
// src/main/java/example/velo/model/Home.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * Приписка велосипеда: за какой станцией он числится и с какого по какой день. Переписали велосипед на другую
 * станцию — прежняя запись остаётся, у неё лишь появляется конец, а рядом встаёт новая.
 *
 * @param id      номер записи, больше нуля: свой у каждой версии, а не у велосипеда
 * @param bikeId  велосипед
 * @param station станция, за которой он числится
 * @param from    первый день приписки, входит
 * @param to      день, когда приписка кончилась, не входит; {@code null} — конец не назначен
 */
public record Home(long id, long bikeId, int station, LocalDate from, LocalDate to) {
    public Home {
        if (id <= 0) throw new IllegalArgumentException("номер записи должен быть > 0: " + id);
        Objects.requireNonNull(from, "from");
        if (to != null && !to.isAfter(from)) {
            throw new IllegalArgumentException("приписка " + id + ": конец " + to
                    + " не позже начала " + from);
        }
    }

    /** Та же приписка, но с концом. Больше в старой записи не меняется ничего. */
    public Home closed(LocalDate day) {
        return new Home(id, bikeId, station, from, day);
    }
}
```

```java
// src/main/java/example/velo/gen/Homes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * История приписок. Первую запись велосипед получает в день покупки, а первого числа каждого месяца часть
 * велосипедов переписывают на другую станцию.
 */
public final class Homes {
    /** Какую долю велосипедов переписывают первого числа. */
    static final double MOVED = 0.04;

    private Homes() {
    }

    /** Приписки всех велосипедов: сначала покупки, потом переводы день за днём. */
    public static List<Home> generate(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes,
                                          Period period) {
        Streams.Stream stream = streams.stream("home"); // свой поток: прежние таблицы не сдвинутся
        List<Home> out = new ArrayList<>();
        Map<Long, Integer> open = new HashMap<>(); // велосипед → место его открытой записи в списке
        for (Bike b : bikes) {
            // номер — в порядке записи, а не по началу срока: о весенней партии 2027 года уже известно
            open.put(b.id(), out.size());
            out.add(new Home(ids.next("home"), b.id(), b.homeStation(), b.since(), null));
        }
        for (LocalDate day : period.pastDays()) {
            if (day.getDayOfMonth() != 1) continue;
            for (Bike b : bikes) {
                if (!b.since().isBefore(day)) continue; // ещё не привезли или привезли сегодня
                SplitMix64 r = stream.at(b.id(), day);
                if (!r.chance(MOVED)) continue;
                int i = open.get(b.id());
                Home old = out.get(i);
                out.set(i, old.closed(day)); // старая кончается в тот же день…
                open.put(b.id(), out.size());
                out.add(new Home(ids.next("home"), b.id(), other(stations, old.station(), r),
                        day, null));         // …когда начинается новая
            }
        }
        return out;
    }

    /** Любая станция, кроме нынешней; все прочие — с равным шансом. */
    private static int other(List<Station> stations, int now, SplitMix64 r) {
        int id = stations.get(r.between(0, stations.size() - 2)).id(); // последняя — в запасе
        return id == now ? stations.getLast().id() : id;
    }
}
```

```java
// src/main/java/example/velo/check/HistoryCheck.java
package example.velo.check;

import example.velo.model.Bike;
import example.velo.model.Home;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * История без дыр и наложений: с дня покупки у велосипеда на каждый день ровно одна приписка. Наложение
 * остановит и база, а дыру она не увидит: пустого места в таблице нет.
 */
public final class HistoryCheck {
    private HistoryCheck() {
    }

    /** Остановить сборку, если история хоть одного велосипеда не сплошная. */
    public static void orThrow(List<Bike> bikes, List<Home> homes) {
        Map<Long, List<Home>> byBike = new HashMap<>();
        for (Home h : homes) byBike.computeIfAbsent(h.bikeId(), id -> new ArrayList<>()).add(h);
        List<String> errors = new ArrayList<>();
        for (Bike b : bikes) {
            String error = look(b, byBike.getOrDefault(b.id(), List.of()));
            if (error != null) errors.add("велосипед " + b.id() + ": " + error);
        }
        if (!errors.isEmpty()) {
            throw new IllegalStateException("история приписок: ошибок " + errors.size()
                    + ", первая — " + errors.getFirst());
        }
    }

    /** Что не так с историей велосипеда, или {@code null} — всё в порядке. */
    private static String look(Bike b, List<Home> history) {
        if (history.isEmpty()) return "нет ни одной приписки";
        if (history.getFirst().station() != b.homeStation()) return "первая станция — не та, что при покупке";
        LocalDate next = b.since(); // с какого дня обязана начаться следующая запись
        for (Home h : history) {
            if (next == null) return "запись " + h.id() + " после открытой";
            if (h.from().isAfter(next)) return "дыра с " + next + " до " + h.from();
            if (h.from().isBefore(next)) return "с " + h.from() + " до " + next + " числится дважды";
            next = h.to();
        }
        return next == null ? null : "с " + next + " не числится нигде";
    }
}
```

```java
// src/main/java/example/velo/schema/Rule.java
package example.velo.schema;

/**
 * Правило таблицы, которое держит сама база: проверка строки ({@code CHECK}) или запрет на пару строк
 * ({@code EXCLUDE}).
 *
 * @param name      имя: его назовёт ошибка
 * @param sql       условие словами SQL
 * @param extension расширение Postgres, без которого правило не создать, или {@code null}
 */
public record Rule(String name, String sql, String extension) {

    /** Правило, которому хватает самого Postgres. */
    public static Rule of(String name, String sql) {
        return new Rule(name, sql, null);
    }

    /** То же правило, но ему нужно расширение. */
    public Rule with(String extension) {
        return new Rule(name, sql, extension);
    }
}
```

Описание схемы научилось пустым значениям и правилам:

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
 * @param optional можно ли оставить пустым: {@code null} в записи — «значения нет» и в файле, и в базе
 */
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value,
                        boolean optional) {
    /** Пустое значение в файле: так его ждёт {@code COPY} в текстовом формате. */
    static final String NULL = "\\N";

    /** Обычный столбец, без ссылки. */
    public static <T> Column<T> of(String name, ColType type, String about, Function<T, Object> value) {
        return new Column<>(name, type, null, about, value, false);
    }

    /** Тот же столбец, но со ссылкой на номер в таблице {@code table}. */
    public Column<T> ref(String table) {
        return new Column<>(name, type, table, about, value, optional);
    }

    /** Тот же столбец, но значения может не быть. */
    public Column<T> orNull() {
        return new Column<>(name, type, ref, about, value, true);
    }

    /** Значение столбца в этой записи — текстом для TSV. */
    String text(T row) {
        Object v = value.apply(row);
        if (v != null) return type.text(v);
        if (!optional) throw new IllegalArgumentException(name + ": значения нет, а столбец обязательный");
        return NULL;
    }

    /** Значение столбца-номера — числом: ключ или ссылка. */
    public long number(T row) {
        return ((Number) value.apply(row)).longValue(); // Integer и Long — оба Number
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
 *
 * @param rules правила, которые база держит сама, кроме ключей и ссылок
 */
public record Table<T>(String name, String about, List<Column<T>> columns, List<Rule> rules) {
    public Table {
        columns = List.copyOf(columns);
        rules = List.copyOf(rules);
    }

    /** Таблица без особых правил. */
    public Table(String name, String about, List<Column<T>> columns) {
        this(name, about, columns, List.of());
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
// src/main/java/example/velo/schema/Ddl.java
package example.velo.schema;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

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
        Set<String> extensions = new TreeSet<>();
        for (Table<?> t : tables) {
            for (Rule r : t.rules()) if (r.extension() != null) extensions.add(r.extension());
        }
        for (String e : extensions) {
            // схема названа прямо: иначе расширение легло бы туда, куда сейчас смотрит search_path
            sql.append("CREATE EXTENSION IF NOT EXISTS ").append(e).append(" WITH SCHEMA public;\n");
        }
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
            // первый столбец — ключ; пустым может быть только тот, о котором так и сказано
            String rule = lines.isEmpty() ? " PRIMARY KEY" : c.optional() ? "" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        for (Rule r : t.rules()) lines.add("    CONSTRAINT " + r.name() + " " + r.sql());
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n);\n"
                + String.join("", comments);
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.List;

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

    /**
     * Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. Новые — в конце: первые четыре
     * те же, что в {@code velo-data-v1}, до последней строки.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME);
    }
}
```

Набор, сборка и загрузка — с пятой таблицей:

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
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
                       Map<Planted.Kind, Set<Long>> planted, List<Home> homes) {

    /** Набор без истории — для проверок, которым она не нужна. */
    public VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides,
                    Map<Planted.Kind, Set<Long>> planted) {
        this(stations, bikes, riders, rides, planted, List.of());
    }

    /** Полный набор. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(streams, ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        List<Home> homes = Homes.generate(streams, ids, stations, bikes, period);
        return new VeloData(stations, bikes, riders, rides, planted.ids(), homes);
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.HistoryCheck;
import example.velo.check.Invariants;
import example.velo.check.PublicNames;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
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
    UNION ALL SELECT 'home', count(*) FROM home) l ON l.name = e.name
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

Новые тесты:

```java
// src/test/java/example/velo/gen/HomesTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class HomesTest {
    private static final VeloData NOW = VeloData.generate(42, Period.VELO, Profile.SMALL);

    private static List<Home> until(LocalDate now) {
        return VeloData.generate(42, Period.VELO.withNow(now), Profile.SMALL).homes();
    }

    /** Первая запись — покупка: станция и день те же, что в строке велосипеда. */
    @Test
    void firstRecordIsThePurchase() {
        for (Bike b : NOW.bikes()) {
            Home first = NOW.homes().stream().filter(h -> h.bikeId() == b.id()).findFirst().orElseThrow();
            assertThat(first.station()).isEqualTo(b.homeStation());
            assertThat(first.from()).isEqualTo(b.since());
        }
    }

    /** Переводят первого числа и только на другую станцию: запись без перемены ничего бы не сообщала. */
    @Test
    void movesHappenOnTheFirstDayOfAMonth() {
        List<Home> closed = NOW.homes().stream().filter(h -> h.to() != null).toList();

        assertThat(closed).hasSizeGreaterThan(50);
        for (Home old : closed) {
            assertThat(old.to().getDayOfMonth()).isEqualTo(1);
            assertThat(NOW.homes()).anyMatch(h -> h.bikeId() == old.bikeId() && h.from().equals(old.to())
                    && h.station() != old.station());
        }
    }

    /** Набор продлили: номера прежних записей на месте. Измениться может одно — у записи появится конец. */
    @Test
    void longerPeriodOnlyClosesOldRecords() {
        List<Home> before = until(LocalDate.of(2026, 6, 1));
        List<Home> after = until(LocalDate.of(2026, 7, 1));

        assertThat(after).hasSizeGreaterThan(before.size());
        int closed = 0;
        for (int i = 0; i < before.size(); i++) {
            if (after.get(i).equals(before.get(i))) continue;
            assertThat(before.get(i).to()).isNull();
            assertThat(after.get(i)).isEqualTo(before.get(i).closed(LocalDate.of(2026, 6, 1)));
            closed++;
        }
        assertThat(closed).isEqualTo(after.size() - before.size()); // каждый перевод закрыл ровно одну запись
    }

    /** Конца нет и у велосипедов, которые ещё едут на склад: «без конца» — это не «сегодня». */
    @Test
    void openDoesNotMeanCurrent() {
        List<Home> open = NOW.homes().stream().filter(h -> h.to() == null).toList();

        assertThat(open).hasSize(200);
        assertThat(open).filteredOn(h -> h.from().isAfter(Period.VELO.now())).hasSize(20);
    }
}
```

```java
// src/test/java/example/velo/check/HistoryCheckTest.java
package example.velo.check;

import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.BikeKind;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

class HistoryCheckTest {
    private static final LocalDate MAY = LocalDate.of(2026, 5, 1);
    private static final LocalDate JUNE = LocalDate.of(2026, 6, 1);
    private static final List<Bike> BIKE = List.of(new Bike(17, BikeKind.CLASSIC, 3, MAY));

    private static Home home(long id, int station, LocalDate from, LocalDate to) {
        return new Home(id, 17, station, from, to);
    }

    private static void refused(String why, Home... homes) {
        assertThatThrownBy(() -> HistoryCheck.orThrow(BIKE, List.of(homes)))
                .hasMessage("история приписок: ошибок 1, первая — велосипед 17: " + why);
    }

    @Test
    void generatedHistoryIsWhole() {
        VeloData data = VeloData.generate(42, Period.VELO, Profile.SMALL);

        HistoryCheck.orThrow(data.bikes(), data.homes()); // не сошлось — тест упадёт с причиной словами
    }

    /** Прежняя кончилась 1 июня, новая началась 1 июня: день один, но числится он за новой. */
    @Test
    void endOfOneIsTheStartOfTheNext() {
        List<Home> homes = List.of(home(1, 3, MAY, JUNE), home(2, 9, JUNE, null));

        HistoryCheck.orThrow(BIKE, homes);
    }

    @Test
    void gapIsFound() {
        refused("дыра с 2026-06-01 до 2026-06-02",
                home(1, 3, MAY, JUNE), home(2, 9, JUNE.plusDays(1), null));
    }

    @Test
    void overlapIsFound() {
        refused("с 2026-06-01 до 2026-06-02 числится дважды",
                home(1, 3, MAY, JUNE.plusDays(1)), home(2, 9, JUNE, null));
        refused("запись 2 после открытой", home(1, 3, MAY, null), home(2, 9, JUNE, null));
    }

    @Test
    void historyStartsWithThePurchaseAndIsNotCutOff() {
        refused("нет ни одной приписки");
        refused("первая станция — не та, что при покупке", home(1, 9, MAY, null));
        refused("дыра с 2026-05-01 до 2026-06-01", home(1, 3, JUNE, null));
        refused("с 2026-06-01 не числится нигде", home(1, 3, MAY, JUNE));
    }
}
```

```java
// src/test/java/example/velo/release/OldTablesTest.java
package example.velo.release;

import example.velo.gen.Profile;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

/** Вторая версия набора только добавляет: таблицы первой остались в ней до последней строки. */
class OldTablesTest {

    @ParameterizedTest
    @EnumSource(Profile.class)
    void firstVersionIsTheBeginningOfTheSecond(Profile profile) throws IOException {
        String v1 = Files.readString(Path.of("expected", "velo-data-v1-" + profile.code() + ".tsv"));
        String v2 = Files.readString(Path.of("expected", "velo-data-v2-" + profile.code() + ".tsv"));

        assertThat(v2).startsWith(v1); // те же таблицы, те же строки, те же суммы содержимого
    }
}
```

Тесты, в которых прибавилось по одному методу:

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

    /** Пустым может быть только столбец, о котором так сказано, а правило таблицы попадает в неё с именем. */
    @Test
    void optionalColumnAndRule() {
        Table<Integer> table = new Table<>("shift", "Смены", List.of(
                Column.of("id", ColType.INT, "Номер", n -> n),
                Column.<Integer>of("ends", ColType.DATE, "Конец", n -> null).orNull()),
                List.of(Rule.of("shift_ends", "CHECK (ends > DATE '2025-01-01')").with("btree_gist")));

        assertThat(Ddl.createTable(table)).startsWith("""
                CREATE TABLE shift (
                    id integer PRIMARY KEY,
                    ends date,
                    CONSTRAINT shift_ends CHECK (ends > DATE '2025-01-01')
                );
                """);
        assertThat(Ddl.script(List.of(table)))
                .contains("CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;");
    }

    @Test
    void referenceToUnknownTableIsRefused() {
        // поездки ссылаются на велосипеды, а их в списке нет
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: таблица bike не описана выше");
    }
}
```

```java
// src/test/java/example/velo/schema/TableTest.java
package example.velo.schema;

import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Station;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Locale;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TableTest {

    @Test
    void headerAndLineKeepTheSameOrder() {
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 2, 5, start, start.plusSeconds(600), 9900);

        assertThat(VeloSchema.RIDE.header()).isEqualTo(
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t99.00");
    }

    /** Значения нет — в файле {@code \N}, а не пустое место и не слово null. */
    @Test
    void missingValueHasItsOwnSign() {
        Home open = new Home(1, 17, 3, LocalDate.of(2026, 5, 1), null);

        assertThat(VeloSchema.HOME.line(open)).isEqualTo("1\t17\t3\t2026-05-01\t\\N");
        assertThatThrownBy(() -> Column.of("name", ColType.TEXT, "Имя", x -> null).text("что угодно"))
                .hasMessage("name: значения нет, а столбец обязательный");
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
