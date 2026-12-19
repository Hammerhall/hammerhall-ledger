# Числа без сюрпризов: проценты, округление, `double`

> «Опора и отклонение» · статья 11 · читать минут 20
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из
> [статьи 8 «Стримов»](https://hammerhall.io/ledger/streams/8-number-streams) помнишь
> `mapToLong`, переполнение `int` и `Math.addExact`; из
> [статьи 5](https://hammerhall.io/ledger/algorithms/5-jaccard) — `(double)` до деления и NaN.
>
> **Что будет.** Почему `a / b * 100` даёт ноль и почему доли,
> округлённые по одной, дают 98 или 102 %; как сравнить долю с порогом
> без деления; чем `Math.round` отличается от `HALF_UP` и `HALF_EVEN`;
> как считать средний чек с копейками; почему сумма `double` зависит
> от порядка; что делает деление на ноль; чем платят за точность.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем считать аккуратно

В цикле «Порядок и соседи» о дне судили по соседу. В этом цикле судят
по одной величине на всех: средней выручке дня, медиане чека, доле
позиции. Почти каждую такую величину получают делением: доля — часть,
делённая на целое, среднее — сумма, делённая на число. Поэтому цикл
начинается с чисел: деление, округление и сравнение без дробей
понадобятся уже в статье 12.

Хозяйка «Наковальни» сдаёт бухгалтеру отчёт за месяц: доли позиций
в выручке, средний чек с копейками и во что обошёлся бы кешбэк — 3 %
каждого чека обратно на карту гостя. Бухгалтер строг: доли дают 100 %,
суммы сходятся до копейки. Данные — тот же месяц: `orders(42, 300, 30)`,
2843 заказа, выручка 1 174 730 ₽.

---

## Часть 1. Проценты

### Сначала умножь

Выручку позиций собирает `groupingBy` по названию после `flatMap`
по позициям заказов:

```java
/** Выручка каждой позиции: название → рубли, по алфавиту. */
Map<String, Integer> revenueByItem(List<Order> orders) {
    return orders.stream()
            .flatMap(order -> order.items().stream())
            .collect(groupingBy(Item::name, TreeMap::new, summingInt(item -> item.price() * item.qty())));
}
```

Доля в процентах — часть, делённая на целое, умноженная на 100.
Порядок действий решает всё:

```java
Map<String, Integer> byItem = revenueByItem(orders);
int latte = byItem.get("латте");
IO.println("латте " + latte + " из " + revenue + ": a / b * 100 = " + latte / revenue * 100
        + ", a * 100 / b = " + latte * 100 / revenue + ", дробью " + latte * 100.0 / revenue);
```

```
латте 127000 из 1174730: a / b * 100 = 0, a * 100 / b = 10, дробью 10.810994866905586
```

`revenue` — выручка месяца, `long` из `mapToLong`. `latte / revenue` —
деление целых, и дробь отбрасывается до умножения: 0,108… становится
нулём. Ноль выйдет у любой позиции — часть меньше целого.
`latte * 100 / revenue` сначала умножает, и дробь пропадает только
в конце: 10,81 → 10. С `100.0` всё выражение дробное. Умножение первым
растит число: где числа большие, пиши `100L` — счёт пойдёт в `long`.

### Каждая доля — сама по себе

Доли всех 12 позиций, каждая округлена `Math.round` до целого процента:

```java
/** Доли частей в целых процентах: каждая округлена сама по себе. */
Map<String, Long> roundedPercents(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    return parts.keySet().stream()
            .collect(toMap(position -> position, position -> Math.round(parts.get(position) * 100.0 / whole),
                    (a, b) -> a, TreeMap::new));
}
```

`toMap` с четырьмя аргументами — как в
[статье 5 «Стримов»](https://hammerhall.io/ledger/streams/5-grouping): `TreeMap` держит
позиции по алфавиту. `sumOf` складывает проценты, `downSum` — доли,
округлённые вниз; их код — в «Примере целиком». Те же доли по дням,
`byDay` — заказы по дням:

```java
List<Long> daySums = byDay.values().stream()
        .map(dayOrders -> sumOf(roundedPercents(revenueByItem(dayOrders))))
        .toList();
```

В выводе — месяц (доли вниз и с `Math.round`), дни и недели статьи 9;
пятая неделя — неполная, два дня:

```
вниз — сумма 92
Math.round: {американо=6, какао=7, капучино=8, круассан=8, латте=11, матча=12, раф=11, сырник=7, чай=5, чизкейк=11, эклер=8, эспрессо=6}, сумма 100
дни 1–30: [99, 100, 100, 99, 100, 100, 102, 99, 100, 100, 100, 100, 99, 98, 102, 101, 100, 100, 99, 99, 100, 100, 101, 99, 101, 100, 99, 99, 98, 100]
не 100 — 16 дней из 30
{неделя 1=24, неделя 2=23, неделя 3=24, неделя 4=23, неделя 5=7}, сумма 101
```

Вниз двенадцать долей потеряли 8 процентов. `Math.round` округляет
к ближайшему, и у месяца вышло ровно 100. Это везение, а не закон:
у 16 дней из 30 сумма другая — от 98 (дни 14 и 29) до 102 (дни 7 и 15),
у недель — 101. Каждая доля ошибается до половины процента в свою
сторону, и ошибки складываются.

Честных выходов два. Печатать как есть с подписью «сумма может
отличаться от 100 % из-за округления». Или раздать проценты так, чтобы
вышло ровно 100.

### Метод наибольших остатков

**Метод наибольших остатков**: все доли округлить вниз, а недостающие
до 100 проценты раздать по одному тем, у кого отброшенная дробь больше.
Так делят места в парламенте по голосам: каждой партии — целое число
мест, а в сумме ровно столько, сколько мест есть.

```java
/** Доли в целых процентах с суммой ровно 100: метод наибольших остатков. */
Map<String, Long> fairPercents(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    Comparator<String> byRemainder = Comparator.comparingLong(position -> parts.get(position) * 100L % whole);
    Set<String> plusOne = parts.keySet().stream()
            .sorted(byRemainder.reversed())                    // больший остаток — раньше
            .limit(100 - downSum(parts))                       // сколько процентов не хватает до 100
            .collect(toSet());
    return parts.keySet().stream()
            .collect(toMap(position -> position,
                    position -> parts.get(position) * 100L / whole + (plusOne.contains(position) ? 1 : 0),
                    (a, b) -> a, TreeMap::new));
}
```

`part * 100L / whole` — процент вниз, `part * 100L % whole` — остаток,
который отбросило деление. Знаменатель у всех один, и остатки сравнивают
как целые, без дробей. `limit` берёт столько позиций, сколько процентов
не хватает. Равные остатки идут в порядке ключей: сортировка
устойчивая, а у `TreeMap` ключи по алфавиту. Это правило ничьей
(статья 3).

День 14, где округление дало 98:

```
день 14 точно: {американо=6.29, какао=8.39, капучино=6.52, круассан=5.33, латте=9.26, матча=12.44, раф=10.74, сырник=8.29, чай=5.04, чизкейк=13.43, эклер=7.97, эспрессо=6.29}; вниз — сумма 95
Math.round: {американо=6, какао=8, капучино=7, круассан=5, латте=9, матча=12, раф=11, сырник=8, чай=5, чизкейк=13, эклер=8, эспрессо=6}, сумма 98
остатки:    {американо=6, какао=8, капучино=7, круассан=5, латте=9, матча=13, раф=11, сырник=8, чай=5, чизкейк=14, эклер=8, эспрессо=6}, сумма 100
```

Вниз — 95, не хватает пяти. Больше всех отброшено у эклера (7,97 —
дробь 0,97), рафа (0,74), капучино (0,52), матчи (0,44) и чизкейка
(0,43). `Math.round` поднял только первые три: у матчи и чизкейка дробь
меньше половины. Метод поднял всех пятерых. Каждая доля — по-прежнему
своё число вниз или вверх, не дальше.

🔑 Доли, округлённые по одной, не обязаны давать 100 %. Нужно ровно
100 — раздай остаток; не нужно — подпиши, что сумма может отличаться.

### Порог — без деления

В [статье 10](https://hammerhall.io/ledger/algorithms/10-first-seen) день, к которому
кофейня увидела 90 % гостей, искали сравнением
`size * 100 >= total * percent` — без дробей. Зачем, видно на дне 20:
84 гостя из 300 владельцев карт — ровно 28 %. Больше ли это 28 %? Нет:
ровно — не больше. Порог взят на границе нарочно: ошибки живут там.

```java
long day20 = byDay.get(20).size();                 // гость заходит не больше раза в день
int cards = 300;
double share = (double) day20 / cards * 100;
IO.println("день 20: " + day20 + " из " + cards + ", (double) a / b * 100 = " + share);
IO.println("больше 28 %? дробью " + (share > 28) + ", без деления " + (day20 * 100 > 28 * cards));
IO.println("ровно p %, а дробью не p: " + IntStream.rangeClosed(1, 99)
        .filter(p -> (double) p / 100 * 100 != p).boxed().toList());
```

```
день 20: 84 из 300, (double) a / b * 100 = 28.000000000000004
больше 28 %? дробью true, без деления false
ровно p %, а дробью не p: [7, 14, 28, 29, 55, 56, 57, 58]
```

`double` хранит двоичную дробь, а 0,1 и 0,28 в двоичной записи
бесконечны, как 1/3 в десятичной, — точно их не записать. Деление даёт
ближайшее к 0,28 число, умножение на 100 округляет ещё раз — и выходит
чуть больше 28. Без деления: a / b > p / 100 — то же, что a · 100 > p · b,
если b больше нуля, а целые точны. Последняя строка проверяет все ровные
доли от 1 до 99 %: у 84 / 300 и 28 / 100 точное частное одно — значит,
и `double` одно. Дробью не p — восемь порогов: у 7, 14, 28, 55 и 56
чуть больше p, и врёт `>`; у 29, 57 и 58 чуть меньше, и врёт `>=`.
При b = 0 доли нет — об этом в части 3.

---

## Часть 2. Округление и копейки

### Ровная половина

Правила округления к ближайшему расходятся только на ровной половине.
В данных она есть: гость 82 оставил 9170 ₽ за 20 чеков — средний чек
458,5 ₽. Чеки гостя считает `checksOf` — запись `Checks(count, sum)`,
код в «Примере целиком».

**`BigDecimal`** — десятичное число любой длины; он есть в JDK, пакет
`java.math`. Хранит целое без точки и число знаков после точки:
7,50 — это 750 и два знака, а 0,1 — ровно 0,1. Правило округления
задаёт **`RoundingMode`**:

```java
/** Средний чек в целых рублях: BigDecimal делит точно и округляет один раз по правилу mode. */
BigDecimal averageRubles(long sum, long count, RoundingMode mode) {
    return BigDecimal.valueOf(sum).divide(BigDecimal.valueOf(count), 0, mode);
}
```

`divide(делитель, 0, mode)` — частное с нулём знаков после точки,
округлённое по правилу `mode`. Рядом — `Math.round` от `double`:

```java
Checks guest82 = checksOf(orders, 82);
IO.println("гость 82: " + guest82);
long count = guest82.count();
for (long amount : List.of(guest82.sum(), -guest82.sum())) {
    double average = (double) amount / count;
    IO.println("  " + average + ": HALF_UP " + averageRubles(amount, count, RoundingMode.HALF_UP)
            + ", HALF_EVEN " + averageRubles(amount, count, RoundingMode.HALF_EVEN)
            + ", Math.round " + Math.round(average));
}
```

```
гость 82: Checks[count=20, sum=9170]
  458.5: HALF_UP 459, HALF_EVEN 458, Math.round 459
  -458.5: HALF_UP -459, HALF_EVEN -458, Math.round -458
```

`HALF_UP` — правило, «которому учат в школе», так и сказано
в документации: половина — от нуля, 459 и −459. `HALF_EVEN` отдаёт
половину чётному соседу: 458. `Math.round` ничью отдаёт «к плюс
бесконечности», вверх по числовой оси: 459, но −458. С `HALF_UP`
он совпадает только на положительных, а отрицательные половины
бывают: возвраты, разница с прошлым месяцем.

Зачем `HALF_EVEN`? `HALF_UP` каждую половину уводит от нуля, и сумма
многих округлённых чисел уплывает. `HALF_EVEN` отдаёт половину чётному
соседу — в среднем через раз — и, по документации, «статистически
минимизирует накопленную ошибку»; его ещё зовут «банковским».

🔑 Правило округления — часть вопроса, как правило ничьей. Назови его
в коде через `RoundingMode`, а не полагайся на `Math.round`.

### Средний чек с копейками

```java
long checkCount = orders.size();
long kopecks = (revenue * 100 + checkCount / 2) / checkCount;      // от полкопейки — вверх
BigDecimal twoDigits = BigDecimal.valueOf(revenue)
        .divide(BigDecimal.valueOf(checkCount), 2, RoundingMode.HALF_UP);
IO.println("средний чек: целые " + revenue / checkCount + ", double " + (double) revenue / checkCount
        + ", копеек " + kopecks + " → " + rubles(kopecks) + ", BigDecimal " + twoDigits);
```

```
средний чек: целые 413, double 413.20084417868446, копеек 41320 → 413,20 ₽, BigDecimal 413.20
```

Целое деление потеряло копейки, у `double` лишние знаки. Копейки — целое:
1 174 730 ₽ — это 117 473 000 коп., делим на 2843 чека. Деление целых
отбросило бы дробь, поэтому сначала прибавляем половину делителя: дробь
от половины и выше перейдёт в следующую копейку. Руками: 7 коп. на 2 чека
— 3,5, и (7 + 1) / 2 = 4; 4 коп. на 3 чека — 1,33, и (4 + 1) / 3 = 1.
Это `HALF_UP` для чисел от нуля и больше, без `double`. Рубли с копейками —
только при печати: `rubles` делит копейки на 100 и печатает остаток
двумя цифрами. `BigDecimal` с двумя знаками даёт то же.

⚠️ `divide` без числа знаков и правила на этом чеке упадёт:
1 174 730 / 2843 — бесконечная дробь, точно её не записать (пункт 4
«Сделай руками»).

---

## Часть 3. `double` и ноль

### Порядок сложения

Кешбэк 3 % с чека 250 ₽ — 7,50 ₽. `cashback` даёт его для каждого
чека в рублях, `double`: `order.total() * 3 / 100.0`. Точно — в копейках,
`long`: 3 % от X ₽ — это X · 3 коп., 250 · 3 = 750. Сложим `double` двумя
циклами `sum += …`: с первого чека и с последнего.

```java
double[] cashbacks = cashback(orders);
double forward = sumForward(cashbacks);
double backward = sumBackward(cashbacks);
IO.println("кешбэк: с первого чека " + forward + ", с последнего " + backward
        + ", точно " + rubles(cashbackKopecks(orders)));
boolean close = Math.abs(forward - backward) < 0.005;      // допуск — полкопейки
IO.println("равны? == " + (forward == backward) + ", с допуском " + close);
```

```
кешбэк: с первого чека 35241.89999999997, с последнего 35241.899999999914, точно 35241,90 ₽
равны? == false, с допуском true
```

Числа те же, порядок другой — и сумма другая, и обе не 35 241,90.
`double` хранит от 15 до 17 значащих цифр, и каждое `+=` округляет
результат до ближайшего числа, которое есть в `double`. Куда округлится,
зависит от накопленного: другой порядок — другие округления.

### Допуск

Вычисленные `double` через `==` не сравнивают (статья 6). Сравнивают
с **допуском**: числа равны, если разошлись меньше чем на него,
`Math.abs(a - b) < допуск`. Допуск выбирают по смыслу. Деньги считают
до копейки, и полкопейки, 0,005 ₽, заведомо меньше любой настоящей
разницы двух сумм.

### Деление на ноль

Гость 96 не пришёл ни разу: 0 чеков на 0 ₽, и его средний чек — ноль,
делённый на ноль. В статье 5 так вышел NaN у Жаккара; здесь — вся
картина:

```java
Checks guest96 = checksOf(orders, 96);
Checks guest17 = checksOf(orders, 17);
IO.println("гость 96: " + guest96 + ", гость 17: " + guest17);
double average96 = (double) guest96.sum() / guest96.count();
double ratio = (double) guest17.sum() / guest96.sum();     // во сколько раз 17-й потратил больше
IO.println("double: средний " + average96 + ", 17 к 96 " + ratio);
IO.println("Math.round: " + Math.round(average96) + " и " + Math.round(ratio)
        + "; isFinite: " + Double.isFinite(average96) + " и " + Double.isFinite(ratio));
```

```
гость 96: Checks[count=0, sum=0], гость 17: Checks[count=10, sum=2950]
double: средний NaN, 17 к 96 Infinity
Math.round: 0 и 9223372036854775807; isFinite: false и false
```

Целые на ноль не делятся: `/` и `%` бросают `ArithmeticException`,
как в статье 5, — ошибку видно сразу. `double` не бросает: 0 / 0 — NaN,
2950 / 0 — `Infinity`, **бесконечность**: значение `double` больше
любого конечного.

Дальше хуже. `Math.round(NaN)` — 0, так обещает документация: средний
чек гостя без заказов стал «0 ₽» — ноль, которого не было.
`Math.round(Infinity)` — `Long.MAX_VALUE`. В отчёте — тихая неправда.
`Double.isFinite` даёт `false` для NaN и бесконечностей: проверяй
до округления.

🔑 Видишь деление — реши, что значит ноль в знаменателе, и проверь его
до деления. У гостя без заказов среднего чека нет, как нет `average()`
у пустого стрима в статье 8 «Стримов».

---

## Часть 4. Цена: точность и стоимость

### Ошибка растёт с числом чеков

Слагаемых у всех способов поровну — по одному на чек. Мера точности —
ошибка суммы: на сколько рублей кешбэк в `double` отличается
от точного.

Метод `precision` (код — в «Примере целиком») складывает кешбэк циклом
`sumForward`, стримом `Arrays.stream(cashbacks).sum()` и через `BigDecimal`.
Ошибку он считает точно: `new BigDecimal(x)` — ровно то число, что
лежит в `double`. Поэтому деньги в `BigDecimal` переводят не из `double`,
а из копеек: `BigDecimal.valueOf(kopecks, 2)`.

```java
for (int n : List.of(300, 1000, 2000, 4000, 8000)) {
    precision("месяц, " + n + " карт", orders(42, n, 30));
}
List<Order> year = orders(42, 300, 365);
precision("год, 300 карт", year);
```

```
месяц, 300 карт: чеков 2843, ошибка: цикл -2.8e-11, стрим 1.5e-12; BigDecimal = long: true
месяц, 1000 карт: чеков 9834, ошибка: цикл 8.9e-10, стрим 0.0e+00; BigDecimal = long: true
месяц, 2000 карт: чеков 19568, ошибка: цикл 9.7e-09, стрим 0.0e+00; BigDecimal = long: true
месяц, 4000 карт: чеков 38969, ошибка: цикл -1.5e-08, стрим 1.2e-11; BigDecimal = long: true
месяц, 8000 карт: чеков 78239, ошибка: цикл -1.8e-07, стрим 0.0e+00; BigDecimal = long: true
год, 300 карт: чеков 34255, ошибка: цикл -4.4e-09, стрим -1.2e-11; BigDecimal = long: true
```

`-2.8e-11` — это −2,8·10⁻¹¹ ₽. От месяца к году чеков в 12 с лишним
раз больше, а ошибка цикла — почти в 160 раз. С гостями так же:
на 8000 картах чеков в 27,5 раза больше, ошибка — в 6400 с лишним раз.
Растёт и сама сумма, а значащих цифр у `double` столько же: чем больше
накоплено, тем грубее последняя цифра и тем больше теряет каждое
сложение. Рост неровный: ошибки иногда гасят друг друга. До копейки
далеко: 1,8·10⁻⁷ ₽ — это 0,000018 копейки. Но `==` сломался уже
на месяце.

Стрим ошибся не больше чем на 1,2·10⁻¹¹ ₽ на всех размерах. В JDK 25
`DoubleStream.sum()` складывает с поправкой — **компенсированное
суммирование** (алгоритм Кэхэна): рядом с суммой хранит то, что срезало
последнее округление, и возвращает это в следующее сложение, — пять
действий на чек вместо одного. Документация этого не обещает: сумма
«может быть» так посчитана, порядок сложения «намеренно не определён».
Копеек это не заменяет.

### `BigDecimal` и `long`

`BigDecimal` совпал с `long` на всех размерах — он точен. Его цена —
объекты. `BigDecimal` неизменяемый: `add` не меняет сумму, а возвращает
новое число. На году — 34 255 сложений и вдвое больше новых объектов
в памяти: слагаемые и суммы.

⚠️ Отсюда ловушка: `balance.add(x);` без `balance =` ничего не меняет
(пункт 7 «Сделай руками»).

Копейки в `long` — точно и даром: одна переменная, одно сложение
процессора. Запас у `long` огромный, а где сумма всё же может выйти
за предел, `Math.addExact` упадёт громко (статья 8 «Стримов»).

🔑 Деньги — в копейках `long`: точно и даром. `BigDecimal` — когда
нужны деление и правило округления. `double` — для долей и средних
на печать: с допуском вместо `==` и с проверкой на ноль.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему `a / b * 100` даёт ноль у любой позиции, а `a * 100 / b` —
   нет? Чем `a * 100 / b` отличается от `Math.round`?
2. Почему доли дня 14, округлённые по одной, дают 98, а у месяца — 100?
   Какие два честных выхода?
3. Раздели 100 % на три равные части методом наибольших остатков. Что
   решит, кому достанется лишний процент?
4. Почему `(double) a / b * 100 > 28` на дне 20 говорит «да»,
   а `a * 100 > 28 * b` — «нет»?
5. Округли 458,5 и −458,5 по `HALF_UP`, `HALF_EVEN` и `Math.round`.
   Зачем нужен `HALF_EVEN`?
6. Как посчитать средний чек с копейками без `double`?
7. Почему кешбэк, сложенный с первого чека и с последнего, разный,
   и как сравнить два `double`? Чем платят за точность стрим
   и `BigDecimal`?
8. Что дают `0 / 0` у `long` и `0.0 / 0`? Чем опасен `Math.round` после
   такого деления?

---

## Реши в кузнице

Задачи на проценты и доли — в кузнице Stream Forge на платформе Hammerhall,
на странах мира и фильмах:

* [`WldMind0014`](https://hammerhall.io/forge/stream-forge/task/WldMind0014) · по подписке;
* [«Жалоба губернатора»](https://hammerhall.io/forge/stream-forge/task/WldMind0020);
* [`MovMind0028`](https://hammerhall.io/forge/stream-forge/task/MovMind0028) · по подписке;
* [`WldMind0106`](https://hammerhall.io/forge/stream-forge/task/WldMind0106) · по подписке.

## Что дальше

[Статья 12](https://hammerhall.io/ledger/algorithms/12-two-passes) — две фазы: величину,
с которой сравнивают каждый день, не узнать, пока не пройден весь месяц.
И почему средний чек месяца, средний по дням и средний по гостям —
три разных числа.

## Первоисточники

* [Class BigDecimal — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/math/BigDecimal.html) —
  неизменяемость; `divide` без правила на бесконечной дроби — исключение.
* [Enum Class RoundingMode — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/math/RoundingMode.html) —
  таблица правил округления.
* [Class Math — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Math.html) —
  `round`: ничья к плюс бесконечности, NaN → 0.
* [Class Double — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Double.html) —
  сравнение `double`; деньги — в целых или в `BigDecimal`.
* [Interface DoubleStream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/DoubleStream.html) —
  `sum`: порядок не определён, возможна поправка.
* [JLS 25, §15.17.2 Division Operator /](https://docs.oracle.com/javase/specs/jls/se25/html/jls-15.html#jls-15.17.2) —
  деление целых и `double`, деление на ноль.
* David Goldberg. [What Every Computer Scientist Should Know About Floating-Point Arithmetic](https://docs.oracle.com/cd/E19957-01/816-2464/ncg_goldberg.html)
  (1991) — ошибка округления и суммирование Кэхэна.
* [Quota method — Wikipedia](https://en.wikipedia.org/wiki/Quota_method) —
  метод наибольших остатков.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: выручка позиций и доли, метод наибольших остатков,
чеки гостя и округление, копейки, кешбэк и замер ошибки. Методы и `main` —
без класса вокруг: в Java 25 такой файл сам становится классом,
а `void main()` без `public static` и без параметров — точкой входа.
Сохрани файл как `Coffee.java` и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: он строит месяцы до 8000 карт
и год. Если вместо русских букв в выводе вопросы или кракозябры,
запусти с явной кодировкой — аргументы в кавычках, так их поймёт
и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 11 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Random;
import java.util.Set;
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

/** Выручка каждой позиции: название → рубли, по алфавиту. */
Map<String, Integer> revenueByItem(List<Order> orders) {
    return orders.stream()
            .flatMap(order -> order.items().stream())
            .collect(groupingBy(Item::name, TreeMap::new, summingInt(item -> item.price() * item.qty())));
}

/** Доли частей в целых процентах: каждая округлена сама по себе. */
Map<String, Long> roundedPercents(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    return parts.keySet().stream()
            .collect(toMap(position -> position, position -> Math.round(parts.get(position) * 100.0 / whole),
                    (a, b) -> a, TreeMap::new));
}

/** Сумма процентов карты. */
long sumOf(Map<String, Long> percents) {
    return percents.values().stream().mapToLong(percent -> percent).sum();
}

/** Сумма долей, округлённых вниз: у каждой части a * 100 / b. */
long downSum(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    return parts.values().stream().mapToLong(part -> part * 100L / whole).sum();
}

/** Точные доли в процентах — для глаз: два знака после точки. */
Map<String, String> exactPercents(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    return parts.keySet().stream()
            .collect(toMap(position -> position,
                    position -> String.format(Locale.ROOT, "%.2f", parts.get(position) * 100.0 / whole),
                    (a, b) -> a, TreeMap::new));
}

/** Доли в целых процентах с суммой ровно 100: метод наибольших остатков. */
Map<String, Long> fairPercents(Map<String, Integer> parts) {
    long whole = parts.values().stream().mapToLong(part -> part).sum();
    Comparator<String> byRemainder = Comparator.comparingLong(position -> parts.get(position) * 100L % whole);
    Set<String> plusOne = parts.keySet().stream()
            .sorted(byRemainder.reversed())                    // больший остаток — раньше
            .limit(100 - downSum(parts))                       // сколько процентов не хватает до 100
            .collect(toSet());
    return parts.keySet().stream()
            .collect(toMap(position -> position,
                    position -> parts.get(position) * 100L / whole + (plusOne.contains(position) ? 1 : 0),
                    (a, b) -> a, TreeMap::new));
}

/** Чеки гостя: сколько их и на какую сумму в рублях. */
record Checks(long count, long sum) {}

/** Чеки одного гостя. Гость без заказов — 0 чеков на 0 ₽. */
Checks checksOf(List<Order> orders, int guest) {
    List<Order> own = orders.stream().filter(order -> order.guest() == guest).toList();
    return new Checks(own.size(), own.stream().mapToLong(Order::total).sum());
}

/** Средний чек в целых рублях: BigDecimal делит точно и округляет один раз по правилу mode. */
BigDecimal averageRubles(long sum, long count, RoundingMode mode) {
    return BigDecimal.valueOf(sum).divide(BigDecimal.valueOf(count), 0, mode);
}

/** Копейки — строкой «рубли,копейки ₽». Для сумм от нуля и больше. */
String rubles(long kopecks) {
    return String.format(Locale.ROOT, "%d,%02d ₽", kopecks / 100, kopecks % 100);
}

/** Кешбэк 3 % с каждого чека — в рублях, как double: чек 250 ₽ → 7.5. */
double[] cashback(List<Order> orders) {
    return orders.stream().mapToDouble(order -> order.total() * 3 / 100.0).toArray();
}

/** Тот же кешбэк точно, в копейках: 3 % от 250 ₽ — 7,50 ₽, это 250 · 3 = 750 коп. */
long cashbackKopecks(List<Order> orders) {
    return orders.stream().mapToLong(order -> order.total() * 3L).sum();
}

/** Сумма по порядку: от первого числа к последнему. */
double sumForward(double[] values) {
    double sum = 0;
    for (int i = 0; i < values.length; i++) {
        sum += values[i];
    }
    return sum;
}

/** Сумма тех же чисел в обратном порядке: от последнего к первому. */
double sumBackward(double[] values) {
    double sum = 0;
    for (int i = values.length - 1; i >= 0; i--) {
        sum += values[i];
    }
    return sum;
}

/** На сколько рублей сумма double отличается от точной. new BigDecimal(sum) — точно то, что в double. */
String error(double sum, long exactKopecks) {
    double diff = new BigDecimal(sum).subtract(BigDecimal.valueOf(exactKopecks, 2)).doubleValue();
    return String.format(Locale.ROOT, "%.1e", diff);
}

/** Кешбэк одних данных: ошибка цикла и стрима double; совпал ли BigDecimal с long. */
void precision(String label, List<Order> orders) {
    double[] cashbacks = cashback(orders);
    long exact = cashbackKopecks(orders);
    BigDecimal big = orders.stream()
            .map(order -> BigDecimal.valueOf(order.total() * 3L, 2))   // копейки → рубли, два знака
            .reduce(BigDecimal.ZERO, BigDecimal::add);
    // compareTo, а не equals: по equals 7.5 и 7.50 не равны — разное число знаков после точки
    IO.println(label + ": чеков " + cashbacks.length
            + ", ошибка: цикл " + error(sumForward(cashbacks), exact)
            + ", стрим " + error(Arrays.stream(cashbacks).sum(), exact)
            + "; BigDecimal = long: " + (big.compareTo(BigDecimal.valueOf(exact, 2)) == 0));
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    long revenue = orders.stream().mapToLong(Order::total).sum();

    // 1. Доля латте в выручке месяца: порядок действий
    Map<String, Integer> byItem = revenueByItem(orders);
    int latte = byItem.get("латте");
    IO.println("латте " + latte + " из " + revenue + ": a / b * 100 = " + latte / revenue * 100
            + ", a * 100 / b = " + latte * 100 / revenue + ", дробью " + latte * 100.0 / revenue);

    // 2. Доли всех позиций: вниз и Math.round; дни месяца и недели
    IO.println("вниз — сумма " + downSum(byItem));
    IO.println("Math.round: " + roundedPercents(byItem) + ", сумма " + sumOf(roundedPercents(byItem)));
    Map<Integer, List<Order>> byDay = orders.stream().collect(groupingBy(Order::day, TreeMap::new, toList()));
    List<Long> daySums = byDay.values().stream()
            .map(dayOrders -> sumOf(roundedPercents(revenueByItem(dayOrders))))
            .toList();
    IO.println("дни 1–30: " + daySums);
    long notHundred = daySums.stream().filter(daySum -> daySum != 100).count();
    IO.println("не 100 — " + notHundred + " дней из " + daySums.size());
    Map<String, Integer> weeks = orders.stream()
            .collect(groupingBy(order -> "неделя " + ((order.day() - 1) / 7 + 1), TreeMap::new,
                    summingInt(Order::total)));
    IO.println(roundedPercents(weeks) + ", сумма " + sumOf(roundedPercents(weeks)));

    // 3. День 14: каждая доля сама по себе — и метод наибольших остатков
    Map<String, Integer> day14 = revenueByItem(byDay.get(14));
    IO.println("день 14 точно: " + exactPercents(day14) + "; вниз — сумма " + downSum(day14));
    IO.println("Math.round: " + roundedPercents(day14) + ", сумма " + sumOf(roundedPercents(day14)));
    IO.println("остатки:    " + fairPercents(day14) + ", сумма " + sumOf(fairPercents(day14)));

    // 4. Порог без деления: день 20 — 84 гостя из 300 карт, ровно 28 %
    long day20 = byDay.get(20).size();                 // гость заходит не больше раза в день
    int cards = 300;
    double share = (double) day20 / cards * 100;
    IO.println("день 20: " + day20 + " из " + cards + ", (double) a / b * 100 = " + share);
    IO.println("больше 28 %? дробью " + (share > 28) + ", без деления " + (day20 * 100 > 28 * cards));
    IO.println("ровно p %, а дробью не p: " + IntStream.rangeClosed(1, 99)
            .filter(p -> (double) p / 100 * 100 != p).boxed().toList());

    // 5. Ровная половина: средний чек гостя 82 — три правила
    Checks guest82 = checksOf(orders, 82);
    IO.println("гость 82: " + guest82);
    long count = guest82.count();
    for (long amount : List.of(guest82.sum(), -guest82.sum())) {
        double average = (double) amount / count;
        IO.println("  " + average + ": HALF_UP " + averageRubles(amount, count, RoundingMode.HALF_UP)
                + ", HALF_EVEN " + averageRubles(amount, count, RoundingMode.HALF_EVEN)
                + ", Math.round " + Math.round(average));
    }

    // 6. Средний чек месяца: копейки в long, рубли — при печати
    long checkCount = orders.size();
    long kopecks = (revenue * 100 + checkCount / 2) / checkCount;      // от полкопейки — вверх
    BigDecimal twoDigits = BigDecimal.valueOf(revenue)
            .divide(BigDecimal.valueOf(checkCount), 2, RoundingMode.HALF_UP);
    IO.println("средний чек: целые " + revenue / checkCount + ", double " + (double) revenue / checkCount
            + ", копеек " + kopecks + " → " + rubles(kopecks) + ", BigDecimal " + twoDigits);

    // 7. Кешбэк 3 % в double: порядок сложения и допуск
    double[] cashbacks = cashback(orders);
    double forward = sumForward(cashbacks);
    double backward = sumBackward(cashbacks);
    IO.println("кешбэк: с первого чека " + forward + ", с последнего " + backward
            + ", точно " + rubles(cashbackKopecks(orders)));
    boolean close = Math.abs(forward - backward) < 0.005;      // допуск — полкопейки
    IO.println("равны? == " + (forward == backward) + ", с допуском " + close);

    // 8. Деление на ноль: гость 96 не заходил ни разу
    Checks guest96 = checksOf(orders, 96);
    Checks guest17 = checksOf(orders, 17);
    IO.println("гость 96: " + guest96 + ", гость 17: " + guest17);
    double average96 = (double) guest96.sum() / guest96.count();
    double ratio = (double) guest17.sum() / guest96.sum();     // во сколько раз 17-й потратил больше
    IO.println("double: средний " + average96 + ", 17 к 96 " + ratio);
    IO.println("Math.round: " + Math.round(average96) + " и " + Math.round(ratio)
            + "; isFinite: " + Double.isFinite(average96) + " и " + Double.isFinite(ratio));
    try {
        IO.println(guest96.sum() / guest96.count());
    } catch (ArithmeticException e) {
        IO.println("целые: " + e);
    }

    // 9. Цена: ошибка суммы double на росте и на годе
    for (int n : List.of(300, 1000, 2000, 4000, 8000)) {
        precision("месяц, " + n + " карт", orders(42, n, 30));
    }
    List<Order> year = orders(42, 300, 365);
    precision("год, 300 карт", year);
}
```

Сделай руками:

1. Запусти файл. Найди строки `не 100 — 16 дней из 30`,
   `больше 28 %? дробью true, без деления false` и строку года
   `год, 300 карт: …` в конце. Остальное тоже совпадёт до символа.
2. В блоке `// 4.` замени `(double) day20 / cards * 100`
   на `day20 * 100.0 / cards`. Строка дня 20 покажет `28.0`, а следующая —
   `дробью false, без деления false`: умножение первым, и округление
   одно. Верни как было.
3. В методе `fairPercents` убери `.reversed()`. Строка `остатки:` дня 14
   по-прежнему даст `сумма 100`, но лишний процент уйдёт самым маленьким
   остаткам: эклер с его 7,97 % получит `эклер=7`, чай с 5,04 % —
   `чай=6`. Сумма — ещё не честность. Верни `.reversed()`.
4. В блоке `// 6.` замени `.divide(BigDecimal.valueOf(checkCount), 2, RoundingMode.HALF_UP)`
   на `.divide(BigDecimal.valueOf(checkCount))`. Программа упадёт; первая
   строка ошибки кончится на
   `ArithmeticException: Non-terminating decimal expansion; no exact representable decimal result.`
   Без числа знаков `BigDecimal` ищет точный ответ, а его нет. Верни как было.
5. В блоке `// 5.` замени 82 на 97 в `checksOf(orders, 82)` и в `"гость 82: "` —
   это самый щедрый гость, 11 750 ₽ за 20 чеков. Выйдет
   `587.5: HALF_UP 588, HALF_EVEN 588, Math.round 588`: соседи 587 и 588,
   чётный — 588, и правила совпали. С минусом `Math.round` снова
   отличится: `-587`. Верни 82.
6. В блоке `// 7.` поставь допуск `1e-12` вместо `0.005`. Строка станет
   `равны? == false, с допуском false`: суммы разошлись больше чем
   на 10⁻¹² — допуск должен быть больше ошибки счёта. Верни `0.005`.
7. Добавь в конец `main` три строки:
   `BigDecimal balance = BigDecimal.ZERO;`, `balance.add(BigDecimal.TEN);`
   и `IO.println(balance);` — выйдет `0`: `add` вернул новое число,
   а `balance` не изменился. С `balance = balance.add(BigDecimal.TEN);`
   выйдет `10`. Убери строки.
8. В блоке `// 9.` после строки `precision("год, 300 карт", year);` добавь
   `precision("год, 8000 карт", orders(42, 8000, 365));` — подожди
   несколько секунд. Появится строка
   `год, 8000 карт: чеков 951828, ошибка: цикл -2.3e-05, стрим 7.5e-10; BigDecimal = long: true`:
   почти миллион чеков, ошибка цикла — 0,0023 копейки, а стрим
   по-прежнему ошибается меньше чем на миллиардную рубля. Убери строку.
