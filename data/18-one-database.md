# Одна база на несколько наборов: схемы и ключи между ними

> «Когда данные меняются» · статья 18 · читать минут 25
>
> **Для кого.** В базе уже лежит один набор данных, рядом нужен второй,
> а таблицы в нём зовут так же. Чтобы повторить, нужны JDK 25, Maven,
> Python 3, `velo` после
> [статьи 17](https://hammerhall.io/ledger/data/17-change-log)
> и Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть).
>
> **Что будет.** Две таблицы с одним именем в одной базе, и ни один файл
> набора не тронут. Запрос, который без единой ошибки отвечает то 16,
> то 14. И связь между наборами: как поставить её на неидеальные данные
> и не потерять, когда набор выпустят заново.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем двум наборам одна база

На каких трамвайных остановках можно пересесть на велосипед и сколько там
мест? Так спросил тот, кто просит отчёт. Прокат уже в базе. Остановки есть
на портале города, 14 строк в одном файле. Дело на пять минут, а загрузка
встала:

```
psql:tram/tram.sql:14: ERROR:  relation "station" already exists
```

Таблица `station` в базе уже есть, в ней станции проката. У трамваев
`station` — остановка. Имя занял тот, кто пришёл первым.

Переименовать одну из таблиц недолго. Но наборы выпускают снова и снова,
и переименовывать придётся каждый раз: в описании таблиц, в загрузке,
в каждом запросе. У соседа — ещё и в файлах, которые писал не ты.

Если ты пришёл за одним ответом, вот он:

1. Заведи на каждый набор свою схему Postgres и загрузи его туда. Место
   укажет настройка `search_path`, а файлы набора останутся прежними.
2. В запросе через два набора пиши таблицу вместе со схемой:
   `velo.station`, `tram.station`.
3. Связь между наборами — обычный внешний ключ. Держи его в отдельном
   файле. Набор выпустят заново, и ключ придётся вернуть.

Пройдём это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. База проката уже собрана и загружена, теперь к ней приедут
трамваи того же города. Велопроката в `hammerhall-data` нет — это пример
для статьи. Полные файлы — в «Примере целиком» в конце.

---

## Часть 1. Куда положить второй набор

### Сосед

**Сосед** — чужой набор, который будет жить в той же базе. Наш, `tram`, взят
с портала снимком, то есть копией на день: 1 декабря 2026 года. В нём две
таблицы: `line`, три маршрута, и `station`, четырнадцать остановок. Вот файл
остановок:

```
id	name	line_id	bike_station_id
1	Вокзал	1	1
2	Театральная	1	10
…
13	Затон	3	17
14	Старая мельница	3	\N
```

