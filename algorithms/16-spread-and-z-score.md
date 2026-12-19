# Разброс и z-оценка

> «Опора и отклонение» · статья 16 · читать минут 20
>
> **Для кого.** Ты прошёл «Стримы по шагам» и циклы «Сравнить
> коллекции» и «Порядок и соседи». Из [статьи 6](https://hammerhall.io/ledger/algorithms/6-vectors)
> помнишь z-оценку и стандартное отклонение, из
> [статьи 12](https://hammerhall.io/ledger/algorithms/12-two-passes) — опору и две фазы,
> из [статьи 11](https://hammerhall.io/ledger/algorithms/11-numbers) — сколько цифр хранит
> `double` и откуда берётся NaN.
>
> **Что будет.** Как одним числом сказать, насколько дни непохожи друг
> на друга; делить на n или на n − 1; когда день необычный и почему
> в месяце таких нет, а в году их 16; как измерить разброс без единиц;
> почему короткая формула за один проход врёт на больших числах.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи на алгоритмы — в кузнице Stream Forge на платформе, в слое mind; здесь — теория к ним: приём, его цена и где он ломается. Каждый пример запускается одним файлом.

---

## Зачем разброс

[Статья 12](https://hammerhall.io/ledger/algorithms/12-two-passes) нашла 14 дней месяца
с выручкой выше средней, 39 157,67 ₽. Но «выше» бывает разным: день 4
обогнал среднюю на 3532,33 ₽, день 21 — на 8122,33 ₽. Какой день был
по-настоящему необычным?

Вспомни класс из статьи 12. Петя выше среднего роста на 15 см — много
ли это? В классе, где почти все от 150 до 170 см, — очень. В баскетбольной
секции, где от 170 до 210, — обычное дело. Одной опоры мало: нужно
знать, насколько далеко от неё обычно лежат значения.

Данные — тот же месяц, `orders(42, 300, 30)`. Выручку дней дают запись
`Sales` и метод `salesBy` из статьи 12, `revenueOf` складывает её
в массив `double[]` — код в «Примере целиком».

---

## Часть 1. Разброс одним числом

### Отклонения гасят друг друга

**Отклонение** — разность значения и опоры (в статье 6 так для
краткости звали σ). Три чека: 300, 400 и 500 ₽. Средняя — 400,
отклонения — −100, 0 и +100, в сумме ноль. Так у любого ряда: средняя
на то и средняя, что плюсы и минусы вокруг неё уравновешены. Среднее
отклонение всегда ноль и ничего не скажет.

Чтобы минусы не гасили плюсы, отклонения возводят в квадрат. Среднее
квадратов отклонений — **дисперсия**: (10 000 + 0 + 10 000) / 3 =
6666,67. Единицы у неё — квадратные рубли. Корень возвращает рубли:
это стандартное отклонение из статьи 6, его обозначают буквой σ
(«сигма»). Здесь σ = √6666,67 ≈ 81,65 ₽. Квадрат усиливает большие
отклонения: вдвое дальше — вчетверо больше.

### Два прохода

Работу считаем операциями, как в статье 12: взяли значение ряда —
одна операция. Считает их поле `operations`, только для наблюдения:
лямбда меняет поле снаружи — побочное действие.

```java
long operations = 0;   // сколько раз взяли значение ряда — для суммы или для квадрата; только для наблюдения

/** Значение ряда — для суммы или для квадрата. Вызов — одна операция. */
double take(double value) {
    operations++;
    return value;
}
```

Код повторяет счёт руками: сначала средняя — первый проход, потом
квадраты отклонений от неё — второй. Это две фазы статьи 12.

```java
/** Средняя ряда — проход по всем значениям. */
double mean(double[] values) {
    return Arrays.stream(values).map(this::take).average().orElseThrow();
}

/** Сумма квадратов отклонений от средней baseline — ещё проход: средняя уже известна. */
double squaredDeviations(double[] values, double baseline) {
    return Arrays.stream(values)
            .map(this::take)
            .map(x -> (x - baseline) * (x - baseline))           // отклонение — в квадрат
            .sum();
}
```

Средняя приходит параметром `baseline`: она посчитана один раз,
до второго прохода. Напиши в лямбде `mean(values)` — и попадёшь
в ловушку статьи 12: проход ради опоры на каждом значении.

```java
double[] revenue = revenueOf(days);
double baseline = mean(revenue);                                          // проход 1: опора
double variance = squaredDeviations(revenue, baseline) / revenue.length;  // проход 2: квадраты
IO.println("дней " + revenue.length + ": средняя " + twoPlaces(baseline) + " ₽, дисперсия "
        + twoPlaces(variance) + ", σ " + twoPlaces(Math.sqrt(variance)) + " ₽");
```

```
дней 30: средняя 39157.67 ₽, дисперсия 16963557.89, σ 4118.68 ₽
```

`twoPlaces` — из статьи 12. Дисперсия хозяйке ничего не говорит,
а σ — 4118,68 ₽, в тех же рублях, что выручка. День 4 отошёл
от средней меньше чем на одну σ, день 21 — почти на две.

⚠️ В стандартной библиотеке Java готовой σ нет.
`DoubleSummaryStatistics` — сводка для `double`, как
`IntSummaryStatistics` в статье 8 «Стримов», — собирает счёт, сумму,
наименьшее, наибольшее и среднее, но не дисперсию.

### n или n − 1

В статье 6 сумму квадратов делили на n — там были все гости месяца —
и говорили, что для выборки, по которой судят о большем, делят
на n − 1. В кофейне бывают оба вопроса:

* «Как гуляла выручка в этом месяце?» Месяц — всё, о чём вопрос: на n.
* «Как гуляет выручка дня у «Наковальни» вообще?» Месяц — лишь часть
  дней, выборка: на n − 1.

```java
/** σ всего ряда: сумму квадратов делим на n — это дисперсия — и берём корень. */
double sigma(double[] values, double baseline) {
    return Math.sqrt(squaredDeviations(values, baseline) / values.length);
}

/** σ выборки: делим на n − 1 — по ряду судят о большем, чем он сам. */
double sampleSigma(double[] values, double baseline) {
    return Math.sqrt(squaredDeviations(values, baseline) / (values.length - 1));
}
```

σ дней и 2843 чеков месяца (`checks`):

```java
double spread = sigma(revenue, baseline);
double[] checks = orders.stream().mapToDouble(Order::total).toArray();
double checkMean = mean(checks);
double checkSpread = sigma(checks, checkMean);
IO.println("σ на n и на n − 1: дни " + twoPlaces(spread) + " и "
        + twoPlaces(sampleSigma(revenue, baseline)) + "; чеки " + twoPlaces(checkSpread) + " и "
        + twoPlaces(sampleSigma(checks, checkMean)));
```

```
σ на n и на n − 1: дни 4118.68 и 4189.09; чеки 208.75 и 208.78
```

Почему — объяснила статья 6: отклонения выборки меряют от её же
средней, а вокруг неё квадраты меньше, чем вокруг настоящей.

Две σ отличаются в √(n / (n − 1)) раз: у 30 дней — в 1,017, у 2843
чеков — в 1,0002. На днях n − 1 добавил 70,41 ₽, на чеках — копейки.
Выбор важен на коротких рядах. Наши вопросы дальше — про этот месяц
и этот год, делим на n.

---

## Часть 2. z-оценка: мера необычного

### Сколько σ до средней

В статье 6 z-оценка приводила признаки к одному масштабу. Формула та
же — (x − средняя) / σ, — а вопрос другой: на сколько σ день отошёл
от средней. z = 2 — на две σ выше, z = −1,5 — на полторы ниже.

```java
/** z-оценка дня: на сколько σ его выручка выше средней (плюс) или ниже (минус). */
double z(Sales day, double baseline, double spread) {
    return (day.revenue() - baseline) / spread;
}

/** Необычные дни: |z| больше порога. Средняя и σ — по всем дням ряда, два прохода до оценки. */
List<Sales> unusual(List<Sales> days, double threshold) {
    double[] revenue = revenueOf(days);
    double baseline = mean(revenue);
    double spread = sigma(revenue, baseline);
    return days.stream()
            .filter(day -> Math.abs(z(day, baseline, spread)) > threshold)
            .toList();
}
```

Снова две фазы: сначала средняя и σ, потом каждый день против них.
`Math.abs` даёт |z| — z без знака: необычен и провал, не только рекорд.

```java
unusual(days, 1.5).forEach(day -> IO.println("  день " + day.key() + ": " + day.revenue() + " ₽, z "
        + twoPlaces(z(day, baseline, spread))));
IO.println("|z| > 2: " + unusual(days, 2));
```

```
  день 2: 46970 ₽, z 1.90
  день 8: 45860 ₽, z 1.63
  день 10: 31810 ₽, z -1.78
  день 21: 47280 ₽, z 1.97
  день 25: 32570 ₽, z -1.60
|z| > 2: []
```

Дальше всех — день 21, лучший день месяца: 47 280 ₽, z = 1,97. За 2σ
не ушёл никто, список пуст. Это честный ответ: месяц прошёл ровно,
и при таком пороге необычных дней нет.

Порог 2 или 3 — договорённость; для контрольных карт на производстве
обычно берут 3σ (справочник NIST). Ориентир даёт **нормальное
распределение** — «колокол»: значения густо лежат у средней и всё реже
к краям. У колокола за 2σ уходит около 5 % значений, за 3σ — 0,27 %.
5 % от 30 дней — полтора дня, но это в среднем по многим месяцам:
в отдельном легко выпадет и ноль.

### Год

Тот же порог на году, `orders(42, 300, 365)`, — у года своя средняя
и своя σ (код — в «Примере целиком»):

```
год: дней 365, заказов 34255, средняя 37899.48 ₽, σ 3735.60 ₽
|z| > 2: 16 дней — [2, 8, 21, 43, 45, 84, 139, 146, 218, 223, 254, 257, 280, 297, 313, 317]
|z| > 3: Sales[key=218, revenue=26340, count=70], z -3.09
```

За 2σ — 16 дней из 365, 4,4 %; за 3σ — один, 0,27 %: почти как
у колокола. На длинном ряду редкое случается, потому что дней много.
По-настоящему необычен день 218: 26 340 ₽, z = −3,09, заказов 70 —
а в среднем за год 93,85 в день (34 255 / 365).

Дни 2, 8 и 21 — из нашего месяца: первые 30 дней года — те же заказы
(статья 9). В месяце их z — 1,90, 1,63 и 1,97, в году — больше 2: у года
средняя ниже, 37 899,48, и σ меньше, 3735,60.

🔑 z-оценка — на сколько σ значение отошло от опоры. Необычное бывает
только относительно ряда: назови ряд и порог.

### ⚠️ Края

Что, если все дни одинаковые? Или значение одно?

```java
List<Sales> flat = List.of(new Sales(1, 40000, 95), new Sales(2, 40000, 95), new Sales(3, 40000, 95));
double flatMean = mean(revenueOf(flat));
double flatSpread = sigma(revenueOf(flat), flatMean);
IO.println("три дня по 40000 ₽: σ " + flatSpread + ", z " + z(flat.get(0), flatMean, flatSpread)
        + ", необычные: " + unusual(flat, 2));
double[] one = {390};
IO.println("один чек: σ на n " + sigma(one, mean(one)) + ", на n − 1 — " + sampleSigma(one, mean(one)));
```

```
три дня по 40000 ₽: σ 0.0, z NaN, необычные: []
один чек: σ на n 0.0, на n − 1 — NaN
```

У одинаковых дней σ = 0, и z = 0 / 0 = NaN, как в статье 11. `unusual`
не упал, а ответил «необычных нет»: сравнения `>`, `<`, `==` с NaN
ложны (статья 5), и `Math.abs(NaN) > 2` — `false`. Ответ дала
не проверка, а NaN. У одного чека σ на n − 1 — снова 0 / 0: по одному
значению о выборке не судят. Пустой ряд не пропустит `mean`: у пустого
стрима среднего нет, `orElseThrow` упадёт. Проверяй σ = 0 до z,
как ноль в знаменателе в статье 11.

💡 Выброс из [статьи 13](https://hammerhall.io/ledger/algorithms/13-median-and-percentiles)
прячет себя сам: он раздувает σ, на которую его же делят. Дай дню 21
выручку в миллион — со старой средней и σ его z был бы 233,29,
а выйдет 5,38 (пункт 4 «Сделай руками»). С σ на n |z| не бывает больше
√(n − 1) (у NIST та же граница для σ на n − 1: (n − 1) / √n). На 30 днях
это 5,39, а на 10 днях — ровно 3: порог 3σ там не пройдёт никто.

---

## Часть 3. Разброс без единиц

Насколько ровно работает кофейня? σ дня — 4118,68 ₽, а у чека,
для сравнения, 208,75 ₽ — почти в 20 раз меньше. Но и средний день
почти в 95 раз больше среднего чека (средний чек — 413,20 ₽, статья 12):
тысяча рублей для дня — мелочь, для чека — больше двух средних чеков.
Разброс без единиц — в долях средней: σ / средняя — **коэффициент
вариации**.

```java
IO.println("σ / средняя: дни " + twoPlaces(100 * spread / baseline) + " %, чеки "
        + twoPlaces(100 * checkSpread / checkMean) + " %");
```

```
σ / средняя: дни 10.52 %, чеки 50.52 %
```

Выручка дня гуляет на десятую долю средней, чек — на половину: чеки
очень разные, а дни друг на друга похожи.

От единиц коэффициент не зависит: в копейках выйдут те же 10,52 %.
Прибавь к выручке каждого дня миллион — σ та же, а коэффициент упадёт
до 0,40 %: сдвиг меняет среднюю, но не разброс. Поэтому коэффициент
годится, только если ноль настоящий, как у рублей; у градусов Цельсия
ноль — договорённость, и с другим нулём выйдет другой коэффициент.
А у средней около нуля он скачет (справочник NIST).

---

## Часть 4. Цена: два прохода или один

### Формула одного прохода

Мера — операции из части 1. Два прохода — 2n: каждое значение берём
дважды. Можно ли за один? Он нужен, когда второго прохода нет: данные
читаются из файла один раз или σ надо обновлять после каждого чека,
не храня прошлые.

Раскроем квадрат: (x − m)² = x² − 2·x·m + m², где m — средняя.
Усредним: среднее x² минус 2·m·(среднее x) плюс m², а среднее x и есть
m: −2·m² + m² = −m². Выходит «среднее квадратов минус квадрат
среднего». Руками: (90 000 + 160 000 + 250 000) / 3 − 400² = 6666,67 —
та же дисперсия трёх чеков. Хватит двух сумм, значений и их квадратов:

```java
/** Дисперсия за один проход: среднее квадратов минус квадрат среднего. */
double varianceOnePass(double[] values) {
    double sum = 0;
    double sumOfSquares = 0;
    for (double value : values) {
        double x = take(value);
        sum += x;
        sumOfSquares += x * x;
    }
    double baseline = sum / values.length;
    return sumOfSquares / values.length - baseline * baseline;
}
```

Цикл, а не стрим: суммы переходят от значения к значению, а для
состояния, как в статье 10 «Стримов», честнее цикл.

### Способ Уэлфорда

Второй способ за один проход описал Б. П. Уэлфорд в 1962 году —
**алгоритм Уэлфорда**. Он держит три числа: счёт, среднюю уже
прошедших значений и сумму квадратов отклонений от неё. На новом
значении: отклонение от прежней средней, поправка средней, к сумме —
произведение отклонений от прежней и от новой средней.

```java
/** Дисперсия Уэлфорда — тоже один проход: средняя поправляется на каждом шаге. */
double varianceWelford(double[] values) {
    long count = 0;
    double running = 0;                                // средняя первых count значений
    double squares = 0;                                // сумма квадратов отклонений от неё
    for (double value : values) {
        double x = take(value);
        count++;
        double fromOld = x - running;                  // отклонение от прежней средней
        running += fromOld / count;                    // новая средняя
        squares += fromOld * (x - running);            // × отклонение от новой
    }
    return squares / count;
}
```

Руками: чек 300 — средняя 300, сумма 0; чек 400 — отклонение 100,
средняя 300 + 100 / 2 = 350 (прежняя плюс отклонение, делённое
на счёт), сумма 100 · 50 = 5000; чек 500 — отклонение 150, средняя
400, сумма 5000 + 150 · 100 = 20 000. Делим на 3 — снова 6666,67.

Операции трёх способов на месяце и на году (код — в «Примере целиком»):

```
дней 30: два прохода 60 операций, один проход 30, Уэлфорд 30
дней 365: два прохода 730 операций, один проход 365, Уэлфорд 365
```

Два прохода — 2n, один — n (два года — пункт 3 «Сделай руками»):
выигрыш не больше чем вдвое, а у двух способов одного прохода операций
поровну. Чем же Уэлфорд лучше?

### Сдвиг на константу

Прибавим к выручке каждого дня одно и то же число. Разброс, как
в части 3, не изменится, и правильный ответ известен заранее —
4118,68. `Math.pow(10, k)` — 10 в степени k:

```java
for (int k : List.of(6, 9, 11, 12, 13)) {
    double shift = Math.pow(10, k);
    double[] shifted = Arrays.stream(revenue).map(x -> x + shift).toArray();
    IO.println("сдвиг 10^" + k + ": два прохода " + twoPlaces(sigma(shifted, mean(shifted)))
            + ", один проход " + twoPlaces(Math.sqrt(varianceOnePass(shifted)))
            + ", Уэлфорд " + twoPlaces(Math.sqrt(varianceWelford(shifted))));
}
```

```
сдвиг 10^6: два прохода 4118.68, один проход 4118.68, Уэлфорд 4118.68
сдвиг 10^9: два прохода 4118.68, один проход 4118.69, Уэлфорд 4118.68
сдвиг 10^11: два прохода 4118.68, один проход 4096.00, Уэлфорд 4118.68
сдвиг 10^12: два прохода 4118.68, один проход 16384.00, Уэлфорд 4118.68
сдвиг 10^13: два прохода 4118.68, один проход NaN, Уэлфорд 4118.68
```

Два прохода и Уэлфорд не дрогнули. Формула одного прохода на миллиарде
сбилась в последней цифре, на ста миллиардах — на 22,68 ₽, на триллионе
дала 16 384 — почти вчетверо больше правды. На десяти триллионах
дисперсия вышла отрицательной, и `Math.sqrt` ответил NaN: корня
из отрицательного числа нет.

Так взвешивают капитана: корабль с капитаном минус корабль без него.
Весы, которые ошибаются на тонну, капитана не заметят. При сдвиге
в триллион среднее квадратов и квадрат среднего — оба около 10²⁴.
`double` хранит 15–17 значащих цифр (статья 11), и шаг у таких чисел —
примерно 10²⁴ / 10¹⁶ = 10⁸: это его «тонна». Дисперсия, 1,7·10⁷,
меньше шага: в разности остался один шум. Это **катастрофическое
сокращение** (catastrophic cancellation): старшие цифры сократились,
а младшие уже испортило округление. Шум бывает и меньше нуля, хотя
настоящая дисперсия — никогда: отсюда минус на 10¹³. Компенсированное
суммирование из статьи 11 не спасёт: беда не в сумме, а в вычитании.

Два прохода вычитают сразу: x − средняя считается, пока числа помнят
разницу. У триллиона `double` различает десятитысячные доли рубля,
и в квадрат идут тысячи рублей, а не триллионы. Уэлфорд тоже вычитает
среднюю до умножения, на ходу. Действий на каждое значение у него
больше, среди них деление, но проход один.

🔑 Два прохода — 2n и надёжно. «Среднее квадратов минус квадрат
среднего» — n, но врёт, когда разброс — крошечная доля средней. Нужен
один проход — бери Уэлфорда.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему среднее отклонение ничего не говорит? Зачем отклонения
   возводят в квадрат и зачем потом берут корень?
2. Посчитай руками дисперсию и σ чеков 200, 300 и 400 ₽ — на n
   и на n − 1. Почему σ та же, что у 300, 400, 500?
3. Когда делят на n, а когда на n − 1? Почему у 30 дней σ разошлись
   на 70 ₽, а у 2843 чеков — на копейки?
4. Почему в месяце нет дней с |z| > 2, а в году их 16? Почему дни 2,
   8 и 21 необычны в году, но не в месяце?
5. Что вернёт `unusual` на трёх одинаковых днях и почему не упадёт?
6. Зачем делить σ на среднюю? Почему коэффициент вариации теряет смысл
   у градусов Цельсия и у средней около нуля?
7. Почему формула одного прохода на сдвиге в триллион врёт, а два
   прохода — нет? Откуда NaN?
8. Что хранит алгоритм Уэлфорда между шагами и когда он нужен?

---

## Реши в кузнице

Задачи на разброс и необычное — в кузнице Stream Forge на платформе
Hammerhall, на странах мира:

* [`WldMind0030`](https://hammerhall.io/forge/stream-forge/task/WldMind0030) · по подписке;
* [`WldMind0036`](https://hammerhall.io/forge/stream-forge/task/WldMind0036) · по подписке;
* [`WldMind0042`](https://hammerhall.io/forge/stream-forge/task/WldMind0042) · по подписке;
* [`WldMind0043`](https://hammerhall.io/forge/stream-forge/task/WldMind0043) · по подписке.

## Что дальше

[Статья 17](https://hammerhall.io/ledger/algorithms/17-concentration) — концентрация:
держится ли выручка на немногих позициях и гостях. Доля лидеров, HHI,
Джини и энтропия — что мерит каждое число.

## Первоисточники

* *NIST/SEMATECH e-Handbook of Statistical Methods*,
  [1.3.5.6 Measures of Scale](https://itl.nist.gov/div898/handbook/eda/section3/eda356.htm) —
  дисперсия выборки (деление на N − 1) и стандартное отклонение;
  [1.3.5.17 Detection of Outliers](https://itl.nist.gov/div898/handbook/eda/section3/eda35h.htm) —
  z-оценки и предел (n − 1) / √n;
  [6.3.1 What are Control Charts?](https://itl.nist.gov/div898/handbook/pmc/section3/pmc31.htm) —
  границы 3σ и доля 0,0027 за ними.
* NIST Dataplot, [Coefficient of Variation](https://itl.nist.gov/div898/software/dataplot/refman2/auxillar/coefvari.htm) —
  σ / среднее; только для величин с настоящим нулём.
* B. P. Welford. [Note on a Method for Calculating Corrected Sums of Squares and Products](https://doi.org/10.2307/1266577),
  *Technometrics*, 1962; тот же способ — у Д. Кнута, «Искусство
  программирования», т. 2, разд. 4.2.2.
* David Goldberg. [What Every Computer Scientist Should Know About Floating-Point Arithmetic](https://docs.oracle.com/cd/E19957-01/816-2464/ncg_goldberg.html)
  (1991) — катастрофическое сокращение.
* [Class DoubleSummaryStatistics — Java SE 25](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/DoubleSummaryStatistics.html) —
  что собирает сводка; дисперсии нет.

---

## Пример целиком

Пример — один файл. Нужен JDK 25: проверь командой
`java -version`, первая строка должна начинаться с `openjdk version "25`
(или `java version "25`). Со старым JDK, 17 или 21, файл
не запустится.

Записи, меню и генератор заказов стоят вверху файла — они одинаковые
во всех статьях серии, генератор читать не обязательно. Ниже — то, что
добавляет эта статья: запись `Sales` и продажи по ключу из статьи 12,
печать чисел, счётчик операций, средняя, σ на n и на n − 1, z-оценка
и необычные дни, дисперсия за один проход и по Уэлфорду. Методы
и `main` — без класса вокруг: в Java 25 такой файл сам становится
классом, а `void main()` без `public static` и без параметров — точкой
входа. Сохрани файл как `Coffee.java` и запусти из его папки:

```bash
java Coffee.java
```

Java сама скомпилирует файл и выполнит `main` — ни Maven, ни проекта
не нужно. Файл работает секунду-другую: в середине он строит год
заказов. Если вместо русских букв в выводе вопросы или кракозябры,
запусти с явной кодировкой — аргументы в кавычках, так их поймёт
и PowerShell: `java "-Dstdout.encoding=UTF-8" "-Dstderr.encoding=UTF-8" Coffee.java`;
в командной строке Windows перед этим выполни `chcp 65001`.

```java
// Coffee.java — пример статьи 16 серии «Алгоритмы на стримах».
// Запуск: java Coffee.java (нужен JDK 25)

import java.util.ArrayList;
import java.util.Arrays;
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

/** Число для печати: два знака после точки. Locale.ROOT — точка на любом компьютере, как в статье 5. */
String twoPlaces(double x) {
    return String.format(Locale.ROOT, "%.2f", x);
}

long operations = 0;   // сколько раз взяли значение ряда — для суммы или для квадрата; только для наблюдения

/** Значение ряда — для суммы или для квадрата. Вызов — одна операция. */
double take(double value) {
    operations++;
    return value;
}

/** Выручка дней — ряд чисел по порядку дней. */
double[] revenueOf(List<Sales> days) {
    return days.stream().mapToDouble(Sales::revenue).toArray();
}

/** Средняя ряда — проход по всем значениям. */
double mean(double[] values) {
    return Arrays.stream(values).map(this::take).average().orElseThrow();
}

/** Сумма квадратов отклонений от средней baseline — ещё проход: средняя уже известна. */
double squaredDeviations(double[] values, double baseline) {
    return Arrays.stream(values)
            .map(this::take)
            .map(x -> (x - baseline) * (x - baseline))           // отклонение — в квадрат
            .sum();
}

/** σ всего ряда: сумму квадратов делим на n — это дисперсия — и берём корень. */
double sigma(double[] values, double baseline) {
    return Math.sqrt(squaredDeviations(values, baseline) / values.length);
}

/** σ выборки: делим на n − 1 — по ряду судят о большем, чем он сам. */
double sampleSigma(double[] values, double baseline) {
    return Math.sqrt(squaredDeviations(values, baseline) / (values.length - 1));
}

/** z-оценка дня: на сколько σ его выручка выше средней (плюс) или ниже (минус). */
double z(Sales day, double baseline, double spread) {
    return (day.revenue() - baseline) / spread;
}

/** Необычные дни: |z| больше порога. Средняя и σ — по всем дням ряда, два прохода до оценки. */
List<Sales> unusual(List<Sales> days, double threshold) {
    double[] revenue = revenueOf(days);
    double baseline = mean(revenue);
    double spread = sigma(revenue, baseline);
    return days.stream()
            .filter(day -> Math.abs(z(day, baseline, spread)) > threshold)
            .toList();
}

/** Дисперсия за один проход: среднее квадратов минус квадрат среднего. */
double varianceOnePass(double[] values) {
    double sum = 0;
    double sumOfSquares = 0;
    for (double value : values) {
        double x = take(value);
        sum += x;
        sumOfSquares += x * x;
    }
    double baseline = sum / values.length;
    return sumOfSquares / values.length - baseline * baseline;
}

/** Дисперсия Уэлфорда — тоже один проход: средняя поправляется на каждом шаге. */
double varianceWelford(double[] values) {
    long count = 0;
    double running = 0;                                // средняя первых count значений
    double squares = 0;                                // сумма квадратов отклонений от неё
    for (double value : values) {
        double x = take(value);
        count++;
        double fromOld = x - running;                  // отклонение от прежней средней
        running += fromOld / count;                    // новая средняя
        squares += fromOld * (x - running);            // × отклонение от новой
    }
    return squares / count;
}

void main() {
    List<Order> orders = orders(42, 300, 30);
    List<Sales> days = salesBy(orders, Order::day);

    // 1. Разброс выручки дня: средняя — первый проход, квадраты отклонений — второй
    double[] revenue = revenueOf(days);
    double baseline = mean(revenue);                                          // проход 1: опора
    double variance = squaredDeviations(revenue, baseline) / revenue.length;  // проход 2: квадраты
    IO.println("дней " + revenue.length + ": средняя " + twoPlaces(baseline) + " ₽, дисперсия "
            + twoPlaces(variance) + ", σ " + twoPlaces(Math.sqrt(variance)) + " ₽");

    // 2. Делить на n или на n − 1: дни месяца и чеки месяца
    double spread = sigma(revenue, baseline);
    double[] checks = orders.stream().mapToDouble(Order::total).toArray();
    double checkMean = mean(checks);
    double checkSpread = sigma(checks, checkMean);
    IO.println("σ на n и на n − 1: дни " + twoPlaces(spread) + " и "
            + twoPlaces(sampleSigma(revenue, baseline)) + "; чеки " + twoPlaces(checkSpread) + " и "
            + twoPlaces(sampleSigma(checks, checkMean)));

    // 3. z-оценки дней месяца: кто дальше 1,5 σ и кто дальше 2 σ
    unusual(days, 1.5).forEach(day -> IO.println("  день " + day.key() + ": " + day.revenue() + " ₽, z "
            + twoPlaces(z(day, baseline, spread))));
    IO.println("|z| > 2: " + unusual(days, 2));

    // 4. Год: своя средняя и своя σ
    List<Order> year = orders(42, 300, 365);
    List<Sales> yearDays = salesBy(year, Order::day);
    double[] yearRevenue = revenueOf(yearDays);
    double yearBaseline = mean(yearRevenue);
    double yearSpread = sigma(yearRevenue, yearBaseline);
    IO.println("год: дней " + yearDays.size() + ", заказов " + year.size() + ", средняя "
            + twoPlaces(yearBaseline) + " ₽, σ " + twoPlaces(yearSpread) + " ₽");
    List<Sales> beyondTwo = unusual(yearDays, 2);
    IO.println("|z| > 2: " + beyondTwo.size() + " дней — " + beyondTwo.stream().map(Sales::key).toList());
    unusual(yearDays, 3).forEach(day -> IO.println("|z| > 3: " + day + ", z "
            + twoPlaces(z(day, yearBaseline, yearSpread))));

    // 5. Края: σ = 0 и одно значение
    List<Sales> flat = List.of(new Sales(1, 40000, 95), new Sales(2, 40000, 95), new Sales(3, 40000, 95));
    double flatMean = mean(revenueOf(flat));
    double flatSpread = sigma(revenueOf(flat), flatMean);
    IO.println("три дня по 40000 ₽: σ " + flatSpread + ", z " + z(flat.get(0), flatMean, flatSpread)
            + ", необычные: " + unusual(flat, 2));
    double[] one = {390};
    IO.println("один чек: σ на n " + sigma(one, mean(one)) + ", на n − 1 — " + sampleSigma(one, mean(one)));

    // 6. Коэффициент вариации: разброс в долях средней
    IO.println("σ / средняя: дни " + twoPlaces(100 * spread / baseline) + " %, чеки "
            + twoPlaces(100 * checkSpread / checkMean) + " %");

    // 7. Цена: операции двух проходов, одного прохода и Уэлфорда — месяц и год
    for (double[] row : List.of(revenue, yearRevenue)) {
        operations = 0;
        sigma(row, mean(row));
        long twoPasses = operations;
        operations = 0;
        varianceOnePass(row);
        long onePass = operations;
        operations = 0;
        varianceWelford(row);
        IO.println("дней " + row.length + ": два прохода " + twoPasses + " операций, один проход " + onePass
                + ", Уэлфорд " + operations);
    }

    // 8. Точность: та же выручка, сдвинутая на 10^k рублей, — разброс тот же
    for (int k : List.of(6, 9, 11, 12, 13)) {
        double shift = Math.pow(10, k);
        double[] shifted = Arrays.stream(revenue).map(x -> x + shift).toArray();
        IO.println("сдвиг 10^" + k + ": два прохода " + twoPlaces(sigma(shifted, mean(shifted)))
                + ", один проход " + twoPlaces(Math.sqrt(varianceOnePass(shifted)))
                + ", Уэлфорд " + twoPlaces(Math.sqrt(varianceWelford(shifted))));
    }
}
```

Сделай руками:

1. Запусти файл. Найди строки `|z| > 2: []`,
   `|z| > 3: Sales[key=218, revenue=26340, count=70], z -3.09`
   и `сдвиг 10^12: два прохода 4118.68, один проход 16384.00, Уэлфорд 4118.68`.
   Остальное тоже совпадёт до символа.
2. В методе `squaredDeviations` замени `(x - baseline) * (x - baseline)`
   на `(x - mean(values)) * (x - mean(values))` — опора в лямбде,
   от которой предостерегала часть 1. Все σ останутся прежними, а строки
   цены покажут `два прохода 1860 операций` на месяце и `267180` на году:
   средняя считается заново дважды на каждом значении. Верни как было.
3. В блоке `// 7.` добавь в список третий ряд — два года:
   `revenueOf(salesBy(orders(42, 300, 730), Order::day))`. Появится строка
   `дней 730: два прохода 1460 операций, один проход 730, Уэлфорд 730`:
   дней вдвое больше, чем в году, — и все три способа вдвое дороже.
   Верни как было.
4. Добавь в конец `main` строки:

   ```java
   List<Sales> spike = new ArrayList<>(days);
   spike.set(20, new Sales(21, 1_000_000, 101));      // место 20 — день 21; заказов у него и так 101
   double[] spikeRevenue = revenueOf(spike);
   double spikeMean = mean(spikeRevenue);
   IO.println(twoPlaces(z(spike.get(20), spikeMean, sigma(spikeRevenue, spikeMean))) + " из "
           + twoPlaces(Math.sqrt(spike.size() - 1)) + "; " + unusual(spike, 2));
   ```

   Выйдет `5.38 из 5.39; [Sales[key=21, revenue=1000000, count=101]]`:
   день 21 с выручкой в миллион почти упёрся в предел √(n − 1) — он сам
   раздул σ, на которую его делят. Убери строки.
5. В методе `varianceWelford` замени `return squares / count;`
   на `return squares / (count - 1);`. В строках сдвига Уэлфорд покажет
   `4189.09` — σ выборки, как `sampleSigma` дней в части 1. Верни как было.
6. В блоке `// 8.` допиши в список степени 15, 16 и 17. Один проход
   там — то `NaN`, то `0.00`. На `сдвиг 10^16` впервые собьётся
   Уэлфорд — `4118.50`: шаг `double` у таких чисел — 2 ₽, а Уэлфорд
   округляет свою среднюю на каждом значении, два прохода — один раз.
   На `сдвиг 10^17` собьются и два прохода — `4118.95`: шаг уже 16 ₽,
   и выручка дней округлилась при самом сдвиге. Цифр, которых нет
   в данных, не вернёт никакой способ. Верни как было.
