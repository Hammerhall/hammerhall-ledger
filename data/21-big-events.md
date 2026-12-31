# Таблица, которая не помещается в память: поток в Java и секции в Postgres

> «Когда данные меняются» · статья 21 · читать минут 25
>
> **Для кого.** Программа копит строки в списке и падает
> с `OutOfMemoryError`. Или таблица в базе растёт, а старое не убрать.
> Чтобы повторить, нужны JDK 25, Maven, Python 3, `velo` после
> [статьи 20](https://hammerhall.io/ledger/data/20-raw-json)
> и Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть).
>
> **Что будет.** Таблица, которую пишут потоком: 2,7 миллиона строк
> в 64 МБ памяти. Сто миллионов есть в `hammerhall-data`, здесь их
> не будет. Та же таблица в Postgres, разложенная по месяцам, и месяц,
> который уходит вместе со своим местом на диске. И выпуск `velo-data-v2`:
> им кончается цикл.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем не держать таблицу целиком

Поездка номер 2 длилась 37 минут. В таблице поездок это одна строка. Но раз
в минуту замок велосипеда сообщает, сколько уже проехали, и таких строк
от неё осталось 37. От всех поездок проката за четырнадцать месяцев их
2 741 539. Сборка набора сложила их в список, как складывала любую таблицу
до этого, и упала:

```
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
```

