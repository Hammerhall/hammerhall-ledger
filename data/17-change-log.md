# Журнал изменений: копия базы без ночной перезаливки

> «Когда данные меняются» · статья 17 · читать минут 25
>
> **Для кого.** У тебя есть база и её копия, и копия отстаёт или врёт. Чтобы
> повторить, нужны JDK 25, Maven, Python 3, `velo` после
> [статьи 16](https://hammerhall.io/ledger/data/16-history),
> Postgres 16 или новее вместе с `contrib` (в Ubuntu и в образе Docker
> он уже есть) и право перезапустить сервер.
>
> **Что будет.** Журнал, в который Postgres и так пишет каждую правку:
> откроем его и прочтём. Копия, которая догоняет базу сама. И две поломки,
> о которых никто не скажет: закладку поставили поздно и закладку забыли.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем копии журнал

Отчёты велопроката считают по копии базы, чтобы тяжёлый запрос не мешал
выдавать велосипеды. Утром выручка в базе и в копии разошлась на 84 рубля
80 копеек. Поездок в обеих поровну, 111 632: ночью в копию долили новые, всё
по плану. А накануне днём поездке номер 2 исправили цену: было 284,80,
стало 200. Новой строки от этого не появилось, и доливать было нечего.

Прокат выдуман: его базу собирает `velo`, генератор данных для этих статей,
и она уже загружена. Велопроката в `hammerhall-data` нет — это пример для
статьи.

Можно каждую ночь заливать копию заново, целиком. Тогда цена приедет.
Но копия всегда будет вчерашней, а везти придётся всю базу: 119 тысяч строк
ради шестидесяти, которых коснулся один день.

Если ты пришёл за одним ответом, вот он:

1. Postgres сам записывает каждую правку в журнал, и его можно читать
   снаружи.
2. Поставь в журнале закладку в ту минуту, когда снята копия. Закладка
   называется слотом.
3. Подпиши копию на журнал с этой закладки. Всё, что поменяли позже, она
   повторит сама.
4. Сверяй копию по содержимому. Число строк сходится и у неверной.

Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Две базы и сверка

### Две одинаковые базы

Возьми файлы из «Примера целиком» и положи их в `velo`. Собери полный
выпуск, профиль `full`: в маленьком на следующий день не попало ни одной
поездки. Проверь и загрузи в две базы, `velo` и `velo_copy`:

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv
dropdb --if-exists velo
dropdb --if-exists velo_copy
for b in velo velo_copy; do
    createdb $b
    psql -q -d $b -v out=out -v profile=full -f schema/load.psql
done
```

В сборке 179 тестов, все зелёные. Каждая загрузка кончается строкой
«База готова.».

Базы с такими именами могли остаться от прошлых статей, и `dropdb` удалит их
без вопросов. Держишь под ними своё — возьми другие.

Дальше понадобится суперпользователь: менять настройки сервера остальным
не дают. В Docker это `postgres`, под ним ты и входишь. На Ubuntu дай это
право себе: `sudo -u postgres psql -c "ALTER ROLE $USER SUPERUSER"`.

### Число строк обманет

Повторим беду. Исправь цену в базе, копию не трогай и спроси обе:

```bash
psql -d velo -c "UPDATE ride SET price = 200 WHERE id = 2"
for b in velo velo_copy; do psql -d $b -Atc "SELECT count(*), sum(price) FROM ride"; done
```

```
UPDATE 1
111632|26407371.05
111632|26407455.85
```

Строк поровну, выручка разная. Но и сумма денег видит только деньги:
поменяй поездке станцию, и выручка сойдётся.

Нужна сверка, которой всё равно, что поменяли. Она уже была
в [статье 5](https://hammerhall.io/ledger/data/5-content-not-bytes): сумма
содержимого, одно короткое число на всю таблицу. Там её считали по файлу,
вместе со строкой заголовка. В базе заголовка нет, и числа будут другие.
Считает их скрипт `tools/db_sums.sh`:

```bash
for t in station bike rider ride home; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

`COPY` здесь работает в обратную сторону: не загружает таблицу, а печатает
её. Программа `sha256sum` считает сумму напечатанного, а глазу хватит первых
шестнадцати знаков.

⚠️ Без `ORDER BY id` сверка врала бы. Таблица не помнит порядка строк,
и исправленную строку Postgres кладёт на новое место. Мы проверили: цену
исправили и вернули обратно, строки в базах те же, а суммы без сортировки
вышли разные.

Сравни базы:

```bash
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'копия — та же'
```

```
4c4
< ride      111632  ea98cafc8975d604…
---
> ride      111632  efac2182b01353dc…
```

`diff` печатает только то, что разошлось: сверху строка из `velo`, снизу —
из копии. Виновата одна таблица. Верни цену на место:

```bash
psql -q -d velo -c "UPDATE ride SET price = 284.80 WHERE id = 2"
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'копия — та же'
```

```
копия — та же
```

Слабое место скрипта — список таблиц в первой строке. Забудь в нём `home`,
и копия без единой приписки сойдёт за верную. Поэтому список сверяет
со схемой тест `LoadFileTest`.

### Следующий день

«Сегодня» у набора — 1 декабря 2026 года. Что случилось за этот день, знает
генератор. Новый класс `NextDay` собирает набор дважды, на утро и на вечер:

```java
VeloData morning = VeloData.generate(Main.SEED, Period.VELO.withNow(day), profile);
VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(day.plusDays(1)), profile);
List<Home> moves = tail(evening.homes(), morning.homes());
```

Номера выданы в порядке времени
([статья 6](https://hammerhall.io/ledger/data/6-stable-ids)), поэтому всё
новое стоит в хвосте каждой таблицы. Хвост `NextDay` записывает командами
SQL:

```bash
java -cp target/classes example.velo.change.NextDay target/day.sql full
head -5 target/day.sql
```

```
-- 2026-12-01, full: переводов 6, клиентов 15, поездок 33
BEGIN;
UPDATE home SET valid_to = '2026-12-01' WHERE id = 27;
INSERT INTO home VALUES ('295', '27', '14', '2026-12-01', NULL);
COMMIT;
```

Таблица `home` хранит приписки: за какой станцией и с какого по какой день
числится велосипед. Перевод на другую станцию — это две команды
в одной транзакции: старую запись закрыть, новую открыть
([статья 16](https://hammerhall.io/ledger/data/16-history)). Запомни эти
строки, в журнале встретим их снова. Сам день пока не проигрывай.

---

## Часть 2. Журнал и закладка

### Что сервер и так записывает

Прежде чем менять файлы таблиц, Postgres записывает правку в **журнал
сервера** (WAL, write-ahead log). Упадёт сервер — после запуска он
перечитает журнал и вернёт всё, что успел подтвердить. С логом его
не путай: лог пишут для людей, а журнал сервер ведёт для себя.

Человеку этот журнал не прочесть: в нём байты. Но Postgres умеет перевести
его обратно в правки таблиц, «в `home` появилась такая строка». Это
**логическое декодирование**. Попробуй включить его:

```bash
psql -d velo -c "SELECT pg_create_logical_replication_slot('look', 'test_decoding')"
```

```
ERROR:  logical decoding requires wal_level >= logical
```

По умолчанию сервер пишет в журнал только то, что нужно ему самому.
Для перевода нужно чуть больше, и об этом просит настройка `wal_level`.
Вывод здесь от PostgreSQL 16, с 17-й версии имена настроек в ошибках
стоят в кавычках. В 19-й ошибки не будет: перевод включится сам, с первой
закладкой. Удали её, `SELECT pg_drop_replication_slot('look')`, и дальше иди
по статье:

```bash
psql -d velo -c "ALTER SYSTEM SET wal_level = logical"
```

Команда записала настройку, но подействует она после перезапуска. На Ubuntu
он выглядит так:

```bash
sudo systemctl restart postgresql
psql -d velo -Atc "SHOW wal_level"
```

```
logical
```

Перезапуск оборвёт всех, кто подключён. Поэтому в живой базе настройку
включают заранее, а не в день, когда понадобилась копия.

В Docker её дописывают в конец команды запуска:
`postgres:17-alpine -c wal_level=logical`.

### Закладка

**Слот** (replication slot) — закладка в журнале. Сервер помнит, докуда
дочитал читатель, и в следующий раз отдаёт правки с этого места. Закладок
может быть несколько, у каждого читателя своя.

Посмотрим на журнал глазами, в отдельной базе `look`. Поставим в ней
закладку и проиграем первый перевод:

```bash
createdb -T velo look
psql -d look -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('look', 'test_decoding')"
head -5 target/day.sql | psql -q -d look
```

```
look
```

Флаг `-T` копирует готовую базу внутри сервера. Команда откажет, если
к `velo` кто-то подключён, поэтому закрой открытые окна `psql`.
`test_decoding` — модуль вывода: он решает, каким текстом печатать правки.
Этот сделан для примера и идёт в поставке Postgres.

Читают журнал функцией, у неё длинный список настроек. Спрячь запрос
в переменную, он понадобится ещё раз:

```bash
SEE="SELECT data FROM pg_logical_slot_get_changes('look', NULL, NULL,
    'include-xids', '0', 'skip-empty-xacts', '1')"
psql -d look -Atc "$SEE"
```

```
BEGIN
table public.home: UPDATE: id[bigint]:27 bike_id[bigint]:27 station_id[integer]:6
    valid_from[date]:'2025-10-01' valid_to[date]:'2026-12-01'
table public.home: INSERT: id[bigint]:295 bike_id[bigint]:27 station_id[integer]:14
    valid_from[date]:'2026-12-01' valid_to[date]:null
COMMIT
```

Длинные строки мы перенесли. Два `NULL` в запросе значат «читай до конца»,
остальные слова убирают номера транзакций и пустые транзакции.

Это тот же перевод из `day.sql`: тот же порядок, та же транзакция. Поэтому
у читателя велосипед ни на миг не останется без станции и не окажется
на двух сразу.

Выполни последнюю команду ещё раз, и она не напечатает ничего. Функция
не только прочла правки, но и передвинула закладку. Посмотреть и не сдвинуть
умеет её соседка, `pg_logical_slot_peek_changes`.

### Чего в журнале не видно

Начни удалять запись и передумай:

```bash
psql -d look -c "BEGIN" -c "DELETE FROM home WHERE id = 1" -c "ROLLBACK"
psql -d look -Atc "$SEE"
```

```
BEGIN
DELETE 1
ROLLBACK
```

Это ответила база, а журнал промолчал: отменённую транзакцию читателю
не показывают.

Не видно и того, что было раньше. Взгляни ещё раз на `UPDATE` из перевода:
конец приписки теперь 1 декабря, а что стояло там до правки, не сказано.
Об удалённой строке по умолчанию известно и того меньше. Удали две записи,
а между ними попроси журнал рассказывать подробнее:

```bash
psql -q -d look -c "DELETE FROM home WHERE id = 295"
psql -q -d look -c "ALTER TABLE home REPLICA IDENTITY FULL"
psql -q -d look -c "DELETE FROM home WHERE id = 27"
psql -d look -Atc "$SEE"
```

```
BEGIN
table public.home: DELETE: id[bigint]:295
COMMIT
BEGIN
table public.home: DELETE: id[bigint]:27 bike_id[bigint]:27 station_id[integer]:6
    valid_from[date]:'2025-10-01' valid_to[date]:'2026-12-01'
COMMIT
```

**Replica identity** — признак, по которому читатель узнаёт строку, когда её
поменяли или удалили. По умолчанию это первичный ключ, и копии его хватает:
ей нужно только найти строку у себя. Слово `FULL` кладёт в журнал всю
прежнюю строку. Оно нужно тому, кто спрашивает «а что было», и платят
за него местом в журнале.

### Журнал — не история

В статье 16 прошлое хранила таблица `home`. Журнал её не заменит:

| | таблица `home` | журнал |
|---|---|---|
| на что отвечает | где велосипед числился в июле | что поменяли и в каком порядке |
| кто ведёт | ты, по правилам проката | сервер, сам |
| сколько живёт | пока цела таблица | пока не прочли |

База `look` больше не нужна:

```bash
dropdb look
```

Закладка принадлежит базе и удалилась вместе с ней. Почему её нельзя
оставить, покажет часть 4.

---

## Часть 3. Копия догоняет базу

### Закладка, день, подписка

Повторять правки руками не придётся. В Postgres для этого есть
**логическая репликация**, и состоит она из двух частей.
**Публикация** живёт в источнике и называет таблицы, чьи правки он отдаёт.
**Подписка** живёт в копии: она знает адрес источника, читает журнал
и повторяет правки у себя.

Базы сейчас одинаковы. Объяви публикацию и поставь закладку:

```bash
psql -d velo -c "CREATE PUBLICATION velo FOR ALL TABLES"
psql -d velo -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('velo_copy', 'pgoutput')"
```

```
CREATE PUBLICATION
velo_copy
```

`pgoutput` — тоже модуль вывода, но для подписки, а не для глаз. Порядок
этих команд важен. Мы попробовали наоборот: закладка, новая строка, и только
потом публикация. Подписка встала с ошибкой `publication … does not exist`.
С 18-й версии хуже: ошибки нет, но и той строки в копии нет. В логе — одно
предупреждение.

Теперь проиграй день, только в `velo`, и сверь:

```bash
psql -q -d velo -f target/day.sql
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'копия — та же'
```

```
3,5c3,5
< rider       6890  3640049048489deb…
< ride      111665  c795010105253e76…
< home         300  fbaf3f23067b577b…
---
> rider       6875  2996fd73471678d5…
> ride      111632  efac2182b01353dc…
> home         294  a48088c812f5dc98…
```

Копия отстала на день. Сколько журнала её ждёт, скажет сервер:

```bash
SLOTS="SELECT slot_name, active,
    pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), confirmed_flush_lsn)) AS behind
    FROM pg_replication_slots"
psql -d velo -c "$SLOTS"
```

```
 slot_name | active | behind
-----------+--------+--------
 velo_copy | f      | 313 kB
(1 row)
```

`active` — читает ли кто-нибудь сейчас, `behind` — сколько записано после
закладки. У тебя число будет немного другим. Подпиши копию:

```bash
psql -d velo_copy -c "CREATE SUBSCRIPTION velo_copy CONNECTION 'dbname=velo' PUBLICATION velo
    WITH (slot_name = 'velo_copy', create_slot = false, copy_data = false)"
sleep 2
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'копия — та же'
```

```
CREATE SUBSCRIPTION
копия — та же
```

День доехал целиком, все 54 транзакции, и ни одной старой строки мы заново
не везли. Подписались мы позже дня, но закладка стояла раньше, и сервер
отдал всё, что записано после неё.

Что значат слова в команде:

* `CONNECTION` — адрес источника. По нему стучится сам сервер, а не `psql`,
  и о переменных твоего терминала он не знает. Источник здесь на том же
  сервере, поэтому хватило имени базы. Если порт не 5432, допиши `port=…`;
* `copy_data = false` — строки в копии уже есть, везти их не надо;
* `create_slot = false` — закладка уже стоит.

⚠️ Когда источник и копия на одном сервере, закладку ставь сам, как здесь.
Доверишь её подписке — команда зависнет. Об этом предупреждает
документация. Мы попробовали: за пять секунд ответа не было.

🔑 Снимок базы плюс журнал с того же места дают то же, что новая полная
загрузка. Весь приём держится на словах «с того же места».

### Закладку поставили поздно

Поменяем порядок. В `velo` день уже прошёл. Загрузи третью базу из того же
выпуска, поставь закладку сейчас и подпишись:

```bash
createdb late
psql -q -d late -v out=out -v profile=full -f schema/load.psql
psql -d velo -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('late', 'pgoutput')"
psql -d late -c "CREATE SUBSCRIPTION late CONNECTION 'dbname=velo' PUBLICATION velo
    WITH (slot_name = 'late', create_slot = false, copy_data = false)"
```

```
…
База готова.
late
CREATE SUBSCRIPTION
```

Работает ли подписка? Исправь ту самую цену ещё раз и спроси все три базы:

```bash
psql -d velo -c "UPDATE ride SET price = 200 WHERE id = 2"
sleep 2
for b in velo velo_copy late; do psql -d $b -Atc "SELECT price FROM ride WHERE id = 2"; done
```

```
UPDATE 1
200.00
200.00
200.00
```

Правка доехала до обеих. Осталось сверить `late` целиком:

```bash
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh late) && echo 'копия — та же'
```

```
3,5c3,5
< rider       6890  3640049048489deb…
< ride      111665  82c48d589f8f06c4…
< home         300  fbaf3f23067b577b…
---
> rider       6875  2996fd73471678d5…
> ride      111632  ea98cafc8975d604…
> home         294  a48088c812f5dc98…
```

Первого декабря в этой копии нет: ни клиентов, ни поездок, ни переводов.

⚠️ Подписка при этом включена, свежие правки приходят, в логе ни одной
ошибки. Сервер отдаёт всё, что записано после закладки, а день был раньше
неё. Сам он не доедет никогда. Увидеть это можно только сверкой
содержимого.

Убери третью базу:

```bash
psql -d late -c "DROP SUBSCRIPTION late"
dropdb late
```

```
NOTICE:  dropped replication slot "late" on publisher
DROP SUBSCRIPTION
```

Вместе с подпиской снята и её закладка в источнике.

### Если базу не остановить

У нас всё сошлось, потому что в минуту закладки базы были одинаковы.
В живой базе такой минуты нет: пока снимают копию, в источник продолжают
писать. Но новый слот умеет отдать снимок базы ровно на своё начало,
и подписка этим пользуется. Когда источник и копия на разных серверах,
хватает одной команды без `WITH`:

```sql
CREATE SUBSCRIPTION velo_copy CONNECTION 'host=… dbname=velo user=…' PUBLICATION velo;
```

Она сама поставит закладку, перевезёт то, что уже есть, и пойдёт дальше
по журналу. Таблицы в копии создай заранее, пустыми. Мы проверили это
на двух серверах одной машины: правили цены до команды, во время неё
и после. Суммы сошлись.

### Как это в `hammerhall-data`

Копию за нас ведёт Postgres. Но журнал читают и другие программы: поиск,
хранилище отчётов, соседний сервис. Приём называется **CDC** (change data
capture), «поймать изменение». Правка приходит к ним отдельным событием.
Обёртку для события часто берут ту же, что у Debezium, программы, которая
читает журналы баз и раздаёт изменения:

* `op` — что сделали: `c` — создали, `u` — изменили, `d` — удалили,
  `r` — прочли из снимка;
* `before` и `after` — строка до правки и после.

В `hammerhall-data` журналы изменений лежат в такой же обёртке. Описана она
[в одном месте](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/cdc/Cdc.java#L63-L68)
для всех наборов сразу, и столбец `before` объяснён так:

```java
// фрагмент: hammerhall-data, Cdc.java
.col("before", JSON, "Строка до изменения: при REPLICA IDENTITY FULL — вся, при DEFAULT — только ключ; "
        + "у c и r — NULL").nullable()
```

До чужой программы событие может дойти дважды и не по порядку. Что тогда
делать, решает читатель журнала. У нашей копии этой заботы нет: правки
в неё вносит сам Postgres, в том порядке, в каком их подтвердил источник.

---

## Часть 4. Чем платим

### Забытая закладка

Пока закладка стоит, сервер не удаляет журнал после неё: вдруг читатель
вернётся. Жив ли читатель, слот не знает. Выключи подписку и дважды
перепиши таблицу поездок, ничего в ней не меняя:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy DISABLE"
psql -d velo -c "UPDATE ride SET price = price" -c "UPDATE ride SET price = price"
psql -d velo -c "$SLOTS"
```

```
ALTER SUBSCRIPTION
UPDATE 111665
UPDATE 111665
 slot_name | active | behind
-----------+--------+--------
 velo_copy | f      | 69 MB
(1 row)
```

Ни одной новой строки, а журнала накопилось около 70 мегабайт. Включи
подписку, и через несколько секунд копия всё догонит:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy ENABLE"
sleep 10
psql -d velo -c "$SLOTS"
```

```
ALTER SUBSCRIPTION
 slot_name | active | behind
-----------+--------+---------
 velo_copy | t      | 0 bytes
(1 row)
```

🔴 А если включать уже некому? Копию удалили вместе с её сервером, закладка
осталась. Журнал копится, пока на диске есть место, и страдает не копия,
а источник. Ушёл читатель — удали его закладку:
`SELECT pg_drop_replication_slot('имя')`.

Предел ставит настройка `max_slot_wal_keep_size`. По умолчанию его нет.
Поставишь — и сервер пожертвует копией, а не диском. Мы дали закладке 32 МБ
и записали больше. В логе копии:

```
ERROR:  can no longer get changes from replication slot "velo_copy"
```

С 18-й версии — `can no longer access`. Такую копию загружают заново.

### Строки едут, таблицы — нет

В журнал для копии попадают строки. Команды `CREATE TABLE` и `ALTER TABLE`
туда не попадают, их повторяют руками. Вот что из этого выходит:

| что сделали | что выходит |
|---|---|
| столбец `phone` добавили только в источник | в логе `… "public.rider" is missing replicated column: "phone"`; добавь его в копию, и она догонит сама |
| в копию вписали клиента руками, и приехал его номер | `duplicate key value violates unique constraint "rider_pkey"`, с 18-й версии — `conflict=insert_exists`; копия ждёт, пока лишнего не уберут |
| в источнике завели таблицу без первичного ключа | `UPDATE` отказывает сам источник: `cannot update table "note" because it does not have a replica identity…` |

Отсюда порядок: новый столбец — сначала в копию, потом в источник. А в копию
руками не пишут вовсе.

Все три поломки громкие. С новой таблицей бывает тихая. Заведи
таблицу, как надо, сначала в копии, потом в источнике, и впиши строку:

```bash
for b in velo_copy velo; do
    psql -q -d $b -c "CREATE TABLE note (id int PRIMARY KEY, body text)"
done
psql -q -d velo -c "INSERT INTO note VALUES (1, 'замок у Технопарка заедает')"
sleep 2
psql -d velo_copy -Atc "SELECT count(*) FROM note"
```

```
0
```

⚠️ Строка не приехала, и ошибки снова нет. Публикация `FOR ALL TABLES` берёт
и будущие таблицы, а подписка помнит список на день, когда её создали.
Попроси её перечитать:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy REFRESH PUBLICATION"
sleep 5
psql -d velo_copy -Atc "SELECT count(*) FROM note"
```

```
ALTER SUBSCRIPTION
1
```

Наша сверка тоже промолчала бы: таблицы `note` в её списке нет. В `velo`
новую таблицу добавляют в `VeloSchema`, и `LoadFileTest` краснеет, пока её
не впишут в скрипт.

⚠️ Внешние ключи у приехавших строк копия не проверяет: для неё это уже
сделал источник. Удали в копии клиента руками, и его новая поездка ляжет
в таблицу без единого слова.

### Когда хватит перезаливки

| | залить заново | журнал |
|---|---|---|
| копия отстаёт | на день | на секунды |
| едет | вся база | только правки |
| поменялась схема | приедет сама | повторяешь руками |
| копия пропала | источник не заметит | у источника копится журнал |
| чем проверить | суммой содержимого | суммой содержимого |

База мала, а отчёт нужен раз в сутки — оставь перезаливку. За журналом
придётся следить.

### Убери за собой

```bash
psql -d velo_copy -c "DROP SUBSCRIPTION velo_copy"
psql -d velo -c "DROP PUBLICATION velo"
psql -d velo -Atc "SELECT count(*) FROM pg_replication_slots"
```

```
NOTICE:  dropped replication slot "velo_copy" on publisher
DROP SUBSCRIPTION
DROP PUBLICATION
0
```

Ноль в конце: закладок не осталось. Базы удалит
`dropdb velo && dropdb velo_copy`, а настройку вернут
`ALTER SYSTEM RESET wal_level` и перезапуск.

⚠️ Верни её при живой закладке, и сервер не запустится. Причину он напишет
в лог:

```
FATAL:  logical replication slot "x" exists, but wal_level < logical
```

PostgreSQL 19 запустится: закладке там хватает и настройки по умолчанию.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Число строк в базе и в копии совпало. Что могло разойтись и чем это
   поймать?
2. Почему `db_sums.sh` сортирует строки, хотя в обеих таблицах они одни
   и те же?
3. Закладку поставили утром, а подписались вечером. Чего не хватит копии?
   А если наоборот: день прошёл, и только потом закладка?
4. Подписка включена, новая цена доехала за секунду. Докажет ли это,
   что копия полная?
5. Почему закрытие старой приписки и новая приписка дойдут до копии
   вместе, а не по одной?
6. Копию удалили, а через неделю на источнике кончилось место. Что забыли
   сделать?
7. Клиентам понадобился новый столбец. Куда его добавить сначала, в базу
   или в копию, и почему?
8. Таблицу завели и в базе, и в копии, а в копии она пустая. Ошибок нет.
   Чего не хватает подписке?

---

## Что дальше

Пока в базе жил один набор. А на портале города, откуда взяты станции
проката, лежат и трамваи, и у них своя таблица `station`.
[Статья 18 «Одна база на несколько наборов»](https://hammerhall.io/ledger/data/18-one-database):
как поселить их рядом и связать.

## Первоисточники

* [PostgreSQL: Logical Decoding Concepts](https://www.postgresql.org/docs/current/logicaldecoding-explanation.html) —
  что такое слот, что он помнит и почему ненужный надо удалить;
* [PostgreSQL: CREATE SUBSCRIPTION](https://www.postgresql.org/docs/current/sql-createsubscription.html) —
  `copy_data`, `create_slot` и почему на одном сервере команда зависает;
* [PostgreSQL: Logical Replication Restrictions](https://www.postgresql.org/docs/current/logical-replication-restrictions.html) —
  чего репликация не везёт;
* [PostgreSQL: Conflicts](https://www.postgresql.org/docs/current/logical-replication-conflicts.html) —
  на чём копия останавливается и как её продолжить;
* [Debezium: PostgreSQL connector](https://debezium.io/documentation/reference/stable/connectors/postgresql.html) —
  из чего состоит событие и что значат буквы в `op`.

---

## Пример целиком

Это песочница `velo` после статьи 17. Нужны JDK 25, Maven, Python 3, `gzip`
и Postgres 16 или новее вместе с `contrib`. Команды прогнаны на Linux
с PostgreSQL 16.15 и 17.12, а те, что для базы, — ещё и на Windows,
в Docker, образ `postgres:17-alpine`. Остальные файлы —
из [статей 1–16](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются. Новых файлов три, а в `LoadFileTest` прибавилась одна проверка.

День проката командами SQL:

```java
// src/main/java/example/velo/change/NextDay.java
package example.velo.change;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Следующий день проката — командами SQL, в том порядке, в каком он шёл: переводы велосипедов, новые клиенты,
 * поездки. Запуск: {@code java -cp target/classes example.velo.change.NextDay ФАЙЛ [small|medium|full]}
 */
public final class NextDay {
    private NextDay() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("запуск: … example.velo.change.NextDay ФАЙЛ [small|medium|full]");
            System.exit(2);
        }
        Profile profile = args.length > 1 ? Profile.parse(args[1]) : Profile.SMALL;
        Files.writeString(Path.of(args[0]), script(profile, Period.VELO.now()));
    }

    /**
     * Всё, чем набор прибавился за день. Искать разницу не нужно: номера выданы в порядке времени, поэтому
     * новое — хвост каждой таблицы.
     */
    public static String script(Profile profile, LocalDate day) {
        VeloData morning = VeloData.generate(Main.SEED, Period.VELO.withNow(day), profile);
        VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(day.plusDays(1)), profile);
        List<Home> moves = tail(evening.homes(), morning.homes());
        List<Rider> riders = tail(evening.riders(), morning.riders());
        List<Ride> rides = tail(evening.rides(), morning.rides());

        Map<Long, Home> open = new HashMap<>(); // велосипед → запись, которая утром была без конца
        for (Home h : morning.homes()) if (h.to() == null) open.put(h.bikeId(), h);

        StringBuilder sql = new StringBuilder("-- %s, %s: переводов %d, клиентов %d, поездок %d%n".formatted(
                day, profile.code(), moves.size(), riders.size(), rides.size()));
        for (Home h : moves) {
            // закрыть и открыть — одно событие, поэтому одна транзакция
            sql.append("BEGIN;\nUPDATE home SET valid_to = '").append(h.from()).append("' WHERE id = ")
                    .append(open.get(h.bikeId()).id()).append(";\n");
            sql.append(insert(VeloSchema.HOME, h)).append("COMMIT;\n");
        }
        for (Rider r : riders) sql.append(insert(VeloSchema.RIDER, r)); // команда без BEGIN — сама транзакция
        for (Ride r : rides) sql.append(insert(VeloSchema.RIDE, r));
        return sql.toString();
    }

    private static <T> List<T> tail(List<T> evening, List<T> morning) {
        return evening.subList(morning.size(), evening.size());
    }

    /** {@code INSERT} из строки файла: значения те же, что ушли бы в выпуск. */
    static <T> String insert(Table<T> table, T row) {
        return Arrays.stream(table.line(row).split("\t"))
                .map(v -> v.equals("\\N") ? "NULL" : "'" + v.replace("'", "''") + "'")
                .collect(Collectors.joining(", ", "INSERT INTO " + table.name() + " VALUES (", ");\n"));
    }
}
```

Сверка баз:

```bash
#!/usr/bin/env bash
# tools/db_sums.sh
# Суммы таблиц в базе: сколько строк и sha256 содержимого по порядку номеров. Те же строки — та же сумма,
# в какой бы базе они ни лежали. Запуск: bash tools/db_sums.sh БАЗА
set -euo pipefail
export PGTZ=UTC PGCLIENTENCODING=UTF8          # иначе моменты и кириллица зависели бы от настроек машины
for t in station bike rider ride home; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Тесты:

```java
// src/test/java/example/velo/change/NextDayTest.java
package example.velo.change;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Home;
import example.velo.model.Rider;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class NextDayTest {
    private static final LocalDate DAY = Period.VELO.now();
    private static final List<String> FULL = NextDay.script(Profile.FULL, DAY).lines().toList();

    private static long count(String start) {
        return FULL.stream().filter(l -> l.startsWith(start)).count();
    }

    /** Команд ровно столько, на сколько строк подрастёт набор, если собрать его завтра. */
    @Test
    void dayIsTheTailOfTomorrowsRelease() {
        VeloData morning = VeloData.generate(Main.SEED, Period.VELO, Profile.FULL);
        VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(DAY.plusDays(1)), Profile.FULL);

        assertThat(count("INSERT INTO ride ")).isEqualTo(evening.rides().size() - morning.rides().size());
        assertThat(count("INSERT INTO rider ")).isEqualTo(evening.riders().size() - morning.riders().size());
        assertThat(count("INSERT INTO home ")).isEqualTo(evening.homes().size() - morning.homes().size());
        assertThat(FULL).endsWith(NextDay.insert(VeloSchema.RIDE, evening.rides().getLast()).strip());
    }

    /** Перевод — две команды в одной транзакции: ни мгновения без станции и ни мгновения на двух. */
    @Test
    void moveIsOneTransaction() {
        assertThat(count("UPDATE home ")).isPositive().isEqualTo(count("INSERT INTO home "));
        for (int i = 0; i < FULL.size(); i++) {
            if (!FULL.get(i).startsWith("UPDATE home ")) continue;
            assertThat(FULL.get(i - 1)).isEqualTo("BEGIN;");
            assertThat(FULL.get(i + 1)).startsWith("INSERT INTO home ");
            assertThat(FULL.get(i + 2)).isEqualTo("COMMIT;");
        }
    }

    @Test
    void missingValueAndQuoteAreWrittenAsSqlWantsThem() {
        assertThat(NextDay.insert(VeloSchema.HOME, new Home(295, 12, 15, DAY, null)))
                .isEqualTo("INSERT INTO home VALUES ('295', '12', '15', '2026-12-01', NULL);\n");
        assertThat(NextDay.insert(VeloSchema.RIDER, new Rider(1, "Д'Обод", DAY)))
                .isEqualTo("INSERT INTO rider VALUES ('1', 'Д''Обод', '2026-12-01');\n");
    }
}
```

```java
// src/test/java/example/velo/schema/LoadFileTest.java
package example.velo.schema;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/** Файл загрузки написан руками, поэтому тест держит его вместе с описанием схемы. */
class LoadFileTest {
    private static final List<String> TABLES = VeloSchema.tables().stream().map(Table::name).toList();

    private static List<String> found(String regex) throws IOException {
        String text = Files.readString(Path.of("schema", "load.psql"));
        return Pattern.compile(regex, Pattern.MULTILINE).matcher(text).results()
                .map(m -> m.group(1)).toList();
    }

    /** Все таблицы, каждая из своего файла, цели ссылок — раньше: порядок тот же, что в схеме. */
    @Test
    void everyTableIsLoadedInSchemaOrder() throws IOException {
        // \1 — «то же слово, что в первых скобках»: таблица и файл обязаны совпасть
        assertThat(found("^\\\\copy (\\w+) FROM PROGRAM 'gzip -dc \"\\$OUT/\\1\\.tsv\\.gz\"'"))
                .isEqualTo(TABLES);
    }

    @Test
    void everyTableIsCounted() throws IOException {
        assertThat(found("SELECT '(\\w+)'.* FROM \\1\\b")).isEqualTo(TABLES);
    }

    /** Забытая таблица — самая опасная: сверка копии о ней промолчит. */
    @Test
    void everyTableIsSummed() throws IOException {
        String text = Files.readString(Path.of("tools", "db_sums.sh"));

        assertThat(text).contains("for t in " + String.join(" ", TABLES) + "; do");
    }
}
```
