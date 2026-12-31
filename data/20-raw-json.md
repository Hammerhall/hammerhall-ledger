# Сырой ответ в JSONB: что хранить целиком, а что столбцами

> «Когда данные меняются» · статья 20 · читать минут 25
>
> **Для кого.** Чужая программа присылает тебе JSON, а в базу ты кладёшь
> из него несколько полей. Чтобы повторить, нужны JDK 25, Maven, Python 3,
> `velo` после
> [статьи 19](https://hammerhall.io/ledger/data/19-work-calendar)
> и Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть).
>
> **Что будет.** Столбец, который завели сегодня, а заполнен он за пять
> прошедших месяцев. Один знак процента, из-за которого пропадает всё
> сообщение. И обратная черта: её съедает загрузка, иногда без единой
> ошибки.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем хранить то, о чём не спрашивали

Первого декабря в прокате спросили: на каких станциях садится батарея?
Станции это знают. С 1 июля они присылают заряд каждое утро, и за пять
месяцев набралось 2448 таких сообщений. А в базе о заряде нет ни слова.

Сообщения никто не терял. Загрузчик писали раньше, когда о батарее станции
ещё молчали. Он оставлял то, что нужно отчётам: номер станции, число
сломанных замков и время, когда сообщение пришло. Остальное выбрасывал.
Новое поле ушло туда же, и ошибки не было: лишнее загрузчику не мешало.

Научить его новому полю можно за час. Но июль станции заново не пришлют.

Если ты пришёл за одним ответом, вот он:

1. Храни сообщение целиком, в столбце типа `jsonb`. Это **сырой ответ**:
   то, что прислала чужая программа, пока ты ничего из него не выбрал.
2. Поля, о которых спрашивают каждый день, положи рядом обычными столбцами.
3. Понадобилось ещё одно — добавь вычисляемый столбец. Postgres достанет
   его из сохранённых сообщений, и за прошлые месяцы тоже.
4. Такой столбец должен прощать чужие ошибки. Строгий отвергнет сообщение
   целиком.

Пройдём это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. Его набор уже собирается и загружается в Postgres одной цепочкой
команд. Велопроката в `hammerhall-data` нет — это пример для статьи. Полные
файлы — в «Примере целиком» в конце. Там же строки `import`: в коротких
кусках их нет.

---

## Часть 1. Поле, которого не ждали

### Что прислали станции

В наборе появилась седьмая таблица, `message`, сообщения станций. Станций
шестнадцать, каждая пишет раз в день, в начале шестого утра. За 426 дней
набралось 6816 сообщений.

Возьми файлы из «Примера целиком», положи их в `velo` и внеси правки,
о которых там сказано. Потом собери набор и загрузи его в новую базу:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in full medium small; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv
createdb velo_raw
psql -q -d velo_raw -v out=out -v profile=small -f schema/load.psql
```

```
schema/velo.sql: таблиц 7
…
message.tsv.gz      6816 строк, частей 6, содержимое c3534d9d8966b3c4…
…
ВЫПУСК В ПОРЯДКЕ
…
 message  |     6816 |   6816
(7 rows)
…
База готова.
```

Команды те же, что в [статье 16](https://hammerhall.io/ledger/data/16-history):
`Ddl` переписал файл схемы, `freeze` записал ожидания, то есть каким обязан
быть набор каждого из трёх размеров. В сборке 205 тестов, все зелёные.

Открой ещё одно окно терминала в той же папке, а в нём базу:
`psql velo_raw`. Команды SQL вводи туда. Вот что прислала станция 7
30 июня и на следующее утро:

```sql
SET timezone = 'UTC';
SELECT body FROM message WHERE id IN (4358, 4380) ORDER BY id;
```

```
SET
                                                body
----------------------------------------------------------------------------------------------------
 {"sent": "2026-06-30T05:00:11+03:00", "faulty": 0, "station": 7, "firmware": "2.4"}
 {"sent": "2026-07-01T05:00:59+03:00", "faulty": 0, "battery": 50, "station": 7, "firmware": "3.0"}
