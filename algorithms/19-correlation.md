# Корреляция и регрессия

> «Опора и отклонение» · статья 19 · читать минут 25
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из [статьи 6](https://hammerhall.io/ledger/algorithms/6-vectors)
> пригодится косинус, из [статьи 12](https://hammerhall.io/ledger/algorithms/12-two-passes) —
> `Sales`, `salesBy` и `teeing`, из [статьи 14](https://hammerhall.io/ledger/algorithms/14-ranks-and-ties) —
> средний ранг, из [статьи 16](https://hammerhall.io/ledger/algorithms/16-spread-and-z-score) —
> σ и почему формула одного прохода врёт на больших числах.
>
> **Что будет.** Как одним числом сказать, идут ли вместе две величины;
> почему визиты гостя и его средний чек не связаны, а визиты и траты
> связаны «по построению»; сколько выручки приносит лишний заказ и почему
> прямая обещает минус 2219 ₽ в день без заказов; почему один выдуманный
> день роняет Пирсона, но почти не трогает Спирмена.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем связь двух величин

Весь цикл о дне или госте судили по одной опоре: средней, медиане,
рангу. Теперь хозяйку «Наковальни» занимают две величины сразу. В людный
день выручка больше — ясно. Но насколько тесно выручка держится
за число заказов и сколько рублей приносит лишний заказ? И о гостях:
правда ли, что частые гости тратят за визит больше?

**Корреляция** отвечает одним числом: насколько согласно меняются две
величины. **Регрессия** проводит через точки прямую: на сколько в среднем
меняется одна величина, когда другая растёт на единицу. Данные — тот же
месяц: `orders(42, 300, 30)`, 2843 заказа за 30 дней.

---

## Часть 1. Корреляция Пирсона

### День — точка

Заказы и выручку дня даёт `salesBy(orders, Order::day)` из статьи 12:
в записи `Sales` `count` — заказы дня, `revenue` — его выручка, `check()` —
средний чек (код — в «Примере целиком»). Две величины дня — точка
на плоскости: x — заказы, y — выручка.

```java
/** Точка на плоскости: x и y — две величины одной группы, например заказы и выручка дня. */
record Point(double x, double y) {}

/** Точки групп: каждая группа — точка, её x и y дают функции x и y. */
List<Point> pointsOf(List<Sales> groups, ToDoubleFunction<Sales> x, ToDoubleFunction<Sales> y) {
    return groups.stream()
            .map(group -> new Point(x.applyAsDouble(group), y.applyAsDouble(group)))
            .toList();
}
```

`ToDoubleFunction` — функция, которая отдаёт `double`; такую принимает
`mapToDouble`. `Sales::count` годится, хоть и отдаёт `int`: целое
расширяется до `double`.

```java
List<Sales> days = salesBy(orders, Order::day);
List<Point> dayPoints = pointsOf(days, Sales::count, Sales::revenue);
IO.println("дней " + dayPoints.size() + ", первые три: " + dayPoints.subList(0, 3));
```

```
дней 30, первые три: [Point[x=95.0, y=38780.0], Point[x=105.0, y=46970.0], Point[x=88.0, y=37800.0]]
```

У дня 2 заказов и выручки больше, чем у дня 1, у дня 3 — меньше.
Похоже, ходят вместе.

### Отклонения в одну сторону

Опора у каждой величины своя — средняя. Обычный день статьи 12 —
94,77 заказа и 39 157,67 ₽; эта точка — **центр** точек. У дня два
отклонения от опоры, как в статье 16: dx по заказам и dy по выручке.
Заказов и выручки больше обычного — оба плюс, и произведение dx·dy плюс;
оба минус — тоже плюс; знаки разные — минус. Сумма произведений всех
дней с плюсом — величины идут вместе, с минусом — врозь, около нуля —
каждая сама по себе.

Сумма зависит от единиц — в копейках она в сто раз больше, — поэтому её
делят на корень из произведения сумм квадратов:

r = Σ dx·dy / √(Σ dx² · Σ dy²).

Это **корреляция Пирсона**. Руками: три выдуманных дня, 80, 90 и 100
заказов на 35, 37 и 42 тысячи рублей. Центр — 90 заказов и 38 тысяч;
dx — −10, 0, 10, dy — −3, −1, 4. Σ dx·dy = 30 + 0 + 40 = 70, Σ dx² = 200,
Σ dy² = 9 + 1 + 16 = 26, r = 70 / √(200 · 26) = 70 / 72,11 = 0,971.

Это косинус статьи 6: скалярное произведение, делённое на произведение
длин. Только векторы здесь — отклонения dx и dy всех дней, а они бывают
и с минусом, поэтому r — от −1 до 1: 1 — все точки на растущей прямой,
−1 — на падающей, около 0 — связи по прямой нет. Раздели все три суммы
на n: сверху выйдет **ковариация**, среднее произведение отклонений,
а под корнем — дисперсии статьи 16.

### Два прохода

Как σ в статье 16: сначала опора — центр, потом отклонения от него.
Работу считаем операциями: взяли точку для суммы — одна операция.
Считает их поле `operations` в методе `take`, как в статье 16, только
для наблюдения: лямбда меняет поле снаружи — побочное действие.

Центр — две средние за один проход, `teeing` статьи 12:

```java
/** Центр точек: средний x и средний y за один проход — teeing. */
Point centerOf(List<Point> points) {
    return points.stream()
            .map(this::take)
            .collect(teeing(averagingDouble(Point::x), averagingDouble(Point::y), Point::new));
}
```

`Point::new` сводит две средние в точку. Второй проход копит три суммы
сразу. Это состояние, и для него, как в статье 10 «Стримов», честнее
цикл:

```java
/** Суммы произведений отклонений от центра: dx на dy, dx на dx и dy на dy. */
record Sums(double xy, double xx, double yy) {

    /** Корреляция Пирсона: Σ dx·dy / √(Σ dx² · Σ dy²). */
    double correlation() {
        return xy / Math.sqrt(xx * yy);
    }
}

/** Суммы произведений отклонений от центра — второй проход: центр уже известен. */
Sums productSums(List<Point> points, Point center) {
    double xy = 0;
    double xx = 0;
    double yy = 0;
    for (Point each : points) {
        Point point = take(each);
        double dx = point.x() - center.x();                // отклонение x от его средней
        double dy = point.y() - center.y();                // отклонение y от его средней
        xy += dx * dy;
        xx += dx * dx;
        yy += dy * dy;
    }
    return new Sums(xy, xx, yy);
}

/** Корреляция Пирсона: проход 1 — центр, проход 2 — суммы произведений отклонений. */
double pearson(List<Point> points) {
    return productSums(points, centerOf(points)).correlation();
}
```

```java
operations = 0;
double r = pearson(dayPoints);
IO.println("заказы и выручка дня: Пирсон " + threePlaces(r) + ", операций " + operations);
```

```
заказы и выручка дня: Пирсон 0.828, операций 60
```

r = 0,828: заказы и выручка идут вместе, но точки лежат не на одной
прямой — у дней разные средние чеки (статья 12). Операций 60 — по 30
на проход, 2n. `threePlaces` — как `twoPlaces` статьи 12, только три
знака.

⚠️ Если у всех дней поровну заказов, Σ dx² = 0 и r = 0 / 0 — NaN
(статья 11). Проверь суммы квадратов до деления, как σ = 0 в статье 16.

### Связи нет — и связь по построению

Точка гостя — визиты за месяц и средний чек. Визит — это заказ:
генератор даёт гостю не больше одного заказа в день (статья 6).

```java
List<Sales> guests = salesBy(orders, Order::guest);
double visitsAndCheck = pearson(pointsOf(guests, Sales::count, Sales::check));
double visitsAndSpending = pearson(pointsOf(guests, Sales::count, Sales::revenue));
IO.println("гостей " + guests.size() + ": визиты и средний чек " + threePlaces(visitsAndCheck)
        + ", визиты и траты " + threePlaces(visitsAndSpending));
```

```
гостей 294: визиты и средний чек -0.033, визиты и траты 0.946
```

−0,033 — так выглядит «связи нет»: частые гости тратят за визит
не больше и не меньше редких. Генератор выбирает гостю частоту визитов
и любимые позиции независимо. Ровно ноль не выходит: на конечных данных
r независимых величин колеблется около нуля.

Визиты и траты — 0,946. Но открытия тут нет: траты — это визиты,
умноженные на средний чек, а чек от визитов не зависит. Это связь
по построению: одна величина собрана из другой. Выручка дня тоже
собрана из чеков, и 0,828 — не открытие, а мера того, насколько разные
чеки размывают прямую.

⚠️ Корреляция — не причина: она говорит, что величины меняются вместе,
но не почему. Одна может быть собрана из другой, как траты из визитов;
обе могут зависеть от третьей — в жару растут продажи и холодного чая,
и мороженого; бывает и совпадение. Прежде чем сказать «X растит Y»,
спроси, откуда взялись числа.

### Один проход

Как дисперсия в статье 16, суммы произведений отклонений раскрываются:
Σ dx·dy = Σ x·y − Σ x · Σ y / n, так же Σ dx² и Σ dy². Хватит пяти
сумм — x, y, x·y, x², y², — их за один проход собирает `pearsonOnePass`
(код — в «Примере целиком») и в конце вычитает:

```java
// Σ dx·dy = Σ x·y − Σ x · Σ y / n; так же Σ dx² и Σ dy²
return new Sums(sumXY - sumX * sumY / n, sumXX - sumX * sumX / n, sumYY - sumY * sumY / n).correlation();
```

Ниже он же на выручке, к которой прибавили 10ᵏ рублей: отклонения
от прибавки не меняются, и два прохода это видят.

```
за один проход: Пирсон 0.828, операций 30
выручка + 10^9: два прохода 0.828, один проход 0.828
выручка + 10^11: два прохода 0.828, один проход 0.806
выручка + 10^12: два прохода 0.828, один проход 0.285
```

Операций вдвое меньше — 30, n. Но на 10¹¹ ответ сбился до 0,806,
на 10¹² — до 0,285.

⚠️ Формула вычитает почти равные огромные суммы: Σ y² и (Σ y)² / n
совпадают в старших цифрах, и в разности остаётся шум — катастрофическое
сокращение статьи 16. Σ dx² или Σ dy² может выйти нулём или меньше нуля,
и r станет бесконечностью или NaN (пункт 3 «Сделай руками»). Нужен один
проход — бери алгоритм Уэлфорда статьи 16: на каждой точке к сумме
произведений прибавь (x − прежняя средняя x) · (y − новая средняя y).

🔑 Пирсон — согласие отклонений от центра; два прохода — 2n и надёжно.
Высокое r — ещё не причина: спроси, не собрана ли одна величина из другой.

---

## Часть 2. Прямая по точкам

### Метод наименьших квадратов

r говорит, насколько тесно точки жмутся к прямой, но не какая это
прямая. Хозяйке нужны её **наклон** — сколько рублей прибавляет каждый
заказ — и **свободный член**, y прямой при x = 0.

У каждой точки есть отклонение от прямой: выручка дня минус выручка
прямой при тех же заказах. Как в статье 16, отклонения возводят
в квадрат и берут прямую с наименьшей суммой квадратов — это **метод
наименьших квадратов**, а прямая — регрессия выручки по заказам. Ответ
давно выведен: наклон — Σ dx·dy / Σ dx², те же суммы, что у Пирсона,
а прямая проходит через центр. Это как средняя статьи 16: сдвигать прямую
вверх-вниз выгодно, пока отклонения от неё в сумме не ноль.

```java
/** Прямая y = slope · x + intercept: наклон и свободный член. */
record Line(double slope, double intercept) {

    /** y прямой при данном x. */
    double at(double x) {
        return slope * x + intercept;
    }
}

/** Прямая по точкам методом наименьших квадратов: наклон — из тех же сумм, прямая — через центр. */
Line leastSquares(List<Point> points) {
    Point center = centerOf(points);
    Sums sums = productSums(points, center);
    double slope = sums.xy() / sums.xx();
    return new Line(slope, center.y() - slope * center.x());
}
```

Руками на трёх днях: наклон — 70 / 200 = 0,35 тысячи, 350 ₽ за заказ,
свободный член — 38 000 − 350 · 90 = 6500 ₽.

```java
Line line = leastSquares(dayPoints);
IO.println("прямая: наклон " + threePlaces(line.slope()) + " ₽ за заказ, свободный член "
        + threePlaces(line.intercept()) + " ₽");
```

```
прямая: наклон 436.616 ₽ за заказ, свободный член -2218.960 ₽
```

### Что говорит прямая

Каждый лишний заказ — около 436,6 ₽ выручки, рядом со средним чеком
413,20 ₽ статьи 12: выручка собрана из чеков.

Свободный член −2218,96 ₽ — по прямой, день без заказов принёс бы минус
2219 рублей. Смысла в этом нет: прямую провели по дням от 82 до 112
заказов, а ноль — далеко за краем.

⚠️ Не продолжай прямую за края данных: между точками она — прикидка,
за краями — выдумка.

### R²: сколько объясняет прямая

Σ dy² — весь разброс выручки вокруг средней (статья 16); после прямой
остаётся сумма квадратов отклонений от прямой. **Коэффициент
детерминации** R² — доля, которую прямая объяснила: 1 минус второе,
делённое на первое. Его считает `rSquared` (код — в «Примере целиком»):

```java
IO.println("R² " + threePlaces(rSquared(dayPoints, line)) + ", r² " + threePlaces(r * r));
```

```
R² 0.686, r² 0.686
```

Число заказов объясняет 68,6 % разброса выручки дней, остальное —
разные средние чеки. У прямой по наименьшим квадратам с одной величиной
x R² и есть r²: 0,828² = 0,686.

---

## Часть 3. Корреляция Спирмена

### Банкет

Выдумаем 31-й день: офис напротив заказал кофе на конференцию. Заказов
как в обычный день — 95, а выручка — 100 000 ₽, в 2,55 раза больше
средней: 100 000 / 39 157,67.

```java
List<Point> withBanquet = new ArrayList<>(dayPoints);
withBanquet.add(new Point(95, 100_000));
IO.println("с банкетом: Пирсон " + threePlaces(pearson(withBanquet)));
```

```
с банкетом: Пирсон 0.297
```

Один день из 31 — и Пирсон упал с 0,828 до 0,297. Отклонение банкета
по выручке огромно, и в Σ dy² оно идёт в квадрате, а в Σ dx·dy его
умножают на dx — почти ноль: заказов у банкета как обычно. Знаменатель
раздулся, числитель — нет, как выброс раздувал σ в статье 16.

### Пирсон на рангах

Медиане статьи 13 важен порядок, а не расстояние. Так и здесь: заменим
значения рангами — по возрастанию, у наименьшего ранг 1, у равных
средний ранг статьи 14 — и посчитаем Пирсона на рангах. Это
**корреляция Спирмена**. Банкет на рангах — просто самая большая
выручка, ранг 31, будь в нём хоть миллион.

```java
/** Средние ранги по возрастанию: у наименьшего значения ранг 1, у равных — среднее их сквозных номеров. */
double[] averageRanks(double[] values) {
    int[] ascending = IntStream.range(0, values.length).boxed()          // места значений в массиве
            .sorted((a, b) -> {
                comparisons++;
                return Double.compare(values[a], values[b]);
            })
            .mapToInt(place -> place)
            .toArray();
    double[] ranks = new double[values.length];
    int start = 0;                                     // первое место равных в ряду по возрастанию
    while (start < ascending.length) {
        int end = start + 1;
        while (end < ascending.length && same(values[ascending[start]], values[ascending[end]])) {
            end++;
        }
        double average = (start + 1 + end) / 2.0;      // середина сквозных номеров start + 1 … end
        for (int i = start; i < end; i++) {
            ranks[ascending[i]] = average;             // ранг — на место значения в массиве
        }
        start = end;
    }
    return ranks;
}
```

Сортируем места значений в массиве, а не сами значения: ранг надо
записать тому дню, чьё значение. Дальше — проход `rankAll` статьи 14:
равные стоят подряд, средний ранг — середина их сквозных номеров. `same`
считает сравнения в поле `comparisons`. `==` здесь честен: заказы
и рубли — целые, а целые до 2⁵³ `double` хранит точно.

```java
/** Корреляция Спирмена: Пирсон на средних рангах x и средних рангах y. */
double spearman(List<Point> points) {
    double[] xRanks = averageRanks(points.stream().mapToDouble(Point::x).toArray());
    double[] yRanks = averageRanks(points.stream().mapToDouble(Point::y).toArray());
    List<Point> ranked = IntStream.range(0, points.size())
            .mapToObj(i -> new Point(xRanks[i], yRanks[i]))
            .toList();
    return pearson(ranked);
}
```

```java
double[] orderRanks = averageRanks(dayPoints.stream().mapToDouble(Point::x).toArray());
IO.println("ранги заказов, дни 1–5: " + Arrays.toString(Arrays.copyOf(orderRanks, 5)));
IO.println("Спирмен: без банкета " + threePlaces(spearman(dayPoints)) + ", с банкетом "
        + threePlaces(spearman(withBanquet)));
```

```
ранги заказов, дни 1–5: [15.0, 28.0, 7.0, 18.5, 12.0]
Спирмен: без банкета 0.844, с банкетом 0.805
```

У дня 4 — 97 заказов, как у дней 12, 13 и 28: сквозные номера 17–20,
средний ранг (17 + 20) / 2 = 18,5. Без банкета Спирмен — 0,844, рядом
с Пирсоном: точки почти на прямой. С банкетом — 0,805: на рангах это лишь
день, который при обычных заказах продал больше всех.

💡 Спирмен мерит порядок, а не прямую: без ничьих он равен 1, когда
больший x всегда идёт с большим y, — по прямой или по кривой.

🔑 Пирсон — о прямой и чувствует каждый рубль. Спирмен — о порядке,
и выброс для него — один ранг. Разошлись сильно — ищи выброс или кривую.

---

## Часть 4. Цена

Пирсону сравнения не нужны: 2n операций; один проход — n, но
с вычитанием. Спирмен сначала строит ранги: две сортировки, каждая —
порядка n·log₂ n сравнений (статья 13), и два прохода по n − 1
сравнений (статья 14); потом — тот же Пирсон. Мера — сравнения, поле
`comparisons`. `rankCost` считает их (код — в «Примере целиком»)
на гостях месяцев для 300…8000 номеров карт, точки «визиты и траты»,
и на днях года, `orders(42, 300, 365)`:

```
гостей 294: сравнений 4665, 2·n·log₂ n ≈ 4821, Спирмен 0.957
гостей 982: сравнений 18031, 2·n·log₂ n ≈ 19521, Спирмен 0.954
гостей 1950: сравнений 38197, 2·n·log₂ n ≈ 42624, Спирмен 0.953
гостей 3916: сравнений 81325, 2·n·log₂ n ≈ 93476, Спирмен 0.954
гостей 7821: сравнений 170829, 2·n·log₂ n ≈ 202300, Спирмен 0.955
дней 365: сравнений 5984, 2·n·log₂ n ≈ 6214, Спирмен 0.832
```

Из 4665 сравнений на 294 гостях 586 — проходы, 2 · (294 − 1), остальное —
сортировки; прикидку 2·n·log₂ n счёт не превысил (статья 13). Со второй
строки гостей от строки к строке почти вдвое больше, сравнений — в 2,1
раза: так растёт n·log₂ n. Пирсону на 7821 гостях хватает 2n = 15 642
операций, а ранги Спирмена стоят ещё 170 829 сравнений.

🔑 Пирсон — 2n операций, ни одного сравнения. Спирмен добавляет две
сортировки, порядка n·log₂ n: за устойчивость к выбросам платят
сортировкой.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему у дня, где заказов и выручки больше обычного, dx·dy
   положительно? Зачем сумму произведений делят на √(Σ dx² · Σ dy²)?
2. Три дня: 80, 90 и 100 заказов на 36, 38 и 40 тысяч. Чему равен r?
   А если выручка — 40, 38 и 36 тысяч?
3. Почему визиты и средний чек гостя дают −0,033, а визиты и траты —
   0,946? Что нового узнала хозяйка из числа 0,946?
4. Почему на выручке, к которой прибавили 10¹², один проход даёт 0,285,
   а два прохода — 0,828? Как считать за один проход надёжно?
5. Что значат наклон 436,6 ₽ и свободный член −2219 ₽? Почему второму
   верить нельзя?
6. Что мерит R²? Почему у прямой по заказам дня он совпал с r²?
7. Найди средние ранги по возрастанию значений 5, 7, 7, 9 и 3. Как
   из рангов получить корреляцию Спирмена?
8. Почему банкет уронил Пирсона до 0,297, а Спирмена — только до 0,805?
   Что Спирмен делает сверх Пирсона и сколько это стоит?

---

## Реши в кузнице

Задачи на связь двух величин — в кузнице Stream Forge на платформе
Hammerhall, на странах мира и рейсах:

* [`WldMind0096`](https://hammerhall.io/forge/stream-forge/task/WldMind0096) · по подписке;
* [`AirMind0029`](https://hammerhall.io/forge/stream-forge/task/AirMind0029) · по подписке;
* [`AirMind0030`](https://hammerhall.io/forge/stream-forge/task/AirMind0030) · по подписке;
* [`WldMind0079`](https://hammerhall.io/forge/stream-forge/task/WldMind0079) · по подписке.

## Что дальше

Это последняя статья цикла В «Опора и отклонение». В нём о дне и госте
судили по опоре, а не по соседу: среднее, медиана, ранг, доля, разброс,
концентрация, исключение по одному и, наконец, связь двух величин.
Следующий цикл — «Соединения»: как свести две таблицы (hash join,
полу- и анти-соединение) и кто есть кто, когда у гостя появится
не только номер карты, но и имя.

## Первоисточники

* [Class Collectors — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html) —
  `teeing`, `averagingDouble`.
* *NIST/SEMATECH e-Handbook of Statistical Methods*,
  [4.1.4.1 Linear Least Squares Regression](https://itl.nist.gov/div898/handbook/pmd/section1/pmd141.htm) —
  метод наименьших квадратов.
* NIST Dataplot, [Correlation](https://itl.nist.gov/div898/software/dataplot/refman2/auxillar/correlat.htm) —
  мера линейной связи; [Rank Correlation Independence Test](https://itl.nist.gov/div898/software/dataplot/refman1/auxillar/rankcorr.htm) —
  Спирмен: Пирсон на рангах, у равных — средние ранги.
* C. Spearman. [The Proof and Measurement of Association between Two Things](https://doi.org/10.1093/ije/dyq191),
  1904 — ранговая корреляция; перепечатка — *International Journal
  of Epidemiology*, 2010.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу из статьи 12,
печать чисел, точки, счётчик операций, центр и суммы отклонений, Пирсон
за два прохода и за один, прямая и R², счётчик сравнений, средние ранги,
Спирмен и замер его цены. Методы и `main` — без класса вокруг: в Java 25
такой файл сам становится классом, а `void main()` без `public static`
и без параметров — точкой входа. Сохрани файл как `Coffee.java`
и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: в конце он строит месяцы
до 8000 карт и год. Если вместо русских букв в выводе вопросы или
кракозябры, запусти с явной кодировкой — аргументы в кавычках, так их
поймёт и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 19 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Random;
import java.util.TreeMap;
import java.util.function.Function;
import java.util.function.ToDoubleFunction;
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

/** Продажи группы заказов: ключ (день или номер карты гостя), выручка в рублях, число заказов. */
record Sales(int key, int revenue, int count) {

    /** Средний чек группы: выручка, делённая на число заказов. */
    double check() {
        return (double) revenue / count;
    }
}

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

/** Число для печати: три знака после точки. Locale.ROOT — точка на любом компьютере, как в статье 5. */
String threePlaces(double x) {
    return String.format(Locale.ROOT, "%.3f", x);
}

/** Точка на плоскости: x и y — две величины одной группы, например заказы и выручка дня. */
record Point(double x, double y) {}

/** Точки групп: каждая группа — точка, её x и y дают функции x и y. */
List<Point> pointsOf(List<Sales> groups, ToDoubleFunction<Sales> x, ToDoubleFunction<Sales> y) {
    return groups.stream()
            .map(group -> new Point(x.applyAsDouble(group), y.applyAsDouble(group)))
            .toList();
}

long operations = 0;   // сколько раз взяли точку — для суммы; только для наблюдения

/** Точка — для сумм прохода. Вызов — одна операция. */
Point take(Point point) {
    operations++;
    return point;
}

/** Центр точек: средний x и средний y за один проход — teeing. */
Point centerOf(List<Point> points) {
    return points.stream()
            .map(this::take)
            .collect(teeing(averagingDouble(Point::x), averagingDouble(Point::y), Point::new));
}

/** Суммы произведений отклонений от центра: dx на dy, dx на dx и dy на dy. */
record Sums(double xy, double xx, double yy) {

    /** Корреляция Пирсона: Σ dx·dy / √(Σ dx² · Σ dy²). */
    double correlation() {
        return xy / Math.sqrt(xx * yy);
    }
}

/** Суммы произведений отклонений от центра — второй проход: центр уже известен. */
Sums productSums(List<Point> points, Point center) {
    double xy = 0;
    double xx = 0;
    double yy = 0;
    for (Point each : points) {
        Point point = take(each);
        double dx = point.x() - center.x();                // отклонение x от его средней
        double dy = point.y() - center.y();                // отклонение y от его средней
        xy += dx * dy;
        xx += dx * dx;
        yy += dy * dy;
    }
    return new Sums(xy, xx, yy);
}

/** Корреляция Пирсона: проход 1 — центр, проход 2 — суммы произведений отклонений. */
double pearson(List<Point> points) {
    return productSums(points, centerOf(points)).correlation();
}

/** Пирсон за один проход: суммы x, y, x·y, x², y² — и вычитание в конце. */
double pearsonOnePass(List<Point> points) {
    int n = points.size();
    double sumX = 0;
    double sumY = 0;
    double sumXY = 0;
    double sumXX = 0;
    double sumYY = 0;
    for (Point each : points) {
        Point point = take(each);
        sumX += point.x();
        sumY += point.y();
        sumXY += point.x() * point.y();
        sumXX += point.x() * point.x();
        sumYY += point.y() * point.y();
    }
    // Σ dx·dy = Σ x·y − Σ x · Σ y / n; так же Σ dx² и Σ dy²
    return new Sums(sumXY - sumX * sumY / n, sumXX - sumX * sumX / n, sumYY - sumY * sumY / n).correlation();
}

/** Прямая y = slope · x + intercept: наклон и свободный член. */
record Line(double slope, double intercept) {

    /** y прямой при данном x. */
    double at(double x) {
        return slope * x + intercept;
    }
}

/** Прямая по точкам методом наименьших квадратов: наклон — из тех же сумм, прямая — через центр. */
Line leastSquares(List<Point> points) {
    Point center = centerOf(points);
    Sums sums = productSums(points, center);
    double slope = sums.xy() / sums.xx();
    return new Line(slope, center.y() - slope * center.x());
}

/** R²: какую долю суммы квадратов отклонений y от средней объясняет прямая. */
double rSquared(List<Point> points, Line line) {
    double meanY = centerOf(points).y();
    double fromLine = points.stream()
            .mapToDouble(point -> point.y() - line.at(point.x()))     // отклонение от прямой
            .map(offLine -> offLine * offLine)
            .sum();
    double fromMean = points.stream()
            .mapToDouble(point -> point.y() - meanY)
            .map(dy -> dy * dy)
            .sum();
    return 1 - fromLine / fromMean;
}

long comparisons = 0;   // сколько раз сравнили два значения — только для наблюдения

/** Поровну ли значения a и b. Вызов — одно сравнение. */
boolean same(double a, double b) {
    comparisons++;
    return a == b;
}

/** Средние ранги по возрастанию: у наименьшего значения ранг 1, у равных — среднее их сквозных номеров. */
double[] averageRanks(double[] values) {
    int[] ascending = IntStream.range(0, values.length).boxed()          // места значений в массиве
            .sorted((a, b) -> {
                comparisons++;
                return Double.compare(values[a], values[b]);
            })
            .mapToInt(place -> place)
            .toArray();
    double[] ranks = new double[values.length];
    int start = 0;                                     // первое место равных в ряду по возрастанию
    while (start < ascending.length) {
        int end = start + 1;
        while (end < ascending.length && same(values[ascending[start]], values[ascending[end]])) {
            end++;
        }
        double average = (start + 1 + end) / 2.0;      // середина сквозных номеров start + 1 … end
        for (int i = start; i < end; i++) {
            ranks[ascending[i]] = average;             // ранг — на место значения в массиве
        }
        start = end;
    }
    return ranks;
}

/** Корреляция Спирмена: Пирсон на средних рангах x и средних рангах y. */
double spearman(List<Point> points) {
    double[] xRanks = averageRanks(points.stream().mapToDouble(Point::x).toArray());
    double[] yRanks = averageRanks(points.stream().mapToDouble(Point::y).toArray());
    List<Point> ranked = IntStream.range(0, points.size())
            .mapToObj(i -> new Point(xRanks[i], yRanks[i]))
            .toList();
    return pearson(ranked);
}

/** Цена Спирмена: сколько сравнений стоят ранги x и y; рядом — прикидка 2·n·log₂ n. */
void rankCost(String label, List<Point> points) {
    comparisons = 0;
    double rankCorrelation = spearman(points);
    int n = points.size();
    IO.println(label + " " + n + ": сравнений " + comparisons + ", 2·n·log₂ n ≈ "
            + Math.round(2 * n * Math.log(n) / Math.log(2)) + ", Спирмен " + threePlaces(rankCorrelation));
}

void main() {
    List<Order> orders = orders(42, 300, 30);

    // 1. Дни — точки: x — заказы дня, y — выручка дня
    List<Sales> days = salesBy(orders, Order::day);
    List<Point> dayPoints = pointsOf(days, Sales::count, Sales::revenue);
    IO.println("дней " + dayPoints.size() + ", первые три: " + dayPoints.subList(0, 3));

    // 2. Пирсон двумя проходами: центр, потом суммы отклонений
    operations = 0;
    double r = pearson(dayPoints);
    IO.println("заказы и выручка дня: Пирсон " + threePlaces(r) + ", операций " + operations);

    // 3. Гости: визиты и средний чек, визиты и траты
    List<Sales> guests = salesBy(orders, Order::guest);
    double visitsAndCheck = pearson(pointsOf(guests, Sales::count, Sales::check));
    double visitsAndSpending = pearson(pointsOf(guests, Sales::count, Sales::revenue));
    IO.println("гостей " + guests.size() + ": визиты и средний чек " + threePlaces(visitsAndCheck)
            + ", визиты и траты " + threePlaces(visitsAndSpending));

    // 4. Пирсон за один проход — и он же, когда к выручке каждого дня прибавили 10^k рублей
    operations = 0;
    double rOnePass = pearsonOnePass(dayPoints);
    IO.println("за один проход: Пирсон " + threePlaces(rOnePass) + ", операций " + operations);
    for (int k : List.of(9, 11, 12)) {
        double shift = Math.pow(10, k);
        List<Point> shifted = dayPoints.stream()
                .map(point -> new Point(point.x(), point.y() + shift))
                .toList();
        IO.println("выручка + 10^" + k + ": два прохода " + threePlaces(pearson(shifted))
                + ", один проход " + threePlaces(pearsonOnePass(shifted)));
    }

    // 5. Прямая по точкам: наклон, свободный член, R²
    Line line = leastSquares(dayPoints);
    IO.println("прямая: наклон " + threePlaces(line.slope()) + " ₽ за заказ, свободный член "
            + threePlaces(line.intercept()) + " ₽");
    IO.println("R² " + threePlaces(rSquared(dayPoints, line)) + ", r² " + threePlaces(r * r));

    // 6. Выдуманный день-выброс: заказов как обычно, выручка — банкет
    List<Point> withBanquet = new ArrayList<>(dayPoints);
    withBanquet.add(new Point(95, 100_000));
    IO.println("с банкетом: Пирсон " + threePlaces(pearson(withBanquet)));

    // 7. Спирмен: Пирсон на средних рангах
    double[] orderRanks = averageRanks(dayPoints.stream().mapToDouble(Point::x).toArray());
    IO.println("ранги заказов, дни 1–5: " + Arrays.toString(Arrays.copyOf(orderRanks, 5)));
    IO.println("Спирмен: без банкета " + threePlaces(spearman(dayPoints)) + ", с банкетом "
            + threePlaces(spearman(withBanquet)));

    // 8. Цена Спирмена: гости месяцев от 300 до 8000 номеров карт и дни года
    for (int cards : List.of(300, 1000, 2000, 4000, 8000)) {
        List<Sales> many = salesBy(orders(42, cards, 30), Order::guest);
        rankCost("гостей", pointsOf(many, Sales::count, Sales::revenue));
    }
    List<Sales> yearDays = salesBy(orders(42, 300, 365), Order::day);
    rankCost("дней", pointsOf(yearDays, Sales::count, Sales::revenue));
}
```

Сделай руками:

1. Запусти файл. Найди строки `заказы и выручка дня: Пирсон 0.828, операций 60`,
   `Спирмен: без банкета 0.844, с банкетом 0.805` и последнюю,
   `дней 365: сравнений 5984, 2·n·log₂ n ≈ 6214, Спирмен 0.832`.
   Остальное тоже совпадёт до символа.
2. В блоке `// 6.` замени `100_000` на `1_000_000` — банкет на миллион.
   Выйдет `с банкетом: Пирсон 0.025`, а Спирмен с банкетом — те же `0.805`:
   у миллиона тот же ранг 31, что у ста тысяч. Верни как было.
3. В блоке `// 4.` замени `new Point(point.x(), point.y() + shift)`
   на `new Point(point.x() + shift, point.y() + shift)` — прибавка и к заказам,
   а в список степеней допиши 10: `List.of(9, 10, 11, 12)`. Два прохода
   по-прежнему дадут `0.828`. Один проход даст `0.553` на 10⁹, `Infinity`
   на 10¹⁰ и `NaN` дальше. Разброс заказов рядом с прибавкой крошечный:
   на 10¹⁰ Σ dx² вышла ровно нулём, на 10¹¹ — меньше нуля, а Σ dx·dy — нулём,
   на 10¹² нули обе — 0 / 0. Верни как было.
4. В методе `averageRanks` замени `(start + 1 + end) / 2.0` на `start + 1` —
   равным спортивный ранг статьи 14 вместо среднего. Ранги дней 4 и 5 станут
   `17.0` и `11.0`, строка Спирмена — `без банкета 0.849, с банкетом 0.809`:
   ранги равных съехали вниз, и ответ изменился. Сравнений в строках цены
   столько же. Верни как было.
5. В блоке `// 5.` после строки с `R²` добавь две строки:

   ```java
   Line back = leastSquares(pointsOf(days, Sales::revenue, Sales::count));
   IO.println(back + "; наклоны перемножить: " + threePlaces(back.slope() * line.slope()));
   ```

   Выйдет `Line[slope=0.0015712184749293392, intercept=33.24141736487525]; наклоны перемножить: 0.686`.
   Это прямая заказов по выручке: около 1,57 заказа на тысячу рублей.
   Первую она не повторяет — 1 / 0,0015712 ≈ 636 ₽ за заказ, а не 436,6:
   теперь в квадрат возводят отклонения по заказам. Корреляция у двух прямых
   одна, а произведение наклонов — r². Убери строки.
6. В первой строке `main` замени `orders(42, 300, 30)` на `orders(42, 300, 365)` —
   год. Найди строки `заказы и выручка дня: Пирсон 0.838, операций 730`
   и `за один проход: Пирсон 0.838, операций 365`: дней в 12,2 раза больше,
   и операций во столько же. Один проход на 10¹¹ ошибся вверх — `0.912`.
   Прямая года — `наклон 389.078 ₽ за заказ, свободный член 1384.743 ₽`:
   ряд другой — и прямая другая. Верни месяц.
7. В блоке `// 1.` замени `Sales::count` на `group -> 95` — у всех дней поровну
   заказов. Пирсон, прямая, R² и Спирмен станут `NaN`: Σ dx² = 0, делить
   не на что. Ранги заказов — все `15.5`: тридцать равных делят сквозные
   номера 1–30. Верни `Sales::count`.
8. В блоке `// 8.` допиши в список 16000. Появится строка
   `гостей 15660: сравнений 356063, 2·n·log₂ n ≈ 436438, Спирмен 0.955`:
   гостей почти ровно вдвое больше — сравнений в 2,08 раза. Верни как было.
