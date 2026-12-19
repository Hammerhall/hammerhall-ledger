# Один заказ — разные действия

> «Первый раз в Spring» · статья 5 · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–4](https://hammerhall.io/ledger/spring/4-order):
> песочница `nakovalnya` принимает заказ телом `POST`, отменяет его
> `DELETE` и отвечает статусами `201`, `204` и `404`.
>
> **Что будет.** Как один адрес принимает разные методы и чем `PUT`
> отличается от `POST`; какие запросы можно повторить без вреда; второй
> способ описать адрес — функциональный маршрут.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем разные методы

Вера заказала с телефона капучино, это заказ 3. Бариста ещё варит
кофе Борису, а Вера передумала: ей латте и эклер. Отменить заказ
и сделать новый — плохо. Новый заказ получит номер 11 и встанет в конец
очереди, а Вера стояла третьей.

Сервис уже умеет показать заказ (`GET`), принять новый (`POST`)
и отменить (`DELETE`). Поправить заказ он не умеет. Для правки в HTTP
есть свой метод — `PUT`. В статье — как один адрес принимает разные
методы, какие запросы можно повторить без вреда и как ещё, кроме
аннотаций, Spring описывает адреса.

---

## Часть 1. Один адрес — разные методы

### Ресурс и коллекция

Посмотри на адреса заказов. `/orders/3` — один заказ, заказ Веры.
`/orders` — все заказы сразу. То, что живёт по адресу, называют
**ресурсом**: заказ, меню, счёт. Ресурс, в котором лежат другие, —
**коллекция**: в `/orders` лежат заказы.

Адрес называет ресурс, а метод говорит, что с ним сделать. Вот все
действия с заказами после этой статьи:

| запрос | что делает | ответ |
|---|---|---|
| `GET /orders?day=…` | заказы за день | `200` и массив |
| `POST /orders` | принять новый заказ | `201` и `Location` |
| `GET /orders/3` | показать заказ 3 | `200` и заказ |
| `PUT /orders/3` | заменить заказ 3 целиком | `200` и заказ |
| `DELETE /orders/3` | отменить заказ 3 | `204` |

У `/orders/3` три действия, и Spring различает их по методу:
`@GetMapping`, `@PutMapping` и `@DeleteMapping` с одним адресом над
тремя методами Java. Чужой метод получит `405`, как в статье 0.
`POST /orders/3` сервис не примет, а в заголовке `Allow` перечислит
методы адреса: `GET`, `PUT` и `DELETE`, в любом порядке.

🔑 Адрес называет, что именно: заказ 3 или все заказы. Метод говорит,
что с этим сделать: показать, заменить, отменить, добавить.

### Почему новый заказ — `POST`, а правка — `PUT`

`PUT` значит «положи это по этому адресу». Адрес называет клиент, и для
правки это годится: номер заказа он уже знает. А номер нового заказа
выдаёт стойка. Поэтому новый заказ шлют `POST` всей коллекции
`/orders`. А сервис отвечает, где заказ теперь живёт, — заголовком
`Location` (статья 4).

Номер, которого нет, стойка не знает: `PUT /orders/42` получит `404`
по правилу из статьи 4. Заводить заказы с придуманными номерами сервис
не даёт.

---

## Часть 2. `PUT`: заменить целиком

### Правка заказа

Новый метод в `OrderController`:

```java
@PutMapping("/{number}")                                       // PUT /orders/{number}
public Order edit(@PathVariable("number") int number, @RequestBody NewOrder form) {
    return counter.replace(number, form.guest(), form.items());   // номер из адреса, прочее — из тела
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи.

`@PutMapping` — то же, что `@PostMapping`, но для `PUT`. Номер заказа
метод берёт из адреса, гостя и позиции — из тела. Тело — та же запись
`NewOrder`, что у нового заказа в статье 4. Номера в ней нет, и здесь
он телу не нужен: номер уже стоит в адресе.

Стойка кладёт новый заказ на место старого:

```java
public synchronized Order replace(int number, String guest, List<Item> items) {   // в Counter
    Order order = new Order(number, guest, items);       // номер прежний, остальное — новое
    orders.set(orders.indexOf(order(number)), order);    // на место старого заказа
    return order;
}
```

`order(number)` находит прежний заказ, `indexOf` — его место в списке,
а `set` кладёт на это место новый. Заказа с таким номером нет —
`order(number)` бросит `NoSuchOrder`, и сервис ответит `404`. Новый
`Counter` целиком — в «Примере целиком».

### Отправить правку

Перезапусти сервис. Тело правки сохрани в файл `vera.json` в папке
проекта, рядом с `pom.xml`, а curl запускай из этой папки, как
в статье 4:

```json
{"guest":"Вера","items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
```

```bash
curl -i -X PUT -H "Content-Type: application/json" -d "@vera.json" http://localhost:8080/orders/3
```

С `-d` curl сам выбирает `POST`, а ключ `-X PUT` велит отправить `PUT`.

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 125
…

{"number":3,"guest":"Вера","items":[{"name":"латте","price":250,"qty":1},
{"name":"эклер","price":190,"qty":1}]}
```

Сервис шлёт тело одной строкой, длинные тела здесь разбиты. Номер
прежний, 3, и место в очереди тоже. Счёт пересчитался сам:
`GET /orders/3/bill` отдаёт `"toPay":396.00`. Это 440 ₽ за латте
и эклер минус 10 % по карте Веры.

### Целиком — значит целиком

`PUT` не правит отдельные поля, он заменяет заказ тем, что пришло. Чего
нет в теле, того не будет и в заказе. Допустим, приложение прислало
только позиции, без гостя. Такое тело — файл `items.json`, он тоже
в «Примере целиком»:

```json
{"items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
```

```bash
curl -i -X PUT -H "Content-Type: application/json" -d "@items.json" http://localhost:8080/orders/3
```

```
HTTP/1.1 200
…

{"number":3,"guest":null,"items":[{"name":"латте","price":250,"qty":1},
{"name":"эклер","price":190,"qty":1}]}
```

Поля `guest` в теле не было, и Jackson положил в запись `null`. Стойка
заменила заказ целиком, и он стал ничьим. Вера потеряла скидку: счёт
теперь `"toPay":440.00`, а не 396. Сервис ответил `200`, ведь он
не знает, что гость обязателен. Как отказать телу без гостя —
в продолжении серии.

💡 Поправить одно поле и не присылать остальные — работа другого метода,
`PATCH`. О нём тоже в продолжении серии.

---

## Часть 3. Что можно повторить

### Ответ потерялся

Телефон отправил запрос, а ответ не пришёл: в метро пропала связь.
Дошёл ли запрос до сервиса? Приложение этого не знает. Отправить
ещё раз или спросить гостя, что делать?

Ответ зависит от метода. Стандарт HTTP делит методы по двум свойствам:

* **безопасный** метод (safe) ничего не меняет на сервере, только
  читает. Это `GET`: спроси меню сто раз — меню останется прежним;
* **идемпотентный** метод (idempotent) можно повторить. Сколько ни
  присылай тот же запрос, итог на сервере такой же, как после одного.

| метод | меняет заказы | повтор — как один запрос |
|---|---|---|
| `GET` | нет | да |
| `PUT` | да | да |
| `DELETE` | да | да |
| `POST` | да | нет |

### `PUT` дважды

Отправь правку Веры из `vera.json` два раза подряд. Оба ответа совпадут:
`200`, те же 125 байт, тот же заказ 3. Второй `PUT`
положил по адресу то, что там уже лежало после первого. Заказов за день
по-прежнему десять. Ответ на правку потерялся — её можно просто
отправить ещё раз.

### `POST` дважды

А теперь дважды отправь заказ Зои из статьи 4:

```bash
curl -i -H "Content-Type: application/json" -d "@zoya.json" http://localhost:8080/orders
curl -i -H "Content-Type: application/json" -d "@zoya.json" http://localhost:8080/orders
```

Первый ответ несёт `Location: /orders/11`, второй — `Location: /orders/12`.
Два одинаковых запроса завели два заказа, и бариста сварит Зое два латте.
`POST` значит «прими ещё один», и каждый повтор — ещё один заказ.

🔑 `GET` и `PUT` можно повторить: второй такой же запрос ничего
не меняет сверх первого. Повтор `POST` заводит второй заказ. Как
принять повтор `POST` и не завести двойника — в продолжении серии.

---

## Часть 4. Второй способ описать адрес

### Маршрут вместо аннотации

До сих пор каждый адрес сервиса был аннотацией над методом контроллера.
У Spring MVC есть второй способ — **функциональные маршруты**
(functional endpoints). Адреса собирают обычным кодом в одну таблицу:
«адрес → что ответить». Ни контроллера, ни `@GetMapping` над методами.

Опишем так два адреса меню без параметров: цены `/menu/prices`
из статьи 2 и пароль `/wifi` из статьи 1. Методы `prices()` и `wifi()`
из `MenuController` убери: полный файл — в «Примере целиком». Их место
займёт новый класс рядом с остальными:

```java
@Configuration                                           // класс настроек: Spring создаёт его сам
public class MenuRoutes {

    private final Menu menu;

    public MenuRoutes(Menu menu) {                       // служба меню — через конструктор
        this.menu = menu;
    }

    @Bean                                                // что вернёт метод, то станет бином
    public RouterFunction<ServerResponse> routes() {
        return RouterFunctions.route()                   // начать таблицу маршрутов
                .GET("/menu/prices", request -> ServerResponse.ok().body(menu.prices()))
                .GET("/wifi", request -> ServerResponse.ok().body("Сеть Nakovalnya-Guest, пароль: kofe2026"))
                .build();                                // таблица готова
    }
}
```

Разберём сверху вниз:

* **`@Configuration`** — класс настроек (его ещё называют классом
  конфигурации). Spring создаёт его при запуске,
  как службу, и вызывает его методы с **`@Bean`**. Что вернул такой
  метод, Spring держит у себя бином. Подробно — в статье
  [«Зачем Spring»](https://hammerhall.io/ledger/articles/1-why-spring)
  серии «От Java к Spring Boot»;
* бин здесь — **`RouterFunction`**, таблица маршрутов. В угловых
  скобках — какой ответ она даёт: `ServerResponse`. Такой бин Spring
  найдёт сам, как находит контроллеры;
* `RouterFunctions.route()` начинает таблицу, `.GET(адрес, что ответить)`
  добавляет в неё строку, `.build()` закрывает;
* `ServerResponse.ok().body(…)` — ответ целиком, как `ResponseEntity`
  из статьи 3: статус `200` и тело. Тело Jackson пишет как обычно.

### Лямбда

Самое непривычное — второй аргумент `.GET`:

```java
request -> ServerResponse.ok().body(menu.prices())
```

Это **лямбда** — короткая функция без имени, которую передают как
значение. Слева от стрелки `->` — параметр, справа — что вернуть.
Читается так: «на запрос `request` — ответ `200` с ценами». Spring
вызовет эту функцию на каждый `GET /menu/prices`. Подробно о лямбдах —
в статье [«Стрим вместо цикла»](https://hammerhall.io/ledger/streams/1-stream-instead-of-loop)
серии «Стримы по шагам».

### Тот же ответ

Перезапусти сервис и спроси цены и пароль:

```bash
curl -i http://localhost:8080/menu/prices
curl -i http://localhost:8080/wifi
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 229
…

{"латте":250,"капучино":220,"эспрессо":150,…,"сырник":210,"эклер":190}
```

```
HTTP/1.1 200
Content-Type: text/plain;charset=UTF-8
Content-Length: 49
…

Сеть Nakovalnya-Guest, пароль: kofe2026
```

Тело цен здесь сокращено. На эти `GET` curl получил те же тела
и заголовки, что в статьях 1 и 2.

### Чем маршрут отличается от контроллера

Маршруты и контроллеры уживаются в одном приложении, но правила у них
разные:

* маршруты Spring спрашивает раньше контроллеров. Забудешь убрать
  `prices()` из `MenuController` — ответит маршрут. Spring об этом
  не предупредит ни при запуске, ни в логе;
* переменные пути и параметры маршрут достаёт из `request` строками.
  Аннотаций `@PathVariable` и `@RequestParam` здесь нет, и текст в число
  переводит твой код.

⚠️ Имя метода с `@Bean` — это имя бина. Назови метод `menu()` —
и приложение не запустится:

```
The bean 'menu', defined in class path resource [example/nakovalnya/MenuRoutes.class],
could not be registered. A bean with that name has already been defined in … Menu.class
and overriding is disabled.
```

«Бин `menu` не зарегистрировать: бин с таким именем уже есть». У службы
`Menu` имя бина — имя класса с маленькой буквы, `menu`. В логе это одна
строка, здесь она разбита и сокращена. Дай методу своё имя: в `MenuRoutes`
он называется `routes()`.

Какой способ выбрать? Дальше серия пишет адреса аннотациями: они короче,
и многое Spring делает за тебя. Маршруты ты встретишь в чужом коде
и в задачах, где адреса велено описать ими.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Что такое ресурс и коллекция? Почему новый заказ шлют `POST`
   на `/orders`, а правку — `PUT` на `/orders/3`?
2. Откуда метод `edit` берёт номер заказа, а откуда — гостя и позиции?
3. Приложение прислало `PUT` без гостя. Что стало с заказом и со счётом
   Веры? Почему сервис ответил `200`?
4. Чем безопасный метод отличается от идемпотентного? Какой из `GET`,
   `PUT` и `POST` какой?
5. Ответ на `PUT` потерялся. Можно ли отправить запрос ещё раз? А если
   это был `POST`?
6. Что делают `@Configuration`, `@Bean` и `RouterFunctions.route()`?
   Как читать лямбду `request -> …`?
7. Ты добавил маршрут `/menu/prices`, а метод `prices()` в контроллере
   оставил. Кто ответит на запрос? Узнаешь ли ты об этом из лога?
8. Почему метод с `@Bean` нельзя назвать `menu()`?

---

## Реши в кузнице

Задачи на то же самое — один ресурс и разные методы HTTP на нём —
в кузнице Spring Web Forge на платформе Hammerhall:

* [`StoCode0013`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0013) · по подписке;
* [`SupCode0007`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0007) · по подписке.

## Что дальше

[Статья 6 «Проверь свой сервис тестом»](https://hammerhall.io/ledger/spring/6-test):
как проверить адреса сервиса тестом за секунды — без запуска сервиса
и без curl.

## Первоисточники

* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  безопасные и идемпотентные методы в разделе 9.2, `PUT` и `POST`
  в разделе 9.3;
* [Spring Framework: Mapping Requests](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-requestmapping.html) —
  `@PutMapping` и родня, один адрес с разными методами;
* [Spring Framework: Functional Endpoints](https://docs.spring.io/spring-framework/reference/web/webmvc-functional.html) —
  маршруты, `RouterFunction`, `ServerResponse`;
* [Spring Framework: Java-based Container Configuration](https://docs.spring.io/spring-framework/reference/core/beans/java.html) —
  `@Configuration`, `@Bean` и имена бинов.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 5 — это её
полное состояние. От статьи 4 без изменений остаются `NakovalnyaApplication`,
`Item`, `Menu`, `Order`, `NewOrder`, `NoSuchOrder`, `Guest`, `Cards` и `Bill`.
Новый — `MenuRoutes`: цены и пароль переехали в него из `MenuController`.
`Counter` научился заменять заказ, в `OrderController` добавился `PUT`.
`pom.xml` прежний. Файлы `zoya.json`, `vera.json` и `items.json` положи
в папку проекта, рядом с `pom.xml`.

`zoya.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```

`vera.json`:

```json
{"guest":"Вера","items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
```

`items.json`:

```json
{"items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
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
}
```

```java
// src/main/java/example/nakovalnya/MenuRoutes.java
package example.nakovalnya;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.function.RouterFunction;
import org.springframework.web.servlet.function.RouterFunctions;
import org.springframework.web.servlet.function.ServerResponse;

/** Цены меню и пароль от Wi-Fi — функциональными маршрутами. */
@Configuration
public class MenuRoutes {

    private final Menu menu;

    public MenuRoutes(Menu menu) {
        this.menu = menu;
    }

    @Bean
    public RouterFunction<ServerResponse> routes() {
        return RouterFunctions.route()
                .GET("/menu/prices", request -> ServerResponse.ok().body(menu.prices()))
                .GET("/wifi", request -> ServerResponse.ok().body("Сеть Nakovalnya-Guest, пароль: kofe2026"))
                .build();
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

    /** Заменить заказ целиком: номер прежний, гость и позиции — новые; такого нет — NoSuchOrder. */
    public synchronized Order replace(int number, String guest, List<Item> items) {
        Order order = new Order(number, guest, items);
        orders.set(orders.indexOf(order(number)), order);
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
import org.springframework.web.bind.annotation.PutMapping;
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

    @PutMapping("/{number}")
    public Order edit(@PathVariable("number") int number, @RequestBody NewOrder form) {
        return counter.replace(number, form.guest(), form.items());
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
