# Ошибки одним языком

> «Ручка всерьёз» · статья 8 · читать минут 20
>
> **Для кого.** Ты прочитал [статьи 0–7](https://hammerhall.io/ledger/spring/7-validation):
> песочница `nakovalnya` отвечает статусами `201`, `204` и `404`, а кривое
> тело заказа получает `400` с перечнем полей от `@ExceptionHandler`.
>
> **Что будет.** Как отвечать на отказы исключениями, а не `if`
> в каждом методе. Как собрать обработчики для всего сервиса в одном
> классе и отвечать по стандарту — ProblemDetail. Что значат `400`,
> `404`, `409` и `422`.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем один язык

Вечером похолодало, и гость спросил в приложении глинтвейн. Приложение
написало «Сервис недоступен, попробуйте позже». Марта удивилась:
сервис работает, просто глинтвейна в меню нет.

```bash
curl -i http://localhost:8080/menu/глинтвейн
```

```
HTTP/1.1 500
Content-Type: application/json
…

{"timestamp":"2026-12-19T21:46:15.608Z","status":500,"error":"Internal Server Error",
"path":"/menu/%d0%b3%d0%bb%d0%b8%d0%bd%d1%82%d0%b2%d0%b5%d0%b9%d0%bd"}
```

Сервис шлёт тело одной строкой, длинные тела здесь разбиты. Служба
`Menu` не нашла позицию и бросила `NoSuchElementException`, а его никто
не поймал. Статья 4 обещала разобраться с такими ответами. Вот все
отказы сервиса, где спрашивают то, чего нет:

| запрос | сейчас |
|---|---|
| `GET /menu/глинтвейн` | `500` |
| `GET /orders/1/items/эклер` — в заказе Анны эклера нет | `500` |
| `GET /orders/mine` с `X-Card: 999` | `500` |
| `GET /orders/42` | `404`, тело Boot без причины |

Ни один из них не поломка: того, о чём спрашивают, просто нет. Приложению
нужен честный статус и тело, из которого видно, что именно не так. И
у отказов самого сервиса — тело одного вида на всех адресах: тогда
приложение разбирает их одним кодом, а не по-своему на каждом экране.

---

## Часть 1. Исключение вместо `if`

### Своё исключение

Можно в каждом методе контроллера спросить службу «а есть ли такое?»
и вернуть `ResponseEntity` со статусом `404`. Таких методов три,
и в каждом будет свой `if` и своё тело ответа. Но служба и так знает,
что позиции нет. Пусть она скажет об этом исключением, а ответ на него
соберут в одном месте, как в статье 4 с `NoSuchOrder`.

Исключение заводят своё — с тем, что пригодится в ответе:

```java
public class NoSuchItem extends RuntimeException {      // позиции нет — в меню или в заказе

    private final String name;                           // название, которое спросили

    public NoSuchItem(String name, String message) {
        super(message);                                  // текст для человека
        this.name = name;
    }

    public String name() {
        return name;
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. `Menu.item` теперь бросает
`new NoSuchItem(name, "Позиции «" + name + "» в меню нет")`,
а `Counter.item` — то же исключение с текстом «В заказе 1 нет
позиции «эклер»». Неизвестную карту `Cards.owner` отдаёт исключением
`NoSuchCard`. Новые службы целиком — в «Примере целиком».

### Обработчик в контроллере

Обработчик `@ExceptionHandler` ты видел в статье 7. Допиши такой
в `MenuController`:

```java
@ExceptionHandler(NoSuchItem.class)                      // позиции нет
@ResponseStatus(HttpStatus.NOT_FOUND)                    // ответ — 404
public String noSuchItem(NoSuchItem e) {
    return e.getMessage();                               // тело — текст исключения
}
```

```
HTTP/1.1 404
Content-Type: text/plain;charset=UTF-8
Content-Length: 56
…

Позиции «глинтвейн» в меню нет
```

Глинтвейн получил честный `404`. А `/orders/1/items/эклер` по-прежнему
отвечает `500`: позицию заказа отдаёт `OrderController`, а обработчик
контроллера видит только свои методы. Копировать его во все
контроллеры — тот же `if`, только крупнее.

### `@RestControllerAdvice`: один класс на весь сервис

**`@RestControllerAdvice`** — пометка класса, обработчики которого
работают для всех контроллеров приложения. Такой класс называют
**общим обработчиком**, в документации Spring — controller advice.
Перенеси обработчик из `MenuController` в новый класс рядом
с остальными:

```java
@RestControllerAdvice                                    // обработчики — для всех контроллеров
public class CafeErrors {

    @ExceptionHandler(NoSuchItem.class)
    @ResponseStatus(HttpStatus.NOT_FOUND)
    public String noSuchItem(NoSuchItem e) {
        return e.getMessage();
    }
}
```

Общий обработчик Spring находит сам, как контроллер или службу.
Перезапусти сервис — и `404` придёт с обоих адресов:

```
HTTP/1.1 404
Content-Type: text/plain;charset=UTF-8
Content-Length: 54
…

В заказе 1 нет позиции «эклер»
```

`@RestControllerAdvice` — это `@ControllerAdvice` и `@ResponseBody`
вместе: что вернул обработчик, то и тело ответа, как у `@RestController`.
Свой обработчик контроллера Spring спрашивает раньше общего. Появись
в `CafeErrors` обработчик того же исключения, что ловит `badOrder`
из статьи 7, на кривое тело заказа всё равно ответит `badOrder`.

🔑 Служба говорит «такого нет» исключением, а ответ на него собирают
в одном месте — в общем обработчике. Методы контроллеров остаются
короткими, и правило ответа одно на весь сервис.

---

## Часть 2. ProblemDetail

### Стандарт для отказа

Строку текста прочитает человек, но не программа: ей нужно знать,
какой это отказ, не разбирая слов. Для тела отказа есть стандарт —
**RFC 9457 «Problem Details for HTTP APIs»**. Тело — объект JSON
с такими полями:

| поле | что в нём |
|---|---|
| `type` | вид отказа — адрес, который его называет |
| `title` | короткий заголовок вида, один на все такие отказы |
| `status` | статус ответа числом, тот же, что в первой строке |
| `detail` | что случилось на этот раз — для человека |
| `instance` | этот случай отказа — обычно адрес запроса |

Сверх них можно класть свои поля. Тип такого ответа —
`application/problem+json`. Стандарт — не договор одной кофейни:
приложение, которое понимает ProblemDetail одного сервиса, поймёт
и другого.

### `ProblemDetail` в Spring

В Spring такое тело — класс **`ProblemDetail`** из пакета
`org.springframework.http`. Обработчик возвращает его вместо строки:

```java
@ExceptionHandler(NoSuchItem.class)
public ProblemDetail noSuchItem(NoSuchItem e) {
    ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
    problem.setType(URI.create("https://nakovalnya.example/problems/no-such-item"));   // вид отказа
    problem.setTitle("Позиции нет");                                                   // заголовок вида
    problem.setProperty("item", e.name());                                             // своё поле
    return problem;
}
```

* `forStatusAndDetail` заводит отказ со статусом и текстом `detail`;
* `setType` — адрес вида отказа. Открываться он не обязан, это имя;
  домен `.example` придуман как раз для примеров;
* `setProperty` кладёт своё поле. Приложение возьмёт из `item`
  название и подсветит его, не разбирая текст.

`@ResponseStatus` больше не нужна: статус Spring берёт из самого
`ProblemDetail`. Он же ставит `Content-Type`:

```
HTTP/1.1 404
Content-Type: application/problem+json
…

{"detail":"Позиции «глинтвейн» в меню нет","status":404,"title":"Позиции нет",
"type":"https://nakovalnya.example/problems/no-such-item","item":"глинтвейн"}
```

Поля стандарта Jackson пишет по алфавиту, свои — после них. Приложению
порядок не важен: поле в JSON ищут по имени.

### `instance` Spring не заполнит

⚠️ Поля `instance` в ответе нет. Spring сам его не заполняет, даже
когда `ProblemDetail` вернул обработчик. Адрес запроса обработчик
получит параметром **`HttpServletRequest`** — это запрос целиком, как
его видит сервер, из пакета `jakarta.servlet.http`:

```java
@ExceptionHandler(NoSuchItem.class)
public ProblemDetail noSuchItem(NoSuchItem e, HttpServletRequest request) {   // Spring передаст запрос
    …
    problem.setInstance(URI.create(request.getRequestURI()));                  // адрес запроса
```

`getRequestURI()` — путь запроса, как он пришёл: русские буквы — кодами,
как в статье 3.

### Все отказы — в одном классе

Обработчиков в `CafeErrors` теперь четыре: позиции нет, заказа нет,
карты нет и ещё один, о нём в части 3. Статус, текст и заголовок у
каждого отказа свои. А два адреса — вида отказа и запроса — у всех
ставятся одним способом, и это делает закрытый метод:

```java
@ExceptionHandler(NoSuchOrder.class)
public ProblemDetail noSuchOrder(NoSuchOrder e, HttpServletRequest request) {
    ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
    problem.setTitle("Заказа нет");
    return addressed(problem, "no-such-order", request);      // вид отказа и адрес запроса
}

private static ProblemDetail addressed(ProblemDetail problem, String kind, HttpServletRequest request) {
    problem.setType(URI.create("https://nakovalnya.example/problems/" + kind));
    problem.setInstance(URI.create(request.getRequestURI()));
    return problem;
}
```

Над `NoSuchOrder` из статьи 4 стояла `@ResponseStatus(HttpStatus.NOT_FOUND)`.
Убери её: статус теперь ставит обработчик, и правило живёт в одном
месте. `CafeErrors` целиком — в «Примере целиком»; обработчик
`otherGuest` оттуда пока пропусти — он из части 3. Перезапусти сервис:

```bash
curl -i http://localhost:8080/orders/42
```

```
HTTP/1.1 404
Content-Type: application/problem+json
…

{"detail":"Заказа 42 сегодня не было","instance":"/orders/42","status":404,"title":"Заказа нет",
"type":"https://nakovalnya.example/problems/no-such-order"}
```

Карта К-999 получит такой же ответ с видом `no-such-card`. В логе
тихо: отказ — обычный ответ, а не поломка.

### Тест из статьи 6 покраснел

Запусти тесты — `./mvnw test`. Один упадёт, здесь его строки разбиты:

```
[ERROR] Failures:
[ERROR]   OrderControllerTest.unknownOrderIs404:50
expected: ""
 but was: "{"detail":"Заказа 42 сегодня не было","instance":"/orders/42","status":404,
"title":"Заказа нет","type":"https://nakovalnya.example/problems/no-such-order"}"
```

Тест ждал на заказ 42 пустое тело, а пришёл ProblemDetail. Срез
`@WebMvcTest` поднимает и общие обработчики, так что `CafeErrors` работает
и в тесте. Тест сделал свою работу: ответ поменялся, и тест это заметил.
Поправь проверку под новый договор:

```java
assertThat(mvc.get().uri("/orders/42"))
        .hasStatus(HttpStatus.NOT_FOUND)
        .hasContentType(MediaType.APPLICATION_PROBLEM_JSON)       // ответ — ProblemDetail
        .bodyJson().extractingPath("$.title").isEqualTo("Заказа нет");
```

---

## Часть 3. Какой статус

### Что значат `400`, `404`, `409` и `422`

Статус говорит программе, что за отказ, ещё до того, как она прочтёт
тело. Отказы по вине клиента — семейство `4xx` (статья 0). Чаще других
встречаются четыре:

| статус | что значит |
|---|---|
| `400 Bad Request` | запрос кривой: тело не прочитать, или оно нарушает правила полей |
| `404 Not Found` | того, о чём спрашивают, нет |
| `409 Conflict` | запрос понятен, но спорит с тем, что уже есть у сервиса |
| `422 Unprocessable Content` | тело прочитано и верно по форме, но выполнить его нельзя |

Сам Spring ставит `400` на кривой запрос и `404` на неизвестный адрес.
`409` и `422` выбираешь ты: правил кофейни Spring не знает. Где кончается
`400` и начинается `422`, решает договор сервиса, об этом — в продолжении
серии. Вот отказы кофейни после этой статьи:

| что случилось | статус | кто отвечает |
|---|---|---|
| тело заказа без гостя или без позиций, `?qty=0` | `400` | `badOrder` и Spring (статья 7) |
| позиции нет в меню или в заказе | `404`, `no-such-item` | `CafeErrors` |
| заказа нет, карты нет | `404`, `no-such-order`, `no-such-card` | `CafeErrors` |
| правка переписывает заказ на другого гостя | `409`, `other-guest` | `CafeErrors` |

### `409`: правка спорит с заказом

Бариста хотел поправить на планшете заказ 5 Анны, а открыл заказ 3 Веры.
В правку ушло имя Анны:

```bash
curl -i -X PUT -H "Content-Type: application/json" -d "@anna.json" http://localhost:8080/orders/3
```

До этой статьи стойка молча переписала бы заказ 3 на Анну, вместе
с местом Веры в очереди. А правка спорит с тем, что уже лежит по адресу:
заказ 3 принят на Веру. Для такого спора в HTTP и есть `409 Conflict`.
Стандарт HTTP прямо советует его, когда тело `PUT` не сходится с тем,
что лежит по адресу. Правка меняет позиции, но не гостя:

```java
public synchronized Order replace(int number, String guest, List<Item> items) {   // в Counter
    Order old = order(number);
    if (!old.guest().equals(guest)) {                    // заказ принят на другого гостя
        throw new OtherGuest(number);
    }
    Order order = new Order(number, guest, items);
    orders.set(orders.indexOf(old), order);
    return order;
}
```

В `CafeErrors` — ещё один обработчик, со статусом `CONFLICT`:

```
HTTP/1.1 409
Content-Type: application/problem+json
…

{"detail":"Заказ 3 принят на другого гостя","instance":"/orders/3","status":409,
"title":"Гостя заказа не поменять","type":"https://nakovalnya.example/problems/other-guest"}
```

Заказ 3 остался Веры. Правка Веры из `vera.json` проходит, как раньше:
гость тот же, меняются позиции.

🔴 В отказе нет имени того, на кого принят заказ. Правку мог прислать
чужой телефон, и имя Веры ушло бы постороннему. В `detail` и в своих
полях — только то, что спрашивающий и так знает.

🔑 Статус говорит программе, что за отказ. ProblemDetail говорит, что
именно случилось: вид — программе, текст — человеку.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему на глинтвейн сервис отвечал `500`? Чем плох ответ «`if`
   в каждом методе»?
2. Зачем своё исключение `NoSuchItem`, если есть `NoSuchElementException`?
   Что в нём есть такого, чего нет в тексте?
3. Чем обработчик в контроллере отличается от общего обработчика? Кто
   ответит на кривое тело заказа, если обработчик этого исключения есть
   и в `OrderController`, и в `CafeErrors`, — и почему?
4. Какие поля у ProblemDetail? Чем `title` отличается от `detail`?
5. Откуда Spring берёт статус и `Content-Type`, когда обработчик вернул
   `ProblemDetail`? Как добавить своё поле?
6. Почему в ответе не было `instance` и как его заполнить?
7. Почему тест из статьи 6 покраснел и почему это хорошо?
8. Чем `409` отличается от `400` и `404`? Почему в отказе `other-guest`
   нет имени гостя?

---

## Реши в кузнице

Задачи на то же самое — свои отказы, обработчики в контроллере и общий
обработчик, ProblemDetail и статус на каждый исход — в кузнице
Spring Web Forge на платформе Hammerhall:

* [`SupCode0010`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0010) · по подписке;
* [`AucCode0022`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0022) · по подписке;
* [`AirCode0011`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0011) · по подписке;
* [`AucCode0017`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0017) · по подписке.

## Что дальше

[Статья 9а «Длинный список»](https://hammerhall.io/ledger/spring/9a-lists):
заказы дня страницами, сортировка и фильтры, и что из записи службы
уходит наружу.

## Первоисточники

* [RFC 9457: Problem Details for HTTP APIs](https://www.rfc-editor.org/rfc/rfc9457.html) —
  стандарт тела отказа: поля, `type`, свои поля;
* [Spring Framework: Error Responses](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-ann-rest-exceptions.html) —
  `ProblemDetail` в Spring MVC;
* [Spring Framework: Exceptions](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-exceptionhandler.html) —
  `@ExceptionHandler`: что он принимает и что может вернуть;
* [Spring Framework: Controller Advice](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-advice.html) —
  `@ControllerAdvice` и `@RestControllerAdvice`, кто кого спрашивает раньше;
* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  `409` при `PUT` в разделе 9.3.4, статусы `4xx` в разделе 15.5.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 8 — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новые файлы —
общий обработчик `CafeErrors` и исключения `NoSuchItem`, `NoSuchCard`
и `OtherGuest`. Изменились `Menu`, `Cards` и `Counter` (бросают свои
исключения), `NoSuchOrder` (без `@ResponseStatus`) и тест
`OrderControllerTest` (проверка заказа 42). От статьи 7 без изменений
остаются `NakovalnyaApplication`, `Item`, `MenuController`, `MenuRoutes`,
`Order`, `NewOrder`, `Guest`, `Bill` и `OrderController`. Файл `anna.json`
положи в папку проекта, рядом с `pom.xml` и прежними файлами JSON.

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

`ira.json`:

```json
{"guest":"Ира"}
```

`blank.json`:

```json
{"guest":"   ","items":[]}
```

`noqty.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250}]}
```

`anna.json`:

```json
{"guest":"Анна","items":[{"name":"латте","price":250,"qty":1}]}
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

    /** Позиция с этим названием; такой в меню нет — NoSuchItem. */
    public Item item(String name) {
        for (Item item : items) {
            if (item.name().equals(name)) {
                return item;
            }
        }
        throw new NoSuchItem(name, "Позиции «" + name + "» в меню нет");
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

import jakarta.validation.constraints.Positive;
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
                     @RequestParam(name = "qty", defaultValue = "1") @Positive int qty) {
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

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.util.List;

/** Тело запроса: заказ с телефона — кто заказывает и что; правила полей — аннотациями. */
public record NewOrder(
        @NotBlank(message = "назовите гостя")
        @Size(max = 20, message = "имя гостя — не длиннее 20 знаков")
        String guest,
        @NotEmpty(message = "в заказе нет ни одной позиции")
        List<Item> items) {
}
```

```java
// src/main/java/example/nakovalnya/NoSuchOrder.java
package example.nakovalnya;

/** Заказа с таким номером нет. */
public class NoSuchOrder extends RuntimeException {

    public NoSuchOrder(int number) {
        super("Заказа " + number + " сегодня не было");
    }
}
```

```java
// src/main/java/example/nakovalnya/NoSuchItem.java
package example.nakovalnya;

/** Позиции с таким названием нет — в меню или в заказе. */
public class NoSuchItem extends RuntimeException {

    private final String name;

    public NoSuchItem(String name, String message) {
        super(message);
        this.name = name;
    }

    /** Название, которое спросили. */
    public String name() {
        return name;
    }
}
```

```java
// src/main/java/example/nakovalnya/NoSuchCard.java
package example.nakovalnya;

/** Карты гостя с таким номером нет. */
public class NoSuchCard extends RuntimeException {

    public NoSuchCard(int number) {
        super("Карты К-" + number + " нет");
    }
}
```

```java
// src/main/java/example/nakovalnya/OtherGuest.java
package example.nakovalnya;

/** Правка переписывает заказ на другого гостя — так нельзя. */
public class OtherGuest extends RuntimeException {

    public OtherGuest(int number) {
        super("Заказ " + number + " принят на другого гостя");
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

    /** Заменить позиции, номер и гость прежние; заказа нет — NoSuchOrder, гость другой — OtherGuest. */
    public synchronized Order replace(int number, String guest, List<Item> items) {
        Order old = order(number);
        if (!old.guest().equals(guest)) {
            throw new OtherGuest(number);
        }
        Order order = new Order(number, guest, items);
        orders.set(orders.indexOf(old), order);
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

    /** Позиция заказа по названию; такой в заказе нет — NoSuchItem. */
    public synchronized Item item(int number, String name) {
        for (Item item : order(number).items()) {
            if (item.name().equals(name)) {
                return item;
            }
        }
        throw new NoSuchItem(name, "В заказе " + number + " нет позиции «" + name + "»");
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

    /** Имя гостя с картой К-number; такой карты нет — NoSuchCard. */
    public String owner(int number) {
        for (Guest guest : guests) {
            if (guest.card().equals("К-" + number)) {
                return guest.name();
            }
        }
        throw new NoSuchCard(number);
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

import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.ExceptionHandler;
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
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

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
    public ResponseEntity<Order> place(@Valid @RequestBody NewOrder form) {
        Order order = counter.place(form.guest(), form.items());
        URI location = URI.create("/orders/" + order.number());
        return ResponseEntity.created(location).body(order);
    }

    @PutMapping("/{number}")
    public Order edit(@PathVariable("number") int number, @Valid @RequestBody NewOrder form) {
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

    @ExceptionHandler(MethodArgumentNotValidException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, List<String>> badOrder(MethodArgumentNotValidException e) {
        Map<String, List<String>> reasons = new TreeMap<>();
        for (FieldError error : e.getFieldErrors()) {
            List<String> forField = reasons.computeIfAbsent(error.getField(), field -> new ArrayList<>());
            forField.add(error.getDefaultMessage());
        }
        return reasons;
    }
}
```

```java
// src/main/java/example/nakovalnya/CafeErrors.java
package example.nakovalnya;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.net.URI;

/** Отказы кофейни — ответом ProblemDetail, для всех контроллеров. */
@RestControllerAdvice
public class CafeErrors {

    @ExceptionHandler(NoSuchItem.class)
    public ProblemDetail noSuchItem(NoSuchItem e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
        problem.setTitle("Позиции нет");
        problem.setProperty("item", e.name());
        return addressed(problem, "no-such-item", request);
    }

    @ExceptionHandler(NoSuchOrder.class)
    public ProblemDetail noSuchOrder(NoSuchOrder e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
        problem.setTitle("Заказа нет");
        return addressed(problem, "no-such-order", request);
    }

    @ExceptionHandler(NoSuchCard.class)
    public ProblemDetail noSuchCard(NoSuchCard e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, e.getMessage());
        problem.setTitle("Карты нет");
        return addressed(problem, "no-such-card", request);
    }

    @ExceptionHandler(OtherGuest.class)
    public ProblemDetail otherGuest(OtherGuest e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.CONFLICT, e.getMessage());
        problem.setTitle("Гостя заказа не поменять");
        return addressed(problem, "other-guest", request);
    }

    /** Два адреса, одинаковые у всех отказов кофейни: вид отказа и адрес запроса. */
    private static ProblemDetail addressed(ProblemDetail problem, String kind, HttpServletRequest request) {
        problem.setType(URI.create("https://nakovalnya.example/problems/" + kind));
        problem.setInstance(URI.create(request.getRequestURI()));
        return problem;
    }
}
```

```java
// src/test/java/example/nakovalnya/OrderControllerTest.java
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;

/** Адреса заказов без сервера: стойка и карты — заглушки. */
@WebMvcTest(OrderController.class)
class OrderControllerTest {

    private static final Item LATTE = new Item("латте", 250, 1);
    private static final Item ECLAIR = new Item("эклер", 190, 1);

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private Counter counter;

    @MockitoBean
    private Cards cards;

    @Test
    void orderByNumber() {
        when(counter.order(4)).thenReturn(new Order(4, "Глеб", List.of(new Item("латте", 250, 2))));

        assertThat(mvc.get().uri("/orders/4"))
                .hasStatusOk()
                .hasContentType(MediaType.APPLICATION_JSON)
                .bodyJson().extractingPath("$.guest").isEqualTo("Глеб");
    }

    @Test
    void unknownOrderIs404() {
        when(counter.order(42)).thenThrow(new NoSuchOrder(42));

        assertThat(mvc.get().uri("/orders/42"))
                .hasStatus(HttpStatus.NOT_FOUND)
                .hasContentType(MediaType.APPLICATION_PROBLEM_JSON)    // ответ — ProblemDetail
                .bodyJson().extractingPath("$.title").isEqualTo("Заказа нет");
    }

    @Test
    void editReplacesWholeOrder() {
        when(counter.replace(3, "Вера", List.of(LATTE, ECLAIR)))
                .thenReturn(new Order(3, "Вера", List.of(LATTE, ECLAIR)));

        assertThat(mvc.put().uri("/orders/3")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"guest": "Вера",
                         "items": [{"name": "латте", "price": 250, "qty": 1},
                                   {"name": "эклер", "price": 190, "qty": 1}]}
                        """))
                .hasStatusOk()
                .bodyJson().isStrictlyEqualTo("""
                        {"number": 3, "guest": "Вера",
                         "items": [{"name": "латте", "price": 250, "qty": 1},
                                   {"name": "эклер", "price": 190, "qty": 1}]}
                        """);
    }

    @Test
    void mineSendsTotalInHeader() {
        LocalDate day = LocalDate.of(2026, 12, 19);
        when(cards.owner(101)).thenReturn("Анна");
        when(counter.day()).thenReturn(day);
        when(counter.orders(day, "Анна")).thenReturn(List.of(
                new Order(1, "Анна", List.of(LATTE, new Item("круассан", 180, 1))),
                new Order(5, "Анна", List.of(new Item("американо", 170, 1)))));

        assertThat(mvc.get().uri("/orders/mine").header("X-Card", "101"))
                .hasStatusOk()
                .hasHeader("X-Total", "600")
                .bodyJson().extractingPath("$[*].number").isEqualTo(List.of(1, 5));
    }
}
```
