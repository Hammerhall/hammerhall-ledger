# Заказ с телефона

> «Сервис отвечает» · статья 4 · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–3](https://hammerhall.io/ledger/spring/3-address):
> песочница `nakovalnya` отвечает на `GET`, читает путь, параметры
> и заголовки, а Jackson пишет записи в JSON.
>
> **Что будет.** Как принять заказ телом запроса `POST`; какой статус
> ответить на новый заказ, на отмену и на заказ, которого нет; что Spring
> отвечает сам, когда тело кривое.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем статус

Приложение для телефона научилось отправлять заказ, а бариста ждёт
его на планшете у стойки. Сервису пора заказ принять. Зоя сегодня
в кофейню не заходила. Она заказывает латте и круассан из дома,
а заберёт по дороге.

Телефон отправил заказ. Что ему нужно знать в ответ? Принят ли заказ,
какой у него номер и где потом смотреть, готов ли он. Передумала Зоя —
ушла ли отмена. Спросила чужой номер — есть ли такой заказ вообще.
«Принят», «сделано», «нет такого» приложение читает не из тела,
а из **статуса**. До сих пор статусы ставил Spring: `200`, `400`, `500`.
В статье — запрос с телом и статусы, которые выбираешь ты сам: `201`,
`204` и `404`.

---

## Часть 1. Заказ телом запроса

### Тело запроса

Запрос `GET` только спрашивает. Заказ — уже данные: кто заказывает,
какие позиции, сколько штук. В адрес их не уложишь, поэтому они едут
в **теле запроса**, в JSON. Метод — `POST`, «прими» (статья 0):

```
POST /orders HTTP/1.1
Host: localhost:8080
Content-Type: application/json

{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```

`Content-Type` теперь стоит в запросе: клиент говорит сервису, что
лежит в теле. Позиции приложение собрало из ответов меню: позиция
с количеством — `GET /menu/{name}?qty=…` из статьи 3.

### `@RequestBody`

Тело запроса принимает своя запись:

```java
public record NewOrder(String guest, List<Item> items) {   // кто заказывает и что
}
```

Почему не `Order`? У заказа есть номер, но номер выдаёт стойка,
а не телефон. В теле запроса номера нет — и запись своя. Метод
в `OrderController`:

```java
@PostMapping                                             // POST /orders
public Order place(@RequestBody NewOrder form) {         // тело запроса — в запись NewOrder
    return counter.place(form.guest(), form.items());    // стойка выдаёт номер и хранит заказ
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи.

`@PostMapping` — то же, что `@GetMapping`, но для `POST`. А **`@RequestBody`**
велит собрать параметр из тела запроса. Тело читает Jackson, как
в статье 2, только наоборот: из JSON в запись. Поле JSON идёт
в компонент записи с тем же именем, объект становится записью,
массив — списком.

Стойка выдаёт номер и запоминает заказ:

```java
public synchronized Order place(String guest, List<Item> items) {   // в Counter
    Order order = new Order(next, guest, items);         // следующий номер дня
    next++;
    orders.add(order);
    return order;
}
```

Номер — отдельный счётчик `next`, он начинается с 11. Почему не «заказов
в списке плюс один»? После отмены заказов станет меньше, и номер
повторится. Чтобы стойка могла добавлять и убирать заказы, список у неё
теперь изменяемый — `new ArrayList<>(…)`. Новый `Counter` целиком —
в «Примере целиком»; положи рядом и `NoSuchOrder.java`, о нём — часть 3.

💡 `synchronized` пускает в метод по одному. Tomcat обрабатывает запросы
одновременно, а стойка одна на всё приложение. Без `synchronized` два
гостя в одну секунду могли бы получить один номер.

### Отправить тело из curl

Сохрани тело в файл `zoya.json` в папке проекта, рядом с `pom.xml`
(файл есть в «Примере целиком»), и запускай curl из этой папки:

```bash
curl -i -H "Content-Type: application/json" -d "@zoya.json" http://localhost:8080/orders
```

`-d` — тело запроса; с ним curl сам выбирает `POST`. `@zoya.json` — взять
тело из файла: так не мучиться с кавычками внутри JSON. Кавычки вокруг
`@zoya.json` — для PowerShell, где `@` значит своё; там же пиши
`curl.exe`, как в статье 0. Запустишь curl не из той папки — он напишет
`Failed to open zoya.json` и ничего не отправит.

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 130
…

{"number":11,"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},
{"name":"круассан","price":180,"qty":1}]}
```

Сервис шлёт тело одной строкой, длинные тела здесь разбиты. Заказ
принят, номер 11. Но статус — `200`, «вот ответ», как на любой
`GET`. А о главном он молчит: на сервисе появилось новое.

⚠️ Забудешь `-H "Content-Type: application/json"` — curl пометит тело как
данные формы, `application/x-www-form-urlencoded`. Spring такое тело
в запись не читает и ответит `415 Unsupported Media Type`, с заголовком
`Accept: application/json, application/*+json` — что он принимает.
А тело, которое не разобрать как JSON (скажем, оборванное на полуслове),
даёт `400`. В обоих случаях метод не вызывается, а причину Spring пишет
в лог.

---

## Часть 2. Статус, который выбираешь ты

### `201`: создано

Для «запрос завёл новое» в HTTP есть свой статус — **`201 Created`**.
Его ставят аннотацией над методом:

```java
@PostMapping
@ResponseStatus(HttpStatus.CREATED)                      // ответить 201, а не 200
public Order place(@RequestBody NewOrder form) {
    return counter.place(form.guest(), form.items());
}
```

`@ResponseStatus` — какой статус ответить, если метод отработал
без исключения. `HttpStatus` — перечисление всех статусов HTTP, у каждого своё имя:
`CREATED` для `201`, `NO_CONTENT` для `204`, `NOT_FOUND` для `404`.

```
HTTP/1.1 201
Content-Type: application/json
…
```

### `Location`: где живёт заказ

Приложение покажет Зое «Заказ 11 принят» и потом будет спрашивать,
готов ли он. Каким адресом? Ответ на «создано» несёт и его — заголовок
**`Location`**. Заголовок в ответе ставит `ResponseEntity` из статьи 3,
а для `201` у него есть готовый способ:

```java
@PostMapping
public ResponseEntity<Order> place(@RequestBody NewOrder form) {
    Order order = counter.place(form.guest(), form.items());
    URI location = URI.create("/orders/" + order.number());   // где теперь живёт заказ
    return ResponseEntity.created(location).body(order);      // 201, Location и тело
}
```

`ResponseEntity.created(…)` ставит статус `201` и заголовок `Location`
разом, `.body(…)` — тело. Адрес — объект **`URI`** из JDK, его делает
`URI.create` из строки. `@ResponseStatus` здесь уже не нужен: статус
задаёт `ResponseEntity`.

```bash
curl -i -H "Content-Type: application/json" -d "@zoya.json" http://localhost:8080/orders
```

```
HTTP/1.1 201
Location: /orders/11
Content-Type: application/json
…

{"number":11,"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},
{"name":"круассан","price":180,"qty":1}]}
```

Номер снова 11: стойка хранит заказы в памяти, и заказы с телефона,
принятые до перезапуска сервиса, пропали.

`Location: /orders/11` — адрес без `http://localhost:8080`. Так можно:
клиент допишет начало сам, с того сервера, которому слал запрос.
По этому адресу заказ и правда есть, и счёт к нему тоже:

```bash
curl http://localhost:8080/orders/11/bill
```

```
{"number":11,"guest":{"name":"Зоя","discount":15},"items":[{"name":"латте","price":250,"qty":1},
{"name":"круассан","price":180,"qty":1}],"toPay":365.50,"day":"19 декабря 2026"}
```

У Зои скидка 15 %, и копейки, о которых говорила статья 2, наконец
пришли: 430 ₽ × 85 % = 365,50 ₽.

---

## Часть 3. Отмена и заказ, которого нет

### `204`: сделано, показывать нечего

Глеб передумал, и бариста отменяет его заказ 4 целиком. Для «удали»
в HTTP есть метод **`DELETE`**:

```java
@DeleteMapping("/{number}")                              // DELETE /orders/{number}
@ResponseStatus(HttpStatus.NO_CONTENT)                   // 204: сделано, тела нет
public void cancel(@PathVariable("number") int number) {
    counter.cancel(number);                              // стойка убирает заказ
}
```

```bash
curl -i -X DELETE http://localhost:8080/orders/4
```

```
HTTP/1.1 204
…
```

Метод `void` и ничего не возвращает — показывать нечего.
**`204 No Content`** так и говорит: «сделано, тела нет». Без
`@ResponseStatus` пришёл бы `200` с `Content-Length: 0`. Приложению
пришлось бы гадать, где ответ. `204` не оставляет вопроса: тела
не будет, и это нормально.

### `404`: заказа нет

Спроси заказ 4 после отмены. В статье 3 на номер, которого нет, приходил
`500`: стойка бросала исключение, и его никто не ловил. Но `500` значит
«сломалось у сервера», а сервер в порядке — заказа просто нет. Для
этого в HTTP есть **`404 Not Found`**.

Отвечать `404` научим само исключение. Стойка бросает своё —
`NoSuchOrder`:

```java
@ResponseStatus(HttpStatus.NOT_FOUND)                    // вылетело из контроллера — ответить 404
public class NoSuchOrder extends RuntimeException {

    public NoSuchOrder(int number) {
        super("Заказа " + number + " сегодня не было");
    }
}
```

`RuntimeException` — непроверяемое исключение: его не нужно объявлять
в `throws`. В `Counter.order` вместо `NoSuchElementException` теперь
`throw new NoSuchOrder(number)`. `@ResponseStatus` над классом исключения
работает так: исключение вылетело из метода контроллера — Spring
отвечает этим статусом.

```bash
curl -i http://localhost:8080/orders/4
```

```
HTTP/1.1 404
Content-Type: application/json
…

{"timestamp":"2026-12-19T14:56:24.502Z","status":404,"error":"Not Found","path":"/orders/4"}
```

Тело ошибки, как и у `400`, собрал Boot. Во многих задачах кузни его нет,
и у такого `404` там нет тела вовсе. Правило одно на все адреса:
`/orders/4/bill` и `DELETE /orders/42` тоже получают `404`, ведь
и счёт, и отмена сначала спрашивают у стойки заказ. И в логе тихо: `404`
не поломка, а честный ответ, и тревожиться сервису не о чем. Как отдать
в теле ошибки причину — в продолжении серии. Там же — позиция не из меню
и неизвестная карта: `/menu/xyz` и `X-Card: 999` пока отвечают `500`,
хотя и это не поломка.

### Статусы сервиса кофейни

| что случилось | статус | кто ставит |
|---|---|---|
| ответ на `GET` | `200` | Spring сам |
| заказ принят | `201` и `Location` | ты: `ResponseEntity.created` |
| заказ отменён | `204`, тела нет | ты: `@ResponseStatus` над методом |
| тело или параметр не разобрать | `400` | Spring сам |
| тело не JSON по `Content-Type` | `415` | Spring сам |
| заказа нет | `404` | ты: `@ResponseStatus` над исключением |
| сломалось у сервера | `500` | Spring сам, на непойманное исключение |

🔑 Статус — часть ответа, а не украшение. Приложение решает по нему,
что показать гостю. Создано новое — `201` и адрес. Сделано, показывать
нечего — `204`. Нет того, о чём спрашивают, — `404`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему заказ едет телом запроса, а не в адресе? Что сообщает
   `Content-Type` в запросе?
2. Что делает `@RequestBody`? Почему телу запроса нужна своя запись,
   а не `Order`?
3. Почему номер нового заказа — отдельный счётчик, а не «заказов плюс
   один»? Зачем `synchronized`?
4. Что ответит Spring на тело без `Content-Type: application/json`
   и на оборванный JSON? Вызовется ли метод?
5. Чем `201` лучше `200` для нового заказа? Что несёт заголовок
   `Location` и почему в нём нет `http://localhost:8080`?
6. Чем `204` отличается от `200` с пустым телом?
7. Почему на заказ, которого нет, правильно `404`, а не `500`? Как
   `@ResponseStatus` над исключением делает `404` на всех адресах сразу?

---

## Реши в кузнице

Задачи на то же самое — тело запроса, статусы `201` и `204`, `404`
по правилу — в кузнице Spring Web Forge на платформе Hammerhall:

* [`StoCode0010`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0010) · по подписке;
* [`AucCode0008`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0008) · по подписке;
* [`AucCode0009`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0009) · по подписке.

## Что дальше

[Статья 5 «Один заказ — разные действия»](https://hammerhall.io/ledger/spring/5-methods):
правка заказа до приготовления, какие запросы безопасно повторять,
и второй способ описать адреса.

## Первоисточники

* [Spring Framework: @RequestBody](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/requestbody.html) —
  как тело запроса становится параметром метода;
* [Spring Framework: ResponseEntity](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/responseentity.html) —
  ответ целиком: статус, заголовки, тело;
* [Spring Framework: Exceptions](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-servlet/exceptionhandlers.html) —
  кто превращает исключения в ответы, в том числе `@ResponseStatus`;
* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  `POST` и `DELETE` в разделе 9.3, `Location` в 10.2.2, статусы `201`,
  `204`, `404`, `415` в разделе 15.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 4 — это её
полное состояние. От статьи 3 без изменений остаются `NakovalnyaApplication`,
`Item`, `Menu`, `MenuController`, `Order`, `Guest`, `Cards` и `Bill`. Новые —
`NewOrder` и `NoSuchOrder`; `Counter` принимает и отменяет заказы,
в `OrderController` добавились `POST` и `DELETE`. `pom.xml` прежний.
Файл `zoya.json` положи в папку проекта, рядом с `pom.xml`.

`zoya.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```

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

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.NoSuchElementException;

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

    /** Позиция с этим названием; такой в меню нет — исключение. */
    public Item item(String name) {
        for (Item item : items) {
            if (item.name().equals(name)) {
                return item;
            }
        }
        throw new NoSuchElementException("Позиции «" + name + "» в меню нет");
    }

    /** Позиции не дороже max рублей, в порядке меню. */
    public List<Item> upTo(int max) {
        List<Item> cheap = new ArrayList<>();
        for (Item item : items) {
            if (item.price() <= max) {
                cheap.add(item);
            }
        }
        return cheap;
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
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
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
    public List<Item> menu(@RequestParam(name = "max", required = false) Integer max) {
        if (max == null) {
            return menu.all();
        }
        return menu.upTo(max);
    }

    @GetMapping("/menu/{name}")
    public Item item(@PathVariable("name") String name,
                     @RequestParam(name = "qty", defaultValue = "1") int qty) {
        Item item = menu.item(name);
        return new Item(item.name(), item.price(), qty);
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
// src/main/java/example/nakovalnya/NewOrder.java
package example.nakovalnya;

import java.util.List;

/** Тело запроса: заказ с телефона — кто заказывает и что. */
public record NewOrder(String guest, List<Item> items) {
}
```

```java
// src/main/java/example/nakovalnya/NoSuchOrder.java
package example.nakovalnya;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.ResponseStatus;

/** Заказа с таким номером нет — ответ 404. */
@ResponseStatus(HttpStatus.NOT_FOUND)
public class NoSuchOrder extends RuntimeException {

    public NoSuchOrder(int number) {
        super("Заказа " + number + " сегодня не было");
    }
}
```

```java
// src/main/java/example/nakovalnya/Counter.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.NoSuchElementException;

/** Стойка: принимает заказы, выдаёт номера, хранит заказы дня. */
@Service
public class Counter {

    private final LocalDate day = LocalDate.of(2026, 12, 19);

    private final List<Order> orders = new ArrayList<>(List.of(
            new Order(1, "Анна", List.of(new Item("латте", 250, 1), new Item("круассан", 180, 1))),
            new Order(2, "Борис", List.of(new Item("эспрессо", 150, 2))),
            new Order(3, "Вера", List.of(new Item("капучино", 220, 1))),
            new Order(4, "Глеб", List.of(new Item("латте", 250, 2), new Item("чизкейк", 320, 1))),
            new Order(5, "Анна", List.of(new Item("американо", 170, 1))),
            new Order(6, "Дина", List.of(new Item("раф", 290, 1), new Item("круассан", 180, 2))),
            new Order(7, "Егор", List.of(new Item("эспрессо", 150, 1))),
            new Order(8, "Вера", List.of(new Item("латте", 250, 1), new Item("чизкейк", 320, 2))),
            new Order(9, "Борис", List.of(new Item("капучино", 220, 3))),
            new Order(10, "Жанна", List.of(new Item("какао", 200, 1)))));

    private int next = 11;

    /** День, за который стойка хранит заказы. */
    public LocalDate day() {
        return day;
    }

    /** Принять заказ: выдать следующий номер и сохранить. */
    public synchronized Order place(String guest, List<Item> items) {
        Order order = new Order(next, guest, items);
        next++;
        orders.add(order);
        return order;
    }

    /** Отменить заказ целиком; такого нет — NoSuchOrder. */
    public synchronized void cancel(int number) {
        orders.remove(order(number));
    }

    /** Заказ с этим номером; такого нет — NoSuchOrder. */
    public synchronized Order order(int number) {
        for (Order order : orders) {
            if (order.number() == number) {
                return order;
            }
        }
        throw new NoSuchOrder(number);
    }

    /** Заказы за день по порядку; guest — только этого гостя, null — всех. */
    public synchronized List<Order> orders(LocalDate day, String guest) {
        List<Order> found = new ArrayList<>();
        if (!day.equals(this.day)) {
            return found;
        }
        for (Order order : orders) {
            if (guest == null || order.guest().equals(guest)) {
                found.add(order);
            }
        }
        return found;
    }

    /** Позиция заказа по названию. */
    public synchronized Item item(int number, String name) {
        for (Item item : order(number).items()) {
            if (item.name().equals(name)) {
                return item;
            }
        }
        throw new NoSuchElementException("В заказе " + number + " нет позиции «" + name + "»");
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
import java.util.NoSuchElementException;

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

    /** Имя гостя с картой К-number; такой карты нет — исключение. */
    public String owner(int number) {
        for (Guest guest : guests) {
            if (guest.card().equals("К-" + number)) {
                return guest.name();
            }
        }
        throw new NoSuchElementException("Карты К-" + number + " нет");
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

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.net.URI;
import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/orders")
public class OrderController {

    private final Counter counter;
    private final Cards cards;

    public OrderController(Counter counter, Cards cards) {
        this.counter = counter;
        this.cards = cards;
    }

    @GetMapping
    public List<Order> orders(@RequestParam("day") LocalDate day,
                              @RequestParam(name = "guest", required = false) String guest) {
        return counter.orders(day, guest);
    }

    @PostMapping
    public ResponseEntity<Order> place(@RequestBody NewOrder form) {
        Order order = counter.place(form.guest(), form.items());
        URI location = URI.create("/orders/" + order.number());
        return ResponseEntity.created(location).body(order);
    }

    @DeleteMapping("/{number}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(@PathVariable("number") int number) {
        counter.cancel(number);
    }

    @GetMapping("/{number}")
    public Order order(@PathVariable("number") int number) {
        return counter.order(number);
    }

    @GetMapping("/{number}/bill")
    public Bill bill(@PathVariable("number") int number) {
        Order order = counter.order(number);
        return Bill.of(order, cards.guest(order.guest()), counter.day());
    }

    @GetMapping("/{number}/items/{name}")
    public Item item(@PathVariable("number") int number, @PathVariable("name") String name) {
        return counter.item(number, name);
    }

    @GetMapping("/mine")
    public ResponseEntity<List<Order>> mine(@RequestHeader("X-Card") int card) {
        List<Order> orders = counter.orders(counter.day(), cards.owner(card));
        int total = 0;
        for (Order order : orders) {
            total += order.total();
        }
        return ResponseEntity.ok()
                .header("X-Total", String.valueOf(total))
                .body(orders);
    }
}
```
