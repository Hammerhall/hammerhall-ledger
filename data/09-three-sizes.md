# Три размера одного набора: на маленьких тестовых данных зелёное, на полных падает

> «Как сделать свою базу данных» · статья 9 · читать минут 20
>
> **Для кого.** Тест на маленьких данных зелёный, а на полных та же программа
> падает. Или полный набор собирается долго, и для каждой правки нужен другой,
> поменьше. Чтобы повторить, нужны JDK 25, Maven и песочница `velo` после
> [статьи 8](https://hammerhall.io/ledger/data/8-references-at-scale).
>
> **Что будет.** Три способа вырезать маленький набор из большого и что
> ломает каждый. Один генератор на три размера. И вопросы, на которые
> маленький набор отвечает неверно, хотя сам исправен.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем набору несколько размеров

У стойки велопроката висит камера. На снимке видно, как берут велосипед,
а в углу стоит время с точностью до секунды. Просят программу: по времени
найти поездку. Она короткая, поездки складывают в карту `Map`, где ключ —
время начала:

```java
// фрагмент: время начала → поездка
Map<Instant, Ride> byStart = rides.stream().collect(Collectors.toMap(Ride::startedAt, ride -> ride));
```

Проверили на маленьком наборе, в нём 1203 поездки. Карта собралась, тест
зелёный. На полном, где поездок 111 099, та же строка упала:

```
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2025-10-01T06:39:59Z …
```

В первый же день, в 06:39:59, взяли сразу два велосипеда, а ключ в карте может
быть только один. В полном наборе таких секунд 386, в маленьком — ни одной.
Ошибка была в программе с самого начала, маленький набор о ней промолчал.

Прокат и город Ольховск выдуманы. Велопроката в `hammerhall-data` нет — это
пример для статьи, и его полный набор собирается за секунды. А в тамошнем
наборе о банках 309 миллионов строк, и на его сборку отведено
[два часа](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/bnk/dataset.properties#L17-L19).
На таком каждую правку не проверишь. Нужен маленький набор на каждый день,
и нужно знать, о чём он молчит.

Если ты пришёл за одним ответом, вот он. Не вырезай маленький набор
из большого. Собери его той же программой, попросив меньше клиентов
и поездок. На нём проверяй каждую правку, а перед выпуском — на полном.

Полные файлы — в «Примере целиком» в конце. Там же строки `import`: в коротких
кусках их нет.

---

## Часть 1. Почему не вырезать

Полный набор уже есть, и мысль взять от него сотую часть приходит первой.
Попробуем три способа. Числа ниже посчитаны на полном наборе `velo`.

### Каждая сотая строка

Берём каждого сотого клиента и каждую сотую поездку. Вышло 69 клиентов
и 1111 поездок, размер подходящий. Теперь проверка ссылок из статьи 8:
у каждой поездки должны найтись её велосипед, клиент и станции. Она находит
1101 ошибку.

Клиентов и поездки выбирали порознь. Свой клиент оказался рядом только
у десяти поездок, то есть у одной из ста. Остальные ссылаются в пустоту.

### Первые строки

Тогда оставим всех клиентов, а поездок возьмём первую тысячу с небольшим.
Ссылки целы. Но набор теперь кончается утром 6 октября 2025 года, а полный
идёт четырнадцать месяцев. Пропали зима, лето, Новый год и смена налога
в январе. Всё, ради чего набор делали правдоподобным
в [статье 7](https://hammerhall.io/ledger/data/7-plausible-data).

### Клиент со всеми поездками

Третий способ аккуратнее. Берём каждого сотого клиента и все его поездки:
69 клиентов, 1130 поездок, ссылки целы, все месяцы на месте.

Сломалось другое. Велосипед начинает поездку там, где его вернули в прошлый раз
([статья 7](https://hammerhall.io/ledger/data/7-plausible-data)). Между двумя
оставшимися поездками на нём катались ещё десятки людей, а их мы выбросили.
Теперь велосипед сдали на одной станции, а следующая его поездка начинается
с другой. Таких скачков 871.

⚠️ Вырезка сохраняет ту связь, по которой её резали, и рвёт остальные.
Взял клиентов с поездками — порвал путь велосипеда. Взял велосипеды —
разорвёшь историю клиента.

Бывает, что другого пути нет: данные чужие, и заново их не собрать. Так
устроен в `hammerhall-data` набор об авиаперевозках. Вот что сказано о его
маленьком размере
([`dataset.properties`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/dataset.properties#L13)):
«≈ 1 % броней full со всеми их билетами, перелётами и талонами; справочники
и рейсы — целиком». Режут по брони и берут всё, что к ней относится. За это
тоже платят: чтобы вырезать малое, программа сначала читает большое целиком.

### Прогон в масштабе

Но у `velo` есть генератор. Его можно попросить сделать меньше с самого
начала. Сравним:

| способ | поездок | ссылки | месяцы | путь велосипеда |
|---|--:|---|---|---|
| каждая сотая строка | 1111 | битых 1101 | все | порван |
| первые строки | 1111 | целы | шесть дней октября | цел |
| клиент со всеми поездками | 1130 | целы | все | порван |
| меньший прогон генератора | 1203 | целы | все | цел |

В последней строке целы все столбцы: программа та же, и правила она
соблюдает те же. Меньше стало только поездок.

🔑 Маленький набор — это отдельный прогон в меньшем масштабе, а не вырезка
из полного.

---

## Часть 2. Один генератор, три размера

### Профиль

**Профиль** — это размер, в котором собирают набор. Их три, и отличаются они
одним числом, **масштабом**: какую долю клиентов и поездок взять от полного.

```java
public enum Profile {
    SMALL(0.01), MEDIUM(0.10), FULL(1.0);

    private final double scale;
    …
}
```

Уменьшают не всё. Шестнадцать станций, умноженные на одну сотую, — это ноль
станций, и ездить станет некуда. Поэтому станции и велосипеды во всех трёх
наборах одинаковы, а уменьшается только то, что прибывает каждый день.

В `hammerhall-data` рассудили так же
([`Profile.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Profile.java#L6-L7)):
профиль — «прогон генератора в масштабе… а не вырезка», справочники
«одинаковы во всех профилях».

### Поездок меньше: дольше ждать клиента

Генератор не выбрасывает готовые поездки. Велосипед в нём ждёт клиента, едет
и снова ждёт (статья 7). Чтобы поездок стало в сто раз меньше, ждать надо
в сто раз дольше:

```java
this.perBike = PER_BIKE * profile.scale();                 // в конструкторе, один раз
…
double pause = OPEN_SECONDS / (perBike * Season.share(day));
```

⚠️ Долю легко применить дважды: в конструкторе и ещё раз там, где считают
день. Каждая строка по отдельности выглядит верно, а вместо сотой части
выйдет десятитысячная. За этим следит тест `flowIsScaledOnce`. Когда
возьмёшь файлы статьи (ниже, «Собери три»), умножь в конструкторе
на `profile.scale()` ещё раз и запусти `mvn verify`:

```
[ERROR]   ProfileTest.flowIsScaledOnce:29
Expecting actual:
  9
to be close to:
  1110
by less than 20% but difference was 99.1891891891892%.
```

Вместо тысячи с лишним поездок — девять. Верни строку как было.

### Клиентов меньше: доля от итога

В обычный день записываются 15 новых клиентов. Возьми от них сотую часть,
получится 0,15, а после округления — ноль. И так каждый день:

| | день 1 | день 2 | день 3 | … | за 14 месяцев |
|---|--:|--:|--:|--:|--:|
| пришло в полном наборе | 500 | 15 | 15 | … | 6875 |
| сотая часть, округлили за день | 5 | 0 | 0 | … | 5 |
| сотая часть от всех, кто уже пришёл | 5 | 5 | 5 | … | 69 |

Поэтому считают иначе: сколько всего клиентов к этому дню у полного набора,
какая от них доля и скольких ещё не хватает.

```java
full += PER_DAY;                                           // к этому дню в полном наборе
long total = Math.round(full * profile.scale());           // столько должно быть у нас
while (ids.issued("rider") < total) {                      // добавить недостающих
    …
}
```

⚠️ Округляй итог, а не каждую порцию. С налогом в чеке та же история: сумма
округлённых долей и округлённая сумма — разные числа.

### Собери три

Возьми файлы из «Примера целиком» и положи их в `velo` поверх прежних. Размер
теперь второе слово команды:

```bash
mvn verify
java -cp target/classes example.velo.Main out-small small
java -cp target/classes example.velo.Main out-full full
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz         69 строк  содержимое 807e4d29112cd682…
ride.tsv.gz        1203 строк  содержимое d2daf1e563ec4bad…
ссылок проверено 5012, номера заняли 824 байт
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz       6875 строк  содержимое e1626bb4dbf6d0c9…
ride.tsv.gz      111099 строк  содержимое dfa4e58f12e5079b…
ссылок проверено 444596, номера заняли 17960 байт
```

Смотри на первые две строки. У станций и велосипедов сумма содержимого
([статья 5](https://hammerhall.io/ledger/data/5-content-not-bytes)) совпала:
это одни и те же таблицы. А полный набор — тот же, что в статье 8, профили
в нём ничего не сдвинули.

Все три рядом:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| станций и велосипедов | 16 и 200 | 16 и 200 | 16 и 200 |
| клиентов | 69 | 688 | 6875 |
| поездок | 1203 | 11 809 | 111 099 |
| папка на диске | 44 КБ | 256 КБ | 2,2 МБ |
| сборка целиком, секунд | 0,3 | 0,5 | 1,0 |

Время снято на двух процессорах, Java 25, куча 512 МБ: из семи запусков взят
серединный, у тебя будет свой. У `velo` счёт идёт на секунды, а набору о банках
на то же самое отвели два часа. Если размер не назвать, `Main` соберёт `small`:
случайно запустить быстрое не страшно.

---

## Часть 3. О чём молчит маленький

### Два велосипеда в одну секунду

Вернёмся к камере. Рядом с `pom.xml` сохрани программу. Она считает такие
секунды, а потом собирает карту из начала статьи:

```java
// SameSecond.java — запуск: SameSecond.java small|medium|full
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;

void main(String[] args) {
    List<Ride> rides = VeloData.generate(42, Period.VELO, Profile.parse(args[0])).rides();
    Map<Instant, List<Ride>> bySecond = rides.stream().collect(Collectors.groupingBy(Ride::startedAt));
    long shared = bySecond.values().stream().filter(same -> same.size() > 1).count();
    IO.println("поездок " + rides.size() + ", секунд с двумя велосипедами и больше: " + shared);

    Map<Instant, Ride> byStart = rides.stream().collect(Collectors.toMap(Ride::startedAt, ride -> ride));
    IO.println("карта собралась: " + byStart.size());
}
```

```bash
java -cp target/classes SameSecond.java small
java -cp target/classes SameSecond.java medium
java -cp target/classes SameSecond.java full
```

```
поездок 1203, секунд с двумя велосипедами и больше: 0
карта собралась: 1203
поездок 11809, секунд с двумя велосипедами и больше: 4
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2026-04-24T13:46:43Z …
поездок 111099, секунд с двумя велосипедами и больше: 386
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2025-10-01T06:39:59Z …
```

Сообщения об ошибке здесь сокращены. Поездок в `medium` меньше раз в девять,
а совпадений — почти в сто раз. Причина в том, что для совпадения нужны две
поездки сразу. Каждая стала вдесятеро реже, а их встреча — в сто раз:

```
full      386
medium    386 / (10 × 10)     ≈ 3,9      на деле 4
small     386 / (100 × 100)   ≈ 0,04     на деле 0
```

Это не каприз числа 42. Мы собрали двести маленьких наборов с разными seed,
начальными числами генератора, и в 187 из них такой секунды нет ни одной.

⚠️ Редкое исчезает из маленького набора первым. Так пропадает всё, для чего
должны сойтись две строки: два клиента у одной стойки, два события в один
миг, два одинаковых имени.

Починить программу недолго: на одну секунду в карте должен приходиться
список поездок. Такая карта уже есть выше, это `bySecond`. Но узнать, что
программа сломана, можно было только на большом наборе.

### Числа из маленького набора

Другая беда тише. Спроси три набора, в каком месяце катаются больше всего
и сколько в среднем стоит поездка в январе:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| поездок в июне 2026 | 215 | 1886 | 17 037 |
| поездок в июле 2026 | 169 | 1824 | 17 775 |
| самый горячий месяц | июнь | июнь | июль |
| поездок в январе | 7 | 100 | 902 |
| средняя цена в январе, ₽ | 266,98 | 254,46 | 238,20 |

Маленький набор ошибся и в месяце, и в цене, а в месяце с ним согласен
и `medium`. При этом ничего не сломано. Средняя цена по семи поездкам зависит
от каждой из них: попалась одна долгая, и ответ уже другой.

Есть вопросы, которые маленькому задавать нельзя вовсе. Велосипедов в нём
столько же, а поездок в сотню раз меньше. На один велосипед приходится
шесть поездок за четырнадцать месяцев, в полном — 555.

Поэтому маленькому набору задают вопрос «работает ли?». Вопрос «сколько?»
оставь полному.

### Допуск у теста

Тест на размер тоже приходится писать с запасом:

```java
assertThat(SMALL.rides().size()).isCloseTo(FULL.rides().size() / 100, withinPercentage(20));
assertThat(MEDIUM.rides().size()).isCloseTo(FULL.rides().size() / 10, withinPercentage(10));
```

Поездок в `small` 1203, а ровная сотая часть — 1110. Одна причина обычная:
чем меньше строк, тем сильнее их число гуляет от случая. Есть и вторая. Пока
велосипед едет, другому клиенту он не достанется. В полном наборе на это
уходит заметная часть дня, а в маленьком велосипед почти всегда свободен.
Поэтому поездок в нём чуть больше сотой части: на двадцати разных seed вышло
в среднем на 7 % больше.

То же заметили в `hammerhall-data`, в игровом наборе. Допуски там
([`Corridors.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/gam/src/main/java/io/hammerhall/data/gam/play/Corridors.java#L18-L21))
«у профилей меньше `full` — вдвое шире». А то, что зависит от плотности
игроков, например ожидание соперника, на них только печатают. Когда людей
в сто раз меньше, соперника ждут дольше, и это уже другая игра.

### Когда какой собирать

| размер | когда | что на нём видно |
|---|---|---|
| `small` | на каждой правке, в тестах | программа работает, ссылки целы, числа повторяются |
| `medium` | пробуешь запросы у себя на ноутбуке | первые редкие случаи |
| `full` | перед выпуском, целиком | всё остальное: редкое, память, время, размер файлов |

Так построена и проверка выпуска в `hammerhall-data`
([`data.yml`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L1-L2)):
«small дважды на Ubuntu и на Windows… full на Ubuntu с замером времени
и памяти». Дешёвое гоняют четыре раза, дорогое — один.

### Чем платим

* **Наборы разные, а не вложенные.** Ни одной поездки из `small` в полном
  нет. Нашёл ошибку в поездке 500 полного набора — в маленьком под этим
  номером едет другой человек.
* **Полный прогон всё равно обязателен.** Маленький его не заменяет,
  а бережёт от запуска ради опечатки.
* **Проверять надо каждый размер.** Суммы содержимого у трёх наборов разные,
  и хранить придётся все. Где их держат, рассказывает
  [статья 13](https://hammerhall.io/ledger/data/13-check-after-download).

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Программа ищет поездку по времени начала. Почему на `small` она работает,
   а на `full` падает?
2. Взяли каждого сотого клиента и каждую сотую поездку. Почему почти все
   ссылки оказались битыми?
3. Что сломается, если взять каждый сотый велосипед и все его поездки?
4. Почему станции не уменьшают вместе с поездками?
5. От пятнадцати клиентов в день нужна одна сотая. Почему нельзя округлять
   каждый день и что делают вместо этого?
6. В полном наборе какой-то случай, для которого должны сойтись две строки,
   встретился 50 раз. Сколько раз ждать его в `medium`?
7. Маленький набор говорит, что больше всего катаются в июне. Почему ему
   нельзя верить, хотя ошибок в нём нет?

---

## Что дальше

[Статья 10 «Нарочная грязь»](https://hammerhall.io/ledger/data/10-planted-dirt):
наши наборы пока слишком чистые. На них и запрос с ошибкой отвечает верно.

## Первоисточники

* [Java 25: Collectors](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html) —
  когда `toMap` бросает исключение и чем от него отличается `groupingBy`;
* [hammerhall-data: Profile](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Profile.java) —
  весь класс на одном экране;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html) —
  раздел Notes: почему вырезка части таблиц может не загрузиться обратно.

---

## Пример целиком

Это песочница `velo` после статьи 9. Новых файлов два: `Profile` и тест к нему.
Остальные четыре замени целиком, всё прочее остаётся от статьи 8.
`SameSecond.java` сюда не входит: он живёт рядом с проектом, а не в нём.

Три размера:

```java
// src/main/java/example/velo/gen/Profile.java
package example.velo.gen;

import java.util.Locale;

/**
 * Профиль — тот же прогон в другом масштабе, а не вырезка из полного. Справочники (станции, велосипеды)
 * одинаковы во всех профилях; клиентов и поездок в сутки — {@link #scale()} от полного.
 */
public enum Profile {
    SMALL(0.01), MEDIUM(0.10), FULL(1.0);

    private final double scale;

    Profile(double scale) {
        this.scale = scale;
    }

    /** Доля «живого» потока от {@code FULL}. */
    public double scale() {
        return scale;
    }

    /** Имя в командной строке: {@code small}, {@code medium}, {@code full}. */
    public String code() {
        return name().toLowerCase(Locale.ROOT); // ROOT: на турецкой локали «I» не станет «ı»
    }

    public static Profile parse(String code) {
        for (Profile p : values()) if (p.code().equals(code)) return p;
        throw new IllegalArgumentException("профиль: small | medium | full, а не " + code);
    }
}
```

Клиенты: доля от итога:

```java
// src/main/java/example/velo/gen/Riders.java
package example.velo.gen;

import example.velo.model.Rider;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Клиенты: регистрируются день за днём, номер — по порядку регистрации. */
public final class Riders {
    /** Сколько человек записалось в день открытия. */
    static final int FIRST_DAY = 500;
    /** Сколько приходит каждый следующий день. */
    static final int PER_DAY = 15;

    private Riders() {
    }

    /** Клиенты всех прошедших дней. */
    public static List<Rider> generate(Ids ids, Period period, Profile profile) {
        List<Rider> out = new ArrayList<>();
        long full = FIRST_DAY - PER_DAY; // сколько клиентов к этому дню у полного профиля
        for (LocalDate day : period.pastDays()) {
            full += PER_DAY;
            // доля берётся от итога, а не от дня: 1 % от пятнадцати человек в день округлился бы до нуля
            long total = Math.round(full * profile.scale());
            while (ids.issued("rider") < total) {
                long id = ids.next("rider");
                out.add(new Rider(id, "Клиент " + id, day)); // имена придумаем в статье 14
            }
        }
        return out;
    }
}
```

Поездки: доля — в паузе между клиентами:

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

    private final double perBike; // с долей профиля: она учтена здесь и больше нигде
    private final Streams.Stream stream;
    private final Ids ids;
    private final List<Station> stations;
    private final List<Bike> bikes;
    private final List<Rider> riders;
    /** Где велосипед стоит сейчас: следующая поездка начнётся там, где кончилась прошлая. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders,
                 Profile profile) {
        this.perBike = PER_BIKE * profile.scale();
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
        double pause = OPEN_SECONDS / (perBike * Season.share(day));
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

Набор целиком; без размера собирается полный, как раньше:

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;

import java.util.List;

/** Весь набор в памяти. Зависит только от аргументов {@link #generate}: ни часов, ни сети внутри нет. */
public record VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides) {

    /** Полный набор. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(ids, period, profile);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, profile).generate(period);
        return new VeloData(stations, bikes, riders, rides);
    }
}
```

Размер — второе слово команды:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/** Собрать набор: {@code java -cp target/classes example.velo.Main ПАПКА [small|medium|full]}. */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("запуск: java -cp target/classes example.velo.Main ПАПКА [small|medium|full]");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        // не сказали какой — берём маленький: он собирается за секунду
        Profile profile = args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL;
        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("ссылок проверено %d, номера заняли %d байт%n", refs.checked(), refs.bytes());
    }

    /** Сначала проверить таблицу, потом записать: набор с битой ссылкой до диска не доходит. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d строк  содержимое %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

Тест:

```java
// src/test/java/example/velo/gen/ProfileTest.java
package example.velo.gen;

import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.withinPercentage;

class ProfileTest {
    private static final VeloData SMALL = VeloData.generate(42, Period.VELO, Profile.SMALL);
    private static final VeloData MEDIUM = VeloData.generate(42, Period.VELO, Profile.MEDIUM);
    private static final VeloData FULL = VeloData.generate(42, Period.VELO, Profile.FULL);

    @Test
    void referenceTablesAreTheSame() {
        assertThat(SMALL.stations()).isEqualTo(FULL.stations());
        assertThat(SMALL.bikes()).isEqualTo(FULL.bikes());
    }

    /** Доля применена один раз: дважды — и вместо сотой части вышла бы десятитысячная. */
    @Test
    void flowIsScaledOnce() {
        assertThat(SMALL.riders()).hasSize(Math.round(FULL.riders().size() * 0.01f));
        assertThat(SMALL.rides().size()).isCloseTo(FULL.rides().size() / 100, withinPercentage(20));
        assertThat(MEDIUM.rides().size()).isCloseTo(FULL.rides().size() / 10, withinPercentage(10));
    }

    /** Маленький — не вырезка: его поездок в полном наборе нет, это другой прогон. */
    @Test
    void smallIsNotAPartOfFull() {
        assertThat(FULL.rides()).doesNotContain(SMALL.rides().getFirst());
    }

    /** Два велосипеда взяли в одну секунду: в маленьком наборе такого не бывает, в полном — сотни раз. */
    @Test
    void rareCaseLivesOnlyInFull() {
        assertThat(sameSecond(SMALL.rides())).isZero();
        assertThat(sameSecond(FULL.rides())).isGreaterThan(100);
    }

    private static int sameSecond(List<Ride> rides) {
        int n = 0;
        for (int i = 1; i < rides.size(); i++) {
            Ride a = rides.get(i - 1), b = rides.get(i);
            if (a.startedAt().equals(b.startedAt()) && a.bikeId() != b.bikeId()) n++;
        }
        return n;
    }

    @Test
    void unknownProfileIsRefused() {
        assertThat(Profile.parse("medium")).isEqualTo(Profile.MEDIUM);
        assertThatThrownBy(() -> Profile.parse("tiny"))
                .hasMessage("профиль: small | medium | full, а не tiny");
    }
}
```
