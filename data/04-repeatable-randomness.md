# Случайность, которая повторяется: seed и генератор тестовых данных на Java

> «Как сделать свою базу данных» · статья 4 · читать минут 25
>
> **Для кого.** Ты собираешь тестовые данные программой, и после каждой
> её правки набор выходит другим. Первым опытам хватит JDK 25. Дальше
> нужны Maven и песочница `velo` после
> [статьи 3](https://hammerhall.io/ledger/data/3-one-schema).
>
> **Что будет.** Почему набор меняется целиком, хотя seed прежний. Как
> дать каждой строке свои случайные числа, не зависящие от соседей. И чему
> в JDK здесь можно верить, а что лучше записать самому.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем случайности повторяться

В понедельник по набору велопроката собрали отчёт: 160 велосипедов, из них
48 электрических. Во вторник в программу добавили мелочь, заряд батареи
у электровелосипедов, и собрали набор заново. Электрических стало 54. Тот,
кто просил отчёт, спрашивает, когда купили ещё шесть. А их никто
не покупал.

Велопрокат выдуманный, как и город Ольховск, где он работает.
Велопроката в `hammerhall-data` нет — это пример для статьи. В наборе
четыре таблицы: станции, велосипеды, клиенты и поездки. Станции уже есть,
их список пришёл готовым (статья 2). Велосипеды взять негде, и программа
придумывает их сама: вид и станцию приписки выбирает случайно.

Случайному набору всё равно нужна повторяемость. На ней держатся три вещи:

* отчёт сравнивают с прошлым, и разница должна говорить о правке, а не
  о том, что набор пересобрали;
* тест, который сегодня насчитал 48 электрических, обязан насчитать
  столько же завтра;
* ошибку в поездке 117 коллега должен найти у себя под тем же номером.

Если ты пришёл за одним ответом, вот он: не раздавай числа всем строкам
из одного генератора. Заведи каждой строке свой, а начальное число для
него посчитай из имени таблицы и номера строки. Как посчитать и на чём
здесь спотыкаются, показано в части 2.

---

## Часть 1. Одна очередь на всех

### Псевдослучайные числа и seed

Программа не бросает монету, она считает. **Генератор псевдослучайных
чисел** — это формула с памятью на одно число. По нему она вычисляет
следующее, отдаёт его тебе и запоминает. На глаз порядка в таких числах
нет. «Псевдо» значит, что на деле каждое задано предыдущим.

Самое первое число, с которого формула начинает, называют **seed**,
«зерно». Представь толстую книгу, где на каждой странице напечатаны
случайные числа. Seed — это номер страницы, с которой начали читать.
Кто открыл ту же страницу, прочтёт те же числа.

В Java такой генератор готов, это класс `java.util.Random`. `new Random()`
каждый раз открывает книгу на новом месте. `new Random(42)` — всегда
на одной и той же странице. Само число 42 ничего не значит, годится любое,
лишь бы оно было записано в коде.

Документация обещает: два `Random` с одним seed дадут одинаковые числа,
если вызывать у них одни и те же методы в одном и том же порядке. Вторую
половину этой фразы обычно пропускают, а вся беда в ней.

### Велосипеды из одной очереди

Напишем самым простым способом: один генератор и цикл по велосипедам.
Сохрани файл `OneQueue.java` в любую папку:

```java
// OneQueue.java — так делать не надо: один генератор на все велосипеды
void main(String[] args) {
    boolean withCharge = args.length > 0;                  // во вторник — ещё и заряд батареи
    var random = new Random(42);                           // один на всех
    int electricTotal = 0;
    for (int id = 1; id <= 160; id++) {
        boolean electric = random.nextDouble() < 0.3;      // дробь от 0 до 1: три из десяти — меньше 0,3
        int station = 1 + random.nextInt(16);              // одна из шестнадцати станций
        String charge = withCharge && electric ? ", заряд " + random.nextInt(101) + " %" : "";
        String kind = electric ? "electric" : "classic";
        if (electric) electricTotal++;
        if (id <= 5) IO.println(id + ": " + kind + ", станция " + station + charge);
    }
    IO.println("электрических: " + electricTotal);
}
```

Это файл целиком. В Java 25 маленькую программу запускают прямо
из исходника: класс вокруг `main` не нужен, а `Random` доступен без
`import`. Сначала понедельник:

```bash
java OneQueue.java
```

```
1: classic, станция 11
2: electric, станция 16
3: electric, станция 11
4: electric, станция 8
5: classic, станция 5
электрических: 48
```

Теперь вторник. Любое слово после имени файла включает заряд. Смотри
на велосипед 3:

```bash
java OneQueue.java заряд
```

```
1: classic, станция 11
2: electric, станция 16, заряд 3 %
3: classic, станция 2
4: classic, станция 6
5: classic, станция 12
электрических: 54
```

Если вместо русских букв видишь кракозябры, напиши сразу после `java` флаг
`-Dstdout.encoding=UTF-8`.

Велосипед 1 прежний, у велосипеда 2 появился заряд. А третий был
электрическим и стал обычным, да ещё переехал с одиннадцатой станции
на вторую. Seed тот же, и `Random` своё обещание сдержал. Изменился
порядок вызовов.

### Почему сдвинулись все

Генератор раздаёт числа по очереди, и велосипеды стоят в ней друг
за другом:

```
номер числа   1       2           3       4           5          6           7
понедельник   вид 1   станция 1   вид 2   станция 2   вид 3      станция 3   вид 4
вторник       вид 1   станция 1   вид 2   станция 2   ЗАРЯД 2    вид 3       станция 3
```

Пятое число в понедельник решало, какого вида велосипед 3. Во вторник его
забрал заряд велосипеда 2, и каждый, кто стоял дальше, получил чужое.

Лишнее число — не единственный способ сдвинуть очередь:

| что сделали | кому достались чужие числа |
|---|---|
| добавили число одному велосипеду | всем велосипедам после него |
| убрали велосипед из середины | всем велосипедам после него |
| обошли велосипеды в другом порядке | каждому, чьё место в очереди сменилось |
| докупили велосипеды в конце списка | клиентам, если их числа идут следом из той же очереди |

Завести по `Random` на таблицу — полдела. Клиенты перестанут зависеть
от велосипедов, но внутри каждой таблицы очередь останется.

⚠️ Тест «собрал дважды и сравнил» эту беду не увидит. Пока программу
не трогали, очередь повторяется без ошибок. Сдвигает её правка.

---

## Часть 2. Числа по адресу

### Каждому велосипеду — свой генератор

Раз мешает очередь, уберём её. Пусть у каждого велосипеда будет
собственный генератор: создали, взяли два-три числа, бросили. Сосед тогда
может взять хоть сотню чисел, остальных это не коснётся.

Остаётся решить, какой seed дать велосипеду 4. Первым в голову приходит
его номер. Проверь, что выйдет:

```java
// Neighbors.java — seed подряд: 1, 2, 3…
void main() {
    for (int id = 1; id <= 5; id++) {
        IO.println(id + ": " + new Random(id).nextDouble());
    }
}
```

```bash
java Neighbors.java
```

```
1: 0.7308781907032909
2: 0.7311469360199058
3: 0.731057369148862
4: 0.7306094602878371
5: 0.730519863614471
```

Числа почти одинаковые. Электрическим велосипед становится, когда число
меньше 0,3. С такими seed среди ста шестидесяти велосипедов не будет
ни одного электрического.

⚠️ Соседние seed у `Random` дают похожие первые числа. Поэтому номер
сначала перемешивают: из 4 и 5 должны получиться два seed, в которых нет
ничего общего.

### Адрес: seed, таблица, номер

Одного номера мало и по другой причине. Есть велосипед 4 и есть клиент 4,
а числа у них должны быть разные. Поэтому seed строки считают из трёх
частей: seed всего набора, имя таблицы, номер строки. Это её **адрес**:

```java
// фрагмент: генератор велосипеда 4
SplitMix64 r = new Streams(42).stream("bike").at(4);
```

* `Streams(42)` хранит seed набора, он один на все таблицы;
* `stream("bike")` — **поток** случайности: числа одной таблицы.
  С потоками `Thread` и со `Stream` из коллекций у него общее только слово;
* `at(4)` создаёт генератор одной строки. `SplitMix64` — его класс, до него
  дойдём через раздел.

Весь код песочницы — в «Примере целиком» в конце статьи. Там же строки
`import`: в коротких кусках их нет.

```
42      ─┐
"bike"  ─┼─→ перемешать ─→ генератор велосипеда 4 ─→ 0,095  0,389 …
4       ─┘                                           вид    станция
```

Раньше все по очереди читали с одной страницы. Теперь у каждого своя,
и её номер посчитан из адреса.

🔑 Случайные числа строки зависят от её адреса, а не от места в очереди.

### Имя и номер — в одно число

Имя таблицы — это текст, а генератору нужно число. Текст в число
превращает **хеш**: функция, которая из данных любой длины считает число
одного и того же размера. Одинаковый текст всегда даёт одинаковый хеш.
Здесь взят FNV-1a. Он короткий, и его описание открыто (RFC 9923):

```java
static long hash(String s) {
    long h = 0xcbf29ce484222325L;                          // начальное число — из описания FNV
    for (byte b : s.getBytes(StandardCharsets.UTF_8)) {
        h ^= b & 0xff; // байт в Java со знаком, а нужен от 0 до 255
        h *= 0x100000001b3L;                               // и множитель оттуда же
    }
    return h;
}
```

Почему не готовый `hashCode()`? У строки его формула записана
в документации, так что завтра он не изменится. Но в нём всего 32 бита,
и совпадения находятся легко: у строк `"Aa"` и `"BB"` хеш один, 2112. Две
таблицы с одним хешем получили бы на двоих одни и те же числа.

⚠️ У значений перечисления и у обычных объектов `hashCode()` для этого
не годится совсем. Документация прямо говорит, что от запуска к запуску
он может быть разным.

Теперь части адреса надо сложить и перемешать:

```java
static long mix(long z) {                                  // в SplitMix64
    z = (z ^ (z >>> 30)) * 0xbf58476d1ce4e5b9L;
    z = (z ^ (z >>> 27)) * 0x94d049bb133111ebL;
    return z ^ (z >>> 31);
}
```

```java
private static long join(long a, long b) {                 // в Streams
    return SplitMix64.mix(SplitMix64.mix(a) + b);
}
```

Разбирать сдвиги и умножения в `mix` незачем, важен результат. Поменяй
на входе один бит из 64, и на выходе сменится примерно половина. Числа 4
и 5 после `mix` ничем друг друга не напоминают. А `join` приклеивает
к адресу ещё одну часть: сначала к seed набора — хеш имени, потом
к тому, что вышло, — номер.

### Генератор в две строки

Осталось из готового seed получать числа:

```java
public long nextLong() {
    state += GOLDEN;                                       // постоянный шаг
    return mix(state);
}
```

Это и есть **SplitMix64**: прибавил постоянное число, перемешал, отдал.
Алгоритм опубликован в 2014 году, и авторы проверили его двумя большими
наборами тестов на случайность.

Остальные методы стоят на `nextLong()`. `nextDouble()` делает из 64 битов
дробь от 0 до 1, `chance(0.3)` отвечает «да» в трёх случаях из десяти,
`between(1, 6)` бросает игральную кость.

### Велосипеды по адресу

Вот цикл, ради которого всё затевалось:

```java
Streams.Stream stream = streams.stream("bike");
List<Bike> out = new ArrayList<>();
for (long id = 1; id <= count; id++) {
    SplitMix64 r = stream.at(id); // свой генератор у каждого номера
    BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
    Station home = stations.get(r.between(0, stations.size() - 1));
    out.add(new Bike(id, kind, home.id(), OPENED));
}
```

Возьми файлы из «Примера целиком» и положи их в `velo` поверх прежних.
Рядом с `pom.xml` сохрани программу, которая покажет первые велосипеды:

```java
// ShowBikes.java — показать столько велосипедов, сколько попросят
import example.velo.gen.Bikes;
import example.velo.random.Streams;
import example.velo.schema.VeloSchema;
import example.velo.source.StationSource;

void main(String[] args) {
    int count = Integer.parseInt(args[0]);
    for (var bike : Bikes.generate(new Streams(42), StationSource.stations(), count)) {
        IO.println(VeloSchema.BIKE.line(bike));            // строка таблицы bike, как в статье 3
    }
}
```

```bash
mvn verify
java -cp target/classes ShowBikes.java 3
```

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
```

Столбцы — номер, вид, станция приписки и день, когда велосипед вышел
в прокат. Докупи ещё два:

```bash
java -cp target/classes ShowBikes.java 5
```

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
4	electric	7	2025-10-01
5	electric	14	2025-10-01
```

Первые три на месте. Но это умела и очередь, поэтому повтори вторник.
Сначала посчитай электрические:

```bash
java -cp target/classes ShowBikes.java 160 | grep -c electric
```

```
40
```

Потом допиши в `Bikes.generate` после строки со станцией заряд. Сам он
никуда не идёт, для опыта довольно того, что число взято:

```java
// фрагмент: ещё одно число — последним
int charge = kind == BikeKind.ELECTRIC ? r.between(0, 100) : 0;
```

Собери песочницу, `mvn -q compile`, и повтори подсчёт той же командой. Снова
40, и первые пять строк те же, что были. Не 48, как в `OneQueue.java`,
потому что генератор другой. Важно, что от правки число не меняется.

Строки `WARNING` с `sun.misc.Unsafe`, если они появятся, печатает сам
Maven. К песочнице они не относятся.

### Внутри адреса очередь осталась

⚠️ У одного велосипеда числа по-прежнему идут друг за другом. Перенеси
строку с зарядом выше строки со станцией, собери заново и покажи первые
пять:

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
4	electric	10	2025-10-01
5	electric	9	2025-10-01
```

Обычные велосипеды не заметили, а электрические, 4 и 5, переехали: заряд
забрал число, которое решало станцию. Лекарств два. Либо новое число всегда
берут последним, либо дают ему собственный адрес:

```java
// фрагмент: у заряда свой поток, порядок строк больше не важен
int charge = streams.stream("bike.charge").at(id).between(0, 100);
```

Верни `Bikes` как было: в наборе велопроката заряда нет.

У адреса бывает и четвёртая часть — день, `at(7, day)`. С ней поездки
клиента 7 за первое июня не зависят от того, как он катался в мае. Продлишь
набор на месяц — прошлые дни останутся прежними.

---

## Часть 3. Чему верить, а что записать самому

### Почему генератор свой

В JDK есть два подходящих класса. С Java 17 есть ещё пакет
`java.util.random`: алгоритмы там названы по именам, но старые, как
предупреждает его документация, со временем могут убрать. А разница между
двумя классами в том, что обещает документация:

| генератор | что обещано | чего не хватает |
|---|---|---|
| `Random` | формула записана в документации, любая Java обязана считать по ней | первые числа у соседних seed похожи; от seed берётся 48 бит из 64 |
| `SplittableRandom` | одинаковые числа с одним seed «in the same program», в одной и той же программе | алгоритм не назван, о следующей версии Java ни слова |
| свой `SplitMix64` | формула лежит рядом с твоим кодом | её надо написать и проверить |

Сегодня `new SplittableRandom(42)` и наш `SplitMix64(42)` начинают с одного
числа, `-4767286540954276203`. Удивляться нечему: по словам авторов
SplitMix64, их алгоритм и попал в JDK под этим именем. Но набор живёт
дольше одной версии Java, а на совпадение, которого никто не обещал,
опираться нельзя.

Так же рассудили в `hammerhall-data`. Комментарий к генератору
([`Rng.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/random/Rng.java#L6-L7))
говорит: «свой, не из JDK: алгоритм зафиксирован здесь, поэтому выпуск
не зависит от версии JDK и платформы». Выпуск — это папка с набором,
которую отдают другим (статья 1). А поток по имени открывается там почти
как в `velo`
([`RandomStreams.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/random/RandomStreams.java#L29-L31)):

```java
// hammerhall-data: core/src/main/java/io/hammerhall/data/core/random/RandomStreams.java
public Stream stream(String name) {
    return new Stream(name, Rng.mix64(Rng.mix64(seed) ^ fnv64(name)));
}
```

### Опечатка, которую не видно

Свою формулу легко переписать с ошибкой. Замени в `mix` первое `30`
на `31` и запусти `mvn verify`:

```
[ERROR] Failures: 
[ERROR]   SplitMix64Test.sameNumbersAsOtherImplementations:16 
expected: "6457827717110365317"
 but was: "1752046940481551675"
[INFO] 
[ERROR] Tests run: 58, Failures: 1, Errors: 0, Skipped: 0
```

Остальные 57 тестов зелёные. Числа с опечаткой всё ещё похожи
на случайные, доли сходятся, велосипеды повторяются. Заметил подмену один
тест: он сверяет пять первых чисел с теми, что посчитали чужие программы.
Берёшь известный алгоритм — бери к нему и чужой ответ.

Сам адрес держат два других теста, `orderOfCallsDoesNotMatter`
и `moreBikesDoNotChangeTheOldOnes`. Поставь в `at(long key)` вместо адреса
часы, `new SplitMix64(System.nanoTime())`, и покраснеют оба. А вот очередь
второй тест не заметил бы: новые велосипеды в конце списка прежних
не сдвигают. Её ловит только первый.

### Последний знак логарифма

У генератора есть метод `exponential(10)`. Он отвечает, сколько минут
ждать следующего клиента, если в среднем ждут десять: чаще мало, изредка
долго. Внутри логарифм, и взят он из `StrictMath`, а не из привычного
`Math`. Вот логарифм одного и того же числа, 0.6558092834763625:

```
Math.log         -0.42188525871514687
StrictMath.log   -0.4218852587151469
```

Снято на Java 25, Linux, процессор x86_64. Оба ответа верны, разница
в последнем знаке. Документация `Math` её разрешает: на другой машине
ответ вправе отличаться, зато считать можно быстрее. `StrictMath` обязан
давать везде одно и то же. На нашей машине классы расходятся примерно
у семи чисел из ста.

Для большинства расчётов это неважно. А набор с одним другим знаком — уже
другой набор: сверка двух сборок (о ней статья 5) такую разницу найдёт
и будет права.

💡 Сложения и умножения это не касается: для них Java обязана давать один
ответ на любой машине. Поэтому дроби в `nextDouble()` ничего не грозит.

### Чем платим

* **Имя потока — теперь часть данных.** Переименуешь `"bike"`
  в `"bikes"`, и числа сменятся у каждого велосипеда. С номером то же: он
  обязан быть постоянным. Откуда такой взять, рассказывает
  [статья 6](https://hammerhall.io/ledger/data/6-stable-ids).
* **Повторяемость не отменяет правок.** Подними долю электрических
  с 0,3 до 0,35, и изменятся те, чьё число попало в этот промежуток:
  8 велосипедов из 160. Остальные прежние.
* **`between` чуть неровен.** Он умножает дробь на длину отрезка, и одни
  числа выпадают на волос чаще других. Для отрезков в десятки чисел перекос
  меньше одной триллионной, ни один отчёт его не увидит.
* **Кода стало больше.** Вместо одной строки `new Random(42)` — два
  маленьких класса и тесты к ним.

🔴 Для паролей и токенов такой генератор не годится, `Random` тоже. Кто
узнал seed, посчитает все числа за тобой следом. Для секретов в Java есть
`SecureRandom`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Seed прежний, а велосипед 3 сменил вид. Нарушил ли `Random` своё
   обещание?
2. Программу собрали дважды, наборы совпали. Почему это ещё не значит, что
   следующая правка не сдвинет все строки?
3. Что будет, если дать велосипеду генератор `new Random(id)`? Почему
   электрических не окажется вовсе?
4. Из каких частей состоит адрес строки? Что случится, если убрать из него
   имя таблицы?
5. Ты добавил велосипеду новое случайное число. Куда его поставить, чтобы
   станции остались прежними? Какой есть второй способ?
6. Чем обещание `Random` отличается от обещания `SplittableRandom`
   и почему набору мало совпадения, которое видно сегодня?
7. В формуле опечатка, но доли сходятся и строки повторяются. Какой тест
   её поймает?
8. Почему `exponential` считает логарифм через `StrictMath`?

---

## Что дальше

[Статья 5 «Содержимое, а не байты»](https://hammerhall.io/ledger/data/5-content-not-bytes):
набор теперь повторяется строка в строку. А два файла с одной и той же
таблицей всё равно не совпали.

## Первоисточники

* [Java 25: Random](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Random.html) —
  обещание про одинаковые вызовы и сама формула;
* [Java 25: SplittableRandom](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/SplittableRandom.html) —
  сравни, чего здесь не обещают;
* [Java 25: Math](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Math.html) —
  второй и третий абзацы: почему последний знак может отличаться;
* [Fast Splittable Pseudorandom Number Generators](https://2014.splashcon.org/details/oopsla2014/48/Fast-Splittable-Pseudorandom-Number-Generators) —
  статья авторов SplitMix64: Стил, Ли и Флуд, 2014 год;
* [Rosetta Code: Splitmix64](https://rosettacode.org/wiki/Pseudo-random_numbers/Splitmix64) —
  тот же алгоритм на разных языках и числа для сверки;
* [RFC 9923](https://www.rfc-editor.org/rfc/rfc9923.html) — хеш FNV-1a:
  начальное число, множитель и разбор, когда он годится.

---

## Пример целиком

Это песочница `velo` после статьи 4: три новых класса и три теста к ним.
Файлы статей 1–3 остаются как есть, `pom.xml` не меняется. Программы
`OneQueue.java`, `Neighbors.java` и `ShowBikes.java` напечатаны в тексте целиком,
в сборку они не входят.

Генератор чисел:

```java
// src/main/java/example/velo/random/SplitMix64.java
package example.velo.random;

/**
 * Генератор псевдослучайных чисел SplitMix64. Числа считаются по формуле из одного начального числа — seed:
 * тот же seed даёт ту же последовательность на любой машине. Алгоритм записан здесь, а не взят из JDK: набор
 * должен собраться таким же и на следующей версии Java.
 */
public final class SplitMix64 {
    /** Шаг состояния: 2^64, делённое на золотое сечение, нечётное. */
    private static final long GOLDEN = 0x9e3779b97f4a7c15L;

    private long state;

    public SplitMix64(long seed) {
        state = seed;
    }

    /** Перемешать 64 бита: соседние числа на входе дают на выходе непохожие. */
    static long mix(long z) {
        z = (z ^ (z >>> 30)) * 0xbf58476d1ce4e5b9L;
        z = (z ^ (z >>> 27)) * 0x94d049bb133111ebL;
        return z ^ (z >>> 31);
    }

    /** Следующие 64 случайных бита. */
    public long nextLong() {
        state += GOLDEN;
        return mix(state);
    }

    /** Дробь от 0 (включая) до 1 (не включая). */
    public double nextDouble() {
        return (nextLong() >>> 11) * 0x1.0p-53; // у double 53 точных бита — столько и берём
    }

    /** Целое от {@code lo} до {@code hi}, обе границы входят. */
    public int between(int lo, int hi) {
        if (hi < lo) throw new IllegalArgumentException(lo + ".." + hi);
        return lo + (int) (nextDouble() * ((long) hi - lo + 1));
    }

    /** «Да» с вероятностью {@code p}. */
    public boolean chance(double p) {
        return nextDouble() < p;
    }

    /**
     * Сколько ждать следующего события, если в среднем ждут {@code mean}: чаще мало, изредка — долго.
     * Логарифм — из {@code StrictMath}: у {@code Math.log} последний бит может зависеть от машины.
     */
    public double exponential(double mean) {
        return -mean * StrictMath.log(1.0 - nextDouble()); // 1 − x > 0: логарифма нуля не будет
    }
}
```

Адрес и потоки:

```java
// src/main/java/example/velo/random/Streams.java
package example.velo.random;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

/**
 * Случайность по адресу. Числа сущности зависят от seed, имени потока, её номера и дня — и ни от чего
 * больше: ни от порядка вызовов, ни от того, сколько сущностей было до неё.
 *
 * <pre>{@code
 * Stream bikes = new Streams(42).stream("bike"); // поток — один на всю таблицу
 * SplitMix64 r = bikes.at(17);                   // числа велосипеда 17, всегда одни и те же
 * }</pre>
 */
public final class Streams {
    private final long seed;

    public Streams(long seed) {
        this.seed = seed;
    }

    /** Поток с именем. У разных потоков числа не связаны, даже если номера сущностей совпали. */
    public Stream stream(String name) {
        return new Stream(join(seed, hash(name)));
    }

    /** Стабильный хеш строки — FNV-1a, 64 бита, по байтам UTF-8. */
    static long hash(String s) {
        long h = 0xcbf29ce484222325L;
        for (byte b : s.getBytes(StandardCharsets.UTF_8)) {
            h ^= b & 0xff; // байт в Java со знаком, а нужен от 0 до 255
            h *= 0x100000001b3L;
        }
        return h;
    }

    /** Два числа — в одно, с перемешиванием: join(1, 2) и join(2, 1) — разные. */
    private static long join(long a, long b) {
        return SplitMix64.mix(SplitMix64.mix(a) + b);
    }

    /** Поток: выдаёт генератор по номеру сущности. */
    public static final class Stream {
        private final long base;

        private Stream(long base) {
            this.base = base;
        }

        /** Генератор сущности {@code key}. */
        public SplitMix64 at(long key) {
            return new SplitMix64(join(base, key));
        }

        /** Генератор сущности {@code key} на день {@code day}. */
        public SplitMix64 at(long key, LocalDate day) {
            return new SplitMix64(join(join(base, key), day.toEpochDay()));
        }
    }
}
```

Велосипеды:

```java
// src/main/java/example/velo/gen/Bikes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Велосипеды проката: вид и станция приписки случайны, но у каждого номера — всегда одни и те же. */
public final class Bikes {
    /** День, когда прокат открылся. */
    public static final LocalDate OPENED = LocalDate.of(2025, 10, 1);
    /** Доля электровелосипедов. */
    static final double ELECTRIC = 0.3;

    private Bikes() {
    }

    /** Велосипеды с номерами от 1 до {@code count}. */
    public static List<Bike> generate(Streams streams, List<Station> stations, int count) {
        Streams.Stream stream = streams.stream("bike");
        List<Bike> out = new ArrayList<>();
        for (long id = 1; id <= count; id++) {
            SplitMix64 r = stream.at(id); // свой генератор у каждого номера
            BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
            Station home = stations.get(r.between(0, stations.size() - 1));
            out.add(new Bike(id, kind, home.id(), OPENED));
        }
        return out;
    }
}
```

Тесты:

```java
// src/test/java/example/velo/random/SplitMix64Test.java
package example.velo.random;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;

class SplitMix64Test {

    /** Эталон — первые числа SplitMix64 при seed 1234567, посчитанные не нами (Rosetta Code). */
    @Test
    void sameNumbersAsOtherImplementations() {
        SplitMix64 r = new SplitMix64(1234567);

        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("6457827717110365317");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("3203168211198807973");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("9817491932198370423");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("4593380528125082431");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("16408922859458223821");
    }

    @Test
    void fractionsAreEvenlySpread() {
        SplitMix64 r = new SplitMix64(42);
        int[] tenths = new int[10];
        for (int i = 0; i < 100_000; i++) tenths[(int) (r.nextDouble() * 10)]++;

        // в каждой десятой доле — около 10 000 чисел
        for (int n : tenths) assertThat(n).isBetween(9_600, 10_400);
    }

    @Test
    void bothBordersAreReached() {
        SplitMix64 r = new SplitMix64(42);
        int[] seen = new int[7];
        for (int i = 0; i < 1_000; i++) seen[r.between(1, 6)]++;

        assertThat(seen[0]).isZero();
        assertThat(seen[1]).isPositive();
        assertThat(seen[6]).isPositive();
    }

    @Test
    void exponentialIsRightOnAverage() {
        SplitMix64 r = new SplitMix64(42);
        double sum = 0;
        for (int i = 0; i < 100_000; i++) sum += r.exponential(10);

        assertThat(sum / 100_000).isCloseTo(10, within(0.1));
    }
}
```

```java
// src/test/java/example/velo/random/StreamsTest.java
package example.velo.random;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class StreamsTest {
    private final Streams streams = new Streams(42);

    /** Числа велосипеда 17 не зависят от того, кого спросили до него и сколько раз. */
    @Test
    void orderOfCallsDoesNotMatter() {
        Streams.Stream bikes = streams.stream("bike");
        long alone = bikes.at(17).nextLong();

        for (long id = 1; id < 17; id++) bikes.at(id).nextLong();

        assertThat(bikes.at(17).nextLong()).isEqualTo(alone);
    }

    /** Один генератор на всех: лишний вызов у первого сдвинул числа второго. */
    @Test
    void oneGeneratorForAllDependsOnOrder() {
        SplitMix64 before = new SplitMix64(42);
        before.nextLong();                      // велосипед 1: одно число
        long second = before.nextLong();        // велосипед 2

        SplitMix64 after = new SplitMix64(42);
        after.nextLong();
        after.nextLong();                       // велосипеду 1 понадобилось ещё одно число
        assertThat(after.nextLong()).isNotEqualTo(second); // и велосипед 2 — уже другой
    }

    @Test
    void nameKeyAndDayAllMatter() {
        LocalDate day = LocalDate.of(2026, 6, 1);
        long base = streams.stream("ride").at(7, day).nextLong();

        assertThat(streams.stream("rider").at(7, day).nextLong()).isNotEqualTo(base);
        assertThat(streams.stream("ride").at(8, day).nextLong()).isNotEqualTo(base);
        assertThat(streams.stream("ride").at(7, day.plusDays(1)).nextLong()).isNotEqualTo(base);
        assertThat(new Streams(43).stream("ride").at(7, day).nextLong()).isNotEqualTo(base);
        assertThat(new Streams(42).stream("ride").at(7, day).nextLong()).isEqualTo(base);
    }

    /** Примеры из описания FNV: хеш у нас тот же, что у всех. */
    @ParameterizedTest
    @CsvSource({"'', cbf29ce484222325", "a, af63dc4c8601ec8c", "foobar, 85944171f73967e8"})
    void hashIsFnv1a(String text, String hex) {
        assertThat(Long.toHexString(Streams.hash(text))).isEqualTo(hex);
    }
}
```

```java
// src/test/java/example/velo/gen/BikesTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class BikesTest {
    private final List<Station> stations = StationSource.stations();

    /** Докупили сорок велосипедов — прежние сто шестьдесят не изменились. */
    @Test
    void moreBikesDoNotChangeTheOldOnes() {
        List<Bike> before = Bikes.generate(new Streams(42), stations, 160);
        List<Bike> after = Bikes.generate(new Streams(42), stations, 200);

        assertThat(after.subList(0, 160)).isEqualTo(before);
    }

    @Test
    void aboutThirtyPercentAreElectric() {
        List<Bike> bikes = Bikes.generate(new Streams(42), stations, 10_000);
        long electric = bikes.stream().filter(b -> b.kind() == BikeKind.ELECTRIC).count();

        assertThat(electric).isBetween(2_850L, 3_150L);
    }

    @Test
    void otherSeedGivesOtherBikes() {
        assertThat(Bikes.generate(new Streams(43), stations, 160))
                .isNotEqualTo(Bikes.generate(new Streams(42), stations, 160));
    }
}
```
