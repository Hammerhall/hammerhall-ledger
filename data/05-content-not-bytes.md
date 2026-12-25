# Содержимое, а не байты: почему у одинаковых данных разная сумма sha256

> «Как сделать свою базу данных» · статья 5 · читать минут 20
>
> **Для кого.** Ты собрал один и тот же файл дважды, а суммы sha256
> разные, и непонятно, изменились ли данные. Для опытов со сжатием хватит
> терминала. Для кода нужны JDK 25, Maven и песочница `velo` после
> [статьи 4](https://hammerhall.io/ledger/data/4-repeatable-randomness).
>
> **Что будет.** Что лежит в файле `.gz`, кроме твоих данных. Вторая сумма,
> по которой видно, те ли это данные. И как одна программа собрала разные
> наборы, хотя её никто не трогал.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем набору две суммы

Список станций велопроката сжали в 9:00 и ещё раз в 9:01. За минуту
в нём не поменяли ни буквы. А суммы двух файлов разошлись с первого же
знака:

```
1634dc5f8f71b99b200087b8192db2fd6802a2517deae9c4417dc77f7db6e393  first.tsv.gz
f6b983017d79b09ab3c4dea2221a62507d7841714b73464b09b7ed703e4a964f  second.tsv.gz
```

Такая строка — сумма sha256. Её считают по всем байтам файла, и стоит
поменяться одному, как она станет другой (статья 2). Здесь она отвечает:
файлы разные. Но спрашивали о другом: данные те же?

А вот случай, где разница настоящая. В открытом репозитории
`hammerhall-data` таблицу броней собрали на двух сборках Java. Программа
одна, вход один, а строк во второй раз вышло на девять больше. Сумма файла
и тут сказала бы одно слово: «разные».

Первая тревога ложная, вторая настоящая, а звучат они одинаково. Различает
их вторая сумма. Если ты пришёл за одним ответом, вот он: считай sha256
не от сжатого файла, а от того, что внутри.

```bash
gunzip -c first.tsv.gz | sha256sum
```

🔑 Сумма файла говорит, доехал ли он целым. Сумма содержимого — те ли в нём
данные.

Станции взяты из набора о прокате велосипедов в выдуманном городе
Ольховске. Велопроката в `hammerhall-data` нет — это пример для статьи.

---

## Часть 1. Одни данные, разные байты

### Что такое gzip

Таблица на миллион строк — это одни и те же слова и цифры, повторённые
много раз. **gzip** находит повторы и записывает их короче. Так зовут
и формат файла, и программу, которая его делает. Данные при этом
не теряются: разожмёшь — получишь тот же текст до последнего знака. Поэтому
большие таблицы раздают файлами `.gz`: качать меньше, а разжать их умеет
любая система.

В Linux и macOS программа уже есть, на Windows она стоит вместе с Git Bash.
`gzip -c` печатает сжатое, `gunzip -c` — разжатое, а исходный файл обе
не трогают.

### Сожми дважды

Возьми список станций из песочницы. Нет песочницы — подойдёт любой
текстовый файл, назови его `station.tsv`:

```bash
mkdir -p target
cp src/main/resources/source/stations-2026-12-01.tsv target/station.tsv
cd target
TZ=UTC touch -t 202612010900 station.tsv
gzip -c station.tsv > first.tsv.gz
TZ=UTC touch -t 202612010901 station.tsv
gzip -c station.tsv > second.tsv.gz
sha256sum first.tsv.gz second.tsv.gz
```

`touch -t` ставит файлу время последней правки. Так не надо ждать минуту.
Последняя команда напечатает две строки, с которых началась статья. У тебя
суммы могут быть свои: программы gzip бывают разные. Смотри на то, что они
не равны. На macOS вместо `sha256sum` пиши `shasum -a 256`.

Теперь содержимое:

```bash
gunzip -c first.tsv.gz | sha256sum
gunzip -c second.tsv.gz | sha256sum
```

```
0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3  -
0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3  -
```

Прочерк стоит на месте имени: текст пришёл не из файла, а от соседней
команды. В Git Bash перед ним ещё звёздочка (статья 2). Суммы равны, и эти уже совпадут с твоими, если файл тот же.

### Десять байтов перед данными

Чем же файлы различаются? Напечатай их первые десять байтов. `od`
показывает байты числами, по две шестнадцатеричные цифры на каждый:

```bash
od -An -tx1 -N 10 first.tsv.gz
od -An -tx1 -N 10 second.tsv.gz
```

```
 1f 8b 08 08 90 8c 0e 6b 00 03
 1f 8b 08 08 cc 8c 0e 6b 00 03
```

Это **заголовок** gzip. Он описан в документе RFC 1952 и стоит в начале
каждого такого файла:

```
1f 8b   08   08   90 8c 0e 6b   00   03
│       │    │    │             │    └─ где сжимали: 3 — Unix
│       │    │    │             └─ насколько старались сжать
│       │    │    └─ время правки: секунды с начала 1970 года, младший байт первым
│       │    └─ что записано дальше: 8 — имя файла
│       └─ способ сжатия
└─ метка «это gzip»
```

Различается один байт, `90` и `cc`. В привычных числах это 144 и 204,
разница — 60 секунд. Одной минуты в заголовке хватило, чтобы сумма
сменилась целиком.

У программы есть флаг `-n`: не записывать ни время, ни имя. На месте
времени тогда нули, по RFC это значит «время неизвестно». С ним оба файла
выйдут одинаковыми.

### Почему одного `-n` мало

Время и имя — не всё, что меняется от сжатия к сжатию. Вот та же таблица,
сжатая тремя способами, и во всех трёх времени нет:

| кто сжал | байтов | сумма файла | сумма содержимого |
|---|--:|---|---|
| `gzip -n` | 494 | `3592ca07…` | `0ba15701…` |
| `gzip -1 -n` | 505 | `7e307fa1…` | `0ba15701…` |
| Java, `GZIPOutputStream` | 493 | `89aaeaa1…` | `0ba15701…` |

Снято на Linux, gzip 1.12 и Java 25. Один текст можно сжать по-разному,
и каждый вариант разожмётся верно. Флаг `-1` просит сжимать быстрее,
а не плотнее. Java зовёт для сжатия библиотеку **zlib**, а какая она,
решает тот, кто собирал твою Java.

⚠️ Поэтому сумму `.gz` не записывают в тест. Обновится Java или сменится
машина, и тест покраснеет, хотя в данных всё на месте. После третьей
ложной тревоги на него перестанут смотреть.

---

## Часть 2. Сумма содержимого

### Считать по дороге

Разжимать таблицу на диск ради суммы не нужно. Текст можно посчитать,
пока он течёт:

```java
public static String sha256Tsv(Path file) throws IOException {
    try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {     // отдаёт разжатый текст
        return sha256(in);
    }
}

private static String sha256(InputStream in) throws IOException {
    MessageDigest sum = sha256();
    in.transferTo(new DigestOutputStream(OutputStream.nullOutputStream(), sum));
    return HexFormat.of().formatHex(sum.digest());
}
```

`DigestOutputStream` прибавляет к сумме каждый байт, который через него
прошёл, и передаёт его дальше. А дальше стоит `nullOutputStream()`, он всё
выбрасывает. В памяти держится только небольшой кусок, и размер файла
не важен.

Сумма самого файла, `Hashes.sha256(file)`, отличается одним: файл в ней
читают как есть, без `GZIPInputStream`.

Весь код — в «Примере целиком» в конце статьи. Там же строки `import`:
в коротких кусках их нет.

### Записать так, чтобы повторилось

Чтобы содержимое совпадало, его надо и писать одинаково. Таблицу пишет
`TsvGzWriter`:

```java
try (var out = new BufferedWriter(new OutputStreamWriter(
        new GZIPOutputStream(Files.newOutputStream(file)), StandardCharsets.UTF_8))) {
    out.write(table.header() + "\n"); // «\n», а не newLine(): у того на Windows — «\r\n»
    for (T row : rows) {
        out.write(table.line(row) + "\n");
        count++;
    }
}
```

* `table.header()` и `table.line(row)` дают текст в формате TSV: одна
  строка таблицы — одна строка файла, между столбцами табуляция (статья
  3);
* кодировка названа вслух, UTF-8;
* конец строки тоже: `\n` на любой системе;
* `GZIPOutputStream` ставит на место времени нули. Документация класса
  об этом молчит, поэтому за нулями следит тест `headerHasNoTime`.

⚠️ Порядок строк — тоже содержимое. Для базы таблица, в которой две строки
поменялись местами, та же самая. Для суммы — другая. Поэтому строки пишут
в одном и том же порядке, например по номеру.

### Спроси обе суммы

Возьми файлы из «Примера целиком» и положи их в `velo` поверх прежних.
Рядом с `pom.xml` сохрани программу:

```java
// TwoSums.java — записать станции в папку и показать обе суммы
import example.velo.io.TsvGzWriter;
import example.velo.schema.VeloSchema;
import example.velo.source.StationSource;

void main(String[] args) throws IOException {
    var info = TsvGzWriter.write(Path.of(args[0]), VeloSchema.STATION, StationSource.stations());
    IO.println("строк " + info.rows() + ", байтов в файле " + info.bytes());
    IO.println("файл        " + info.sha256());
    IO.println("содержимое  " + info.sha256Tsv());
}
```

Если ты всё ещё в папке `target`, вернись: `cd ..`.

```bash
mvn verify
java -cp target/classes TwoSums.java target/out
```

```
строк 16, байтов в файле 493
файл        89aaeaa16b7aca2aa10d3dcb14483c8e7e659138fe7cf816a5eae3ce225ebede
содержимое  0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
```

Вторую сумму ты уже видел, её дал и `gunzip`. Она же записана в файле
`stations.snapshot`. Это описание снимка, то есть копии чужого файла,
с которой набор собирают (статья 2). Программа прочитала снимок, разобрала
его на записи Java и собрала таблицу заново, а в тексте не сдвинулся
ни один знак. Сумма файла у тебя может оказаться другой,
сумма содержимого — нет.

### Когда хватит суммы файла

Для скачивания нужна как раз первая сумма. Оборви его сам: возьми
от файла начало, 400 байтов из 506.

```bash
head -c 400 target/first.tsv.gz > target/broken.tsv.gz
sha256sum target/broken.tsv.gz
gunzip -c target/broken.tsv.gz | sha256sum
```

```
e9ea780619dbca5b10ebaafee9345357415c3ce98e500d2912ba03676cd61835  target/broken.tsv.gz

gzip: target/broken.tsv.gz: unexpected end of file
693e0c3b634a39aaccd9910c87dc3de29039aadcbf24d74d1550f55652590258  -
```

Сумма файла другая, и этого довольно: качай заново. Разжимать ничего
не понадобилось.

⚠️ Посмотри на последнюю строку. `gunzip` пожаловался на обрыв, но начало
таблицы отдать успел, и `sha256sum` честно посчитал сумму обрывка. Когда
содержимое считают такой цепочкой, сначала убеждаются, что файл целый.

### Какой сумме какой вопрос

| вопрос | какая сумма ответит |
|---|---|
| файл скачался целиком? | файла: сравни с той, что опубликована рядом с ним |
| другая машина собрала те же данные? | содержимого |
| после правки в программе данные прежние? | содержимого |
| после обновления Java данные прежние? | содержимого |

В `hammerhall-data` вопросы разделены так же. Выпуск, то есть папку
с готовым набором (статья 1), там проверяет отдельный класс. Комментарий
к нему
([`Expected.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java#L31-L42)),
говорит: «Тождество выпуска — содержимое, от сборки zlib не зависит».
Проще сказать, два выпуска считают одним и тем же, если совпало
содержимое. А сумма сжатого файла там же названа проверкой «скачивания,
а не тождества».

Две сборки, например с Linux и с Windows, сверяет скрипт
[`compare_manifests.py`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/compare_manifests.py#L5-L8).
Разошлось содержимое — он закончит с ошибкой. Разошлись только сжатые
байты — напечатает это для сведения, и сборка останется зелёной.

### Сломай конец строки

Метод `newLine()` на Windows пишет не `\n`, а `\r\n`. Посмотри, что стало бы
с набором: замени в `TsvGzWriter` оба `"\n"` на `"\r\n"` и запусти
`mvn verify`. Вывод сокращён:

```
[ERROR]   TsvGzWriterTest.contentSumIsTheSnapshotSum:49 
expected: "0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3"
 but was: "1cc2fc84675f8996743d05bb1e60f44152be2a150a428cb9cd7a45bbf0fd7972"
[ERROR]   TsvGzWriterTest.textIsUtf8WithUnixLineEnds:96 
…
[ERROR] Tests run: 64, Failures: 2, Errors: 0, Skipped: 0
```

Под вторым тестом AssertJ печатает оба текста, и на глаз они одинаковы.
А в файле семнадцать лишних байтов, по одному на строку. Глаз их не видит,
сумма видит. Верни `"\n"` на место.

---

## Часть 3. Программа та же, а данные другие

### Девять строк

Теперь второй случай из начала статьи. Его записали в
[описании коммита](https://github.com/Hammerhall/hammerhall-data/commit/429b81ac47b0641e44690e64adfb41cac2b0ddf2):

> Отбор броней зависит от базы часовых поясов JDK: на TZDB 2025b модель
> оставляет 22 095 475 броней вместо 22 095 484

**База часовых поясов** (tz database, или tzdata) — это таблица, где для
каждого города записано, на сколько часов он отстоит от UTC, общего
времени, и когда это менялось. Правила пишут государства: одно отменило
летнее время, другое сменило пояс. Тогда выходит новая база. У Java своя
копия внутри, и свежая приезжает с новой сборкой JDK. `2025b` — номер
такой базы.

При чём здесь брони? В набор попадают не все. В праздники программа
оставляет все, в остальные дни — часть, и доля зависит от месяца и дня
недели. А день она считает по местному времени вылета
([`Selection.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/src/main/java/io/hammerhall/data/air/select/Selection.java#L200)):

```java
// hammerhall-data: air/src/main/java/io/hammerhall/data/air/select/Selection.java
LocalDate local = Instant.ofEpochSecond(dep).atZone(zone[a]).toLocalDate();
```

`dep` — момент вылета, `zone[a]` — пояс аэропорта. Представь город, где
правило сдвинулось на час. Вылет в половине двенадцатого ночи тридцатого
июня станет вылетом первого июля, а у июля доля своя:

```
момент вылета → база поясов → местная дата → доля для этого дня → бронь остаётся или нет
```

В коде никто ничего не менял. Обновилась Java, и на границах суток часть
броней решилась иначе.

Сумма содержимого здесь разойдётся по делу: данные правда другие.

💡 Какая база у твоей Java, покажет программа из двух строк:

```java
// Zones.java — версия Java и её базы часовых поясов
void main() {
    IO.println(System.getProperty("java.version"));
    IO.println(java.time.zone.ZoneRulesProvider.getVersions("UTC").lastEntry().getKey());
}
```

```bash
java Zones.java
```

```
25.0.5.1
2026f
```

Это сборка из Ubuntu. У другой сборки с тем же номером база может быть своя:
Oracle кладёт в 25.0.5.1 базу `2026e`.

### Что ещё протекает из машины

Пояса — не единственное, что программа берёт не из своего кода и не
из входа:

| что протекло | что меняется в наборе | как закрыть |
|---|---|---|
| часовой пояс машины | дата у событий около полуночи | назвать пояс самому, а не брать `ZoneId.systemDefault()` |
| язык системы | запятая вместо точки в дробях | `Locale.ROOT` (статья 3) |
| конец строки | лишний `\r` в каждой строке | писать `"\n"` |
| порядок в `Set.of` и `Map.of` | строки идут в другом порядке | отсортировать перед записью |
| часы | «сегодня» у каждой сборки своё | дату задать параметром набора |

Порядок `Set.of` проверить легко: напечатай `Set.of("station", "bike",
"rider", "ride")` несколько раз подряд. Программа одна, а порядок меняется
от запуска к запуску, и документация его не обещает.

### Закрепить сборку

Базу поясов из программы не выкинешь, без неё нет местных дат. Поэтому
закрепляют саму Java. Вот как это записано в `hammerhall-data`
([`data.yml`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L46-L49)):

```yaml
# hammerhall-data: .github/workflows/data.yml, сокращено
# Точная сборка JDK: от неё зависят tzdata (пояса городов) и встроенная zlib (байты gzip). Менять — осознанно,
# вместе с новой версией генератора или повторной заморозкой ожиданий. …
JAVA_VERSION: '25.0.4+7.0.LTS'
```

Указана не «Java 25», а сборка до последней цифры. Ожидания — это суммы
содержимого и числа строк, записанные в репозитории (о них статья 13),
а заморозить их — значит записать заново. Захотел обновить Java —
пересобери набор и сравни содержимое. Совпало — меняй спокойно.
Не совпало — реши, нужен ли тебе новый набор, и назови его новой версией.

### Чем платим

* **Время.** Чтобы посчитать содержимое, файл надо разжать. `velo` читает
  его дважды, по разу на каждую сумму. Для больших таблиц обе суммы считают
  на лету, пока файл пишется.
* **Сумма говорит «другое» и не говорит, что именно.** Рядом с ней держат
  число строк: девять лишних броней видны сразу.
* **Сумма строже, чем нужно базе.** Для неё `5.0` и `5.00` — разные данные.
  Поэтому вид каждого значения решают один раз, в описании схемы.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Два файла `.gz` с одной таблицей, суммы разные. Что в них могло
   отличаться, кроме данных?
2. Почему флаг `-n` не спасает, если вторую сборку делали на другой машине?
3. Тест сравнивает сумму `.gz` с записанной. Когда он покраснеет зря и чем
   это плохо?
4. Ты скачал таблицу и хочешь знать, не оборвалось ли скачивание. Какая
   сумма ответит и почему не вторая?
5. В таблице поменялись местами две строки. Что скажет сумма содержимого
   и что сказала бы база?
6. Как обновление Java изменило число броней, если программу не трогали?
7. Что ещё, кроме базы поясов, программа может незаметно взять у машины?

---

## Что дальше

[Статья 6 «Номера, которые не съезжают»](https://hammerhall.io/ledger/data/6-stable-ids):
набор продлили на месяц, и сумма содержимого сменилась, как и должна. Но
вместе с новыми поездками новые номера получили и старые.

## Первоисточники

* [RFC 1952](https://www.rfc-editor.org/rfc/rfc1952) — формат gzip,
  раздел 2.3: все поля заголовка;
* [GNU gzip](https://www.gnu.org/software/gzip/manual/gzip.html) —
  флаги программы, в том числе `-n` и `-1`;
* [Java 25: DigestOutputStream](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/DigestOutputStream.html) —
  как посчитать сумму на лету;
* [IANA: Time Zone Database](https://www.iana.org/time-zones) — откуда
  берётся база часовых поясов и какая сейчас последняя;
* [Версии tzdata в JDK](https://ops.java/tzdata) — какая база лежит
  в какой сборке Java от Oracle.

---

## Пример целиком

Это песочница `velo` после статьи 5: `Hashes.java` из статьи 2 теперь умеет
считать обе суммы, `TsvGzWriter`, тест к нему и настройка
JUnit — новые. Остальные файлы статей 1–4 и `pom.xml` не меняются. Программы `TwoSums.java` и `Zones.java`
напечатаны в тексте целиком, в сборку они не входят.

Обе суммы:

```java
// src/main/java/example/velo/io/Hashes.java
package example.velo.io;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.DigestOutputStream;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.zip.GZIPInputStream;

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

    /** sha256 файла как он есть. У {@code .gz} это сумма сжатых байтов: доехал ли файл целым. */
    public static String sha256(Path file) throws IOException {
        try (InputStream in = Files.newInputStream(file)) {
            return sha256(in);
        }
    }

    /** sha256 содержимого {@code .tsv.gz} — разжатого текста: те же ли это данные. */
    public static String sha256Tsv(Path file) throws IOException {
        try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            return sha256(in);
        }
    }

    private static String sha256(InputStream in) throws IOException {
        MessageDigest sum = sha256();
        // сам текст никуда не пишем (nullOutputStream): по дороге его считает DigestOutputStream
        in.transferTo(new DigestOutputStream(OutputStream.nullOutputStream(), sum));
        return HexFormat.of().formatHex(sum.digest());
    }

    /** Новый подсчёт sha256: {@code MessageDigest} копит состояние, поэтому на каждый подсчёт — свой. */
    private static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            // SHA-256 обязана быть в любой JDK (javadoc MessageDigest) — сюда не попадём
            throw new IllegalStateException(e);
        }
    }
}
```

Запись таблицы:

```java
// src/main/java/example/velo/io/TsvGzWriter.java
package example.velo.io;

import example.velo.schema.Table;

import java.io.BufferedWriter;
import java.io.IOException;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.zip.GZIPOutputStream;

/**
 * Пишет таблицу в {@code <таблица>.tsv.gz}: текст в UTF-8, столбцы через табуляцию, строки через {@code \n},
 * всё вместе сжато gzip. Времени сборки в файле нет: {@code GZIPOutputStream} оставляет на его месте нули.
 */
public final class TsvGzWriter {
    private TsvGzWriter() {
    }

    /**
     * Что получилось.
     *
     * @param file      имя файла
     * @param table     таблица
     * @param rows      строк данных, без заголовка
     * @param bytes     размер сжатого файла
     * @param sha256    сумма файла: доехал ли он целым
     * @param sha256Tsv сумма содержимого: те же ли это данные
     */
    public record Info(String file, String table, long rows, long bytes, String sha256, String sha256Tsv) {
    }

    /** Записать таблицу в папку {@code dir}. Одинаковые строки в одном порядке — одинаковое содержимое. */
    public static <T> Info write(Path dir, Table<T> table, Iterable<T> rows) throws IOException {
        Files.createDirectories(dir);
        Path file = dir.resolve(table.name() + ".tsv.gz");
        long count = 0;
        try (var out = new BufferedWriter(new OutputStreamWriter(
                new GZIPOutputStream(Files.newOutputStream(file)), StandardCharsets.UTF_8))) {
            out.write(table.header() + "\n"); // «\n», а не newLine(): у того на Windows — «\r\n»
            for (T row : rows) {
                out.write(table.line(row) + "\n");
                count++;
            }
        }
        // файл закрыт — теперь его можно перечитать и посчитать обе суммы
        return new Info(file.getFileName().toString(), table.name(), count, Files.size(file),
                Hashes.sha256(file), Hashes.sha256Tsv(file));
    }
}
```

Тесты:

```java
// src/test/java/example/velo/io/TsvGzWriterTest.java
package example.velo.io;

import example.velo.schema.VeloSchema;
import example.velo.snapshot.Snapshot;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HexFormat;
import java.util.zip.Deflater;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;

class TsvGzWriterTest {
    @TempDir
    Path dir;

    private TsvGzWriter.Info stations(String folder) throws IOException {
        return TsvGzWriter.write(dir.resolve(folder), VeloSchema.STATION, StationSource.stations());
    }

    private static byte[] unzip(Path file) throws IOException {
        try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            return in.readAllBytes();
        }
    }

    /** Две сборки подряд — два одинаковых файла: в них нет ни времени, ни имени машины. */
    @Test
    void twoRunsGiveTheSameFile() throws IOException {
        assertThat(stations("first")).isEqualTo(stations("second"));
    }

    /** Станции мы не меняли — и сумма содержимого та же, что у снимка источника. */
    @Test
    void contentSumIsTheSnapshotSum() throws IOException {
        TsvGzWriter.Info info = stations("out");

        assertThat(info.rows()).isEqualTo(16);
        assertThat(info.sha256Tsv()).isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
        assertThat(info.sha256()).isNotEqualTo(info.sha256Tsv());
    }

    /** Заголовок gzip — 10 байт: 1f 8b — «это gzip», 08 — способ сжатия, байты 5–8 — время, у нас нули. */
    @Test
    void headerHasNoTime() throws IOException {
        stations("out");
        byte[] file = Files.readAllBytes(dir.resolve("out/station.tsv.gz"));

        assertThat(HexFormat.ofDelimiter(" ").formatHex(file, 0, 8)).isEqualTo("1f 8b 08 00 00 00 00 00");
    }

    /** Другая сила сжатия: файл другой, содержимое то же. */
    @Test
    void otherCompressionKeepsTheContentSum() throws IOException {
        TsvGzWriter.Info info = stations("out");
        Path fast = dir.resolve("fast.tsv.gz");
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(fast)) {
            {
                def.setLevel(Deflater.BEST_SPEED); // сила сжатия доступна только наследнику
            }
        }) {
            out.write(unzip(dir.resolve("out/station.tsv.gz")));
        }

        assertThat(Hashes.sha256(fast)).isNotEqualTo(info.sha256());
        assertThat(Hashes.sha256Tsv(fast)).isEqualTo(info.sha256Tsv());
    }

    /** Программа, которая пишет в заголовок время, каждый раз даёт другой файл с теми же данными. */
    @Test
    void timeInTheHeaderChangesOnlyTheFileSum() throws IOException {
        TsvGzWriter.Info info = stations("out");
        byte[] file = Files.readAllBytes(dir.resolve("out/station.tsv.gz"));
        file[4] = 1; // «собрано 1 января 1970 года, 00:00:01»
        Path dated = Files.write(dir.resolve("dated.tsv.gz"), file);

        assertThat(Hashes.sha256(dated)).isNotEqualTo(info.sha256());
        assertThat(Hashes.sha256Tsv(dated)).isEqualTo(info.sha256Tsv());
    }

    @Test
    void textIsUtf8WithUnixLineEnds() throws IOException {
        stations("out");
        String text = new String(unzip(dir.resolve("out/station.tsv.gz")), StandardCharsets.UTF_8);

        assertThat(text).startsWith("id\tname\tlat\tlon\tdocks\n1\tВокзальная площадь\t").endsWith("\t14\n");
        assertThat(text).doesNotContain("\r");
    }
}
```

Файлы теста лежат во временной папке, `@TempDir`, и JUnit её потом удаляет.
На Windows это выходит не всегда: стёртый файл пропадает, только когда
его закроет последняя программа, а до тех пор папка не пуста. Данные тут
ни при чём, поэтому велим JUnit предупредить, а не ронять тест.
`src/test/resources/junit-platform.properties`:

```properties
junit.jupiter.tempdir.deletion.strategy.default=org.junit.jupiter.api.io.TempDirDeletionStrategy$IgnoreFailures
```

Свой незакрытый файл в тесте теперь тоже выдаст только предупреждение
`Failed to delete all temporary files`. Увидел его не на Windows — ищи,
что забыл закрыть.
