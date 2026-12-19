# Первое появление и накопительное объединение

> «Порядок и соседи» · статья 10 · читать минут 25
>
> **Для кого.** Ты прочитал статьи 7–9 цикла, а из
> [статьи 1](https://hammerhall.io/ledger/algorithms/1-set-algebra) помнишь разность множеств
> и копию перед `removeAll`. Из «Стримов по шагам» — `toMap` с функцией
> слияния, `distinct`, `mapping` внутри группы и правило
> [статьи 10 «Стримов»](https://hammerhall.io/ledger/streams/10-own-collector): где нужно
> состояние, честнее цикл.
>
> **Что будет.** Как найти день первого визита гостя и почему `Math::min`
> надёжнее, чем «кто первым встретился»; какие коллекции помнят порядок
> первой встречи; как копить увиденное день за днём и считать новое
> разностью; почему множество снаружи стрима ломается в `parallel`; как
> `Stream.iterate` строит значение из предыдущего; почему «каждый день
> собрать прошлое заново» на длинном ряду растёт как квадрат.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем помнить увиденное

Хозяйка «Наковальни» хочет знать, как кофейня набирала гостей: сколько
новых пришло в каждый день месяца и к какому дню она увидела 90 % своих
гостей. Данные — тот же месяц: `orders(42, 300, 30)`, 2843 заказа
от 294 гостей.

«Новый» — не свойство заказа. Гость пришёл сегодня; новый ли он,
по самому заказу не понять — надо знать, был ли он раньше. Ответ зависит
от прошлого, а значит, от порядка. Это окно из статьи 9, у которого
левый край прибит к первому дню: вычитать нечего, можно только копить.

Способов два. Можно запомнить день первого визита каждого гостя и
посчитать, сколько первых визитов пришлось на каждый день, — это часть 1.
Можно идти по дням и копить увиденное — часть 2. Цена обоих — часть 3.

---

## Часть 1. Первое появление

### Первый день: toMap и Math::min

**Первое появление** — самое раннее место, где элемент встретился
в ряду. У гостя это день первого визита:

```java
/** День первого визита каждого гостя: номер карты → самый ранний день, при повторе остаётся меньший. */
Map<Integer, Integer> firstDay(List<Order> orders) {
    return orders.stream().collect(toMap(Order::guest, Order::day, Math::min));
}
```

Ключ — номер карты, значение — день заказа. Гость приходит много раз,
ключ повторяется, и без третьего аргумента `toMap` бросил бы исключение.
Третий аргумент — функция слияния из
[статьи 5 «Стримов»](https://hammerhall.io/ledger/streams/5-grouping): из двух дней одного
гостя она оставляет меньший. `Math::min` — то же, что
`(a, b) -> Math.min(a, b)`, как `Integer::sum` там же.

```java
Map<Integer, Integer> first = firstDay(orders);
Map<Integer, Long> newByDay = first.values().stream()
        .collect(groupingBy(day -> day, TreeMap::new, counting()));
IO.println("гостей: " + first.size() + ", новых по дням: " + newByDay);
```

```
гостей: 294, новых по дням: {1=95, 2=57, 3=34, 4=21, 5=14, 6=7, 7=14, 8=6, 9=2, 10=4, 11=3, 12=5, 13=4, 14=3, 15=2, 16=5, 17=4, 18=3, 19=2, 22=2, 24=2, 26=2, 27=1, 28=2}
```

В первый день — 95 новых, во второй — 57, в третий — 34: кто ходит
часто, тот и пришёл в первые дни. Последние двое — на 28-й. Дней 20, 21,
23, 25, 29 и 30 в карте нет: новых в них не было.

### Первый встреченный: putIfAbsent

То же можно циклом: идти по заказам и класть день, только если гостя
в карте ещё нет. `putIfAbsent` так и переводится — «положи, если нет»:

```java
/** День первой встречи: putIfAbsent кладёт день, только если гостя в карте ещё нет. */
Map<Integer, Integer> firstMet(List<Order> orders) {
    Map<Integer, Integer> met = new HashMap<>();
    for (Order order : orders) {
        met.putIfAbsent(order.guest(), order.day());   // гость уже есть — его день не трогаем
    }
    return met;
}
```

Заказы идут по дням, и первый встреченный день — самый ранний. Но так
бывает не всегда. Отсортируем заказы по сумме чека, как в отчёте кассы,
и сверим оба метода с `first`. Сверяет `verdict`: «верно» или у скольких
гостей день другой (код — в «Примере целиком»):

```java
List<Order> bySum = orders.stream().sorted(Comparator.comparingInt(Order::total)).toList();
IO.println("по дням: toMap " + verdict(firstDay(orders), first)
        + ", putIfAbsent " + verdict(firstMet(orders), first));
IO.println("по сумме: toMap " + verdict(firstDay(bySum), first)
        + ", putIfAbsent " + verdict(firstMet(bySum), first));
```

```
по дням: toMap верно, putIfAbsent верно
по сумме: toMap верно, putIfAbsent ошибся у 221 из 294
```

⚠️ `putIfAbsent` помнит первого встреченного, `Math::min` — самый ранний
день. Пока заказы идут по дням, это одно и то же. Отсортируй по сумме —
и у 221 гостя из 294 первым встретится не первый визит, а день самого
дешёвого чека. Функция слияния `(a, b) -> a` — «только первый заказ»
из статьи 5 «Стримов» — ведёт себя так же.

Виноват не цикл, а слово «первый». Цикл
с `met.merge(order.guest(), order.day(), Math::min)` — `merge`
из статьи 9 — порядка не боится: минимум из тех же дней один, в каком
порядке их ни сравнивай.

### Порядок первой встречи

Иногда нужен не день, а порядок: в какой последовательности копилось
меню гостя 17. `distinct` из [статьи 4 «Стримов»](https://hammerhall.io/ledger/streams/4-flatmap)
оставляет из повторов первый и хранит порядок первого появления. То же
умеет коллекция **`LinkedHashSet`** — множество, которое помнит порядок
вставки:

```java
List<String> taken = orders.stream()
        .filter(order -> order.guest() == 17)
        .flatMap(order -> order.items().stream())
        .map(Item::name)
        .toList();
IO.println("в заказах " + taken.size() + ": " + taken);
IO.println("distinct: " + taken.stream().distinct().toList());
IO.println("LinkedHashSet: " + new LinkedHashSet<>(taken) + ", TreeSet: " + new TreeSet<>(taken));
```

```
в заказах 14: [эспрессо, капучино, капучино, капучино, эспрессо, эклер, эспрессо, капучино, какао, эспрессо, какао, капучино, капучино, капучино]
distinct: [эспрессо, капучино, эклер, какао]
LinkedHashSet: [эспрессо, капучино, эклер, какао], TreeSet: [какао, капучино, эклер, эспрессо]
```

Из 14 позиций — четыре названия, и меню копилось так: эспрессо,
капучино, эклер, какао. Капучино гость брал снова и снова, но оно
осталось вторым: документация `LinkedHashSet` обещает, что повторная
вставка порядок не меняет. `TreeSet` из статьи 1 держит алфавит, а
`HashSet` порядка не обещает вовсе.

---

## Часть 2. Накопительное объединение

### Увиденное растёт

`toMap` ответил за месяц целиком. А хозяйка спрашивает каждый вечер:
сколько сегодня новых? Для этого весь месяц не нужен — нужно помнить,
кого уже видели. Множество увиденных — копилка: гости в неё только
добавляются, а знакомый второй раз не ложится.

**Накопительное объединение** — увиденное к вечеру дня d: объединение
гостей дней с 1-го по d-й. Каждый вечер оно растёт на гостей дня:
увиденное ∪ сегодня. Новые за день — разность из статьи 1:
сегодня \ увиденное. Брать её — до объединения: после него сегодняшние
гости уже среди увиденных.

Гости по дням — метод `guestsByDay`. Имя то же, что в статье 9, а метод
другой: там список списков по месту-дню, здесь `TreeMap` «день →
множество номеров карт», `mapping` из
[статьи 6 «Стримов»](https://hammerhall.io/ledger/streams/6-downstream-collectors):

```java
/** Гости каждого дня: день → номера карт, дни по возрастанию. */
TreeMap<Integer, Set<Integer>> guestsByDay(List<Order> orders) {
    return orders.stream().collect(groupingBy(Order::day, TreeMap::new, mapping(Order::guest, toSet())));
}
```

Увиденное живёт от дня к дню — это состояние, и по правилу статьи 10
«Стримов» его ведёт цикл. Счётчик `inserts` пригодится в части 3:

```java
long inserts = 0;   // сколько раз положили гостя в множество увиденных — только для наблюдения

/** Сколько новых гостей в каждый день: сегодняшние без увиденных. Увиденное растёт день за днём. */
List<Integer> newcomers(TreeMap<Integer, Set<Integer>> byDay) {
    Set<Integer> seen = new HashSet<>();                 // все, кого кофейня видела по вчерашний день
    List<Integer> fresh = new ArrayList<>();
    for (Set<Integer> today : byDay.values()) {
        Set<Integer> news = new HashSet<>(today);        // копия: removeAll меняет само множество
        news.removeAll(seen);                            // разность: сегодня без увиденного
        fresh.add(news.size());
        seen.addAll(today);                              // объединение: увиденное растёт
        inserts += today.size();
    }
    return fresh;
}
```

```java
TreeMap<Integer, Set<Integer>> byDay = guestsByDay(orders);
List<Integer> fresh = newcomers(byDay);
IO.println("новых: " + fresh + ", вставок " + inserts);
```

```
новых: [95, 57, 34, 21, 14, 7, 14, 6, 2, 4, 3, 5, 4, 3, 2, 5, 4, 3, 2, 0, 0, 2, 0, 2, 0, 2, 1, 2, 0, 0], вставок 2843
```

Числа те же, что у `toMap`, теперь и с нулями. Вставка — по одной
на гостя дня, значит, вставок не больше, чем заказов; у нас их столько
же, 2843: гость заходит не чаще раза в день.

### ⚠️ Множество снаружи стрима

Хочется без цикла. `add` у множества отвечает `false`, если элемент уже
был (статья 4 «Стримов»), — значит, фильтр по `add` пропустит гостя один
раз, в его первом заказе:

```java
Set<Integer> known = new HashSet<>();
List<Order> firstVisits = orders.stream()
        .filter(order -> known.add(order.guest()))      // add отвечает false, если гость уже был
        .toList();
IO.println("первых визитов " + firstVisits.size() + ", дни как у toMap: "
        + firstVisits.stream().allMatch(order -> first.get(order.guest()).equals(order.day())));
```

```
первых визитов 294, дни как у toMap: true
```

Компилируется: переменная `known` не меняется — меняется множество,
на которое она указывает, как `seen.add` в статье 10 «Стримов».
В последовательном стриме сегодня и работает, но не обещано даже там.
Множество снаружи конвейера — **внешнее состояние**: ответ лямбды
зависит от того, что было с прошлыми элементами. А договор `filter`
требует предикат без состояния, и документация пакета `java.util.stream`
предупреждает: с лямбдой «с состоянием» (stateful) ответ может выйти
недетерминированным или неверным. Не путай со stateful-операциями из той
же документации — так зовут `distinct` и `sorted`: их состояние ведёт
сам стрим.

⚠️ Замени `orders.stream()` на `orders.parallelStream()` — параллельный
стрим из статьи 10 «Стримов»: заказы делятся на куски, и куски идут
одновременно в разных потоках выполнения, на разных ядрах. Заказ 20-го
дня может добраться до `known.add` раньше заказа 3-го — и первым визитом
станет поздний. А `HashSet` не синхронизирован — не рассчитан на то, что
его меняют из нескольких потоков сразу. Пример документации — тот же
`seen.add` в параллельном стриме, и с синхронизированным множеством ответ
всё равно может меняться от запуска к запуску; то же — про `forEach`
с общим множеством. У нас проверка «дни как у toMap» ни в одном запуске
не дала `true`, а первых визитов бывало больше 294 — гостя посчитали
дважды. У тебя может выйти иначе — в этом и беда.

Без внешнего состояния и со слиянием, которому порядок безразличен,
ответ параллельного стрима не меняется:

```java
IO.println("toMap в параллельном стриме: "
        + orders.parallelStream().collect(toMap(Order::guest, Order::day, Math::min)).equals(first));
```

```
toMap в параллельном стриме: true
```

Каждый кусок копит свою карту, потом карты сливаются той же
`Math::min`. `distinct` тоже надёжен: документация обещает первую
встречу и в параллельном стриме, если у стрима есть порядок.

🔑 `distinct` — когда нужен порядок самих значений, `toMap` с `Math::min` —
когда нужен день. Множество, которое меняет лямбда, работает лишь
в последовательном стриме и без обещаний; копилку веди циклом.

### Значение из предыдущего: Stream.iterate

У стримов есть и честный способ строить «следующее из предыдущего» —
`Stream.iterate(seed, hasNext, next)`. Первый элемент — `seed`, каждый
следующий — `next` от предыдущего, пока `hasNext` отвечает `true`.
Документация сравнивает его с циклом
`for (T x = seed; hasNext.test(x); x = next.apply(x))`. Состояние здесь —
сам элемент, а не множество снаружи.

Элемент — увиденное к концу дня:

```java
/** Увиденное к концу дня: номер дня и все гости, которых кофейня видела по этот день. */
record Seen(int day, Set<Integer> guests) {}

/** Следующий день из предыдущего: новое множество — прошлое увиденное и гости дня. */
Seen nextDay(Seen previous, Map<Integer, Set<Integer>> byDay) {
    Set<Integer> today = byDay.getOrDefault(previous.day() + 1, Set.of());
    Set<Integer> guests = new HashSet<>(previous.guests());      // копия: прошлое значение не трогаем
    guests.addAll(today);
    inserts += previous.guests().size() + today.size();
    return new Seen(previous.day() + 1, guests);
}

/** Увиденное день за днём: каждый день — из предыдущего. Начало — день 0, до открытия. */
Stream<Seen> seenByDay(TreeMap<Integer, Set<Integer>> byDay) {
    return Stream.iterate(new Seen(0, Set.of()),
            state -> state.day() <= byDay.lastKey(),             // hasNext: пока не прошли последний день
            state -> nextDay(state, byDay));                     // next: следующий день из предыдущего
}
```

`nextDay` прошлое множество не трогает: копирует его и добавляет гостей
дня. Иначе все элементы стрима делили бы одно множество — то же внешнее
состояние.

⚠️ Когда стрим идёт до конца, `next` вызывается и для дня 30: строит
день 31, и только потом `hasNext` его отбрасывает — как в цикле `for`,
где шаг идёт перед проверкой. Дня 31 в карте нет, поэтому `getOrDefault`
из [статьи 9 «Стримов»](https://hammerhall.io/ledger/streams/9-two-collections), а не `get`.

### Кривая охвата и 90 %

**Кривая охвата** — сколько гостей кофейня видела к концу каждого дня;
место d — день d, как в статье 9:

```java
IO.println("кривая охвата: " + seenByDay(byDay).map(state -> state.guests().size()).toList());
int total = first.size();
int percent = 90;
Seen reached = seenByDay(byDay)
        .filter(state -> state.guests().size() * 100 >= total * percent)   // доля без дробей
        .findFirst()
        .orElseThrow();
IO.println(percent + " % из " + total + ": день " + reached.day()
        + ", гостей " + reached.guests().size());
```

```
кривая охвата: [0, 95, 152, 186, 207, 221, 228, 242, 248, 250, 254, 257, 262, 266, 269, 271, 276, 280, 283, 285, 285, 285, 287, 287, 289, 289, 291, 292, 294, 294, 294]
90 % из 294: день 13, гостей 266
```

Кривая сначала круто идёт вверх, а потом растёт по чуть-чуть. Это
накопленная сумма новых: 95, 95 + 57 = 152, 152 + 34 = 186 — как
префиксные суммы [статьи 9](https://hammerhall.io/ledger/algorithms/9-sliding-window).

90 % от 294 — это 264,6, то есть нужно 265 гостей: на 12-й день их 262,
на 13-й — 266. Сравнение `size * 100 >= total * percent` обходится без
дробей. `findFirst` остановил `iterate` на 13-м дне: стрим ленивый,
дальше дни не строились.

---

## Часть 3. Цена

### Собрать прошлое заново

Наивный способ — каждый день собирать всех прошлых гостей с нуля
и вычитать их из сегодняшних:

```java
/** То же наивно: каждый день собрать всех прошлых гостей заново. */
List<Integer> newcomersFromScratch(TreeMap<Integer, Set<Integer>> byDay) {
    List<Integer> fresh = new ArrayList<>();
    for (int day : byDay.keySet()) {
        Set<Integer> past = new HashSet<>();
        for (Set<Integer> earlier : byDay.headMap(day).values()) {   // все дни раньше сегодняшнего
            past.addAll(earlier);
            inserts += earlier.size();
        }
        Set<Integer> news = new HashSet<>(byDay.get(day));
        news.removeAll(past);
        fresh.add(news.size());
    }
    return fresh;
}
```

`headMap(day)` у `TreeMap` — часть карты с ключами меньше `day`. Мера —
вставки в увиденное. Разность у копилки и наивного способа одна и та же,
отличаются они тем, сколько раз кладут гостя в множество; `iterate`
разности не берёт, а строит увиденное — у него меряем те же вставки.

### На росте

Ряд растёт днями: месяц, два, четыре, восемь — `orders(42, 300, days)`,
номеров карт всё те же 300. Если ответы копилки и наивного способа
разойдутся, строка скажет:

```java
for (int days : List.of(30, 60, 120, 240)) {
    List<Order> many = orders(42, 300, days);
    TreeMap<Integer, Set<Integer>> manyByDay = guestsByDay(many);
    inserts = 0;
    List<Integer> byLoop = newcomers(manyByDay);
    long loopWork = inserts;
    inserts = 0;
    int reach = seenByDay(manyByDay).toList().getLast().guests().size();
    long iterateWork = inserts;
    inserts = 0;
    List<Integer> byScratch = newcomersFromScratch(manyByDay);
    IO.println("дней " + manyByDay.size() + ", заказов " + many.size() + ", гостей " + reach
            + (byScratch.equals(byLoop) ? "" : " (ответы разошлись)")
            + ": копилка " + loopWork + ", iterate " + iterateWork + ", заново " + inserts);
}
```

```
дней 30, заказов 2843, гостей 294: копилка 2843, iterate 10562, заново 41460
дней 60, заказов 5611, гостей 299: копилка 5611, iterate 22244, заново 166814
дней 120, заказов 11194, гостей 300: копилка 11194, iterate 45826, заново 669378
дней 240, заказов 22313, гостей 300: копилка 22313, iterate 92945, заново 2678060
```

Ответы совпали на всех длинах. Дней вдвое больше — заказов почти вдвое
больше, и копилка растёт как заказы: вставок не больше n, у нас ровно n.

Наивный способ растёт вчетверо. При n заказах за D дней в день d он
перекладывает около (d−1)·n/D гостей, а 0 + 1 + … + (D−1) = D·(D−1)/2,
так что всего около n/D · D·(D−1)/2 = n·(D−1)/2: на месяце
2843 · 29 / 2 ≈ 41 224 против 41 460 в прогоне. Это заказы × дни, как
«карт × заказов» в [статье 8](https://hammerhall.io/ledger/algorithms/8-runs-and-gaps). Ряд
растёт днями при том же потоке гостей — растут оба множителя: ряд вдвое
длиннее — работы вчетверо больше. На 240 днях —
2 678 060 против 22 313, в 120 раз. А на тех же 30 днях с вдвое большим
числом гостей растёт только n — и работа лишь вдвое.

`iterate` посередине: на длинном ряду он вчетверо дороже копилки —
каждый день копирует всех увиденных, а к концу их 300, в три с лишним
раза больше, чем гостей за день. Растёт он чуть быстрее, чем вдвое,
только потому, что карт 300 и увиденное упирается в 300; если бы новые
гости всё прибывали, копия росла бы с рядом и `iterate` дорожал бы как
наивный способ. Это цена того, что прошлое значение не меняем: каждый
шаг платит копией.

🔑 Копи увиденное, а не собирай заново: каждый день добавляет только
своих гостей. Копилка в цикле — не больше n вставок; «каждый день всё
прошлое» — около n·(D−1)/2, порядка n², когда ряд растёт днями;
`iterate` — n плюс размер увиденного на каждый день.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Зачем `toMap(Order::guest, Order::day, Math::min)` третий аргумент
   и что он делает с двумя днями одного гостя?
2. Чем `putIfAbsent` отличается от `Math::min`? Почему на заказах,
   отсортированных по сумме чека, он ошибся у 221 гостя?
3. Что помнит порядок первой встречи — `distinct`, `LinkedHashSet`,
   `TreeSet`, `HashSet`? Почему капучино у гостя 17 осталось вторым?
4. Что такое накопительное объединение? Почему разность «сегодня без
   увиденного» берут до того, как увиденное выросло?
5. Почему `filter(order -> known.add(order.guest()))` не обещан даже
   в последовательном стриме и что ломается в параллельном? Почему
   `toMap` с `Math::min` параллельного стрима не боится?
6. Как устроен `Stream.iterate(seed, hasNext, next)`? Зачем `nextDay`
   копирует множество и зачем ему `getOrDefault`?
7. Как найти день, к которому кофейня увидела 90 % гостей, без дробей?
   От какого числа эти 90 %?
8. Сколько вставок делают копилка, `iterate` и «собрать прошлое
   заново»? Как растёт каждое число, когда вдвое больше дней, и как —
   когда вдвое больше гостей?

---

## Реши в кузнице

Задачи на первое появление и накопление — в кузнице Stream Forge
на платформе Hammerhall, на странах мира и фильмах:

* [«Записки демографа»](https://hammerhall.io/forge/stream-forge/task/WldMind0018);
* [`MovMind0025`](https://hammerhall.io/forge/stream-forge/task/MovMind0025) · по подписке;
* [`MovMind0041`](https://hammerhall.io/forge/stream-forge/task/MovMind0041) · по подписке;
* [`MovMind0045`](https://hammerhall.io/forge/stream-forge/task/MovMind0045) · по подписке.

## Что дальше

Это последняя статья цикла Б «Порядок и соседи»: сосед и два указателя,
слияние, серии, окна, копилка — порядок везде избавлял от работы заново.
Следующий цикл — «Опора и отклонение»: среднее, медиана, ранги —
величины, относительно которых судят о каждом.

## Первоисточники

* [Class Collectors — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html) —
  `toMap` с функцией слияния; без неё — `IllegalStateException`
  на повторе ключа.
* [Interface Map — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Map.html) —
  `putIfAbsent` и `getOrDefault`.
* [Class LinkedHashSet — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/LinkedHashSet.html) —
  порядок вставки; повторная вставка его не меняет.
* [Interface Stream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Stream.html) —
  `iterate` и его цикл `for`; предикат `filter` — без состояния;
  `distinct` хранит первую встречу; `forEach` недетерминирован.
* [Package java.util.stream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/package-summary.html) —
  разделы «Stateless behaviors» (пример с `seen.add`) и «Side-effects».
* [Class HashSet — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/HashSet.html) —
  «not synchronized»: из нескольких потоков — только с внешней
  синхронизацией.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: день первого визита и первой встречи, сверка
`verdict`, гости по дням, копилка увиденного, запись `Seen` и `iterate`,
наивный способ и счётчик вставок. Методы и `main` — без класса вокруг:
в Java 25 такой файл сам становится классом, а `void main()` без
`public static` и без параметров — точкой входа. Сохрани файл как
`Coffee.java` и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Если вместо русских букв в выводе вопросы или кракозябры,
запусти с явной кодировкой — аргументы в кавычках, так их поймёт
и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 10 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.stream.Stream;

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

/** День первого визита каждого гостя: номер карты → самый ранний день, при повторе остаётся меньший. */
Map<Integer, Integer> firstDay(List<Order> orders) {
    return orders.stream().collect(toMap(Order::guest, Order::day, Math::min));
}

/** День первой встречи: putIfAbsent кладёт день, только если гостя в карте ещё нет. */
Map<Integer, Integer> firstMet(List<Order> orders) {
    Map<Integer, Integer> met = new HashMap<>();
    for (Order order : orders) {
        met.putIfAbsent(order.guest(), order.day());   // гость уже есть — его день не трогаем
    }
    return met;
}

/** Сверка с эталоном: «верно» или у скольких гостей день другой. */
String verdict(Map<Integer, Integer> days, Map<Integer, Integer> truth) {
    long wrong = truth.keySet().stream().filter(guest -> !days.get(guest).equals(truth.get(guest))).count();
    return wrong == 0 ? "верно" : "ошибся у " + wrong + " из " + truth.size();
}

/** Гости каждого дня: день → номера карт, дни по возрастанию. */
TreeMap<Integer, Set<Integer>> guestsByDay(List<Order> orders) {
    return orders.stream().collect(groupingBy(Order::day, TreeMap::new, mapping(Order::guest, toSet())));
}

long inserts = 0;   // сколько раз положили гостя в множество увиденных — только для наблюдения

/** Сколько новых гостей в каждый день: сегодняшние без увиденных. Увиденное растёт день за днём. */
List<Integer> newcomers(TreeMap<Integer, Set<Integer>> byDay) {
    Set<Integer> seen = new HashSet<>();                 // все, кого кофейня видела по вчерашний день
    List<Integer> fresh = new ArrayList<>();
    for (Set<Integer> today : byDay.values()) {
        Set<Integer> news = new HashSet<>(today);        // копия: removeAll меняет само множество
        news.removeAll(seen);                            // разность: сегодня без увиденного
        fresh.add(news.size());
        seen.addAll(today);                              // объединение: увиденное растёт
        inserts += today.size();
    }
    return fresh;
}

/** Увиденное к концу дня: номер дня и все гости, которых кофейня видела по этот день. */
record Seen(int day, Set<Integer> guests) {}

/** Следующий день из предыдущего: новое множество — прошлое увиденное и гости дня. */
Seen nextDay(Seen previous, Map<Integer, Set<Integer>> byDay) {
    Set<Integer> today = byDay.getOrDefault(previous.day() + 1, Set.of());
    Set<Integer> guests = new HashSet<>(previous.guests());      // копия: прошлое значение не трогаем
    guests.addAll(today);
    inserts += previous.guests().size() + today.size();
    return new Seen(previous.day() + 1, guests);
}

/** Увиденное день за днём: каждый день — из предыдущего. Начало — день 0, до открытия. */
Stream<Seen> seenByDay(TreeMap<Integer, Set<Integer>> byDay) {
    return Stream.iterate(new Seen(0, Set.of()),
            state -> state.day() <= byDay.lastKey(),             // hasNext: пока не прошли последний день
            state -> nextDay(state, byDay));                     // next: следующий день из предыдущего
}

/** То же наивно: каждый день собрать всех прошлых гостей заново. */
List<Integer> newcomersFromScratch(TreeMap<Integer, Set<Integer>> byDay) {
    List<Integer> fresh = new ArrayList<>();
    for (int day : byDay.keySet()) {
        Set<Integer> past = new HashSet<>();
        for (Set<Integer> earlier : byDay.headMap(day).values()) {   // все дни раньше сегодняшнего
            past.addAll(earlier);
            inserts += earlier.size();
        }
        Set<Integer> news = new HashSet<>(byDay.get(day));
        news.removeAll(past);
        fresh.add(news.size());
    }
    return fresh;
}

void main() {
    List<Order> orders = orders(42, 300, 30);

    // 1. День первого визита: toMap со слиянием Math::min
    Map<Integer, Integer> first = firstDay(orders);
    Map<Integer, Long> newByDay = first.values().stream()
            .collect(groupingBy(day -> day, TreeMap::new, counting()));
    IO.println("гостей: " + first.size() + ", новых по дням: " + newByDay);

    // 2. putIfAbsent помнит первого встреченного: заказы по дням и по сумме чека
    List<Order> bySum = orders.stream().sorted(Comparator.comparingInt(Order::total)).toList();
    IO.println("по дням: toMap " + verdict(firstDay(orders), first)
            + ", putIfAbsent " + verdict(firstMet(orders), first));
    IO.println("по сумме: toMap " + verdict(firstDay(bySum), first)
            + ", putIfAbsent " + verdict(firstMet(bySum), first));

    // 3. Порядок первой встречи: меню гостя 17
    List<String> taken = orders.stream()
            .filter(order -> order.guest() == 17)
            .flatMap(order -> order.items().stream())
            .map(Item::name)
            .toList();
    IO.println("в заказах " + taken.size() + ": " + taken);
    IO.println("distinct: " + taken.stream().distinct().toList());
    IO.println("LinkedHashSet: " + new LinkedHashSet<>(taken) + ", TreeSet: " + new TreeSet<>(taken));

    // 4. Увиденное день за днём: новые — разность, увиденное — объединение
    TreeMap<Integer, Set<Integer>> byDay = guestsByDay(orders);
    List<Integer> fresh = newcomers(byDay);
    IO.println("новых: " + fresh + ", вставок " + inserts);

    // 5. Стрим с внешним множеством: в последовательном стриме сегодня работает, но не обещано
    Set<Integer> known = new HashSet<>();
    List<Order> firstVisits = orders.stream()
            .filter(order -> known.add(order.guest()))      // add отвечает false, если гость уже был
            .toList();
    IO.println("первых визитов " + firstVisits.size() + ", дни как у toMap: "
            + firstVisits.stream().allMatch(order -> first.get(order.guest()).equals(order.day())));
    IO.println("toMap в параллельном стриме: "
            + orders.parallelStream().collect(toMap(Order::guest, Order::day, Math::min)).equals(first));

    // 6. Значение из предыдущего: Stream.iterate — кривая охвата и 90 %
    IO.println("кривая охвата: " + seenByDay(byDay).map(state -> state.guests().size()).toList());
    int total = first.size();
    int percent = 90;
    Seen reached = seenByDay(byDay)
            .filter(state -> state.guests().size() * 100 >= total * percent)   // доля без дробей
            .findFirst()
            .orElseThrow();
    IO.println(percent + " % из " + total + ": день " + reached.day()
            + ", гостей " + reached.guests().size());

    // 7. Цена: копилка, iterate и «каждый день собрать прошлое заново» — на росте дней
    for (int days : List.of(30, 60, 120, 240)) {
        List<Order> many = orders(42, 300, days);
        TreeMap<Integer, Set<Integer>> manyByDay = guestsByDay(many);
        inserts = 0;
        List<Integer> byLoop = newcomers(manyByDay);
        long loopWork = inserts;
        inserts = 0;
        int reach = seenByDay(manyByDay).toList().getLast().guests().size();
        long iterateWork = inserts;
        inserts = 0;
        List<Integer> byScratch = newcomersFromScratch(manyByDay);
        IO.println("дней " + manyByDay.size() + ", заказов " + many.size() + ", гостей " + reach
                + (byScratch.equals(byLoop) ? "" : " (ответы разошлись)")
                + ": копилка " + loopWork + ", iterate " + iterateWork + ", заново " + inserts);
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки
   `гостей: 294, новых по дням: {1=95, 2=57, 3=34, …`,
   `90 % из 294: день 13, гостей 266` и строку цены для 240 дней.
   Остальное тоже совпадёт до символа.
2. В методе `firstDay` убери `, Math::min`. Файл упадёт, не напечатав
   ни строки: `IllegalStateException: Duplicate key 2 (attempted merging values 1 and 2)` —
   гость 2 пришёл в день 1 и в день 2. Верни `Math::min`.
3. В методе `firstDay` замени `Math::min` на `(a, b) -> a`. Первые две
   строки не изменятся — заказы идут по дням, — а третья станет
   `по сумме: toMap ошибся у 221 из 294, putIfAbsent ошибся у 221 из 294`:
   «первый» слияния — тот же первый встреченный. Верни `Math::min`.
4. В методе `newcomers` поставь строку `seen.addAll(today);` перед
   `news.removeAll(seen);`. Новых станет `[0, 0, …, 0]`, а в строках
   цены появится `(ответы разошлись)`: сегодняшние гости попали
   в увиденное раньше, чем их вычли. Верни порядок.
5. В блоке `// 5.` замени `orders.stream()` на `orders.parallelStream()`
   и запусти файл несколько раз. Смотри на строку «первых визитов»:
   равно ли число 294 и выходит ли `true` после «дни как у toMap».
   Что выйдет, не обещано — сравни запуски между собой. Строка
   `toMap в параллельном стриме: true` останется прежней. Верни `stream()`.
6. В методе `nextDay` замени `byDay.getOrDefault(previous.day() + 1, Set.of())`
   на `byDay.get(previous.day() + 1)`. Файл упадёт: кривая и всё ниже
   не напечатаются, а будет `NullPointerException` в `addAll` — `next`
   вызвали для дня 30, дня 31 в карте нет, и `today` — `null`.
   Верни `getOrDefault`.
7. В блоке `// 6.` поставь `int percent = 50;` — выйдет
   `50 % из 294: день 2, гостей 152`: половину гостей кофейня увидела
   за два дня. С `100` — `100 % из 294: день 28, гостей 294`. Верни `90`.
8. В блоке `// 7.` добавь в список 365 — появится строка
   `дней 365, заказов 34255, гостей 300: копилка 34255, iterate 142387, заново 6208141`.
   На году наивный способ в 181 раз дороже копилки. Верни как было.
9. В блоке `// 7.` замени `orders(42, 300, days)` на `orders(42, 10 * days, 30)`:
   ряд всегда 30 дней, а номеров карт 300, 600, 1200, 2400. Наивный
   способ растёт уже не вчетверо, а вдвое, как копилка: «заново» —
   41 460, 84 062, 169 512, 339 936. Верни как было.
