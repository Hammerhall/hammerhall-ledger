# Правдоподобные тестовые данные: сезон, дни недели и цена

> «Как сделать свою базу данных» · статья 7 · читать минут 20
>
> **Для кого.** Ты собрал набор, а отчёты по нему плоские: каждый месяц
> похож на соседний. Чтобы повторить, нужны JDK 25, Maven и песочница
> `velo` после [статьи 6](https://hammerhall.io/ledger/data/6-stable-ids).
>
> **Что будет.** Как записать сезон девятнадцатью числами. Почему лишние
> поездки нельзя просто выбросить. Как цена зависит от дня поездки
> и на какие вопросы набор ответа всё равно не даст.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем данным зима

Тот, кто просит отчёт, спросил: «В каком месяце велосипеды меньше нужны?
Отдадим их в ремонт». Запрос по набору из статьи 6 дал в январе
18 002 поездки, а в июле 20 280. Выходит, чинить некогда: в январе
в Ольховске катаются как в июле.

Запрос написан верно. Случайность повторяется, номера стоят на месте.
Но зимы в наборе нет, потому что её туда никто не положил.

Хуже другое. Перепутай в запросе месяцы, и ты этого не заметишь: все
строки отчёта почти одинаковые. Ровные данные не спорят даже с неверным
запросом.

🔑 Правдоподобие делают доли и правила, а не случай. Случай решает, кто
поедет и в какую минуту. Сколько поедет всего и сколько это стоит,
решаешь ты и записываешь числами.

Если ты пришёл за одним ответом, вот он. Запиши, насколько тихий день тише
самого людного. Цену считай по правилу того дня, когда ехали. А потом
посмотри на итоги по месяцам и закрепи их тестом.

Пример — велопрокат выдуманного города Ольховска. Велопроката
в `hammerhall-data` нет — это пример для статьи. Доли и тариф ниже мы тоже
выдумали. Полные файлы — в «Примере целиком» в конце. Там же строки
`import`: в коротких кусках их нет.

---

## Часть 1. Сколько поездок: сезон

### Доля от самого людного дня

**Доля** — число от 0 до 1: какую часть самого людного дня составляет
этот. **Сезон** — таблица таких долей по календарю. У нас их две,
по месяцам и по дням недели:

```java
private static final double[] MONTH = {                    // январь…декабрь: пик — июнь и июль
        0.05, 0.05, 0.15, 0.45, 0.80, 1.00, 1.00, 0.95, 0.75, 0.40, 0.10, 0.05};

private static final double[] WEEKDAY = {0.80, 0.80, 0.80, 0.85, 0.90, 1.00, 0.95};    // с понедельника
…
public static double share(LocalDate day) {
    DayOfWeek dow = isHoliday(day) ? DayOfWeek.SUNDAY : day.getDayOfWeek();
    return MONTH[day.getMonthValue() - 1] * WEEKDAY[dow.getValue() - 1];    // массивы — с нуля
}
```

Доли перемножаются. Суббота в июне — это 1,00 × 1,00, самый людный день.
Среда в январе — 0,05 × 0,80, то есть 0,04: в двадцать пять раз тише.
Метод `isHoliday` приравнивает праздник к воскресенью. Список праздников
в нём упрощён.

Месяцев двенадцать, дней недели семь, итого 19 чисел. Таблица «каждый
месяц на каждый день недели» потребовала бы 84. За краткость мы платим
допущением: суббота зимой так же обгоняет понедельник, как летом. Если
в твоём деле это не так, заводи большую таблицу.

### Почему не выбросить лишнее

Самое простое — взять готовый файл и оставить из января каждую
двадцатую поездку. Число выйдет верное, 900. Проверим, что стало
с велосипедами. Набор статьи 6 лежит у тебя в папке `out`, команды
на Windows запускай в Git Bash:

```bash
gzip -dc out/ride.tsv.gz | awk -F'\t' '
  NR == 1 || (substr($6, 1, 7) == "2026-01" && $1 % 20) { next }
  substr($6, 1, 7) == "2026-01" { n++; if (place[$2] != $4) jumps++ }
  { place[$2] = $5 }
  END { print jumps " из " n }'
```

```
796 из 900
```

`awk` читает таблицу строка за строкой, `$2` — второй столбец. Программа
помнит, где каждый велосипед оставили (`$5`), и сверяет с тем, где его
взяли потом (`$4`).

В 796 поездках из 900 велосипед взяли не там, где оставили. Его вернули
на одну станцию, а поехал он с другой. Поездки между ними мы выбросили.
Такой набор врёт в любом отчёте о станциях.

Значит, сезон должен вмешаться раньше, пока поездки ещё нет.

### Сезон меняет ожидание

День велосипеда в `Rides` — цепочка: ждёт клиента, едет, снова ждёт.
Доля меняет ожидание:

```java
double pause = OPEN_SECONDS / (PER_BIKE * Season.share(day));    // сколько в среднем ждут клиента, секунд
int at = (int) r.exponential(pause);                             // через сколько пришёл первый
while (at < OPEN_SECONDS) {                                      // пока прокат открыт
    int seconds = r.between(5 * 60, 45 * 60);                    // едет от 5 до 45 минут
    …
    at += seconds + (int) r.exponential(pause);                  // доехал и снова ждёт
}
```

`exponential` даёт случайное ожидание с нужным средним: чаще короткое,
изредка долгое.

Прокат открыт 17 часов, и в людный день к велосипеду приходят четыре
клиента (`PER_BIKE`). Значит, ждать их в среднем 4 часа 15 минут.
В январскую среду доля 0,04, и ожидание вырастает в 25 раз, до 106 часов.
Рабочий день кончится гораздо раньше. Поэтому шесть таких дней из семи
велосипед простоит.

Цепочка при этом цела. Сколько бы велосипед ни ждал, следующая поездка
начнётся там, где кончилась прошлая.

### Посмотри на месяцы

Возьми файлы из «Примера целиком» и положи их в `velo` поверх прежних.
В описании схемы поменялся один столбец, поэтому сначала напиши заново
файл схемы — командой
из [статьи 3](https://hammerhall.io/ledger/data/3-one-schema). Что это
за столбец, расскажет часть 2.

```bash
mvn compile
java -cp target/classes example.velo.schema.Ddl
mvn verify
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz       6875 строк  содержимое e1626bb4dbf6d0c9…
ride.tsv.gz      111099 строк  содержимое dfa4e58f12e5079b…
```

Это вывод последней команды. Поездок стало 111 099 вместо 266 912.
Остальные три таблицы те же до последнего знака: сезон их не касается,
а у велосипедов свой поток случайности (статья 4). Теперь посчитай
поездки и среднюю цену по месяцам:

```bash
gzip -dc out/ride.tsv.gz | LC_ALL=C awk -F'\t' '
  NR > 1 { m = substr($6, 1, 7); n[m]++; sum[m] += $8 }
  END { for (m in n) printf "%s %6d %.2f\n", m, n[m], sum[m] / n[m] }' | sort
```

```
2025-10   6616 231.19
2025-11   1583 231.18
2025-12    852 232.33
2026-01    902 238.20
2026-02    840 237.53
2026-03   2475 233.93
2026-04   8148 237.77
2026-05  15019 236.40
2026-06  17037 236.08
2026-07  17775 237.31
2026-08  17273 236.61
2026-09  13149 238.37
2026-10   7521 237.88
2026-11   1909 237.88
```

Смотри на средний столбец. Теперь на вопрос о ремонте есть ответ:
с декабря по февраль. А запрос, который перепутал месяцы, выдаст себя
с первого взгляда.

⚠️ Месяц здесь взят из времени в UTC, и это сошло с рук. Прокат работает
с 6 до 23 часов, по UTC это с 3 до 20, и день получается тот же. Будь
прокат круглосуточным, поездка в час ночи 1 июля попала бы в июнь. Тогда
время сначала переводят в местное.

### Почему не ровно в двадцать раз

Доли июля и января отличаются в 20 раз. Поездок в июле больше в 19,7
раза, и кажется, что всё сошлось. Но летом велосипедов 180, а зимой 160.
Посчитаем на один велосипед в день:

| месяц | ждали, 4 × средняя доля | вышло |
|---|--:|--:|
| январь 2026 | 0,18 | 0,18 |
| июль 2026 | 3,48 | 3,19 |

Зимой сошлось, а летом не хватает. Пока велосипед едет, нового клиента
он не ждёт. Зимой эти 25 минут незаметны, а летом съедают около 8 %
спроса. Ошибки здесь нет, в настоящем прокате так же: занятый
велосипед второй раз не возьмут.

Поэтому доля — вход, а не обещание. Что из неё вышло, меряют на готовом
наборе. В тесте для этого стоит **коридор**, две границы вместо точного
числа:

```java
assertThat(july).isBetween(january * 15, january * 25);
```

Seed закреплён, и можно было бы сверять с 17 775. Но такой тест
покраснеет от любой правки и скажет только «стало иначе». Коридор
говорит то, что нам важно: летом катаются намного больше.

Убери из `pause` множитель `Season.share(day)`, и он покраснеет:

```
[ERROR]   RidesTest.summerIsBusierThanWinter:42
Expecting actual:
  20280L
to be between:
  [270030L, 450050L]
```

### Чужая таблица — про чужое дело

В `hammerhall-data` есть выдуманный онлайн-кинотеатр, и сезон у него
устроен так же: месяц умножают на день недели. Вот
[его месяцы](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/main/java/io/hammerhall/data/mov/site/SiteRules.java#L62-L63):

```java
/** Месяц: зима выше, июль — провал. */
static final double[] MONTH = {1.12, 1.06, 1.02, 0.97, 0.92, 0.92, 0.80, 0.90, 0.96, 1.00, 1.04, 1.08};
```

Числа крутятся около единицы: это множители к обычному дню, а не доли
самого людного. Но главное — форма: она обратная. Летом кино смотрят
меньше, а на велосипеде ездят больше. Возьмёшь эту таблицу себе, и лучшим
месяцем проката станет январь.

Приём общий, а числа у каждого дела свои. Наши выдуманы. Если набор
говорит о настоящем деле, доли берут из открытых отчётов. Транспортный
департамент Нью-Йорка, например, выкладывал поездки городского проката
в среднем за день, по месяцам. Ссылка — в первоисточниках. Откуда взял
число, запиши рядом с ним.

---

## Часть 2. Почём поездка: правило дня

### Цена следует из поездки

Можно взять случайное число от 100 до 500 ₽, и средняя цена выйдет
похожей. Но первый же запрос «сколько стоит минута» покажет ерунду:
за десять минут заплатили больше, чем за сорок.

Поэтому цену не выбирают, а считают. Старт стоит 49 ₽, минута — 5 ₽
на обычном велосипеде и 8 ₽ на электрическом. Сверху — НДС, налог,
который продавец прибавляет к цене и отдаёт государству:

```java
static long price(BikeKind kind, int seconds, LocalDate day) {
    long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);      // рубли — в копейки
    long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);    // без налога
    return Vat.gross(net, day);                                           // с налогом этого дня
}
```

Деньги здесь — целое число копеек в `long`. Почему не `double`,
рассказывает статья
[«Деньги в коде»](https://hammerhall.io/ledger/articles/14-money-in-code)
серии «От системы к делу».

### 31 декабря и 1 января

Основная ставка НДС в России с 1 января 2026 года — 22 %, до этого была
20 %. Наш набор начинается в октябре 2025-го, и граница проходит прямо
через него:

```java
public static int ratePct(LocalDate day) {
    return day.isBefore(RATE_22_FROM) ? 20 : 22;           // RATE_22_FROM — 1 января 2026
}
```

Одна и та же поездка, десять минут на обычном велосипеде:

| день | без налога | ставка | цена |
|---|--:|--:|--:|
| 31 декабря 2025 | 99,00 ₽ | 20 % | 118,80 ₽ |
| 1 января 2026 | 99,00 ₽ | 22 % | 120,78 ₽ |

⚠️ Ставку берут по дню поездки. Напиши в коде одно число, сегодняшние
22 %, и всё соберётся. Но 9051 поездка 2025 года подорожает задним
числом: вместо 2 093 427,36 ₽ прокат заработает 2 128 323,68 ₽. Отчёт
за прошлый год, который вчера сходился, сегодня не сойдётся.

Правило отсюда шире налога. Тариф, скидка, комиссия — всё, что меняется
со временем, спрашивают у даты события, а не у даты сборки.

### Видно ли ставку в средней цене

Вернись к итогам по месяцам. В декабре средняя цена 232,33 ₽, в январе
238,20 ₽, разница 5,87 ₽. Налог объясняет из неё 3,87 ₽: столько
добавляют к 232,33 два лишних процента от цены без налога. Остальное
сделал случай. Поездок зимой меньше тысячи в месяц, и десяток долгих
уже сдвигает среднюю.

Так что по средней цене ставку не проверишь. Её держит тест с точными
копейками, по таблице выше. Коридор хорош для случайного, а правило
проверяют точно.

### Округляют в одном месте

Минута стоит 500 копеек, секунда — 8 и ещё треть. Копейку на части
не делят, значит, надо округлять. В статье 6 мы этого не делали: деление
`long` на `long` в Java отбрасывает хвост. Теперь деление с округлением
живёт в одном методе:

```java
public static long mulDiv(long a, long num, long den) {
    …
    long p = Math.multiplyExact(a, num);                   // сначала умножить; не влезло — исключение
    long q = p / den;                                      // целая часть
    long r = Math.abs(p % den);                            // остаток
    if (r >= den - r) q += Long.signum(p);                 // половина и больше — ещё одна копейка
    return q;
}
```

Мы пересчитали весь набор, отбрасывая хвосты и в цене, и в налоге. Цена
вышла другой у 72 368 поездок из 111 099, а вся разница — 920,28 ₽
из 26 279 305,35 ₽. Деньги смешные. Но отчёт, который сверяют с чеками,
не сойдётся в двух строках из трёх.

Половина уходит от нуля: 2,5 становится 3, а −2,5 становится −3. Точные
десятичные числа в Postgres, тип `numeric`, по документации округляют
так же. Поэтому запрос, который посчитает цену заново, получит те же
копейки.

### Одна строка схемы

Раньше в файле лежал столбец `price_kop` с копейками, у первой поездки —
15766. Тому, кто просит отчёт, удобнее рубли: `157.66`. В описании схемы
это одна строка:

```java
Column.of("price", MONEY, "Цена с НДС, рубли", Ride::priceKop)
```

`MONEY` — новый тип столбца: в программе копейки, в файле рубли с двумя
знаками, в базе `numeric(12,2)`. Вместе со строкой поменялись заголовок
файла, его значения и `CREATE TABLE`.

Забудешь обновить `schema/velo.sql` — покраснеет `DdlTest` и подскажет
команду. Для этого статья 3 и просила держать схему в одном месте.

```
org.opentest4j.AssertionFailedError:
[обнови: java -cp target/classes example.velo.schema.Ddl]
```

---

## Часть 3. Где правдоподобие кончается

### Спроси о том, чего не положили

Тот, кто просит отчёт, доволен и спрашивает дальше: «Во сколько у нас
больше всего поездок? Поставим в центре лишнего человека». Посчитай
поездки по часам. Время в файле — UTC, поэтому прибавь три:

```bash
gzip -dc out/ride.tsv.gz | awk -F'\t' '
  NR > 1 { n[substr($6, 12, 2) + 3]++ }
  END { for (h in n) print h, n[h] }' | sort -n
```

```
6 6647
7 6617
8 6474
9 6540
…
21 6524
22 6558
```

Ровно, как месяцы в статье 6. Ни утреннего пика, ни вечернего: о часах
мы генератору ничего не сказали. Не сказали и о том, что центр люднее
окраины, а один клиент ездит каждый день и другой — раз в год.

Есть и граница потише. Генератор выбирает клиента и не спрашивает,
свободен ли он. Поэтому 278 раз за четырнадцать месяцев один человек едет
на двух велосипедах сразу. Это не ошибка: в жизни на один счёт берут и два
велосипеда. Но сколько людей сейчас в пути, по такому набору не посчитать.

### Начни с вопросов

Записать в генератор весь город нельзя, да и не нужно. Начни с вопросов,
которые набору зададут, и для каждого реши, какая закономерность за ним
стоит:

| вопрос | что должно быть в данных | в `velo` |
|---|---|---|
| когда чинить велосипеды | доли месяцев | есть |
| в какой день выводить больше людей | доли дней недели | есть |
| сколько налога в цене | ставка по дню поездки | есть |
| во сколько везти велосипеды в центр | доли часов и станций | нет |
| кто перестал кататься | частые и редкие клиенты | нет |

Понадобятся часы — появится третий массив, уже на 24 числа. У кинотеатра
из `hammerhall-data` он есть, и смотрят там вечером, с 19 до полуночи.

Каждая закономерность чего-то стоит. Её числа надо откуда-то взять,
а потом держать тестом, иначе следующая правка их сотрёт. Поэтому лишних
не заводят, а о том, чего в наборе нет, пишут в его описании.

🔴 Чем правдоподобнее набор, тем проще забыть, что он выдуман. О настоящем
городе он не говорит ничего. График с красивым летним пиком доказывает
только то, что мы записали в `MONTH` единицу для июня и июля. На таких
данных проверяют запросы и программы, а решения о настоящем прокате
принимают по настоящим поездкам.

### Правило сменилось — сменился набор

Сезон переписал все поездки, и под номером 5000 теперь другая. В статье 6
мы об этом предупреждали: номера держатся, пока набор продлевают, а смена
правила — это новый набор. Его выпускают под новой версией, и старые
ссылки ведут в старый выпуск.

Зато продлевать его можно по-прежнему. Доля дня зависит от даты
и больше ни от чего: ни от последнего дня набора, ни от числа поездок.
Тест `longerPeriodOnlyAddsATail` из прошлой статьи зелёный.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем плох набор, в котором все месяцы одинаковы, если запрос написан
   верно? А если неверно?
2. Доля понедельника 0,80, доля апреля 0,45. Какая доля у апрельского
   понедельника и во сколько раз он тише самого людного дня?
3. Почему нельзя взять готовый файл и выбросить из января 19 поездок
   из 20?
4. Доли июля и января отличаются в 20 раз, а поездок на один велосипед —
   меньше чем в 20. Куда делись остальные?
5. Когда тест держит коридор, а когда — точное число? Приведи по примеру
   из статьи.
6. Ставку налога записали одним числом. Что случится с отчётом
   за прошлый год?
7. Почему деление с округлением вынесли в один метод?
8. На какой вопрос `velo` ответит ровной линией? Что надо добавить,
   чтобы ответ появился?

---

## Что дальше

У каждой поездки есть велосипед, клиент и две станции. Кто проверит, что
все они существуют, когда поездок не сто тысяч, а сотни миллионов? Об этом
[статья 8 «Ссылки на сотни миллионов строк»](https://hammerhall.io/ledger/data/8-references-at-scale).

## Первоисточники

* [Citi Bike: поездки в день по месяцам](https://www.nyc.gov/html/dot/downloads/pdf/citi-bike-daily-trip-averages-by-month.pdf) —
  как выглядит сезон настоящего проката, 2013–2016 годы;
* [Письмо ФНС о переходе на ставку НДС 22 %](https://www.consultant.ru/document/cons_doc_LAW_523620/) —
  к каким продажам какая ставка;
* [PostgreSQL: Numeric Types](https://www.postgresql.org/docs/current/datatype-numeric.html) —
  `numeric` для денег и правило округления половины;
* [hammerhall-data: SiteRules](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/main/java/io/hammerhall/data/mov/site/SiteRules.java#L50-L89) —
  месяцы, дни недели и часы выдуманного кинотеатра.

---

## Пример целиком

Это песочница `velo` после статьи 7: только новые и изменённые файлы,
остальные — из прошлых статей. Файл `schema/velo.sql` здесь не показан:
его пишет программа `Ddl`, команда — в части 1.

```java
// src/main/java/example/velo/gen/Season.java
package example.velo.gen;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.MonthDay;
import java.util.Set;

/**
 * Сезонность проката: доля дня от пикового, «месяц × день недели». Зимой велосипеды почти стоят, летом
 * разбирают всё; в субботу катаются больше, чем в понедельник. Праздник считается воскресеньем.
 *
 * <p>Список праздников упрощён: одни и те же числа каждый год. Переносы выходных (их каждый год назначает
 * правительство) здесь нарочно не учтены: ошибка в два-три дня в году не видна в числе поездок, а календарь
 * переносов — отдельная большая тема.
 */
public final class Season {
    private Season() {
    }

    /** Доля месяца, январь…декабрь: пик — июнь и июль. */
    private static final double[] MONTH = {
            0.05, 0.05, 0.15, 0.45, 0.80, 1.00, 1.00, 0.95, 0.75, 0.40, 0.10, 0.05};

    /** Доля дня недели, понедельник…воскресенье: пик — суббота. */
    private static final double[] WEEKDAY = {0.80, 0.80, 0.80, 0.85, 0.90, 1.00, 0.95};

    /** Праздники, упрощённый список — без года: числа не меняются. */
    private static final Set<MonthDay> HOLIDAYS = Set.of(
            MonthDay.of(1, 1), MonthDay.of(1, 2), MonthDay.of(1, 3), MonthDay.of(1, 4),
            MonthDay.of(1, 5), MonthDay.of(1, 6), MonthDay.of(1, 7), MonthDay.of(1, 8),
            MonthDay.of(2, 23), MonthDay.of(3, 8), MonthDay.of(5, 1), MonthDay.of(5, 9),
            MonthDay.of(6, 12), MonthDay.of(11, 4));

    public static boolean isHoliday(LocalDate day) {
        return HOLIDAYS.contains(MonthDay.from(day));
    }

    /** Доля дня от пикового (суббота в июне), от 0 до 1. */
    public static double share(LocalDate day) {
        DayOfWeek dow = isHoliday(day) ? DayOfWeek.SUNDAY : day.getDayOfWeek();
        // getValue(): понедельник — 1, воскресенье — 7; массивы — с нуля
        return MONTH[day.getMonthValue() - 1] * WEEKDAY[dow.getValue() - 1];
    }
}
```

```java
// src/main/java/example/velo/gen/Rides.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.money.Money;
import example.velo.money.Vat;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Поездки: день за днём, внутри дня — велосипед за велосипедом. Номера выдаются в конце дня, когда
 * его поездки встали по времени начала.
 */
public final class Rides {
    /** Прокат работает с 6:00 до 23:00 по времени города. */
    static final LocalTime OPEN = LocalTime.of(6, 0);
    static final int OPEN_SECONDS = 17 * 3600;
    /** Сколько поездок у велосипеда в пиковый день, в среднем; в прочие дни — доля {@link Season#share}. */
    static final double PER_BIKE = 4;

    private final Streams.Stream stream;
    private final Ids ids;
    private final List<Station> stations;
    private final List<Bike> bikes;
    private final List<Rider> riders;
    /** Где велосипед стоит сейчас: следующая поездка начнётся там, где кончилась прошлая. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders) {
        this.stream = streams.stream("ride");
        this.ids = ids;
        this.stations = stations;
        this.bikes = bikes;
        this.riders = riders;
        for (Bike b : bikes) place.put(b.id(), b.homeStation());
    }

    /** Поездки всех прошедших дней. */
    public List<Ride> generate(Period period) {
        List<Ride> out = new ArrayList<>();
        int known = 0; // сколько клиентов уже зарегистрировалось: они лежат в начале списка
        for (LocalDate day : period.pastDays()) {
            while (known < riders.size() && !riders.get(known).joined().isAfter(day)) known++;
            out.addAll(day(day, known));
        }
        return out;
    }

    private List<Ride> day(LocalDate day, int known) {
        List<Ride> drafts = new ArrayList<>();
        for (Bike bike : bikes) {
            if (!bike.since().isAfter(day)) drafts.addAll(bikeDay(bike, day, known));
        }
        // начались в одну секунду — решает номер велосипеда: порядок обязан быть одним и тем же всегда
        drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));
        List<Ride> out = new ArrayList<>();
        for (Ride d : drafts) out.add(withId(d, ids.next("ride")));
        return out;
    }

    /** День одного велосипеда: ждёт клиента, едет, снова ждёт — и так до закрытия. */
    private List<Ride> bikeDay(Bike bike, LocalDate day, int known) {
        List<Ride> out = new ArrayList<>();
        SplitMix64 r = stream.at(bike.id(), day);
        Instant open = day.atTime(OPEN).toInstant(Period.ZONE);
        // среднее ожидание, секунд: в тихий день клиентов меньше — ждать дольше
        double pause = OPEN_SECONDS / (PER_BIKE * Season.share(day));
        int at = (int) r.exponential(pause);
        while (at < OPEN_SECONDS) {
            int seconds = r.between(5 * 60, 45 * 60);
            long rider = riders.get(r.between(0, known - 1)).id();
            int from = place.get(bike.id());
            int to = stations.get(r.between(0, stations.size() - 1)).id();
            Instant start = open.plusSeconds(at);
            Instant end = start.plusSeconds(seconds);
            // номер пока временный: настоящий поездка получит, когда день встанет по порядку
            out.add(new Ride(1, bike.id(), rider, from, to, start, end,
                    price(bike.kind(), seconds, day)));
            place.put(bike.id(), to);
            at += seconds + (int) r.exponential(pause);
        }
        return out;
    }

    /**
     * 49 ₽ за старт и поминутно: 5 ₽ обычный, 8 ₽ электро; сверху НДС по ставке дня поездки. Округляем
     * дважды, как в чеке: сумму без налога и налог.
     */
    static long price(BikeKind kind, int seconds, LocalDate day) {
        long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);
        long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);
        return Vat.gross(net, day);
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }
}
```

```java
// src/main/java/example/velo/money/Money.java
package example.velo.money;

/**
 * Деньги — копейки в {@code long}: точно, без {@code double} и без дробей. Рубли с копейками появляются
 * только при записи в файл — {@link #format(long)}. Деление — {@link #mulDiv}, половина — от нуля.
 */
public final class Money {
    private Money() {
    }

    /** Целые рубли → копейки: {@code ofRub(49)} = 4900. */
    public static long ofRub(long rub) {
        return Math.multiplyExact(rub, 100); // переполнение — исключение, а не тихий мусор
    }

    /**
     * {@code a × num / den}, округлено до целого: половина — от нуля (2,5 → 3; −2,5 → −3), как в кассе.
     * Делим один раз, в самом конце, — поэтому копейки не теряются на промежуточных шагах.
     */
    public static long mulDiv(long a, long num, long den) {
        if (den <= 0) throw new IllegalArgumentException("делитель должен быть > 0: " + den);
        long p = Math.multiplyExact(a, num); // произведение целиком, без округления
        long q = p / den;                    // целая часть, отброшена к нулю
        long r = Math.abs(p % den);          // остаток без знака: 0 ≤ r < den
        // r ≥ den − r — то же, что «2r ≥ den», но без переполнения на больших den
        if (r >= den - r) q += Long.signum(p);
        return q;
    }

    /** Копейки → строка для TSV: 4900 → «49.00», −510 → «-5.10». */
    public static String format(long kop) {
        long a = Math.abs(kop);
        String k = a % 100 < 10 ? "0" + a % 100 : String.valueOf(a % 100); // всегда две цифры копеек
        return (kop < 0 ? "-" : "") + a / 100 + "." + k;
    }
}
```

```java
// src/main/java/example/velo/money/Vat.java
package example.velo.money;

import java.time.LocalDate;

/**
 * НДС по дате операции: 20 % по 31.12.2025 включительно, 22 % с 01.01.2026. Ставку берут по дню поездки,
 * а не по дню сборки набора: поездка 31 декабря и поездка 1 января стоят по-разному.
 */
public final class Vat {
    private Vat() {
    }

    /** Первый день ставки 22 %. */
    public static final LocalDate RATE_22_FROM = LocalDate.of(2026, 1, 1);

    /** Ставка, процентов, на дату. */
    public static int ratePct(LocalDate day) {
        return day.isBefore(RATE_22_FROM) ? 20 : 22;
    }

    /** НДС сверху на сумму без налога, копеек: {@code net × ставка / 100}, половина — от нуля. */
    public static long onTop(long netKop, LocalDate day) {
        return Money.mulDiv(netKop, ratePct(day), 100);
    }

    /** Цена с НДС, копеек: сумма без налога плюс налог. */
    public static long gross(long netKop, LocalDate day) {
        return netKop + onTop(netKop, day);
    }
}
```

```java
// src/main/java/example/velo/schema/ColType.java
package example.velo.schema;

import example.velo.money.Money;

import java.util.Locale;

/**
 * Тип столбца: как он называется в базе и как значение пишется в файл TSV. Оба ответа — в одном месте:
 * иначе база ждала бы одно, а файл приносил другое.
 */
public enum ColType {
    INT("integer"),
    BIGINT("bigint"),
    DOUBLE("double precision"),
    TEXT("text"),
    DATE("date"),
    MOMENT("timestamptz"),
    /** Деньги: в программе — копейки, целым числом; в файле и в базе — рубли с двумя знаками. */
    MONEY("numeric(12,2)");

    private final String sql;

    ColType(String sql) {
        this.sql = sql;
    }

    /** Тип в Postgres. */
    public String sql() {
        return sql;
    }

    /** Значение — текстом для TSV. */
    public String text(Object value) {
        return switch (this) {
            // Locale.ROOT: в русской локали вместо точки была бы запятая
            case DOUBLE -> String.format(Locale.ROOT, "%.5f", (Double) value);
            case MONEY -> Money.format((Long) value);
            case TEXT -> clean((String) value);
            // числа — цифрами, LocalDate — 2026-06-01, Instant — 2026-06-01T09:00:00Z
            case INT, BIGINT, DATE, MOMENT -> value.toString();
        };
    }

    /** Табуляция и перевод строки сломали бы файл, обратная косая черта — загрузку в Postgres. */
    private static String clean(String s) {
        if (s.isEmpty() || s.contains("\t") || s.contains("\n") || s.contains("\\")) {
            throw new IllegalArgumentException("такой текст в TSV не записать: «" + s + "»");
        }
        return s;
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.List;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
import static example.velo.schema.ColType.MOMENT;
import static example.velo.schema.ColType.MONEY;
import static example.velo.schema.ColType.TEXT;

/** Схема велопроката — единственное место, где записано, какие в наборе таблицы и столбцы. */
public final class VeloSchema {
    private VeloSchema() {
    }

    public static final Table<Station> STATION = new Table<>("station", "Станции проката", List.of(
            Column.of("id", INT, "Номер станции у источника", Station::id),
            Column.of("name", TEXT, "Название", Station::name),
            Column.of("lat", DOUBLE, "Широта, градусы", Station::lat),
            Column.of("lon", DOUBLE, "Долгота, градусы", Station::lon),
            Column.of("docks", INT, "Сколько велосипедов вмещает стойка", Station::docks)));

    public static final Table<Bike> BIKE = new Table<>("bike", "Велосипеды", List.of(
            Column.of("id", BIGINT, "Номер велосипеда", Bike::id),
            Column.of("kind", TEXT, "Вид: classic или electric", b -> b.kind().code()),
            Column.of("home_station_id", INT, "Станция приписки", Bike::homeStation).ref("station"),
            Column.of("since", DATE, "С какого дня в прокате", Bike::since)));

    public static final Table<Rider> RIDER = new Table<>("rider", "Клиенты", List.of(
            Column.of("id", BIGINT, "Номер клиента", Rider::id),
            Column.of("name", TEXT, "Имя, выдуманное", Rider::name),
            Column.of("joined", DATE, "День регистрации", Rider::joined)));

    public static final Table<Ride> RIDE = new Table<>("ride", "Поездки", List.of(
            Column.of("id", BIGINT, "Номер поездки", Ride::id),
            Column.of("bike_id", BIGINT, "Велосипед", Ride::bikeId).ref("bike"),
            Column.of("rider_id", BIGINT, "Клиент", Ride::riderId).ref("rider"),
            Column.of("from_station_id", INT, "Где взяли", Ride::fromStation).ref("station"),
            Column.of("to_station_id", INT, "Где вернули", Ride::toStation).ref("station"),
            Column.of("started_at", MOMENT, "Начало, UTC", Ride::startedAt),
            Column.of("ended_at", MOMENT, "Конец, UTC", Ride::endedAt),
            Column.of("price", MONEY, "Цена с НДС, рубли", Ride::priceKop)));

    /** Все таблицы; та, на которую ссылаются, — раньше той, что ссылается. */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE);
    }
}
```

```java
// src/test/java/example/velo/gen/SeasonTest.java
package example.velo.gen;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;

class SeasonTest {

    @ParameterizedTest(name = "{0}: {1}")
    @CsvSource({
            "2026-06-13, 1.00",   // суббота в июне — пик
            "2026-06-15, 0.80",   // понедельник в июне
            "2026-01-14, 0.04",   // среда в январе: 0,05 × 0,80
            "2026-06-12, 0.95",   // День России, пятница — как воскресенье
            "2026-05-01, 0.76",   // 1 мая, пятница — как воскресенье: 0,80 × 0,95
    })
    void shareIsMonthTimesWeekday(LocalDate day, double share) {
        assertThat(Season.share(day)).isCloseTo(share, within(1e-9));
    }

    @Test
    void holidaysAreTheSameEveryYear() {
        assertThat(Season.isHoliday(LocalDate.of(2025, 11, 4))).isTrue();
        assertThat(Season.isHoliday(LocalDate.of(2026, 11, 4))).isTrue();
        assertThat(Season.isHoliday(LocalDate.of(2026, 11, 5))).isFalse();
    }

    @Test
    void shareStaysBetweenZeroAndOne() {
        for (LocalDate d = LocalDate.of(2026, 1, 1); d.getYear() == 2026; d = d.plusDays(1)) {
            assertThat(Season.share(d)).isBetween(0.0, 1.0);
        }
    }
}
```

```java
// src/test/java/example/velo/gen/RidesTest.java
package example.velo.gen;

import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;
import java.time.YearMonth;
import java.util.Map;
import java.util.stream.Collectors;

import static org.assertj.core.api.Assertions.assertThat;

class RidesTest {

    /** Десять минут на обычном — 99 ₽ без налога; дальше решает день. */
    @ParameterizedTest(name = "{0}, {1} с, {2} → {3} коп.")
    @CsvSource({
            // вид,   секунд, день,       цена, коп.
            "CLASSIC,   600,  2025-12-31, 11880",  // 99,00 ₽ + 20 %
            "CLASSIC,   600,  2026-01-01, 12078",  // 99,00 ₽ + 22 %: та же поездка, на день позже
            "ELECTRIC,  600,  2026-01-01, 15738",  // 129,00 ₽ + 22 %
            "CLASSIC,   601,  2026-01-01, 12088",  // 99,08 ₽ (секунда — 8,33 коп.) + 22 %
    })
    void priceByKindTimeAndDay(BikeKind kind, int seconds, LocalDate day, long price) {
        assertThat(Rides.price(kind, seconds, day)).isEqualTo(price);
    }

    /** В июле катаются в двадцать раз больше, чем в январе: доли месяцев — 1,00 и 0,05. */
    @Test
    void summerIsBusierThanWinter() {
        VeloData data = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 8, 1)));
        Map<YearMonth, Long> byMonth = data.rides().stream().collect(Collectors.groupingBy(
                r -> YearMonth.from(r.startedAt().atOffset(Period.ZONE)), Collectors.counting()));

        long january = byMonth.get(YearMonth.of(2026, 1));
        long july = byMonth.get(YearMonth.of(2026, 7));
        assertThat(july).isBetween(january * 15, january * 25);
    }
}
```

```java
// src/test/java/example/velo/money/MoneyTest.java
package example.velo.money;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class MoneyTest {

    /** a × num / den: половина — от нуля, меньше половины — к нулю. */
    @ParameterizedTest(name = "{0} × {1} / {2} = {3}")
    @CsvSource({
            // a,   num, den, ждём
            "  5,     1,   2,   3",  // 2,5 → 3: ровно половина — от нуля
            "  7,     1,   3,   2",  // 2,33 → 2
            "  8,     1,   3,   3",  // 2,67 → 3
            " -5,     1,   2,  -3",  // −2,5 → −3: от нуля, симметрично
            "4950,   20, 100, 990",  // НДС 20 % с 49,50 ₽ — ровно 9,90 ₽
            "  1,    22, 100,   0",  // 0,22 коп. → 0
            "  3,    22, 100,   1",  // 0,66 коп. → 1
            "  25,   22, 100,   6",  // 5,5 коп. → 6
    })
    void mulDivRoundsHalfUp(long a, long num, long den, long expected) {
        assertThat(Money.mulDiv(a, num, den)).isEqualTo(expected);
    }

    @Test
    void mulDivRejectsZeroDivisor() {
        assertThatThrownBy(() -> Money.mulDiv(1, 1, 0)).isInstanceOf(IllegalArgumentException.class);
    }

    @ParameterizedTest(name = "{0} коп. → {1}")
    @CsvSource({"0, 0.00", "5, 0.05", "4900, 49.00", "123456, 1234.56", "-510, -5.10"})
    void formatsTwoDigits(long kop, String text) {
        assertThat(Money.format(kop)).isEqualTo(text);
    }

    @Test
    void rublesToKopecks() {
        assertThat(Money.ofRub(49)).isEqualTo(4900);
    }
}
```

```java
// src/test/java/example/velo/money/VatTest.java
package example.velo.money;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class VatTest {

    /** Граница ставок: последний день 20 % и первый день 22 %. */
    @ParameterizedTest(name = "{0}: {1} коп. + {2} % = {3}")
    @CsvSource({
            // день,      без НДС, ставка, с НДС
            "2025-12-31,  10000,   20,    12000",
            "2026-01-01,  10000,   22,    12200",
            "2025-12-31,     25,   20,       30",  // 5 коп. ровно
            "2026-01-01,     25,   22,       31",  // 5,5 коп. → 6: половина — от нуля
            "2026-01-01,      1,   22,        1",  // 0,22 коп. → 0
    })
    void rateByDay(LocalDate day, long net, int rate, long gross) {
        assertThat(Vat.ratePct(day)).isEqualTo(rate);
        assertThat(Vat.gross(net, day)).isEqualTo(gross);
    }
}
```

```java
// src/test/java/example/velo/schema/TableTest.java
package example.velo.schema;

import example.velo.model.Ride;
import example.velo.model.Station;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Instant;
import java.util.Locale;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TableTest {

    @Test
    void headerAndLineKeepTheSameOrder() {
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 2, 5, start, start.plusSeconds(600), 9900);

        assertThat(VeloSchema.RIDE.header()).isEqualTo(
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t99.00");
    }

    /** Станции прошли через запись и вернулись теми же строками, что лежат в снимке. */
    @Test
    void stationLinesMatchTheSource() {
        Station first = StationSource.stations().getFirst();

        assertThat(VeloSchema.STATION.line(first)).isEqualTo("1\tВокзальная площадь\t58.41262\t36.23518\t30");
    }

    /** В русской локали дробь пишут через запятую; в файле она всегда через точку. */
    @Test
    void localeOfTheMachineDoesNotMatter() {
        Locale before = Locale.getDefault();
        try {
            Locale.setDefault(Locale.of("ru", "RU"));
            assertThat(ColType.DOUBLE.text(58.41262)).isEqualTo("58.41262");
        } finally {
            Locale.setDefault(before); // локаль — одна на всю программу, вернуть обязательно
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "Речной\tпорт", "Речной\nпорт", "Речной\\порт"})
    void textThatWouldBreakTheFileIsRefused(String name) {
        assertThatThrownBy(() -> ColType.TEXT.text(name))
                .hasMessageStartingWith("такой текст в TSV не записать");
    }
}
```