(2 rows)
```

Это **JSON**, текст, в котором у каждого значения есть имя. Имя называется
ключом. Во втором сообщении их на один больше: прошивку сменили с 2.4 на 3.0,
и появился `battery`, заряд в процентах. Объявления об этом не было.

Первая команда договаривается о часах. Моменты в базе хранятся в UTC,
а `psql` показывает их по поясу твоей машины. С этой строкой время у нас
совпадёт.

### Взяли только нужное

Повторим беду. Сделай таблицу, какой она вышла бы у того загрузчика,
без самого сообщения, и спроси её о заряде:

```sql
CREATE TABLE message_short AS SELECT id, station_id, received_at, faulty FROM message;
SELECT battery FROM message_short;
```

```
SELECT 6816
ERROR:  column "battery" does not exist
LINE 1: SELECT battery FROM message_short;
               ^
```

Строк столько же, сколько сообщений. В `faulty` лежит число сломанных
замков, и отчёт о них сходится. Так пять месяцев и проходит: пока
спрашивают старое, потери не видно.

Это как выписать из письма дату и сумму, а само письмо выбросить. Столбец
для заряда можно добавить и сюда, но заполняться он начнёт с завтрашнего
утра.

### Тело цело

В нашей таблице сообщение лежит целиком, в столбце `body`. Будем звать его
**телом**. Заряд оттуда ещё можно достать:

```sql
ALTER TABLE message ADD COLUMN battery integer
    GENERATED ALWAYS AS ((body->>'battery')::integer) STORED;
SELECT count(*) AS messages, count(battery) AS with_battery FROM message;
```

```
ALTER TABLE
 messages | with_battery
----------+--------------
     6816 |         2448
(1 row)
```

Столбцу несколько секунд, а заполнен он в 2448 строках. Вот из чего сложена
первая команда:

* `body->>'battery'` достаёт из тела значение по ключу, в виде текста. Нет
  такого ключа — будет пусто;
* `::integer` делает из текста целое число;
* `GENERATED ALWAYS AS (…) STORED` объявляет **вычисляемый столбец**. Базе
  говорят не значение, а как его посчитать. Она считает его для каждой
  строки, новой и старой, и хранит вместе с остальными.

Теперь на вопрос отвечает обычный запрос. Сообщения последнего утра,
30 ноября, где заряда меньше четверти:

```sql
SELECT station_id, battery FROM message WHERE received_at >= '2026-11-30' AND battery < 25;
```

```
 station_id | battery
------------+---------
          8 |      20
(1 row)
```

Батарею пора менять на восьмой станции.

🔑 Сырое храни целиком, нужное — рядом столбцами. Столбцы отвечают
на сегодняшние вопросы, а тело — на те, которых ещё не задали.

---

## Часть 2. Что достойно столбца

### У каждого поля своё место

Почему тогда не хранить одно тело? Вот как `message` описана в `velo.sql`:

```sql
CREATE TABLE message (
    id bigint PRIMARY KEY,
    station_id integer NOT NULL REFERENCES station (id),
    received_at timestamptz NOT NULL,
    faulty integer NOT NULL,
    body jsonb NOT NULL,
    CONSTRAINT message_object CHECK (jsonb_typeof(body) = 'object')
);
```

Номер станции и число сломанных замков есть в теле, но их повторили
столбцами. Разложим все поля:

| поле | где лежит | почему |
|---|---|---|
| `received_at` | только столбцом | станция его не присылала, время прихода записал загрузчик |
| `station_id` | столбцом и в теле | это внешний ключ: сообщение от станции, которой нет, база не примет |
| `faulty` | столбцом и в теле | отчёт о замках считают каждый день |
| `battery` | сначала только в теле | столбцом стал, когда о нём спросили |
| `firmware`, `note` | только в теле | о них пока не спрашивал никто |

Поле получает столбец, когда у него появился читатель. Заводить столбцы
про запас незачем: запас — это тело.

Последняя строка описания, `message_object`, следит, чтобы в теле был
объект, то есть JSON в фигурных скобках. Одно число или список — тоже
законный JSON, но сообщений таких не бывает.

### Кто пишет в столбец

`faulty` и `battery` с виду одинаковы, а хозяева у них разные. Первый
записан при загрузке, второй считает база. Попробуй поправить заряд руками:

```sql
UPDATE message SET battery = 100 WHERE id = 6816;
```

```
ERROR:  column "battery" can only be updated to DEFAULT
DETAIL:  Column "battery" is a generated column.
```

Вычисляемый столбец не может поспорить с телом. А `faulty` может: поправь
его, и в одной строке будет два ответа на один вопрос. В генераторе за этим
следит тест `columnsRepeatTheBody`, в живой базе не следит никто.

Почему же не сделать вычисляемыми все? Потому что выпуск, папку с файлами,
читают и без Postgres. В файле число сломанных замков должно стоять готовым,
а вычисляемый столбец есть только в базе.

Загрузке он, кстати, не мешает. Мы очистили таблицу с `battery` и загрузили
тот же файл той же командой. В файле пять полей, шестое база посчитала сама.

⚠️ На большой таблице такой столбец — работа на ночь. Postgres переписывает
её целиком, а пока пишет, никого к ней не подпускает. На наших 6816 строках
этого не заметить.

### Время посчитать не дадут

В теле есть ещё `sent`, время отправки. Сделаем столбцом и его:

```sql
ALTER TABLE message ADD COLUMN sent timestamptz
    GENERATED ALWAYS AS ((body->>'sent')::timestamptz) STORED;
