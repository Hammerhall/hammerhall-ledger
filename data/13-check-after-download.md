# Проверка у того, кто скачал: почему манифеста мало и как загрузить набор в Postgres

> «Как сделать свою базу данных» · статья 13 · читать минут 25
>
> **Для кого.** Ты скачал набор данных и хочешь знать, тот ли он. Или
> раздаёшь свой и хочешь, чтобы это мог проверить любой. Чтобы повторить,
> нужны JDK 25, Maven, песочница `velo` после
> [статьи 12](https://hammerhall.io/ledger/data/12-release), Python 3
> и Postgres 15 или новее либо Docker.
>
> **Что будет.** Два вопроса к скачанному: доехало ли и то ли это. Файл
> ожиданий, который отвечает на второй. А в конце — своя база в Postgres
> и проверка, что в неё попали все строки.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем проверять то, что сошлось

В `hammerhall-data` есть набор авиабилетов. Сначала его собирала одна
программа, потом её переписали на Java. В описании, которое едет вместе
с данными, было сказано: доли секунды у времени отброшены. Последнюю бронь
сделали в 23:59:58 и ещё 579 тысячных. Отбрось их — останется 23:59:58.
А в готовых данных стоит 23:59:59. Старая программа доли не отбрасывала,
она округляла.

Представь, что новую написали по описанию. Строк столько же, имена файлов
те же, суммы сходятся с описью. А время у части броней другое, на секунду
раньше. Кто это заметит? Только тот, у кого записано, каким набор должен
быть.

Если ты пришёл за одним ответом, вот он. У скачавшего два вопроса,
и отвечают на них разные файлы:

1. **Доехало ли?** Сравни сумму каждого файла с описью, которая лежит
   рядом. Не сошлось — скачай заново.
2. **То ли это?** Сравни сумму содержимого с числом, которое автор хранит
   отдельно от выпуска, в репозитории. Не сошлось — это другой набор.

Обе проверки пройдём на `velo`, генераторе данных выдуманного велопроката
в городе Ольховске. Велопроката в `hammerhall-data` нет — это пример для
статьи.

Отдают набор папкой, её называют выпуском. После статьи 12 у `velo` это
папка `out`. В ней четыре таблицы, большая разрезана на части. Рядом лежит
манифест — опись с числом строк и суммами каждого файла. К концу этой
статьи всё это окажется в базе.

Полные файлы — в «Примере целиком» в конце.

---

## Часть 1. Доехало ли

### Проверка, которой ничего не нужно

Скачавшему нужны данные, а не твой генератор. Ставить ради них JDK и Maven
он не станет, и правильно. Поэтому проверка написана не на Java, а одним
файлом на **Python**. Это язык, программу на котором запускают прямо
из исходного текста, без сборки. В Linux он обычно уже стоит,
для Windows и macOS его скачивают с [python.org](https://www.python.org/downloads/).
Библиотек скрипту не нужно, хватает того, что приходит вместе с языком.

Возьми файлы из «Примера целиком», положи их в `velo` поверх прежних,
собери песочницу и проверь выпуск. Осталась папка `out` от статьи 12 —
удали её, сборка пишет только в пустую:

```bash
mvn verify
java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out
```

```
выпуск velo-data-v1, профиль small, seed 42
OK   station.tsv.gz — 16 строк
OK   bike.tsv.gz — 200 строк
OK   rider.tsv.gz — 69 строк
     ride.tsv.gz: склеен из частей (2)
OK   ride.tsv.gz — 1209 строк
OK   LICENSE
OK   SOURCE.md
ВЫПУСК В ПОРЯДКЕ
```

На Windows вместо `python3` пишут `py -3`. Флаг `-I` просит Python не брать
модули из папки скрипта и не читать переменные среды, которые его
настраивают. Иначе чужой файл
`json.py`, который случайно лежит рядом, выполнился бы вместо настоящего.

### Что он сверяет

Главное — в функции `problems`. Она возвращает список причин, и пустой
список значит «всё хорошо»:

```python
error = glue(d, entry)                                # собрать файл из частей
if error:
    return [error]
path = d / entry['name']
if sha256_file(path) != entry['sha256']:
    return ['sha256 файла другой — скачан с ошибкой?']  # испорченный gzip дальше не читаем
rows, sha_tsv = scan_tsv(path)                        # строки и сумма содержимого
```

`entry` — запись о таблице из манифеста, `d` — папка выпуска. Порядок
здесь не случаен. Сначала сумма сжатого файла, и только потом содержимое.
Испорченный файл распаковывать незачем: ошибка будет о сжатых данных,
а виновата загрузка.

О результате скрипт говорит и словами, и кодом выхода, числом для других
программ: 0 — выпуск в порядке, 1 — что-то не сошлось, 2 — в папке нет
манифеста, и проверять нечего.

### Испортим один байт

Скопируй выпуск и поменяй в одной части единственный байт:

```bash
cp -r out bad
printf 'x' | dd of=bad/ride.tsv.gz.002 bs=1 seek=100 conv=notrunc 2>/dev/null
python3 -I tools/check_release.py bad
```

```
…
     ride.tsv.gz: склеен из частей (2)
НЕТ  ride.tsv.gz: sha256 файла другой — скачан с ошибкой?
OK   LICENSE
OK   SOURCE.md
ВЫПУСК НЕ ПРОШЁЛ ПРОВЕРКУ
```

Команда `dd` пропустила сто байтов, записала букву `x` на сто первое место,
остальное не тронула. Скрипт остальные таблицы всё равно проверил: скачивать
заново нужно только поездки.

Теперь потеряем часть целиком. Склеенный файл удали тоже, он остался
от прошлой проверки:

```bash
rm bad/ride.tsv.gz bad/ride.tsv.gz.001
python3 -I tools/check_release.py bad
```

```
…
НЕТ  ride.tsv.gz: нет частей: ride.tsv.gz.001
…
```

Имена частей скрипт взял из манифеста, поэтому и назвал пропавшую.

⚠️ Скрипт пишет в папку выпуска: склеенный файл появляется рядом с частями.
Пока все части на месте, он склеивается заново при каждом запуске. Старый
мог остаться от другой загрузки, и верить ему нельзя.

---

## Часть 2. То ли это

### Другой набор под тем же именем

В `Main` есть строка `SEED = 42`. Это начальное число случайности, из него
растут велосипеды и поездки ([статья 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)).
Поставь 43, собери выпуск в другую папку и проверь:

```bash
mvn -q compile
java -cp target/classes example.velo.Main out43 small
python3 -I tools/check_release.py out43
```

```
выпуск velo-data-v1, профиль small, seed 43
OK   station.tsv.gz — 16 строк
OK   bike.tsv.gz — 200 строк
OK   rider.tsv.gz — 69 строк
     ride.tsv.gz: склеен из частей (2)
OK   ride.tsv.gz — 1160 строк
OK   LICENSE
OK   SOURCE.md
ВЫПУСК В ПОРЯДКЕ
```

Поездок 1160 вместо 1209, велосипеды другие, а версия та же —
`velo-data-v1`. И скрипт доволен, код выхода 0. Он не ошибся. Его спросили,
сходится ли папка со своей описью, и она сходится: опись написала та же
программа, что и таблицы.

Внимательный человек заметит `seed 43` в первой строке. Но откуда ему
знать, что должно быть 42?

🔑 Манифест ловит битую загрузку, а не чужой набор. Он лежит рядом
с файлами, и кто заменит файлы, заменит и его.

### Ожидания лежат в репозитории

**Ожидания** — файл, в котором автор записал, каким должен быть выпуск.
Лежит он не в выпуске, а в репозитории, рядом с кодом генератора. Вот он
для маленького набора целиком, `expected/velo-data-v1-small.tsv`:

```
table	rows	sha256_tsv
station	16	0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
bike	200	593334be3915ef9cd951c722c3346fed2613dbaf7e1744cac9f7ce4be01c7a53
rider	69	807e4d29112cd6826b872f33fb2d62ab4facd9247ea20dd71f4d93b98c5c6029
ride	1209	31be23ec3a39c5463bbb03e4bd4869a4c83a5346f3f0ed821a6b3ff7e70ab6ba
```

В последнем столбце — сумма содержимого, то есть разжатого текста таблицы
([статья 5](https://hammerhall.io/ledger/data/5-content-not-bytes)). Сумм
сжатых файлов здесь нет намеренно. Соберёшь тот же набор на другой машине,
и сжатые байты могут выйти другими, хотя данные те же.

Отдай файл ожиданий скрипту вторым словом:

```bash
python3 -I tools/check_release.py out43 expected/velo-data-v1-small.tsv
```

```
выпуск velo-data-v1, профиль small, seed 43
OK   station.tsv.gz — 16 строк
НЕТ  bike.tsv.gz: содержимое не то, что ждёт репозиторий
OK   rider.tsv.gz — 69 строк
     ride.tsv.gz: склеен из частей (2)
НЕТ  ride.tsv.gz: содержимое не то, что ждёт репозиторий
OK   LICENSE
OK   SOURCE.md
ВЫПУСК НЕ ПРОШЁЛ ПРОВЕРКУ
```

Велосипедов по-прежнему 200, и по числу строк подмену не увидеть. Выдала её
сумма содержимого. Станции и клиенты совпали честно, случайности в них нет.
Станции взяты из снимка источника, а клиентов `velo` пока просто нумерует:
«Клиент 1», «Клиент 2».

Теперь видно, кто на что отвечает:

| что случилось | манифест из папки | ожидания из репозитория |
|---|---|---|
| байт испортился по дороге | **поймает** | поймают |
| одна часть не скачалась | **поймает** | поймают |
| автор перевыпустил набор под старым именем | сойдётся | **поймают** |
| файлы и манифест подменили вместе | сойдётся | **поймают** |
| подменили и выпуск, и репозиторий | сойдётся | сойдутся |

Последняя строка — граница приёма. Кто может писать в репозиторий, тот
перепишет и ожидания. Правда, такая правка останется в истории коммитов,
и её можно найти.

### Ожидания стерегут и автора

Число 43 всё ещё стоит в `Main`. Запусти тесты:

```bash
mvn test -Dtest=ExpectedTest
```

```
[набор изменился нарочно? java -cp target/classes example.velo.Main ПАПКА small freeze]
expected:
…
  bike	200	593334be3915ef9cd951c722c3346fed2613dbaf7e1744cac9f7ce4be01c7a53
…
 but was:
…
  bike	200	d2e9353085dfc17820bcd2ba67f9c89916b983cd7346259451f4b02ab101f4ed
…
```

Вывод сокращён, тест печатает оба файла целиком.

Покраснел тест `ExpectedTest`. Он собирает маленький набор и сравнивает
с файлом ожиданий. Поправил генератор, а данные случайно стали другими —
узнаешь об этом до выпуска, а не от скачавшего.

Бывает, что набор меняют нарочно. Тогда ожидания переписывает сама сборка,
если добавить слово `freeze`, «заморозить»:

```bash
java -cp target/classes example.velo.Main out-new small freeze
```

Новые суммы попадут в коммит, и по нему видно: в этой правке поменялись
данные, а не только код. Случайно `freeze` не напишешь.

Верни в `Main` число 42 и собери проект ещё раз. Если успел запустить
`freeze`, верни и файл ожиданий.

### Как это в `hammerhall-data`

Там устройство такое же. В описании
[класса `Expected`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java#L27-L43)
сказано, что сумма сжатого файла — «это проверка скачивания, а не
тождества». Тождество здесь — ответ на вопрос, тот ли это набор. Его дают
число строк и сумма содержимого.

Есть и две добавки. Кроме сумм в ожиданиях записаны контрольные итоги
таблиц, потому что сумма говорит только «другое», а итог подсказывает,
что именно разошлось. И `freeze` там сначала сверяет выпуск с манифестом:
из испорченной папки ожидания не записать.

---

## Часть 3. Своя база в Postgres

### Не по одной строке

Папка проверена, пора превратить её в базу. **Postgres** — сервер, который
хранит таблицы и отвечает на запросы к ним. Установщики для всех систем
лежат на [postgresql.org](https://www.postgresql.org/download/).

Схема уже есть: файл `velo.sql` с командами `CREATE TABLE` пишет программа
([статья 3](https://hammerhall.io/ledger/data/3-one-schema)). Осталось
перенести строки.

Первая мысль — `INSERT` на каждую поездку. На тысяче строк разницы
не заметишь, на сотне миллионов ждать придётся долго. Для больших загрузок
в Postgres есть **`COPY`** — команда, которая читает в таблицу целый
файл. Ставить её не нужно, она встроена в сервер. Документация Postgres
говорит, что для большого числа строк `COPY` почти всегда быстрее
`INSERT`, даже собранных в одну транзакцию.

У `COPY` есть двойник, `\copy`. Обычную команду выполняет сервер, и файл
он ищет на своём диске. `\copy` выполняет **`psql`**, программа
для работы с Postgres из терминала. Она читает файл у тебя и передаёт
строки серверу. Нам нужен `\copy`.

### Файл загрузки

Все шаги собраны в `schema/load.psql`. Таблицы загружают четыре похожие
строки:

```sql
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)
```

* `FROM PROGRAM` берёт строки из вывода команды. Распакованный файл
  на диск не ложится;
* `FORMAT text` — столбцы через табуляцию, ровно так `velo` и пишет
  таблицы;
* `HEADER true` пропускает первую строку, заголовок. ⚠️ Для этого
  формата флаг появился в Postgres 15, версия старше ответит ошибкой;
* порядок таблиц — от тех, на кого ссылаются. Поездка ссылается
  на клиента, и Postgres проверяет ссылку сразу. Загрузи поездки первыми,
  и он откажет.

⚠️ `$OUT` здесь — переменная среды, а не переменная `psql`. В строку
`\copy` программа `psql` свои переменные не подставляет, `:out` так
и остался бы буквами. Поэтому выше по файлу стоит `\setenv OUT :out`.

### Всё или ничего

Вокруг загрузки стоят `BEGIN` и `COMMIT`. Это **транзакция**: всё, что между
ними, либо выполнится целиком, либо не оставит следа. Оборвётся загрузка
на середине поездок — и в базе не будет даже пустых таблиц.

Без транзакции осталась бы половина набора. С виду это рабочая база:
таблицы на месте, запросы отвечают. А ответы неверны, и ничто об этом
не говорит.

⚠️ Нужна ещё строка `\set ON_ERROR_STOP 1` в начале файла. Мы убрали её
и загрузили испорченный набор. `psql` напечатал ошибку, пошёл дальше,
дописал «База готова.» и вышел с нулём. А таблиц в базе не было.

### Загрузи

Папка `out` осталась от части 1, она и нужна. Проверь её с ожиданиями,
создай пустую базу и загрузи:

```bash
python3 -I tools/check_release.py out expected/velo-data-v1-small.tsv
createdb velo
psql -q -d velo -v out=out -v profile=small -f schema/load.psql
```

```
…
ВЫПУСК В ПОРЯДКЕ
  name   | expected | loaded
---------+----------+--------
 station |       16 |     16
 bike    |      200 |    200
 rider   |       69 |     69
 ride    |     1209 |   1209
(4 rows)

 rides |  revenue  | first_day  |  last_day
-------+-----------+------------+------------
  1209 | 284826.70 | 2025-10-01 | 2026-11-30
(1 row)

База готова.
```

`createdb` создаёт пустую базу. Флаг `-v` передаёт файлу папку и размер
набора, `-q` убирает лишние сообщения. Если твой Postgres на другой машине
или под другим именем, укажи это до команд в переменных среды `PGHOST`,
`PGUSER` и `PGPASSWORD`.

⚠️ Обычному `psql` на Windows эта загрузка не по силам: команду `gzip`
он отдаст не Git Bash, а самой Windows, и `$OUT` та не поймёт. Возьми Docker,
он ниже. WSL, то есть Linux внутри Windows, тоже годится по замыслу, но там
мы загрузку не запускали.

Проверка идёт первой не для порядка: она же склеивает части,
а `load.psql` ждёт целые файлы.

Два запроса внутри файла — контрольные. Первый сверяет число строк
с ожиданиями из репозитория. Он пишет их в таблицу, а у неё есть условие
на каждую строку, `CHECK`:

```sql
CONSTRAINT all_rows_loaded CHECK (loaded = expected)
```

Не сойдётся хоть одно число — Postgres откажет, и транзакция отменится.
Искать разницу глазами в двух столбцах не нужно.

Второй запрос — для человека. Похоже ли это на прокат: сколько поездок,
на какую сумму, с какого дня по какой. Здесь год и два месяца, 1209 поездок
и 284 826 рублей 70 копеек.

### Если Postgres не установлен

Хватит Docker. Он запустит готовый сервер, а `psql` и `gzip` лежат внутри
того же образа. Команды — из корня песочницы, папка `out` уже проверена
скриптом:

```bash
docker run --rm -d --name velo-pg -e POSTGRES_PASSWORD=velo -v "${PWD}:/velo" -w /velo postgres:17-alpine
docker exec velo-pg pg_isready -h 127.0.0.1 -U postgres
docker exec velo-pg createdb -U postgres velo
docker exec velo-pg psql -q -U postgres -d velo -v out=out -v profile=small -f schema/load.psql
```

Вторую команду повторяй, пока не ответит `accepting connections`: серверу
нужно несколько секунд. Четвёртая напечатает те же две таблицы и «База
готова.».

⚠️ На Windows запускай эти команды в PowerShell. Git Bash переделает путь
`/velo` в путь Windows, и сервер папки не найдёт.

Спросить базу можно так: `docker exec -it velo-pg psql -U postgres -d velo`.
Останови сервер, `docker stop velo-pg`, — и базы нет: она жила внутри
контейнера.

### Потеряй одну поездку

Отрежь у распакованной таблицы последнюю строку, сожми обратно и загрузи
в новую базу:

```bash
cp -r out short
gzip -dc out/ride.tsv.gz | sed '$d' | gzip > short/ride.tsv.gz
createdb velo2
psql -q -d velo2 -v out=short -v profile=small -f schema/load.psql
```

```
psql:schema/load.psql:40: ERROR:  new row for relation "total" violates check constraint "all_rows_loaded"
DETAIL:  Failing row contains (ride, 1209, 1208).
```

Ждали 1209, загрузилось 1208. Код выхода — 3, таблиц в `velo2` нет
ни одной. Базу оставь, она пригодится ещё раз.

### Чего загрузка не увидит

Теперь строку не теряй, а поменяй в ней цену. У первой поездки
она 189,20:

```bash
gzip -dc out/ride.tsv.gz | sed '2s/189\.20/999.20/' | gzip > short/ride.tsv.gz
psql -q -d velo2 -v out=short -v profile=small -f schema/load.psql
```

```
…
 ride    |     1209 |   1209
(4 rows)

 rides |  revenue  | first_day  |  last_day
-------+-----------+------------+------------
  1209 | 285636.70 | 2025-10-01 | 2026-11-30
(1 row)

База готова.
```

Строк столько же, и загрузка довольна. Выручка выросла на 810 рублей,
но сказать, что она неверна, некому. База считает строки, а суммы
содержимого не знает.

Сумма содержимого у такой таблицы уже другая, и ожидания её выдали бы.
Поэтому порядок такой: сначала `check_release.py` с ожиданиями, потом
загрузка. Загрузка отвечает только за последний отрезок, от файла
до таблицы. База `velo2` больше не нужна, её удалит `dropdb velo2`.

Нарочные ошибки `velo` ([статья 10](https://hammerhall.io/ledger/data/10-planted-dirt))
загрузились вместе со всеми. Так и надо: их ищут уже в базе.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Набор собрали с другим начальным числом, и проверка по манифесту
   зелёная. Почему это не ошибка скрипта?
2. Почему ожидания лежат в репозитории, а не в папке выпуска?
3. Коллега собрал тот же выпуск у себя, и суммы сжатых файлов у него
   другие. Покраснеет ли проверка с ожиданиями?
4. Зачем скрипт сверяет сумму сжатого файла раньше, чем читает
   содержимое?
5. Ты поправил генератор, и `ExpectedTest` покраснел. В каком случае
   ты запустишь `freeze`, а в каком пойдёшь искать ошибку?
6. Загрузка оборвалась на поездках. Что останется в базе и почему
   это лучше, чем три целые таблицы?
7. В файле загрузки `ride` поставили выше `rider`. Что ответит
   Postgres?
8. Кто заметит, что у одной поездки поменяли цену: скрипт или загрузка?

---

## Что дальше

База у тебя есть: собрана, проверена и загружена. Но клиентов в ней зовут
«Клиент 1» и «Клиент 2».
[Статья 14 «Имена, которых нет»](https://hammerhall.io/ledger/data/14-names-that-dont-exist):
как дать им имена, не задеть живых людей и не выпустить наружу лишнее
слово.

## Первоисточники

* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html) —
  форматы, `HEADER` и чем `COPY` отличается от `\copy`;
* [PostgreSQL: Populating a Database](https://www.postgresql.org/docs/current/populate.html) —
  как загружать много строк и почему одной транзакцией;
* [PostgreSQL: psql](https://www.postgresql.org/docs/current/app-psql.html) —
  `\copy`, переменные, `ON_ERROR_STOP` и коды выхода;
* [Python: Command line](https://docs.python.org/3/using/cmdline.html#cmdoption-I) —
  что выключает флаг `-I`;
* [hammerhall-data: Expected](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java) —
  что входит в ожидания настоящего набора.

---

## Пример целиком

Это песочница `velo` после статьи 13. Нужны JDK 25, Maven, Python 3
и Postgres 15 или новее с программами `psql` и `createdb`. Команды
рассчитаны на Linux. На Windows части 1 и 2 пройдут в Git Bash, а для
части 3 возьми Docker. Остальные файлы — из
[статей 1–12](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются.

Файл ожиданий для `small` перепиши из части 2, между столбцами — табуляция.
Для двух других размеров их напишет сборка. Папку `out-full` от прошлых статей
сначала удали. Числа в ожиданиях обязаны выйти
те же, что у нас: 11 875 поездок в `medium` и 111 632 в `full`.

```bash
java -cp target/classes example.velo.Main out-medium medium freeze
java -cp target/classes example.velo.Main out-full full freeze
```

Проверка скачанного:

```python
#!/usr/bin/env python3
# tools/check_release.py
"""Проверка скачанного выпуска velo: нужен только Python 3, ставить ничего не надо.

Запуск:  python3 -I tools/check_release.py ПАПКА [ОЖИДАНИЯ]
Windows: py -3 -I tools/check_release.py ПАПКА [ОЖИДАНИЯ]

Первый вопрос — доехало ли: части склеиваются, сумма каждого файла — как в manifest.json выпуска.
Второй — то ли это: сумма содержимого и число строк — как в манифесте и, если дан файл ОЖИДАНИЯ
из репозитория (expected/velo-data-v1-small.tsv), как в нём.
Код выхода: 0 — выпуск в порядке, 1 — что-то не сошлось, 2 — это не папка выпуска.
"""
import gzip
import hashlib
import json
import pathlib
import sys

CHUNK = 1 << 20  # читаем по мегабайту: файл любого размера не грузим в память целиком


def chunks(f):
    """Файл — кусками, до конца."""
    return iter(lambda: f.read(CHUNK), b'')


def sha256_file(path):
    """sha256 файла как есть — сжатых байтов."""
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in chunks(f):
            h.update(chunk)
    return h.hexdigest()


def scan_tsv(path):
    """(строк данных, sha256 содержимого) — за один проход по разжатому файлу."""
    h = hashlib.sha256()
    lines = 0
    with gzip.open(path, 'rb') as f:
        for chunk in chunks(f):
            h.update(chunk)
            lines += chunk.count(b'\n')  # каждая строка кончается «\n»
    return lines - 1, h.hexdigest()  # первая строка — заголовок


def glue(d, entry):
    """Собрать файл из частей по порядку манифеста. Вернуть ошибку или None."""
    path = d / entry['name']
    parts = entry['parts']
    missing = [p for p in parts if not (d / p).exists()]
    if missing and not path.exists():
        return 'нет частей: ' + ', '.join(missing)
    if parts and not missing:
        with open(path, 'wb') as out:
            for p in parts:
                with open(d / p, 'rb') as f:
                    for chunk in chunks(f):
                        out.write(chunk)
        print('     %s: склеен из частей (%d)' % (entry['name'], len(parts)))
    return None if path.exists() else 'нет файла'


def problems(d, entry, expected):
    """Что не так с таблицей: список причин, пустой — всё в порядке."""
    error = glue(d, entry)
    if error:
        return [error]
    path = d / entry['name']
    if sha256_file(path) != entry['sha256']:
        return ['sha256 файла другой — скачан с ошибкой?']  # испорченный gzip дальше не читаем
    rows, sha_tsv = scan_tsv(path)
    why = []
    if (rows, sha_tsv) != (entry['rows'], entry['sha256_tsv']):
        why.append('содержимое не то, что в манифесте')
    if expected is not None and expected.get(entry['table']) != (rows, sha_tsv):
        why.append('содержимое не то, что ждёт репозиторий')
    return why


def read_expected(path):
    """Ожидания из репозитория: таблица → (строк, sha256 содержимого)."""
    lines = pathlib.Path(path).read_text(encoding='utf-8').splitlines()[1:]
    return {t: (int(rows), sha) for t, rows, sha in (line.split('\t') for line in lines)}


def check(d, expected):
    """Проверить папку выпуска. True — всё сошлось."""
    m = json.loads((d / 'manifest.json').read_text(encoding='utf-8'))
    print('выпуск %s, профиль %s, seed %s' % (m['version'], m['profile'], m['seed']))
    ok = True
    for entry in m['files']:
        why = problems(d, entry, expected)
        ok = ok and not why
        if why:
            print('НЕТ  %s: %s' % (entry['name'], '; '.join(why)))
        else:
            print('OK   %s — %d строк' % (entry['name'], entry['rows']))
    lost = set(expected or ()) - {entry['table'] for entry in m['files']}
    if lost:
        ok = False
        print('НЕТ  таблиц: ' + ', '.join(sorted(lost)))
    for text in ('LICENSE', 'SOURCE.md'):  # без лицензии и рассказа об источниках — не выпуск
        if (d / text).is_file():
            print('OK   ' + text)
        else:
            ok = False
            print('НЕТ  %s — нет файла' % text)
    print('ВЫПУСК В ПОРЯДКЕ' if ok else 'ВЫПУСК НЕ ПРОШЁЛ ПРОВЕРКУ')
    return ok


def main(argv):
    if len(argv) not in (2, 3):
        print(__doc__)
        return 2
    d = pathlib.Path(argv[1])
    if not (d / 'manifest.json').is_file():
        print('НЕТ  manifest.json в', d, '— это не папка выпуска')
        return 2
    return 0 if check(d, read_expected(argv[2]) if len(argv) == 3 else None) else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
```

Загрузка в Postgres:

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
\setenv EXPECTED expected/velo-data-v1-:profile.tsv

BEGIN;
\ir velo.sql

-- порядок — как в схеме: сначала те, на кого ссылаются
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)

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
    UNION ALL SELECT 'ride', count(*) FROM ride) l ON l.name = e.name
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

Ожидания и сборка, которая умеет их записать:

```java
// src/main/java/example/velo/release/Expected.java
package example.velo.release;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * Ожидания выпуска: таблица, число строк и сумма содержимого. Файл лежит в репозитории, а не в выпуске.
 * Манифест говорит, что файлы доехали целыми, ожидания — что выпуск тот самый.
 */
public final class Expected {
    private Expected() {
    }

    /** Файл ожиданий: {@code expected/velo-data-v1-small.tsv}. */
    public static Path file(Manifest m) {
        return Path.of("expected", m.version() + "-" + m.profile() + ".tsv");
    }

    /** Текст ожиданий. Суммы сжатых файлов сюда не идут: на другой машине сжатие даст другие байты. */
    public static String text(Manifest m) {
        StringBuilder out = new StringBuilder("table\trows\tsha256_tsv\n");
        for (Manifest.TableFile f : m.files()) {
            out.append(String.join("\t", f.table(), String.valueOf(f.rows()), f.sha256Tsv())).append('\n');
        }
        return out.toString();
    }

    /** Записать ожидания: набор изменился нарочно, и это видно в коммите. */
    public static Path write(Manifest m) throws IOException {
        Path file = file(m);
        Files.createDirectories(file.getParent());
        return Files.writeString(file, text(m));
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        System.out.println("ссылок проверено " + release.checkedRefs());
        return release.finish(passport, profile, SEED);
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d строк, частей %d, содержимое %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Тесты:

```java
// src/test/java/example/velo/release/ExpectedTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

class ExpectedTest {

    /** Код изменился так, что данные стали другими, — тест скажет об этом раньше скачавшего. */
    @Test
    void smallIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);

        assertThat(Expected.text(m))
                .as("набор изменился нарочно? java -cp target/classes example.velo.Main ПАПКА small freeze")
                .isEqualTo(Files.readString(Expected.file(m)));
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
}
```

В конец `.gitattributes` допиши три строки, чтобы git на Windows не менял
в этих файлах концы строк:

```
schema/*.psql text eol=lf
# Ожидания выпуска — тоже.
expected/*.tsv text eol=lf
```