Последний столбец — номер станции проката рядом, его заполнил портал.
`\N` значит «пусто»: проката рядом нет
([статья 16](https://hammerhall.io/ledger/data/16-history)). Запомни
остановку «Затон». Портал пишет у неё станцию 17, а станций в прокате
шестнадцать.

Возьми файлы из «Примера целиком» и положи их в `velo`. Собери выпуск, папку
с таблицами проката, и попробуй загрузить оба набора в одну пустую базу:

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv | tail -1
createdb proba
psql -q -d proba -v out=out -v profile=small -f schema/load.psql
psql -q -d proba -f tram/load.psql
```

```
…
ВЫПУСК В ПОРЯДКЕ
…
База готова.
psql:tram/tram.sql:14: ERROR:  relation "station" already exists
```

Код выхода — 3. Таблицы маршрутов в базе тоже нет, хотя создалась она
раньше: набор грузится одной транзакцией
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).

### Почему не две базы

Первая мысль — отдать трамваям свою базу. Имена там не столкнутся. Но отчёту
нужны обе таблицы сразу, а соединение с Postgres видит одну базу. Ключ через
границу тоже не поставить:

```bash
createdb apart
psql -d apart -c "CREATE TABLE stop (bike_station_id integer REFERENCES proba.public.station (id))"
```

```
ERROR:  cross-database references are not implemented: "proba.public.station"
```

Значит, и следить за номерами некому. Напишут у остановки станцию 99,
и обе базы промолчат.

### Почему не приставка к имени

Вторая мысль — назвать таблицы `velo_station` и `tram_station`. Одна база,
имена разные, ключ встанет.

Теперь посчитай правки. В прокате это `velo.sql`, `load.psql`, контрольные
запросы внутри него и сверка баз из статьи 17. У соседа — его файлы, которые
тебе не принадлежат. Выйдет новый выпуск любого из двух — правь снова.
И проверял ты одни файлы, а загрузишь другие.

### Схема — фамилия таблицы

**Схема** (schema) в Postgres — отдельный список имён внутри базы. Похоже
на папки с файлами: в двух папках могут лежать файлы с одним именем. Только
папку можно вложить в папку, а схему в схему — нет.

Полное имя таблицы пишут через точку: `velo.station`, `tram.station`.
Ставить для этого ничего не нужно, схемы встроены в Postgres. Одной ты уже
пользуешься. Всё, что было загружено до сих пор, лежит в схеме `public`,
она есть в каждой новой базе. Поэтому и в ошибке выше стояло
`proba.public.station`: база, схема, таблица.

⚠️ Слово «схема» в серии уже было, и значило другое: описание таблиц, файл
`velo.sql` ([статья 3](https://hammerhall.io/ledger/data/3-one-schema)).
В этой статье схема — место, где таблицы лежат, а `velo.sql` пусть будет
описанием.

🔑 Схема — фамилия таблицы. Набор под ней не меняется: те же файлы, те же
имена, другое место.

---

## Часть 2. Два набора — одной командой

### Место указывает search_path

В файлах обоих наборов написано `CREATE TABLE station`, без всякой схемы.
Как же они попадут в разные?

Имя без схемы Postgres ищет по списку. Список называется **`search_path`**,
и у каждого соединения он свой. Новая таблица ложится в первую схему списка.
Прежнюю Postgres берёт из первой схемы, где такое имя нашлось. Поменяй
список, и тот же файл отработает в другом месте.

На этом стоит весь `schema/base.psql`. Вот его середина:

```sql
CREATE SCHEMA velo;
CREATE SCHEMA tram;
…
SET search_path = velo;
\ir load.psql
SET search_path = tram;
\ir ../tram/load.psql
RESET search_path;
```

`\ir` выполняет другой файл, а путь к нему считает от своего. Первый
`load.psql` — тот самый, что грузил прокат в отдельную базу. О соседях он
не знает, и знать ему незачем.

Запускай из корня проекта, пути к файлам таблиц считаются от него:

```bash
createdb olkhovsk
psql -q -d olkhovsk -v out=out -v profile=small -f schema/base.psql
```

```
…
 ride    |     1209 |   1209
 home    |      294 |    294
(5 rows)
…
База готова.
Общая база готова.
```

«База готова.» печатает набор проката, когда сошлось число строк
в каждой таблице. Последнюю строку печатает уже `base.psql`.

### Набор тот же, место другое

Проверим, что переезд ничего не изменил. В базе `proba` прокат лежит один,
в `olkhovsk` — рядом с соседом. Сравни их суммами содержимого, скрипт для
этого есть с [статьи 17](https://hammerhall.io/ledger/data/17-change-log).
О схемах он тоже не знает, поэтому список дадим ему снаружи, переменной
среды `PGOPTIONS`. Настройки из неё `psql` передаёт серверу, когда
открывает соединение:

```bash
diff <(bash tools/db_sums.sh proba) <(PGOPTIONS='-c search_path=velo' bash tools/db_sums.sh olkhovsk) \
  && echo 'набор — тот же'
```

```
набор — тот же
```

Пять таблиц, пять одинаковых сумм. Так же пойдут и другие запросы,
написанные для отдельной базы: имена в них менять не нужно.

### Подпись на схеме

Имя схемы говорит, чей это набор. Какой версии и какого размера, из имени
не видно, и в таблицах об этом ни слова. Поэтому в конце `base.psql` стоят
две подписи:

```sql
\set velo 'velo-data-v2, ':profile
COMMENT ON SCHEMA velo IS :'velo';
COMMENT ON SCHEMA tram IS 'tram, снимок 2026-12-01';
```

`COMMENT ON` хранит пояснение в самой базе. Для таблиц и столбцов такие уже
есть в `velo.sql`, а здесь подписан весь набор. Прочесть подписи можно
командой `\dn+`:

```bash
psql -d olkhovsk -c "\dn+ velo|tram"
```

```
                        List of schemas
 Name |  Owner   | Access privileges |       Description
------+----------+-------------------+-------------------------
 tram | postgres |                   | tram, снимок 2026-12-01
 velo | postgres |                   | velo-data-v2, small
(2 rows)
```

В столбце `Owner` у тебя будет твой пользователь.

Теперь можно ответить тому, кто просил отчёт. Проверим на одной остановке,
пятой:

```bash
psql -d olkhovsk -c "SELECT t.name AS stop, v.name AS bikes, v.docks
  FROM tram.station t JOIN velo.station v ON v.id = t.bike_station_id WHERE t.id = 5"
```

```
   stop    |   bikes   | docks
-----------+-----------+-------
 Технопарк | Технопарк |    28
(1 row)
```

Две таблицы `station` встретились в одном запросе и не поспорили.

### Один запрос, два ответа

Писать схему перед каждым именем скоро надоест. Кажется, что проще внести
в `search_path` обе и дальше обходиться короткими именами. Попробуй сделать
это дважды, в разном порядке, а в третий раз не вноси ничего:

```bash
psql -d olkhovsk -Atc "SET search_path = velo, tram" -c "SELECT count(*) FROM station"
psql -d olkhovsk -Atc "SET search_path = tram, velo" -c "SELECT count(*) FROM station"
psql -d olkhovsk -c "SELECT count(*) FROM station"
```

```
SET
16
SET
14
ERROR:  relation "station" does not exist
LINE 1: SELECT count(*) FROM station
                             ^
```

Флаги `-At` убирают рамку таблицы. Первый ответ — станции проката, второй —
остановки трамвая. Запрос один и тот же, ошибки нет. Решил порядок
в списке, а сам список может стоять далеко от запроса: строкой выше,
в чужом файле, в настройках соединения.

В третий раз Postgres взял список по умолчанию. В нём `public` и схема
с именем пользователя, если такую завели. Таблиц там нет, и вышла ошибка.
Из трёх ответов этот самый полезный: по нему видно, что вопрос задан
не полностью.

⚠️ В `search_path` держи одну схему с таблицами, тогда короткие имена
значат одно. Пишешь запрос через два набора — ставь схему у каждой таблицы.

### Кто стережёт base.psql

Описание проката пишет программа, а `base.psql` написан руками. Ошибиться
в нём можно одним словом. Поставь перед `load.psql` чужую схему,
`SET search_path = tram;`, и запусти тест:

```bash
mvn test -Dtest=BaseFilesTest
```

```
[ERROR]   BaseFilesTest.everySetGoesToItsOwnSchema:61
Expecting actual:
…
to contain:
  "SET search_path = velo;
\ir load.psql
"
```

Верни `velo`. Тест читает файлы как текст, база ему не нужна. Он сверяет ещё
три вещи: подпись с версией из паспорта набора, заголовки чужих файлов
с чужими таблицами и связь между наборами. О ней следующая часть.

---

## Часть 3. Связь между наборами

### Ключ, который не встал

Внешний ключ не даёт поездке сослаться на клиента, которого нет. Между
схемами он работает так же. Назовём такой ключ **связью** и поставим её
от остановок к станциям:

```bash
psql -d olkhovsk -c "ALTER TABLE tram.station
  ADD FOREIGN KEY (bike_station_id) REFERENCES velo.station (id)"
```

```
ERROR:  insert or update on table "station" violates foreign key constraint "station_bike_station_id_fkey"
DETAIL:  Key (bike_station_id)=(17) is not present in table "station".
```

Прежде чем поставить ключ, Postgres проверяет строки, которые уже лежат
в таблице. Одна проверку не прошла, и ключа нет. Это «Затон»: портал уже
записал станцию, а прокат её ещё не открыл.

Ошибки загрузки здесь нет. Оба набора целы, каждый сошёлся со своим
источником. Не сошлись они друг с другом, и при двух хозяевах так будет
часто.

### NOT VALID: за новые строки отвечаю

Что делать с номером 17? Стереть его нельзя: данные чужие,
и в `tram/SOURCE.md` обещано, что они не изменены. Обойтись без ключа можно,
но тогда завтра в столбец попадёт и 99, и 1700.

Есть третий путь. Слова **`NOT VALID`** в конце команды велят поставить ключ
и не проверять прежние строки. С новыми он строг сразу. Так связь
и записана, в файле `schema/links.sql`:

```sql
ALTER TABLE tram.station
    ADD CONSTRAINT x_tram_station_bike_station_id__velo_station
    FOREIGN KEY (bike_station_id) REFERENCES velo.station (id) NOT VALID;
```

Этот файл `base.psql` выполнил последним, поэтому связь в базе уже стоит.
Добавь остановку с номером, которого у проката нет:

```bash
psql -d olkhovsk -c "INSERT INTO tram.station VALUES (15, 'Новая', 3, 99)"
```

```
ERROR:  insert or update on table "station" violates foreign key constraint "x_tram_station_bike_station_id__velo_station"
DETAIL:  Key (bike_station_id)=(99) is not present in table "station".
```

Работает связь и в другую сторону. Откроет прокат станцию 17 — удалить её
потом Postgres не даст, на неё смотрит «Затон». А прежние строки тогда можно
будет проверить командой `VALIDATE CONSTRAINT`.

⚠️ `NOT VALID` — обещание только о новых строках. Встретишь его в чужой
базе — не считай, что за каждым номером в столбце кто-то стоит. Видно его
в описании таблицы, в самом хвосте строки:

```bash
psql -d olkhovsk -c "\d tram.station"
```

```
…
Foreign-key constraints:
    "station_line_id_fkey" FOREIGN KEY (line_id) REFERENCES tram.line(id)
    "x_tram_station_bike_station_id__velo_station" FOREIGN KEY (bike_station_id) REFERENCES velo.station(id) NOT VALID
```

### Имя, по которому найдут

Перечитай первую ошибку этой части. Таблица названа в ней дважды, и оба раза
это `station`. А таблицы разные: в первой строке остановки, во второй
станции. Схем Postgres не назвал. Имя ключу он придумал сам,
`station_bike_station_id_fkey`, и оно тоже ничего не проясняет.

Поэтому связи мы называем сами и всегда одинаково: `x`, откуда, два
подчёркивания, куда. Во второй ошибке это имя выручило: в нём видны
и `tram_station`, и `velo_station`.

⚠️ Имя в Postgres — до 63 байт. Лишнее он отрежет и скажет об этом строкой
`NOTICE`, которую в длинной загрузке легко пропустить. Два длинных имени
после этого могут совпасть. За правилом и длиной следит `BaseFilesTest`.

### Как это в `hammerhall-data`

Там есть общая база `world-db-v1`: двенадцать наборов, у каждого своя схема.
О ней сказано коротко: «Схема набора —
[его выпуск как есть](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/README.md?plain=1#L65-L73)».
Имена столкнулись и там, таблица `payments` нашлась сразу у трёх наборов.
Загрузчик делает то же, что наш `base.psql`:
[создаёт схему, ставит `search_path`](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/load-world.sh#L504-L508)
и выполняет файлы выпуска.

Связей между наборами там сотни, и имена у них
[по тому же правилу](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/world-links.sql#L690).
К слишком длинным программа дописывает хеш, чтобы они не совпали. Не прошли
прежние строки — связь ставится
[с `NOT VALID`](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/world-links.sql#L596-L598).

И ещё одно оттуда стоит взять. Города и страны нужны всем наборам, а лежат
они один раз, в отдельной схеме, и остальные на неё ссылаются. Понадобится
общий список твоим наборам — дай ему свою схему, а не место у одного из них.

---

## Часть 4. Набор выпустили заново

### Сначала спроси, кого заденет

Вышел новый `velo`. Набор меняют целиком: схему удаляют и загружают ещё раз.
Перед этим спроси у базы, что уйдёт вместе с ней. Команда без слова
`CASCADE` непустую схему не тронет, но всё перечислит:

```bash
psql -d olkhovsk -c "DROP SCHEMA velo"
```

```
ERROR:  cannot drop schema velo because other objects depend on it
DETAIL:  table velo.station depends on schema velo
constraint x_tram_station_bike_station_id__velo_station on table tram.station depends on table velo.station
table velo.bike depends on schema velo
…
HINT:  Use DROP ... CASCADE to drop the dependent objects too.
```

Смотри на третью строку. Она не о прокате, а о таблице соседа. `CASCADE`
уносит всё, что лежит в схеме, и всё, что от этого зависело, — где бы оно
ни находилось.

### Связь пропала, база довольна

Удали схему, загрузи набор на прежнее место и повтори вставку, которую база
недавно не пустила:

```bash
psql -d olkhovsk -c "DROP SCHEMA velo CASCADE"
psql -q -d olkhovsk -v out=out -v profile=small \
  -c "CREATE SCHEMA velo" -c "SET search_path = velo" -f schema/load.psql
psql -d olkhovsk -c "INSERT INTO tram.station VALUES (15, 'Новая', 3, 99)"
```

```
NOTICE:  drop cascades to 6 other objects
DETAIL:  drop cascades to table velo.station
drop cascades to constraint x_tram_station_bike_station_id__velo_station on table tram.station
…
База готова.
INSERT 0 1
```

Прокат вернулся до последней строки, и загрузка довольна. А остановка
со станцией 99 прошла без возражений: связи больше нет. О потере сказала
одна строка в `NOTICE`, и в скрипте её никто не прочтёт.

Набор и не мог вернуть связь, он о соседях не знает. Для этого она и лежит
отдельным файлом. Убери лишнюю остановку, выполни `links.sql` и подпиши
схему, подпись ушла вместе с ней:

```bash
psql -d olkhovsk -c "DELETE FROM tram.station WHERE id = 15"
psql -d olkhovsk -f schema/links.sql
psql -d olkhovsk -c "COMMENT ON SCHEMA velo IS 'velo-data-v2, small'"
```

```
DELETE 1
ALTER TABLE
COMMENT
```

⚠️ Остановку убирают до `links.sql`. Оставь её, и связь встанет молча:
прежних строк `NOT VALID` не проверяет. Поэтому файл связей запускай сразу
после загрузки набора, пока в соседнюю схему никто ничего не записал.

### Расширение — одно на всю базу

За приписками велосипедов следит правило, которому нужно расширение
`btree_gist` ([статья 16](https://hammerhall.io/ledger/data/16-history)).
Расширение ставят в базу один раз, но его содержимое тоже лежит в какой-то
схеме. Не скажешь в какой — ляжет в первую схему списка, то есть в `velo`.
Удалишь её с `CASCADE`, и расширение исчезнет у всей базы вместе с чужими
правилами, которые на нём стояли. Поэтому в `velo.sql` написано
`WITH SCHEMA public`.

За это платят при переезде. Сними дамп
([статья 15](https://hammerhall.io/ledger/data/15-spec-code-reconcile))
с одной схемы, флаг `-n`, и разверни его в пустой базе:

```bash
pg_dump -Fc -n velo -d olkhovsk -f target/velo.dump
createdb moved
pg_restore --no-owner --exit-on-error -d moved target/velo.dump
```

```
pg_restore: error: could not execute query: ERROR:  data type bigint has no default operator class for access method "gist"
…
    ADD CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&);
```

Таблицы и строки доехали, а правило нет. Расширение принадлежит всей базе:
в её дамп оно попадает, а в дамп одной схемы — нет. Поставь его первым,
и развернётся всё:

```bash
dropdb moved && createdb moved
psql -d moved -c "CREATE EXTENSION btree_gist"
pg_restore --no-owner --exit-on-error -d moved target/velo.dump
```

С трамваями так не выйдет. Дамп схемы `tram` споткнётся о связь: она ведёт
в `velo`, а в новой базе такой схемы нет.

### Чем платим

Одна база на несколько наборов даёт общий запрос и ключ между ними. Взамен
прибавилось работы:

* порядок загрузки: наборы, подписи, связи. Перевыпуск одного набора —
  это тоже все три шага;
* схема у каждой таблицы в запросах через границу;
* загрузка уже не «всё или ничего». Каждый набор завершает свою транзакцию
  сам, и если сорвётся связь, наборы останутся в базе без неё;
* лицензия у каждого набора своя. Отдаёшь базу целиком — приложи
  и `tram/SOURCE.md`: назвать автора остановок требует CC BY 4.0
  ([статья 1](https://hammerhall.io/ledger/data/1-why-own-data)).

Нет вопроса, на который нужны оба набора сразу, — держи их порознь.

Пробные базы больше не нужны, их удалит
`dropdb proba && dropdb apart && dropdb moved`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему таблицу соседа не стоит переименовать в `tram_station`, хотя ключ
   после этого встанет?
2. В `load.psql` нет ни слова о схемах. Как он загрузил прокат именно
   в `velo`?
3. Коллега присылает запрос `SELECT count(*) FROM station`. У него выходит
   14, у тебя 16, ошибок нет. Что ты спросишь первым?
4. Обычный ключ на остановки не встал. Какая строка помешала и почему это
   не ошибка загрузки?
5. Связь стоит с `NOT VALID`. Что база пропустит, а чего уже не пустит?
6. Прокат удалили с `CASCADE` и загрузили заново, все числа сошлись.
   Чего в базе не хватает?
7. Почему остановку со станцией 99 убирают до `links.sql`, а не после?
8. Дамп одной схемы `velo` не развернулся в пустой базе. Чего в нём нет?

---

## Что дальше

Станции и остановки город присылает снимком. Рабочие и выходные дни,
кажется, можно посчитать самому: суббота, воскресенье и список праздников.
[Статья 19 «Производственный календарь»](https://hammerhall.io/ledger/data/19-work-calendar):
почему не выйдет и откуда взялась рабочая суббота.

## Первоисточники

* [PostgreSQL: Schemas](https://www.postgresql.org/docs/current/ddl-schemas.html) —
  полное имя, `public` и как работает `search_path`;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html) —
  что обещает `NOT VALID`, а чего не обещает;
* [PostgreSQL: CREATE EXTENSION](https://www.postgresql.org/docs/current/sql-createextension.html) —
  в какую схему ложится расширение;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html) —
  флаг `-n` и почему такой дамп может не развернуться;
* [hammerhall-data: загрузчик общей базы](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/load-world.sh) —
  те же шаги для двенадцати наборов.

---

## Пример целиком

Это песочница `velo` после статьи 18: новые файлы и две строки
в `.gitattributes`. Нужны JDK 25, Maven, Python 3, `gzip` и Postgres 16 или
новее вместе с `contrib`. Команды прогнаны на Linux с PostgreSQL 16.15
и 17.12, а те, что для базы, — ещё и на Windows, в Docker, образ
`postgres:17-alpine`. Остальные файлы —
из [статей 1–17](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются. Кода генератора статья не добавляет, набор остаётся прежним.

Таблицы соседа создаёт команда, запусти её из корня проекта. Поля здесь
разделены чертой, а `tr` меняет её на табуляцию: при копировании
со страницы табуляция часто превращается в пробелы.

```bash
mkdir -p tram
tr '|' '\t' > tram/line.tsv <<'EOF'
id|name
1|Вокзал — Технопарк
2|Речной порт — Северный рынок
3|Кольцевая
EOF
tr '|' '\t' > tram/station.tsv <<'EOF'
id|name|line_id|bike_station_id
1|Вокзал|1|1
2|Театральная|1|10
3|Университет|1|7
4|Стадион|1|11
5|Технопарк|1|15
6|Речной порт|2|2
7|Набережная|2|9
8|Улица Гончаров|2|6
9|Северный рынок|2|8
10|Депо|2|\N
11|Липовая аллея|3|12
12|Больница|3|14
13|Затон|3|17
14|Старая мельница|3|\N
EOF
```

Описание соседа и его загрузка:

```sql
-- tram/tram.sql
-- Трамваи Ольховска: чужой набор, взят с портала города как есть. Имена таблиц выбирали не мы.
CREATE TABLE line (
    id integer PRIMARY KEY,
    name text NOT NULL
);
COMMENT ON TABLE line IS 'Маршруты';

CREATE TABLE station (
    id integer PRIMARY KEY,
    name text NOT NULL,
    line_id integer NOT NULL REFERENCES line (id),
    bike_station_id integer
);
COMMENT ON TABLE station IS 'Остановки';
COMMENT ON COLUMN station.bike_station_id IS 'Номер станции велопроката рядом; пусто — рядом нет';
```

```sql
-- tram/load.psql
-- Трамваи — туда, куда смотрит search_path. Одной транзакцией, как и велопрокат.
\set ON_ERROR_STOP 1
SET client_encoding = 'UTF8';
BEGIN;
\ir tram.sql
\copy line FROM 'tram/line.tsv' WITH (FORMAT text, HEADER true)
\copy station FROM 'tram/station.tsv' WITH (FORMAT text, HEADER true)
COMMIT;
```

`tram/SOURCE.md`:

```markdown
# tram — трамваи Ольховска

Набор-сосед для примера: маршруты и остановки, снимок 2026-12-01. Город, маршруты и портал — выдуманные.

Источник — «Трамвайные остановки», портал открытых данных Ольховска, https://opendata.example.org/olkhovsk/tram;
лицензия CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Данные не изменены.
```

Общая база и связь:

```sql
-- schema/base.psql
-- Два набора в одной базе: у каждого своя схема, поверх — связи между ними.
--
--   createdb olkhovsk
--   psql -q -d olkhovsk -v out=out -v profile=small -f schema/base.psql
--
-- Запуск из корня проекта; out — папка выпуска velo, проверенная tools/check_release.py.
\set ON_ERROR_STOP 1
CREATE SCHEMA velo;
CREATE SCHEMA tram;

-- имя без схемы Postgres создаёт и ищет там, куда смотрит search_path: load.psql о соседях не знает
SET search_path = velo;
\ir load.psql
SET search_path = tram;
\ir ../tram/load.psql
RESET search_path;

-- что лежит в базе — на самих схемах: \dn+
\set velo 'velo-data-v2, ':profile
COMMENT ON SCHEMA velo IS :'velo';
COMMENT ON SCHEMA tram IS 'tram, снимок 2026-12-01';

\ir links.sql
\echo 'Общая база готова.'
```

```sql
-- schema/links.sql
-- Связи между наборами. Отдельным файлом: набор перевыпустят и положат заново — связи вернёт этот же файл.
-- NOT VALID: новые строки проверяются, а прежние нет — на портале есть номер, которого у проката пока нет.
ALTER TABLE tram.station
    ADD CONSTRAINT x_tram_station_bike_station_id__velo_station
    FOREIGN KEY (bike_station_id) REFERENCES velo.station (id) NOT VALID;
```

Правило для git, чтобы он на Windows не менял концы строк:

```
# .gitattributes — дописать в конец
# Чужой набор: его файлы не правят ни мы, ни git.
tram/* text eol=lf
```

Тест:

```java
// src/test/java/example/velo/schema/BaseFilesTest.java
package example.velo.schema;

import example.velo.passport.Passport;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.regex.MatchResult;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/** Файлы общей базы написаны руками; тест держит их вместе с описанием велопроката и с чужой схемой. */
class BaseFilesTest {
    private static final Pattern LINK = Pattern.compile(
            "ALTER TABLE (\\w+)\\.(\\w+)\\s+ADD CONSTRAINT (\\w+)\\s+FOREIGN KEY \\((\\w+)\\)"
                    + " REFERENCES velo\\.(\\w+) \\(id\\)");

    private static String text(String first, String... more) throws IOException {
        return Files.readString(Path.of(first, more));
    }

    private static List<MatchResult> links() throws IOException {
        List<MatchResult> found = LINK.matcher(text("schema", "links.sql")).results().toList();
        assertThat(found).as("связей в links.sql").isNotEmpty();
        return found;
    }

    /** Связь ведёт в таблицу, которая у велопроката есть, и типы с двух сторон одни. */
    @Test
    void linkPointsToARealTableOfTheSameType() throws IOException {
        for (MatchResult link : links()) {
            Table<?> target = VeloSchema.tables().stream()
                    .filter(t -> t.name().equals(link.group(5))).findFirst().orElseThrow();
            String type = target.columns().getFirst().type().sql();

            assertThat(text("tram", "tram.sql")).contains("CREATE TABLE " + link.group(2) + " (")
                    .contains("    " + link.group(4) + " " + type);
        }
    }

    /** Имя длиннее 63 байт Postgres обрежет, и два длинных могут стать одним. */
    @Test
    void linkNameFits() throws IOException {
        for (MatchResult link : links()) {
            assertThat(link.group(3).getBytes(StandardCharsets.UTF_8)).hasSizeLessThanOrEqualTo(63);
            assertThat(link.group(3)).isEqualTo("x_%s_%s_%s__velo_%s".formatted(
                    link.group(1), link.group(2), link.group(4), link.group(5)));
        }
    }

    /** Перед каждым набором — его схема: перепутай, и таблицы соседа лягут в чужую. */
    @Test
    void everySetGoesToItsOwnSchema() throws IOException {
        assertThat(text("schema", "base.psql"))
                .containsSubsequence("CREATE SCHEMA velo;", "CREATE SCHEMA tram;")
                .contains("SET search_path = velo;\n\\ir load.psql\n")
                .contains("SET search_path = tram;\n\\ir ../tram/load.psql\n")
                .containsSubsequence("\\ir ../tram/load.psql", "\\ir links.sql");
    }

    /** На схеме написана та же версия, что в паспорте набора. */
    @Test
    void schemaIsSignedWithTheVersion() throws IOException {
        String version = Passport.read(Path.of(Passport.FILE)).get("version");

        assertThat(text("schema", "base.psql")).contains("\\set velo '" + version + ", ':profile");
    }

    /** Заголовки чужих файлов — столбцы чужих таблиц, в том же порядке. */
    @Test
    void neighbourFilesMatchTheirTables() throws IOException {
        for (String table : List.of("line", "station")) {
            String body = text("tram", "tram.sql")
                    .split("CREATE TABLE " + table + " \\(\n")[1].split("\n\\);")[0]; // между скобками
            List<String> columns = body.lines().map(l -> l.strip().split(" ")[0]).toList();

            assertThat(text("tram", table + ".tsv").lines().findFirst())
                    .hasValue(String.join("\t", columns));
        }
    }
}
```
