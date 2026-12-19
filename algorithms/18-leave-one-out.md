# Исключение по одному

> «Опора и отклонение» · статья 18 · читать минут 20
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из [статьи 12](https://hammerhall.io/ledger/algorithms/12-two-passes)
> помнишь отношение сумм, `Sales`, `salesBy` и `teeing`, из
> [статьи 13](https://hammerhall.io/ledger/algorithms/13-median-and-percentiles) — медиану
> и места в ряду по возрастанию, из
> [статьи 16](https://hammerhall.io/ledger/algorithms/16-spread-and-z-score) — z-оценку, σ
> и алгоритм Уэлфорда.
>
> **Что будет.** Каким станет средний чек без самого щедрого гостя
> и кто сдвигает его сильнее всех; почему максимум не вычесть,
> а медиана без одного значения — на соседнем месте; почему день 21
> обычен среди всех дней и необычен среди остальных; почему «без
> каждого» заново — n·(n−1) операций, а из итогов — 2n.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем убирать по одному

Гость с картой 97 — самый щедрый в месяце ([статья 15](https://hammerhall.io/ledger/algorithms/15-top-k)):
11 750 ₽ за 20 чеков. Он переезжает, и хозяйка «Наковальни» прикидывает:
каким станет средний чек без него? Сейчас он 413,20 ₽ — отношение сумм
статьи 12.

Второй вопрос — о дне 21, лучшем в месяце: 47 280 ₽. В статье 16 его
z-оценка вышла 1,97, и необычным он не оказался. Но средняя и σ,
с которыми его сравнили, посчитаны по всем дням, и по нему самому тоже.

Оба вопроса — об опоре без одного элемента. **Исключение по одному**
(leave-one-out): опору считают без одного гостя или дня и смотрят, что
изменилось. Не путай с исключениями Java вроде `ArithmeticException`
из статьи 11: здесь значение убирают из ряда, ошибку никто не бросает.

Наивно — убрать и пересчитать: проход по остальным, а без каждого
по очереди — n проходов. Данные — тот же месяц: `orders(42, 300, 30)`,
2843 заказа от 294 гостей.

---

## Часть 1. Среднее без одного

### Пересчитать заново

Траты гостей — список `guests`, его даёт `salesBy(orders, Order::guest)`
из статьи 12. В записи `Sales` `key` — номер карты, `revenue` — траты,
`count` — число чеков, `check()` — средний чек.

Работу считаем операциями: взяли продажи группы, чтобы прибавить
к сумме или вычесть из неё, — одна операция. Считает их поле
`operations`, только для наблюдения: лямбда меняет поле снаружи —
побочное действие. `take` — как в статьях 12 и 16, только отдаёт всю
запись: нужны и выручка, и чеки.

```java
long operations = 0;   // сколько раз взяли продажи группы: прибавить или вычесть; только для наблюдения

/** Продажи группы — чтобы прибавить к итогам или вычесть из них. Вызов — одна операция. */
Sales take(Sales group) {
    operations++;
    return group;
}

/** Итоги — продажи всех групп вместе, за один проход. Ключ 0: ни дня, ни карты с таким номером нет. */
Sales totalsOf(List<Sales> groups) {
    return groups.stream()
            .map(this::take)
            .collect(teeing(summingInt(Sales::revenue), summingInt(Sales::count),
                    (allRevenue, allCount) -> new Sales(0, allRevenue, allCount)));
}

/** Средний чек без группы left — заново: итоги всех остальных групп. */
double checkWithoutAgain(List<Sales> groups, Sales left) {
    List<Sales> rest = groups.stream().filter(group -> group.key() != left.key()).toList();
    return totalsOf(rest).check();
}
```

Итоги — выручку и чеки всех групп — за один проход собирает `teeing`
из статьи 12. Они ложатся в ту же запись `Sales`, и их `check()` —
средний чек всех. Заново — итоги всех, кроме одного.

```java
int card = 97;
Sales leaving = guests.stream().filter(guest -> guest.key() == card).findFirst().orElseThrow();
operations = 0;
double withoutAgain = checkWithoutAgain(guests, leaving);
IO.println("без гостя " + card + " заново: " + twoPlaces(withoutAgain) + ", операций " + operations);
```

```
без гостя 97 заново: 411.97, операций 293
```

Без гостя 97 — 411,97 ₽, операций 293: по одной на каждого
из остальных.

### Из итогов

Средний чек — выручка S, делённая на число чеков N. Гость принёс
s рублей и k чеков; без него остаётся S − s рублей на N − k чеков:

(S − s) / (N − k) = (1 174 730 − 11 750) / (2843 − 20) = 1 162 980 / 2823 = 411,97.

Сумму и счёт можно вычесть, как в [статье 9](https://hammerhall.io/ledger/algorithms/9-sliding-window):
вошёл — прибавь, вышел — вычти.

```java
/** Средний чек без группы left — из итогов всех: (S − s) / (N − k). Одна операция. */
double checkWithout(Sales totals, Sales left) {
    Sales group = take(left);
    return (double) (totals.revenue() - group.revenue()) / (totals.count() - group.count());
}
```

```java
operations = 0;
Sales totals = totalsOf(guests);
IO.println("средний чек всех " + twoPlaces(totals.check()) + "; операций " + operations);
operations = 0;
double withoutFromTotals = checkWithout(totals, leaving);
IO.println("без гостя " + card + " из итогов: " + twoPlaces(withoutFromTotals) + ", операций "
        + operations);
```

```
средний чек всех 413.20; операций 294
без гостя 97 из итогов: 411.97, операций 1
```

Ответ тот же. Но на один вопрос итоги не выгодны: 294 операции и ещё
одна — 295 против 293. Они окупаются, когда вопросов много, как префиксные
суммы статьи 9: проход один, вопрос — одна операция.

⚠️ Вычитай из обеих сумм. Убери только рубли — выйдет
1 162 980 / 2843 = 409,07: гостя нет, а его 20 чеков остались
в знаменателе (пункт 2 «Сделай руками»). Группа одна — N − k = 0,
и `double` ответит NaN (статья 11): проверь знаменатель до деления.

### Кто сдвигает средний чек сильнее всех

Чей уход сдвинул бы средний чек сильнее всего? Сдвиг — средний чек без
гостя минус средний чек всех (в статье 16 сдвигом звали другое —
прибавку ко всем значениям). У гостя 97 он 411,97 − 413,20 = −1,23 ₽.
Из итогов сдвиг любого гостя — одна операция:

```java
/** Сдвиг: на сколько рублей средний чек без группы отличается от среднего чека всех. */
record CheckShift(Sales group, double rubles) {

    /** Сдвиг без знака: вниз и вверх — одинаково сильно. */
    double abs() {
        return Math.abs(rubles);
    }
}
```

```java
double average = totals.check();
List<CheckShift> shifts = guests.stream()
        .map(guest -> new CheckShift(guest, checkWithout(totals, guest) - average))
        .toList();
shifts.stream()
        .sorted(Comparator.comparingDouble(CheckShift::abs).reversed())
        .limit(6)
        .forEach(guestShift -> IO.println("  " + guestShift.group() + ", чек "
                + twoPlaces(guestShift.group().check()) + ", сдвиг " + twoPlaces(guestShift.rubles())));
```

Последняя строка вывода — сдвиги трёх самых щедрых, код —
в «Примере целиком»:

```
  Sales[key=97, revenue=11750, count=20], чек 587.50, сдвиг -1.23
  Sales[key=241, revenue=8070, count=12], чек 672.50, сдвиг -1.10
  Sales[key=134, revenue=9440, count=16], чек 590.00, сдвиг -1.00
  Sales[key=156, revenue=4860, count=18], чек 270.00, сдвиг 0.91
  Sales[key=33, revenue=6360, count=21], чек 302.86, сдвиг 0.82
  Sales[key=240, revenue=8070, count=14], чек 576.43, сдвиг -0.81
самые щедрые: [97 — сдвиг -1.23, 264 — сдвиг -0.30, 265 — сдвиг -0.44]
```

Сильнее всех — снова гость 97, а дальше порядок свой. Гость 241 по тратам
лишь двадцатый ([статья 14](https://hammerhall.io/ledger/algorithms/14-ranks-and-ties)). Без гостя
156 с его 4860 ₽ средний чек вырастет на 0,91 ₽. А второй по тратам,
гость 264 с 10 760 ₽, сдвигает его всего на 0,30 ₽ вниз.

Почему так, видно из взвешенного среднего статьи 12. Средний чек
всех m — смесь: N − k чеков остальных со средним m′ и k чеков гостя
со средним c, m = ((N − k) · m′ + k · c) / N. Отсюда
m′ = (N · m − k · c) / (N − k), и сдвиг:

m′ − m = k · (m − c) / (N − k).

Он растёт с числом чеков гостя k и с тем, насколько его средний чек c
далёк от m. Гость 156 — 18 чеков по 270 ₽ в среднем:
18 · (413,20 − 270) / 2825 = 0,91. У гостя 264 чеков 24, но средний —
448,33 ₽, недалеко от 413,20. Траты — произведение k · c, а сдвигу
важны оба множителя порознь. Гости 240 и 241 потратили поровну,
по 8070 ₽: у 241-го 12 чеков по 672,50 в среднем — сдвиг −1,10,
у 240-го 14 по 576,43 — −0,81.

🔑 Сумму и счёт можно вычесть: опора без одного — из итогов, одной
операцией. У отношения сумм вычитай из обеих. Сильнее всех средний чек
сдвигает не обязательно самый щедрый, а тот, у кого много чеков, далёких
от среднего.

---

## Часть 2. Максимум и медиана без одного

### Максимум не вычесть

Если день 21 — случайность, какой день лучший без него? Из максимума
не вычтешь: зная 47 280 ₽, следующего не узнать. Так в статье 9 из окна
не вычитался гость. Нужно помнить второго лучшего. Это top-k статьи 15
на два места, только кучи не нужно:

```java
/** Два лучших по выручке: first — лучший, second — следующий за ним. */
record TwoBest(Sales first, Sales second) {}

/** Два лучших за один проход. При равной выручке first — тот, кто раньше; у одной группы second — null. */
TwoBest twoBest(List<Sales> groups) {
    Sales first = groups.get(0);
    Sales second = null;
    for (Sales group : groups.subList(1, groups.size())) {
        if (group.revenue() > first.revenue()) {
            second = first;                                    // прежний лучший — теперь второй
            first = group;
        } else if (second == null || group.revenue() > second.revenue()) {
            second = group;
        }
    }
    return new TwoBest(first, second);
}

/** Лучший без группы left: ушёл лучший — его место занимает второй, иначе лучший остаётся. */
Sales bestWithout(TwoBest top, Sales left) {
    return top.first().key() == left.key() ? top.second() : top.first();
}
```

Новый лучше лучшего — прежний становится вторым, иначе новый спорит
только со вторым. Равный лучшему встаёт вторым, и без первого ответ
не теряется (пункт 5 «Сделай руками»). Два лучших переходят от шага
к шагу — это состояние, а для него, как в статье 10 «Стримов», честнее
цикл.

```java
List<Sales> days = salesBy(orders, Order::day);
TwoBest top = twoBest(days);
IO.println("два лучших: " + top.first() + " и " + top.second());
IO.println("лучший без дня 21 — день " + bestWithout(top, days.get(20)).key()      // место 20 — день 21
        + ", без дня 2 — день " + bestWithout(top, days.get(1)).key());
```

```
два лучших: Sales[key=21, revenue=47280, count=101] и Sales[key=2, revenue=46970, count=105]
лучший без дня 21 — день 2, без дня 2 — день 21
```

Без дня 21 лучший — день 2, 46 970 ₽; без любого другого — 21-й.
Проход один, а ответ «лучший без x» — одно сравнение номеров.

### Медиана — соседнее место

Медиану тоже не вычтешь, но статья 13 дала другое: отсортировал ряд
один раз — и любое место стоит одного `get`. Убери значение — всё правее
сдвинется на место влево. Значит, медиана без значения с места `skip`
берётся по местам, без новой сортировки:

```java
/** Медиана ряда без места skip. Ряд не трогаем: место i остатка — место i или i + 1 в полном ряду. */
double medianWithout(List<Integer> sorted, int skip) {
    int restSize = sorted.size() - 1;                          // в остатке на одно значение меньше
    int lower = (restSize - 1) / 2;                            // середины остатка; у нечётного — одна
    int upper = restSize / 2;
    int lowerPlace = lower < skip ? lower : lower + 1;         // место в полном ряду
    int upperPlace = upper < skip ? upper : upper + 1;
    return (sorted.get(lowerPlace) + sorted.get(upperPlace)) / 2.0;
}
```

У остатка нечётной длины `(restSize - 1) / 2` и `restSize / 2` совпадают,
и среднее двух — само значение. Ряд `dayRevenue` — выручка дней
по возрастанию. Его код и `median` из статьи 13 — в «Примере целиком».

```
места 14 и 15: 38610 и 38780, медиана 38695.0
без дня 21 — 38610.0, без дня 9 — 38780.0
```

Места — с нуля. У 30 дней середины — места 14 и 15, медиана —
(38 610 + 38 780) / 2 = 38 695. Без одного дня остаётся 29, середина —
место 14 остатка. День 21 стоит на месте 29, правее середины, и место 14
остатка — место 14 ряда: 38 610. День 9 с 33 670 ₽ стоит на месте 3:
всё правее сдвинулось, и место 14 остатка — место 15 ряда, 38 780.

Место дня нашёл `indexOf` — первое совпадение; в JDK 25 — проходом
по ряду, документация способа не обещает. Для одного дня проход дешевле
новой сортировки, а без каждого дня обходи места по порядку: `indexOf`
на каждом — снова квадрат. Из равных `indexOf` отдаст первое, и это
не важно: убери любое из равных — остаток тот же.

💡 Пересчёт без каждого значения по очереди в статистике зовут «складным
ножом» (jackknife): чем сильнее гуляют пересчёты, тем меньше можно верить
числу, посчитанному по выборке. На медиане нож подводит — пример есть
у Б. Эфрона (1979). У ряда чётной длины пересчёты дают всего два числа,
левую и правую середину, у 30 дней — 38 610 и 38 780, и такой разброс
о медиане говорит мало.

---

## Часть 3. Сравни с остальными

### День против самого себя

В статье 16 z дня 21 — (47 280 − 39 157,67) / 4118,68 = 1,97. Но в среднюю
и в σ входит и сам день 21: он тянет среднюю к себе и раздувает σ —
выброс прячет себя сам (статья 16). Честнее сравнить день с остальными
29. У простой средней знаменатель — число значений, и средняя без x —
(S − x) / (n − 1) = (1 174 730 − 47 280) / 29 = 38 877,59 ₽.

σ остальных — тоже из итогов: здесь это средняя m и сумма квадратов
отклонений всех 30 дней, два прохода статьи 16. Шаг Уэлфорда:
к остальным со средней m′ пришло x — средняя стала m, а к сумме квадратов
прибавилось (x − m′) · (x − m). Прочти шаг назад:

* средняя остальных m′ = m − (x − m) / (n − 1) — та же (S − x) / (n − 1),
  записанная через m: S = n · m;
* их сумма квадратов — сумма всех минус (x − m) · (x − m′).

Руками на чеках 300, 400, 500 из статьи 16: m = 400, сумма квадратов
20 000. Без 500: m′ = 400 − 100 / 2 = 350, сумма — 20 000 − 100 · 150 =
5000. Столько и держал Уэлфорд после чеков 300 и 400: (−50)² + 50² = 5000.

```java
/** z-оценка x против остальных: их средняя и сумма квадратов — из итогов всех, шаг Уэлфорда назад. */
double zAgainstRest(double x, int n, double baseline, double squares) {
    double restMean = baseline - (x - baseline) / (n - 1);              // средняя остальных n − 1
    double restSquares = squares - (x - baseline) * (x - restMean);     // их сумма квадратов отклонений
    return (x - restMean) / Math.sqrt(restSquares / (n - 1));           // σ остальных: делим на их число
}
```

Сумму квадратов делим на число значений, как в статье 16, — у остальных
их n − 1. `mean` и `squaredDeviations` — из статьи 16, без счётчика.

⚠️ Шаг назад — вычитание. Держит x почти всю сумму квадратов — остаток
теряет знаки, у равных остальных выйдет 0 или меньше нуля. Проверь его
до корня, как σ = 0 в статье 16.

```java
double[] revenue = days.stream().mapToDouble(Sales::revenue).toArray();
double baseline = mean(revenue);
double squares = squaredDeviations(revenue, baseline);
double spread = Math.sqrt(squares / revenue.length);
double day21 = days.get(20).revenue();
IO.println("день 21: против всех z " + twoPlaces((day21 - baseline) / spread) + ", против остальных "
        + twoPlaces(zAgainstRest(day21, revenue.length, baseline, squares)));
```

Вторая строка — проверка двумя проходами по 29 дням (код — в «Примере
целиком»).

```
день 21: против всех z 1.97, против остальных 2.16
остальные 29 заново: средняя 38877.59, σ 3898.10, z 2.16
```

У остальных средняя ниже на 280,08 ₽ — это (x − m) / (n − 1) =
8122,33 / 29, σ — 3898,10 вместо 4118,68, и z дня 21 — 2,16.

### Два необычных дня

Тот же вопрос — обо всех днях месяца (код — в «Примере целиком»).
В строке — день, его z против всех и против остальных:

```
против остальных |z| > 2: [2: 1.90 → 2.06, 21: 1.97 → 2.16]
```

За две σ вышли дни 2 и 21, а против всех, в статье 16, — ни одного:
данные те же, вопрос другой. У выброса разница огромна: день 21
с выручкой в миллион — 5,38 против всех, у потолка √(n − 1) статьи 16,
и 246,56 против остальных (пункт 6 «Сделай руками»).

🔑 Сравнивай значение с опорой, которую оно само не двигало. Средняя и σ
остальных — из итогов всех и шага Уэлфорда назад, без нового прохода.

---

## Часть 4. Цена

Мера — операции части 1. Вопрос — средний чек без каждой группы
по очереди. Заново — для каждой из n групп сложить остальные n − 1:
n·(n−1). Из итогов — проход ради итогов, n, и по операции на группу,
ещё n: 2n. Это две фазы статьи 12: сначала итоги, потом каждый.

Конец `main` (код — в «Примере целиком») считает оба способа и сверяет
ответы на днях месяца и года, `orders(42, 300, 365)`, и на гостях месяцев
для 300…8000 номеров карт:

```
дней 30: заново 870 операций, из итогов 60
дней 365: заново 132860 операций, из итогов 730
гостей 294: заново 86142 операций, из итогов 588
гостей 982: заново 963342 операций, из итогов 1964
гостей 1950: заново 3800550 операций, из итогов 3900
гостей 3916: заново 15331140 операций, из итогов 7832
гостей 7821: заново 61160220 операций, из итогов 15642
```

Ответы совпали везде — иначе строка сказала бы «ответы разные»: оба
способа делят одни и те же целые. Заново — ровно n·(n−1):
30 · 29 = 870, 365 · 364 = 132 860. Из итогов — ровно 2n.

Дней в году в 12,2 раза больше: итоги подорожали во столько же,
60 → 730, а пересчёт — в 152,7 раза. С гостями, от 982, каждое удвоение
карт делает пересчёт почти вчетверо дороже, а итоги почти ровно вдвое.
Пересчёт дороже итогов ровно в (n−1)/2 раза: в 146,5 на 294 гостях,
в 3910 на 7821.

Что не вычитается, тоже обходится без квадрата: два лучших — один
проход, медиана — одна сортировка и обход её мест, z против остальных —
два прохода и шаг назад на каждого.

🔑 Без каждого заново — n·(n−1), квадрат. Итоги и вычитание — 2n:
опору, которая вычитается, не пересчитывают.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Что такое исключение по одному? Почему на один вопрос итоги
   не дешевле пересчёта, а на все 294 — в 146,5 раза дешевле?
2. В кофейне 10 чеков на 4000 ₽. Уходит гость с двумя чеками на 1200 ₽
   за оба. Каким станет средний чек? А если вычесть только рубли?
3. Почему гость 156 с тратами 4860 ₽ сдвигает средний чек сильнее, чем
   гость 264 с 10 760 ₽? Почему гости 240 и 241 с равными тратами
   сдвигают его по-разному?
4. Почему из итогов вычитаются сумма и счёт, но не максимум? Что
   помнит `twoBest` и что будет при ничьей?
5. Какая медиана у ряда 10, 20, 30, 40 без 40? А без 10? Почему
   сортировать заново не нужно?
6. Почему z дня 21 против всех — 1,97, а против остальных — 2,16?
7. Чеки 300, 400, 500: средняя 400, сумма квадратов отклонений 20 000.
   Найди шагом Уэлфорда назад среднюю и сумму квадратов без 300 и z
   чека 300 против остальных.
8. Сколько операций стоит средний чек без каждой группы заново и из
   итогов? Во сколько раз подорожает каждый способ, если групп вдвое
   больше?

---

## Реши в кузнице

Задачи на опору без одного элемента — в кузнице Stream Forge на платформе
Hammerhall, на странах мира:

* [`WldMind0026`](https://hammerhall.io/forge/stream-forge/task/WldMind0026) · по подписке;
* [`WldMind0034`](https://hammerhall.io/forge/stream-forge/task/WldMind0034) · по подписке;
* [`WldMind0038`](https://hammerhall.io/forge/stream-forge/task/WldMind0038) · по подписке.

## Что дальше

[Статья 19](https://hammerhall.io/ledger/algorithms/19-correlation) — корреляция и регрессия:
идут ли вместе две величины — число заказов дня и его выручка — и как
провести прямую через точки.

## Первоисточники

* [Class Collectors — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html) —
  `teeing`: каждый элемент обрабатывают оба коллектора, потом функция
  сводит ответы.
* [Interface List — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/List.html) —
  `indexOf`: место первого совпадения.
* [Jackknife resampling — Wikipedia](https://en.wikipedia.org/wiki/Jackknife_resampling) —
  оценка без каждого значения по очереди; Кенуй, 1949, и Тьюки, 1958.
* B. Efron. [Bootstrap Methods: Another Look at the Jackknife](https://doi.org/10.1214/aos/1176344552),
  *The Annals of Statistics*, 1979 — «складной нож» и медиана.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу из статьи 12,
печать чисел, счётчик операций, итоги и средний чек без группы — заново
и из итогов, сдвиг, два лучших, медиана без места, средняя и сумма
квадратов из статьи 16, z против остальных и замер цены. Методы и `main` —
без класса вокруг: в Java 25 такой файл сам становится классом,
а `void main()` без `public static` и без параметров — точкой входа.
Сохрани файл как `Coffee.java` и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает несколько секунд: в конце он 7821 раз заново
складывает траты гостей месяца для 8000 карт. Если вместо русских букв
в выводе вопросы или кракозябры, запусти с явной кодировкой — аргументы
в кавычках, так их поймёт и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 18 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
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

long operations = 0;   // сколько раз взяли продажи группы: прибавить или вычесть; только для наблюдения

/** Продажи группы — чтобы прибавить к итогам или вычесть из них. Вызов — одна операция. */
Sales take(Sales group) {
    operations++;
    return group;
}

/** Итоги — продажи всех групп вместе, за один проход. Ключ 0: ни дня, ни карты с таким номером нет. */
Sales totalsOf(List<Sales> groups) {
    return groups.stream()
            .map(this::take)
            .collect(teeing(summingInt(Sales::revenue), summingInt(Sales::count),
                    (allRevenue, allCount) -> new Sales(0, allRevenue, allCount)));
}

/** Средний чек без группы left — заново: итоги всех остальных групп. */
double checkWithoutAgain(List<Sales> groups, Sales left) {
    List<Sales> rest = groups.stream().filter(group -> group.key() != left.key()).toList();
    return totalsOf(rest).check();
}

/** Средний чек без группы left — из итогов всех: (S − s) / (N − k). Одна операция. */
double checkWithout(Sales totals, Sales left) {
    Sales group = take(left);
    return (double) (totals.revenue() - group.revenue()) / (totals.count() - group.count());
}

/** Сдвиг: на сколько рублей средний чек без группы отличается от среднего чека всех. */
record CheckShift(Sales group, double rubles) {

    /** Сдвиг без знака: вниз и вверх — одинаково сильно. */
    double abs() {
        return Math.abs(rubles);
    }
}

/** Два лучших по выручке: first — лучший, second — следующий за ним. */
record TwoBest(Sales first, Sales second) {}

/** Два лучших за один проход. При равной выручке first — тот, кто раньше; у одной группы second — null. */
TwoBest twoBest(List<Sales> groups) {
    Sales first = groups.get(0);
    Sales second = null;
    for (Sales group : groups.subList(1, groups.size())) {
        if (group.revenue() > first.revenue()) {
            second = first;                                    // прежний лучший — теперь второй
            first = group;
        } else if (second == null || group.revenue() > second.revenue()) {
            second = group;
        }
    }
    return new TwoBest(first, second);
}

/** Лучший без группы left: ушёл лучший — его место занимает второй, иначе лучший остаётся. */
Sales bestWithout(TwoBest top, Sales left) {
    return top.first().key() == left.key() ? top.second() : top.first();
}

/** Медиана отсортированного ряда: середина; при чётном n — среднее двух средних, как в статье 13. */
double median(List<Integer> sorted) {
    int n = sorted.size();
    if (n % 2 == 1) {
        return sorted.get(n / 2);
    }
    return (sorted.get(n / 2 - 1) + sorted.get(n / 2)) / 2.0;
}

/** Медиана ряда без места skip. Ряд не трогаем: место i остатка — место i или i + 1 в полном ряду. */
double medianWithout(List<Integer> sorted, int skip) {
    int restSize = sorted.size() - 1;                          // в остатке на одно значение меньше
    int lower = (restSize - 1) / 2;                            // середины остатка; у нечётного — одна
    int upper = restSize / 2;
    int lowerPlace = lower < skip ? lower : lower + 1;         // место в полном ряду
    int upperPlace = upper < skip ? upper : upper + 1;
    return (sorted.get(lowerPlace) + sorted.get(upperPlace)) / 2.0;
}

/** Средняя ряда. */
double mean(double[] values) {
    return Arrays.stream(values).average().orElseThrow();
}

/** Сумма квадратов отклонений от средней baseline. */
double squaredDeviations(double[] values, double baseline) {
    return Arrays.stream(values).map(x -> (x - baseline) * (x - baseline)).sum();
}

/** z-оценка x против остальных: их средняя и сумма квадратов — из итогов всех, шаг Уэлфорда назад. */
double zAgainstRest(double x, int n, double baseline, double squares) {
    double restMean = baseline - (x - baseline) / (n - 1);              // средняя остальных n − 1
    double restSquares = squares - (x - baseline) * (x - restMean);     // их сумма квадратов отклонений
    return (x - restMean) / Math.sqrt(restSquares / (n - 1));           // σ остальных: делим на их число
}

/** Средний чек без каждой группы — заново: для каждой сложить все остальные. */
List<Double> withoutEachAgain(List<Sales> groups) {
    return groups.stream().map(left -> checkWithoutAgain(groups, left)).toList();
}

/** Средний чек без каждой группы — из итогов: проход ради итогов, потом по операции на группу. */
List<Double> withoutEach(List<Sales> groups) {
    Sales totals = totalsOf(groups);
    return groups.stream().map(left -> checkWithout(totals, left)).toList();
}

/** Цена: операции обоих способов на одном ряду групп; ответы сверяются. */
void cost(String label, List<Sales> groups) {
    operations = 0;
    List<Double> eachAgain = withoutEachAgain(groups);
    long againWork = operations;
    operations = 0;
    List<Double> eachFromTotals = withoutEach(groups);
    IO.println(label + " " + groups.size() + ": заново " + againWork + " операций, из итогов " + operations
            + (eachAgain.equals(eachFromTotals) ? "" : " (ответы разные)"));
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    List<Sales> guests = salesBy(orders, Order::guest);

    // 1. Средний чек без гостя 97 — заново и из итогов
    int card = 97;
    Sales leaving = guests.stream().filter(guest -> guest.key() == card).findFirst().orElseThrow();
    operations = 0;
    double withoutAgain = checkWithoutAgain(guests, leaving);
    IO.println("без гостя " + card + " заново: " + twoPlaces(withoutAgain) + ", операций " + operations);
    operations = 0;
    Sales totals = totalsOf(guests);
    IO.println("средний чек всех " + twoPlaces(totals.check()) + "; операций " + operations);
    operations = 0;
    double withoutFromTotals = checkWithout(totals, leaving);
    IO.println("без гостя " + card + " из итогов: " + twoPlaces(withoutFromTotals) + ", операций "
            + operations);

    // 2. Кто сильнее всех сдвигает средний чек: сдвиг без каждого гостя — из итогов
    double average = totals.check();
    List<CheckShift> shifts = guests.stream()
            .map(guest -> new CheckShift(guest, checkWithout(totals, guest) - average))
            .toList();
    shifts.stream()
            .sorted(Comparator.comparingDouble(CheckShift::abs).reversed())
            .limit(6)
            .forEach(guestShift -> IO.println("  " + guestShift.group() + ", чек "
                    + twoPlaces(guestShift.group().check()) + ", сдвиг " + twoPlaces(guestShift.rubles())));
    IO.println("самые щедрые: " + guests.stream()
            .sorted(Comparator.comparingInt(Sales::revenue).reversed())
            .limit(3)
            .map(guest -> guest.key() + " — сдвиг " + twoPlaces(checkWithout(totals, guest) - average))
            .toList());

    // 3. Лучший день без одного: помнить два лучших
    List<Sales> days = salesBy(orders, Order::day);
    TwoBest top = twoBest(days);
    IO.println("два лучших: " + top.first() + " и " + top.second());
    IO.println("лучший без дня 21 — день " + bestWithout(top, days.get(20)).key()      // место 20 — день 21
            + ", без дня 2 — день " + bestWithout(top, days.get(1)).key());

    // 4. Медиана выручки дня без одного: соседнее место
    List<Integer> dayRevenue = days.stream().map(Sales::revenue).sorted().toList();
    IO.println("места 14 и 15: " + dayRevenue.get(14) + " и " + dayRevenue.get(15)
            + ", медиана " + median(dayRevenue));
    IO.println("без дня 21 — " + medianWithout(dayRevenue, dayRevenue.indexOf(days.get(20).revenue()))
            + ", без дня 9 — " + medianWithout(dayRevenue, dayRevenue.indexOf(days.get(8).revenue())));

    // 5. День против остальных: z без него самого
    double[] revenue = days.stream().mapToDouble(Sales::revenue).toArray();
    double baseline = mean(revenue);
    double squares = squaredDeviations(revenue, baseline);
    double spread = Math.sqrt(squares / revenue.length);
    double day21 = days.get(20).revenue();
    IO.println("день 21: против всех z " + twoPlaces((day21 - baseline) / spread) + ", против остальных "
            + twoPlaces(zAgainstRest(day21, revenue.length, baseline, squares)));
    double[] others = days.stream().filter(day -> day.key() != 21).mapToDouble(Sales::revenue).toArray();
    double othersMean = mean(others);
    double othersSpread = Math.sqrt(squaredDeviations(others, othersMean) / others.length);
    IO.println("остальные " + others.length + " заново: средняя " + twoPlaces(othersMean)
            + ", σ " + twoPlaces(othersSpread) + ", z " + twoPlaces((day21 - othersMean) / othersSpread));
    IO.println("против остальных |z| > 2: " + days.stream()
            .filter(day -> Math.abs(zAgainstRest(day.revenue(), revenue.length, baseline, squares)) > 2)
            .map(day -> day.key() + ": " + twoPlaces((day.revenue() - baseline) / spread)
                    + " → " + twoPlaces(zAgainstRest(day.revenue(), revenue.length, baseline, squares)))
            .toList());

    // 6. Цена: средний чек без каждой группы — заново и из итогов; дни месяца и года, гости
    cost("дней", days);
    cost("дней", salesBy(orders(42, 300, 365), Order::day));
    for (int n : List.of(300, 1000, 2000, 4000, 8000)) {
        cost("гостей", salesBy(orders(42, n, 30), Order::guest));
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки `без гостя 97 из итогов: 411.97, операций 1`,
   `против остальных |z| > 2: [2: 1.90 → 2.06, 21: 1.97 → 2.16]`
   и последнюю строку цены. Остальное тоже совпадёт до символа.
2. В методе `checkWithout` замени `(totals.count() - group.count())`
   на `totals.count()` — вычти только рубли. Строка гостя 97 станет
   `без гостя 97 из итогов: 409.07, операций 1`, а шестёрка по сдвигу —
   шестёркой по тратам: 97, 264, 265, 182, 234 и 134, как десятка
   статьи 15. Без вычета чеков сдвиг — просто −s / N: траты гостя,
   делённые на чеки месяца. Строки цены скажут `(ответы разные)`.
   Верни как было.
3. В блоке `// 1.` замени `int card = 97;` на `int card = 156;`. Выйдет
   `без гостя 156 заново: 414.11, операций 293`: без гостя средний чек
   вырос — его чеки дешевле среднего. Верни 97.
4. Проверь вопросы 5 и 7 «Проверь себя»: добавь в конец `main` строки
   `IO.println(zAgainstRest(300, 3, 400, 20_000));` и
   `IO.println(medianWithout(List.of(10, 20, 30, 40), 3) + " и " + medianWithout(List.of(10, 20, 30, 40), 0));`.
   Выйдет `-3.0` и `20.0 и 30.0`. У чеков 400 и 500 средняя 450 и σ 50:
   (300 − 450) / 50 = −3. Без 40 остаются 10, 20, 30 — середина 20,
   без 10 — 30. Убери строки.
5. Ничья: добавь в конец `main` строки

   ```java
   List<Sales> tie = List.of(new Sales(1, 500, 1), new Sales(2, 500, 1), new Sales(3, 300, 1));
   IO.println(twoBest(tie) + "; без дня 1 — " + bestWithout(twoBest(tie), tie.get(0)));
   ```

   Выйдет `TwoBest[first=Sales[key=1, revenue=500, count=1], second=Sales[key=2, revenue=500, count=1]]; без дня 1 — Sales[key=2, revenue=500, count=1]`:
   равный первому стал вторым, и без дня 1 лучший — день 2 с теми же
   500 ₽. Убери строки.
6. Добавь в конец `main` строки

   ```java
   double[] spike = revenue.clone();
   spike[20] = 1_000_000;                                     // день 21 — миллион, как в статье 16
   double spikeMean = mean(spike);
   double spikeSquares = squaredDeviations(spike, spikeMean);
   IO.println(twoPlaces((spike[20] - spikeMean) / Math.sqrt(spikeSquares / spike.length)) + " и "
           + twoPlaces(zAgainstRest(spike[20], spike.length, spikeMean, spikeSquares)));
   ```

   `clone()` — копия массива, сам `revenue` не меняется. Выйдет
   `5.38 и 246.56`: против всех день-миллион упёрся в потолок
   √29 ≈ 5,39 из статьи 16, против остальных потолка нет. В статье 16
   со старыми средней и σ выходило 233,29: в них ещё сидел день 21
   со своими 47 280 ₽. Убери строки.
7. В блоке `// 6.` после строки года добавь
   `cost("дней", salesBy(orders(42, 300, 730), Order::day));` — два года.
   Появится строка `дней 730: заново 532170 операций, из итогов 1460`:
   дней вдвое больше, чем в году, — пересчёт заново дороже в 4,01 раза
   (532 170 / 132 860), итоги — ровно вдвое. Верни как было.