```

```
ERROR:  generation expression is not immutable
```

В вычисляемом столбце разрешены только **неизменяемые** (immutable)
выражения: одни и те же данные всегда дают один и тот же ответ. Перевод
текста в момент времени не такой. Если пояса в тексте нет, Postgres возьмёт
его из настроек соединения, и «5 утра» у двух людей окажется разным
временем.

У станций пояс в тексте есть, `+03:00`. Но Postgres судит о преобразовании,
а не о наших данных. Понадобится `sent` столбцом — его, как и `received_at`,
заполнит загрузчик.

---

## Часть 3. Чего база не примет

### Один знак процента

Однажды прошивка снова сменится, и вместо числа `87` придёт строка `"87%"`.
Человек поймёт. А база?

```sql
INSERT INTO message (id, station_id, received_at, faulty, body)
VALUES (6817, 7, now(), 0, '{"station":7,"battery":"87%"}');
```

```
ERROR:  invalid input syntax for type integer: "87%"
```

⚠️ Потеряно не поле, а всё сообщение. Столбец не посчитался, и строка
не легла в таблицу вместе с телом, ради которого всё затевалось. С файлом
вышло бы ещё хуже. Мы испортили так одно значение из 6816, и `COPY`
не загрузил ни одной строки.

Столбец завели для удобства, а он стал решать, что попадёт в базу.

### Столбец, который прощает

Пусть непонятное значение оставляет столбец пустым, а сообщение проходит.
Сделаем столбец заново и повторим вставку:

```sql
ALTER TABLE message DROP COLUMN battery;
ALTER TABLE message ADD COLUMN battery integer GENERATED ALWAYS AS
    (CASE WHEN jsonb_typeof(body->'battery') = 'number' THEN (body->'battery')::integer END) STORED;
INSERT INTO message (id, station_id, received_at, faulty, body)
VALUES (6817, 7, now(), 0, '{"station":7,"battery":"87%"}');
SELECT station_id, battery, body FROM message WHERE id = 6817;
DELETE FROM message WHERE id = 6817;
```

```
ALTER TABLE
ALTER TABLE
INSERT 0 1
 station_id | battery |               body
------------+---------+----------------------------------
          7 |         | {"battery": "87%", "station": 7}
(1 row)

