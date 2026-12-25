# Номера, которые не съезжают: стабильные id в своём наборе данных

> «Как сделать свою базу данных» · статья 6 · читать минут 25
>
> **Для кого.** Ты пересобрал набор за больший срок, и ссылки на старые
> строки повели не туда. Чтобы повторить, нужны JDK 25, Maven и песочница
> `velo` после [статьи 5](https://hammerhall.io/ledger/data/5-content-not-bytes).
>
> **Что будет.** Почему номера съезжают, когда набор продлевают. В каком
> порядке их выдавать, чтобы старые остались на месте. Зачем набору своё
> «сегодня» и какой тест держит всё это.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем номеру стоять на месте

В начале марта тот, кто просит отчёт по прокату, нашёл странную поездку
и записал: «№ 5000, велосипед 10, 31 октября». Через месяц набор
продлили, добавили март. Теперь под номером 5000 лежит велосипед 8
и 18 января. Программа та же, случайные числа те же, ошибки в коде нет.
А запись ведёт не туда.

Номер строки живёт дольше, чем выпуск, в котором его увидели. Его
переписывают:

* в отчёт и в задачу: «посмотри поездку 5000»;
* в тест запроса: «поездка 5000 началась 31 октября»;
* в другую таблицу, собранную отдельно: жалоба хранит номер поездки.

Во всех трёх местах ждут, что в следующем выпуске номер значит то же
самое. А съехавший номер ничего не уронит. Строка с ним есть, только
другая, и ошибку замечают поздно.

Если ты пришёл за одним ответом, вот он. Выдавай номера в том порядке,
в каком события случились, день за днём. Новый месяц встанет в конец,
и старые строки не сдвинутся. Дальше — почему ломается порядок, который
первым приходит в голову, что ещё тянет за собой прошлое и каким тестом
это держать.

Пример — велопрокат выдуманного города Ольховска. Велопроката
в `hammerhall-data` нет — это пример для статьи. Станции и велосипеды
в песочнице уже есть, сейчас к ним добавятся клиенты и поездки. Полные
файлы — в «Примере целиком» в конце. Там же строки `import`: в коротких
кусках их нет.

---

## Часть 1. Откуда берётся сдвиг

### Велосипед за велосипедом

Велосипеды в [статье 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)
получали номера в цикле: первый, второй, третий. С поездками первая
мысль такая же. Берём велосипед, проходим по его дням и даём каждой
поездке следующий номер:

```java
// фрагмент: так делать не будем
for (Bike bike : bikes) {
    for (LocalDate day : days) {
        for (Ride ride : bikeDay(bike, day)) {             // поездки одного велосипеда за день
            out.add(withId(ride, ids.next("ride")));       // та же поездка, но с номером
        }
    }
}
```

Первые 525 номеров достанутся велосипеду 1, следующий получит
велосипед 2. Теперь прибавь март. У первого велосипеда поездок стало
больше, и остальные подвинулись:

| велосипед | набор до 1 марта | набор до 1 апреля |
|--:|--:|--:|
| 1 | 1–525 | 1–650 |
| 2 | 526–1079 | 651–1321 |
| 3 | 1080–1634 | 1322–1974 |
| 4 | 1635–2200 | 1975–2668 |

Мартовские поездки встали не в конец, а внутрь: по кусочку после каждого
велосипеда. Каждый такой кусочек толкает всех, кто за ним.

### Посчитай сдвиг

Возьми остальные файлы из «Примера целиком» и положи их в `velo` по путям
из первых строк. В корень песочницы добавь ещё один файл,
`ExtendPeriod.java`. Он собирает набор дважды, до 1 марта и до 1 апреля,
и смотрит, та ли поездка лежит под каждым номером:

```java
// ExtendPeriod.java
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;

static final int N = 5000;

void main() {
    List<Ride> before = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 3, 1))).rides();
    List<Ride> after = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 4, 1))).rides();

    Comparator<Ride> byBike = Comparator.comparing(Ride::bikeId).thenComparing(Ride::startedAt);
    compare("велосипед за велосипедом",
            before.stream().sorted(byBike).toList(), after.stream().sorted(byBike).toList());
    compare("день за днём", before, after);
}

void compare(String order, List<Ride> before, List<Ride> after) {
    int moved = 0;
    for (int i = 0; i < before.size(); i++) {
        if (!same(before.get(i), after.get(i))) moved++;
    }
    IO.println(order);
    IO.println("  было:  " + text(before.get(N - 1)));
    IO.println("  стало: " + text(after.get(N - 1)));
    IO.println("  под номером другая поездка: " + moved + " из " + before.size());
}

boolean same(Ride a, Ride b) {
    return a.bikeId() == b.bikeId() && a.startedAt().equals(b.startedAt());
}

String text(Ride r) {
    return "№ " + N + " — велосипед " + r.bikeId() + ", " + r.startedAt().atOffset(Period.ZONE).toLocalDate();
}
```

Это файл целиком. В Java 25 маленькую программу запускают прямо
из исходника: класс вокруг `main` не нужен, а `List` и `LocalDate` видны
и без `import`. Наивного порядка в `velo` нет, поэтому программа сама
раскладывает те же поездки по велосипедам.

```bash
mvn verify
java -cp target/classes ExtendPeriod.java
```

```
велосипед за велосипедом
  было:  № 5000 — велосипед 10, 2025-10-31
  стало: № 5000 — велосипед 8, 2026-01-18
  под номером другая поездка: 87578 из 88103
день за днём
  было:  № 5000 — велосипед 85, 2025-10-09
  стало: № 5000 — велосипед 85, 2025-10-09
  под номером другая поездка: 0 из 88103
```

Если вместо русских букв видишь кракозябры, напиши сразу после `java` флаг
`-Dstdout.encoding=UTF-8`.

Смотри на последнюю строку каждого порядка. В первом уцелели только 525
поездок велосипеда 1. Второй — тот, к которому мы идём.

### Съехал номер, а не поездка

Сами поездки не изменились. Велосипед 10 и в новом наборе выехал
31 октября в ту же секунду. Его случайные числа считаются по адресу:
из seed (начального числа, одного на весь набор), имени таблицы, номера
велосипеда и дня. В этом и был приём статьи 4.

От соседей в строке зависит только номер поездки. Он выдаётся по очереди,
и любая новая строка впереди его сдвигает.

Можно и номер посчитать из адреса, например хешем (статья 4) от велосипеда
и дня. Сдвига не будет, но числа выйдут огромными и пойдут вразброс.
У номеров подряд есть своя польза. По ним видно порядок, их легко прочесть
вслух,
а в [статье 8](https://hammerhall.io/ledger/data/8-references-at-scale)
они сберегут память. Поэтому очередь оставим и найдём такую, где новое
всегда встаёт последним.

---

## Часть 2. Номер в порядке времени

### Кто выдаёт номера

```java
public final class Ids {
    private final Map<String, Long> next = new TreeMap<>();

    public long next(String table) {                       // следующий номер таблицы: 1, 2, 3…
        long id = next.getOrDefault(table, 1L);
        next.put(table, id + 1);
        return id;
    }
    …
}
```

У каждой таблицы очередь своя: клиенты не занимают номера у поездок. Сам
класс ничего не обещает, он раздаёт номера тем, кто подошёл. Съедут они
или нет, решает порядок, в котором к нему подходят.

### День за днём

Поменяем циклы местами. Снаружи теперь дни, а велосипеды внутри:

```java
public List<Ride> generate(Period period) {
    List<Ride> out = new ArrayList<>();
    int known = 0;                                         // сколько клиентов уже записалось
    for (LocalDate day : period.pastDays()) {              // дни по порядку, от первого до вчера
        while (known < riders.size() && !riders.get(known).joined().isAfter(day)) known++;
        out.addAll(day(day, known));
    }
    return out;
}
```

`Period` — срок набора, о нём и о `known` расскажет часть 3. А вот один
день:

```java
private List<Ride> day(LocalDate day, int known) {
    List<Ride> drafts = new ArrayList<>();
    for (Bike bike : bikes) {
        if (!bike.since().isAfter(day)) drafts.addAll(bikeDay(bike, day, known));
    }
    // по времени начала, а в одну секунду — по номеру велосипеда
    drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));
    List<Ride> out = new ArrayList<>();
    for (Ride d : drafts) out.add(withId(d, ids.next("ride")));    // только теперь — номера
    return out;
}
```

`bikeDay` сочиняет поездки одного велосипеда за день. Он ждёт клиента,
едет, снова ждёт, и так до закрытия. Номер у этих поездок пока временный,
у всех единица. Когда день собран, поездки встают по времени начала
и получают настоящие номера. `Ride` — запись, поменять в ней поле нельзя,
поэтому `withId` делает копию.

Клиенты устроены так же. `Riders` идёт по дням, и тот, кто записался
сегодня, получает следующий номер.

🔑 Номер выдают в том порядке, в каком событие случилось. Тогда всё новое
встаёт позади старого, и двигать старое некому.

### Зачем сортировать внутри дня

Для продления хватило бы и внешнего цикла. Убери `drafts.sort`,
и `ExtendPeriod.java` по-прежнему ответит «0 из 88103»: новый день всё
равно встаёт за старыми.

Но номер 1 достанется велосипеду 1, который выехал в 9:27. А велосипед
149 выехал в 6:00, и номер у него будет больше. С сортировкой больший
номер значит «началась не раньше». Это удобно везде, где ищут последнее:
сто последних поездок — это сто последних номеров.

### Две поездки в одну секунду

⚠️ В наборе есть 1420 секунд, в которые начались сразу две поездки, а то
и три. По времени они равны, и кто из них первая, решает второй ключ
сортировки — номер велосипеда.

Удали `thenComparing(Ride::bikeId)`, и сегодня ничего не изменится, набор
выйдет тем же. `List.sort` обещает не переставлять равные элементы,
а велосипеды идут по номеру. Беда придёт позже. Кто-нибудь начнёт
перебирать велосипеды с конца или считать их в нескольких потоках,
и порядок равных станет другим. Мы проверили на обходе с конца: без
второго ключа номер сменили 2840 поездок, с ним — ни одной.

Отсюда правило для любой сортировки перед выдачей номеров: равных
остаться не должно. Последним ключом ставят то, чем такие строки точно
различаются. У нас это велосипед: дважды в одну секунду он не выезжает.

### Как это в `hammerhall-data`

В `hammerhall-data` номера выдаёт класс с тем же именем,
[Ids](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Ids.java).
Правило записано в его javadoc:

> id выдаётся в порядке появления сущности во времени (сутки за сутками;
> внутри суток — по стабильному ключу), тогда продление периода дописывает
> новые id в хвост, не трогая прежние.

«Сущность» здесь — всё, у чего есть свой номер: поездка, клиент, заказ.
«Стабильный ключ» — то, что не зависит от порядка обхода. У нас это
секунда начала и велосипед.

---

## Часть 3. У набора своё «сегодня»

### Дата — тоже вход

Поездки набора кончаются вчерашним днём. Каким именно? Первая мысль —
спросить у часов, `LocalDate.now()`. Мы так и собрали набор
24 декабря 2026 года, и вышло 281 907 поездок. На дату 25 декабря
выходит уже 282 569.

Код и seed те же, а набор каждый день другой. Сумма содержимого,
по которой узнают те же данные (статья 5), ни с чем не сойдётся. Тест,
который знает число строк, покраснеет утром сам. Поэтому дату программе
дают так же, как seed, — числом в коде:

```java
public record Period(LocalDate from, LocalDate to, LocalDate now) {
    public static final Period VELO = new Period(
            LocalDate.of(2025, 10, 1), LocalDate.of(2027, 6, 30), LocalDate.of(2026, 12, 1));
    …
    public List<LocalDate> pastDays() {
        return from.datesUntil(now).toList();              // от from до now; сам now не входит
    }
    …
}
```

**«Сегодня» набора** (`now`) — день, до которого в нём всё уже случилось.
Поездки есть за каждый день раньше него, а за него самого и позже их нет.
Когда набор собирали на самом деле, по данным не узнать, да это и неважно.

Продлить набор теперь значит поменять одну дату и выпустить новую версию.
В `ExtendPeriod.java` это делает `withNow`: начало то же, «сегодня»
другое.

⚠️ Класс с именем `Period` есть и в JDK, `java.time.Period`. Среда
разработки охотно подставит его в `import`, и код не соберётся. Нужен
`example.velo.time.Period`.

Рядом с датами в `Period` лежит `ZONE`, время Ольховска: постоянные три
часа от UTC. Название пояса, `Europe/Moscow`, здесь подвело бы. Правила
поясов приходят вместе с JDK и меняются (статья 5), а с ними поедет
и граница дня.

### План известен заранее

У `Period` есть и третья дата, `to`. Она позже «сегодня», и до неё
известны планы. Прокат закупает велосипеды партиями:

```java
static final List<Delivery> DELIVERIES = List.of(
        new Delivery(LocalDate.of(2025, 10, 1), 160),
        new Delivery(LocalDate.of(2026, 4, 1), 20),
        new Delivery(LocalDate.of(2027, 4, 1), 20));       // ещё в пути, но уже куплена
```

Последняя партия приедет через четыре месяца после «сегодня». Велосипеды
181–200 в таблице уже есть, поездок у них нет. Когда `now` дойдёт
до весны 2027 года, номера окажутся на месте, потому что их выдали
заранее.

⚠️ Партии стоят по порядку дней, и новую дописывают в конец. Вставь
десять велосипедов на 1 сентября 2026 года, и номер 181 перейдёт к одному
из них. Вся последняя партия съедет на десять. А вид и станцию велосипеда
генератор берёт по номеру (статья 4), и с новым номером они тоже
сменятся.

### Прошлое не заглядывает в будущее

Номер на месте — это ещё не вся строка на месте. Для каждой поездки
генератор выбирает клиента, и выбирает так:

```java
long rider = riders.get(r.between(0, known - 1)).id();     // только из тех, кто уже записался
```

`r` — генератор из статьи 4, а `known` — сколько клиентов записалось
к этому дню. Они лежат в начале списка, ведь их номера тоже выданы
по порядку.

⚠️ Напиши вместо `known - 1` проще, `riders.size() - 1`. Всё соберётся,
номера не сдвинутся ни на один. А потом набор продлят, список клиентов
вырастет с 2750 до 3215, и то же случайное число попадёт в другого
клиента:

| поездка 5000, 9 октября 2025 | клиент |
|---|--:|
| набор до 1 марта | 1653 |
| набор до 1 апреля | 1932 |

Изменились 88 013 поездок из 88 103. Здесь есть и вторая ошибка. Клиент
1653 записался в прокат 17 декабря, а поехал ещё 9 октября.

Обе лечатся одним правилом. Поездка знает только то, что было известно
в её день: сколько клиентов записалось, где стоит велосипед. Длина всего
списка, последний день набора, общее число строк — это сведения
из будущего. Возьмёшь хоть одно, и продление перепишет прошлое.

---

## Часть 4. Чем это держится

### Старый набор — начало нового

Проверять номера, клиентов и цены по отдельности не нужно. Обещание
одно: старый набор — это начало нового, строка в строку. Так его
и запишем:

```java
@Test
void longerPeriodOnlyAddsATail() {
    assertThat(APRIL.rides()).hasSizeGreaterThan(MARCH.rides().size());
    assertThat(APRIL.rides().subList(0, MARCH.rides().size())).isEqualTo(MARCH.rides());
    assertThat(APRIL.riders().subList(0, MARCH.riders().size())).isEqualTo(MARCH.riders());
    assertThat(APRIL.bikes()).isEqualTo(MARCH.bikes());    // планы закупок те же
}
```

`MARCH` и `APRIL` — два набора с разным «сегодня». Записи сравниваются
по всем полям, поэтому тест видит и съехавший номер, и чужого клиента.
С `riders.size() - 1` из прошлого раздела он падает на второй строке:

```
[ERROR]   VeloDataTest.longerPeriodOnlyAddsATail:29
```

Следом AssertJ печатает оба списка, это тысячи строк. Здесь их нет.
Пробовал сам — верни строку и собери: `mvn -q compile`.

⚠️ Первую строку теста легко принять за лишнюю. Без неё он позеленеет
и тогда, когда продление ничего не добавило: пустой хвост тоже
не трогает старое.

### Что вправе измениться

В `hammerhall-data` такой тест зовётся
[extendingThePeriodKeepsHistory](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/test/java/io/hammerhall/data/mov/site/SiteReleaseTest.java#L175-L222),
«продление хранит историю». Когда он падает, в сообщении написано:
«история короткого прогона изменилась при продлении».

Но сравнивает он не все поля. Рядом с тестом лежит список тех, кому
меняться можно. Например, у платежа это состояние и день возврата:
в марте платёж был оплачен, а в апреле деньги вернули. Строка та же,
номер тот же, просто её история ко дню выпуска не закончилась.

В `velo` такого списка нет, и вот почему. Прокат закрывается в 23:00,
а самая долгая поездка — 45 минут. Ни одна не переходит через полночь,
значит, и через «сегодня» тоже. Появятся в наборе абонементы, которые
отменяют через полгода, — понадобится и список.

### Собери и проверь

```bash
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 строк  содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк  содержимое 593334be3915ef9c…
rider.tsv.gz       6875 строк  содержимое e1626bb4dbf6d0c9…
ride.tsv.gz      266912 строк  содержимое 4929ee6050aca570…
```

Справа — начало суммы содержимого. У тебя она та же: от машины и от дня
сборки она не зависит.

### Чего номер не обещает

Номера держатся, пока набор продлевают. Другие правки их меняют:

* **Другое правило — другой набор.** Поменяешь seed, частоту поездок или
  тариф, и строки станут другими. Такой набор выпускают под новой
  версией. В следующей статье это случится с нами.
* **Начало не двигают.** Мы сдвинули его на день раньше, на 30 сентября,
  и изменились 257 959 строк из 266 912.
* **Прошлое не дополняют.** Забытую октябрьскую поездку вставить некуда:
  в своём дне она сдвинет всех, а в хвосте номер перестанет идти
  за временем.

### Чем платим

Пока день не собран целиком, ни одна его поездка номера не получит,
то есть день держат в памяти. А по двум номерам видно, сколько поездок
было между ними. Для выдуманного проката это не секрет, а настоящий мог
бы и не захотеть такое показывать.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Набор продлили на месяц, и под номером 5000 оказалась другая поездка.
   Почему никто не увидел ошибки?
2. Поездки нумеровали велосипед за велосипедом. Чьи номера переживут
   продление, а чьи нет?
3. Случайность не зависит от порядка вызовов. Почему это не спасло
   номера?
4. Зачем второй ключ сортировки, если без него сегодня выходит тот же
   набор?
5. Что сломается, если взять «сегодня» из `LocalDate.now()`? Назови две
   вещи.
6. Клиента выбрали из всего списка, а не из тех, кто уже записался. Какие
   две ошибки появились сразу?
7. Прокат решил докупить десять велосипедов на прошлую осень. Что будет
   с номерами партии, которая уже в плане?
8. Когда в тесте продления нужен список полей, которым можно меняться?

---

## Что дальше

Номера стоят на месте, но поездок в январе столько же, сколько в июле.
[Статья 7 «Правдоподобные тестовые данные»](https://hammerhall.io/ledger/data/7-plausible-data)
добавит в прокат зиму, субботу и цену, которая зависит от дня.

## Первоисточники

* [Java 25: List.sort](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/List.html#sort(java.util.Comparator)) —
  обещание не переставлять равные;
* [Java 25: LocalDate](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/time/LocalDate.html) —
  `datesUntil` и предупреждение о `now()` в тестах;
* [Java 25: Compact Source Files](https://docs.oracle.com/en/java/javase/25/language/compact-source-files-instance-main-methods.html) —
  программа из одного файла без класса;
* [hammerhall-data: Ids](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Ids.java) —
  правило номеров в `hammerhall-data`;
* [hammerhall-data: SiteReleaseTest](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/test/java/io/hammerhall/data/mov/site/SiteReleaseTest.java#L175-L222) —
  тест продления и список полей, которым можно меняться.

---

## Пример целиком

Это песочница `velo` после статьи 6: только новые и изменённые файлы,
остальные — из прошлых статей. `Bikes.java` и `BikesTest.java` замени
целиком. `ExtendPeriod.java` из части 1 сюда не входит, он нужен один раз.

```java
// src/main/java/example/velo/time/Period.java
package example.velo.time;

import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;

/**
 * Время набора: с какого дня по какой он говорит и какой день в нём «сегодня». Настоящую дату набор не знает:
 * иначе завтра та же программа собрала бы другие данные.
 *
 * @param from первый день
 * @param to   последний день: до него включительно известны планы — например, какие велосипеды привезут
 * @param now  «сегодня» набора: поездки случились только в дни раньше него
 */
public record Period(LocalDate from, LocalDate to, LocalDate now) {
    /** Время выпуска velo. */
    public static final Period VELO = new Period(
            LocalDate.of(2025, 10, 1), LocalDate.of(2027, 6, 30), LocalDate.of(2026, 12, 1));
    /** Время Ольховска — постоянный сдвиг от UTC, без перехода на летнее время. */
    public static final ZoneOffset ZONE = ZoneOffset.ofHours(3);

    public Period {
        if (!from.isBefore(now) || now.isAfter(to)) {
            throw new IllegalArgumentException("нужно from < now ≤ to: " + from + ", " + now + ", " + to);
        }
    }

    /** Прошедшие дни по порядку: от {@code from} до {@code now}, сам {@code now} не входит. */
    public List<LocalDate> pastDays() {
        return from.datesUntil(now).toList();
    }

    /** То же начало, но «сегодня» — другое. */
    public Period withNow(LocalDate day) {
        return new Period(from, to, day);
    }
}
```

```java
// src/main/java/example/velo/gen/Ids.java
package example.velo.gen;

import java.util.Map;
import java.util.TreeMap;

/**
 * Выдача номеров: своя последовательность у каждой таблицы, с 1. Сама по себе она ничего не обещает. Номера
 * не съезжают, если выдавать их в порядке времени: продлил набор — новые номера встали в хвост.
 */
public final class Ids {
    private final Map<String, Long> next = new TreeMap<>();

    /** Следующий номер таблицы: 1, 2, 3… */
    public long next(String table) {
        long id = next.getOrDefault(table, 1L);
        next.put(table, id + 1);
        return id;
    }

    /** Сколько номеров таблица уже получила. */
    public long issued(String table) {
        return next.getOrDefault(table, 1L) - 1;
    }
}
```

```java
// src/main/java/example/velo/gen/Bikes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Велосипеды проката: вид и станция приписки случайны, но у каждого номера — всегда одни и те же. */
public final class Bikes {
    /** Партия: в какой день привезли и сколько. */
    record Delivery(LocalDate day, int bikes) {
    }

    /** Все партии по порядку дней. Последняя ещё в пути: она позже «сегодня» набора, но уже куплена. */
    static final List<Delivery> DELIVERIES = List.of(
            new Delivery(LocalDate.of(2025, 10, 1), 160),
            new Delivery(LocalDate.of(2026, 4, 1), 20),
            new Delivery(LocalDate.of(2027, 4, 1), 20));
    /** Доля электровелосипедов. */
    static final double ELECTRIC = 0.3;

    private Bikes() {
    }

    /** Велосипеды всех партий, которые приходят не позже конца периода. */
    public static List<Bike> generate(Streams streams, Ids ids, List<Station> stations, Period period) {
        Streams.Stream stream = streams.stream("bike");
        List<Bike> out = new ArrayList<>();
        for (Delivery delivery : DELIVERIES) {
            if (delivery.day().isAfter(period.to())) break;
            for (int i = 0; i < delivery.bikes(); i++) {
                long id = ids.next("bike");
                SplitMix64 r = stream.at(id); // свой генератор у каждого номера
                BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
                Station home = stations.get(r.between(0, stations.size() - 1));
                out.add(new Bike(id, kind, home.id(), delivery.day()));
            }
        }
        return out;
    }
}
```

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

    public static List<Rider> generate(Ids ids, Period period) {
        List<Rider> out = new ArrayList<>();
        for (LocalDate day : period.pastDays()) {
            int count = day.equals(period.from()) ? FIRST_DAY : PER_DAY;
            for (int i = 0; i < count; i++) {
                long id = ids.next("rider");
                out.add(new Rider(id, "Клиент " + id, day)); // имена придумаем в статье 14
            }
        }
        return out;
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
    /** Сколько поездок в день у одного велосипеда, в среднем. */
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
        double pause = OPEN_SECONDS / PER_BIKE; // среднее ожидание, секунд
        int at = (int) r.exponential(pause);
        while (at < OPEN_SECONDS) {
            int seconds = r.between(5 * 60, 45 * 60);
            long rider = riders.get(r.between(0, known - 1)).id();
            int from = place.get(bike.id());
            int to = stations.get(r.between(0, stations.size() - 1)).id();
            Instant start = open.plusSeconds(at);
            Instant end = start.plusSeconds(seconds);
            // номер пока временный: настоящий поездка получит, когда день встанет по порядку
            out.add(new Ride(1, bike.id(), rider, from, to, start, end, price(bike.kind(), seconds)));
            place.put(bike.id(), to);
            at += seconds + (int) r.exponential(pause);
        }
        return out;
    }

    /** 49 ₽ за старт и поминутно: 5 ₽ обычный, 8 ₽ электро. Копейки — целым числом. */
    static long price(BikeKind kind, int seconds) {
        long perMinute = kind == BikeKind.ELECTRIC ? 800 : 500;
        return 4900 + perMinute * seconds / 60; // доля копейки отброшена; как округлять — статья 7
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }
}
```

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

    public static VeloData generate(long seed, Period period) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(ids, period);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders).generate(period);
        return new VeloData(stations, bikes, riders, rides);
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

/** Собрать набор: {@code java -cp target/classes example.velo.Main ПАПКА}. */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("запуск: java -cp target/classes example.velo.Main ПАПКА");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        VeloData data = VeloData.generate(SEED, Period.VELO);
        print(TsvGzWriter.write(out, VeloSchema.STATION, data.stations()));
        print(TsvGzWriter.write(out, VeloSchema.BIKE, data.bikes()));
        print(TsvGzWriter.write(out, VeloSchema.RIDER, data.riders()));
        print(TsvGzWriter.write(out, VeloSchema.RIDE, data.rides()));
    }

    private static void print(TsvGzWriter.Info i) {
        System.out.printf("%-15s %7d строк  содержимое %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

```java
// src/test/java/example/velo/gen/BikesTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class BikesTest {
    private final List<Station> stations = StationSource.stations();

    private List<Bike> bikes(long seed, LocalDate to) {
        Period period = new Period(Period.VELO.from(), to, LocalDate.of(2026, 3, 1));
        return Bikes.generate(new Streams(seed), new Ids(), stations, period);
    }

    /** Привезли новую партию — прежние сто шестьдесят не изменились. */
    @Test
    void newDeliveryDoesNotChangeTheOldBikes() {
        List<Bike> before = bikes(42, LocalDate.of(2026, 3, 31));
        List<Bike> after = bikes(42, LocalDate.of(2026, 4, 1));

        assertThat(before).hasSize(160);
        assertThat(after).hasSize(180);
        assertThat(after.subList(0, 160)).isEqualTo(before);
    }

    @Test
    void aboutThirtyPercentAreElectric() {
        long electric = bikes(42, LocalDate.of(2027, 6, 30)).stream()
                .filter(b -> b.kind() == BikeKind.ELECTRIC).count();

        assertThat(electric).isBetween(45L, 75L); // из 200 — около 60
    }

    @Test
    void otherSeedGivesOtherBikes() {
        LocalDate to = LocalDate.of(2026, 3, 31);

        assertThat(bikes(43, to)).isNotEqualTo(bikes(42, to));
    }
}
```

```java
// src/test/java/example/velo/gen/VeloDataTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

class VeloDataTest {
    private static final VeloData MARCH = until(LocalDate.of(2026, 3, 1));
    private static final VeloData APRIL = until(LocalDate.of(2026, 4, 1));

    private static VeloData until(LocalDate now) {
        return VeloData.generate(42, Period.VELO.withNow(now));
    }

    /** Набор продлили на месяц: всё, что уже было, осталось на своих местах, новое — в хвосте. */
    @Test
    void longerPeriodOnlyAddsATail() {
        assertThat(APRIL.rides()).hasSizeGreaterThan(MARCH.rides().size());
        assertThat(APRIL.rides().subList(0, MARCH.rides().size())).isEqualTo(MARCH.rides());
        assertThat(APRIL.riders().subList(0, MARCH.riders().size())).isEqualTo(MARCH.riders());
        assertThat(APRIL.bikes()).isEqualTo(MARCH.bikes()); // планы закупок те же
    }

    /** Как было бы, выдавай мы номера велосипед за велосипедом: у второго велосипеда всё бы съехало. */
    @Test
    void numberingByBikeWouldShift() {
        assertThat(firstPlaceOfBike2(APRIL.rides())).isGreaterThan(firstPlaceOfBike2(MARCH.rides()));
    }

    private static int firstPlaceOfBike2(List<Ride> rides) {
        return rides.stream()
                .sorted(Comparator.comparing(Ride::bikeId).thenComparing(Ride::startedAt))
                .map(Ride::bikeId).toList().indexOf(2L);
    }

    @Test
    void numbersFollowTime() {
        List<Ride> rides = MARCH.rides();
        for (int i = 0; i < rides.size(); i++) assertThat(rides.get(i).id()).isEqualTo(i + 1);

        assertThat(rides).isSortedAccordingTo(Comparator.comparing(Ride::startedAt));
    }

    /** Велосипед не прыгает: где его вернули, там его и взяли в следующий раз. */
    @Test
    void bikeStartsWhereItStopped() {
        Map<Long, Integer> place = new HashMap<>();
        for (Bike b : MARCH.bikes()) place.put(b.id(), b.homeStation());
        for (Ride r : MARCH.rides()) {
            assertThat(r.fromStation()).isEqualTo(place.put(r.bikeId(), r.toStation()));
        }
    }

    /** Весенняя партия уже в списке велосипедов, но ездить на ней ещё некому. */
    @Test
    void plannedBikesHaveNoRides() {
        List<Long> planned = MARCH.bikes().stream()
                .filter(b -> b.since().isAfter(LocalDate.of(2026, 3, 1))).map(Bike::id).toList();

        assertThat(planned).hasSize(40);
        assertThat(MARCH.rides()).extracting(Ride::bikeId).doesNotContainAnyElementsOf(planned);
    }
}
```
