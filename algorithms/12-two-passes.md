# Две фазы: опора, потом оценка

> «Опора и отклонение» · статья 12 · читать минут 20
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из «Стримов» пригодятся `average()`
> и `summaryStatistics()` из [статьи 8 «Стримов»](https://hammerhall.io/ledger/streams/8-number-streams),
> `averagingInt` и `teeing` из [статьи 6 «Стримов»](https://hammerhall.io/ledger/streams/6-downstream-collectors),
> из этой серии — счётчик операций [статьи 9](https://hammerhall.io/ledger/algorithms/9-sliding-window).
> Как делить и округлять, разобрано в [статье 11](https://hammerhall.io/ledger/algorithms/11-numbers).
>
> **Что будет.** Почему о дне нельзя сказать «выше средней», пока
> не пройден весь месяц; как опора внутри `filter` превращает 730
> операций в 133 590; как собрать две опоры за один проход; почему
> средний чек месяца выходит 413,20, 413,05 или 414,97 ₽ и какой из них
> верный; почему среднее, взвешенное по числу заказов, — то же
> отношение сумм.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем опора

[Статья 7](https://hammerhall.io/ledger/algorithms/7-sort-and-scan) спрашивала, выросла ли
выручка к вчерашнему дню: о дне судили по соседу. Теперь хозяйка
«Наковальни» спрашивает иначе: в какие дни месяца торговали лучше
обычного? Обычная выручка здесь — средняя выручка дня за месяц.
Данные — тот же месяц: `orders(42, 300, 30)`, 2843 заказа за 30 дней.

Средняя выручка — **опора**: величина, относительно которой судят
о каждом. Среднее — самая простая опора; в этом цикле будут и другие.

У опоры есть неудобство: её не узнать, пока не видел всех. Так в классе:
«высокий» — значит выше среднего роста, и чтобы сказать это о Пете,
надо измерить весь класс. День 2 выручил 46 970 ₽ — много это или мало,
станет ясно только после дня 30. Поэтому работа идёт в две фазы:
сначала проход ради опоры, потом второй — оценить каждый день. Статья
о том, как одна строчка превращает 2n операций в n·(n+1) и почему
у одной опоры — среднего чека — бывает три значения.

---

## Часть 1. Две фазы

### Продажи по дням

Опоре нужна выручка дня, а части 2 — ещё и число заказов. Их держит
запись `Sales`:

```java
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
```

Ключ группировки приходит параметром — функцией `Function` из
[статьи 2 «Стримов»](https://hammerhall.io/ledger/streams/2-filter-map-optional):
`salesBy(orders, Order::day)` даёт продажи по дням, а в части 3
`salesBy(orders, Order::guest)` — по гостям. Там же пригодится `check`.
Пустых групп `groupingBy` не создаёт, так что делить на ноль `check`
не придётся.

```java
List<Sales> days = salesBy(orders, Order::day);
IO.println("дней " + days.size() + ", первые пять: " + days.subList(0, 5));
```

```
дней 30, первые пять: [Sales[key=1, revenue=38780, count=95], Sales[key=2, revenue=46970, count=105], Sales[key=3, revenue=37800, count=88], Sales[key=4, revenue=42690, count=97], Sales[key=5, revenue=39720, count=91]]
```

Выручка дней — та же, что в статьях 7 и 9.

### Сначала опора, потом каждый

Работу считаем операциями, как в статье 9: взяли выручку дня, чтобы
прибавить к сумме или сравнить с опорой, — одна операция. Считает их
поле `operations`, только для наблюдения. Лямбда, которая меняет поле
снаружи, — побочное действие ([статья 1 «Стримов»](https://hammerhall.io/ledger/streams/1-stream-instead-of-loop)),
в рабочем коде так не делают.

```java
long operations = 0;   // сколько раз взяли выручку дня — для суммы или для сравнения; только для наблюдения

/** Выручка дня — для суммы или для сравнения с опорой. Вызов — одна операция. */
int take(Sales day) {
    operations++;
    return day.revenue();
}

/** Опора — средняя выручка дня. Чтобы её узнать, надо пройти все дни. */
double usualRevenue(List<Sales> days) {
    return days.stream().mapToInt(this::take).average().orElseThrow();
}

/** Две фазы: сначала опора, потом каждый день против неё. Ответ — дни с выручкой выше средней. */
List<Integer> aboveTwoPasses(List<Sales> days) {
    double baseline = usualRevenue(days);                 // фаза 1: проход ради опоры
    return days.stream()
            .filter(day -> take(day) > baseline)          // фаза 2: каждый день против опоры
            .map(Sales::key)
            .toList();
}
```

`this::take` — ссылка на метод этого же файла, как
в [статье 6](https://hammerhall.io/ledger/algorithms/6-vectors). `average()` отвечает
`OptionalDouble`: у пустого стрима среднего нет (статья 8 «Стримов»).
Опора лежит в локальной переменной `baseline`, и лямбда её читает:
переменная фактически final, как в статье 2 «Стримов».

```java
IO.println("средняя выручка дня: " + twoPlaces(usualRevenue(days)) + " ₽; по первым пяти дням — "
        + twoPlaces(usualRevenue(days.subList(0, 5))) + " ₽");
operations = 0;
List<Integer> good = aboveTwoPasses(days);
IO.println("выше средней — " + good.size() + " дней из " + days.size() + ": " + good
        + "; операций " + operations);
```

```
средняя выручка дня: 39157.67 ₽; по первым пяти дням — 41192.00 ₽
выше средней — 14 дней из 30: [2, 4, 5, 7, 8, 12, 14, 16, 19, 21, 22, 24, 27, 29]; операций 60
```

`twoPlaces` печатает два знака после точки — `String.format`
с `Locale.ROOT`, как в статье 5, код — в «Примере целиком»; какие
бывают правила округления — статья 11.

Лучше обычного торговали 14 дней из 30. Операций 60: 30 в первой
фазе и 30 во второй, по одной на день в каждом проходе, — 2n. Ровно
на средней нет ни одного дня: выручка — целые рубли, а средняя дробная.

Почему опору не узнать заранее, видно по первой строке вывода выше.
По первым пяти дням средняя — 41 192 ₽, и день 5 с его 39 720 ₽ вышел
бы хуже обычного. По месяцу он лучше обычного: пока не пройден последний
день, опора ещё может сдвинуться.

💡 Можно и без дробей: день выше средней, если его выручка, умноженная
на число дней, больше выручки месяца. Опорой тогда служит сумма, и сравнение
идёт в целых числах — приём статьи 11.

### ⚠️ Опора внутри filter

Хочется короче: не заводить переменную, а спросить опору прямо
в `filter`.

```java
/** Те же дни, но опора — внутри filter: средняя считается заново для каждого дня. */
List<Integer> aboveInFilter(List<Sales> days) {
    return days.stream()
            .filter(day -> take(day) > usualRevenue(days))      // проход ради опоры — на каждом дне
            .map(Sales::key)
            .toList();
}
```

```java
operations = 0;
List<Integer> again = aboveInFilter(days);
IO.println("опора внутри filter: " + (again.equals(good) ? "те же дни" : "другие дни")
        + ", операций " + operations);
```

```
опора внутри filter: те же дни, операций 930
```

Ответ тот же, а работы в 15,5 раза больше. Лямбду `filter` Java
вызывает для каждого дня, и всё, что в ней написано, выполняется
каждый раз: на каждом из 30 дней `usualRevenue` заново проходит все
30 дней. Это 30 · 30 = 900 операций ради опоры и ещё 30 сравнений —
n·(n+1), почти n², вместо 2n. А средняя за эти 30 проходов
не изменилась ни разу.

Ловушка тем коварнее, чем аккуратнее код: `usualRevenue(days)` читается
как число, а это проход. То же в `map`, в компараторе `sorted`, в теле
цикла. Лекарство — посчитать опору один раз, до второй фазы, и положить
в переменную, как `baseline` в `aboveTwoPasses`.

---

## Часть 2. Две опоры за один проход

### Опоры двух величин

Опор бывает несколько. Сводка `summaryStatistics` из статьи 8
«Стримов» собирает за один проход счёт, сумму, наименьшее, наибольшее
и среднее, но одной величины. Она понадобится в части 3. Опоры двух
разных величин за один проход собирает `teeing` из статьи 6 «Стримов».
Каждый элемент уходит в оба коллектора, а в конце функция сводит два
ответа в один.

Вопрос хозяйки: хороший день — это много гостей или дорогие чеки?
Гостей дня считать отдельно не нужно: генератор даёт гостю не больше
одного заказа в день, и заказов в день столько же, сколько гостей.
Опор нужно две: средняя выручка дня и среднее число заказов в день.

```java
/** Две опоры месяца: средняя выручка дня и среднее число заказов в день. */
record Usual(double revenue, double count) {}
```

```java
Usual usual = days.stream()
        .collect(teeing(averagingInt(Sales::revenue), averagingInt(Sales::count), Usual::new));
IO.println("обычный день: выручка " + twoPlaces(usual.revenue()) + " ₽, заказов "
        + twoPlaces(usual.count()));
days.stream()
        .filter(day -> (day.revenue() > usual.revenue()) != (day.count() > usual.count()))
        .forEach(day -> IO.println("  " + day + ", чек " + twoPlaces(day.check())));
```

```
обычный день: выручка 39157.67 ₽, заказов 94.77
  Sales[key=1, revenue=38780, count=95], чек 408.21
  Sales[key=5, revenue=39720, count=91], чек 436.48
  Sales[key=13, revenue=38610, count=97], чек 398.04
  Sales[key=28, revenue=38030, count=97], чек 392.06
```

`Usual::new` — конструктор записи в роли функции, которая сводит
два ответа. Дальше — вторая фаза, только опор две. `!=` между двумя
`boolean` — значениями, а не объектами, в отличие от `Integer`
в статье 7, — значит «ровно одно из двух»: выручка выше своей опоры,
а заказы нет, или наоборот.

### Гости или чек

Таких дней четыре, в остальных 26 выручка и заказы идут вместе:
из 14 хороших дней заказов больше обычного у 13. В этом месяце хорошие
дни делают гости. Исключение — снова день 5: заказов 91, меньше
обычного, а выручка выше средней. Его вытянул чек — 436,48 ₽. У дней 1,
13 и 28 наоборот: заказов больше обычного, а чеки — 408,21, 398,04
и 392,06 ₽, и выручка не дотянула.

Проход по дням здесь один, а не два. Сложений столько же: каждый день
попадает в оба коллектора. Статья 6 «Стримов» говорит, когда это
важно: когда второго прохода нет — например, данные читаются из файла
один раз.

⚠️ `teeing` не убирает вторую фазу. Сказать, выше ли обычного день 1,
можно только по готовым опорам, а они готовы после дня 30.

А что значит «дорогой чек» — дороже среднего? Средний чек оказывается
не одним числом.

---

## Часть 3. Средний чек: отношение сумм и среднее отношений

### Три способа

Средний чек месяца считают тремя способами, и каждый звучит разумно:

* выручку месяца разделить на число заказов — это **отношение сумм**;
* найти средний чек каждого дня, потом — среднее этих 30 чисел;
* найти средний чек каждого гостя, потом — среднее по гостям.

Второй и третий способ — **среднее отношений**: сначала отношение
в каждой группе — средний чек дня или гостя, — потом среднее этих
отношений, то есть среднее средних чеков.

```java
IntSummaryStatistics checks = orders.stream().mapToInt(Order::total).summaryStatistics();
double perOrder = (double) checks.getSum() / checks.getCount();
double perDay = days.stream().mapToDouble(Sales::check).average().orElseThrow();
List<Sales> guests = salesBy(orders, Order::guest);
double perGuest = guests.stream().mapToDouble(Sales::check).average().orElseThrow();
IO.println("заказов " + checks.getCount() + ", выручка " + checks.getSum() + " ₽");
IO.println("средний чек: отношение сумм " + twoPlaces(perOrder) + ", среднее по " + days.size()
        + " дням " + twoPlaces(perDay) + ", по " + guests.size() + " гостям " + twoPlaces(perGuest));
```

```
заказов 2843, выручка 1174730 ₽
средний чек: отношение сумм 413.20, среднее по 30 дням 413.05, по 294 гостям 414.97
```

Оба числа — выручку и число заказов — отдала одна сводка за один
проход. `getAverage()` сводки дал бы те же 413,20: среднее и есть
сумма, делённая на счёт. `(double)` — чтобы деление не было целым,
иначе вышло бы 413 (статья 11).

Три разных числа — и ошибки нет. Это ответы на три разных вопроса.

### Кто сколько весит

В отношении сумм у каждого заказа один голос. В среднем по гостям
один голос у каждого гостя, сколько бы он ни заказал. Руками на двух
гостях: у первого один заказ на 1000 ₽, у второго три заказа по 200 ₽.
Отношение сумм — (1000 + 600) / 4 = 400 ₽. Среднее отношений —
(1000 + 200) / 2 = 600 ₽: единственный заказ первого весит столько же,
сколько три заказа второго.

У нас так:

```java
List<Sales> once = guests.stream().filter(guest -> guest.count() == 1).toList();
double onceCheck = once.stream().mapToDouble(Sales::check).average().orElseThrow();
IO.println("гостей с одним заказом: " + once.size() + ", средний чек у них " + twoPlaces(onceCheck));
List<Sales> others = guests.stream().filter(guest -> guest.count() > 1).toList();
double othersRatio = (double) others.stream().mapToInt(Sales::revenue).sum()
        / others.stream().mapToInt(Sales::count).sum();
double othersMean = others.stream().mapToDouble(Sales::check).average().orElseThrow();
IO.println("без них, " + others.size() + " гостей: отношение сумм " + twoPlaces(othersRatio)
        + ", среднее по гостям " + twoPlaces(othersMean));
```

```
гостей с одним заказом: 18, средний чек у них 457.22
без них, 276 гостей: отношение сумм 412.92, среднее по гостям 412.22
```

18 гостей зашли по разу, и чек у них в среднем 457,22 ₽ — дороже
413,20. В отношении сумм это 18 заказов из 2843, меньше процента.
В среднем по гостям — 18 голосов из 294, больше 6 %: единственный заказ
каждого из них весит столько же, сколько все заказы частого гостя.
Без них у остальных 276 гостей среднее по гостям — 412,22, ниже их
отношения сумм, 412,92. Голоса этих 18 и подняли среднее по гостям
выше отношения сумм. У дней веса куда ровнее — в обычный день около
95 заказов, — и среднее по дням разошлось с отношением сумм на копейки.

### Какой верный

Тот, что отвечает на вопрос:

* «Сколько в среднем приносит заказ?» — отношение сумм, 413,20 ₽.
  Ждёшь завтра 100 заказов — жди около 41 320 ₽.
* «Какой чек в обычный день?» — среднее по дням, 413,05 ₽: у каждого
  дня один голос.
* «Сколько за визит тратит гость, если у каждого гостя один голос?» —
  среднее по гостям, 414,97 ₽: редкий гость весит как частый. Его ты
  уже видел в статье 6: среднее признака «средний чек» среди привычек
  гостей — 414,973.

### Взвешенное среднее

Среднее, где у каждого значения свой вес, называют **взвешенным
средним**: каждое значение умножают на его вес, произведения
складывают и делят на сумму весов. Обычное среднее — частный случай:
все веса по 1. Дадим среднему чеку группы вес — число её заказов:

```java
/** Средние чеки групп, взвешенные числом заказов: числитель и знаменатель за один проход. */
double weighted(List<Sales> groups) {
    return groups.stream().collect(teeing(
            summingDouble(group -> group.check() * group.count()),      // Σ средний чек × вес
            summingInt(Sales::count),                                   // Σ весов
            (numerator, denominator) -> numerator / denominator));
}
```

```java
IO.println("взвешенное по заказам: по дням " + twoPlaces(weighted(days))
        + ", по гостям " + twoPlaces(weighted(guests)));
```

```
взвешенное по заказам: по дням 413.20, по гостям 413.20
```

Снова `teeing` — числитель и знаменатель за один проход, и снова
413,20 — отношение сумм. Так и должно быть: средний чек дня, умноженный
на число заказов дня, — это выручка дня. Числитель — выручка месяца,
знаменатель — заказы месяца. На двух гостях: (1000 · 1 + 200 · 3) /
(1 + 3) = 400 ₽.

`summingDouble` складывает дроби, и сумма может зависеть от порядка
сложения: погрешности копятся. Так предупреждает документация
`Collectors`, подробно — статья 11. До копеек здесь сошлось.

🔑 Отношение сумм — не среднее отношений. Взвешенное среднее с весом
«сколько заказов» — то же отношение сумм. Видишь среднее отношений —
спроси, у кого должен быть голос: у заказа, у дня или у гостя.

---

## Часть 4. Цена

Мера — операции: сколько раз взяли выручку дня. Обе версии на месяце
и на году, `orders(42, 300, 365)`:

```java
for (List<Sales> row : List.of(days, salesBy(orders(42, 300, 365), Order::day))) {
    operations = 0;
    List<Integer> twoPasses = aboveTwoPasses(row);
    long twoPassesWork = operations;
    operations = 0;
    List<Integer> inFilter = aboveInFilter(row);
    IO.println("дней " + row.size() + ": выше средней " + twoPasses.size()
            + (inFilter.equals(twoPasses) ? "" : " (внутри filter — другие дни)")
            + "; два прохода " + twoPassesWork + " операций, опора внутри filter " + operations);
}
```

```
дней 30: выше средней 14; два прохода 60 операций, опора внутри filter 930
дней 365: выше средней 176; два прохода 730 операций, опора внутри filter 133590
```

Ответы совпали и на году: выше средней 176 дней из 365. Дней стало
в 12,2 раза больше, и два прохода подорожали во столько же: 60 → 730,
по-прежнему 2n. Опора внутри `filter` подорожала в 143,6 раза:
930 → 133 590 = 365 · 366. Так растёт квадрат: (365 / 30)² ≈ 148,
и n·(n+1) растёт почти так же. Вдвое больше дней — два прохода вдвое
дороже, опора внутри `filter` — почти вчетверо: проверишь на двух
годах в «Сделай руками».

На месяце разрыв — 15,5 раза, на году — 183, и он растёт вместе
с данными. Дело не в медленном компьютере, а в лишнем проходе на каждом
шаге.

🔑 Две фазы — 2n, опора внутри лямбды — n·(n+1). Опора — это проход:
посчитай её один раз и положи в переменную.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Что такое опора? Почему день 5 по первым пяти дням хуже обычного,
   а по месяцу — лучше? Что из этого следует для числа проходов?
2. Почему две фазы на 30 днях делают 60 операций, а опора внутри
   `filter` — 930? Откуда n·(n+1)?
3. Почему `usualRevenue(days)` внутри лямбды опаснее, чем выглядит?
   Как переписать, чтобы стало 2n?
4. Что собирает `teeing` в части 2 и что он экономит — проходы или
   сложения? Почему вторая фаза всё равно нужна?
5. Средний чек вышел 413,20, 413,05 и 414,97 ₽. Откуда три числа?
   Какое взять, чтобы прикинуть выручку за 100 заказов?
6. У одного гостя заказ на 300 ₽, у другого четыре по 150 ₽. Посчитай
   отношение сумм и среднее отношений. Какие веса дадут взвешенное
   среднее, равное отношению сумм?
7. Почему среднее по гостям разошлось с отношением сумм сильнее, чем
   среднее по дням?
8. Дней стало вдвое больше. Во сколько раз подорожают две фазы и опора
   внутри `filter`?

---

## Реши в кузнице

Задачи на опору и сравнение с ней — в кузнице Stream Forge на платформе
Hammerhall, на странах мира и рейсах:

* [«Ошибка переписчика»](https://hammerhall.io/forge/stream-forge/task/WldMind0019);
* [«Спор двух городов»](https://hammerhall.io/forge/stream-forge/task/WldMind0021);
* [«Экспедиция картографа»](https://hammerhall.io/forge/stream-forge/task/WldMind0022);
* [`WldMind0039`](https://hammerhall.io/forge/stream-forge/task/WldMind0039) · по подписке;
* [`AirMind0022`](https://hammerhall.io/forge/stream-forge/task/AirMind0022) · по подписке.

## Что дальше

[Статья 13](https://hammerhall.io/ledger/algorithms/13-median-and-percentiles) — медиана
и перцентили: опора, которую не сдвинет один огромный заказ, и с какой
суммы чек считать дорогим.

## Первоисточники

* [Class Collectors — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html) —
  `teeing`: каждый элемент обрабатывают оба коллектора, потом функция
  сводит ответы; `averagingInt`; `summingDouble` — сумма может зависеть
  от порядка сложения.
* [Interface IntStream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/IntStream.html) —
  `average()` и пустой стрим; `summaryStatistics()`.
* [Class IntSummaryStatistics — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/IntSummaryStatistics.html) —
  `getSum()`, `getCount()`, `getAverage()`.
* National Cancer Institute. Dietary Assessment Primer,
  [Learn More about Ratios and Proportions](https://epi.grants.cancer.gov/dietary-assessment-primer/learn/proportions.html) —
  «mean ratio» и «ratio of means»: отношение для каждого человека или
  дня, потом их среднее, — против отношения сумм; они могут различаться.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу, печать чисел,
счётчик операций, две фазы и опора внутри `filter`, запись `Usual`
и взвешенное среднее. Методы и `main` — без класса вокруг: в Java 25
такой файл сам становится классом, а `void main()` без `public static`
и без параметров — точкой входа. Сохрани файл как `Coffee.java`
и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: в конце он строит год заказов.
Если вместо русских букв в выводе вопросы или кракозябры,
запусти с явной кодировкой — аргументы в кавычках, так их поймёт
и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 12 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.IntSummaryStatistics;
import java.util.List;
import java.util.Locale;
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

/** Число для печати: два знака после точки. Locale.ROOT — точка на любом компьютере, как в статье 5. */
String twoPlaces(double x) {
    return String.format(Locale.ROOT, "%.2f", x);
}

long operations = 0;   // сколько раз взяли выручку дня — для суммы или для сравнения; только для наблюдения

/** Выручка дня — для суммы или для сравнения с опорой. Вызов — одна операция. */
int take(Sales day) {
    operations++;
    return day.revenue();
}

/** Опора — средняя выручка дня. Чтобы её узнать, надо пройти все дни. */
double usualRevenue(List<Sales> days) {
    return days.stream().mapToInt(this::take).average().orElseThrow();
}

/** Две фазы: сначала опора, потом каждый день против неё. Ответ — дни с выручкой выше средней. */
List<Integer> aboveTwoPasses(List<Sales> days) {
    double baseline = usualRevenue(days);                 // фаза 1: проход ради опоры
    return days.stream()
            .filter(day -> take(day) > baseline)          // фаза 2: каждый день против опоры
            .map(Sales::key)
            .toList();
}

/** Те же дни, но опора — внутри filter: средняя считается заново для каждого дня. */
List<Integer> aboveInFilter(List<Sales> days) {
    return days.stream()
            .filter(day -> take(day) > usualRevenue(days))      // проход ради опоры — на каждом дне
            .map(Sales::key)
            .toList();
}

/** Две опоры месяца: средняя выручка дня и среднее число заказов в день. */
record Usual(double revenue, double count) {}

/** Средние чеки групп, взвешенные числом заказов: числитель и знаменатель за один проход. */
double weighted(List<Sales> groups) {
    return groups.stream().collect(teeing(
            summingDouble(group -> group.check() * group.count()),      // Σ средний чек × вес
            summingInt(Sales::count),                                   // Σ весов
            (numerator, denominator) -> numerator / denominator));
}

void main() {
    List<Order> orders = orders(42, 300, 30);

    // 1. Продажи по дням: выручка и число заказов
    List<Sales> days = salesBy(orders, Order::day);
    IO.println("дней " + days.size() + ", первые пять: " + days.subList(0, 5));

    // 2. Две фазы: сначала опора — средняя выручка дня, потом каждый день против неё
    IO.println("средняя выручка дня: " + twoPlaces(usualRevenue(days)) + " ₽; по первым пяти дням — "
            + twoPlaces(usualRevenue(days.subList(0, 5))) + " ₽");
    operations = 0;
    List<Integer> good = aboveTwoPasses(days);
    IO.println("выше средней — " + good.size() + " дней из " + days.size() + ": " + good
            + "; операций " + operations);

    // 3. Опора внутри filter: тот же ответ, но средняя — заново на каждом дне
    operations = 0;
    List<Integer> again = aboveInFilter(days);
    IO.println("опора внутри filter: " + (again.equals(good) ? "те же дни" : "другие дни")
            + ", операций " + operations);

    // 4. Две опоры за один проход — teeing; дни, где выручка и заказы по разные стороны своих опор
    Usual usual = days.stream()
            .collect(teeing(averagingInt(Sales::revenue), averagingInt(Sales::count), Usual::new));
    IO.println("обычный день: выручка " + twoPlaces(usual.revenue()) + " ₽, заказов "
            + twoPlaces(usual.count()));
    days.stream()
            .filter(day -> (day.revenue() > usual.revenue()) != (day.count() > usual.count()))
            .forEach(day -> IO.println("  " + day + ", чек " + twoPlaces(day.check())));

    // 5. Средний чек тремя способами: отношение сумм, среднее по дням, среднее по гостям
    IntSummaryStatistics checks = orders.stream().mapToInt(Order::total).summaryStatistics();
    double perOrder = (double) checks.getSum() / checks.getCount();
    double perDay = days.stream().mapToDouble(Sales::check).average().orElseThrow();
    List<Sales> guests = salesBy(orders, Order::guest);
    double perGuest = guests.stream().mapToDouble(Sales::check).average().orElseThrow();
    IO.println("заказов " + checks.getCount() + ", выручка " + checks.getSum() + " ₽");
    IO.println("средний чек: отношение сумм " + twoPlaces(perOrder) + ", среднее по " + days.size()
            + " дням " + twoPlaces(perDay) + ", по " + guests.size() + " гостям " + twoPlaces(perGuest));
    List<Sales> once = guests.stream().filter(guest -> guest.count() == 1).toList();
    double onceCheck = once.stream().mapToDouble(Sales::check).average().orElseThrow();
    IO.println("гостей с одним заказом: " + once.size() + ", средний чек у них " + twoPlaces(onceCheck));
    List<Sales> others = guests.stream().filter(guest -> guest.count() > 1).toList();
    double othersRatio = (double) others.stream().mapToInt(Sales::revenue).sum()
            / others.stream().mapToInt(Sales::count).sum();
    double othersMean = others.stream().mapToDouble(Sales::check).average().orElseThrow();
    IO.println("без них, " + others.size() + " гостей: отношение сумм " + twoPlaces(othersRatio)
            + ", среднее по гостям " + twoPlaces(othersMean));

    // 6. Взвешенное среднее с весом «число заказов» — то же отношение сумм
    IO.println("взвешенное по заказам: по дням " + twoPlaces(weighted(days))
            + ", по гостям " + twoPlaces(weighted(guests)));

    // 7. Цена: два прохода против опоры внутри filter — месяц и год
    for (List<Sales> row : List.of(days, salesBy(orders(42, 300, 365), Order::day))) {
        operations = 0;
        List<Integer> twoPasses = aboveTwoPasses(row);
        long twoPassesWork = operations;
        operations = 0;
        List<Integer> inFilter = aboveInFilter(row);
        IO.println("дней " + row.size() + ": выше средней " + twoPasses.size()
                + (inFilter.equals(twoPasses) ? "" : " (внутри filter — другие дни)")
                + "; два прохода " + twoPassesWork + " операций, опора внутри filter " + operations);
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки
   `выше средней — 14 дней из 30: [2, 4, 5, 7, 8, 12, 14, 16, 19, 21, 22, 24, 27, 29]; операций 60`,
   `средний чек: отношение сумм 413.20, среднее по 30 дням 413.05, по 294 гостям 414.97`
   и обе строки цены. Остальное тоже совпадёт до символа.
2. Вынеси опору из лямбды: в методе `aboveInFilter` первой строкой
   поставь `double baseline = usualRevenue(days);`, а в `filter` замени
   `usualRevenue(days)` на `baseline`. Строка блока `// 3.` покажет
   `операций 60`, а строки цены — `опора внутри filter 60` и `730`:
   метод стал двумя фазами. Верни как было.
3. В блоке `// 7.` добавь в список третий ряд — два года:
   `salesBy(orders(42, 300, 730), Order::day)`. Появится строка
   `дней 730: выше средней 351; два прохода 1460 операций, опора внутри filter 533630`.
   Дней вдвое больше, чем в году: два прохода подорожали вдвое, опора
   внутри `filter` — почти вчетверо. Верни как было.
4. В методе `weighted` замени `group.check() * group.count()`
   на `group.check()`, а `summingInt(Sales::count)` —
   на `summingInt(group -> 1)`: все веса стали по 1. Выйдет
   `взвешенное по заказам: по дням 413.05, по гостям 414.97` — обычное
   среднее отношений. Верни как было.
5. В блоке `// 5.` убери `(double)` перед `checks.getSum()`. Строка
   станет `средний чек: отношение сумм 413.00, …`: деление целых
   отбросило копейки, подробно — в статье 11. Верни `(double)`.
6. В первой строке `main` замени `orders(42, 300, 30)`
   на `orders(42, 300, 365)` — год. Вывод станет длинным: 60 дней,
   где выручка и заказы по разные стороны опор. Найди строку
   `средний чек: отношение сумм 403.83, среднее по 365 дням 403.95, по 300 гостям 402.42`:
   теперь среднее по гостям ниже отношения сумм, а по дням — выше.
   В какую сторону разойдётся среднее отношений, заранее не скажешь.
   Следующей строкой программа упадёт, первая строка ошибки кончится
   на `NoSuchElementException: No value present`. За год гостей с одним
   заказом нет, а у пустого стрима среднего нет — `orElseThrow` честно
   падает, как в статье 8 «Стримов». Верни месяц.
