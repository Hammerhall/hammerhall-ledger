# Ранги и ничьи

> «Опора и отклонение» · статья 14 · читать минут 25
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Пригодятся `thenComparing`, `reversed`
> и устойчивая сортировка из [статьи 3 «Стримов»](https://hammerhall.io/ledger/streams/3-sorting),
> правило ничьей [статьи 3](https://hammerhall.io/ledger/algorithms/3-all-pairs), проход
> с соседом [статьи 7](https://hammerhall.io/ledger/algorithms/7-sort-and-scan), `salesBy`
> из [статьи 12](https://hammerhall.io/ledger/algorithms/12-two-passes) и перцентиль
> [статьи 13](https://hammerhall.io/ledger/algorithms/13-median-and-percentiles).
>
> **Что будет.** Какой ранг у гостя, если ещё двое потратили столько
> же: правила 1-2-3-4, 1-2-2-4 и 1-2-2-3; почему сквозной номер гостя 17
> бывает 177, 178 или 179, а ранг у него один; как раздать ранги всем
> одним проходом после сортировки — на 8000 номерах карт в 619 раз
> дешевле; что значит «обошёл 39,1 % гостей» и зачем ранг 20,5.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем ранг

Хозяйка «Наковальни» пишет гостям письма по итогам месяца: гостю
с картой 17 — не только «вы потратили 2950 ₽», но и каким он был
по щедрости. А двадцати самым щедрым подарит по десерту. Опора здесь
не среднее, как в статье 12, а весь ряд: о госте судят по тому, сколько
гостей его обошли.

Ранг — номер в ряду, выстроенном по величине, с единицы; он уже был
в «ближайшем ранге» статьи 13. Там ряд шёл от дешёвых чеков, здесь —
от самого щедрого гостя: у него ранг 1. Не путай с местом i из статей
7–9: место — номер в списке, с нуля. Пока траты у всех разные, ранг —
место плюс один. Сложности начинаются, когда двое потратили поровну.

Траты гостей — продажи по номеру карты из статьи 12,
`salesBy(orders, Order::guest)`. Запись `Sales` — без среднего чека,
он здесь не нужен:

```java
/** Продажи группы заказов: ключ (день или номер карты гостя), выручка в рублях, число заказов. */
record Sales(int key, int revenue, int count) {}
```

`key` — номер карты, `revenue` — траты гостя за месяц, `count` — число
его заказов. Данные — тот же месяц, `orders(42, 300, 30)`:

```java
List<Sales> guests = salesBy(orders, Order::guest);
long distinctSums = guests.stream().map(Sales::revenue).distinct().count();
LongSummaryStatistics tieStats = tiesOf(guests);
IO.println("гостей " + guests.size() + ", разных сумм " + distinctSums + "; ничьих " + tieStats.getCount()
        + ", гостей в них " + tieStats.getSum() + ", самая большая — на " + tieStats.getMax());
```

```
гостей 294, разных сумм 258; ничьих 32, гостей в них 68, самая большая — на 4
```

Ничья — двое и больше с одинаковыми тратами. `tiesOf` считает, сколько
гостей у каждой такой суммы, и собирает сводку `summaryStatistics`
из статьи 8 «Стримов» — `LongSummaryStatistics`, потому что `counting()`
считает в `Long`; код — в «Примере целиком». На 294 гостя — 258 сумм;
32 из них делят двое и больше, всего 68 гостей, самая большая ничья —
на четверых. Одна из ничьих — у гостя 17.

---

## Часть 1. Три правила

### Четыре гостя

Четверо: А потратил 900 ₽, Б и В — по 700, Г — 500. Какой ранг у Б и В
и кто тогда Г — третий или четвёртый? Правил три, и есть четвёртый
ответ — средний ранг:

| правило | А, 900 | Б, 700 | В, 700 | Г, 500 | в SQL |
|---|---|---|---|---|---|
| сквозной номер | 1 | 2 | 3 | 4 | `ROW_NUMBER` |
| спортивный ранг | 1 | 2 | 2 | 4 | `RANK` |
| плотный ранг | 1 | 2 | 2 | 3 | `DENSE_RANK` |
| средний ранг | 1 | 2,5 | 2,5 | 4 | — |

**Сквозной номер** — у каждого свой, подряд, как в очереди; кто из Б
и В второй, решают не траты. **Спортивный ранг** — равным один ранг,
а следующий пропускает занятые номера. Так считают места
на соревнованиях: двое разделили второе место — следующий четвёртый.
**Плотный ранг** — равным один ранг, следующий — сразу за ним.
**Средний ранг** — равным среднее их сквозных номеров; зачем он —
в части 3.

В SQL первые три — готовые функции с этими именами, в Java готовых нет:
пишем сами, это несколько строк.

### Счёт больших

Спортивный ранг — 1 плюс сколько потратили строго больше: у Г больше
потратили трое, ранг 4. Плотный — 1 плюс сколько разных сумм строго
больше: у Г это 900 и 700, ранг 3. Спортивный считает гостей,
плотный — суммы.

Сравнения двух трат считает поле `comparisons`, как в статье 13, —
только для наблюдения: по нему в части 4 мерим цену.

```java
long comparisons = 0;   // сколько раз сравнили траты двух гостей — только для наблюдения

/** Потратил ли a строго больше, чем b. Вызов — одно сравнение. */
boolean more(Sales a, Sales b) {
    comparisons++;
    return a.revenue() > b.revenue();
}

/** Спортивный ранг гостя: 1 + сколько гостей потратили строго больше. */
long rankOf(List<Sales> guests, Sales guest) {
    return 1 + guests.stream().filter(other -> more(other, guest)).count();
}

/** Плотный ранг гостя: 1 + сколько разных сумм строго больше его трат. */
long denseRankOf(List<Sales> guests, Sales guest) {
    return 1 + guests.stream().filter(other -> more(other, guest)).map(Sales::revenue).distinct().count();
}
```

`distinct` оставляет каждую сумму по одному разу. Номер карты —
переменная `main`: `int card = 17;`.

```java
Sales chosen = guests.stream().filter(guest -> guest.key() == card).findFirst().orElseThrow();
List<Sales> tied = guests.stream().filter(guest -> guest.revenue() == chosen.revenue()).toList();
IO.println("траты как у гостя " + card + ": " + tied);
IO.println("спортивный ранг " + rankOf(guests, chosen) + ", плотный " + denseRankOf(guests, chosen));
```

```
траты как у гостя 17: [Sales[key=17, revenue=2950, count=10], Sales[key=129, revenue=2950, count=11], Sales[key=185, revenue=2950, count=8]]
спортивный ранг 177, плотный 159
```

Гости 17, 129 и 185 потратили по 2950 ₽. Больше потратили 176 гостей —
спортивный ранг 177. Разных сумм у этих 176 гостей 158 — плотный ранг
159: ничьи выше гостя 17 съели 18 номеров. Порядок, в котором стоят
равные, на оба ранга не влияет: у гостей 129 и 185 они те же.

### Сквозной номер решает второй ключ

Сквозной номер — место в отсортированном списке плюс один:

```java
/** Порядок «щедрые — раньше»: по убыванию трат. Равные траты он не различает. */
static final Comparator<Sales> MORE_FIRST = Comparator.comparingInt(Sales::revenue).reversed();

/** Сквозной номер гостя: место в списке, отсортированном по comparator, плюс один. */
int rowNumberOf(List<Sales> guests, Sales guest, Comparator<Sales> comparator) {
    return guests.stream().sorted(comparator).toList().indexOf(guest) + 1;
}
```

Порядок среди равных задаёт второй ключ — `thenComparing` из статьи 3
«Стримов»:

```java
// при равных тратах выше тот, у кого больше заказов; или тот, у кого больше номер карты
Comparator<Sales> byVisits = MORE_FIRST.thenComparing(Comparator.comparingInt(Sales::count).reversed());
Comparator<Sales> byCardDown = MORE_FIRST.thenComparing(Comparator.comparingInt(Sales::key).reversed());
IO.println("сквозной номер: без второго ключа " + rowNumberOf(guests, chosen, MORE_FIRST)
        + ", по заказам " + rowNumberOf(guests, chosen, byVisits)
        + ", по номеру карты с конца " + rowNumberOf(guests, chosen, byCardDown));
```

```
сквозной номер: без второго ключа 177, по заказам 178, по номеру карты с конца 179
```

По заказам гость 17 второй из троих: у гостей 129, 17 и 185 заказов
11, 10 и 8. По номеру карты с конца он последний. `reversed()`
стоит в скобках, у второго ключа; в конце цепочки он развернул бы весь
порядок — ловушка статьи 3 «Стримов».

⚠️ «Без второго ключа» — тоже правило, только спрятанное. Сортировка
в стриме устойчивая: равные сохраняют порядок источника, а `salesBy`
отдаёт гостей по номеру карты. Другой порядок источника — другой номер
при тех же тратах.

В статье 3 ничью разбивали вторым ключом — и правильно: десерт
получала одна пара, ответ нужен был один. Ранг — другое: это ответ
гостю о нём самом, и за одинаковые траты ранг один. Сквозной номер
скажет гостю 17 «177-й», гостю 185 — «179-й», и разницу придумал ключ,
о котором вопрос не спрашивал.

🔑 Ничья — часть вопроса. Нужен один победитель — разбивай ничью вторым
ключом и назови его. Нужен ранг за траты — не разбивай: бери
спортивный или плотный ранг.

---

## Часть 2. Ранги всех за один проход

### Равные стоят подряд

`rankOf` для одного гостя проходит всех — n сравнений, для всех гостей —
n². Но после сортировки равные стоят подряд, как в статье 7, и ранги
видны по месту. Порядок `RATING_ORDER` — по убыванию трат, при равных
тратах — по номеру карты: ключ назван явно, чтобы сквозной номер
не зависел от источника. `sortedByRevenue` сортирует и считает
сравнения, как `sortedBySum` в статье 7, код — в «Примере целиком».
У гостя на месте i сквозной номер — i + 1, спортивный ранг — место
первого из равных плюс один, плотный — сколько разных сумм встретилось
с начала ряда, считая его сумму.

Сквозной номер стрим дал бы легко. Спортивный ранг — сложнее: у гостя
на месте i он тот же, что у соседа слева, если траты равны, иначе
i + 1. Стриму статьи 7 хватало трат соседа, здесь нужен его ранг —
иначе для каждого гостя пришлось бы заново искать первого из равных.
А плотный ранг копится от начала ряда. Это состояние, и для него, как
в статье 10 «Стримов» и в статьях 7–8, честнее цикл:

```java
/** Поровну ли потратили a и b. Вызов — одно сравнение. */
boolean same(Sales a, Sales b) {
    comparisons++;
    return a.revenue() == b.revenue();                 // int, не Integer: == сравнивает числа
}

/** Ранги гостя по четырём правилам: сквозной номер, спортивный, плотный и средний ранг. */
record Ranked(int guest, int revenue, int row, int rank, int dense, double average) {}

/** Ранги всех гостей одним проходом по списку в порядке рейтинга: равные траты стоят подряд. */
List<Ranked> rankAll(List<Sales> sorted) {
    List<Ranked> rating = new ArrayList<>();
    int dense = 0;
    int start = 0;                                     // первое место гостей с одинаковыми тратами
    while (start < sorted.size()) {
        int end = start + 1;
        while (end < sorted.size() && same(sorted.get(start), sorted.get(end))) {
            end++;                                     // траты как у start: места start … end − 1
        }
        dense++;                                       // новая сумма — следующий плотный ранг
        double average = (start + 1 + end) / 2.0;      // середина сквозных номеров start + 1 … end
        for (int i = start; i < end; i++) {
            Sales guest = sorted.get(i);
            rating.add(new Ranked(guest.key(), guest.revenue(), i + 1, start + 1, dense, average));
        }
        start = end;
    }
    return rating;
}
```

`start` — место первого из равных. Внутренний `while` двигает `end`,
пока траты те же: места от `start` до `end − 1` — гости с одинаковыми
тратами, один или несколько. Всем им — спортивный ранг `start + 1`
и общий плотный: `dense` растёт на один с каждой новой суммой. Сквозной
номер у каждого свой, `i + 1`. `start` и `dense` переходят от шага
к шагу — это и есть состояние.

Цикл в цикле, но работа не n²: `start` и `end` идут только вперёд,
как два указателя статьи 7. Каждый гость, кроме первого, попадает
в `same` один раз: либо он равен гостю на месте `start`, либо с него
начинаются новые равные. Всего n − 1 сравнение.

```java
comparisons = 0;
List<Sales> sorted = sortedByRevenue(guests);
long sortWork = comparisons;
comparisons = 0;
List<Ranked> rating = rankAll(sorted);
IO.println("сравнений: сортировка " + sortWork + " + проход " + comparisons);
IO.println(rating.stream().filter(rated -> rated.guest() == card).findFirst().orElseThrow());
```

```
сравнений: сортировка 2039 + проход 293
Ranked[guest=17, revenue=2950, row=177, rank=177, dense=159, average=178.0]
```

Те же 177 и 159, что у `rankOf` и `denseRankOf`; сквозной номер 177 —
`RATING_ORDER` ставит меньший номер карты раньше. Проход — 293
сравнения, n − 1. Сортировка — 2039, порядка n·log₂ n (статья 3). Вместе
2332, а `rankOf` для каждого гостя — 86 436 (часть 4).

### Ничья в двадцатке

Теперь десерты. Сквозные номера с 19-го по 22-й:

```java
rating.subList(18, 22).forEach(IO::println);       // места 18–21 — сквозные номера 19–22
long rankTop = rating.stream().filter(rated -> rated.rank() <= 20).count();
long rowTop = rating.stream().filter(rated -> rated.row() <= 20).count();
IO.println("спортивный ранг до 20: гостей " + rankTop + "; сквозной номер до 20: гостей " + rowTop);
```

```
Ranked[guest=252, revenue=8110, row=19, rank=19, dense=19, average=19.0]
Ranked[guest=240, revenue=8070, row=20, rank=20, dense=20, average=20.5]
Ranked[guest=241, revenue=8070, row=21, rank=20, dense=20, average=20.5]
Ranked[guest=222, revenue=7960, row=22, rank=22, dense=21, average=22.0]
спортивный ранг до 20: гостей 21; сквозной номер до 20: гостей 20
```

Гости 240 и 241 потратили по 8070 ₽ — оба двадцатые. По сквозному
номеру гость 241 — двадцать первый и без десерта только потому, что
номер карты у него больше. По спортивному рангу в двадцатке 21 гость.
Следующий, гость 222, — сразу 22-й: двадцать первого ранга нет.
Плотный ранг у него 21.

⚠️ «Двадцать самых щедрых» при ничьей на границе — вопрос, а не
арифметика. Испечь 21 десерт или разбить ничью вторым ключом, назвав
его вслух, — решает хозяйка, код только исполняет.

---

## Часть 3. Доля по значению

### Перцентильный ранг

Ранг 177 сам по себе говорит мало: 177-й из 294 и 177-й из 8000 —
разные вещи. **Перцентильный ранг** — доля тех, кто ниже, в процентах:
скольких гостей ты обошёл. У Б из части 1 ниже один Г из четверых —
25 %.

```java
long below = guests.stream().filter(other -> more(chosen, other)).count();
int n = guests.size();
IO.println("гость " + card + ": ниже " + below + ", поровну " + tied.size() + " из " + n
        + "; перцентильный ранг " + percent(below, n) + " %");
double belowAndHalf = below + tied.size() / 2.0;           // ниже — и половина равных
IO.println("ниже или поровну " + percent(below + tied.size(), n) + " %, ниже и половина равных "
        + percent(belowAndHalf, n) + " %");
IO.println("RANK по возрастанию " + (below + 1) + ", (RANK − 1) / (n − 1) = "
        + percent(below, n - 1) + " %");
```

```
гость 17: ниже 115, поровну 3 из 294; перцентильный ранг 39.1 %
ниже или поровну 40.1 %, ниже и половина равных 39.6 %
RANK по возрастанию 116, (RANK − 1) / (n − 1) = 39.2 %
```

Ниже гостя 17 — 115 гостей: 294 без 176 тех, кто выше, и без троих
равных, считая его самого. Он обошёл 39,1 % гостей. `percent` умножает
на 100 до деления, как в статье 11, и печатает один знак после точки;
код — в «Примере целиком».

Перцентиль статьи 13 и перцентильный ранг — обратные вопросы.
Перцентиль — значение по доле: даёшь долю, получаешь сумму.
Перцентильный ранг — доля по значению: даёшь сумму, получаешь долю.

⚠️ И снова ничья. Равных можно не считать — 39,1 %, считать всех —
40,1 % или половину — 39,6 %: библиотека SciPy для Python даёт выбрать
любое из трёх. Четвёртое — SQL-функция `PERCENT_RANK`: (RANK − 1) / (n − 1)
при сортировке по возрастанию. RANK гостя 17 там 116, выходит 115 / 293 —
доля тех, кто ниже, среди остальных, 39,2 %. Какое определение взял —
пиши рядом с числом.

### Средний ранг

Гости 17, 129 и 185 занимают сквозные номера 177–179 — средний ранг
178, у гостей 240 и 241 — 20,5. В `rankAll` это `(start + 1 + end) / 2.0`:
номера идут подряд от `start + 1` до `end`, а среднее чисел подряд —
среднее первого и последнего. `2.0` — чтобы деление не было целым
(статья 11).

Зачем дробный ранг:

```java
double averageSum = rating.stream().mapToDouble(Ranked::average).sum();
long rankSum = rating.stream().mapToLong(Ranked::rank).sum();
IO.println("сумма средних рангов " + averageSum + ", 1 + 2 + … + " + n + " = " + n * (n + 1) / 2
        + ", сумма спортивных " + rankSum);
```

```
сумма средних рангов 43365.0, 1 + 2 + … + 294 = 43365, сумма спортивных 43324
```

Сумма средних рангов — как без ничьих: 1 + 2 + … + n = n·(n+1)/2.
Средний ранг делит номера равных поровну, ничего не отнимая.
Спортивный отдаёт всем равным первый номер, и сумма меньше на 41:
против сквозных номеров ничья из двух теряет 1, из трёх — 1 + 2,
из четырёх — 1 + 2 + 3. У нас ничьих по двое 29, по трое две,
на четверых одна: 29 + 6 + 6 = 41.

Поэтому средний ранг берут, когда по рангам считают дальше: среднее
средних рангов любого ряда — (n + 1) / 2, сколько бы ни было ничьих.
В статье 19 по средним рангам сравнят два ряда — это корреляция
Спирмена.

---

## Часть 4. Цена

Мера — сравнения трат двух гостей: вызовы `more` и `same` и сравнения
сортировки. Наивно — `rankOf` для каждого гостя, n²; сортировка
и проход — порядка n·log₂ n и ещё n − 1. Последний цикл `main` — код
в «Примере целиком» — считает ранги обоими способами на месяцах
для 300…8000 номеров карт и сверяет их у всех гостей:

```
гостей 294: наивно 86436, сортировка 2039 + проход 293; последний — ранг 294, плотный 258
гостей 982: наивно 964324, сортировка 8478 + проход 981; последний — ранг 982, плотный 588
гостей 1950: наивно 3802500, сортировка 18817 + проход 1949; последний — ранг 1949, плотный 782
гостей 3916: наивно 15335056, сортировка 41774 + проход 3915; последний — ранг 3913, плотный 902
гостей 7821: наивно 61168041, сортировка 91067 + проход 7820; последний — ранг 7809, плотный 986
```

Ранги сошлись на всех размерах. Наивно — ровно n²: 86 436 = 294²,
61 168 041 = 7821². Со второй строки гостей от строки к строке почти
вдвое больше, а наивных сравнений — почти вчетверо; сортировка растёт
в 2,2 раза, проход — как гости, n − 1. На 7821 гостях сортировка
с проходом — 98 887 сравнений против 61 168 041, в 619 раз меньше,
и девять десятых этой работы — сортировка; на 294 гостях — в 37 раз
меньше.

Последние два числа строки — про ничьи. Плотный ранг последнего гостя —
число разных сумм: гостей стало в 26,6 раза больше, а сумм — в 3,8.
Траты кратны 10 ₽, а самые большие растут медленно — значит, и разных
сумм много не станет: на 7821 гостях уже почти по восемь гостей
на сумму. Правила расходятся всё сильнее: у последнего гостя
спортивный ранг 7809, плотный — 986.

🔑 Ранг каждого через счёт больших — n² сравнений. Сортировка и один
проход — n·log₂ n + n: после сортировки равные стоят подряд, и ранги
видны по месту.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Пятеро потратили 800, 600, 600, 600 и 400 ₽. Найди руками все
   четыре ранга каждого и перцентильный ранг гостя с 600 ₽ по четырём
   определениям.
2. Почему спортивный ранг — 1 плюс число тех, кто потратил больше,
   а плотный — 1 плюс число разных сумм больше? Откуда у гостя 17
   разница 177 − 159?
3. Почему сквозной номер гостя 17 бывает 177, 178 и 179, а спортивный
   ранг — всегда 177? Что даёт «без второго ключа» и почему?
4. Когда ничью разбивают вторым ключом, а когда разбивать нельзя?
   Сколько гостей в двадцатке по спортивному рангу и по сквозному номеру?
5. Как раздать все ранги одним проходом по отсортированному списку?
   Почему здесь цикл, а не стрим, и почему цикл в цикле — не n²?
6. Что значит «перцентильный ранг гостя 17 — 39,1 %»? Чем он отличается
   от перцентиля статьи 13? Почему при ничьей выходит то 39,1, то 40,1 %?
7. Зачем средний ранг? Почему сумма средних рангов равна 1 + 2 + … + n,
   а сумма спортивных — меньше?
8. Сколько сравнений делает наивный способ на n гостях и сколько —
   сортировка с проходом? Как они растут, когда гостей вдвое больше?

---

## Реши в кузнице

Задачи на ранги и ничьи — в кузнице Stream Forge на платформе
Hammerhall, на фильмах и странах мира:

* [«Чествование мастера»](https://hammerhall.io/forge/stream-forge/task/MovMind0027);
* [`WldMind0024`](https://hammerhall.io/forge/stream-forge/task/WldMind0024) · по подписке;
* [`WldMind0029`](https://hammerhall.io/forge/stream-forge/task/WldMind0029) · по подписке;
* [`WldMind0046`](https://hammerhall.io/forge/stream-forge/task/WldMind0046) · по подписке.

## Что дальше

[Статья 15](https://hammerhall.io/ledger/algorithms/15-top-k) — top-k: десять самых щедрых
гостей из 8000 номеров карт без сортировки всех, кучей. И снова ничья
на границе.

## Первоисточники

* PostgreSQL Documentation. [Window Functions](https://www.postgresql.org/docs/current/functions-window.html) —
  `row_number`, `rank` «with gaps», `dense_rank` «without gaps»,
  `percent_rank`.
* [Ranking — Wikipedia](https://en.wikipedia.org/wiki/Ranking) — правила
  «1234», «1224», «1223» и `1 2.5 2.5 4`; средний ранг сохраняет сумму.
* [Percentile rank — Wikipedia](https://en.wikipedia.org/wiki/Percentile_rank) —
  доля тех, кто ниже, и половина равных.
* [scipy.stats.percentileofscore](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.percentileofscore.html) —
  ничья: `strict`, `weak`, `mean`.
* [Interface Comparator — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Comparator.html) —
  `thenComparing`, `reversed`.
* [Interface Stream — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Stream.html) —
  `sorted` устойчива для упорядоченных стримов, как и `List.sort`.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу, ничьи, печать
долей, счётчик сравнений, ранги одного гостя, сортировка, запись `Ranked`
и ранги всех за один проход. Методы и `main` — без класса вокруг: в Java 25
такой файл сам становится классом, а `void main()` без `public static`
и без параметров — точкой входа. Сохрани файл как `Coffee.java`
и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает две-три секунды: в конце он считает ранги
наивно — на 8000 номерах карт это 61 миллион сравнений.
Если вместо русских букв в выводе вопросы или кракозябры,
запусти с явной кодировкой — аргументы в кавычках, так их поймёт
и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 14 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.LongSummaryStatistics;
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

/** Сводка ничьих: сколько гостей у каждой суммы, которую делят двое и больше. */
LongSummaryStatistics tiesOf(List<Sales> guests) {
    return guests.stream()
            .collect(groupingBy(Sales::revenue, counting()))         // сумма → сколько у неё гостей
            .values().stream()
            .filter(size -> size > 1)
            .mapToLong(size -> size)
            .summaryStatistics();
}

/** Доля в процентах для печати: один знак после точки. Locale.ROOT — точка на любом компьютере. */
String percent(double part, long whole) {
    return String.format(Locale.ROOT, "%.1f", part * 100 / whole);
}

long comparisons = 0;   // сколько раз сравнили траты двух гостей — только для наблюдения

/** Потратил ли a строго больше, чем b. Вызов — одно сравнение. */
boolean more(Sales a, Sales b) {
    comparisons++;
    return a.revenue() > b.revenue();
}

/** Спортивный ранг гостя: 1 + сколько гостей потратили строго больше. */
long rankOf(List<Sales> guests, Sales guest) {
    return 1 + guests.stream().filter(other -> more(other, guest)).count();
}

/** Плотный ранг гостя: 1 + сколько разных сумм строго больше его трат. */
long denseRankOf(List<Sales> guests, Sales guest) {
    return 1 + guests.stream().filter(other -> more(other, guest)).map(Sales::revenue).distinct().count();
}

/** Порядок «щедрые — раньше»: по убыванию трат. Равные траты он не различает. */
static final Comparator<Sales> MORE_FIRST = Comparator.comparingInt(Sales::revenue).reversed();

/** Сквозной номер гостя: место в списке, отсортированном по comparator, плюс один. */
int rowNumberOf(List<Sales> guests, Sales guest, Comparator<Sales> comparator) {
    return guests.stream().sorted(comparator).toList().indexOf(guest) + 1;
}

/** Порядок рейтинга: щедрые — раньше, при равных тратах — меньший номер карты. */
static final Comparator<Sales> RATING_ORDER = MORE_FIRST.thenComparingInt(Sales::key);

/** Гости в порядке рейтинга. Сравнения сортировки — тоже работа, их считает тот же счётчик. */
List<Sales> sortedByRevenue(List<Sales> guests) {
    return guests.stream()
            .sorted((a, b) -> {
                comparisons++;
                return RATING_ORDER.compare(a, b);
            })
            .toList();
}

/** Поровну ли потратили a и b. Вызов — одно сравнение. */
boolean same(Sales a, Sales b) {
    comparisons++;
    return a.revenue() == b.revenue();                 // int, не Integer: == сравнивает числа
}

/** Ранги гостя по четырём правилам: сквозной номер, спортивный, плотный и средний ранг. */
record Ranked(int guest, int revenue, int row, int rank, int dense, double average) {}

/** Ранги всех гостей одним проходом по списку в порядке рейтинга: равные траты стоят подряд. */
List<Ranked> rankAll(List<Sales> sorted) {
    List<Ranked> rating = new ArrayList<>();
    int dense = 0;
    int start = 0;                                     // первое место гостей с одинаковыми тратами
    while (start < sorted.size()) {
        int end = start + 1;
        while (end < sorted.size() && same(sorted.get(start), sorted.get(end))) {
            end++;                                     // траты как у start: места start … end − 1
        }
        dense++;                                       // новая сумма — следующий плотный ранг
        double average = (start + 1 + end) / 2.0;      // середина сквозных номеров start + 1 … end
        for (int i = start; i < end; i++) {
            Sales guest = sorted.get(i);
            rating.add(new Ranked(guest.key(), guest.revenue(), i + 1, start + 1, dense, average));
        }
        start = end;
    }
    return rating;
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    int card = 17;                                     // номер карты гостя, о котором спрашиваем

    // 1. Траты гостей за месяц — продажи по номеру карты, как в статье 12
    List<Sales> guests = salesBy(orders, Order::guest);
    long distinctSums = guests.stream().map(Sales::revenue).distinct().count();
    LongSummaryStatistics tieStats = tiesOf(guests);
    IO.println("гостей " + guests.size() + ", разных сумм " + distinctSums + "; ничьих " + tieStats.getCount()
            + ", гостей в них " + tieStats.getSum() + ", самая большая — на " + tieStats.getMax());

    // 2. Один гость: спортивный и плотный ранг, сквозной номер при разных вторых ключах
    Sales chosen = guests.stream().filter(guest -> guest.key() == card).findFirst().orElseThrow();
    List<Sales> tied = guests.stream().filter(guest -> guest.revenue() == chosen.revenue()).toList();
    IO.println("траты как у гостя " + card + ": " + tied);
    IO.println("спортивный ранг " + rankOf(guests, chosen) + ", плотный " + denseRankOf(guests, chosen));
    // при равных тратах выше тот, у кого больше заказов; или тот, у кого больше номер карты
    Comparator<Sales> byVisits = MORE_FIRST.thenComparing(Comparator.comparingInt(Sales::count).reversed());
    Comparator<Sales> byCardDown = MORE_FIRST.thenComparing(Comparator.comparingInt(Sales::key).reversed());
    IO.println("сквозной номер: без второго ключа " + rowNumberOf(guests, chosen, MORE_FIRST)
            + ", по заказам " + rowNumberOf(guests, chosen, byVisits)
            + ", по номеру карты с конца " + rowNumberOf(guests, chosen, byCardDown));

    // 3. Все ранги: одна сортировка и один проход
    comparisons = 0;
    List<Sales> sorted = sortedByRevenue(guests);
    long sortWork = comparisons;
    comparisons = 0;
    List<Ranked> rating = rankAll(sorted);
    IO.println("сравнений: сортировка " + sortWork + " + проход " + comparisons);
    IO.println(rating.stream().filter(rated -> rated.guest() == card).findFirst().orElseThrow());

    // 4. Ничья в двадцатке
    rating.subList(18, 22).forEach(IO::println);       // места 18–21 — сквозные номера 19–22
    long rankTop = rating.stream().filter(rated -> rated.rank() <= 20).count();
    long rowTop = rating.stream().filter(rated -> rated.row() <= 20).count();
    IO.println("спортивный ранг до 20: гостей " + rankTop + "; сквозной номер до 20: гостей " + rowTop);

    // 5. Перцентильный ранг: доля тех, кто потратил меньше
    long below = guests.stream().filter(other -> more(chosen, other)).count();
    int n = guests.size();
    IO.println("гость " + card + ": ниже " + below + ", поровну " + tied.size() + " из " + n
            + "; перцентильный ранг " + percent(below, n) + " %");
    double belowAndHalf = below + tied.size() / 2.0;           // ниже — и половина равных
    IO.println("ниже или поровну " + percent(below + tied.size(), n) + " %, ниже и половина равных "
            + percent(belowAndHalf, n) + " %");
    IO.println("RANK по возрастанию " + (below + 1) + ", (RANK − 1) / (n − 1) = "
            + percent(below, n - 1) + " %");

    // 6. Средний ранг: сумма та же, что у 1, 2, …, n
    double averageSum = rating.stream().mapToDouble(Ranked::average).sum();
    long rankSum = rating.stream().mapToLong(Ranked::rank).sum();
    IO.println("сумма средних рангов " + averageSum + ", 1 + 2 + … + " + n + " = " + n * (n + 1) / 2
            + ", сумма спортивных " + rankSum);

    // 7. Цена: для каждого счесть больших — против сортировки и прохода
    for (int cardCount : List.of(300, 1000, 2000, 4000, 8000)) {
        List<Sales> many = salesBy(orders(42, cardCount, 30), Order::guest);
        comparisons = 0;
        List<Long> slow = many.stream().map(guest -> rankOf(many, guest)).toList();
        long slowWork = comparisons;
        comparisons = 0;
        List<Sales> manySorted = sortedByRevenue(many);
        long manySortWork = comparisons;
        comparisons = 0;
        List<Ranked> manyRating = rankAll(manySorted);
        List<Long> fast = manyRating.stream().sorted(Comparator.comparingInt(Ranked::guest))
                .map(rated -> (long) rated.rank()).toList();
        Ranked last = manyRating.get(manyRating.size() - 1);
        IO.println("гостей " + many.size() + (fast.equals(slow) ? "" : " (ранги разошлись)")
                + ": наивно " + slowWork + ", сортировка " + manySortWork + " + проход " + comparisons
                + "; последний — ранг " + last.rank() + ", плотный " + last.dense());
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки `спортивный ранг 177, плотный 159`,
   `сквозной номер: без второго ключа 177, по заказам 178, по номеру карты с конца 179`
   и последнюю строку цены. Остальное тоже совпадёт до символа.
2. В методе `rankAll`, в строке с `new Ranked(…)`, замени `start + 1`
   на `i + 1` — спортивный ранг станет сквозным номером. У гостя 241
   выйдет `rank=21`, строка двадцатки — `спортивный ранг до 20: гостей 20`,
   сумма спортивных — `43365`, а в каждой строке цены появится
   `(ранги разошлись)`. Гость 17 ничего не заметит: он первый из равных.
   Верни `start + 1`.
3. В `RATING_ORDER` замени `thenComparingInt(Sales::key)`
   на `thenComparing(Comparator.comparingInt(Sales::key).reversed())`.
   Гость 17 получит `row=179`, гости 240 и 241 поменяются сквозными
   номерами, а `rank`, `dense` и `average` останутся прежними: второй
   ключ решает только сквозной номер. Строки цены не скажут «ранги
   разошлись»; только сравнений сортировки во всех строках, кроме первой,
   станет чуть больше или меньше — на 7821 гостях `91047` вместо `91067`:
   она сравнивает в другом порядке. Верни как было.
4. В блоке `// 2.`, в объявлении `Comparator<Sales> byVisits = …`,
   допиши `.reversed()` в самый конец строки, перед точкой с запятой.
   Номер по заказам станет `117`: `reversed()` в конце цепочки развернул
   весь порядок — ловушка статьи 3 «Стримов». Ряд теперь начинается
   с самого скромного гостя, и перед гостем 17 стоят 115 тех, кто
   потратил меньше, и гость 185, у которого заказов меньше.
   Убери `.reversed()`.
5. В методе `denseRankOf` убери `.distinct()`. Выйдет
   `спортивный ранг 177, плотный 177`: без `distinct` считаются гости,
   а не суммы. Верни `.distinct()`.
6. В начале `main` поставь `int card = 67;` — гость из ничьей на четверых,
   по 5220 ₽. Выйдет `спортивный ранг 97, плотный 91`, строка
   `сквозной номер: без второго ключа 97, по заказам 98, по номеру карты с конца 100`
   и `average=98.5` — середина номеров 97–100. У гостей 67 и 197 заказов
   поровну, по 11, и номер 98 решил спрятанный порядок источника.
   Теперь `int card = 97;` (97 — номер карты, не ранг) — самый щедрый
   гость. Все ранги — 1, перцентильный ранг — `99.7 %`: себя гость
   не обходит, и «ниже» до 100 % не дотягивает, а `PERCENT_RANK`,
   (RANK − 1) / (n − 1), даёт `100.0 %`. Верни `17`.
7. В методе `rankAll` замени `/ 2.0` на `/ 2`. У гостей 240 и 241 выйдет
   `average=20.0`, а строка сумм начнётся с `сумма средних рангов 43334.0`:
   деление целых срезало половинки у ничьих из двух и из четырёх, а у ничьих
   из трёх средний номер и так целый. Верни `2.0`.
8. В блоке `// 7.` добавь в список 16000 и подожди несколько секунд.
   Появится строка
   `гостей 15660: наивно 245235600, сортировка 194423 + проход 15659; последний — ранг 15637, плотный 1063`.
   Наивно — снова почти вчетверо больше, сортировка — чуть больше чем вдвое.
   А разных сумм прибавилось всего 77. Верни как было.