DELETE 1
```

Стрелка здесь короче. `->` тоже достаёт значение по ключу, но оставляет его
в JSON, а не превращает в текст. Поэтому функция `jsonb_typeof` может
спросить, какого оно типа. Число попадёт в столбец. Строка, `null`
или пропавший ключ оставят его пустым.

Пустое место можно заметить и разобраться, тело лежит рядом. Потерянное
сообщение искать негде.

⚠️ Прощает столбец не всё. Число больше двух миллиардов в `integer`
не поместится, и сообщение опять пропадёт, на этот раз с ошибкой
`integer out of range`. Не веришь и числам — дай столбцу тип `numeric`.
У нас он принял и 8 700 000 000.

Правила таблицы судят так же. `NOT NULL`, внешний ключ, `message_object` —
любое из них отвергает сообщение целиком. В `velo` это нарочно: сообщения
пишет наш же генератор, и неверному лучше не пройти. Чужую программу слушай
мягче: обязательными оставь номер, время прихода и тело.

### `json` или `jsonb`

Типов для JSON в Postgres два. Дай им одну и ту же строку:

```sql
SELECT '{"b": 1,  "a": 1.10, "b": 2}'::json AS json, '{"b": 1,  "a": 1.10, "b": 2}'::jsonb AS jsonb;
```

```
             json             |        jsonb
------------------------------+---------------------
 {"b": 1,  "a": 1.10, "b": 2} | {"a": 1.10, "b": 2}
(1 row)
```

`json` хранит текст знак в знак. `jsonb` сначала разбирает его и хранит уже
значение. Лишний пробел пропал, ключи встали в другом порядке, а из двух `b`
остался последний. Число не пострадало, даже ноль в `1.10` на месте.

Документация советует `jsonb`, если нет особой нужды вроде порядка ключей.
Записать его чуть дольше, зато читать быстрее: текст не разбирают каждый раз
заново.

⚠️ «Целиком» для `jsonb` — это все ключи и значения, но не все знаки.
Понадобится сам текст, до последнего пробела, — положи рядом столбец `text`.
Туда ляжет и то, чего `jsonb` не примет:

```sql
SELECT '{"note":"\u0000"}'::jsonb AS jsonb;
```

```
ERROR:  unsupported Unicode escape sequence
LINE 1: SELECT '{"note":"\u0000"}'::jsonb AS jsonb;
               ^
