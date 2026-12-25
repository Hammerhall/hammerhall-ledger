# Снимок источника: почему прошлый отчёт перестал сходиться и при чём тут sha256

> «Как сделать свою базу данных» · статья 2 · читать минут 20
>
> **Для кого.** Твоя программа берёт данные с чужого сайта, и сегодня
> ответ не тот, что вчера. Чтобы повторить, нужны JDK 25, Maven
> и песочница `velo` после
> [статьи 1](https://hammerhall.io/ledger/data/1-why-own-data).
>
> **Что будет.** Почему сборка не должна ходить в сеть за данными. Как
> сделать снимок: файл, описание к нему и сумма sha256, по которой видно
> любую правку. И что делать, когда источник поправили, а прошлый отчёт
> уже отдан.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем закреплять чужие данные

Первого декабря для отчёта посчитали, сколько мест на станциях
велопроката: 294. Восьмого декабря тот же отчёт за то же число собрали
снова, той же программой, и вышло 295. Тот, кто просит отчёт, спрашивает,
какая цифра верная. Код за эту неделю никто не трогал.

Изменились данные. Программа брала станции прямо с городского портала,
а там поправили одну строку: у «Вокзальной площади» было 30 мест, стало
31. Портал прав, у него должны лежать свежие сведения. Но отчёт за первое
декабря уже отдан, и сходиться он обязан и завтра, и через год.

Если ты пришёл за одним ответом, вот он. Скачай данные один раз и положи
файл рядом с кодом, с датой в имени. Запиши его sha256 — короткую сумму,
которая меняется от любой правки. Пусть сборка читает только этот файл
и останавливается, если сумма другая.

🔑 Живой адрес меняется, выпуск — нет. Поэтому сборка читает снимок,
а не сайт.

Выпуск — это папка, которую ты отдаёшь другим (статья 1). А **снимок** —
копия чужих данных на один день: сам файл и запись о том, когда, откуда
и на каких условиях он взят.

Пример прежний, велопрокат выдуманного города Ольховска. Велопроката
в `hammerhall-data` нет — это пример для статьи. Станции город публикует
сам, остальное в следующих статьях придумает программа. Возьми новые файлы
из «Примера целиком» и положи их в `velo` поверх прежних. Там же строки
`import`: в коротких кусках их нет. Команды из статьи на Windows запускай
в Git Bash.

---

## Часть 1. Сборка, которая ходит на сайт

### Как пишут сначала

Первое, что приходит в голову, — открыть адрес и прочесть ответ:

```java
// фрагмент: станции меняются, а ты об этом не знаешь
var address = URI.create("https://opendata.example.org/olkhovsk/bike-stations").toURL();
try (var in = address.openStream()) {
    String text = new String(in.readAllBytes(), StandardCharsets.UTF_8);
    …
}
```

Пять строк, и данные всегда свежие. Ради этой свежести так и пишут.
Посмотри, чем она оборачивается:

| что случилось у источника | что увидишь ты |
|---|---|
| поправили число | сборка зелёная, отчёт другой |
| добавили станцию | сборка зелёная, отчёт другой |
| поменяли местами два столбца | широта молча стала долготой |
| сайт сегодня не отвечает | сборка упала, хотя код верный |
| страницу убрали совсем | прошлый отчёт больше не собрать |

Нижние две строки неприятны, зато видны сразу. Верхние три опаснее: всё
зелёное, а результат уже не тот.

### Источник меняться обязан

Просить портал ничего не трогать бессмысленно. Он для того и нужен, чтобы
показывать, сколько мест на станции сейчас. Требования прямо
противоположные: источник должен меняться, а отданный отчёт — нет.

Их мирит копия посередине. Источник живёт дальше, копия стоит на месте,
и день, когда её обновить, выбираешь ты. Код становится другим только
после коммита. Со снимком то же правило действует и для данных.

---

## Часть 2. Файл, описание, сумма

### Файл — как пришёл

Снимок станций лежит в `src/main/resources/source`. Из этой папки Maven
кладёт файлы рядом с классами, и программа находит их, где бы её
ни запустили. Вот начало файла `stations-2026-12-01.tsv`:

```
id	name	lat	lon	docks
1	Вокзальная площадь	58.41262	36.23518	30
2	Речной порт	58.40517	36.24941	20
…
```

Номер, название, широта, долгота, сколько мест на стойке. Поля разделены
табуляцией, такой формат называют TSV, о нём —
[статья 3](https://hammerhall.io/ledger/data/3-one-schema). Дата стоит прямо
в имени файла.

Руками в нём не меняют ничего, даже явную опечатку. Исправил —
и это уже не то, что отдал источник, а то, что ты о нём подумал. Правку
пишут в коде, там её видно.

Портал Ольховска выдуман, поэтому файл бери из «Примера целиком». Настоящий
источник скачивают один раз, командой:

```bash
curl -fsS -o stations-2026-12-01.tsv https://opendata.example.org/olkhovsk/bike-stations
```

⚠️ Флаг `-f` здесь главный. Без него `curl` на ответ «404, нет такой
страницы» спокойно сохранит в файл саму страницу с ошибкой и выйдет
с кодом 0. В снимке окажется HTML вместо станций. С `-f` команда упадёт:

```
curl: (22) The requested URL returned error: 404
```

### Описание — всё, что знаешь о файле

Рядом лежит второй файл, `stations.snapshot`:

```properties
name=«Станции велопроката», портал открытых данных Ольховска
date=2026-12-01
origin=https://opendata.example.org/olkhovsk/bike-stations
license=CC-BY-4.0
file=stations-2026-12-01.tsv
sha256=0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
```

Через полгода по этим строкам ты ответишь, что это, когда и откуда взято
и можно ли этим пользоваться. Лицензия записана кодом SPDX, как в статье 1:
программа найдёт её сама.

Строки «имя=значение» Java читает классом `Properties`. В программе
описание становится записью `Snapshot` с теми же полями.

⚠️ У `Properties` два метода `load`. Тот, что берёт `InputStream`,
по документации читает файл в кодировке ISO 8859-1, а русских букв в ней
нет. Описание лежит в UTF-8, поэтому берём второй, с `Reader`,
и кодировку называем сами:

```java
try (var reader = new InputStreamReader(open(resource), StandardCharsets.UTF_8)) {   // кодировка — вслух
    p.load(reader);
}
```

Замени в `Snapshot.load` всё, что в скобках после `try`,
на `var reader = open(resource)` и собери через `mvn verify`. Описание
прочтётся, а название сломается:

```
[ERROR]   SnapshotTest.descriptionSaysWhatWhenAndFromWhere:19
Expecting actual:
  "Â«Ð¡…
to start with:
  "«Станции велопроката»"
```

Это начало длинной строки кракозябр: каждый байт стал отдельным знаком.
Такое название уехало бы дальше, в ссылку на автора.

Верни `InputStreamReader` на место.

### sha256 — номер, который зависит от каждого байта

**sha256** — способ посчитать по любому файлу короткую **сумму**:
64 знака, цифры и буквы от `a` до `f`. У одних и тех же байтов она всегда
одна. Стоит поменяться одному байту, и сумма выйдет совсем другой.

Представь пломбу с номером на грузовом контейнере. Что внутри, по номеру
не узнать. Но если вскрыли и что-то переложили, номер будет другим. Сумма
работает так же, только пломбу не ставят, а вычисляют из самого груза.
И сверить 64 знака одинаково быстро и для шестнадцати станций, и для
ста миллионов строк.

Считает её готовая команда: `sha256sum` в Linux и Git Bash,
`shasum -a 256` в macOS.

```bash
cd src/main/resources/source
sha256sum stations-2026-12-01.tsv
```

```
0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3  stations-2026-12-01.tsv
```

Git Bash поставит перед именем звёздочку, `*stations-2026-12-01.tsv`. Она
значит, что файл прочитан как двоичный, байт в байт. Сумма та же.

Теперь то же для копии, где 30 мест заменили на 31. Команда `sed` меняет
конец второй строки, а `sha256sum -` считает то, что ей передали:

```bash
sed '2s/30$/31/' stations-2026-12-01.tsv | sha256sum -
```

```
b9aa5f00fff08a08f094d300671a32ec18dbc1a3203535e466c9dfd5f5650d4f  -
```

В файле поменялась одна цифра из шестисот с лишним знаков, а суммы
не похожи ничем. Вернись в корень проекта: `cd ../../../..`.

В Java ту же сумму считает `MessageDigest`. Документация обещает, что
SHA-256 есть в любой Java, ставить ничего не нужно:

```java
public static String sha256(byte[] data) {
    return HexFormat.of().formatHex(sha256().digest(data));      // байты суммы — шестнадцатеричными знаками
}
```

### Без сверки байтов не отдают

В описании записано, какая сумма должна быть. Осталось сравнить:

```java
public byte[] verify(byte[] data) {
    String actual = Hashes.sha256(data);
    if (!actual.equals(sha256)) throw new SnapshotMismatchException(file, sha256, actual);
    return data;
}
```

Метод `read()`, который открывает файл, возвращает байты только через
`verify`. Получить их в обход сверки нельзя, забыть о ней — тоже.

О верности данных сумма не говорит ничего. Ошибся портал — ошибка уедет
в снимок вместе со всем остальным. Сумма обещает другое: это те же байты,
что и первого декабря.

---

## Часть 3. Сборка читает только снимок

### Сначала лицензия, потом сумма, потом строки

За станциями вся программа ходит в одно место:

```java
public static List<Station> read(Snapshot snapshot) {
    new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());         // можно ли брать — статья 1
    // read() отдаёт байты, только если сумма совпала, — разбирать непроверенное нечем
    return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
}
```

Порядок здесь — от общего вопроса к частному. Нельзя брать — незачем
и открывать. Файл не тот — незачем разбирать: любая ошибка в строках
увела бы тебя искать не там.

Сети в этом классе нет вовсе. Адрес источника остался строкой в описании,
для человека.

Проверим. Собери песочницу и сохрани рядом с `pom.xml` файл
`CountDocks.java`:

```java
// CountDocks.java
import example.velo.model.Station;
import example.velo.source.StationSource;

void main() {
    List<Station> stations = StationSource.stations();
    int docks = stations.stream().mapToInt(Station::docks).sum();      // мест на всех стойках
    IO.println("станций " + stations.size() + ", мест " + docks);
}
```

```bash
mvn verify
java -cp target/classes CountDocks.java
```

```
станций 16, мест 294
```

Те самые 294 из первого отчёта. Запусти через год — будет столько же.

### Поправь одну цифру

Повтори то, что сделал портал. Открой в редакторе
`stations-2026-12-01.tsv`, поменяй в первой станции 30 на 31, сохрани
и собери:

```
[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:21 » SnapshotMismatch
снимок stations-2026-12-01.tsv не тот, что описан:
ожидали sha256 0ba15701…, а у файла b9aa5f00…
```

Сообщение здесь разбито на строки, а суммы сокращены. С тем же отказом
упали ещё два теста: все, кому нужен этот файл.

Программа не стала считать 295. Она назвала файл и показала обе суммы:
какую ждали и какая вышла. Верни 30. Если тесты всё ещё красные, редактор
поменял что-то ещё, чаще всего концы строк или последнюю пустую строку.
Такую правку глазами не видно, а сумма её нашла.

### Git тоже правит байты

⚠️ Концы строк меняет не только редактор. В Linux строка кончается одним
байтом, `\n`, а в Windows принято двумя, `\r\n`. У git есть настройка
`core.autocrlf`, и книга о git советует на Windows её включить. С ней git
при скачивании репозитория сам ставит в текстовые файлы `\r\n`. Для кода
это удобно, а снимок после такого уже другой файл. Вот его сумма
в обычном клоне и в клоне с этой настройкой:

```
0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3  stations-2026-12-01.tsv
1cc2fc84675f8996743d05bb1e60f44152be2a150a428cb9cd7a45bbf0fd7972  stations-2026-12-01.tsv
```

У тебя всё зелёное, а у коллеги на Windows сборка стоит, и он ничего
не менял. Лечит это файл `.gitattributes` в корне репозитория:

```
src/main/resources/source/* -text
```

`-text` значит «это не текст, концы строк не трогай». Правило едет вместе
с репозиторием, поэтому личные настройки коллеги ему не мешают. С ним
сумма в обоих клонах одна, `0ba15701…`.

### Чего сумма не видит

Сумма сторожит байты, а смысл — нет. Источник однажды переставит столбцы,
ты честно снимешь новый снимок, запишешь новую сумму, и она сойдётся.
Поэтому разбор сверяет и заголовок:

```java
if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
    throw new IllegalArgumentException(file + ": заголовок не тот, ждали " + HEADER);
}
```

Хитрее, когда заголовок прежний, а число значит не то, что кажется.
В справочнике стран GeoNames есть столбец с площадью, и бывает, что там
стоит ноль. Он значит «нет данных». Прочти его как число — и у страны
не станет земли. В фабрике `hammerhall-data` это правило записано
[рядом с чтением](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/src/main/java/io/hammerhall/data/wld/build/World.java#L206):

```java
// фрагмент: ga — площадь из справочника GeoNames, area — площадь в нашем наборе
if (ga.signum() > 0) area = ga; // как у населения: 0 в справочнике — «нет данных»
```

Такие правила узнают, читая описание источника и сами данные. Снимок
помогает и тут: проверенное вчера не изменится завтра.

---

## Часть 4. Источник поправили

### Новый снимок — новый файл

Когда свежие данные понадобятся, снимок снимают заново:

1. скачай данные в новый файл, с новой датой в имени:
   `stations-2026-12-08.tsv`;
2. посмотри, что изменилось: `diff` со старым файлом;
3. посчитай сумму;
4. поправь в описании `date`, `file` и `sha256`.

Старый файл не правят и не удаляют. По нему в любой день соберётся
прошлый отчёт.

Собери — и три теста станут красными. Вот последний:

```
[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:25
expected: Station[id=1, name=Вокзальная площадь, lat=58.41262, lon=36.23518, docks=30]
 but was: Station[id=1, name=Вокзальная площадь, lat=58.41262, lon=36.23518, docks=31]
```

На этот раз сумма сошлась, спорят уже сами данные. В тестах записаны
прежняя дата, прежняя сумма и прежние 30 мест. Поправить их надо
в том же коммите: так ты подтверждаешь, что новые числа видел.

В коммите видно всё: новый файл, три строки описания и цифры, которые
из-за этого поменялись. Первого декабря было 294, восьмого стало 295,
и на вопрос «почему» отвечает история репозитория.

### Когда снимок большой

Шестнадцать станций легко держать в git. Снимок на гигабайты
в репозиторий не кладут: каждая копия репозитория понесёт его с собой
навсегда.

В `hammerhall-data` такой снимок лежит отдельным выпуском на GitHub.
К выпуску прикладывают файлы, каждый до 2 ГиБ. Имя собрано из набора
и даты, а сумма записана
[в паспорте набора](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/dataset.properties#L23-L26),
файле с его описанием
(о паспорте — [статья 11](https://hammerhall.io/ledger/data/11-passport-and-inputs)):

```
input.source.file=wld-source-20261123.zip
input.source.release=wld-source-20261123
…
input.source.sha256=c1dbea75bb4d06b11724ddb7e27135d3cf4667867a74e78fc99e635342babac9
```

Скачивает источники отдельная программа, и запускают её отдельно. Сборка
набора к ним не ходит: она берёт архив и сверяет сумму. В [описании
фабрики](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#L30)
это сказано в скобках одной фразой: «источники меняются, выпуск — нет».

⚠️ А [в настройках скачивания](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/source.yml#L21-L22)
стоит предупреждение: повтори его под тем же именем, и сумма у архива
будет другая. Имя с датой помогает человеку найти файл.
Что файл тот самый, доказывает только сумма.

### Чем платим

* **Снимок стареет.** О станции, которую открыли пятого декабря, снимок
  от первого не знает. Поэтому в отчёте пишут дату: «станции —
  на 1 декабря».
* **Обновлять надо самому.** Никто не напомнит, что источник ушёл вперёд.
  Зато и врасплох он не застанет.
* **Снимок — уже раздача.** Репозиторий с чужим файлом открыли — значит,
  ты отдал эти данные другим. Поэтому лицензию проверяют до снимка,
  а автора называют рядом с ним.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Отчёт за первое декабря показал сначала 294 места, потом 295. Ошибся ли
   портал? Кто должен был не дать отчёту измениться?
2. Почему упавшая из-за сети сборка лучше той, что прошла на исправленных
   данных?
3. Что останется в файле, если скачать его без `-f`, а страницы нет?
4. Сумма снимка совпала. Что ты теперь знаешь о данных, а чего не знаешь?
5. Почему лицензию спрашивают раньше суммы, а сумму — раньше разбора
   строк?
6. У тебя тесты зелёные, а у коллеги на Windows снимок «не тот».
   Где искать и что дописать в репозиторий?
7. Источник прислал новые данные. Какие файлы меняются, а какой нельзя
   трогать?
8. В столбце с площадью стоит ноль. Какие два смысла у него могут быть
   и где записать, какой верный?

---

## Что дальше

Станции прочитаны и проверены. Теперь им нужна таблица в базе, строка
в файле и пояснение для людей, и столбцы везде должны быть одни и те же.
[Статья 3 «Одно описание схемы»](https://hammerhall.io/ledger/data/3-one-schema):
что бывает, когда столбец добавили в одном месте из трёх.

## Первоисточники

* [Java 25: MessageDigest](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/MessageDigest.html) —
  какие суммы умеет любая Java;
* [Java 25: Properties](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Properties.html) —
  формат файла и кодировки двух методов `load`;
* [Git: gitattributes](https://git-scm.com/docs/gitattributes) — что
  делают `text` и `-text`;
* [Pro Git: настройка git](https://git-scm.com/book/en/v2/Customizing-Git-Git-Configuration) —
  раздел о `core.autocrlf` и концах строк;
* [GitHub: About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) —
  что такое выпуск и сколько в него помещается.

---

## Пример целиком

Это песочница `velo` после статьи 2: только новые файлы. Разложи их по путям
из первых строк. Файлы статьи 1 остаются как есть.

Снимок станций создаёт команда, запусти её из корня проекта. Поля здесь
разделены чертой, а `tr` меняет её на табуляцию: при копировании
со страницы табуляция часто превращается в пробелы, и сумма бы не сошлась.

```bash
mkdir -p src/main/resources/source
tr '|' '\t' > src/main/resources/source/stations-2026-12-01.tsv <<'EOF'
id|name|lat|lon|docks
1|Вокзальная площадь|58.41262|36.23518|30
2|Речной порт|58.40517|36.24941|20
3|Ольховый бульвар|58.41733|36.24102|16
4|Площадь Мастеров|58.41095|36.24476|24
5|Парк Ветров|58.42318|36.22655|18
6|Улица Гончаров|58.40854|36.22907|12
7|Университет|58.42006|36.25313|26
8|Северный рынок|58.42874|36.23842|14
9|Набережная Сосновки|58.40236|36.23671|20
10|Театральная|58.41471|36.25089|12
11|Стадион «Заря»|58.42559|36.25977|22
12|Липовая аллея|58.41812|36.21934|10
13|Мельничный мост|58.40069|36.25536|12
14|Больничный городок|58.43217|36.22281|16
15|Технопарк|58.43562|36.26214|28
16|Южная слобода|58.39418|36.24203|14
EOF
```

Описание снимка и правило для git:

```properties
# src/main/resources/source/stations.snapshot
# Снимок внешнего входа: станции велопроката Ольховска (город и портал выдуманы).
# Сборка читает станции только из файла file и только если его sha256 совпал с суммой ниже.
# Новый снимок — новый файл с датой в имени и новая сумма здесь; старый файл не правят.
# Формат — java.util.Properties, читается в UTF-8.
name=«Станции велопроката», портал открытых данных Ольховска
date=2026-12-01
origin=https://opendata.example.org/olkhovsk/bike-stations
license=CC-BY-4.0
file=stations-2026-12-01.tsv
sha256=0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
```

`.gitattributes`:

```
# Снимок входа — байты под суммой sha256: git не должен менять в нём концы строк (core.autocrlf на Windows).
src/main/resources/source/* -text
```

Код:

```java
// src/main/java/example/velo/io/Hashes.java
package example.velo.io;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

/**
 * Суммы sha256. Изменился хоть один байт — сумма другая; по сумме байты не восстановить.
 * Сумма пишется 64 шестнадцатеричными знаками, строчными — так же, как её печатает {@code sha256sum}.
 */
public final class Hashes {
    private Hashes() {
    }

    /** sha256 байтов. */
    public static String sha256(byte[] data) {
        return HexFormat.of().formatHex(sha256().digest(data));
    }

    /** Новый подсчёт sha256: {@code MessageDigest} копит состояние, поэтому на каждый подсчёт — свой. */
    static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            // SHA-256 обязана быть в любой JDK (javadoc MessageDigest) — сюда не попадём
            throw new IllegalStateException(e);
        }
    }
}
```

```java
// src/main/java/example/velo/snapshot/Snapshot.java
package example.velo.snapshot;

import example.velo.io.Hashes;
import example.velo.source.Input;
import example.velo.source.License;

import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.Properties;

/**
 * Описание снимка внешнего входа: что это, когда снято, откуда, под какой лицензией, какой файл и его sha256.
 * Описание и файл лежат рядом в ресурсах ({@code source/stations.snapshot} и {@code source/stations-….tsv}).
 * Живой адрес {@code origin} меняется, снимок — нет: сборка читает только файл снимка и только целым.
 *
 * @param resource путь описания в ресурсах — от него ищется файл
 * @param name     что это и чьё
 * @param date     когда снимок снят
 * @param origin   откуда снят
 * @param license  лицензия источника
 * @param file     имя файла снимка рядом с описанием
 * @param sha256   сумма файла снимка
 */
public record Snapshot(String resource, String name, LocalDate date, String origin, License license,
                       String file, String sha256) {

    /** Прочитать описание снимка из ресурса, например {@code "source/stations.snapshot"}. */
    public static Snapshot load(String resource) {
        Properties p = new Properties();
        // load(Reader) в UTF-8: load(InputStream) читал бы ISO-8859-1 и испортил бы кириллицу в name
        try (var reader = new InputStreamReader(open(resource), StandardCharsets.UTF_8)) {
            p.load(reader);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        return new Snapshot(resource, need(p, "name"), LocalDate.parse(need(p, "date")), need(p, "origin"),
                License.bySpdx(need(p, "license")), need(p, "file"), need(p, "sha256"));
    }

    /** Вход для проверки лицензии (статья 1): что, откуда, под какой лицензией. */
    public Input input() {
        return new Input(name, origin, license);
    }

    /** Байты файла снимка — только если их sha256 совпала с описанием. */
    public byte[] read() {
        // файл лежит в той же папке ресурсов, что и описание
        String path = resource.substring(0, resource.lastIndexOf('/') + 1) + file;
        try (InputStream in = open(path)) {
            return verify(in.readAllBytes());
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** Вернуть байты, если их sha256 совпала с описанием; иначе {@link SnapshotMismatchException}. */
    public byte[] verify(byte[] data) {
        String actual = Hashes.sha256(data);
        if (!actual.equals(sha256)) throw new SnapshotMismatchException(file, sha256, actual);
        return data;
    }

    private static InputStream open(String resource) {
        InputStream in = Snapshot.class.getClassLoader().getResourceAsStream(resource);
        if (in == null) throw new IllegalArgumentException("нет ресурса " + resource);
        return in;
    }

    private static String need(Properties p, String key) {
        String v = p.getProperty(key);
        if (v == null || v.isBlank()) throw new IllegalArgumentException("в описании снимка нет " + key);
        return v.strip();
    }
}
```

```java
// src/main/java/example/velo/snapshot/SnapshotMismatchException.java
package example.velo.snapshot;

/** Файл снимка не тот, что описан: его sha256 не совпала с записанной в описании. */
public final class SnapshotMismatchException extends RuntimeException {
    private final String expected;
    private final String actual;

    public SnapshotMismatchException(String file, String expected, String actual) {
        super("снимок %s не тот, что описан: ожидали sha256 %s, а у файла %s"
                .formatted(file, expected, actual));
        this.expected = expected;
        this.actual = actual;
    }

    /** Сумма из описания снимка. */
    public String expected() {
        return expected;
    }

    /** Сумма байтов, которые пришли на самом деле. */
    public String actual() {
        return actual;
    }
}
```

```java
// src/main/java/example/velo/source/StationSource.java
package example.velo.source;

import example.velo.model.Station;
import example.velo.snapshot.Snapshot;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/**
 * Станции велопроката — из снимка открытых данных города. Другого пути нет: ни адреса, ни сети, только
 * проверенный снимок. Сначала лицензия (статья 1), потом сумма, потом разбор строк.
 */
public final class StationSource {
    /** Описание снимка станций в ресурсах. */
    public static final String SNAPSHOT = "source/stations.snapshot";
    /** Заголовок файла снимка: столбцы источника и их порядок. */
    static final String HEADER = "id\tname\tlat\tlon\tdocks";

    private StationSource() {
    }

    /** Станции из снимка {@link #SNAPSHOT}. */
    public static List<Station> stations() {
        return read(Snapshot.load(SNAPSHOT));
    }

    /** Станции из снимка: лицензия входа проверена, sha256 файла совпала. */
    public static List<Station> read(Snapshot snapshot) {
        new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());
        // read() отдаёт байты, только если сумма совпала, — разбирать непроверенное нечем
        return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
    }

    /** Разобрать текст снимка: заголовок — как у источника, в каждой строке — пять полей. */
    static List<Station> parse(String file, String text) {
        List<String> lines = text.lines().toList();
        if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
            throw new IllegalArgumentException(file + ": заголовок не тот, ждали " + HEADER);
        }
        List<Station> out = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            // -1: не выбрасывать пустые поля в конце строки, иначе потерю поля не заметим
            String[] f = lines.get(i).split("\t", -1);
            if (f.length != 5) {
                String where = file + ":" + (i + 1); // строки считаем с 1, как редактор
                throw new IllegalArgumentException(where + ": полей " + f.length + ", ждали 5");
            }
            out.add(new Station(Integer.parseInt(f[0]), f[1], Double.parseDouble(f[2]),
                    Double.parseDouble(f[3]), Integer.parseInt(f[4])));
        }
        return List.copyOf(out);
    }
}
```

Тесты:

```java
// src/test/java/example/velo/snapshot/SnapshotTest.java
package example.velo.snapshot;

import example.velo.source.License;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class SnapshotTest {

    @Test
    void descriptionSaysWhatWhenAndFromWhere() {
        Snapshot s = Snapshot.load("source/stations.snapshot");

        assertThat(s.name()).startsWith("«Станции велопроката»"); // кириллица прочитана как UTF-8
        assertThat(s.date()).isEqualTo(LocalDate.of(2026, 12, 1));
        assertThat(s.license()).isEqualTo(License.CC_BY_4_0);
        assertThat(s.file()).contains(s.date().toString()); // дата — и в имени файла
    }

    @Test
    void wholeFileIsReturned() {
        assertThat(Snapshot.load("source/stations.snapshot").read()).isNotEmpty();
    }

    /** Источник поправил одну стойку: 30 мест стало 31. Байт изменился один, а сборка уже не идёт. */
    @Test
    void oneChangedByteIsRefused() {
        Snapshot s = Snapshot.load("source/stations.snapshot");
        byte[] data = s.read();
        // ISO-8859-1: один знак — один байт, номер знака и есть номер байта
        int at = new String(data, StandardCharsets.ISO_8859_1).indexOf("\t30\n") + 2;
        data[at] = '1';

        assertThatThrownBy(() -> s.verify(data))
                .isInstanceOf(SnapshotMismatchException.class)
                .hasMessageStartingWith("снимок stations-2026-12-01.tsv не тот, что описан")
                .hasMessageContaining("ожидали sha256 0ba15701");
    }

    @Test
    void missingDescriptionIsAnError() {
        assertThatThrownBy(() -> Snapshot.load("source/tariffs.snapshot"))
                .hasMessage("нет ресурса source/tariffs.snapshot");
    }
}
```

```java
// src/test/java/example/velo/source/StationSourceTest.java
package example.velo.source;

import example.velo.io.Hashes;
import example.velo.model.Station;
import example.velo.snapshot.Snapshot;
import example.velo.snapshot.SnapshotMismatchException;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class StationSourceTest {

    @Test
    void stationsComeFromTheSnapshot() {
        List<Station> stations = StationSource.stations();

        assertThat(stations).hasSize(16);
        assertThat(stations.getFirst())
                .isEqualTo(new Station(1, "Вокзальная площадь", 58.41262, 36.23518, 30));
        assertThat(stations).extracting(Station::id).doesNotHaveDuplicates();
    }

    /** Первой проверяется лицензия: до файла и его суммы дело не доходит. */
    @Test
    void licenseIsAskedBeforeTheFile() {
        Snapshot closed = with(License.CC_BY_NC_4_0, "0000");

        assertThatThrownBy(() -> StationSource.read(closed))
                .hasMessageContaining("запрещает коммерческое использование");
    }

    @Test
    void wrongSumStopsTheBuild() {
        assertThatThrownBy(() -> StationSource.read(with(License.CC_BY_4_0, "0000")))
                .isInstanceOf(SnapshotMismatchException.class);
    }

    /** Сумма сошлась, а столбцы другие: снимок сняли заново, а разбор остался прежним. */
    @Test
    void otherColumnsAreRefused() {
        String swapped = "id\tname\tlon\tlat\tdocks\n1\tЗаря\t36.2\t58.4\t5\n";
        assertThatThrownBy(() -> StationSource.parse("new.tsv", swapped))
                .hasMessageStartingWith("new.tsv: заголовок не тот");

        String shortLine = StationSource.HEADER + "\n1\tЗаря\t58.4\t36.2\n";
        assertThatThrownBy(() -> StationSource.parse("new.tsv", shortLine))
                .hasMessage("new.tsv:2: полей 4, ждали 5");
    }

    @Test
    void sumIsPrintedLikeSha256sum() {
        // printf velo | sha256sum
        String sum = Hashes.sha256("velo".getBytes(StandardCharsets.UTF_8));

        assertThat(sum).startsWith("cd1e45e8b94d27b2").hasSize(64);
    }

    private static Snapshot with(License license, String sha256) {
        return new Snapshot("source/stations.snapshot", "Станции", LocalDate.of(2026, 12, 1),
                "https://opendata.example.org/x", license, "stations-2026-12-01.tsv", sha256);
    }
}
```
