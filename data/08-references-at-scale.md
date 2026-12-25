# Ссылки на сотни миллионов строк: как проверить внешние ключи и уместиться в память

> «Как сделать свою базу данных» · статья 8 · читать минут 20
>
> **Для кого.** Ты отдаёшь набор данных файлами, и базы, которая проверит
> внешние ключи, рядом нет. Или `HashSet<Long>` с номерами уже не помещается
> в память. Чтобы повторить, нужны JDK 25, Maven и песочница `velo` после
> [статьи 7](https://hammerhall.io/ledger/data/7-plausible-data).
>
> **Что будет.** Проверка, которая останавливает сборку на поездке без
> клиента. Сто миллионов номеров в 16 МБ: по биту на номер. И что делать,
> когда номера идут не подряд или не помещаются в память совсем.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем проверять ссылки

Клиент велопроката попросил удалить свои данные. Строку в таблице клиентов
стёрли, а его поездки остались. Теперь тот, кто просит отчёт, считает выручку
двумя способами, и ответы расходятся:

| как считали | поездок | выручка, ₽ |
|---|--:|--:|
| все поездки подряд | 111 099 | 26 279 305,35 |
| по каждому клиенту, потом вместе | 111 063 | 26 270 900,50 |

Не хватает 36 поездок и 8404 рублей 85 копеек. Ни одна программа при этом
не упала: каждый файл прочитался, каждая строка в нём правильная.

Прокат и город Ольховск выдуманы. Велопроката в `hammerhall-data` нет — это
пример для статьи, а числа в таблице настоящие, их посчитала программа.

**Ссылка** — столбец, в котором лежит номер строки из другой таблицы.
У поездки таких четыре: велосипед, клиент, станция, где взяли, и станция, где
вернули. В базе это внешний ключ, слово `REFERENCES` из
[статьи 3](https://hammerhall.io/ledger/data/3-one-schema). Поездку
без клиента база не примет, вот ответ Postgres 16:

```
ERROR:  insert or update on table "ride" violates foreign key constraint "ride_rider_id_fkey"
DETAIL:  Key (rider_id)=(7) is not present in table "rider".
```

Но `velo` отдаёт файлы, и базы рядом с ним нет. Тот, кто их скачал, может
читать их программой и ничего не заметить. А кто загрузит в базу, получит
отказ на самой большой таблице и номер одного клиента, даже если потерялась
сотня. Поэтому ссылки проверяет сама сборка, до записи файла.

Если ты пришёл за одним ответом, вот он. Сложи в множество номера строк,
на которые ссылаются, и спроси его о каждой ссылке. Номера идут подряд —
возьми `BitSet`, это бит на номер. Идут вразброс — отсортированный `long[]`
и двоичный поиск, восемь байт на номер.

---

## Часть 1. Поездка без клиента

### Список ссылок уже есть

Проверке нужно знать, какие столбцы — ссылки. Можно перечислить их руками, но
через месяц в схеме появится новый столбец, и в список его никто не допишет.

В статье 3 описание столбца уже хранит имя таблицы, на которую он ссылается.
Проверка `RefCheck` берёт его оттуда:

```java
Column<T> key = table.columns().getFirst();                // первый столбец — номер строки
List<Column<T>> refs = table.columns().stream().filter(c -> c.ref() != null).toList();
```

Добавил ссылку в схему — она уже проверяется.

### Запомнить номера, найти ссылку

Дальше один проход по строкам. Номер самой строки запоминаем, номер в каждой
ссылке ищем среди запомненных раньше:

```java
IdSet own = new IdSet();
long count = 0;
for (T row : rows) {
    own.add(key.number(row));
    count++;
    for (Column<T> c : refs) {
        checked++;
        long target = c.number(row);
        if (!ids.get(c.ref()).contains(target)) {          // такой строки в той таблице не было
            …
        }
    }
}
…
ids.put(table.name(), own);                                // на эти номера сошлются следующие таблицы
```

`ids` — карта `Map`: имя таблицы и её номера. `IdSet` — наше множество номеров.
Пока считай его обычным `HashSet<Long>`: те же `add`, `contains` и `size`. Чем
он лучше, увидим в части 2. Полные файлы — в «Примере целиком» в конце. Там
же строки `import`: в коротких кусках их нет.

Таблица, на которую ссылаются, идёт раньше той, что ссылается: станции,
велосипеды, клиенты, поездки. Перепутаешь порядок, и проверка скажет об этом
прямо, а не объявит битыми все поездки разом:

```
ride: таблица rider ещё не проверена
```

### Проверить, потом записать

В `Main` проверка встала перед записью. Таблица с битой ссылкой до диска
не доходит:

```java
private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
    refs.table(table, rows);
    refs.orThrow();                                        // есть ошибка — дальше не идём
    TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
    …
}
```

Возьми файлы из «Примера целиком», положи их в `velo` поверх прежних и собери
набор:

```bash
mvn verify
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz       6875 строк  содержимое e1626bb4dbf6d0c9…
ride.tsv.gz      111099 строк  содержимое dfa4e58f12e5079b…
ссылок проверено 444596, номера заняли 17960 байт
```

Ссылок столько потому, что у каждой из 111 099 поездок их четыре, и ещё
по одной у двухсот велосипедов: станция приписки.

Теперь потеряй клиента 7. В `Main` замени строку про `RIDER`:

```java
// фрагмент: клиента 7 удалили, а поездки его остались
table(out, refs, VeloSchema.RIDER, data.riders().stream().filter(r -> r.id() != 7).toList());
```

```bash
mvn -q compile
java -cp target/classes example.velo.Main out-7
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz       6874 строк  содержимое dc44ea35cbc36095…
Exception in thread "main" java.lang.IllegalStateException: ошибок 36, первые: [ride 163: rider_id = 7, а в rider такого номера нет, …
```

Последняя строка сокращена: проверка называет первые пять ошибок и говорит,
сколько их всего. Вот они, те самые 36 поездок.

⚠️ Три таблицы в `out-7` всё-таки лежат. Каждую проверяют и сразу пишут,
а беда нашлась на четвёртой. Как не отдать по ошибке такую недоделанную папку,
рассказывает [статья 12](https://hammerhall.io/ledger/data/12-release).

Верни строку в `Main` как было.

---

## Часть 2. Бит на номер

### Сколько весит `HashSet<Long>`

У `velo` клиентов 6875, их номера поместятся куда угодно. А в наборе
об авиаперевозках из `hammerhall-data` 47 миллионов билетов, и на них
ссылаются 70,8 миллиона перелётов
([README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md)).

Измерим, сколько памяти просят номера. Рядом с `pom.xml` сохрани программу.
В Java 25 маленькую программу запускают прямо из исходника, без класса вокруг
`main` и почти без `import`:

```java
// MeasureMemory.java — сколько памяти занимают номера: MeasureMemory.java hashset|idset|dates СКОЛЬКО
import example.velo.check.IdSet;

void main(String[] args) {
    long count = Long.parseLong(args[1]);
    long before = used();
    long size, after;
    if (args[0].equals("hashset")) {
        var ids = new HashSet<Long>();
        for (long id = 1; id <= count; id++) ids.add(id);
        after = used();
        size = ids.size();                                 // до этой строки множество из памяти не уберут
    } else {
        // dates — номер из даты и счётчика: 20261201000000001
        long start = args[0].equals("dates") ? 20_261_201_000_000_000L : 0;
        var ids = new IdSet();
        for (long i = 1; i <= count; i++) ids.add(start + i);
        after = used();
        size = ids.size();
    }
    IO.println("номеров " + size + ", занято КБ: " + (after - before) / 1024);
}

long used() {
    System.gc();                                           // убрать мусор, потом считать занятое
    var jvm = Runtime.getRuntime();
    return jvm.totalMemory() - jvm.freeMemory();
}
```

Объекты Java живут в **куче**, и флаг `-Xmx512m` запрещает ей расти дальше
512 МБ. Пять миллионов номеров подряд, от 1:

```bash
java -Xmx512m -cp target/classes MeasureMemory.java hashset 5000000
```

```
номеров 5000000, занято КБ: 306783
```

Это 300 МБ, около 63 байт на номер. А само число `long` занимает восемь.
Остальное — обёртка:

| что хранит `HashSet` на каждый номер | байт |
|---|--:|
| объект `Long`: внутри него лежит число | 24 |
| узел: хеш, ссылки на номер, на значение и на соседа | 32 |
| место в массиве узлов; мест заведено с запасом | около 7 |

### Стойка с номерами мест

Помнишь, в [статье 6](https://hammerhall.io/ledger/data/6-stable-ids) номера
выдавали подряд: 1, 2, 3 и дальше? Тогда хранить сами номера незачем.

Представь стойку на станции, где у каждого места свой номер. Чтобы узнать,
занято ли седьмое, смотрят на него самого. Список занятых мест никто
не ведёт.

**Битовая карта** устроена так же. Это длинный ряд битов, и номер — это место
в ряду. Единица значит «такой номер есть», ноль — «нет»:

```
номер   0  1  2  3  4  5  6  7  8  9
бит     0  1  1  1  1  1  1  0  1  1
                             ↑
                   клиента 7 удалили
```

Дальше в статье «карта» без слова `Map` — это она.

Писать карту самому не надо. В Java есть **`BitSet`**, класс из `java.util`:
`set(8)` ставит единицу, `get(7)` смотрит на бит, `cardinality()` считает
единицы. Ряд растёт сам, когда приходит номер больше прежних.

Внутри `IdSet` как раз `BitSet`, он назван `dense`, «плотный». Те же пять
миллионов, а потом сто:

```bash
java -Xmx512m -cp target/classes MeasureMemory.java idset 5000000
java -Xmx512m -cp target/classes MeasureMemory.java idset 100000000
java -Xmx512m -cp target/classes MeasureMemory.java hashset 100000000
```

```
номеров 5000000, занято КБ: 1537
номеров 100000000, занято КБ: 16897
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
```

| номеров | `HashSet<Long>` | `IdSet` |
|--:|--:|--:|
| 5 миллионов | 300 МБ | 1,5 МБ |
| 100 миллионов | не поместился в 512 МБ | 16,5 МБ |

Снято на Java 25, на машине с двумя процессорами. У тебя числа будут немного
другими: программа меряет всю кучу, а не одно множество.

🔑 Номера идут подряд — храни не номер, а бит на его месте.

### Один большой номер

⚠️ Карта платит за самый большой номер, а не за то, сколько их. Положи
в `BitSet` единственный номер, два миллиарда, и он займёт 238 МБ: ряд пришлось
дотянуть до этого места.

Поэтому у карты есть граница, `DENSE_LIMIT`. Это 2²⁸, около 268 миллионов,
и карта не вырастет больше 32 МБ:

```java
public void add(long id) {
    if (id >= 0 && id < DENSE_LIMIT) {
        dense.set((int) id); // id < 2^28 — в int помещается
        return;
    }
    …                                                      // остальным — другое место, часть 3
}
```

⚠️ Проверка границы стоит раньше, чем `(int) id`, и это важно. `BitSet`
понимает только `int`, а лишние биты Java при таком переводе отбрасывает
молча. Номер 5 000 000 000 стал бы 705 032 704, и карта ответила бы «есть»
про строку, которой никогда не было.

---

## Часть 3. Когда номера не подряд

### Отсортированный массив

Номер могла выдать чужая система. Например, 20261201000000001: дата и счётчик
внутри дня. Карту до такого места не дотянуть. Но это всё ещё число, а восемь
байт на номер куда меньше шестидесяти трёх. Значит, кладём номера в простой
массив `long[]`, без объектов.

Осталось быстро искать. Перебирать сто миллионов чисел ради каждой ссылки
нельзя. Поэтому массив сортируют и ищут **двоичным поиском**: смотрят в середину
и сразу отбрасывают половину, где нужного числа быть не может. Потом
то же с оставшейся половиной. На пяти миллионах номеров хватает 23 шагов,
на ста миллионах — 27.

Обе части в Java готовы, это `Arrays.sort` и `Arrays.binarySearch`:

```java
public boolean contains(long id) {
    if (id >= 0 && id < DENSE_LIMIT) return dense.get((int) id);
    sortOnce();
    // binarySearch ищет только в первых othersCount ячейках; результат ≥ 0 — нашёл
    return Arrays.binarySearch(others, 0, othersCount, id) >= 0;
}
```

```bash
java -Xmx512m -cp target/classes MeasureMemory.java dates 5000000
```

```
номеров 5000000, занято КБ: 66049
```

Это 64,5 МБ. Самим номерам хватило бы 38, но массив растёт вдвое, и в нём
осталось свободное место.

⚠️ В неотсортированном массиве `binarySearch` не упадёт. Документация говорит,
что ответ не определён, то есть может быть любым. Поэтому `add` снимает
отметку «отсортирован», а `sortOnce` перед поиском проверяет её и, если надо,
сортирует заново.

Отсюда правило: сначала все `add`, потом все `contains`. Если чередовать,
сортировка пойдёт перед каждым поиском. На нашей машине 40 000 номеров
вперемежку заняли от 0,7 до 2 секунд, а по порядку — меньше сотой доли
секунды.

### Номер выдан дважды

Множество повтора не замечает: положи в него семёрку два раза, внутри будет
одна. Поэтому `RefCheck` считает ещё и строки:

```java
if (own.size() != count) error(table.name() + ": строк " + count + ", разных номеров " + own.size());
```

Какой именно номер выдан дважды, проверка не скажет. Это цена простоты.
Зато она стоит одно сложение на строку.

💡 Если файл уже отсортирован по номеру, множество для этого не нужно вовсе.
Одинаковые номера стоят рядом, и хватает сравнить строку с предыдущей. Так
делают и в `hammerhall-data`
([`Integrity.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/Integrity.java#L34)):
«повтор бывает только у соседей: сравнение с предыдущей строкой».

---

## Часть 4. Когда не помещается и массив

### Отрезки на диске

Восемь байт на номер — это мало, пока номеров не миллиард: тогда нужно уже
восемь гигабайт. Здесь помогает **внешняя сортировка**. Она сортирует то, что
в память целиком не входит, и часть работы держит на диске.

Пусть в память помещаются только четыре номера, а их двенадцать:

```
порция из памяти       отсортировали и записали на диск
9  2  7  4        →    отрезок 1:   2  4  7  9
8  4 11  1        →    отрезок 2:   1  4  8 11
5 12  3 10        →    отрезок 3:   3  5 10 12

слияние           →    1  2  3  4  4  5  7  8  9 10 11 12
                                ↑  ↑
                          повтор: стоят рядом
```

Каждую порцию сортируют в памяти и пишут в свой файл, его называют
**отрезком**. Внутри отрезка порядок есть, между отрезками — нет. Порядок
наводит **слияние**. Все отрезки открывают сразу и смотрят только на первое
число каждого. Наименьшее забирают, и на его место встаёт следующее из того же
отрезка. Числа выходят по возрастанию, а одинаковые — друг за другом.

В памяти при слиянии лежит по нескольку чисел от отрезка. Поэтому миллиард
номеров можно проверить на повторы и в маленькой куче, лишь бы хватило диска.

В `hammerhall-data` так ищет повторы класс
[`LongRuns`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/LongRuns.java#L18-L21),
отрезок у него — 4 миллиона ключей, 32 МБ. Вот его описание: «полный массив…
сортируется и сбрасывается на диск отрезком; в конце — слияние отрезков, равные
соседи — повтор».

То же делает и сама база. Сортировка в Postgres, которой не хватило памяти
`work_mem`, по документации пишет временные файлы на диск.

Своего слияния в `velo` нет. Самая длинная его таблица — поездки, и карта
её номеров занимает 16 КБ.

### Ссылка пришла раньше цели

В `velo` клиент всегда записан раньше своей поездки. В большом наборе таблицы
часто пишут одновременно, и ссылка может обогнать строку, на которую
указывает. Сказать «такого номера нет» рано: он ещё придёт.

Тогда ссылку откладывают. Сначала в память, а когда их накопилось слишком
много, — на диск. Проверяют отложенное, когда вторая таблица дописана
до конца. В `hammerhall-data` за диск отвечает класс
[`LongSpill`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/LongSpill.java#L14-L15),
в памяти он оставляет до 4 миллионов ссылок на каждый внешний ключ.

### Чем платим

* **Номера цели всё равно держат в памяти.** Внешняя сортировка нашла
  повторы, но каждую ссылку проще искать в карте или в массиве. У набора
  об авиаперевозках на ключи билетов и перелётов уходит «≈ 4–4,5 ГБ»
  ([описание набора](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/dataset.properties#L16-L18)),
  и кучу ему дают в 8 ГБ.
* **Множество отвечает только «есть» или «нет».** Имени клиента по номеру
  оно не вернёт, для этого нужна карта `Map` со всей её обёрткой.
* **Проверка видит номер, а не смысл.** Запиши поездку клиента 8 на клиента 7,
  и она промолчит: такой клиент есть. Правила дела проверяют отдельно, это
  [статья 10](https://hammerhall.io/ledger/data/10-planted-dirt).

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Поездки без клиента лежат в файле, и ни одна программа не упала. По чему
   видно, что набор испорчен?
2. Почему список ссылок берут из схемы, а не пишут в самой проверке?
3. Откуда у `HashSet<Long>` 63 байта на номер, если `long` занимает восемь?
4. Сколько памяти займёт битовая карта, если номеров всего три: 1, 2
   и 200 000 000?
5. Что случится, если убрать проверку границы и сразу написать
   `dense.set((int) id)`?
6. Почему между `add` и `contains` нельзя бегать туда и обратно?
7. Номер выдан дважды. Как это заметила проверка, если множество повторов
   не хранит?
8. Почему после слияния отрезков одинаковые номера оказываются рядом?

---

## Что дальше

[Статья 9 «Три размера одного набора»](https://hammerhall.io/ledger/data/9-three-sizes):
сто миллионов строк ради каждой мелкой правки не собирают. Нужен маленький
набор, и просто вырезать его из большого нельзя: сломаются как раз ссылки.

## Первоисточники

* [Java 25: BitSet](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/BitSet.html) —
  чем `size()` отличается от `length()` и `cardinality()`;
* [Java 25: Arrays](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Arrays.html) —
  что обещает `binarySearch` и чего не обещает;
* [Java 25: HashMap](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/HashMap.html) —
  откуда в таблице запас свободных мест; `HashSet` хранит номера в ней;
* [PostgreSQL: Foreign Keys](https://www.postgresql.org/docs/current/ddl-constraints.html#DDL-CONSTRAINTS-FK) —
  те же ссылки, но проверяет их база;
* [PostgreSQL: work_mem](https://www.postgresql.org/docs/current/runtime-config-resource.html#GUC-WORK-MEM) —
  когда сортировка уходит во временные файлы.

---

## Пример целиком

Это песочница `velo` после статьи 8. Новых файлов четыре: `IdSet`, `RefCheck`
и тесты к ним. Ещё два, `Column` и `Main`, замени целиком. Остальное прежнее,
из статьи 7. `MeasureMemory.java` сюда не входит: он живёт рядом с проектом, а не в нём.

Множество номеров: битовая карта и отсортированный массив:

```java
// src/main/java/example/velo/check/IdSet.java
package example.velo.check;

import java.util.Arrays;
import java.util.BitSet;

/**
 * Множество id без {@code HashSet<Long>}. Плотные неотрицательные id (1, 2, 3… — так их выдаёт {@code Ids})
 * хранятся битовой картой: бит на каждое число от 0 до наибольшего, 100 млн id — от 12,5 МБ. Прочие
 * (отрицательные, огромные) — в массиве {@code long[]}: его сортируют один раз и ищут двоичным поиском,
 * 8 байт на id.
 *
 * <p>Сначала все {@link #add}, потом {@link #contains}: массив сортируется при первом поиске.
 */
public final class IdSet {
    /** Граница битовой карты: id меньше неё — в карту; карта не вырастет больше 32 МБ. */
    static final long DENSE_LIMIT = 1L << 28;

    private final BitSet dense = new BitSet();
    private long[] others = new long[16];
    private int othersCount;
    private boolean sorted = true;

    public void add(long id) {
        if (id >= 0 && id < DENSE_LIMIT) {
            dense.set((int) id); // id < 2^28 — в int помещается
            return;
        }
        if (othersCount == others.length) others = Arrays.copyOf(others, othersCount * 2); // растём вдвое
        others[othersCount++] = id;
        sorted = false;
    }

    public boolean contains(long id) {
        if (id >= 0 && id < DENSE_LIMIT) return dense.get((int) id);
        sortOnce();
        // binarySearch ищет только в первых othersCount ячейках; результат ≥ 0 — нашёл
        return Arrays.binarySearch(others, 0, othersCount, id) >= 0;
    }

    /** Сколько разных id. */
    public long size() {
        sortOnce();
        return dense.cardinality() + othersCount;
    }

    /** Оценка памяти, байт: карта (по наибольшему id) плюс массив (по ёмкости, а не по числу id). */
    public long bytes() {
        return dense.size() / 8 + 8L * others.length;
    }

    /** Сортирует массив и выбрасывает повторы — один раз после серии add. */
    private void sortOnce() {
        if (sorted) return;
        Arrays.sort(others, 0, othersCount);
        int w = 0;
        for (int i = 0; i < othersCount; i++) {
            if (w == 0 || others[i] != others[w - 1]) others[w++] = others[i]; // повтор не переписываем
        }
        othersCount = w;
        sorted = true;
    }
}
```

Проверка ссылок по описанию схемы:

```java
// src/main/java/example/velo/check/RefCheck.java
package example.velo.check;

import example.velo.schema.Column;
import example.velo.schema.Table;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Каждая ссылка ведёт к строке: у поездки есть её велосипед, клиент и обе станции. Какие столбцы — ссылки,
 * проверка узнаёт из описания схемы. Таблицы дают ей по порядку: сначала цель, потом те, кто ссылается.
 */
public final class RefCheck {
    /** Сколько ошибок запоминать словами: первых хватит, чтобы понять причину. */
    private static final int SHOW = 5;

    private final Map<String, IdSet> ids = new HashMap<>();
    private final List<String> errors = new ArrayList<>();
    private long checked;
    private long broken;

    /** Проверить таблицу и запомнить её номера: на них будут ссылаться следующие. */
    public <T> void table(Table<T> table, Iterable<T> rows) {
        Column<T> key = table.columns().getFirst();
        List<Column<T>> refs = table.columns().stream().filter(c -> c.ref() != null).toList();
        for (Column<T> c : refs) {
            if (!ids.containsKey(c.ref())) {
                throw new IllegalStateException(table.name() + ": таблица " + c.ref() + " ещё не проверена");
            }
        }
        IdSet own = new IdSet();
        long count = 0;
        for (T row : rows) {
            own.add(key.number(row));
            count++;
            for (Column<T> c : refs) {
                checked++;
                long target = c.number(row);
                if (!ids.get(c.ref()).contains(target)) {
                    error(table.name() + " " + key.number(row) + ": " + c.name() + " = " + target + ", а в "
                            + c.ref() + " такого номера нет");
                }
            }
        }
        // множество повторов не хранит: разных номеров меньше, чем строк, — какой-то номер выдан дважды
        if (own.size() != count) error(table.name() + ": строк " + count + ", разных номеров " + own.size());
        ids.put(table.name(), own);
    }

    private void error(String what) {
        broken++;
        if (errors.size() < SHOW) errors.add(what);
    }

    /** Остановить сборку, если что-то не сошлось. */
    public void orThrow() {
        if (broken > 0) throw new IllegalStateException("ошибок " + broken + ", первые: " + errors);
    }

    /** Сколько ссылок проверено. */
    public long checked() {
        return checked;
    }

    /** Сколько памяти заняли номера, байт. */
    public long bytes() {
        return ids.values().stream().mapToLong(IdSet::bytes).sum();
    }
}
```

В описании столбца появился метод `number`:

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
 */
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value) {

    /** Обычный столбец, без ссылки. */
    public static <T> Column<T> of(String name, ColType type, String about, Function<T, Object> value) {
        return new Column<>(name, type, null, about, value);
    }

    /** Тот же столбец, но со ссылкой на номер в таблице {@code table}. */
    public Column<T> ref(String table) {
        return new Column<>(name, type, table, about, value);
    }

    /** Значение столбца в этой записи — текстом для TSV. */
    String text(T row) {
        return type.text(value.apply(row));
    }

    /** Значение столбца-номера — числом: ключ или ссылка. */
    public long number(T row) {
        return ((Number) value.apply(row)).longValue(); // Integer и Long — оба Number
    }
}
```

Проверка перед записью каждой таблицы:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.RefCheck;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/** Собрать набор: {@code java -cp target/classes example.velo.Main ПАПКА}. */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("запуск: java -cp target/classes example.velo.Main ПАПКА");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        VeloData data = VeloData.generate(SEED, Period.VELO);
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("ссылок проверено %d, номера заняли %d байт%n", refs.checked(), refs.bytes());
    }

    /** Сначала проверить таблицу, потом записать: набор с битой ссылкой до диска не доходит. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d строк  содержимое %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

Тесты:

```java
// src/test/java/example/velo/check/IdSetTest.java
package example.velo.check;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class IdSetTest {

    @Test
    void denseIdsGoToBitmap() {
        IdSet ids = new IdSet();
        for (long id = 1; id <= 1_000_000; id++) ids.add(id);
        assertThat(ids.contains(1)).isTrue();
        assertThat(ids.contains(1_000_000)).isTrue();
        assertThat(ids.contains(0)).isFalse();
        assertThat(ids.contains(1_000_001)).isFalse();
        assertThat(ids.size()).isEqualTo(1_000_000);
        // бит на id: миллион id — около 131 КБ (карта растёт удвоением); в long[] было бы 8 МБ
        assertThat(ids.bytes()).isLessThan(150_000);
    }

    @Test
    void sparseIdsGoToSortedArray() {
        IdSet ids = new IdSet();
        long[] odd = {-7, 5_000_000_000L, Long.MAX_VALUE, IdSet.DENSE_LIMIT, -7}; // -7 — дважды
        for (long id : odd) ids.add(id);
        ids.add(42); // плотный рядом с прочими
        assertThat(ids.contains(-7)).isTrue();
        assertThat(ids.contains(5_000_000_000L)).isTrue();
        assertThat(ids.contains(Long.MAX_VALUE)).isTrue();
        assertThat(ids.contains(IdSet.DENSE_LIMIT)).isTrue();
        assertThat(ids.contains(42)).isTrue();
        assertThat(ids.contains(-8)).isFalse();
        assertThat(ids.contains(4_999_999_999L)).isFalse();
        assertThat(ids.size()).isEqualTo(5); // повтор -7 не считается
    }

    @Test
    void addAfterSearchIsFoundToo() {
        IdSet ids = new IdSet();
        ids.add(-1);
        assertThat(ids.contains(-2)).isFalse(); // массив отсортирован
        ids.add(-2);                            // и снова не отсортирован
        assertThat(ids.contains(-2)).isTrue();
    }
}
```

```java
// src/test/java/example/velo/check/RefCheckTest.java
package example.velo.check;

import example.velo.gen.VeloData;
import example.velo.model.Rider;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class RefCheckTest {
    private static final VeloData DATA =
            VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2025, 11, 1)));

    private static RefCheck check(List<Rider> riders) {
        RefCheck refs = new RefCheck();
        refs.table(VeloSchema.STATION, DATA.stations());
        refs.table(VeloSchema.BIKE, DATA.bikes());
        refs.table(VeloSchema.RIDER, riders);
        refs.table(VeloSchema.RIDE, DATA.rides());
        return refs;
    }

    @Test
    void everyReferenceFindsItsRow() {
        RefCheck refs = check(DATA.riders());

        refs.orThrow(); // ничего не бросил — всё сошлось
        // у велосипеда одна ссылка, у поездки — четыре
        assertThat(refs.checked()).isEqualTo(DATA.bikes().size() + 4L * DATA.rides().size());
    }

    /** Клиента удалили, а его поездки остались: проверка называет и поездку, и столбец. */
    @Test
    void lostRiderIsNoticed() {
        List<Rider> riders = new ArrayList<>(DATA.riders());
        riders.remove(6); // клиент номер 7

        assertThatThrownBy(() -> check(riders).orThrow())
                .hasMessageContaining("rider_id = 7, а в rider такого номера нет");
    }

    @Test
    void sameNumberTwiceIsNoticed() {
        List<Rider> riders = new ArrayList<>(DATA.riders());
        riders.add(riders.getFirst());

        assertThatThrownBy(() -> check(riders).orThrow()).hasMessageContaining("rider: строк");
    }

    @Test
    void targetGoesFirst() {
        assertThatThrownBy(() -> new RefCheck().table(VeloSchema.BIKE, DATA.bikes()))
                .hasMessage("bike: таблица station ещё не проверена");
    }
}
```