DETAIL:  \u0000 cannot be converted to text.
CONTEXT:  JSON data, line 1: {"note":"\u0000...
```

Так в JSON записывают знак с номером ноль. Тип `json` его пропустит,
а в тексте Postgres такого знака быть не может.

---

## Часть 4. Дорога через файл

### Две черты вместо одной

Иногда станция добавляет заметку словами, и в ней бывают кавычки. Посмотри,
как такое сообщение лежит в файле выпуска. Эта команда и следующие —
для обычного терминала, не для `psql`:

```bash
gzip -dc out/message.tsv.gz | sed -n '3p' | cut -d, -f5
```

```
"note":"стойка 23: замок \\"заедает\\""}
```

Кавычка внутри строки закрыла бы её раньше времени. Поэтому в JSON перед ней
ставят обратную черту: `\"`. А здесь черт две, и вторая — для `COPY`.
У этой команды черта тоже служебный знак, им начинается `\N`, пустое место
из [статьи 16](https://hammerhall.io/ledger/data/16-history). Одну из двух
`COPY` съест, и до базы доедет `\"`, как и было.

Первую черту ставит класс `Json`, который записывает сообщение. Вторую
добавляет тип `JSON` в описании схемы:

```java
case JSON -> oneLine((String) value).replace("\\", "\\\\");
```

В Java черту в строке тоже удваивают, так что `"\\"` — это одна черта,
а `"\\\\"` — две. Убери `.replace(…)` в `ColType`, собери выпуск и загрузи
его в пустую базу:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out
createdb velo_bad
psql -q -d velo_bad -v out=out -v profile=small -f schema/load.psql
```

```
…
ВЫПУСК В ПОРЯДКЕ
psql:schema/load.psql:25: ERROR:  invalid input syntax for type json
DETAIL:  Token "заедает" is invalid.
…
```

Выпуск в порядке, а загрузить его нельзя. Скрипт сверяет файл с манифестом,
описью из той же папки, и они сошлись: испортилось всё раньше, чем писали
опись. JSON он не читает. Файл ожиданий помог бы, но только записанный
до поломки. Запиши его тем же сломанным генератором — и сойдётся всё.

Верни `.replace(…)`, выполни `mvn -q compile` и удали папку `out`. Это место
держит тест `backslashInJsonIsDoubled`: он сравнивает строку файла
с образцом.

### Порча без ошибки

Нам ещё повезло. Без черты JSON развалился, и база это заметила. Возьми
другую заметку. Знак «№» в JSON можно записать номером, `\u2116`, и это
тоже он:

```bash
cat > target/note.tsv <<'EOF'
{"note":"\u2116 4 заедает"}
EOF
psql -d velo_raw -c "CREATE TABLE note (body jsonb)"
psql -d velo_raw -c "\copy note FROM 'target/note.tsv'" -c "SELECT body FROM note"
```

```
CREATE TABLE
COPY 1
            body
-----------------------------
 {"note": "u2116 4 заедает"}
(1 row)
```

`COPY` увидел черту перед буквой `u`, такого знака не знает, черту убрал,
букву оставил. JSON вышел законный, загрузка довольна. Механик получит
записку и пойдёт искать замок `u2116`.

⚠️ Кладёшь JSON в файл для `COPY` — удваивай каждую черту. Для `INSERT`
этого не нужно. Мы вставили ту же строку командой, и «№» доехал.

### Как это в `hammerhall-data`

Поля с JSON есть и там. Правило для них записано
[рядом с самим типом](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/schema/ColType.java#L21-L22):
«только для сырых полезных нагрузок…: факты — полями, ключевые поля нагрузки
продублированы столбцами». Полезная нагрузка и есть тело сообщения. Целиком
лежат, например, ответы узлов сети в наборе криптобиржи,
[«как ушли и пришли»](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/README.md?plain=1#L138).

А с чертой там поступили строже: её запретили. Встретит генератор внутри
строки кавычку, черту или табуляцию — остановится с ошибкой.
[«Экранировать нечего, обратной косой в поле нет никогда»](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/Json.java#L102-L109).
Это годится, пока тексты сочиняешь сам. Чужой программе кавычки
не запретишь, и черту придётся удваивать.

### Чем платим

* **Место.** Таблица с телом занимает у нас около 1,3 МБ, а `message_short`,
  где тела нет, — полмегабайта.
* **Столбец живёт в базе, а не в наборе.** Загрузишь следующий выпуск
  в чистую базу, и `battery` там не будет. Держи команду отдельным файлом,
  как связи в [статье 18](https://hammerhall.io/ledger/data/18-one-database).
* 🔴 **Сырое хранит и то, чего ты не просил.** Пришлют в теле телефон
  клиента, и он окажется в базе и в каждом её дампе. Можно ли его там
  держать, решай до первой загрузки.

Когда сообщение пишет твоя же программа и столбцы есть у всех его полей,
тело ничего не добавит. Тогда хватит столбцов.

Закрой окно с `psql` и удали обе базы:
`dropdb velo_raw && dropdb velo_bad`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Загрузчик пять месяцев брал из сообщений только нужное и ни разу
   не упал. Что он терял и почему этого не замечали?
2. Столбец `battery` завели в декабре. Откуда в нём июльские значения?
3. Почему `received_at` есть только столбцом, а `firmware` — только в теле?
4. В `faulty` может оказаться не то, что в теле, а в `battery` — нет.
   В чём разница?
5. Станция прислала `"87%"`. Что останется в базе, если столбец строгий?
   А если прощает?
6. В сообщении два ключа `b`. Что покажет `json`, а что `jsonb`?
7. Проверка сказала «ВЫПУСК В ПОРЯДКЕ», а база его не приняла. Что сверял
   скрипт и чего он не смотрел?
8. В файле стоит `\u2116` с одной чертой. Что окажется в базе и кто об этом
   предупредит?

---

## Что дальше

Станция пишет раз в день. Замок велосипеда в поездке — раз в минуту, и таких
отсчётов миллионы.
[Статья 21 «Таблица, которая не помещается в память»](https://hammerhall.io/ledger/data/21-big-events):
как писать такую и как хранить.

## Первоисточники

* [PostgreSQL: JSON Types](https://www.postgresql.org/docs/current/datatype-json.html) —
  чем `jsonb` отличается от `json` и чего не примет;
* [PostgreSQL: Generated Columns](https://www.postgresql.org/docs/current/ddl-generated-columns.html) —
  что можно и чего нельзя в вычисляемом столбце;
* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html) —
  раздел «Text Format»: что значит обратная черта;
* [hammerhall-data: Json.java](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/Json.java#L102-L109) —
  правила JSON, в котором черты не бывает.

---

## Пример целиком

Это песочница `velo` после статьи 20. Нужны JDK 25, Maven, Python 3, `gzip`
и Postgres 16 или новее вместе с `contrib`. Команды прогнаны на Linux
с PostgreSQL 16.15 и 17.12, а те, что для базы, — ещё и на Windows,
в Docker, образ `postgres:17-alpine`. Остальные файлы —
из [статей 1–19](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются.

Новых файлов пять, ещё шесть замени целиком. Файлов `schema/velo.sql`
и `expected/velo-data-v2-*.tsv` здесь нет: первый пишет `Ddl`, остальные —
`freeze`. Два файла правят на месте.

В `release/SOURCE.md` впиши таблицу в список файлов и в размеры, каждую
строку — последней:

```
| `message.tsv.gz` | что станции сообщали о себе, JSON целиком | генератор `velo` |
```

```
| `message` | 6816 | 6816 | 6816 |
```

Там же поправь первую строку под размерами и первую строку раздела
«Лицензия»:

```
Станции с их сообщениями, велосипеды, приписки и календарь во всех размерах одни; клиентов и поездок в `small` — примерно сотая часть от `full`,
```

```
Сгенерированное (`bike`, `rider`, `ride`, `home`, `calendar`, `message`) — CC0 1.0: бери куда угодно, в том числе в платную работу,
```

В `VeloContractTest` добавь `message` к таблицам, одинаковым во всех
размерах:

```java
// фрагмент: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home", "calendar", "message")) {
```

Сообщение станции, запись JSON и сообщения за весь период — новые файлы:

```java
// src/main/java/example/velo/model/Message.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * Сообщение станции: что она прислала о себе утром.
 *
 * @param id         номер, больше нуля
 * @param station    станция
 * @param receivedAt когда сообщение дошло (UTC)
 * @param faulty     сколько замков не работает: это поле отчётам нужно, поэтому оно вынесено из тела
 * @param body       само сообщение, JSON — целиком и со всеми полями, даже с теми, о которых мы не знаем
 */
public record Message(long id, int station, Instant receivedAt, int faulty, String body) {
    public Message {
        if (id <= 0) throw new IllegalArgumentException("номер сообщения должен быть > 0: " + id);
        Objects.requireNonNull(receivedAt, "receivedAt");
        Objects.requireNonNull(body, "body");
    }
}
```

```java
// src/main/java/example/velo/io/Json.java
package example.velo.io;

import java.util.Map;
import java.util.StringJoiner;

/**
 * Запись JSON одной строкой: ключи в том порядке, в каком их положили, без пробелов и переводов строки.
 * Читать JSON генератору незачем, поэтому и библиотека не нужна.
 */
public final class Json {
    private Json() {
    }

    /** Объект: {@code {"station":7,"battery":87}}. Порядок ключей — порядок карты. */
    public static String object(Map<String, ?> fields) {
        StringJoiner out = new StringJoiner(",", "{", "}");
        fields.forEach((key, v) -> out.add(quote(key) + ":" + value(v)));
        return out.toString();
    }

    private static String value(Object v) {
        return switch (v) {
            case null -> "null";
            case Integer n -> n.toString();
            case String s -> quote(s);
            default -> throw new IllegalArgumentException("такого в JSON не пишем: " + v.getClass());
        };
    }

    /** Строка в кавычках. Кавычка, обратная черта и управляющие знаки внутри — с чертой впереди. */
    static String quote(String s) {
        StringBuilder out = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            switch (c) {
                case '"', '\\' -> out.append('\\').append(c);
                case '\n' -> out.append("\\n");
                case '\t' -> out.append("\\t");
                default -> {
                    if (c < 0x20) throw new IllegalArgumentException("управляющий знак в строке: " + (int) c);
                    out.append(c); // кириллица — как есть
                }
            }
        }
        return out.append('"').toString();
    }
}
```

```java
// src/main/java/example/velo/gen/Messages.java
package example.velo.gen;

