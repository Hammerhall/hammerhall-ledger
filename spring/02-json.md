# Как запись становится JSON

> «Сервис отвечает» · статья 2 · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0](https://hammerhall.io/ledger/spring/0-what-happens)
> и [1](https://hammerhall.io/ledger/spring/1-menu): у тебя есть песочница
> `nakovalnya`, а запись и список в ответе пишет Jackson.
>
> **Что будет.** Как Jackson пишет вложенные записи, словари, деньги
> и даты; почему сумма в ответе — `BigDecimal`; как назвать поле
> по договору, задать вид даты и спрятать поле из ответа.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем договор с приложением

Разработчики приложения для телефона посмотрели меню по адресу и взялись
за следующий экран — счёт. Гость видит, что заказал, скидку по карте
и сколько платить. Марта переслала их договор: как называются поля
ответа и в каком виде приходят сумма и дата.

Приложение читает ответ строго по договору. Поле с другим именем оно
не найдёт и покажет пустое место, дату в другом виде не разберёт.
А JSON за сервис пишет Jackson, по своим правилам. В статье — какие это
правила и как поменять их для одного поля, не трогая имена в Java.
Сквозной пример — заказ дня по номеру и счёт к нему.

---

## Часть 1. Что Jackson делает сам

### Заказ по номеру

Заказы дня хранит стойка — служба `Counter`, как `Menu` хранит меню.
Заказ — запись `Order`:

```java
public record Order(int number, String guest, List<Item> items) {   // номер за день, гость, позиции

    int total() {                                                   // сумма заказа в рублях
        int sum = 0;
        for (Item item : items) {
            sum += item.price() * item.qty();                       // цена за штуку × сколько штук
        }
        return sum;
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Возьми оттуда `Order.java` и `Counter.java`
и положи рядом с остальными: стойка знает десять заказов
за 19 декабря 2026 года. Отвечать будет новый контроллер:

```java
@RestController
public class OrderController {

    private final Counter counter;                        // стойка приходит через конструктор

    public OrderController(Counter counter) {
        this.counter = counter;
    }

    @GetMapping("/orders/{number}")                       // {number} — место для номера заказа
    public Order order(@PathVariable("number") int number) {
        return counter.order(number);                     // заказ с этим номером
    }
}
```

`{number}` в адресе — **переменная пути**: на её месте в запросе стоит
номер, `/orders/4` или `/orders/10`. `@PathVariable("number")` берёт
его оттуда и передаёт в параметр метода. Текст «4» Spring сам переводит
в число `int`. Подробно об адресах — в [статье 3 «Что говорит
адрес»](https://hammerhall.io/ledger/spring/3-address).

Перезапусти сервис и спроси заказ Глеба:

```bash
curl -i http://localhost:8080/orders/4
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 129
…

{"number":4,"guest":"Глеб","items":[{"name":"латте","price":250,"qty":2},
{"name":"чизкейк","price":320,"qty":1}]}
```

Тело приходит одной строкой, здесь оно разбито.

### Записи внутри записей

Правила из статьи 1 работают на любой глубине:

* запись — объект JSON, и каждый её компонент становится полем:
  `number`, `guest`, `items`;
* список — массив в том же порядке;
* запись в списке — объект в массиве: так пришли позиции заказа;
* **перечисление** (`enum`) — тип с готовым списком значений, например
  размер стакана `SMALL` или `LARGE`; в JSON пишется строкой с именем: `"LARGE"`;
* значение `null` — `null`, поле не пропадает.

Суммы в ответе нет. `total()` — обычный метод, и Jackson его не пишет,
даже с `public`. Jackson берёт компоненты записи и **геттеры** — открытые
методы вида `public int getTotal()`. Из геттера он делает поле `total`,
отбросив `get`. Без `public` геттер в JSON не попадёт. Но `Order`
описывает заказ для стойки, а не ответ приложению. Ответу дадим свою
запись — счёт, в части 2.

### Словарь — тоже объект

Приложению нужны и цены меню одним **словарём** (`Map`) — набором пар
«ключ → значение»: позиция → цена. Словарь собирает служба меню:

```java
public Map<String, Integer> prices() {                    // в Menu: позиция → цена
    Map<String, Integer> prices = new LinkedHashMap<>();  // помнит порядок, в котором клали пары
    for (Item item : items) {
        prices.put(item.name(), item.price());
    }
    return prices;
}
```

В `MenuController` — новый адрес:

```java
@GetMapping("/menu/prices")
public Map<String, Integer> prices() {
    return menu.prices();
}
```

```bash
curl http://localhost:8080/menu/prices
```

```
{"латте":250,"капучино":220,"эспрессо":150,"американо":170,"раф":290,"какао":200,
"матча":280,"чай":120,"круассан":180,"чизкейк":320,"сырник":210,"эклер":190}
```

Словарь Jackson пишет объектом: ключ становится именем поля,
а значение — значением. Пары идут в том порядке, в каком их отдаёт словарь. `LinkedHashMap`
помнит порядок вставки, поэтому цены идут как в меню; у `HashMap`
порядок не обещан.

Запись или словарь? Запись — когда имена полей известны заранее:
у заказа всегда `number`, `guest` и `items`. Словарь — когда имена полей
сами данные. Добавит Марта в меню глинтвейн — в ответе появится новое
поле, а код не изменится.

⚠️ В интернете ты увидишь `com.fasterxml.jackson.databind.ObjectMapper`
и совет подключить модуль `jackson-datatype-jsr310` для дат. Это
Jackson 2, с ним работали Boot 2 и 3. В Boot 4 работает Jackson 3:
его классы лежат в пакете `tools.jackson`, а даты Java он знает сам.
Аннотации, о которых часть 3, остались в `com.fasterxml.jackson.annotation`.

---

## Часть 2. Деньги и даты

### Счёт со скидкой

У постоянных гостей — карты со скидкой: у Анны 10 %, у Глеба 5 %.
Карты знает служба `Cards`, гостя — запись `Guest`:

```java
public record Guest(String name, String card, int discount) {   // имя, номер карты, скидка в %
}
```

У гостя без карты служба отдаёт номер `null` и скидку 0. Счёт — новая
запись:

```java
public record Bill(int number, Guest guest, List<Item> items, BigDecimal total, LocalDate day) {

    static Bill of(Order order, Guest guest, LocalDate day) {         // счёт по заказу
        int kopecks = order.total() * (100 - guest.discount());       // 430 ₽ × 90 % = 38 700 коп.
        return new Bill(order.number(), guest, order.items(), BigDecimal.valueOf(kopecks, 2), day);
    }
}
```

В `OrderController` допиши второй метод, а в конструктор — второй
параметр, `Cards cards`. `Guest`, `Cards` и `Bill` — в «Примере
целиком».

```java
    @GetMapping("/orders/{number}/bill")                  // счёт к заказу
    public Bill bill(@PathVariable("number") int number) {
        Order order = counter.order(number);
        return Bill.of(order, cards.guest(order.guest()), counter.day());   // гость с картой, день
    }
```

Счёт Анны:

```bash
curl http://localhost:8080/orders/1/bill
```

```
{"number":1,"guest":{"name":"Анна","card":"К-101","discount":10},
"items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}],
"total":387.00,"day":"2026-12-19"}
```

Гость — запись внутри записи, и Jackson написал его объектом в объекте.
Посмотрим на два новых поля: сумму и день.

### Почему `BigDecimal`

Сумма со скидкой бывает с копейками. У Зои карта на 15 %, и латте
за 250 ₽ обойдётся ей в 212,50 ₽. Хранить такую сумму можно тремя
способами:

* `int` — целые рубли: копейки пропадут;
* `double` — дробное число, но приблизительное: `0.1 + 0.2` в Java даёт
  `0.30000000000000004`. И знаков он не помнит: 387,00 Jackson напишет
  как `387.0`;
* `BigDecimal` — точное десятичное число, и оно помнит, сколько у него
  знаков после точки.

`BigDecimal.valueOf(38700, 2)` значит «38 700, и два последних знака —
после точки», то есть 387,00. Рубли умножаем на проценты, и выходят
копейки: 430 × 90 = 38 700. Целые числа считаются без ошибок,
в `BigDecimal` сумма переходит в самом конце. Jackson пишет `BigDecimal`
числом со всеми его знаками: `387.00`.

🔑 Деньги в ответе — `BigDecimal`: он точный и помнит копейки. `double`
для денег не годится.

### Даты по ISO

`day` пришёл строкой `"2026-12-19"`: год, месяц, день. Это **ISO 8601** —
международный стандарт записи дат. Так Jackson пишет даты и время Java,
если его не просить о другом:

| тип Java | в JSON |
|---|---|
| `LocalDate` — дата | `"2026-12-19"` |
| `LocalTime` — время | `"09:15:00"` |
| `LocalDateTime` — дата и время | `"2026-12-19T09:15:00"` |

Порядок «год, месяц, день» не путается между странами, а такие строки
сортируются как даты. Поэтому ISO — хороший выбор по умолчанию.

---

## Часть 3. Договор с приложением

### Что просит приложение

Сравни счёт с договором. Приложение показывает гостю поля как есть,
поэтому дату просит словами, а не по ISO:

| что | сервис пишет | приложение ждёт |
|---|---|---|
| сумма к оплате | `"total":387.00` | `"toPay":387.00` |
| день | `"day":"2026-12-19"` | `"day":"19 декабря 2026"` |
| номер карты | `"card":"К-101"` | поля нет |

Можно переименовать компонент `total` в `toPay`. Но тогда имена в коде
будет диктовать приложение, а у кода свои правила. Проще оставить
запись как есть и подсказать Jackson, как писать поле. Для этого
у Jackson есть аннотации — их ставят прямо перед компонентом записи.

### Три аннотации

```java
public record Bill(int number,
                   Guest guest,
                   List<Item> items,
                   @JsonProperty("toPay") BigDecimal total,                  // имя поля в JSON
                   @JsonFormat(pattern = "d MMMM yyyy", locale = "ru")       // вид даты в JSON
                   LocalDate day) {
```

```java
public record Guest(String name, @JsonIgnore String card, int discount) {   // номер карты — не в JSON
}
```

* `@JsonProperty("toPay")` — имя поля в JSON. В Java компонент
  по-прежнему `total`.
* `@JsonFormat` — вид значения. Образец `d MMMM yyyy` читается так:
  день без нуля впереди, месяц словом, год. `locale = "ru"` — язык,
  на котором пишется месяц.
* `@JsonIgnore` — поле в JSON не пишется вовсе. Номер карты телефону
  не нужен: скидку уже посчитали. А лишнее поле в ответе — лишний повод
  номеру уйти не туда. Аннотация стоит в самой `Guest`, поэтому номера
  не будет ни в одном ответе, где окажется гость.

Все три — из пакета `com.fasterxml.jackson.annotation`, добавлять в
`pom.xml` ничего не нужно: они приезжают со стартером веба.

```bash
curl http://localhost:8080/orders/1/bill
```

```
{"number":1,"guest":{"name":"Анна","discount":10},
"items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}],
"toPay":387.00,"day":"19 декабря 2026"}
```

⚠️ Без `locale` месяц будет на языке машины, где работает сервис:
на машине с английским выйдет `"19 December 2026"`.

🔑 Компоненты записи называют по правилам Java, а имя и вид поля
в JSON задаёт договор. Аннотации Jackson связывают одно с другим:
ответ меняется, а код Java — нет.

### Одна строка на всё приложение

Бывает, договор задаёт правило для всех полей сразу. Например, имена —
строчными буквами через подчёркивание: `card_number` вместо `cardNumber`.
Аннотация над каждым полем — долго, и одну легко забыть. Boot
настраивает Jackson строкой в файле настроек
`src/main/resources/application.properties` — этот файл создал
start.spring.io:

```properties
spring.jackson.property-naming-strategy=SNAKE_CASE
```

Имена из двух слов во всех ответах сервиса пойдут через подчёркивание.
Имя, заданное `@JsonProperty`, правило не трогает: `toPay` останется
`toPay`. В песочнице этой строки нет: у нашего договора правило другое.

⚠️ Во многих задачах кузни Boot нет, приложение поднимает проверка,
и строки `spring.jackson.*` там не действуют. Аннотации в самой записи
работают и там.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему в ответе на `/orders/4` нет суммы, хотя у `Order` есть метод
   `total()`? Какой метод Jackson написал бы в JSON?
2. Как Jackson пишет словарь? Почему цены пришли в порядке меню? Когда
   нужен словарь, а когда запись?
3. Чем `BigDecimal` лучше `int` и `double` для суммы к оплате? Что значит
   `BigDecimal.valueOf(38700, 2)`?
4. Как Jackson пишет `LocalDate` и `LocalDateTime`, если его не просить
   о другом?
5. Что делают `@JsonProperty`, `@JsonFormat` и `@JsonIgnore`? Почему
   не переименовать компонент записи?
6. Зачем `locale = "ru"` в `@JsonFormat`?
7. Договор требует имена через подчёркивание во всех ответах. Что
   поставить в Boot и почему во многих задачах кузни так не выйдет?

---

## Реши в кузнице

Задачи на то же самое — даты и деньги в JSON, имя, вид и скрытое поле
по договору — в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0003`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0003) · по подписке;
* [`AucCode0010`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0010) · по подписке;
* [`AucCode0011`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0011) · по подписке;
* [`AirCode0008`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0008) · по подписке.

## Что дальше

[Статья 3 «Что говорит адрес»](https://hammerhall.io/ledger/spring/3-address):
переменная пути всерьёз, параметры запроса и заголовки — как спросить
у сервиса заказы за день и заказы одного гостя.

## Первоисточники

* [Spring Boot: JSON](https://docs.spring.io/spring-boot/reference/features/json.html) —
  Jackson в Spring Boot: что Boot настраивает сам;
* [Spring Boot: Customize the Jackson JsonMapper](https://docs.spring.io/spring-boot/how-to/spring-mvc.html#howto.spring-mvc.customize-jackson-jsonmapper) —
  настройки `spring.jackson.*` для всего приложения;
* [Jackson Release 3.0](https://github.com/FasterXML/jackson/wiki/Jackson-Release-3.0) —
  чем Jackson 3 отличается от Jackson 2: пакеты, умолчания, даты;
* [Java SE 25: BigDecimal](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/math/BigDecimal.html) —
  точные десятичные числа: `valueOf`, знаки после точки, округление.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 2 — это её
полное состояние. От статьи 1 без изменений остаются `NakovalnyaApplication`
и `Item`; в `Menu` и `MenuController` добавились цены словарём; новые —
`Order`, `Counter`, `Guest`, `Cards`, `Bill` и `OrderController`. `pom.xml`
прежний: Jackson и его аннотации принёс стартер веба.

```java
// src/main/java/example/nakovalnya/NakovalnyaApplication.java
package example.nakovalnya;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class NakovalnyaApplication {

    public static void main(String[] args) {
        SpringApplication.run(NakovalnyaApplication.class, args);
    }
}
```

```java
// src/main/java/example/nakovalnya/Item.java
package example.nakovalnya;

/** Позиция заказа: напиток или десерт, цена за штуку в рублях, сколько штук. */
public record Item(String name, int price, int qty) {
}
```

```java
// src/main/java/example/nakovalnya/Menu.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Меню «Наковальни»: двенадцать позиций, цена за одну штуку. */
@Service
public class Menu {

    private final List<Item> items = List.of(
            new Item("латте", 250, 1),
            new Item("капучино", 220, 1),
            new Item("эспрессо", 150, 1),
            new Item("американо", 170, 1),
            new Item("раф", 290, 1),
            new Item("какао", 200, 1),
            new Item("матча", 280, 1),
            new Item("чай", 120, 1),
            new Item("круассан", 180, 1),
            new Item("чизкейк", 320, 1),
            new Item("сырник", 210, 1),
            new Item("эклер", 190, 1));

    /** Все позиции по порядку. */
    public List<Item> all() {
        return items;
    }

    /** Цены словарём «позиция → цена», в порядке меню. */
    public Map<String, Integer> prices() {
        Map<String, Integer> prices = new LinkedHashMap<>();
        for (Item item : items) {
            prices.put(item.name(), item.price());
        }
        return prices;
    }
}
```

```java
// src/main/java/example/nakovalnya/MenuController.java
package example.nakovalnya;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

@RestController
public class MenuController {

    private final Menu menu;

    public MenuController(Menu menu) {
        this.menu = menu;
    }

    @GetMapping("/menu")
    public List<Item> menu() {
        return menu.all();
    }

    @GetMapping("/menu/prices")
    public Map<String, Integer> prices() {
        return menu.prices();
    }

    @GetMapping("/wifi")
    public String wifi() {
        return "Сеть Nakovalnya-Guest, пароль: kofe2026";
    }
}
```

```java
// src/main/java/example/nakovalnya/Order.java
package example.nakovalnya;

import java.util.List;

/** Заказ: номер за день, имя гостя, позиции. */
public record Order(int number, String guest, List<Item> items) {

    /** Сумма заказа в рублях. */
    int total() {
        int sum = 0;
        for (Item item : items) {
            sum += item.price() * item.qty();
        }
        return sum;
    }
}
```

```java
// src/main/java/example/nakovalnya/Counter.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.List;
import java.util.NoSuchElementException;

/** Стойка: заказы дня по номерам. */
@Service
public class Counter {

    private final LocalDate day = LocalDate.of(2026, 12, 19);

    private final List<Order> orders = List.of(
            new Order(1, "Анна", List.of(new Item("латте", 250, 1), new Item("круассан", 180, 1))),
            new Order(2, "Борис", List.of(new Item("эспрессо", 150, 2))),
            new Order(3, "Вера", List.of(new Item("капучино", 220, 1))),
            new Order(4, "Глеб", List.of(new Item("латте", 250, 2), new Item("чизкейк", 320, 1))),
            new Order(5, "Анна", List.of(new Item("американо", 170, 1))),
            new Order(6, "Дина", List.of(new Item("раф", 290, 1), new Item("круассан", 180, 2))),
            new Order(7, "Егор", List.of(new Item("эспрессо", 150, 1))),
            new Order(8, "Вера", List.of(new Item("латте", 250, 1), new Item("чизкейк", 320, 2))),
            new Order(9, "Борис", List.of(new Item("капучино", 220, 3))),
            new Order(10, "Жанна", List.of(new Item("какао", 200, 1))));

    /** День, за который стойка хранит заказы. */
    public LocalDate day() {
        return day;
    }

    /** Заказ с этим номером; такого за день не было — исключение. */
    public Order order(int number) {
        for (Order order : orders) {
            if (order.number() == number) {
                return order;
            }
        }
        throw new NoSuchElementException("Заказа " + number + " сегодня не было");
    }
}
```

```java
// src/main/java/example/nakovalnya/Guest.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonIgnore;

/** Гость: имя, номер карты, скидка по карте в процентах. */
public record Guest(String name, @JsonIgnore String card, int discount) {
}
```

```java
// src/main/java/example/nakovalnya/Cards.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.util.List;

/** Карты гостей «Наковальни»: у кого какая скидка. */
@Service
public class Cards {

    private final List<Guest> guests = List.of(
            new Guest("Анна", "К-101", 10),
            new Guest("Борис", "К-102", 5),
            new Guest("Вера", "К-103", 10),
            new Guest("Глеб", "К-104", 5),
            new Guest("Дина", "К-105", 10),
            new Guest("Зоя", "К-106", 15));

    /** Гость по имени; карты нет — гость без номера и без скидки. */
    public Guest guest(String name) {
        for (Guest guest : guests) {
            if (guest.name().equals(name)) {
                return guest;
            }
        }
        return new Guest(name, null, 0);
    }
}
```

```java
// src/main/java/example/nakovalnya/Bill.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.JsonProperty;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

/** Счёт для телефона гостя: заказ, скидка по карте, сумма к оплате, день. */
public record Bill(int number,
                   Guest guest,
                   List<Item> items,
                   @JsonProperty("toPay") BigDecimal total,
                   @JsonFormat(pattern = "d MMMM yyyy", locale = "ru") LocalDate day) {

    /** Счёт по заказу: сумма со скидкой гостя, в рублях с копейками. */
    static Bill of(Order order, Guest guest, LocalDate day) {
        int kopecks = order.total() * (100 - guest.discount());
        return new Bill(order.number(), guest, order.items(), BigDecimal.valueOf(kopecks, 2), day);
    }
}
```

```java
// src/main/java/example/nakovalnya/OrderController.java
package example.nakovalnya;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class OrderController {

    private final Counter counter;
    private final Cards cards;

    public OrderController(Counter counter, Cards cards) {
        this.counter = counter;
        this.cards = cards;
    }

    @GetMapping("/orders/{number}")
    public Order order(@PathVariable("number") int number) {
        return counter.order(number);
    }

    @GetMapping("/orders/{number}/bill")
    public Bill bill(@PathVariable("number") int number) {
        Order order = counter.order(number);
        return Bill.of(order, cards.guest(order.guest()), counter.day());
    }
}
```