Упала она потому, что памяти ей дали нарочно мало, 64 МБ. С обычной памятью
такой список проходит. А сто миллионов строк заняли бы в нём около 7 ГБ,
и такие таблицы бывают. В наборе о кино из `hammerhall-data`
[130 398 726 отсчётов плеера](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/mov/README.md?plain=1#L147-L148),
это один файл на 1,54 ГБ. Мы столько не собираем: у тебя выйдет
2,7 миллиона строк и выпуск на 25 МБ. Недостающие строки заменит тесная
память.

Если ты пришёл за одним ответом, вот он. Не собирай такую таблицу целиком
нигде:

1. В программе отдавай строки по одной и сразу пиши их в файл.
2. В выпуске разрежь файл на части.
3. В базе разложи таблицу по месяцам, секциями. Старый месяц тогда убирают
   одной командой, и место на диске свободно сразу.

Пройдём это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. Велопроката в `hammerhall-data` нет — это пример для статьи.
Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Из программы — потоком

### Отсчёт раз в минуту

Такое сообщение замка назовём **отсчётом**. Для отсчётов в наборе новая
таблица `ping`, восьмая и последняя. Возьми файлы из «Примера целиком»,
положи их в `velo` и внеси правки, о которых там сказано. Файл схемы
и ожидания перепишет программа, команды знакомы
по [статье 16](https://hammerhall.io/ledger/data/16-history):

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

Сборка зелёная, в ней 211 тестов. В `out` остался полный набор. Загляни
в его последнюю таблицу, туда, где первая поездка сменяется второй:

```bash
cat out/ping.tsv.gz.??? | gzip -dc | sed -n '1,3p;22,24p'
```

```
id	ride_id	at	meters
1	1	2025-10-01T03:02:57Z	256
2	1	2025-10-01T03:03:57Z	488
21	1	2025-10-01T03:22:57Z	4623
22	2	2025-10-01T03:07:59Z	220
23	2	2025-10-01T03:08:59Z	428
```

В строке четыре поля: номер отсчёта, поездка, момент и сколько метров
проехали с её начала. Большой таблицу делает не ширина, а число строк:

| профиль | поездок | отсчётов |
|---|--:|--:|
| `small` | 1209 | 29 460 |
| `medium` | 11 875 | 290 840 |
| `full` | 111 632 | 2 741 539 |

### Список не поместился

Все прежние таблицы сборка держала списками. Сделаем так и с отсчётами.
Замени в `Main` строку про `PING`:

```java
// фрагмент: Main.java, отсчёты — списком, как остальные таблицы
var all = new java.util.ArrayList<example.velo.model.Ping>();
for (var ping : new Pings(new Streams(SEED), data.rides())) all.add(ping);
print(release.table(VeloSchema.PING, all));
```

Флаг `-Xmx64m` не даёт программе занять под объекты больше 64 МБ:

```bash
mvn -q compile
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
```

```
…
message.tsv.gz      6816 строк, частей 0, содержимое c3534d9d8966b3c4…
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
…
```

Семь таблиц записаны, восьмой нет. Нет и манифеста, а по нему узнают
собранный выпуск
([статья 12](https://hammerhall.io/ledger/data/12-release)).

Мы измерили, сколько весит строка в таком списке: около 70 байт. Из них 64
занимают два объекта, сам отсчёт и момент внутри него. Остальное — место
в списке. Дальше простая арифметика:

```
  2 741 539 строк × 70 байт ≈ 190 МБ
100 000 000 строк × 70 байт ≈   7 ГБ
```

Можно добавить памяти. С `-Xmx512m` этот список прошёл, мы проверили.
Но завтра строк станет больше, и флаг придётся поднимать опять. А нужна
из всего списка каждый раз одна строка: та, которую сейчас пишут.

### Строки по одной

**Поток строк** — таблица, которую отдают по одной строке: взял, записал,
забыл, попросил следующую. Слово «поток» в серии уже было, так мы звали ряд
случайных чисел
([статья 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)).
Здесь поток состоит из строк, и `Stream` из Java для него не нужен.

Цикл `for` в Java умеет идти не только по списку, а по всему, что называет
себя **`Iterable`**. От такого класса требуется один метод, `iterator()`.
Он начинает обход, а дальше обход отвечает на два вопроса: есть ли ещё
строка и какая она.

`Pings` — как раз `Iterable`. Вот как он отдаёт строку:

```java
public Ping next() {
    …
    minute++;
    meters += random.between(120, 320); // от 7 до 19 км/ч
    return new Ping(++id, ride.id(), ride.startedAt().plusSeconds(60L * minute), meters);
}
```

Отсчёта не существует, пока его не попросили. А после записи в файл он
никому не нужен, и память из-под него Java заберёт. Между двумя строками
`Pings` помнит только текущую поездку, минуту, метры и последний номер.

В `Release` хватило одной правки. Раньше метод `table` просил список, теперь
просит `Iterable`:

```java
public <T> Manifest.TableFile table(Table<T> table, Iterable<T> rows) throws IOException {
```

Верни в `Main` строку, как была, и повтори с той же памятью:

```bash
mvn -q compile
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
```

```
…
ping.tsv.gz      2741539 строк, частей 23, содержимое 069fe2a753bb72b6…
ссылок проверено 3195671
внутренних имён нет
```

Те же 64 МБ, и все строки на месте. Частей у тебя может выйти на одну больше
или меньше: сжатие зависит от сборки Java.

Кое-что программа в памяти всё-таки держит. Поездки остались списком:
их 111 632, и они помещаются. Ещё она помнит номера отсчётов, по ним
проверка ищет повторы. Но там на номер уходит один бит, и сто миллионов
номеров заняли 16,5 МБ. Это измерено в
[статье 8](https://hammerhall.io/ledger/data/8-references-at-scale).

### Второй проход

Метод `table` проходит по строкам дважды: сначала проверяет ссылки, потом
пишет файл. Со списком об этом можно было не думать. С потоком здесь
ловушка. Подсунь методу обход, который можно пройти только раз:

```java
// фрагмент: Main.java, один обход на оба прохода
var once = new Pings(new Streams(SEED), data.rides()).iterator();
print(release.table(VeloSchema.PING, () -> once));
```

Стрелка заменяет целый класс: у `Iterable` один метод, и она отвечает
за него. Только на каждую просьбу начать обход отдаёт один и тот же, уже
начатый:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
ping.tsv.gz            0 строк, частей 0, содержимое 1dfa0ce5387ab73e…
ссылок проверено 41900
внутренних имён нет
```

⚠️ В файле ноль строк, а сборка довольна. Первый проход прочёл отсчёты
до конца и проверил каждую ссылку. Второму ничего не осталось, и на диск
лёг один заголовок. Заметит это только сверка с ожиданиями
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)):

```bash
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv
```

```
…
НЕТ  ping.tsv.gz: содержимое не то, что ждёт репозиторий
…
ВЫПУСК НЕ ПРОШЁЛ ПРОВЕРКУ
```

Поэтому `table` просит `Iterable`, а не готовый обход: каждый `for` должен
начать сначала. И второй раз обязаны выйти те же строки, иначе запишем
не то, что проверили. У `Pings` они выходят те же, потому что случайные
числа он берёт по номеру поездки. Держит это тест `everyPassGivesTheSame`.

Верни строку в `Main` и собери: `mvn -q compile`.

### Частей вышло больше 999

До сих пор `velo` резал файлы по 16 КиБ, чтобы части появились
и на маленьком наборе. Полный набор с отсчётами по такому пределу
не собрался:

```
Exception in thread "main" java.lang.IllegalArgumentException: out/ping.tsv.gz: частей 1410 — больше 999
```

В имени части три цифры, дальше `.999` имён нет. Поэтому у полного набора
предел теперь другой:

```java
Release release = new Release(out, profile == Profile.FULL ? 1024 * 1024 : Parts.DEFAULT_LIMIT);
```

Заодно изменились и поездки. Раньше они лежали 135 частями, теперь тремя,
а сумма содержимого та же, `607f3196f051e2c5…`. Режут файл, а не таблицу,
и предел данных не касается.

### Как это в `hammerhall-data`

Там строки таблицы принимает класс `TableSink`, и у него
[два режима](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/TableSink.java#L18-L23):

* `SORT` — «строки копятся в памяти и сортируются». Он «для справочников
  и таблиц до нескольких миллионов строк»;
* `STREAM` — «приёмник пишет сразу и падает на первой строке не по порядку».
  Он «для больших таблиц».

Отсюда и цена. Чтобы отсортировать таблицу, надо увидеть её всю, а поток
видит одну строку. Значит, строки должны прийти уже по порядку.

В `velo` они идут поездка за поездкой. Посмотри ещё раз на начало файла:
отсчёт 22 сделан на пятнадцать минут раньше отсчёта 21. Первая поездка ещё
не кончилась, когда началась вторая. По номерам двух отсчётов уже
не скажешь, какой был раньше.

---

## Часть 2. В базе — по месяцам

### Одна таблица, четырнадцать секций

Собери полный набор, проверь и загрузи в базу `velo`. Такая могла остаться
от прошлых статей, и её не жалко. Держишь под этим именем своё — возьми
другое.

```bash
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv | tail -1
dropdb --if-exists velo
createdb velo
psql -q -d velo -v out=out -v profile=full -f schema/load.psql
```

```
…
ВЫПУСК В ПОРЯДКЕ
…
 ping     |  2741539 | 2741539
(8 rows)
…
База готова.
```

Спроси, где строки `ping` лежат на самом деле:

```bash
psql -d velo -c "SELECT tableoid::regclass AS place, count(*) FROM ping
    GROUP BY 1 ORDER BY 1 LIMIT 4"
```

```
    place     | count
--------------+--------
 ping_2025_10 | 162654
 ping_2025_11 |  39121
 ping_2025_12 |  21186
 ping_2026_01 |  22588
(4 rows)
```

`tableoid` — скрытый столбец, он есть у каждой строки и говорит, из какой
она таблицы. В самой `ping` нет ни одной.

**Секция** (partition) — обычная таблица, в которой лежит часть большой.
Так держат бумажные квитанции: коробка на месяц, и старый месяц выносят
коробкой, а не по листку. Большая таблица при этом остаётся вывеской:
принимает запросы и вставки, а строки раскладывает по секциям. Ставить
ничего не нужно, секции встроены в Postgres. Файл `load.psql` о них
не знает и грузит `ping`, как любую другую таблицу.

В `velo.sql` это выглядит так, длинную строку мы перенесли:

```sql
CREATE TABLE ping (
    …
    CONSTRAINT ping_pkey PRIMARY KEY (id, at)
) PARTITION BY RANGE (at);
CREATE TABLE ping_2025_10 PARTITION OF ping
    FOR VALUES FROM ('2025-10-01T00:00+03:00') TO ('2025-11-01T00:00+03:00');
```

Границы читай, как срок в статье 16: начало входит, конец — нет. Полночь
здесь по времени города, `+03:00`. По UTC месяц сменялся бы в три часа ночи.

Четырнадцать таких команд пишет `Ddl`. В описании схемы у таблицы появилась
пометка `monthly("at")`, и по ней программа заводит секцию на каждый
прошедший месяц набора.

### Когда таблицу пора делить

Сколько всё это весит? Спрячь запрос в переменную, он понадобится ещё раз:

```bash
SIZE="SELECT count(*) AS parts, pg_size_pretty(sum(pg_total_relation_size(inhrelid))) AS total
    FROM pg_inherits WHERE inhparent = 'ping'::regclass"
psql -d velo -c "$SIZE"
```

```
 parts | total
-------+--------
    14 | 244 MB
(1 row)
```

`pg_inherits` — служебный список: какая таблица чья секция. Размер посчитан
вместе с ключами.

Документация даёт грубую мерку: секции окупаются, когда таблица больше
памяти сервера. Нашей до этого далеко, и мы разделили её ради примера.
Сто миллионов таких строк заняли бы около 9 ГБ, и на многих серверах
разговор был бы уже другой. Но это расчёт: столько мы в Postgres
не загружали. В `hammerhall-data` секций нет, этот приём взят
из документации.

### Первое декабря

«Сегодня» у набора — 1 декабря 2026 года. Приходит первый отсчёт нового дня:

```bash
psql -d velo -c "INSERT INTO ping VALUES (2741540, 1, '2026-12-01 09:00+03', 200)"
```

```
ERROR:  no partition of relation "ping" found for row
DETAIL:  Partition key of the failing row contains (at) = (2026-12-01 06:00:00+00).
```

Время в ответе может стоять в другом поясе, как настроен твой сервер.
Главное в первой строке: последняя секция кончилась в полночь, а новой
никто не завёл. В живой базе отказ придёт на каждый отсчёт, начиная
с первой минуты месяца.

Заведи секцию и повтори:

```bash
psql -d velo -c "CREATE TABLE ping_2026_12 PARTITION OF ping
    FOR VALUES FROM ('2026-12-01T00:00+03:00') TO ('2027-01-01T00:00+03:00')"
psql -d velo -c "INSERT INTO ping VALUES (2741540, 1, '2026-12-01 09:00+03', 200)"
```

```
CREATE TABLE
INSERT 0 1
```

⚠️ Секцию заводят заранее, по календарю, а не по ошибке. Сам Postgres этого
не сделает. Нужна задача по расписанию, и лучше на несколько месяцев
вперёд: первое января — плохой день, чтобы об этом вспоминать.

### Ключ больше не следит за номером

У остальных таблиц набора ключ — номер. Попробуй так же и здесь:

```bash
psql -d velo -c "CREATE TABLE p (id bigint PRIMARY KEY, at timestamptz NOT NULL)
    PARTITION BY RANGE (at)"
```

```
ERROR:  unique constraint on partitioned table must include all partitioning columns
DETAIL:  PRIMARY KEY constraint on table "p" lacks column "at" which is part of the partition key.
```

Повторы Postgres ищет внутри секции: у каждой свой индекс, а общего нет.
Поэтому в ключ обязан войти и столбец, по которому таблицу разделили.
Отсюда `PRIMARY KEY (id, at)`. Вот чего это стоит:

```bash
psql -d velo -c "INSERT INTO ping VALUES (1, 1, '2026-12-02 09:00+03', 200)"
psql -d velo -Atc "SELECT count(*) FROM ping WHERE id = 1"
```

```
INSERT 0 1
2
```

⚠️ Отсчётов с номером 1 стало два, и база довольна: время у них разное.
В `velo` за номерами следит `RefCheck`, ещё до записи файла. Разных номеров
должно быть столько же, сколько строк. В живой базе такой проверки нет,
и отвечает за номера тот, кто их выдаёт.

Обе декабрьские строки выдуманы. Убери их вместе с секцией:

```bash
psql -d velo -c "DROP TABLE ping_2026_12"
```

---

## Часть 3. Убрать месяц

### После DELETE место занято

Старые отсчёты редко кому нужны, а место занимают. Сначала посмотри, как
их убирают из обычной таблицы. Сложи в такую три летних месяца, день
за днём, и удали июль:

```bash
psql -d velo -c "CREATE TABLE summer AS SELECT * FROM ping
    WHERE at >= '2026-06-01T00:00+03:00' AND at < '2026-09-01T00:00+03:00' ORDER BY at"
SUMMER="SELECT count(*), pg_size_pretty(pg_total_relation_size('summer')) AS size FROM summer"
psql -d velo -c "$SUMMER"
psql -d velo -c "DELETE FROM summer
    WHERE at >= '2026-07-01T00:00+03:00' AND at < '2026-08-01T00:00+03:00'"
psql -d velo -c "VACUUM summer"
psql -d velo -c "$SUMMER"
```

```
SELECT 1282451
  count  | size
---------+-------
 1282451 | 74 MB
(1 row)

DELETE 439020
VACUUM
 count  | size
--------+-------
 843431 | 74 MB
(1 row)
```

Трети строк нет, а таблица весит столько же. `DELETE` не стирает строки,
а помечает удалёнными. Подметает за ним **`VACUUM`**, и Postgres время
от времени запускает его сам. Но подметённое место остаётся за таблицей,
для новых строк. Диску возвращается только пустой хвост файла, а июль лежал
в середине.

Место при этом не пропало. Мы дописали в `summer` весь октябрь, 186 464
строки, и таблица не выросла: октябрь лёг на место июля. Но если место
нужно другим, `DELETE` не помог.

### Секцию снимают целиком

В `ping` тот же июль — отдельная таблица. Её просто удаляют:

```bash
psql -d velo -c "DROP TABLE summer"
psql -d velo -c "DROP TABLE ping_2026_07"
psql -d velo -c "$SIZE"
```

```
DROP TABLE
DROP TABLE
 parts | total
-------+--------
    13 | 206 MB
(1 row)
```

Было 244 МБ, стало 206. Те же 439 020 строк ушли вместе со своим файлом,
и подметать за ними нечего.

🔴 `DROP TABLE` не переспрашивает. Сомневаешься, нужен ли месяц, — вынь его
из большой таблицы, но не удаляй:

```bash
psql -d velo -c "ALTER TABLE ping DETACH PARTITION ping_2026_08"
psql -d velo -Atc "SELECT count(*) FROM ping_2026_08" -c "SELECT count(*) FROM ping"
```

```
ALTER TABLE
425471
1877048
```

Август цел, 425 471 строка, но живёт теперь сам по себе. Его можно выгрузить
в архив, а потом удалить. Можно и вернуть на место: `ATTACH PARTITION`
с теми же границами.

⚠️ Спроси теперь у `ping` отсчёты за всё лето. Ответит один июнь, 417 960
строк, и о двух пропавших месяцах база не скажет ни слова. Убрал месяц —
напиши об этом там, где читают отчёт.

### Чем платим

* **Секции — это работа по расписанию.** Одну завести, другую убрать, каждый
  месяц.
* **Делить можно по одному признаку.** Мы выбрали время, и удобно тому, кто
  спрашивает и удаляет по времени. За отсчётами одной поездки базе придётся
  заглянуть в каждую секцию.
* **На отсчёт не сослаться одним номером.** Внешнему ключу из другой таблицы
  нужны и номер, и время.
* **Отсчёты тяжелее всего остального набора.** Без них полный выпуск весил
  2,4 МБ, с ними — 25.

🔑 Большую таблицу нигде не держат целиком. В программе она идёт потоком,
в выпуске лежит частями, а в базе — секциями.

---

## Часть 4. Выпуск `velo-data-v2`

### Что нового

Таблица последняя, и вторую версию набора можно отдавать. Тот, кто скачал
первую, спросит одно: сломаются ли мои запросы? Ответ стоит в `SOURCE.md`
отдельным разделом:

```
## Что нового в velo-data-v2

Таблицы первой версии остались прежними до последней строки: те же имена, столбцы и суммы содержимого. К ним
добавились `home`, `calendar`, `message` и `ping`. Запросы, написанные для первой версии, ответят так же.
```

Прежние таблицы держит `OldTablesTest` из статьи 16, а раз они те же,
то и запросы ответят так же. За список новых отвечает тест договора
([статья 15](https://hammerhall.io/ledger/data/15-spec-code-reconcile)),
в нём прибавился метод. Вычеркни из раздела `ping` и запусти
`mvn test -Dtest=VeloContractTest`:

```
[ERROR]   VeloContractTest.descriptionNamesWhatIsNew:89 [ping]
```

Краснеет он и в другую сторону: назови новой таблицу, которая была всегда.
Верни `ping` на место.

### Последняя цепочка

Соберём из всего цикла одну базу, с трамваями по соседству
([статья 18](https://hammerhall.io/ledger/data/18-one-database)), и снимем
с неё дамп. Возьмём средний размер, с ним быстрее:

```bash
rm -rf out && java -cp target/classes example.velo.Main out medium
python3 -I tools/check_release.py out expected/velo-data-v2-medium.tsv | tail -1
dropdb --if-exists olkhovsk
createdb olkhovsk
psql -q -d olkhovsk -v out=out -v profile=medium -f schema/base.psql
pg_dump -Fc -d olkhovsk -f target/olkhovsk.dump
createdb olkhovsk_copy
pg_restore --no-owner --exit-on-error -d olkhovsk_copy target/olkhovsk.dump
```

```
…
ВЫПУСК В ПОРЯДКЕ
…
База готова.
Общая база готова.
```

Доехало ли всё, скажут суммы содержимого
([статья 17](https://hammerhall.io/ledger/data/17-change-log)):

```bash
export PGOPTIONS='-c search_path=velo'
diff <(bash tools/db_sums.sh olkhovsk) <(bash tools/db_sums.sh olkhovsk_copy) && echo 'копия — та же'
bash tools/db_sums.sh olkhovsk_copy
unset PGOPTIONS
```

```
копия — та же
station       16  5e4cedcea1358205…
bike         200  62540e75e11b8dad…
rider        688  92434a96e531a39e…
ride       11875  323061964908b8ab…
home         294  a48088c812f5dc98…
calendar     638  5bb552732e5f594f…
message     6816  4e22e2995f0f68ec…
ping      290840  70d6f9985749da75…
```

Сошлись все восемь таблиц. Дамп привёз и четырнадцать секций, и связь
с трамваями.

### Отдать полный набор

Выкладывают `full`, и собрать его нужно заново, в чистую папку:

```bash
rm -rf out-full && java -Xmx64m -cp target/classes example.velo.Main out-full full
```

⚠️ Папка `out`, которую проверил `check_release.py`, для этого не годится.
Скрипт склеил части, и рядом с ними теперь лежат целые файлы. Скачавший
получил бы каждую большую таблицу дважды.

Дальше — команды из [статьи 12](https://hammerhall.io/ledger/data/12-release),
только имя другое, `velo-data-v2`: тег, черновик выпуска, взгляд на список
файлов, публикация. Первую версию не трогай, на ней уже стоят чужие отчёты.

Базы больше не нужны, их удалит
`dropdb velo && dropdb olkhovsk && dropdb olkhovsk_copy`.

### Что получилось

Первый цикл кончился загруженной базой. Этот начался на следующий день,
когда в ней что-то поменялось. Вот на какие вопросы у неё теперь есть ответ:

| вопрос | чем отвечает `velo` | статья |
|---|---|--:|
| как было год назад | `home`: старое не стирают, а закрывают | 16 |
| как копии догнать базу | журнал сервера и закладка в нём | 17 |
| как жить рядом с чужим набором | своя схема, связи отдельным файлом | 18 |
| рабочий ли это день | `calendar`: дни назначены, а не вычислены | 19 |
| что нам прислали, а мы не заметили | `message`: сообщение целиком | 20 |
| куда девать миллионы строк | `ping`: поток, части, секции | 21 |

В первой версии было четыре таблицы, во второй их восемь. И ни в одной
старой не изменилось ни строки.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Список отсчётов не прошёл в 64 МБ, а в 512 прошёл. Почему прибавить
   памяти — не ответ для ста миллионов строк?
2. Что программа всё-таки держит в памяти, когда пишет отсчёты потоком?
3. Метод `table` получил обход, который можно пройти один раз. Почему
   ссылки сошлись, а файл пуст?
4. Отсчёт 22 сделан раньше отсчёта 21. Почему сборка не отсортировала их
   по времени?
5. Ночью первого января база перестала принимать отсчёты. Чего в ней нет
   и когда это надо было завести?
6. В `ping` две строки с номером 1. Почему ключ их пропустил?
7. Из таблицы удалили треть строк, прошёл `VACUUM`, а файл прежнего
   размера. Кому достанется место?
8. Почему папку, которую проверил `check_release.py`, нельзя выложить как
   есть?

---

## Что дальше

Цикл закончен. В `velo-data-v2` есть история, календарь, сырые сообщения
и таблица на миллионы строк. Как их спрашивать — отдельная тема, и набор
для неё у тебя уже есть.

## Первоисточники

* [PostgreSQL: Table Partitioning](https://www.postgresql.org/docs/current/ddl-partitioning.html) —
  когда делить таблицу, какой у неё ключ и что такое секция `DEFAULT`:
  о ней мы не говорили;
* [PostgreSQL: Routine Vacuuming](https://www.postgresql.org/docs/current/routine-vacuuming.html) —
  куда девается место после `DELETE` и как его всё-таки вернуть;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html) —
  `ATTACH` и `DETACH`: что при этом заблокировано;
* [Java 25: Iterable](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Iterable.html) —
  что обязан уметь класс, чтобы встать в `for`;
* [hammerhall-data: TableSink](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/TableSink.java#L14-L27) —
  приёмник строк, у которого оба режима рядом.

---

## Пример целиком

Это песочница `velo` после статьи 21. Нужны JDK 25, Maven, Python 3, `gzip`
и Postgres 16 или новее вместе с `contrib`. Команды прогнаны на Linux
с PostgreSQL 16.15 и 17.12, а те, что для базы, — ещё и на Windows,
в Docker, образ `postgres:17-alpine`. Остальные файлы —
из [статей 1–20](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются.

Новых файлов три, ещё восемь замени целиком. Файлов `schema/velo.sql`
и `expected/velo-data-v2-*.tsv` здесь нет: первый пишет `Ddl`, остальные —
`freeze`. Два файла правят на месте.

В `release/SOURCE.md` впиши таблицу в список файлов и в размеры, каждую
строку — последней:

```
| `ping.tsv.gz` | отсчёты велосипедов в пути, раз в минуту | генератор `velo` |
```

```
| `ping` | 29460 | 290840 | 2741539 |
```

Сразу после списка файлов добавь раздел:

```
## Что нового в velo-data-v2

Таблицы первой версии остались прежними до последней строки: те же имена, столбцы и суммы содержимого. К ним
добавились `home`, `calendar`, `message` и `ping`. Запросы, написанные для первой версии, ответят так же.
```

Там же поправь первую строку под размерами и первую строку раздела
«Лицензия»:

```
Станции с их сообщениями, велосипеды, приписки и календарь во всех размерах одни; клиентов, поездок и отсчётов в `small` — примерно сотая часть от `full`,
```

```
Сгенерированное (`bike`, `rider`, `ride`, `home`, `calendar`, `message`, `ping`) — CC0 1.0: бери куда угодно, в том числе в платную работу,
```

В `VeloContractTest` добавь проверку, перед методом
`fullIsWhatTheRepositoryExpects` и его комментарием:

```java
// фрагмент: VeloContractTest.java, новый метод
    /** «Что нового» называет ровно те таблицы, которых не было в первой версии. */
    @Test
    void descriptionNamesWhatIsNew() throws IOException {
        String old = Files.readString(Path.of("expected", "velo-data-v1-small.tsv"));
        String news = source.split("## Что нового в " + passport.get("version") + "\n")[1].split("\n## ")[0];

        for (Table<?> t : VeloSchema.tables()) {
            boolean isNew = !old.contains("\n" + t.name() + "\t");
            assertThat(news.contains("`" + t.name() + "`")).as(t.name()).isEqualTo(isNew);
        }
    }

```

Отсчёт и поток отсчётов — новые файлы:

```java
// src/main/java/example/velo/model/Ping.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * Отсчёт: раз в минуту велосипед в пути сообщает, сколько уже проехал.
 *
 * @param id     номер, больше нуля
 * @param rideId поездка
 * @param at     момент отсчёта (UTC)
 * @param meters метров от начала поездки
 */
public record Ping(long id, long rideId, Instant at, int meters) {
    public Ping {
        if (id <= 0) throw new IllegalArgumentException("номер отсчёта должен быть > 0: " + id);
        Objects.requireNonNull(at, "at");
    }
}
```

```java
// src/main/java/example/velo/gen/Pings.java
package example.velo.gen;

import example.velo.model.Ping;
import example.velo.model.Ride;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.Duration;
import java.util.Iterator;
import java.util.List;
import java.util.NoSuchElementException;

/**
 * Отсчёты всех поездок — поток, а не список. В памяти есть только текущая поездка; прочитанный отсчёт никто
 * не хранит. Пройти можно сколько угодно раз, и всегда выйдет одно и то же: случайность — по номеру поездки.
 */
public final class Pings implements Iterable<Ping> {
    private final Streams.Stream stream;
    private final List<Ride> rides;

    public Pings(Streams streams, List<Ride> rides) {
        this.stream = streams.stream("ping");
        this.rides = rides;
    }

    @Override
    public Iterator<Ping> iterator() {
        return new Iterator<>() {
            private final Iterator<Ride> next = rides.iterator();
            private Ride ride;
            private SplitMix64 random;
            private int minutes; // сколько отсчётов у поездки
            private int minute;  // сколько из них уже отдали
            private int meters;
            private long id;

            @Override
            public boolean hasNext() {
                while (minute == minutes) { // поездка кончилась — берём следующую
                    if (!next.hasNext()) return false;
                    ride = next.next();
                    random = stream.at(ride.id());
                    // abs: у поездки с ошибкой конец записан раньше начала, а ехать она ехала
                    minutes = (int) Duration.between(ride.startedAt(), ride.endedAt()).abs().toMinutes();
                    minute = 0;
                    meters = 0;
                }
                return true;
            }

            @Override
            public Ping next() {
                if (!hasNext()) throw new NoSuchElementException();
                minute++;
                meters += random.between(120, 320); // от 7 до 19 км/ч
                return new Ping(++id, ride.id(), ride.startedAt().plusSeconds(60L * minute), meters);
            }
        };
    }
}
```

Описание схемы научилось делить таблицу по месяцам:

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
 * @param month столбец с моментом, по которому таблица разложена в базе по месяцам, или {@code null}
 */
public record Table<T>(String name, String about, List<Column<T>> columns, List<Rule> rules, String month) {
    public Table {
        columns = List.copyOf(columns);
        rules = List.copyOf(rules);
    }

    /** Таблица без особых правил. */
    public Table(String name, String about, List<Column<T>> columns) {
        this(name, about, columns, List.of());
    }

    /** Таблица с правилами, но одним куском. */
    public Table(String name, String about, List<Column<T>> columns, List<Rule> rules) {
        this(name, about, columns, rules, null);
    }

    /** Та же таблица, но в базе — по секции на месяц. */
    public Table<T> monthly(String column) {
        return new Table<>(name, about, columns, rules, column);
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

import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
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
            boolean key = lines.isEmpty() && t.month() == null; // у секций ключ — отдельной строкой, ниже
            String rule = key ? " PRIMARY KEY" : c.optional() ? "" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        String end = ";\n";
        if (t.month() != null) {
            // уникальность Postgres проверяет внутри секции, поэтому столбец времени обязан войти в ключ
            lines.add("    CONSTRAINT %s_pkey PRIMARY KEY (%s, %s)".formatted(
                    t.name(), t.columns().getFirst().name(), t.month()));
            end = " PARTITION BY RANGE (" + t.month() + ");\n" + months(t.name());
        }
        for (Rule r : t.rules()) lines.add("    CONSTRAINT " + r.name() + " " + r.sql());
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n)" + end
                + String.join("", comments);
    }

    /** По секции на каждый прошедший месяц набора; месяц — по времени города. */
    private static String months(String table) {
        StringBuilder sql = new StringBuilder();
        for (LocalDate m = Period.VELO.from(); m.isBefore(Period.VELO.now()); m = m.plusMonths(1)) {
            String name = table + "_" + m.toString().substring(0, 7).replace('-', '_'); // ping_2025_10
            sql.append("CREATE TABLE %s PARTITION OF %s FOR VALUES FROM ('%s') TO ('%s');\n".formatted(
                    name, table, midnight(m), midnight(m.plusMonths(1))));
        }
        return sql.toString();
    }

    private static String midnight(LocalDate day) {
        return day.atStartOfDay().atOffset(Period.ZONE).toString(); // 2025-10-01T00:00+03:00
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
import example.velo.model.Message;
import example.velo.model.Ping;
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
import static example.velo.schema.ColType.JSON;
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

    public static final Table<Message> MESSAGE = new Table<>("message", "Сообщения станций", List.of(
            Column.of("id", BIGINT, "Номер сообщения", Message::id),
            Column.of("station_id", INT, "Станция", Message::station).ref("station"),
            Column.of("received_at", MOMENT, "Когда дошло, UTC", Message::receivedAt),
            Column.of("faulty", INT, "Сколько замков не работает", Message::faulty),
            Column.of("body", JSON, "Сообщение целиком, как пришло", Message::body)),
            List.of(Rule.of("message_object", "CHECK (jsonb_typeof(body) = 'object')")));

    public static final Table<Ping> PING = new Table<>("ping", "Отсчёты: раз в минуту поездки", List.of(
            Column.of("id", BIGINT, "Номер отсчёта", Ping::id),
            Column.of("ride_id", BIGINT, "Поездка", Ping::rideId).ref("ride"),
            Column.of("at", MOMENT, "Момент, UTC", Ping::at),
            Column.of("meters", INT, "Метров от начала поездки", Ping::meters))).monthly("at");

    /** Виды дня через разделитель: из перечисления, а не руками. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. Новые — в конце: первые четыре
     * те же, что в {@code velo-data-v1}, до последней строки.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR, MESSAGE, PING);
    }
}
```

Выпуск принимает поток, а сборка, загрузка и сверка — восьмую таблицу:

```java
// src/main/java/example/velo/release/Release.java
package example.velo.release;

import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.io.TsvGzWriter;
import example.velo.passport.Passport;
import example.velo.schema.Table;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

/** Папка выпуска: таблицы (большие — частями), {@code manifest.json}, лицензия и рассказ об источниках. */
public final class Release {
    /** Тексты выпуска; лежат в репозитории, в папке {@code release}. */
    static final List<String> TEXTS = List.of("LICENSE", "SOURCE.md");

    private final Path dir;
    private final long partLimit;
    private final RefCheck refs = new RefCheck();
    private final List<Manifest.TableFile> files = new ArrayList<>();

    /** Начать выпуск. Папка обязана быть пустой: от прошлой сборки могла остаться лишняя часть. */
    public Release(Path dir, long partLimit) throws IOException {
        Files.createDirectories(dir);
        try (Stream<Path> old = Files.list(dir)) {
            if (old.findAny().isPresent()) throw new IllegalStateException("папка выпуска не пуста: " + dir);
        }
        this.dir = dir;
        this.partLimit = partLimit;
    }

    /**
     * Проверить ссылки, записать таблицу и, если файл велик, разрезать. Строки проходим дважды и нигде
     * не копим, поэтому список не обязателен: годится всё, что умеет начать сначала.
     */
    public <T> Manifest.TableFile table(Table<T> table, Iterable<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow(); // набор с битой ссылкой до диска не доходит
        TsvGzWriter.Info i = TsvGzWriter.write(dir, table, rows);
        List<String> parts = Parts.split(dir.resolve(i.file()), partLimit).stream()
                .map(p -> p.getFileName().toString()).toList();
        var file = new Manifest.TableFile(i.file(), i.table(), i.rows(), i.bytes(),
                i.sha256(), i.sha256Tsv(), parts);
        files.add(file);
        return file;
    }

    /** Проверка перед манифестом: в папке уже всё, кроме него самого, а его текст — вторым аргументом. */
    public interface LastCheck {
        void orThrow(Path dir, String manifest) throws IOException;
    }

    /**
     * Положить тексты, спросить последнюю проверку и записать манифест. Он — последним: есть манифест —
     * значит, выпуск собран до конца и проверен.
     */
    public Manifest finish(Passport passport, Profile profile, long seed, LastCheck last) throws IOException {
        for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));
        Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
                List.copyOf(files));
        last.orThrow(dir, m.toJson()); // отказала — манифеста не будет: выпуск не дособран
        m.write(dir);
        return m;
    }

    /** Сколько ссылок проверено. */
    public long checkedRefs() {
        return refs.checked();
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
import example.velo.gen.Ids;
import example.velo.gen.Messages;
import example.velo.gen.Pings;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.CalendarDay;
import example.velo.model.Message;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.random.Streams;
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
        List<Message> messages = Messages.generate(new Streams(SEED), new Ids(), data.stations(),
                Period.VELO);

        // отсчётов в full миллионы: частей по 16 КиБ вышло бы больше 999
        Release release = new Release(out, profile == Profile.FULL ? 1024 * 1024 : Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
        print(release.table(VeloSchema.MESSAGE, messages));
        print(release.table(VeloSchema.PING, new Pings(new Streams(SEED), data.rides())));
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
\copy message FROM PROGRAM 'gzip -dc "$OUT/message.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ping FROM PROGRAM 'gzip -dc "$OUT/ping.tsv.gz"' WITH (FORMAT text, HEADER true)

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
    UNION ALL SELECT 'calendar', count(*) FROM calendar
    UNION ALL SELECT 'message', count(*) FROM message
    UNION ALL SELECT 'ping', count(*) FROM ping) l ON l.name = e.name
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
for t in station bike rider ride home calendar message ping; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Тесты, новый и прежний с одним новым методом:

```java
// src/test/java/example/velo/gen/PingsTest.java
package example.velo.gen;

import example.velo.model.Ping;
import example.velo.model.Ride;
import example.velo.random.Streams;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.util.AbstractList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;

import static org.assertj.core.api.Assertions.assertThat;

class PingsTest {
    private static final List<Ride> RIDES = VeloData.generate(42, Period.VELO, Profile.SMALL).rides();
    private static final Pings PINGS = new Pings(new Streams(42), RIDES);

    private static List<Ping> read(Iterable<Ping> pings) {
        return StreamSupport.stream(pings.spliterator(), false).toList();
    }

    /** Поток проходят дважды: ради ссылок и ради записи. Разойдись они — записали бы не то, что проверили. */
    @Test
    void everyPassGivesTheSame() {
        assertThat(read(PINGS)).isEqualTo(read(PINGS)).hasSizeGreaterThan(20_000);
    }

    @Test
    void onePingAMinute() {
        Map<Long, List<Ping>> byRide = read(PINGS).stream().collect(Collectors.groupingBy(Ping::rideId));

        for (Ride r : RIDES) {
            List<Ping> own = byRide.get(r.id());
            assertThat(own).hasSize((int) Duration.between(r.startedAt(), r.endedAt()).abs().toMinutes());
            for (int i = 0; i < own.size(); i++) {
                assertThat(own.get(i).at()).isEqualTo(r.startedAt().plusSeconds(60L * (i + 1)));
                if (i > 0) assertThat(own.get(i).meters()).isGreaterThan(own.get(i - 1).meters());
            }
        }
    }

    /** Ради первых ста отсчётов прочитаны только первые поездки, а не все. */
    @Test
    void ridesAreReadOneByOne() {
        AtomicInteger asked = new AtomicInteger();
        List<Ride> counting = new AbstractList<>() {
            @Override
            public Ride get(int index) {
                asked.incrementAndGet();
                return RIDES.get(index);
            }

            @Override
            public int size() {
                return RIDES.size();
            }
        };
        Iterator<Ping> pings = new Pings(new Streams(42), counting).iterator();
        for (int i = 0; i < 100; i++) pings.next();

        assertThat(asked.get()).isLessThan(20); // самая короткая поездка — пять минут
    }

    @Test
    void ridesWithoutPingsAreSkipped() {
        assertThat(read(new Pings(new Streams(42), List.of()))).isEmpty();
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

    /** Таблица по месяцам: столбец времени — в ключе, секций — по числу прошедших месяцев. */
    @Test
    void monthlyTableIsSplit() {
        String sql = Ddl.createTable(VeloSchema.PING);

        assertThat(sql).contains("""
                    CONSTRAINT ping_pkey PRIMARY KEY (id, at)
                ) PARTITION BY RANGE (at);
                CREATE TABLE ping_2025_10 PARTITION OF ping FOR VALUES FROM ('2025-10-01T00:00+03:00') TO"""
                + " ('2025-11-01T00:00+03:00');\n");
        assertThat(sql.lines().filter(l -> l.contains(" PARTITION OF "))).hasSize(14);
        assertThat(sql).contains("ping_2026_11").doesNotContain("ping_2026_12"); // декабря ещё не было
    }

    @Test
    void referenceToUnknownTableIsRefused() {
        // поездки ссылаются на велосипеды, а их в списке нет
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: таблица bike не описана выше");
    }
}
```