import example.velo.io.Json;
import example.velo.model.Message;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Утренние сообщения станций: по одному в день, в начале шестого. */
public final class Messages {
    static final LocalTime SENT = LocalTime.of(5, 0);
    /** С этого дня станции работают на новой прошивке и шлют ещё и заряд батареи. */
    static final LocalDate NEW_FIRMWARE = LocalDate.of(2026, 7, 1);
    /** Доля сообщений, в которых хоть один замок неисправен. */
    static final double FAULTY = 0.06;

    private Messages() {
    }

    /** Сообщения всех прошедших дней, в порядке прихода. */
    public static List<Message> generate(Streams streams, Ids ids, List<Station> stations, Period period) {
        Streams.Stream stream = streams.stream("message");
        List<Message> out = new ArrayList<>();
        for (LocalDate day : period.pastDays()) {
            List<Message> morning = new ArrayList<>();
            for (Station s : stations) morning.add(message(s, day, stream.at(s.id(), day)));
            morning.sort(Comparator.comparing(Message::receivedAt).thenComparing(Message::station));
            for (Message m : morning) {
                out.add(new Message(ids.next("message"), m.station(), m.receivedAt(), m.faulty(), m.body()));
            }
        }
        return out;
    }

    private static Message message(Station s, LocalDate day, SplitMix64 r) {
        Instant sent = day.atTime(SENT).toInstant(Period.ZONE).plusSeconds(r.between(0, 59));
        int faulty = r.chance(FAULTY) ? r.between(1, 3) : 0;
        Map<String, Object> body = new LinkedHashMap<>(); // порядок ключей — как положили
        body.put("station", s.id());
        body.put("sent", DateTimeFormatter.ISO_OFFSET_DATE_TIME.format(sent.atOffset(Period.ZONE)));
        body.put("firmware", day.isBefore(NEW_FIRMWARE) ? "2.4" : "3.0");
        body.put("faulty", faulty);
        if (faulty > 0) body.put("note", "стойка " + r.between(1, s.docks()) + ": замок \"заедает\"");
        if (!day.isBefore(NEW_FIRMWARE)) body.put("battery", battery(s, day));
        // номер пока временный: настоящий сообщение получит, когда утро встанет по порядку
        return new Message(1, s.id(), sent.plusSeconds(r.between(0, 90)), faulty, Json.object(body));
    }

