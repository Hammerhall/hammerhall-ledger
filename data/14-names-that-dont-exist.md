# Имена, которых нет: выдуманные люди в тестовых данных и внутренние слова в выпуске

> «Как сделать свою базу данных» · статья 14 · читать минут 25
>
> **Для кого.** В твоих данных есть люди, и их надо как-то назвать. Или
> рядом с таблицами лежит описание, а в нём — слова, которых снаружи знать
> не должны. Чтобы повторить, нужны JDK 25, Maven и песочница `velo` после
> [статьи 13](https://hammerhall.io/ledger/data/13-check-after-download).
>
> **Что будет.** Как составить фамилию, за которой не стоит живой человек.
> Проверка, которая находит внутреннее имя в готовом выпуске и сама его
> не выдаёт. И её граница: почему отпечаток слова — не шифр.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем проверять имена

Человек скачал данные велопроката, открыл `SOURCE.md` и в последней строке
прочёл: «Собрано программой Pedalnik». Снаружи этого слова никто не знал.
Так в прокате зовут свою программу, в ней ведут ремонт велосипедов. Теперь
её имя лежит у каждого, кто скачал выпуск.

Имя программы — не пароль, дверь им не откроешь. Но по нему уже можно
искать: в вакансиях, на форумах, в адресах сайтов. И назад его не забрать,
файл разошёлся.

Прокат в городе Ольховске выдуман вместе с программой. Велопроката
в `hammerhall-data` нет — это пример для статьи. А генератор `velo`
настоящий, и с именами у него есть вторая забота. Вот его таблица клиентов
после статьи 13:

```bash
rm -rf out && java -cp target/classes example.velo.Main out small
gzip -dc out/rider.tsv.gz | head -4
```

```
…
id	name	joined
1	Клиент 1	2025-10-01
2	Клиент 2	2025-10-01
3	Клиент 3	2025-10-01
```

Вместо `…` генератор напечатает, что собрал. «Клиент 1» никого не заденет,
но и на человека не похож. По такой таблице не проверить ни поиск
по фамилии, ни письмо с обращением. Рука тянется взять имена из боевой
базы, той, с которой программа работает каждый день. А там живые люди.

Выходит две задачи. Людей для набора надо выдумать. Внутренние слова надо
из него не выпустить.

Если ты пришёл за одним ответом, вот он. Фамилию составляй из кусков,
которые в жизни вместе не встречаются, а куски выбирай по номеру клиента.
Готовую папку перед выкладкой просматривай программой целиком, вместе
со сжатыми таблицами. Список запретных слов для неё храни отпечатками.
Но секретов отпечаткам не доверяй: короткое слово по ним подбирают.

Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Выдумать человека

### Откуда берут имена

Способов три, и у каждого своя цена:

| откуда имя | на кого укажет | чем платим |
|---|---|---|
| боевая база, строки перемешаны | на своих же клиентов | люди в наборе настоящие |
| частое имя и частая фамилия, наугад | ни на кого, но тёзка найдётся | в строке больше не должно быть ничего настоящего |
| фамилия из двух выдуманных кусков | ни на кого | звучит как в сказке |

Перемешать боевую базу — худший путь. Редкая фамилия узнаётся и без имени,
а рядом с ней лежат дата, адрес и сумма.

Второй путь обычный. Так названы клиенты аукционного дома
в `hammerhall-data`. В комментарии к списку имён сказано: «сочетание
случайно и ни на кого не указывает». Полная тёзка выдуманной Анны
Кузнецовой наверняка живёт на свете. Беды в этом нет, пока выдумано и всё
остальное: покупки, адрес, день рождения.

Для `velo` возьмём третий путь. По фамилии Спицограй сразу видно, что это
пример. Снимок экрана с ней никто не примет за утечку.

### Фамилия из двух кусков

Именами занят новый класс `NameGen`. В нём три списка: 13 имён, 12 корней
из велосипедного хозяйства и 6 окончаний:

```java
static final List<String> ROOT = List.of("Спиц", "Втул", "Обод", "Цеп", "Рам", "Рул", "Трос", "Педал",
        "Шин", "Звон", "Седл", "Вил");
/** Окончания без рода: подходят и Анне, и Борису. */
static final List<String> END = List.of("олёт", "огон", "овей", "освет", "ограй", "охват");
```

Из каждого списка метод `pick` берёт по слову наугад:

```java
public NameGen(Streams streams) {
    stream = streams.stream("rider.name");             // свой поток: чужих чисел не сдвинет
}
…
public String name(long riderId) {
    SplitMix64 r = stream.at(riderId);                 // числа берём по номеру клиента
    return pick(FIRST, r) + " " + pick(ROOT, r) + pick(END, r);
}
```

`Streams` и `SplitMix64` — из
[статьи 4](https://hammerhall.io/ledger/data/4-repeatable-randomness).
Случайные числа там берут по адресу, а не из общей очереди. Здесь адрес —
имя потока `rider.name` и номер клиента. Поэтому клиент 7 при каждой сборке
получит одно и то же имя, сколько бы клиентов ни добавилось после него.

Возьми из «Примера целиком» три файла: `NameGen`, `Riders` и `VeloData`.
Остальное пока оставь от статьи 13. Собери код и выпуск:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
gzip -dc out/rider.tsv.gz | head -6
```

```
…
id	name	joined
1	Олег Спицограй	2025-10-01
2	Егор Вилогон	2025-10-01
3	Дина Звонограй	2025-10-01
4	Анна Рамосвет	2025-10-01
5	Анна Втулолёт	2025-10-01
```

⚠️ Живая фамилия получается и случайно. Первым просится окончание «ын»,
а «Спиц» с ним — это Спицын, обычная русская фамилия. Поэтому окончания
взяты непривычные, а все сочетания прочитаны глазами. Их всего 72, это одна
страница.

Доказать, что такой фамилии нет нигде, нельзя. Похожие по строению бывают:
Дармограй, Волкогон. Набор обещает меньше: имя ни с кого не списано.

### Тёзки и номер

Сочетаний 13 × 12 × 6 = 936. Профиль, то есть размер набора
([статья 9](https://hammerhall.io/ledger/data/9-three-sizes)), решает,
сколько клиентов их поделят:

| профиль | клиентов | разных имён | клиентов, у которых есть тёзка |
|---|--:|--:|--:|
| `small` | 69 | 64 | 10 |
| `medium` | 688 | 475 | 378 |
| `full` | 6875 | 936 | 6871 |

Смотри на первую строку. Имён 936, клиентов всего 69, а тёзки уже есть.
Всё потому, что совпасть может любая пара клиентов, а пар много:

```
пар из 69 клиентов:   69 × 68 / 2 = 2346
совпадений в среднем: 2346 / 936 ≈ 2,5
```

Выпало пять пар, такое бывает.

Чинить это не нужно. В боевой базе тёзки тоже есть, и запрос, который ищет
клиента по имени, на таком наборе ошибётся сразу. Клиента определяет номер,
а не имя.

### Набор изменился, и тест это заметил

Запусти `mvn verify`. Сборка красная, упал `ExpectedTest` из статьи 13:

```
expected:
…
  rider	69	807e4d29112cd6826b872f33fb2d62ab4facd9247ea20dd71f4d93b98c5c6029
…
 but was:
…
  rider	69	e196ceeae2260044a9ceeccb78abe997a6a5db1aa7ef21d1712c0a9d1911daef
```

Всё верно. Ожидания — записанные в репозитории суммы, по которым видно,
тот ли это набор
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).
Имена стали другими, значит, и набор другой. На этот раз мы поменяли его
нарочно, поэтому перепиши ожидания для всех трёх размеров. За это отвечает
слово `freeze` в конце команды:

```bash
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
```

Если песочница у тебя в git, посмотри, что поменялось:
`git diff --stat expected`.

```
 expected/velo-data-v1-full.tsv   | 2 +-
 expected/velo-data-v1-medium.tsv | 2 +-
 expected/velo-data-v1-small.tsv  | 2 +-
 3 files changed, 3 insertions(+), 3 deletions(-)
```

В каждом файле сменилась одна строка, `rider`. Станции, велосипеды
и поездки прежние до последнего знака: их потоков новые имена не тронули.

Версия осталась `velo-data-v1`, потому что этот выпуск ещё никто не скачал.
После публикации та же правка стала бы `velo-data-v2`.

---

## Часть 2. Слово, которое уезжает вместе с данными

### Где оно прячется

Чаще всего внутреннее имя приносит не генератор, а человек. Мест
несколько:

* описание, которое пишут руками, — случай с `Pedalnik`;
* имя файла: его дают программе, а смотрят на него последним;
* значение в столбце вроде «кто записал»;
* комментарий к таблице или столбцу.

Перечитать всё это глазами перед каждой выкладкой не выйдет. Обычный поиск
по папке тоже подведёт. Собери `small` ещё раз и поищи фамилию, которая
в таблице точно есть:

```bash
rm -rf out && java -cp target/classes example.velo.Main out small
grep -r Спицограй out; echo $?
gzip -dc out/rider.tsv.gz | grep -c Спицограй
```

```
…
1
2
```

Единица — код выхода `grep`: не нашёл ничего. Двойка — сколько таких
клиентов в таблице на самом деле. `grep` прочёл все файлы, но в них лежат
сжатые байты. С большой таблицей ещё труднее: она разрезана на части,
и по одной части её не распаковать
([статья 12](https://hammerhall.io/ledger/data/12-release)).

### Читать то, что прочтёт скачавший

🔑 Проверяй готовую папку, а не код, который её собрал. Скачают именно её.

В `velo` это делает класс `PublicNames`. Его метод `scan` обходит файлы
выпуска и складывает слова во множество `Set`:

```java
try (InputStream raw = Parts.open(dir.resolve(name));                              // части — склеенными
     InputStream in = name.endsWith(".gz") ? new GZIPInputStream(raw) : raw;       // сжатое — разжатым
     BufferedReader r = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
    r.lines().forEach(line -> words(line, words));
}
count(name, words, latin, cyrillic, hits);             // сколько из них внутренние
```

Слово здесь — буквы, идущие подряд. Повторы множество отбрасывает,
и каждое слово файла проверяется один раз. Выгода большая: в четырёх
таблицах `full` 118 727 строк вместе с заголовками, а разных слов — 136.
Остальное — номера, даты и цены.

Когда звать проверку? Папка должна быть уже собрана, а манифест, опись
выпуска, ещё не записан. Статья 12 договорилась: есть в папке
`manifest.json` — выпуск дособран. Негодному выпуску он не положен.
Поэтому в `Release` проверка встала прямо перед последней записью:

```java
last.orThrow(dir, m.toJson()); // отказала — манифеста не будет: выпуск не дособран
m.write(dir);
```

`last` — последняя проверка, её передаёт `Main`:

```java
Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
```

Файла манифеста ещё нет, но внутреннее имя могло попасть и в него. Поэтому
его текст, `m.toJson()`, проверка получает отдельно.

### Список, который всё рассказал сам

Проверке нужен список запретных слов. Напрашивается положить его рядом:
строкой в коде или файлом `forbidden.txt`. Но код генератора открыт, и такой
список — утечка похуже описания. В описание попало одно имя, а здесь они
собраны все, да ещё с пометкой, что их скрывают.

Поэтому вместо слов в коде лежат их отпечатки. **Отпечаток** (fingerprint)
слова — короткая строка, которую из него считает программа. В `velo` это
первые 16 знаков суммы sha256, той самой, которой в
[статье 2](https://hammerhall.io/ledger/data/2-source-snapshot) закрепили
снимок. Одинаковые слова дают одинаковые отпечатки, и проверка сравнивает
их, не зная самих слов:

```java
static final Set<String> LATIN = Set.of("1d61cc1eedad292a", "d658c2a45c42e12a");
```

Считается он в три строки:

```java
byte[] bytes = word.toLowerCase(Locale.ROOT).getBytes(StandardCharsets.UTF_8);
byte[] d = MessageDigest.getInstance("SHA-256").digest(bytes);
return HexFormat.of().formatHex(d, 0, 8); // 8 байт — 16 знаков
```

`HexFormat` из JDK записывает каждый байт двумя знаками. Слово сначала
переводят в строчные буквы, иначе `Pedalnik` и `pedalnik` разошлись бы. Свой
отпечаток посчитай в терминале:

```bash
printf velo | sha256sum | cut -c1-16
```

```
cd1e45e8b94d27b2
```

⚠️ Бери `printf`, а не `echo`. `echo` добавит к слову перевод строки,
и выйдет другой отпечаток, `0ef5ac59b62d797b`. Проверка с ним не найдёт
ничего и об этом не скажет.

⚠️ Следи, чтобы слово не осталось рядом с отпечатком: в комментарии,
в имени теста, в сообщении коммита. Тесты песочницы проверяют поиск
на словах `zebra` и `ёжик`, а настоящих имён не называют.

### Поймать `Pedalnik`

Возьми остальные файлы из «Примера целиком» и запусти `mvn verify`. Теперь
сборка зелёная, в ней 156 тестов. Повтори ошибку из начала статьи:

```bash
cp release/SOURCE.md target/SOURCE.md                         # запасная копия
echo "Собрано программой Pedalnik." >> release/SOURCE.md
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
ссылок проверено 5036
Exception in thread "main" java.lang.IllegalStateException: внутренние имена в выпуске, по файлам: {SOURCE.md=1}
```

Сборка встала с кодом 1. В сообщении есть файл и число, а слова нет,
и это нарочно. Лог сборки открытого проекта читает кто угодно. Напечатай
проверка находку, она выдала бы имя сама. Тебе хватит и файла: своё слово
ты в нём узнаешь.

⚠️ Папка `out` после отказа осталась, в ней все таблицы и тексты.
Нет только `manifest.json`, и по этому признаку негодный выпуск узнают даже
без лога. Порядок двух строк в `Release` держит тест
`refusedReleaseHasNoManifest`: поменяй их местами, и он покраснеет.

Папку удали, а описание верни:

```bash
rm -rf out && cp target/SOURCE.md release/SOURCE.md
```

---

## Часть 3. Что считать совпадением

### Кусок слова или слово целиком

В коде имена редко стоят сами по себе. Их склеивают: `zebra_log`,
`SuperZebra`. А русские слова меняют окончания. Поэтому латиницу
и кириллицу `PublicNames` ищет по-разному. Вот таблица из теста, внутренние
имена в нём — `zebra` и `ёжик`:

| текст | нашлось | почему |
|---|---|---|
| `Zebra` | да | регистр не важен |
| `superzebras` | да | латиницу ищем и внутри слова |
| `СуперZebraПро` | да | русские буквы по краям не мешают |
| `zeb ra` | нет | это два слова |
| `Ёжик в тумане` | да | кириллица, слово целиком |
| `ёжики` | нет | другое слово |
| `Ёжиков` | нет | и это другое: похоже на фамилию |

Ищи мы и русские имена внутри слов, выпуск встал бы на первом же клиенте
Ёжикове. За тишину платим: «Собрано Ёжиком» проверка пропустит. Важному
русскому имени допиши отпечатки всех падежей.

С латиницей другая трудность. У отпечатка нельзя спросить, есть ли внутри
`zebra`: лишняя буква меняет его целиком. Приходится перебирать куски слова
и считать отпечаток каждого:

```java
for (int a = 0; a < s.length(); a++) { // латиница — с каждого места внутри слова
    for (int b = a + 1; b <= s.length() && isLatin(s.charAt(b - 1)); b++) {
        if (b - a >= MIN_LATIN && latin.contains(fingerprint(s.substring(a, b)))) return true;
    }
}
```

`MIN_LATIN` — самый короткий кусок, в `velo` пять букв. В слове
`superzebras` таких кусков 28, и на каждый нужен свой sha256. Вот где
выручает множество: слов 136, а не сотни тысяч.

### Слово, которое сложилось само

В `hammerhall-data` имена поначалу проверяли только на маленьком профиле.
Потом проверку включили и на полном: на сотнях миллионов строк коды случайно
складываются в слова, а на `small` этого не видно.

Случайных кодов в `velo` нет, поэтому поставим отдельный опыт. Пусть
у каждой поездки есть код из шести латинских букв. Сколько раз в нём
встретится `zebra`? Сохрани рядом с `pom.xml`:

```java
// RandomCodes.java — сколько раз случайный код сложится в слово
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

void main() {
    SplitMix64 random = new Streams(42).stream("kody").at(1);
    int found = 0;
    for (int row = 1; row <= 100_000_000; row++) {
        char[] code = new char[6];                            // код из шести случайных латинских букв
        for (int i = 0; i < code.length; i++) code[i] = (char) random.between('a', 'z');
        if (new String(code).contains("zebra")) found++;
        if (row == 1_200 || row == 1_000_000 || row == 100_000_000) IO.println(row + " строк: " + found);
    }
}
```

```bash
java -cp target/classes RandomCodes.java
```

```
1200 строк: 0
1000000 строк: 0
100000000 строк: 22
```

То же выходит и на бумаге. Слово из пяти букв встаёт в код из шести двумя
способами, а сочетаний из пяти букв — 26 в пятой степени:

```
26 × 26 × 26 × 26 × 26 = 11 881 376
11 881 376 / 2         ≈ одно слово на 6 миллионов кодов
```

В `small` 1209 поездок, и такого совпадения там не увидеть. На ста
миллионах строк жди около семнадцати, у нас вышло 22. Поэтому проверку,
которая зелёная на маленьком наборе, повторяют на полном.

Никакой утечки тут нет, но выпуск встанет. Выходов три:

* **Сменить буквы кода.** Без гласных слово не сложится.
* **Пропустить столбец, но вслух.** В `hammerhall-data` поле, взятое
  у внешнего источника как есть, помечают в описании схемы. Проверка его
  значения пропускает и пишет, какие. Заголовки и тексты она смотрит всегда.
* **Убрать имя из списка.** Это худший выход: вместе с ложной тревогой
  уйдёт и настоящая.

### Испортить саму проверку

Проверка, которая ничего не находит, выглядит так же, как чистый выпуск.
Поэтому её тоже ломают. Замени в `scan` строку, где открывают сжатый файл:

```java
// фрагмент: сломанная строка
InputStream in = raw;                                         // забыли разжать
```

Выпуск соберётся, и в конце будет «внутренних имён нет». Зато `mvn verify`
покраснеет. Тест кладёт `Superzebra` в сжатую таблицу, режет её на части
и ждёт, что имя найдут в двух файлах:

```
[ERROR]   PublicNamesTest.scanReadsGzipAndPartsButDoesNotPrintWords:59
Actual and expected should have same size but actual size is:
  1
while expected size is:
  2
Actual was:
  {"SOURCE.md"=1}
Expected was:
  ["SOURCE.md"=1, "riders.tsv.gz"=1]
```

Верни строку на место.

---

## Часть 4. Отпечаток — не шифр

### Догадку легко проверить

Из отпечатка слово не вычислить: sha256 работает в одну сторону. Но этого
и не нужно. Возьми из кода `velo` первый отпечаток, `1d61cc1eedad292a`,
и проверь догадку:

```bash
printf pedalnik | sha256sum | cut -c1-16
```

```
1d61cc1eedad292a
```

Совпало. Кто угадал слово, получил и подтверждение: да, это имя скрывают.

Догадок может быть много. Миллион отпечатков наша машина считает
за секунду-другую, а имена программ люди сочиняют из обычных слов. Взять список
таких слов и пройти его целиком может любой. То же о почте и телефонах пишет
[Федеральная торговая комиссия США](https://ftc.gov/policy/advocacy-research/tech-at-ftc/2024/07/no-hashing-still-doesnt-make-your-data-anonymous):
вариантов мало, и хеш подбирают перебором.

🔴 Отпечаток убирает слово с глаз, но не прячет его. Годится он
для нежелательного, а для секретного — нет.

### Что куда

| что нельзя выпустить | что будет, если узнают | где держать список |
|---|---|---|
| имя своей программы | неловко | отпечатки в коде |
| название сделки, о которой ещё не объявили | дорого | вне репозитория, проверка у себя перед выкладкой |
| имена живых клиентов | закон и доверие | нигде: их не должно быть и на входе |
| пароль или ключ | опасно | это не имя: смени его сразу |

Между первой и второй строкой есть середина — отпечаток с ключом. К слову
перед подсчётом подмешивают секретную строку, и без неё догадку
не проверить. Но тогда проверка работает только там, где лежит ключ.
Человек со стороны соберёт твой код, а имён не проверит.

### Чего проверка не найдёт

Она ищет то, что ей назвали. Мимо пройдут новое имя, которого ещё нет
в списке, слово с опечаткой, русское слово в другом падеже и надпись
на картинке. Сообщений коммитов она тоже не читает.

`velo` смотрит только папку выпуска. В `hammerhall-data` похожий тест
обходит и сам репозиторий: код, комментарии, тексты. Сообщение у него
устроено так же, файл и число:

```java
// фрагмент: hammerhall-data, DatasetContract.java, строка 277
assertEquals(Map.of(), scan.hits(), "внутренние имена в репозитории (файл → число слов)");
```

💡 Заведи правило для новых имён: придумал внутреннее название — в тот же
день допиши отпечаток. Потом про него никто не вспомнит.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем случайное сочетание частых имени и фамилии лучше перемешанной
   боевой базы? При каком условии оно безопасно?
2. Сочетаний имени и фамилии 936, а клиентов в `small` 69. Почему тёзки
   всё равно нашлись?
3. Изменили только имена клиентов. Какие файлы ожиданий поменялись,
   сколько строк в каждом и почему поездки остались прежними?
4. Почему `grep -r` по папке выпуска не нашёл фамилию, которая
   в таблице есть?
5. Проверка нашла имя, но назвала только файл. Почему она не печатает
   само слово?
6. Латиницу ищут внутри слова, а кириллицу — целым словом. Что сломалось бы,
   если искать наоборот?
7. Проверка имён зелёная на `small`. Почему её повторяют на полном наборе?
8. Отпечаток нельзя превратить обратно в слово. Почему прятать им
   название будущей сделки всё равно нельзя?

---

## Что дальше

[Статья 15 «Спецификация, код и сверка»](https://hammerhall.io/ledger/data/15-spec-code-reconcile):
в `SOURCE.md` остались слова и числа, которые писал человек. Набор с тех пор
менялся. Кто заметит, что описание врёт?

## Первоисточники

* [FTC: No, hashing still doesn't make your data anonymous](https://ftc.gov/policy/advocacy-research/tech-at-ftc/2024/07/no-hashing-still-doesnt-make-your-data-anonymous) —
  почему хеш почты или телефона не прячет человека;
* [Article 29 Working Party: Opinion 05/2014 on Anonymisation Techniques](https://ec.europa.eu/justice/article-29/documentation/opinion-recommendation/files/2014/wp216_en.pdf) —
  чем хеш отличается от хеша с ключом, страница 20;
* [Java 25: MessageDigest](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/MessageDigest.html) —
  какие суммы есть в любой Java и почему это функции «в одну сторону».

---

## Пример целиком

Это песочница `velo` после статьи 14. Нужны JDK 25 и Maven, а для команд —
`gzip`, `grep` и `sha256sum`: в Linux и в Git Bash они уже есть. Остальные
файлы — из [статей 1–13](https://hammerhall.io/ledger/data/1-why-own-data),
они не меняются. Новых файлов четыре. `Riders`, `VeloData`, `Release`, `Main`
и `ReleaseTest` замени целиком. Файлов `expected/*.tsv` здесь нет: их переписывает команда
`freeze` из части 1.

Имена клиентов:

```java
// src/main/java/example/velo/names/NameGen.java
package example.velo.names;

import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.util.List;

/**
 * Имена клиентов. Имя обычное, а фамилия составлена из двух кусков: «Спиц» + «олёт». Ни с кого живого она
 * не списана. Доказать, что такой фамилии нет нигде, нельзя, но сразу видно: это пример.
 */
public final class NameGen {
    static final List<String> FIRST = List.of("Анна", "Борис", "Вера", "Глеб", "Дина", "Егор", "Жанна", "Зоя",
            "Кира", "Лев", "Мила", "Олег", "Полина");
    static final List<String> ROOT = List.of("Спиц", "Втул", "Обод", "Цеп", "Рам", "Рул", "Трос", "Педал",
            "Шин", "Звон", "Седл", "Вил");
    /** Окончания без рода: подходят и Анне, и Борису. */
    static final List<String> END = List.of("олёт", "огон", "овей", "освет", "ограй", "охват");

    private final Streams.Stream stream;

    public NameGen(Streams streams) {
        stream = streams.stream("rider.name");
    }

    /** Имя клиента: у номера оно всегда одно и то же. Тёзки бывают — как и в жизни. */
    public String name(long riderId) {
        SplitMix64 r = stream.at(riderId);
        return pick(FIRST, r) + " " + pick(ROOT, r) + pick(END, r);
    }

    private static String pick(List<String> words, SplitMix64 r) {
        return words.get(r.between(0, words.size() - 1));
    }
}
```

```java
// src/main/java/example/velo/gen/Riders.java
package example.velo.gen;

import example.velo.model.Rider;
import example.velo.names.NameGen;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Клиенты: регистрируются день за днём, номер — по порядку регистрации. */
public final class Riders {
    /** Сколько человек записалось в день открытия. */
    static final int FIRST_DAY = 500;
    /** Сколько приходит каждый следующий день. */
    static final int PER_DAY = 15;

    private Riders() {
    }

    /** Клиенты всех прошедших дней. */
    public static List<Rider> generate(Streams streams, Ids ids, Period period, Profile profile) {
        NameGen names = new NameGen(streams);
        List<Rider> out = new ArrayList<>();
        long full = FIRST_DAY - PER_DAY; // сколько клиентов к этому дню у полного профиля
        for (LocalDate day : period.pastDays()) {
            full += PER_DAY;
            // доля берётся от итога, а не от дня: 1 % от пятнадцати человек в день округлился бы до нуля
            long total = Math.round(full * profile.scale());
            while (ids.issued("rider") < total) {
                long id = ids.next("rider");
                out.add(new Rider(id, names.name(id), day));
            }
        }
        return out;
    }
}
```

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
        List<Rider> riders = Riders.generate(streams, ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        return new VeloData(stations, bikes, riders, rides, planted.ids());
    }
}
```

Поиск внутренних имён и место, откуда его зовут:

```java
// src/main/java/example/velo/check/PublicNames.java
package example.velo.check;

import example.velo.release.Manifest;
import example.velo.release.Parts;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.stream.Stream;
import java.util.zip.GZIPInputStream;

/**
 * В выпуске нет внутренних имён велопроката: названий его служебных программ. Самих имён в этом коде тоже
 * нет — только отпечатки: первые 16 знаков sha256 от слова в нижнем регистре. Отпечаток — не шифр: короткое
 * слово найдут перебором. Он годится, чтобы не светить нежелательное, а не чтобы прятать секретное.
 *
 * <p>Латиница ищется и внутри слова («Superzebra» тоже ловится), кириллица — только словом целиком: иначе
 * зацепили бы обычные слова, которые начинаются так же.
 */
public final class PublicNames {
    /** Отпечатки латинских внутренних имён. */
    static final Set<String> LATIN = Set.of("1d61cc1eedad292a", "d658c2a45c42e12a");
    /** Отпечатки кириллических внутренних имён. */
    static final Set<String> CYRILLIC = Set.of("d958a5128e6255b3", "8c13aee493da5c62");
    /** Латинский кусок короче — не проверяем: наших имён короче нет, а лишние sha256 стоят времени. */
    static final int MIN_LATIN = 5;

    private PublicNames() {
    }

    /** Отпечаток слова: первые 16 шестнадцатеричных знаков sha256 от слова в нижнем регистре (UTF-8). */
    public static String fingerprint(String word) {
        try {
            byte[] bytes = word.toLowerCase(Locale.ROOT).getBytes(StandardCharsets.UTF_8);
            byte[] d = MessageDigest.getInstance("SHA-256").digest(bytes);
            return HexFormat.of().formatHex(d, 0, 8); // 8 байт — 16 знаков
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e); // SHA-256 есть в любой JDK
        }
    }

    /**
     * Остановить сборку, если внутреннее имя нашлось. Манифеста в папке ещё нет, его текст дают отдельно.
     * Само слово не печатаем: лог сборки читают многие.
     */
    public static void orThrow(Path dir, String manifest) throws IOException {
        Map<String, Integer> hits = scan(dir, manifest, LATIN, CYRILLIC);
        if (!hits.isEmpty()) {
            throw new IllegalStateException("внутренние имена в выпуске, по файлам: " + hits);
        }
    }

    /** Есть ли в тексте внутреннее имя. */
    public static boolean isInternal(String text) {
        return contains(text, LATIN, CYRILLIC);
    }

    /** То же на своих наборах отпечатков — для тестов на выдуманных словах. */
    static boolean contains(String text, Set<String> latin, Set<String> cyrillic) {
        Set<String> words = new HashSet<>();
        words(text, words);
        for (String w : words) {
            String s = w.toLowerCase(Locale.ROOT);
            if (cyrillic.contains(fingerprint(s))) return true; // кириллица — слово целиком
            for (int a = 0; a < s.length(); a++) { // латиница — с каждого места внутри слова
                for (int b = a + 1; b <= s.length() && isLatin(s.charAt(b - 1)); b++) {
                    if (b - a >= MIN_LATIN && latin.contains(fingerprint(s.substring(a, b)))) return true;
                }
            }
        }
        return false;
    }

    private static boolean isLatin(char c) {
        return c >= 'a' && c <= 'z';
    }

    /** Слова текста — подряд идущие буквы: «station_id» — два слова, «Колесница7» — одно. */
    static void words(String text, Set<String> out) {
        int i = 0;
        while (i < text.length()) {
            if (!Character.isLetter(text.charAt(i))) {
                i++;
                continue;
            }
            int j = i;
            while (j < text.length() && Character.isLetter(text.charAt(j))) j++;
            out.add(text.substring(i, j));
            i = j;
        }
    }

    /**
     * Проверить папку выпуска: файл → сколько разных внутренних имён в нём нашлось. Самих слов в ответе нет:
     * лог сборки открыт. {@code .gz} читается разжатым, части — склеенными.
     */
    public static Map<String, Integer> scan(Path dir) throws IOException {
        return scan(dir, LATIN, CYRILLIC);
    }

    /** Папка и текст манифеста, который в неё ещё не записан. */
    static Map<String, Integer> scan(Path dir, String manifest, Set<String> latin, Set<String> cyrillic)
            throws IOException {
        Map<String, Integer> hits = scan(dir, latin, cyrillic);
        Set<String> words = new HashSet<>();
        words(manifest, words);
        count(Manifest.FILE, words, latin, cyrillic, hits);
        return hits;
    }

    static Map<String, Integer> scan(Path dir, Set<String> latin, Set<String> cyrillic) throws IOException {
        Set<String> names = new TreeSet<>();
        try (Stream<Path> s = Files.list(dir)) {
            // «ride.tsv.gz.001», «.002» — это один файл «ride.tsv.gz»: по частям gzip не разожмёшь
            s.forEach(p -> names.add(p.getFileName().toString().replaceFirst("\\.[0-9]{3}$", "")));
        }
        Map<String, Integer> hits = new TreeMap<>();
        for (String name : names) {
            Set<String> words = new HashSet<>();
            words(name, words); // имя файла — тоже текст выпуска
            try (InputStream raw = Parts.open(dir.resolve(name));
                 InputStream in = name.endsWith(".gz") ? new GZIPInputStream(raw) : raw;
                 BufferedReader r = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
                r.lines().forEach(line -> words(line, words));
            }
            count(name, words, latin, cyrillic, hits);
        }
        return hits;
    }

    /** Записать, сколько слов файла — внутренние имена; ни одного — файла в ответе нет. */
    private static void count(String file, Set<String> words, Set<String> latin, Set<String> cyrillic,
                              Map<String, Integer> hits) {
        long n = words.stream().filter(w -> contains(w, latin, cyrillic)).count();
        if (n > 0) hits.put(file, (int) n);
    }
}
```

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

    /** Проверить ссылки, записать таблицу и, если файл велик, разрезать. */
    public <T> Manifest.TableFile table(Table<T> table, List<T> rows) throws IOException {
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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        System.out.println("ссылок проверено " + release.checkedRefs());
        // имена — последними: проверяем всё, что увидит скачавший
        Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
        System.out.println("внутренних имён нет");
        return manifest;
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d строк, частей %d, содержимое %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Тесты:

```java
// src/test/java/example/velo/names/NameGenTest.java
package example.velo.names;

import example.velo.check.PublicNames;
import example.velo.random.Streams;
import org.junit.jupiter.api.Test;

import java.util.HashSet;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;

class NameGenTest {
    private final NameGen names = new NameGen(new Streams(42));

    @Test
    void sameNumberSameName() {
        assertThat(names.name(7)).isEqualTo(new NameGen(new Streams(42)).name(7));
    }

    /** Все сочетания до одного: ни одно не внутреннее имя. Если совпало, печатаем число, а не имя. */
    @Test
    void noCombinationIsAnInternalName() {
        int found = 0;
        for (String first : NameGen.FIRST) if (PublicNames.isInternal(first)) found++;
        for (String root : NameGen.ROOT) {
            for (String end : NameGen.END) if (PublicNames.isInternal(root + end)) found++;
        }

        assertThat(found).as("сочетаний, которые совпали с внутренним именем").isZero();
    }

    /** Сочетаний 13 × 12 × 6 = 936, поэтому у тысяч клиентов тёзки неизбежны: ключ — номер, а не имя. */
    @Test
    void namesakesHappen() {
        Set<String> seen = new HashSet<>();
        for (long id = 1; id <= 5_000; id++) seen.add(names.name(id));

        assertThat(seen).hasSizeBetween(900, 936);
    }
}
```

```java
// src/test/java/example/velo/check/PublicNamesTest.java
package example.velo.check;

import example.velo.release.Parts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.Set;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;

class PublicNamesTest {
    // свои выдуманные слова теста — не внутренние имена: настоящих в коде нет, только отпечатки
    static final Set<String> LATIN = Set.of(PublicNames.fingerprint("zebra"));
    static final Set<String> CYRILLIC = Set.of(PublicNames.fingerprint("ёжик"));

    @Test
    void fingerprintIsSha256PrefixOfLowercaseWord() {
        // то же, что printf velo | sha256sum | cut -c1-16
        assertThat(PublicNames.fingerprint("velo")).isEqualTo("cd1e45e8b94d27b2")
                .isEqualTo(PublicNames.fingerprint("VELO"));
    }

    @ParameterizedTest
    @CsvSource({
            "Zebra,             true",   // слово целиком
            "superzebras,       true",   // латиница — и внутри слова
            "СуперZebraПро,     true",
            "zeb ra,            false",
            "Ёжик в тумане,     true",   // кириллица — слово целиком
            "ёжики,             false",  // а внутри слова — нет: «ёжики» — обычное слово
            "Ёжиков,            false"
    })
    void latinInsideWordCyrillicWholeWord(String text, boolean found) {
        assertThat(PublicNames.contains(text, LATIN, CYRILLIC)).isEqualTo(found);
    }

    @Test
    void scanReadsGzipAndPartsButDoesNotPrintWords(@TempDir Path dir) throws IOException {
        Path gz = dir.resolve("riders.tsv.gz");
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(gz))) {
            out.write("rider_id\tname\n1\tИван\n2\tSuperzebra\n".getBytes(StandardCharsets.UTF_8));
        }
        Parts.split(gz, 20); // теперь в папке только части — сканер должен их склеить
        Files.writeString(dir.resolve("SOURCE.md"), "Велосипеды и ёжик");
        Files.writeString(dir.resolve("LICENSE"), "MIT");

        Map<String, Integer> hits = PublicNames.scan(dir, LATIN, CYRILLIC);

        assertThat(hits).containsExactly(Map.entry("SOURCE.md", 1), Map.entry("riders.tsv.gz", 1));
    }

    /** Манифест пишут после проверки, поэтому его текст читают отдельно: имя могло попасть в версию. */
    @Test
    void manifestIsReadBeforeItIsWritten(@TempDir Path dir) throws IOException {
        Files.writeString(dir.resolve("LICENSE"), "MIT");

        assertThat(PublicNames.scan(dir, "{\"version\": \"zebra-data-v1\"}", LATIN, CYRILLIC))
                .containsExactly(Map.entry("manifest.json", 1));
    }
}
```

```java
// src/test/java/example/velo/release/ReleaseTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.passport.Passport;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Stream;

import static example.velo.io.Hashes.sha256;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ReleaseTest {
    @TempDir
    Path dir;

    /** Файлы папки: имя → сумма. */
    private static Map<String, String> sums(Path folder) throws IOException {
        Map<String, String> out = new TreeMap<>();
        try (Stream<Path> files = Files.list(folder)) {
            for (Path p : files.toList()) out.put(p.getFileName().toString(), sha256(p));
        }
        return out;
    }

    /** Две сборки подряд дают один и тот же выпуск — все файлы, до байта. */
    @Test
    void twoBuildsGiveTheSameRelease() throws IOException {
        Main.build(dir.resolve("first"), Profile.SMALL);
        Main.build(dir.resolve("second"), Profile.SMALL);

        assertThat(sums(dir.resolve("first"))).isEqualTo(sums(dir.resolve("second")))
                .containsKeys("LICENSE", "SOURCE.md", "manifest.json", "station.tsv.gz", "ride.tsv.gz.001");
    }

    /** Поездки лежат частями; склеили — файл тот самый, что записан в манифесте. */
    @Test
    void partsGiveBackTheFileFromTheManifest() throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);
        Manifest.TableFile rides = m.files().getLast();

        assertThat(rides.parts()).hasSizeGreaterThan(1);
        assertThat(dir.resolve("ride.tsv.gz")).doesNotExist();
        assertThat(sha256(Parts.join(dir.resolve("ride.tsv.gz")))).isEqualTo(rides.sha256());
    }

    /** Заложенные ошибки — дело лога сборки: в текстах выпуска о них нет ни чисел, ни видов. */
    @Test
    void plantedSharesStayOutOfTheRelease() throws IOException {
        Main.build(dir, Profile.SMALL);

        for (String text : List.of("manifest.json", "SOURCE.md", "LICENSE")) {
            assertThat(Files.readString(dir.resolve(text)))
                    .doesNotContain("раньше начала", "дважды", "planted");
        }
    }

    @Test
    void oldFolderIsRefused() throws IOException {
        Files.writeString(dir.resolve("ride.tsv.gz.009"), "часть от прошлой сборки");

        assertThatThrownBy(() -> Main.build(dir, Profile.SMALL))
                .hasMessageStartingWith("папка выпуска не пуста");
    }

    /** Последняя проверка отказала — манифеста нет, и недособранный выпуск не примут за готовый. */
    @Test
    void refusedReleaseHasNoManifest() throws IOException {
        Release release = new Release(dir, Parts.DEFAULT_LIMIT);
        Passport passport = Passport.read(Path.of(Passport.FILE));

        assertThatThrownBy(() -> release.finish(passport, Profile.SMALL, Main.SEED, (folder, manifest) -> {
            assertThat(folder.resolve("SOURCE.md")).exists(); // тексты проверка уже видит
            throw new IllegalStateException("нашлось имя");
        })).hasMessage("нашлось имя");

        assertThat(dir.resolve("manifest.json")).doesNotExist();
    }
}
```
