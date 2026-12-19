# Top-k: сортировка или куча

> «Опора и отклонение» · статья 15 · читать минут 25
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из «Стримов» пригодятся компараторы
> и `reversed` из [статьи 3 «Стримов»](https://hammerhall.io/ledger/streams/3-sorting)
> и «топ-N» — `sorted` и `limit` — из [статьи 7 «Стримов»](https://hammerhall.io/ledger/streams/7-streams-over-maps);
> из этой серии — счёт сравнений и n·log₂ n [статьи 3](https://hammerhall.io/ledger/algorithms/3-all-pairs),
> запись `Sales` [статьи 12](https://hammerhall.io/ledger/algorithms/12-two-passes) и ранги
> при ничьей из [статьи 14](https://hammerhall.io/ledger/algorithms/14-ranks-and-ties).
>
> **Что будет.** Почему `sorted` и `limit(10)` стоят столько же,
> сколько сортировка всех; что такое куча и почему для самых больших
> на её вершине нужен слабейший; почему на 294 гостях куча и сортировка
> почти вровень, а на 7821 куча с проверкой вершины дешевле в 11 раз;
> что делать с ничьей на границе k.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем top-k

Хозяйка «Наковальни» заводит золотые карты: десять гостей, которые
потратили за месяц больше всех, получают скидку на следующий месяц.
Данные — тот же месяц: `orders(42, 300, 30)`, 2843 заказа от 294 гостей.

Десять лучших из многих — задача **top-k**: k лучших из n, когда k
намного меньше n. Это «топ-N» из статьи 7 «Стримов», только в книгах
об алгоритмах число лучших зовут k. Войдёт ли гость в десятку, решает
порог — траты десятого. Это тоже опора, как средняя в статье 12, только
её находят по месту в ряду.

Стримом ответ — одна строка: `sorted` и `limit`. Только сортировка
выстроит по порядку всех 294 гостей, а нужны десять. Статья о том, как
платить только за десятку.

---

## Часть 1. Сортировка и limit

### Кто щедрее

Траты гостей за месяц даёт `salesBy(orders, Order::guest)` из статьи 12:
запись `Sales`, где `key` — номер карты, `revenue` — траты, `count` —
число заказов; код — в «Примере целиком». Кто щедрее, решает
компаратор:

```java
/** Кто щедрее: больше траты за месяц — раньше; при равных тратах — меньше номер карты. */
static final Comparator<Sales> GENEROUS_FIRST = Comparator.comparingInt(Sales::revenue).reversed()
        .thenComparingInt(Sales::key);
```

`reversed()` до `thenComparingInt` разворачивает только траты (статья 3
«Стримов»). Второй ключ — правило ничьей, как в статье 3; зачем оно,
покажет часть 3.

### Счётчик сравнений

Работу мерим сравнениями, как в статьях 3 и 7: вызов компаратора —
одно сравнение, и у сортировки, и у кучи.

```java
long comparisons = 0;   // сколько раз сравнили два элемента — только для наблюдения

/** Тот же порядок, но каждый вызов compare — одно сравнение в счётчике. */
<T> Comparator<T> counted(Comparator<T> comparator) {
    return (a, b) -> {
        comparisons++;
        return comparator.compare(a, b);
    };
}
```

`<T>` перед типом ответа делает метод **обобщённым** (generic): `T` —
любой тип элементов, один на всю строку, как в `Optional<T>` из статьи 2
«Стримов». Какой, Java видит по аргументу: `GENEROUS_FIRST` —
`Comparator<Sales>`, значит, `T` — `Sales`; в части 3 — `Order`.

Поле `comparisons` — только для наблюдения: лямбда меняет его снаружи —
побочное действие, как в статье 12.

### Отсортировать и взять k

```java
/** k лучших сортировкой: отсортировать всех и взять первые k. В better лучший идёт раньше. */
<T> List<T> topBySorting(List<T> items, Comparator<T> better, int k) {
    return items.stream().sorted(counted(better)).limit(k).toList();
}
```

Возьмём десятерых, а потом — для сравнения — всех 294. `guests` и `k` —
переменные `main`: траты гостей и `int k = 10;`.

```java
comparisons = 0;
List<Sales> top = topBySorting(guests, GENEROUS_FIRST, k);
long sortWork = comparisons;
comparisons = 0;
topBySorting(guests, GENEROUS_FIRST, guests.size());
IO.println(k + " самых щедрых из " + guests.size() + ": " + labels(top));
IO.println("сортировка: сравнений " + sortWork + "; все " + guests.size() + " по порядку — "
        + comparisons);
```

```
10 самых щедрых из 294: [97:11750, 264:10760, 265:10330, 182:9700, 234:9500, 134:9440, 266:9210, 82:9170, 147:9070, 262:8920]
сортировка: сравнений 2039; все 294 по порядку — 2039
```

`labels` печатает гостей коротко, как в статье 7: «97:11750» — номер
карты и траты. Порог десятки — 8920 ₽, траты гостя 262.

Сравнений 2039 — столько же, сколько у сортировки всех 294. Как
в статье 3 «Стримов»: сортировка не выдаст ни одного результата, пока
не увидит все элементы, — так и в документации пакета стримов. В JDK 25
`sorted` и сортирует весь список, сколько бы ни взял `limit`, — это
показал счётчик.

Сортировка стоит порядка n·log₂ n сравнений (статья 3): 294 · 8,2 ≈ 2410,
вышло 2039. А хозяйке из всего ряда нужны десять первых, порядок
остальных 284 ей ни к чему.

Как платить только за десятку? Держать десять лучших из уже виденных
и каждого нового сравнивать с самым слабым из них. Слабее — мимо.
Сильнее — слабейший уходит, новый входит. Но где слабейший? В списке
его ищут проходом — около k сравнений на гостя. Нужна структура,
которая отдаёт слабейшего сразу и дёшево чинится после замены. Это куча.

---

## Часть 2. Куча

### Массив, где у места есть родитель и дети

**Куча** (двоичная куча, binary heap: у родителя два ребёнка) — массив,
в котором места связаны как родители и дети: у места i дети — места
2i + 1 и 2i + 2, родитель — место (i − 1) / 2, деление целое; у места 0
родителя нет. Правило одно: родитель не больше своих детей. От любого
места по родителям дойдёшь до места 0, и числа по пути не растут, —
значит, на месте 0, **вершине** кучи, наименьший. Остальное
не упорядочено: как стоят два ребёнка одного родителя, куча не следит.

В Java куча — класс `PriorityQueue` из `java.util`, «очередь
с приоритетом»: первым выходит не тот, кто раньше пришёл, а наименьший.
`offer` кладёт элемент, `peek` показывает вершину, `poll` снимает её.
Что меньше, решает естественный порядок или компаратор в конструкторе.

```java
PriorityQueue<Integer> small = new PriorityQueue<>();
for (Sales guest : guests.subList(0, 7)) {
    small.offer(guest.revenue());
}
IO.println("куча: " + small + ", на вершине " + small.peek());
small.poll();
IO.println("сняли вершину: " + small + ", на вершине " + small.peek());
```

```
куча: [320, 2090, 400, 5240, 5160, 5340, 2480], на вершине 320
сняли вершину: [400, 2090, 2480, 5240, 5160, 5340], на вершине 400
```

В кучу легли траты гостей с картами 1–7, по порядку карт: 5240, 2480,
320, 5160, 2090, 5340, 400. В JDK 25 печать показывает массив кучи
как есть; документация этого не обещает (часть 3).

| место | 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|---|
| траты | 320 | 2090 | 400 | 5240 | 5160 | 5340 | 2480 |
| родитель — место | — | 0 | 0 | 1 | 1 | 2 | 2 |
| дети — места | 1, 2 | 3, 4 | 5, 6 | — | — | — | — |

Нарисуй по уровням: наверху 320; под ним 2090 и 400; под 2090 — 5240
и 5160, под 400 — 5340 и 2480. Каждый родитель не больше своих детей.
Но массив не отсортирован: 2090 стоит раньше 400, 5340 — раньше 2480.

### Добавить и снять

Добавить: новый встаёт в конец массива и поднимается — пока родитель
больше, они меняются местами. Так легли последние траты, 400: место 6,
родитель — место 2 с 2480, больше — поменялись; новый родитель —
место 0 с 320, меньше — стоп. Два сравнения.

Снять вершину: на её место встаёт последний элемент и опускается —
из двух детей выбрать меньшего и, если он меньше, поменяться. При снятии
320 на вершину встал последний, 2480; его дети — 2090 и 400, меньший —
400, он меньше 2480 — поменялись; на месте 2 у 2480 один ребёнок, 5340,
больше — стоп. Три сравнения, и на вершине 400 — следующий по величине.

Каждый полный уровень вдвое длиннее прошлого, поэтому в куче из k элементов
уровней около log₂ k: у десяти мест их четыре — 0; 1–2; 3–6; 7–9.
Подъём делает не больше одного сравнения на уровень, спуск — не больше
двух. Добавить и снять стоят порядка log₂ k сравнений, посмотреть
вершину — ни одного. Так и в документации `PriorityQueue`:
«O(log(n)) time» у `offer` и `poll`; n там — размер кучи.

### Десятка в куче

Куча держит лучших из тех, кого уже видели, а на вершине должен быть
слабейший из них: его и выкидывают. Значит, куче нужен компаратор,
обратный «лучший первым», — `reversed()`:

```java
/** k лучших кучей «добавь и выкинь»: каждый — в кучу; стало k + 1 — снять вершину. k — от 1. */
<T> List<T> topByHeap(List<T> items, Comparator<T> better, int k) {
    Comparator<T> counting = counted(better);
    PriorityQueue<T> heap = new PriorityQueue<>(counting.reversed());   // на вершине — слабейший
    for (T item : items) {
        heap.offer(item);
        if (heap.size() > k) {
            heap.poll();                                               // выкинуть слабейшего
        }
    }
    return heap.stream().sorted(counting).toList();                    // куча порядка не обещает
}
```

После последнего гостя в куче десять лучших. Это цикл, а не стрим:
куча живёт от гостя к гостю — это состояние, а для состояния, как
в [статье 10 «Стримов»](https://hammerhall.io/ledger/streams/10-own-collector), честнее цикл.

```java
comparisons = 0;
List<Sales> byHeap = topByHeap(guests, GENEROUS_FIRST, k);
IO.println("куча: " + (byHeap.equals(top) ? "те же " + k : labels(byHeap))
        + ", сравнений " + comparisons);
```

```
куча: те же 10, сравнений 2255
```

Те же десять — но 2255 сравнений, дороже сортировки. Большинство
новых гостей слабее всей десятки. Слабейший в нашей куче — наименьший,
поэтому такой гость поднимается до самой вершины, до трёх сравнений,
а следом `poll` его же и снимает, и спуск чинит кучу — ещё до шести.
Около 7,7 сравнения на гостя (2255 / 294), и почти всё впустую;
сортировке хватило 6,9 (2039 / 294). Куча работает за n·log₂ k,
но с заметной константой — множителем перед формулой.

### Сначала спроси вершину

Незачем пускать в кучу того, кто слабее вершины. Одно сравнение
с `peek` — и слабый проходит мимо, куча не тронута:

```java
/** То же, но сначала сравнить с вершиной: не лучше слабейшего из k — мимо кучи. k — от 1. */
<T> List<T> topByHeapChecked(List<T> items, Comparator<T> better, int k) {
    Comparator<T> counting = counted(better);
    PriorityQueue<T> heap = new PriorityQueue<>(counting.reversed());
    for (T item : items) {
        if (heap.size() < k) {
            heap.offer(item);                                          // k ещё не набрано
        } else if (counting.compare(item, heap.peek()) < 0) {          // лучше слабейшего
            heap.poll();
            heap.offer(item);
        }
    }
    return heap.stream().sorted(counting).toList();
}
```

```
с проверкой вершины: те же 10, сравнений 544
```

Почти вчетверо дешевле сортировки: 2039 / 544 ≈ 3,7. После первых
десяти каждый гость — одна проверка, всего 284; остальное — первая
десятка, немногие прошедшие и сортировка в конце. Вершина — планка:
десятый из лучших среди уже виденных. Чем больше гостей позади, тем
выше планка и тем реже её берут.

Сравнение строгое, `< 0`: равный вершине не лучше её и проходит мимо.

🔑 Куча держит k лучших, на вершине — слабейший из них. Каждого нового
сначала сравни с вершиной.

---

## Часть 3. Три ловушки

### ⚠️ На вершине — слабейший

Рука тянется отдать куче тот же компаратор, что сортировке, — «лучший
первым». Тогда на вершине лучший, `poll` выкидывает лучших, и в куче
остаются десять наименее щедрых (пункт 2 «Сделай руками»). Правило
зеркальное: для k самых больших — куча с наименьшим на вершине,
для k самых маленьких — с наибольшим, например
`new PriorityQueue<>(Comparator.reverseOrder())`.

### ⚠️ Порядка в куче нет

`toString` идёт итератором, а итератор `PriorityQueue`, по документации,
не обещает никакого порядка; нужен порядок — документация советует
отсортировать. Поэтому оба метода кончаются строкой
`heap.stream().sorted(counting)`: k·log₂ k сравнений, для десяти —
капля рядом с n. Без неё десятка придёт в порядке массива (пункт 6
«Сделай руками»).

### ⚠️ Ничья на границе k

Теперь самые дорогие заказы месяца: методы общие, Java подставит
`Order`. Сначала без правила ничьей, потом с ним:

```java
/** Номер четвёртого из четырёх самых дорогих заказов — у сортировки и у обеих куч. */
String fourth(List<Order> orders, Comparator<Order> pricier) {
    return "сортировка — " + topBySorting(orders, pricier, 4).get(3).number()
            + ", куча — " + topByHeap(orders, pricier, 4).get(3).number()
            + ", с проверкой — " + topByHeapChecked(orders, pricier, 4).get(3).number();
}
```

```java
Comparator<Order> pricier = Comparator.comparingInt(Order::total).reversed();
Comparator<Order> pricierThenEarlier = pricier.thenComparingInt(Order::number);
List<Order> six = topBySorting(orders, pricierThenEarlier, 6);
IO.println("шесть самых дорогих: "
        + six.stream().map(order -> order.number() + ":" + order.total()).toList());
IO.println("четвёртый без правила ничьей: " + fourth(orders, pricier));
IO.println("с правилом ничьей: " + fourth(orders, pricierThenEarlier));
```

```
шесть самых дорогих: [1562:1290, 647:1280, 2514:1250, 1245:1230, 1401:1230, 103:1220]
четвёртый без правила ничьей: сортировка — 1245, куча — 1401, с проверкой — 1245
с правилом ничьей: сортировка — 1245, куча — 1245, с проверкой — 1245
```

«1562:1290» — номер заказа и сумма. Три самых дорогих — 1290, 1280
и 1250 ₽. На четвёртую строку претендуют двое: заказы 1245 и 1401,
оба по 1230 ₽.

Без правила ничьей сортировка взяла 1245: она устойчивая, а 1245
в списке раньше. Обе кучи держали оба заказа, пока не пришёл заказ 2514
на 1250 ₽: одного из двух по 1230 пришлось выкинуть, и выкинули того,
кто стоял на вершине. В куче «добавь и выкинь» это был 1245, в куче
с проверкой — 1401: одна куча сначала кладёт, потом снимает, другая —
наоборот, и равные легли в массиве по-разному. Документация
`PriorityQueue` так и говорит: из равных наименьших на вершине «один
из них». Три способа — два ответа.

Правило ничьей — часть вопроса, как в статье 3. При равной сумме
раньше заказ с меньшим номером — `thenComparingInt(Order::number)`, —
и все три способа ответили 1245.

А если ничью разбивать нельзя? По спортивному рангу статьи 14, как
места на соревнованиях, за одинаковую сумму ранг один: у обоих
заказов 4. Тогда честный ответ на «четыре самых дорогих» — все, кто
не дешевле четвёртого, 1230 ₽ и дороже. Их пять: шестой — уже 1220 ₽.

---

## Часть 4. Цена

Мера — сравнения, вместе с проверкой вершины и сортировкой десятки
в конце. Месяцы для 300…8000 номеров карт, k = 10; разойдутся ответы —
строка скажет:

```java
for (int n : List.of(300, 1000, 2000, 4000, 8000)) {
    List<Sales> many = salesBy(orders(42, n, 30), Order::guest);
    comparisons = 0;
    List<Sales> bySorting = topBySorting(many, GENEROUS_FIRST, k);
    long sortedWork = comparisons;
    comparisons = 0;
    List<Sales> heaped = topByHeap(many, GENEROUS_FIRST, k);
    long heapWork = comparisons;
    comparisons = 0;
    List<Sales> checked = topByHeapChecked(many, GENEROUS_FIRST, k);
    IO.println("гостей " + many.size() + ": сортировка " + sortedWork + ", куча " + heapWork
            + ", с проверкой " + comparisons
            + (bySorting.equals(heaped) && bySorting.equals(checked) ? "" : " (ответы разные)"));
}
```

```
гостей 294: сортировка 2039, куча 2255, с проверкой 544
гостей 982: сортировка 8478, куча 7731, с проверкой 1332
гостей 1950: сортировка 18817, куча 15488, с проверкой 2299
гостей 3916: сортировка 41774, куча 31194, с проверкой 4379
гостей 7821: сортировка 91067, куча 62438, с проверкой 8243
```

Ответы совпали на всех размерах. С каждым удвоением, от 1000 номеров
карт, сортировка дорожает в 2,2 раза — n·log₂ n, как в статье 3: на гостя
ей нужно 6,9 сравнения на 294 гостях и 11,6 на 7821 — растёт log₂ n.

Куча «добавь и выкинь» дорожает почти ровно вдвое: k не меняется,
и на каждого гостя по-прежнему уходит около восьми сравнений
(62 438 / 7821 ≈ 8,0). Голое n·log₂ k — 7821 · 3,3 ≈ 26 000, вышло
в 2,4 раза больше: это и есть множитель, подъём и спуск на каждого.
На 294 гостях куча и сортировка почти вровень: при k = 10 куча даже
дороже, 2255 против 2039, а при k = 9 и 11 — дешевле, 1998 и 2010.
На 982 гостях куча уже дешевле, 7731 против 8478. На малом n множитель
решает; с ростом n выигрывает log₂ k против log₂ n.

Куча с проверкой растёт медленнее всех: 8243 сравнения на 7821 гостях,
1,05 на гостя, — почти n. Сортировка дороже её в 11 раз. Проверка
экономит, пока новые редко лучше вершины: у нас гости идут по номерам
карт, а траты с номером не связаны. Придут гости по возрастанию трат —
каждый новый пройдёт проверку и войдёт в кучу, и проверка даже добавит
работы: 2004 сравнения, без неё на том же порядке — 1757 (пункт 5
«Сделай руками»).

И память: `sorted` держит всех n, куча — k + 1.

Что выбрать:

* n небольшое или нужен весь порядок — `sorted` и `limit`: одна строка;
* k намного меньше n, а n большое — куча с проверкой вершины;
* k — заметная доля n — снова сортировка: куча платит до log₂ k
  за каждого вошедшего и ещё сортирует k в конце. У нас куча
  с проверкой проигрывает с k ≈ 0,28·n: 81 из 294, 2219 из 7821.

🔑 Сортировка платит за порядок всех n — n·log₂ n. Куча платит
за место в k лучших — n·log₂ k, а с проверкой вершины — почти n, пока
новые редко лучше вершины.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему `sorted` и `limit(10)` на 294 гостях сделали 2039 сравнений —
   столько же, сколько сортировка всех?
2. Что такое куча? Где в массиве дети и родитель места i? Почему
   на вершине наименьший, а массив всё равно не отсортирован?
3. Добавь 150 в кучу `[320, 2090, 400, 5240, 5160, 5340, 2480]` руками:
   куда он встанет, куда поднимется, сколько будет сравнений?
4. Почему для десяти самых щедрых нужна куча с самым слабым на вершине?
   Что выйдет, если отдать куче компаратор «лучший первым»?
5. Почему «добавь и выкинь» при k = 10 на 294 гостях дороже сортировки?
   Что меняет проверка вершины и когда она не экономит?
6. Зачем методы с кучей в конце сортируют десятку?
7. Заказы 1245 и 1401 стоят по 1230 ₽. Почему без правила ничьей
   ответы разошлись? Что делать, если ничью разбивать нельзя?
8. Гостей вдвое больше. Во сколько раз подорожают сортировка, куча
   и куча с проверкой? Когда лучше сортировать?

---

## Реши в кузнице

Задачи на k лучших — в кузнице Stream Forge на платформе Hammerhall,
на странах мира и рейсах:

* [`WldMind0029`](https://hammerhall.io/forge/stream-forge/task/WldMind0029) · по подписке;
* [`WldMind0073`](https://hammerhall.io/forge/stream-forge/task/WldMind0073) · по подписке;
* [`AirMind0105`](https://hammerhall.io/forge/stream-forge/task/AirMind0105) · по подписке;
* [`AirMind0119`](https://hammerhall.io/forge/stream-forge/task/AirMind0119) · по подписке.

## Что дальше

[Статья 16](https://hammerhall.io/ledger/algorithms/16-spread-and-z-score) — разброс
и z-оценка: сколько от средней — это уже «далеко» и какой день месяца
считать необычным.

## Первоисточники

* [Class PriorityQueue — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/PriorityQueue.html) —
  на вершине наименьший, из равных — любой; итератор без порядка;
  `offer` и `poll` за O(log(n)).
* [Interface Stream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Stream.html) —
  `sorted` и `limit`.
* [Package java.util.stream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/package-summary.html) —
  сортировка ждёт все элементы.
* [Interface Comparator — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Comparator.html) —
  `reversed`, `reverseOrder`, `thenComparingInt`.
* Pat Morin. [Open Data Structures (Java)](https://opendatastructures.org/ods-java.pdf),
  10.1 «BinaryHeap» — куча в массиве: дети места i — 2i + 1 и 2i + 2.
* Sedgewick, Wayne. [Algorithms, 2.4 Priority Queues](https://algs4.cs.princeton.edu/24pq/) —
  TopM: m самых больших — куча с наименьшим на вершине.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу из статьи 12,
компаратор щедрости, счётчик сравнений, top-k сортировкой и двумя
кучами, четвёртый из самых дорогих заказов. Методы и `main` — без
класса вокруг: в Java 25 такой файл сам становится классом,
а `void main()` без `public static` и без параметров — точкой входа.
Сохрани файл как `Coffee.java` и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: в конце он строит месяцы
до 8000 номеров карт. Если вместо русских букв в выводе вопросы или
кракозябры, запусти с явной кодировкой — аргументы в кавычках, так их
поймёт и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 15 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.PriorityQueue;
import java.util.Random;
import java.util.TreeMap;
import java.util.function.Function;

import static java.util.stream.Collectors.*;

/** Позиция заказа: название, цена за штуку в рублях, сколько штук. */
record Item(String name, int price, int qty) {}

/** Заказ: номер, день месяца, номер карты гостя, позиции. */
record Order(int number, int day, int guest, List<Item> items) {

    /** Сумма заказа в рублях. */
    int total() {
        return items.stream().mapToInt(item -> item.price() * item.qty()).sum();
    }
}

/** Меню кофейни «Наковальня»: название и цена в рублях, по одной штуке. */
static final List<Item> MENU = List.of(
        new Item("латте", 250, 1), new Item("капучино", 220, 1), new Item("эспрессо", 150, 1),
        new Item("американо", 170, 1), new Item("раф", 290, 1), new Item("какао", 200, 1),
        new Item("матча", 280, 1), new Item("чай", 120, 1), new Item("круассан", 180, 1),
        new Item("чизкейк", 320, 1), new Item("сырник", 210, 1), new Item("эклер", 190, 1));

/**
 * Заказы {@code guests} гостей за {@code days} дней. Одно и то же зерно —
 * одни и те же заказы на любом компьютере. Генератор — не тема статьи:
 * читать его не обязательно.
 */
List<Order> orders(long seed, int guests, int days) {
    Random random = new Random(seed);
    List<List<Item>> liked = new ArrayList<>();          // у каждого гостя три любимые позиции
    List<Double> chance = new ArrayList<>();             // и своя вероятность зайти в день
    for (int guest = 0; guest < guests; guest++) {
        List<Item> three = new ArrayList<>();
        while (three.size() < 3) {
            Item item = MENU.get(random.nextInt(MENU.size()));
            if (!three.contains(item)) {
                three.add(item);
            }
        }
        liked.add(List.copyOf(three));
        chance.add(0.05 + random.nextInt(12) * 0.05);
    }
    List<Order> orders = new ArrayList<>();
    for (int day = 1; day <= days; day++) {
        for (int guest = 0; guest < guests; guest++) {
            if (random.nextDouble() >= chance.get(guest)) {
                continue;                                 // сегодня этот гость не пришёл
            }
            List<Item> items = new ArrayList<>();
            int positions = 1 + random.nextInt(3);
            for (int i = 0; i < positions; i++) {
                Item pick = random.nextInt(4) < 3
                        ? liked.get(guest).get(random.nextInt(3))       // обычно — любимое
                        : MENU.get(random.nextInt(MENU.size()));       // иногда — что-то ещё
                int qty = random.nextInt(10) == 0 ? 2 : 1;
                if (items.stream().noneMatch(item -> item.name().equals(pick.name()))) {
                    items.add(new Item(pick.name(), pick.price(), qty));
                }
            }
            orders.add(new Order(orders.size() + 1, day, guest + 1, List.copyOf(items)));
        }
    }
    return List.copyOf(orders);
}

/** Продажи группы заказов: ключ (день или номер карты гостя), выручка в рублях, число заказов. */
record Sales(int key, int revenue, int count) {}

/** Продажи по ключу — дню или номеру карты гостя, по возрастанию ключа. */
List<Sales> salesBy(List<Order> orders, Function<Order, Integer> by) {
    return orders.stream()
            .collect(groupingBy(by, TreeMap::new, toList()))
            .entrySet().stream()
            .map(entry -> new Sales(entry.getKey(),
                    entry.getValue().stream().mapToInt(Order::total).sum(),
                    entry.getValue().size()))
            .toList();
}

/** Кто щедрее: больше траты за месяц — раньше; при равных тратах — меньше номер карты. */
static final Comparator<Sales> GENEROUS_FIRST = Comparator.comparingInt(Sales::revenue).reversed()
        .thenComparingInt(Sales::key);

/** Гости коротко, как в статье 7: «97:11750» — номер карты и траты за месяц. */
List<String> labels(List<Sales> guests) {
    return guests.stream().map(guest -> guest.key() + ":" + guest.revenue()).toList();
}

long comparisons = 0;   // сколько раз сравнили два элемента — только для наблюдения

/** Тот же порядок, но каждый вызов compare — одно сравнение в счётчике. */
<T> Comparator<T> counted(Comparator<T> comparator) {
    return (a, b) -> {
        comparisons++;
        return comparator.compare(a, b);
    };
}

/** k лучших сортировкой: отсортировать всех и взять первые k. В better лучший идёт раньше. */
<T> List<T> topBySorting(List<T> items, Comparator<T> better, int k) {
    return items.stream().sorted(counted(better)).limit(k).toList();
}

/** k лучших кучей «добавь и выкинь»: каждый — в кучу; стало k + 1 — снять вершину. k — от 1. */
<T> List<T> topByHeap(List<T> items, Comparator<T> better, int k) {
    Comparator<T> counting = counted(better);
    PriorityQueue<T> heap = new PriorityQueue<>(counting.reversed());   // на вершине — слабейший
    for (T item : items) {
        heap.offer(item);
        if (heap.size() > k) {
            heap.poll();                                               // выкинуть слабейшего
        }
    }
    return heap.stream().sorted(counting).toList();                    // куча порядка не обещает
}

/** То же, но сначала сравнить с вершиной: не лучше слабейшего из k — мимо кучи. k — от 1. */
<T> List<T> topByHeapChecked(List<T> items, Comparator<T> better, int k) {
    Comparator<T> counting = counted(better);
    PriorityQueue<T> heap = new PriorityQueue<>(counting.reversed());
    for (T item : items) {
        if (heap.size() < k) {
            heap.offer(item);                                          // k ещё не набрано
        } else if (counting.compare(item, heap.peek()) < 0) {          // лучше слабейшего
            heap.poll();
            heap.offer(item);
        }
    }
    return heap.stream().sorted(counting).toList();
}

/** Номер четвёртого из четырёх самых дорогих заказов — у сортировки и у обеих куч. */
String fourth(List<Order> orders, Comparator<Order> pricier) {
    return "сортировка — " + topBySorting(orders, pricier, 4).get(3).number()
            + ", куча — " + topByHeap(orders, pricier, 4).get(3).number()
            + ", с проверкой — " + topByHeapChecked(orders, pricier, 4).get(3).number();
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    List<Sales> guests = salesBy(orders, Order::guest);
    int k = 10;                                        // сколько самых щедрых нужно

    // 1. Сортировка и limit: k самых щедрых — по цене сортировки всех
    comparisons = 0;
    List<Sales> top = topBySorting(guests, GENEROUS_FIRST, k);
    long sortWork = comparisons;
    comparisons = 0;
    topBySorting(guests, GENEROUS_FIRST, guests.size());
    IO.println(k + " самых щедрых из " + guests.size() + ": " + labels(top));
    IO.println("сортировка: сравнений " + sortWork + "; все " + guests.size() + " по порядку — "
            + comparisons);

    // 2. Куча на семи числах: траты гостей с картами 1–7
    PriorityQueue<Integer> small = new PriorityQueue<>();
    for (Sales guest : guests.subList(0, 7)) {
        small.offer(guest.revenue());
    }
    IO.println("куча: " + small + ", на вершине " + small.peek());
    small.poll();
    IO.println("сняли вершину: " + small + ", на вершине " + small.peek());

    // 3. k самых щедрых кучей: «добавь и выкинь» и с проверкой вершины
    comparisons = 0;
    List<Sales> byHeap = topByHeap(guests, GENEROUS_FIRST, k);
    IO.println("куча: " + (byHeap.equals(top) ? "те же " + k : labels(byHeap))
            + ", сравнений " + comparisons);
    comparisons = 0;
    List<Sales> byChecked = topByHeapChecked(guests, GENEROUS_FIRST, k);
    IO.println("с проверкой вершины: " + (byChecked.equals(top) ? "те же " + k : labels(byChecked))
            + ", сравнений " + comparisons);

    // 4. Ничья на границе: самые дорогие заказы месяца
    Comparator<Order> pricier = Comparator.comparingInt(Order::total).reversed();
    Comparator<Order> pricierThenEarlier = pricier.thenComparingInt(Order::number);
    List<Order> six = topBySorting(orders, pricierThenEarlier, 6);
    IO.println("шесть самых дорогих: "
            + six.stream().map(order -> order.number() + ":" + order.total()).toList());
    IO.println("четвёртый без правила ничьей: " + fourth(orders, pricier));
    IO.println("с правилом ничьей: " + fourth(orders, pricierThenEarlier));

    // 5. Цена на росте: сортировка против кучи
    for (int n : List.of(300, 1000, 2000, 4000, 8000)) {
        List<Sales> many = salesBy(orders(42, n, 30), Order::guest);
        comparisons = 0;
        List<Sales> bySorting = topBySorting(many, GENEROUS_FIRST, k);
        long sortedWork = comparisons;
        comparisons = 0;
        List<Sales> heaped = topByHeap(many, GENEROUS_FIRST, k);
        long heapWork = comparisons;
        comparisons = 0;
        List<Sales> checked = topByHeapChecked(many, GENEROUS_FIRST, k);
        IO.println("гостей " + many.size() + ": сортировка " + sortedWork + ", куча " + heapWork
                + ", с проверкой " + comparisons
                + (bySorting.equals(heaped) && bySorting.equals(checked) ? "" : " (ответы разные)"));
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки
   `сортировка: сравнений 2039; все 294 по порядку — 2039`,
   `с проверкой вершины: те же 10, сравнений 544` и последнюю строку
   цены, `гостей 7821: сортировка 91067, куча 62438, с проверкой 8243`.
   Остальное тоже совпадёт до символа.
2. В методе `topByHeap` замени `new PriorityQueue<>(counting.reversed())`
   на `new PriorityQueue<>(counting)`. Строка кучи в блоке `// 3.` станет
   `куча: [113:430, 7:400, 42:400, 226:370, 271:360, 3:320, 173:300, 125:290, 225:280, 131:200], сравнений 2266` —
   десять наименее щедрых: на вершине стоял лучший, и `poll` выкидывал
   лучших. В строках четвёртого заказа у кучи появятся `123` и `2840` —
   заказы на 120 ₽, самые дешёвые, а в строках цены — `(ответы разные)`.
   Верни `counting.reversed()`.
3. В блоке `// 2.` замени `new PriorityQueue<>()`
   на `new PriorityQueue<>(Comparator.reverseOrder())`. Выйдет
   `куча: [5340, 5160, 5240, 2480, 2090, 320, 400], на вершине 5340`,
   а после снятия — `сняли вершину: [5240, 5160, 400, 2480, 2090, 320], на вершине 5240`:
   теперь родитель не меньше детей и на вершине наибольший — такая куча
   нужна для k самых маленьких. Верни как было.
4. В начале `main` поставь `int k = 3;`. Первая строка станет
   `3 самых щедрых из 294: [97:11750, 264:10760, 265:10330]`, а сортировка
   сделает те же `2039` сравнений. Куча — `куча: те же 3, сравнений 1157`,
   уже дешевле сортировки, а последняя строка цены —
   `гостей 7821: сортировка 91067, куча 31268, с проверкой 7860`.
   log₂ 3 ≈ 1,6 против log₂ 10 ≈ 3,3: куча «добавь и выкинь» подешевела
   почти вдвое, сортировке всё равно, сколько брать. Верни `10`.
5. Гости по возрастанию трат. В блоке `// 3.` перед строкой
   с `topByHeap` добавь
   `List<Sales> ascending = guests.stream().sorted(GENEROUS_FIRST.reversed()).toList();`
   и передай `ascending` вместо `guests` в обе кучи. Выйдет
   `куча: те же 10, сравнений 1757` и
   `с проверкой вершины: те же 10, сравнений 2004`: каждый следующий гость
   лучше всех прежних по `GENEROUS_FIRST`, проходит проверку, и куча
   снимает и кладёт на каждом шаге — проверка только добавила сравнений.
   Она экономит, когда новые редко лучше вершины. Верни как было.
6. В методе `topByHeap` замени последнюю строку на
   `return List.copyOf(heap);`. Строка кучи станет
   `куча: [262:8920, 147:9070, 134:9440, 82:9170, 266:9210, 234:9500, 182:9700, 264:10760, 265:10330, 97:11750], сравнений 2230`:
   те же десять, но в порядке массива кучи — на вершине слабейший, гость
   262, а 9440 стоит раньше 9170. Сравнений на 25 меньше — столько стоила
   сортировка десятки. В строках четвёртого заказа у кучи окажется `1562` —
   самый дорогой, четвёртый не по цене, а по месту в массиве; в строках
   цены — `(ответы разные)`. Верни как было.
7. В блоке `// 5.` добавь в список `16000` — появится строка
   `гостей 15660: сортировка 194423, куча 125122, с проверкой 16186`.
   Сортировка подорожала в 2,1 раза, куча — почти ровно вдвое, куча
   с проверкой — в 1,96 раза; сортировка дороже её уже в 12 раз.
   Верни как было.