    /** Заряд, процентов: за 120 дней садится со 100 до 17, потом батарею меняют. У станций — вразнобой. */
    private static int battery(Station s, LocalDate day) {
        long days = (day.toEpochDay() + 11L * s.id()) % 120;
        return (int) (100 - days * 7 / 10);
    }
}
```

Схема, в ней новый тип столбца и новая таблица, и сборка:

```java
// src/main/java/example/velo/schema/ColType.java
package example.velo.schema;

import example.velo.money.Money;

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
    MOMENT("timestamptz"),
    /** Деньги: в программе — копейки, целым числом; в файле и в базе — рубли с двумя знаками. */
    MONEY("numeric(12,2)"),
    /** Сырое сообщение: JSON одной строкой. В базе — {@code jsonb}. */
    JSON("jsonb");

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
            case MONEY -> Money.format((Long) value);
            case TEXT -> clean((String) value);
            // для COPY обратная черта — свой знак: не удвоить её — и до базы доедет другой текст
            case JSON -> oneLine((String) value).replace("\\", "\\\\");
            // числа — цифрами, LocalDate — 2026-06-01, Instant — 2026-06-01T09:00:00Z
            case INT, BIGINT, DATE, MOMENT -> value.toString();
        };
    }

    private static String oneLine(String json) {
        if (json.contains("\t") || json.contains("\n")) {
            throw new IllegalArgumentException("JSON не в одну строку: " + json);
        }
        return json;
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
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
import example.velo.model.Message;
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

    /** Виды дня через разделитель: из перечисления, а не руками. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. Новые — в конце: первые четыре
     * те же, что в {@code velo-data-v1}, до последней строки.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR, MESSAGE);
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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
        print(release.table(VeloSchema.MESSAGE, messages));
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

Загрузка и сверка баз, в каждой прибавилась таблица:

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
    UNION ALL SELECT 'message', count(*) FROM message) l ON l.name = e.name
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
for t in station bike rider ride home calendar message; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Тесты, первые два — новые:

```java
// src/test/java/example/velo/io/JsonTest.java
package example.velo.io;

import org.junit.jupiter.api.Test;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class JsonTest {

    @Test
    void keysKeepTheirOrder() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("station", 7);
        body.put("firmware", "3.0");
        body.put("note", null);

        assertThat(Json.object(body)).isEqualTo("{\"station\":7,\"firmware\":\"3.0\",\"note\":null}");
    }

    /** Кавычка внутри строки закрыла бы её раньше времени, перевод строки в JSON запрещён. */
    @Test
    void awkwardCharactersAreEscaped() {
        assertThat(Json.quote("замок \"заедает\"")).isEqualTo("\"замок \\\"заедает\\\"\"");
        assertThat(Json.quote("C:\\log\nдальше\t!")).isEqualTo("\"C:\\\\log\\nдальше\\t!\"");
        assertThatThrownBy(() -> Json.quote("\u0007")).hasMessage("управляющий знак в строке: 7");
    }

    @Test
    void unknownTypeIsRefused() {
        assertThatThrownBy(() -> Json.object(Map.of("price", 1.5)))
                .hasMessageStartingWith("такого в JSON не пишем");
    }
}
```

```java
// src/test/java/example/velo/gen/MessagesTest.java
package example.velo.gen;

