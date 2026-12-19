# Окно: наивное и инкрементальное, префиксные суммы

> «Порядок и соседи» · статья 9 · читать минут 20
>
> **Для кого.** Ты прочитал статьи 7 и 8, особенно
> [статью 7](https://hammerhall.io/ledger/algorithms/7-sort-and-scan): два указателя, окно
> `[left, right]` и счёт сравнений как мера работы.
> Из «Стримов по шагам» помнишь `groupingBy` с коллектором для группы,
> `IntStream` и `long` для больших сумм из
> [статьи 8 «Стримов»](https://hammerhall.io/ledger/streams/8-number-streams) и правило
> [статьи 10 «Стримов»](https://hammerhall.io/ledger/streams/10-own-collector): где нужно
> состояние, честнее цикл.
>
> **Что будет.** Как найти лучшие семь дней подряд, а не лучшую из
> готовых недель; почему скользящему окну всё равно, семь в нём дней
> или тридцать; как префиксные суммы отвечают на тысячу
> вопросов «выручка с дня x по день y» в 92 раза дешевле; что делать
> с неполными окнами в начале ряда; как считать разных гостей в окне,
> если гостя нельзя вычесть.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем окно

Хозяйка «Наковальни» подводит месяц: какая неделя была лучшей? **Недели**
в статьях считаем от первого дня месяца: 1–7, 8–14, 15–21, 22–28. Номер
недели — `(day - 1) / 7 + 1`: деление целых отбрасывает остаток, и дни
1–7 получают номер 1, дни 8–14 — номер 2. Данные — тот же месяц,
`orders(42, 300, 30)`:

```java
IO.println("недели: " + orders.stream()
        .collect(groupingBy(order -> (order.day() - 1) / 7 + 1, TreeMap::new, summingInt(Order::total))));
```

```
недели: {1=285650, 2=264640, 3=280110, 4=266370, 5=77960}
```

Неделя 5 — дни 29 и 30, два дня вместо семи. Она неполная: её
77 960 ₽ говорят о длине, а не о торговле, и с полными её
не сравнивают. Из полных лучшая — первая, 285 650 ₽.

Но граница недели — договорённость. Чтобы найти лучшие семь дней подряд,
где бы они ни лежали, надо проверить все отрезки по семь дней:
1–7, 2–8, …, 24–30 — их 24.

В статье 7 окно `[left, right]` — кусок ряда между двумя указателями,
оба края входят — растягивалось и сжималось по условию. Здесь у окна
постоянная ширина, k дней: правый край — день `day`, левый —
`day - k + 1`, и за шаг оба сдвигаются на день. Такое окно называют
**скользящим**.

---

## Часть 1. Окно едет

### Ряд по дням

Сначала — ряд, выручка каждого дня:

```java
/** Выручка по дням: место d — день d. Дня 0 нет, на его месте ноль. */
int[] revenueByDay(List<Order> orders, int days) {
    Map<Integer, Integer> byDay = orders.stream()
            .collect(groupingBy(Order::day, summingInt(Order::total)));
    return IntStream.rangeClosed(0, days).map(day -> byDay.getOrDefault(day, 0)).toArray();
}
```

Имя то же, что в статьях 7 и 8, а ответ другой: там список, где место
0 — день 1, здесь массив на days + 1 мест, у месяца — 31.
`rangeClosed(0, days)` проходит дни по порядку, `toArray` складывает
суммы в массив, и место d — это день d: окну и префиксам так проще
считать места. Место 0 — ноль: дня 0 нет, но в части 2 оно пригодится.
День без заказов тоже получил бы ноль от `getOrDefault`, а не дыру в
ряду.

```java
int[] revenue = revenueByDay(orders, 30);
IO.println("дни 1–10: " + Arrays.toString(Arrays.copyOfRange(revenue, 1, 11)));
```

```
дни 1–10: [38780, 46970, 37800, 42690, 39720, 36190, 43500, 45860, 33670, 31810]
```

`copyOfRange(revenue, 1, 11)` — места 1–10: правый конец не входит.
Выручка дня — `int`. Суммы окон — `long`: выручке года хватило бы и
`int` (до 2,1 млрд), но статья 8 «Стримов» советует для долгих сумм
запас.

### Наивно: каждое окно заново

Работу считаем операциями: прибавили выручку дня к сумме или вычли —
одна операция. Считает поле, как счётчик сравнений в статье 7:

```java
long operations = 0;   // прибавили или вычли день, вошёл или вышел визит — чтобы увидеть работу

/** Выручка дня для суммы. Вызов — одна операция: день прибавили или вычли. */
int take(int[] revenue, int day) {
    operations++;
    return revenue[day];
}
```

Наивно — каждое окно сложить заново:

```java
/** Выручка с дня x по день y — сложением всех дней заново. */
long sumNaive(int[] revenue, int x, int y) {
    return IntStream.rangeClosed(x, y).mapToLong(day -> take(revenue, day)).sum();
}

/** Окна из k дней: место d — выручка окна, которое кончается днём d. Каждое окно — заново. */
long[] windowsNaive(int[] revenue, int k) {
    return IntStream.range(0, revenue.length)
            .mapToLong(last -> sumNaive(revenue, Math.max(1, last - k + 1), last))   // до дня 1 дней нет
            .toArray();
}
```

У дня 3 нет шести дней перед ним: окно берёт дни 1–3, `Math.max(1, …)`
не пускает его левее первого дня. Это **неполное окно**: в первые k − 1
дней окно короче k. На месте 0 выходит `rangeClosed(1, 0)` — пустой
отрезок, сумма 0. Наивный способ записан стримом: каждое окно считается
само по себе, помнить между ними нечего.

Лучшее окно ищем только среди полных, с k-го дня. Метод `bestEnd` отдаёт
последний день такого окна — `max` с компаратором по сумме, код в
«Примере целиком». Ничьей тут нет; будь она — правило назвали бы сами,
как в [статье 8](https://hammerhall.io/ledger/algorithms/8-runs-and-gaps). Ширина окна —
переменная `main`: `int k = 7;`.

```java
operations = 0;
long[] naive = windowsNaive(revenue, k);
int best = bestEnd(naive, k);
IO.println("наивно: лучшие " + k + " дней — с " + (best - k + 1) + " по " + best + ", " + naive[best]
        + " ₽; операций " + operations);
```

```
наивно: лучшие 7 дней — с 2 по 8, 292730 ₽; операций 189
```

Лучшие семь дней — со 2-го по 8-е, 292 730 ₽: больше лучшей недели,
и легли они на стык первой и второй. Операций 189: 24 полных окна
по 7 дней — 168, и неполные — 1 + 2 + … + 6 = 21. На ряду из n дней
наивный подсчёт делает не больше n·k операций: окно вдвое шире —
работы почти вдвое больше, пока окно намного короче ряда.

### Вошёл — прибавь, вышел — вычти

Окна 1–7 и 2–8 делят шесть дней, со 2-го по 7-й. Складывать их второй
раз незачем: окно 2–8 — это окно 1–7, плюс вошедший день 8, минус
вышедший день 1. Окно 1–7 — та же первая неделя, 285 650 ₽, и по ряду
выше: 285 650 + 45 860 − 38 780 = 292 730. Такой подсчёт называют
**инкрементальным**: новый ответ — из прошлого и маленькой поправки, а
не с нуля.

```java
/** Те же окна, но окно едет: вошёл новый день — прибавить, вышел день k дней назад — вычесть. */
long[] windowsSliding(int[] revenue, int k) {
    long[] window = new long[revenue.length];
    long sum = 0;
    for (int day = 1; day < revenue.length; day++) {
        sum += take(revenue, day);                     // вошёл новый день
        if (day > k) {
            sum -= take(revenue, day - k);             // вышел день day − k: левый край ушёл с него
        }
        window[day] = sum;
    }
    return window;
}
```

Первые k дней левый край стоит на дне 1, окно растёт и вычитать нечего —
неполные окна выходят сами. Дальше края шагают вместе: день `day - k` —
тот, с которого левый край только что ушёл, его и вычитаем. Сумма `sum`
переходит от шага к шагу — это состояние, и, как в статье 10 «Стримов»,
здесь цикл.

```java
operations = 0;
long[] sliding = windowsSliding(revenue, k);
IO.println("окно едет: " + (Arrays.equals(sliding, naive) ? "те же суммы" : "другие суммы")
        + ", операций " + operations);
```

```
окно едет: те же суммы, операций 53
```

Суммы те же: `Arrays.equals` сверил все места. Операций 53 — 30 сложений
и 23 вычитания. На ряду из n дней — не больше 2n, и ширины окна в этой
границе нет.

💡 С Java 24 у стрима есть готовое окно — `Gatherers.windowSliding(k)`.
Оно наивное: каждое окно — новый список из k дней, и сумму окна всё равно
складывают заново — те же n·k. Неполных окон в начале ряда у него нет:
из 30 дней при k = 7 выходят 24 полных окна. Окно, которое едет, — это
состояние от дня ко дню: его пишут циклом, как здесь, или своим сборщиком
(gatherer).

### Скользящее среднее

Суммы окон разной ширины не сравнить: тридцать дней у нас всегда дают
больше семи. Раздели сумму окна на число дней в нём — получится
**скользящее среднее**, средняя выручка дня за последние k дней:

```java
IO.println("среднее за " + k + " дней, дни 1–10: " + IntStream.rangeClosed(1, 10)
        .mapToObj(day -> Math.round(sliding[day] / (double) Math.min(day, k)))
        .toList());
```

```
среднее за 7 дней, дни 1–10: [38780, 42875, 41183, 41560, 41192, 40358, 40807, 41819, 39919, 39063]
```

Среднее сглаживает скачки: каждый день весит в нём одну седьмую. С 8-го
дня на 9-й выручка упала на 12 190 ₽, а среднее — на 1900: в окно вошёл
день 9 (33 670), вышел день 2 (46 970), и (33 670 − 46 970) / 7 =
−1900 — то же «вошёл — прибавь, вышел — вычти». `(double)` — чтобы
деление не было целым, `Math.round` — до рубля.

⚠️ Неполное окно делят на число дней в нём — `Math.min(day, k)`.
Раздели все окна на 7, и день 1 покажет 5540 ₽ вместо 38 780 — провал,
которого не было. Второй честный способ — показывать среднее только
с k-го дня.

---

## Часть 2. Префиксные суммы

### Отрезок — разность двух сумм

Теперь хозяйка спрашивает про отрезки: сколько выручили с 3-го
по 17-е, а с 10-го по 12-е? Длина любая, порядок любой — окну ехать
некуда. Наивно каждый вопрос — заново, `sumNaive`: y − x + 1 сложений.

Так считают расход электричества: не складывают по дням, а из показания
счётчика в конце месяца вычитают показание в начале. Показание счётчика
для выручки — **префиксная сумма**: выручка с первого дня по день d.
Все префиксы — за один проход: по вчерашний день плюс сегодня.
А выручка с дня x по день y — `prefix[y] - prefix[x - 1]`: по день y
минус всё, что было до дня x.

```java
/** Префиксные суммы: место d — выручка с первого дня по день d; место 0 — ноль дней, ноль рублей. */
long[] prefixSums(int[] revenue) {
    long[] prefix = new long[revenue.length];
    for (int day = 1; day < revenue.length; day++) {
        prefix[day] = prefix[day - 1] + take(revenue, day);    // по вчерашний день — и ещё сегодня
    }
    return prefix;
}

/** Выручка с дня x по день y по префиксным суммам — одно вычитание. */
long sumByPrefix(long[] prefix, int x, int y) {
    operations++;
    return prefix[y] - prefix[x - 1];
}
```

Вот где нужно место 0: вопрос с первого дня обходится без особого
случая, `prefix[y] - prefix[0]`. Каждое место считается из предыдущего —
снова состояние, снова цикл.

```java
long[] prefix = prefixSums(revenue);
IO.println("дни 3–17: " + sumByPrefix(prefix, 3, 17) + "; дни 10–12: " + sumByPrefix(prefix, 10, 12)
        + "; дни 2–4: " + sumByPrefix(prefix, 2, 4) + "; месяц: " + sumByPrefix(prefix, 1, 30));
```

```
дни 3–17: 581390; дни 10–12: 105990; дни 2–4: 127460; месяц: 1174730
```

Каждый вопрос хозяйки — одно вычитание. Проверим руками дни 2–4:
по день 4 накопилось 166 240 ₽, по день 1 — 38 780, разность — 127 460,
и столько же дают 46 970 + 37 800 + 42 690 — дни 2–4 из ряда выше. Весь
месяц — `prefix[30] - prefix[0]`, 1 174 730 ₽. Одно вычитание вместо
трёх сложений, а на отрезке в триста дней —
тоже одно: ответ за O(1), постоянную работу, которая не растёт с длиной
отрезка. Окно — тоже отрезок: полное окно, которое кончается днём d, —
`prefix[d] - prefix[d - k]`.

⚠️ Префиксы — снимок ряда. Исправили выручку дня 5 — пересчитай все
места с пятого. Префиксы хороши, когда ряд не меняется, а вопросов много.

### Тысяча вопросов о годе

Возьмём год, `orders(42, 300, 365)`, — день здесь от 1 до 365, — и
тысячу случайных вопросов «выручка с дня x по день y». Вопросы задаёт
метод `questions` своим `Random` с зерном 9 — при каждом запуске те же;
вопрос — запись `Question(x, y)`, x ≤ y. Код обоих — в «Примере
целиком».

```java
List<Order> year = orders(42, 300, 365);
int[] yearRevenue = revenueByDay(year, 365);
List<Question> asked = questions(9, 1000, 365);
operations = 0;
List<Long> slow = asked.stream().map(q -> sumNaive(yearRevenue, q.x(), q.y())).toList();
long slowWork = operations;
operations = 0;
long[] yearPrefix = prefixSums(yearRevenue);
List<Long> fast = asked.stream().map(q -> sumByPrefix(yearPrefix, q.x(), q.y())).toList();
IO.println(asked.size() + " вопросов: " + (fast.equals(slow) ? "ответы те же" : "ответы разные")
        + "; заново " + slowWork + " операций, префиксы " + operations);
IO.println("год: " + year.size() + " заказов, " + yearPrefix[365] + " ₽; дни 1–30 — "
        + sumByPrefix(yearPrefix, 1, 30) + " ₽");
```

```
1000 вопросов: ответы те же; заново 125191 операций, префиксы 1365
год: 34255 заказов, 13833310 ₽; дни 1–30 — 1174730 ₽
```

Заново — 125 191 сложение, в среднем 125 дней на вопрос. Префиксам — 365
сложений на проход и по вычитанию на вопрос, 1365: в 92 раза меньше.
Проход делают один раз, а вопрос стоит одну операцию, какой бы длинный
отрезок ни спросили. С числом вопросов разрыв растёт, но не выше средней
длины отрезка, около 125: на 10 000 вопросах — 119 раз (пункт 7 «Сделай
руками»).

Дни 1–30 года дали 1 174 730 ₽ — ровно наш месяц: генератор идёт день за
днём одной цепочкой случайных чисел, и первые 30 дней года — те же
заказы, что у `orders(42, 300, 30)`.

---

## Часть 3. Разные гости в окне

### Гостя не вычтешь

Ещё вопрос хозяйки: сколько разных гостей было за последние 7 дней —
на каждый день месяца? Не визитов, а людей: кто зашёл трижды,
считается один раз.

Сумму вычесть можно: день 1 ушёл из окна — минус его выручка. С гостями
так не выйдет. Гость 17 из ленты семьи в статье 7 был в дни 1, 7 и 8. На
день 8 из окна уходит день 1, но гость 17 остаётся: он есть в днях 7 и
8. Множество гостей окна выкинуло бы его вместе с днём 1: оно знает, что
гость был, но не помнит, сколько раз. Префиксы не помогут по той же
причине: разных гостей в днях 1–8 минус разных в дне 1 — не число разных
в днях 2–8.

Нужно помнить, сколько визитов гостя сейчас в окне. Это **счётчики
в карте** «гость → визитов в окне»: вошёл визит — +1, вышел — −1,
стало 0 — гостя из карты удалить. Разных гостей в окне — размер карты.
У гостя 17 на день 7 счётчик 2 — дни 1 и 7; на день 8 — плюс день 8,
минус день 1, снова 2: гость в окне.

### Счётчики в карте

Гости по дням — `guestsByDay`: как `revenueByDay`, только вместо суммы —
список номеров карт, `mapping` из статьи 6 «Стримов». Код —
в «Примере целиком».

```java
/** Разных гостей за k дней, окно едет: карта «гость → его визитов в окне» держит только тех, кто в окне. */
int[] distinctSliding(List<List<Integer>> guests, int k) {
    int[] distinct = new int[guests.size()];
    Map<Integer, Integer> visits = new HashMap<>();
    for (int day = 1; day < guests.size(); day++) {
        for (int guest : guests.get(day)) {
            operations++;
            visits.merge(guest, 1, Integer::sum);      // вошёл визит: +1, новый гость — с единицы
        }
        if (day > k) {
            for (int guest : guests.get(day - k)) {
                operations++;
                visits.merge(guest, -1, Integer::sum); // вышел визит: −1
                visits.remove(guest, 0);               // ноль — гостя в окне больше нет
            }
        }
        distinct[day] = visits.size();
    }
    return distinct;
}
```

`merge(guest, 1, Integer::sum)` — метод карты: гостя в карте нет —
положить 1, есть — сложить старое с новым через `Integer::sum`. С −1 —
то же вычитание. `remove(guest, 0)` удаляет пару, только если значение —
ровно 0. Операция здесь — визит, который вошёл или вышел.

Наивный способ — на каждый день собрать множество гостей окна заново,
стримом: метод `distinctNaive` в «Примере целиком»:

```java
List<List<Integer>> guests = guestsByDay(orders, 30);
operations = 0;
int[] distinct = distinctSliding(guests, k);
long countersWork = operations;
operations = 0;
int[] distinctAgain = distinctNaive(guests, k);
IO.println("разных гостей за " + k + " дней, дни 1–10: "
        + Arrays.toString(Arrays.copyOfRange(distinct, 1, 11)));
IO.println("заново — " + (Arrays.equals(distinct, distinctAgain) ? "те же" : "другие")
        + ", операций " + operations + "; счётчиками — " + countersWork);
```

```
разных гостей за 7 дней, дни 1–10: [95, 152, 186, 207, 221, 228, 242, 240, 238, 243]
заново — те же, операций 17915; счётчиками — 5024
```

Первые шесть окон неполные, и гостей в них меньше: в день 1 — только
гости дня 1, 95 человек. За полные 7 дней — около 240–250, а не 7 · 95 =
665: частые гости заходят по нескольку раз. Наивно каждый визит попадает
в множество до семи раз — в каждое окно, где он лежит. Счётчики трогают
визит не больше двух раз: когда он вошёл и когда вышел.

⚠️ Забудешь удалить ноль — карта запомнит всех, кто хоть раз был,
и окно превратится в копилку: размер карты будет только расти.

---

## Часть 4. Цена

### Год: окна 7 и 30 дней

Блок `// 8.` (код — в «Примере целиком») считает то же на году, окна 7 и
30 дней, и сверяет ответы:

```
окно 7: выручка — заново 2534, едет 723; гости — заново 237700, счётчиками 67843
окно 30: выручка — заново 10515, едет 700; гости — заново 986108, счётчиками 65653
```

Ответы совпали. От месяца к году дней стало в 12 раз больше, а при k = 7
оба способа подорожали в 13 с лишним раз: 189 → 2534, 53 → 723. Лишнее —
от неполных окон в начале: на месяце их экономия заметна, на году —
капля.

С шириной иначе. Окно в 30 дней вместо 7: наивно — в 4,1 раза дороже,
2534 → 10 515, а скользящему окну ширина безразлична: 723 → 700, даже
меньше — вычитать оно начинает позже. С гостями так же: заново 237 700 →
986 108, счётчиками 67 843 → 65 653 — не больше двух операций на визит,
а визит — это заказ: за год их 34 255, значит, не больше 68 510.

🔑 Скользящее окно платит за каждый день (у гостей — за каждый визит) не
больше двух раз — когда вошёл и когда вышел — и ни разу за ширину. Сумму
можно вычесть — для неё есть и префиксы, где любой отрезок стоит одну
операцию. Множество вычесть нельзя — для него счётчики в карте.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему неделю 29–30 не сравнивают с полными? Чем окно в 7 дней
   отличается от недели 1–7?
2. Окно 1–7 — 285 650 ₽. Как одним сложением и одним вычитанием
   получить окно 2–8?
3. Сколько операций делает наивный подсчёт всех окон шириной k на ряду
   из n дней, а сколько — скользящее окно? Почему второму всё равно,
   7 дней или 30?
4. Что такое неполное окно? Почему скользящее среднее первых дней делят
   на `Math.min(day, k)`, а не на k?
5. Посчитай префиксные суммы для выручки 5, 3, 8, 2 и выручку дней 2–4
   одним вычитанием. Зачем место 0?
6. Когда префиксные суммы выгоднее, чем каждый вопрос заново? Что
   придётся сделать, если выручку одного дня исправили?
7. Почему разных гостей в окне нельзя вести множеством? Что хранит
   карта и зачем удалять ноль?
8. Почему окно и префиксы записаны циклом, а наивный подсчёт — стримом?

---

## Реши в кузнице

Задачи на окна — в кузнице Stream Forge на платформе Hammerhall,
на фильмах, рейсах и замерах:

* [`MovMind0030`](https://hammerhall.io/forge/stream-forge/task/MovMind0030) · по подписке;
* [`MovMind0034`](https://hammerhall.io/forge/stream-forge/task/MovMind0034) · по подписке;
* [`AirMind0031`](https://hammerhall.io/forge/stream-forge/task/AirMind0031) · по подписке;
* [`LabMind0004`](https://hammerhall.io/forge/stream-forge/task/LabMind0004) · по подписке.

## Что дальше

[Статья 10](https://hammerhall.io/ledger/algorithms/10-first-seen) — первое появление
и накопление: когда гость пришёл впервые и как растёт множество всех,
кого кофейня уже видела.

## Первоисточники

* Antti Laaksonen. [Competitive Programmer's Handbook](https://github.com/pllk/cphb),
  глава 9.1 «Static array queries» — массив префиксных сумм: после
  одного прохода сумма любого отрезка считается за O(1).
* *NIST/SEMATECH e-Handbook of Statistical Methods*,
  [6.4.2.1 Single Moving Average](https://itl.nist.gov/div898/handbook/pmc/section4/pmc421.htm) —
  скользящее среднее: окно сдвигают на шаг и отбрасывают самое старое
  значение.
* [Interface Map — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Map.html) —
  `merge`; `remove(key, value)` удаляет пару, только если значение
  совпало.
* [Interface IntStream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/IntStream.html) —
  `rangeClosed` — как цикл `for`; `toArray`.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: ряд выручки по дням, счётчик операций, окна
наивные и скользящие, префиксные суммы и вопросы к ним, гости по дням
и счётчики в карте. Методы и `main` — без класса вокруг: в Java 25
такой файл сам становится классом, а `void main()` без `public static`
и без параметров — точкой входа. Сохрани файл как `Coffee.java`
и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: год заказов он строит
и перебирает окна несколько раз. Если вместо русских букв в выводе
вопросы или кракозябры, запусти с явной кодировкой — аргументы
в кавычках, так их поймёт и PowerShell:
`java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 9 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.TreeMap;
import java.util.stream.IntStream;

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

/** Выручка по дням: место d — день d. Дня 0 нет, на его месте ноль. */
int[] revenueByDay(List<Order> orders, int days) {
    Map<Integer, Integer> byDay = orders.stream()
            .collect(groupingBy(Order::day, summingInt(Order::total)));
    return IntStream.rangeClosed(0, days).map(day -> byDay.getOrDefault(day, 0)).toArray();
}

long operations = 0;   // прибавили или вычли день, вошёл или вышел визит — чтобы увидеть работу

/** Выручка дня для суммы. Вызов — одна операция: день прибавили или вычли. */
int take(int[] revenue, int day) {
    operations++;
    return revenue[day];
}

/** Выручка с дня x по день y — сложением всех дней заново. */
long sumNaive(int[] revenue, int x, int y) {
    return IntStream.rangeClosed(x, y).mapToLong(day -> take(revenue, day)).sum();
}

/** Окна из k дней: место d — выручка окна, которое кончается днём d. Каждое окно — заново. */
long[] windowsNaive(int[] revenue, int k) {
    return IntStream.range(0, revenue.length)
            .mapToLong(last -> sumNaive(revenue, Math.max(1, last - k + 1), last))   // до дня 1 дней нет
            .toArray();
}

/** Те же окна, но окно едет: вошёл новый день — прибавить, вышел день k дней назад — вычесть. */
long[] windowsSliding(int[] revenue, int k) {
    long[] window = new long[revenue.length];
    long sum = 0;
    for (int day = 1; day < revenue.length; day++) {
        sum += take(revenue, day);                     // вошёл новый день
        if (day > k) {
            sum -= take(revenue, day - k);             // вышел день day − k: левый край ушёл с него
        }
        window[day] = sum;
    }
    return window;
}

/** Последний день лучшего полного окна: среди дней с k-го — тот, чьё окно больше всех. */
int bestEnd(long[] window, int k) {
    return IntStream.range(k, window.length).boxed()
            .max(Comparator.comparingLong(day -> window[day]))
            .orElseThrow();
}

/** Префиксные суммы: место d — выручка с первого дня по день d; место 0 — ноль дней, ноль рублей. */
long[] prefixSums(int[] revenue) {
    long[] prefix = new long[revenue.length];
    for (int day = 1; day < revenue.length; day++) {
        prefix[day] = prefix[day - 1] + take(revenue, day);    // по вчерашний день — и ещё сегодня
    }
    return prefix;
}

/** Выручка с дня x по день y по префиксным суммам — одно вычитание. */
long sumByPrefix(long[] prefix, int x, int y) {
    operations++;
    return prefix[y] - prefix[x - 1];
}

/** Вопрос хозяйки: выручка с дня x по день y включительно. */
record Question(int x, int y) {}

/** Случайные вопросы о днях с 1-го по days-й. Одно зерно — одни и те же вопросы. */
List<Question> questions(long seed, int count, int days) {
    Random random = new Random(seed);
    List<Question> questions = new ArrayList<>();
    for (int i = 0; i < count; i++) {
        int a = 1 + random.nextInt(days);
        int b = 1 + random.nextInt(days);
        questions.add(new Question(Math.min(a, b), Math.max(a, b)));
    }
    return questions;
}

/** Гости по дням: место d — номера карт гостей дня d. Дня 0 нет — пустой список. */
List<List<Integer>> guestsByDay(List<Order> orders, int days) {
    Map<Integer, List<Integer>> byDay = orders.stream()
            .collect(groupingBy(Order::day, mapping(Order::guest, toList())));
    return IntStream.rangeClosed(0, days).mapToObj(day -> byDay.getOrDefault(day, List.of())).toList();
}

/** Визит гостя для множества окна. Вызов — одна операция: визит добавили. */
int visit(int guest) {
    operations++;
    return guest;
}

/** Разных гостей за k дней, наивно: на каждый день — множество гостей окна заново. */
int[] distinctNaive(List<List<Integer>> guests, int k) {
    return IntStream.range(0, guests.size())
            .map(last -> IntStream.rangeClosed(Math.max(1, last - k + 1), last)
                    .boxed()
                    .flatMap(day -> guests.get(day).stream())
                    .map(guest -> visit(guest))
                    .collect(toSet())
                    .size())
            .toArray();
}

/** Разных гостей за k дней, окно едет: карта «гость → его визитов в окне» держит только тех, кто в окне. */
int[] distinctSliding(List<List<Integer>> guests, int k) {
    int[] distinct = new int[guests.size()];
    Map<Integer, Integer> visits = new HashMap<>();
    for (int day = 1; day < guests.size(); day++) {
        for (int guest : guests.get(day)) {
            operations++;
            visits.merge(guest, 1, Integer::sum);      // вошёл визит: +1, новый гость — с единицы
        }
        if (day > k) {
            for (int guest : guests.get(day - k)) {
                operations++;
                visits.merge(guest, -1, Integer::sum); // вышел визит: −1
                visits.remove(guest, 0);               // ноль — гостя в окне больше нет
            }
        }
        distinct[day] = visits.size();
    }
    return distinct;
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    int k = 7;                                         // окно — семь дней подряд

    // 1. Недели: 1–7, 8–14, 15–21, 22–28 и неполная 29–30; выручка по дням
    IO.println("недели: " + orders.stream()
            .collect(groupingBy(order -> (order.day() - 1) / 7 + 1, TreeMap::new, summingInt(Order::total))));
    int[] revenue = revenueByDay(orders, 30);
    IO.println("дни 1–10: " + Arrays.toString(Arrays.copyOfRange(revenue, 1, 11)));

    // 2. Лучшие 7 дней подряд — наивно: каждое окно заново
    operations = 0;
    long[] naive = windowsNaive(revenue, k);
    int best = bestEnd(naive, k);
    IO.println("наивно: лучшие " + k + " дней — с " + (best - k + 1) + " по " + best + ", " + naive[best]
            + " ₽; операций " + operations);

    // 3. Те же окна — окно едет
    operations = 0;
    long[] sliding = windowsSliding(revenue, k);
    IO.println("окно едет: " + (Arrays.equals(sliding, naive) ? "те же суммы" : "другие суммы")
            + ", операций " + operations);

    // 4. Скользящее среднее за 7 дней: неполное окно в начале делим на число дней в нём
    IO.println("среднее за " + k + " дней, дни 1–10: " + IntStream.rangeClosed(1, 10)
            .mapToObj(day -> Math.round(sliding[day] / (double) Math.min(day, k)))
            .toList());

    // 5. Префиксные суммы месяца
    long[] prefix = prefixSums(revenue);
    IO.println("дни 3–17: " + sumByPrefix(prefix, 3, 17) + "; дни 10–12: " + sumByPrefix(prefix, 10, 12)
            + "; дни 2–4: " + sumByPrefix(prefix, 2, 4) + "; месяц: " + sumByPrefix(prefix, 1, 30));

    // 6. Год: тысяча вопросов «выручка с дня x по день y» — заново и по префиксным суммам
    List<Order> year = orders(42, 300, 365);
    int[] yearRevenue = revenueByDay(year, 365);
    List<Question> asked = questions(9, 1000, 365);
    operations = 0;
    List<Long> slow = asked.stream().map(q -> sumNaive(yearRevenue, q.x(), q.y())).toList();
    long slowWork = operations;
    operations = 0;
    long[] yearPrefix = prefixSums(yearRevenue);
    List<Long> fast = asked.stream().map(q -> sumByPrefix(yearPrefix, q.x(), q.y())).toList();
    IO.println(asked.size() + " вопросов: " + (fast.equals(slow) ? "ответы те же" : "ответы разные")
            + "; заново " + slowWork + " операций, префиксы " + operations);
    IO.println("год: " + year.size() + " заказов, " + yearPrefix[365] + " ₽; дни 1–30 — "
            + sumByPrefix(yearPrefix, 1, 30) + " ₽");

    // 7. Разные гости за последние 7 дней — на каждый день месяца
    List<List<Integer>> guests = guestsByDay(orders, 30);
    operations = 0;
    int[] distinct = distinctSliding(guests, k);
    long countersWork = operations;
    operations = 0;
    int[] distinctAgain = distinctNaive(guests, k);
    IO.println("разных гостей за " + k + " дней, дни 1–10: "
            + Arrays.toString(Arrays.copyOfRange(distinct, 1, 11)));
    IO.println("заново — " + (Arrays.equals(distinct, distinctAgain) ? "те же" : "другие")
            + ", операций " + operations + "; счётчиками — " + countersWork);

    // 8. Цена на году: окна 7 и 30 дней — заново и скользящим окном
    List<List<Integer>> yearGuests = guestsByDay(year, 365);
    for (int width : List.of(7, 30)) {
        operations = 0;
        long[] slowSums = windowsNaive(yearRevenue, width);
        long sumsNaive = operations;
        operations = 0;
        long[] fastSums = windowsSliding(yearRevenue, width);
        long sumsSliding = operations;
        operations = 0;
        int[] slowGuests = distinctNaive(yearGuests, width);
        long guestsNaive = operations;
        operations = 0;
        int[] fastGuests = distinctSliding(yearGuests, width);
        boolean same = Arrays.equals(slowSums, fastSums) && Arrays.equals(slowGuests, fastGuests);
        IO.println("окно " + width + (same ? "" : " (ответы разошлись)") + ": выручка — заново " + sumsNaive
                + ", едет " + sumsSliding + "; гости — заново " + guestsNaive + ", счётчиками " + operations);
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки
   `наивно: лучшие 7 дней — с 2 по 8, 292730 ₽; операций 189`,
   `1000 вопросов: ответы те же; заново 125191 операций, префиксы 1365`
   и обе строки цены. Остальное тоже совпадёт до символа.
2. В блоке `// 4.` замени `Math.min(day, k)` на `k`. Среднее начнётся
   с `[5540, 12250, 17650, 23749, 29423, 34593, 40807` — первые шесть
   дней «провалились», с седьмого всё как было. Верни как было.
3. В методе `windowsNaive` убери `Math.max`: оставь
   `sumNaive(revenue, last - k + 1, last)`. Программа упадёт; первая
   строка ошибки кончится на
   `ArrayIndexOutOfBoundsException: Index -6 out of bounds for length 31`:
   в массиве 31 место, а окно на месте 0 попросило день −6. Верни
   `Math.max(1, …)`.
4. В методе `distinctSliding` удали строку `visits.remove(guest, 0);`.
   Дни 8–10 покажут `248, 250, 254` вместо `240, 238, 243`, следующая
   строка скажет `заново — другие`, а обе строки цены —
   `(ответы разошлись)`. Карта помнит всех, кто был: это уже не окно,
   а накопление — тема статьи 10. Верни строку.
5. Там же замени обе строки «вышел визит» — `merge` с −1
   и `remove(guest, 0)` — одной: `visits.remove(guest);`. Так вело бы
   себя множество. День 8 покажет `153` вместо `240`: вместе с днём 1
   из окна ушли и те, кто приходил снова. Верни как было.
6. Добавь в конец `main` строку
   `IO.println(orders.stream().filter(order -> order.guest() == 17).map(Order::day).toList());`
   — выйдет `[1, 7, 8, 11, 15, 16, 19, 21, 22, 26]`: дни гостя 17.
   Проверь его счётчик на дни 7 и 8 руками. Убери строку.
7. В блоке `// 6.` поставь `questions(9, 10000, 365)`. Выйдет
   `10000 вопросов: ответы те же; заново 1237552 операций, префиксы 10365`:
   вопросов вдесятеро больше — и работы заново почти вдесятеро, а
   префиксам прибавилось 9000 вычитаний; разрыв вырос с 92 до 119 раз.
   Верни `1000`.
8. В блоке `// 8.` добавь в список ширину 90 — квартал. Появится строка
   `окно 90: выручка — заново 28845, едет 640; гости — заново 2700511, счётчиками 59915`.
   Наивно окно стало ещё дороже, скользящему — снова всё равно. Верни
   как было.