import example.velo.model.Message;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class MessagesTest {
    private static final List<Message> ALL = until(Period.VELO.now());

    private static List<Message> until(LocalDate now) {
        return Messages.generate(new Streams(42), new Ids(), StationSource.stations(),
                Period.VELO.withNow(now));
    }

    private static LocalDate day(Message m) {
        return m.receivedAt().atOffset(Period.ZONE).toLocalDate();
    }

    /** 426 дней по 16 станций: каждая отчитывается каждое утро. */
    @Test
    void everyStationReportsEveryMorning() {
        assertThat(ALL).hasSize(426 * 16);
        assertThat(ALL.stream().map(m -> day(m) + " " + m.station()).distinct()).hasSize(ALL.size());
    }

    /** Новое поле появилось само, без объявления: вчера его не было, сегодня есть. */
    @Test
    void batteryAppearsWithTheNewFirmware() {
        assertThat(ALL).allSatisfy(m -> assertThat(m.body().contains("\"battery\":"))
                .isEqualTo(!day(m).isBefore(LocalDate.of(2026, 7, 1))));
    }

    /** Столбцы рядом с телом повторяют его, а не спорят с ним. */
    @Test
    void columnsRepeatTheBody() {
        assertThat(ALL).allSatisfy(m -> assertThat(m.body())
                .startsWith("{\"station\":" + m.station() + ",\"sent\":\"" + day(m) + "T05:00:")
                .contains(",\"faulty\":" + m.faulty()));
        assertThat(ALL).filteredOn(m -> m.faulty() > 0).hasSizeBetween(300, 500)
                .allSatisfy(m -> assertThat(m.body()).contains("замок \\\"заедает\\\""));
    }

    @Test
    void longerPeriodOnlyAddsATail() {
        List<Message> june = until(LocalDate.of(2026, 6, 1));

        assertThat(ALL.subList(0, june.size())).isEqualTo(june);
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

    /** В файле обратная черта удвоена: одну из двух съест COPY, и в базу попадёт JSON, как был. */
    @Test
    void backslashInJsonIsDoubled() {
        assertThat(ColType.JSON.text("{\"note\":\"замок \\\"заедает\\\"\"}"))
                .isEqualTo("{\"note\":\"замок \\\\\"заедает\\\\\"\"}");
        assertThatThrownBy(() -> ColType.JSON.text("{\n}")).hasMessageStartingWith("JSON не в одну строку");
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
