# Что говорит адрес

> «Первый раз в Spring» · статья 3 · читать минут 20
>
> **Для кого.** Ты прочитал [статьи 0–2](https://hammerhall.io/ledger/spring/2-json):
> у тебя есть песочница `nakovalnya`, которая отдаёт меню, заказ
> по номеру и счёт к нему.
>
> **Что будет.** Как передать в метод часть адреса, параметр запроса
> и заголовок; что Spring отвечает сам, когда значения нет или оно
> кривое; как добавить в ответ свой заголовок.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем адресу говорить

К сервису кофейни пришли новые вопросы. Марта вечером спрашивает,
что за день заказала Анна. Гость в приложении кладёт в заказ две порции
латте и хочет знать, что в меню есть до 200 ₽. И каждый гость хочет
видеть свои заказы, не называя номеров.

На каждый вопрос свой метод с постоянным адресом не напишешь:
`/orders/anna`, `/orders/boris` — и так для каждого гостя и каждого дня.
Подробности вопроса едут в самом запросе. У запроса `GET` для этого три
места: путь (`/orders/4`), параметры после `?` (`/orders?day=2026-12-19`)
и заголовки (`X-Card: 101`). С путём ты встретился в статье 2:
`/orders/{number}`. В статье — все три
места и то, что Spring отвечает сам, когда в запросе чего-то нет или
оно кривое.

---

## Часть 1. Переменная пути

### Позиция по названию

Гость открывает в меню латте. Служба `Menu` умеет найти позицию
по названию: метод `item(name)`. В `MenuController` — новый адрес:

```java
@GetMapping("/menu/{name}")                              // {name} — место для названия позиции
public Item item(@PathVariable("name") String name) {    // название из адреса — в параметр
    return menu.item(name);
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Новые методы служб тоже там: возьми оттуда
`Menu.java`, `Counter.java` и `Cards.java` и замени ими прежние целиком.

`{name}` — **переменная пути**: кусок адреса, который в каждом запросе
свой. `@PathVariable("name")` берёт его и передаёт в параметр метода.
Имя в скобках — то же, что в фигурных скобках адреса. Его можно
и не писать, тогда Spring возьмёт имя параметра Java. Мы пишем всегда:
так сразу видно, какой кусок адреса куда идёт.

```bash
curl -i http://localhost:8080/menu/латте
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 41
…

{"name":"латте","price":250,"qty":1}
```

В адресе по правилам HTTP — только латиница, цифры и немного знаков.
Русские буквы едут кодами: «латте» становится `%d0%bb%d0%b0%d1%82%d1%82%d0%b5`.
Браузер и curl закодировали путь сами, а Spring раскодировал обратно —
в метод пришло «латте». Так ведёт себя curl в Linux, проверено
на версии 8.5. Если у тебя на этот запрос пришёл `400` или `500`, дай
название кодами: `curl -i http://localhost:8080/menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5`.

### Текст становится числом

Вспомни заказ по номеру из статьи 2:

```java
@GetMapping("/orders/{number}")
public Order order(@PathVariable("number") int number) {   // в адресе текст, в методе — int
```

В адресе всё — текст. Параметр метода — `int`, и Spring переводит
текст в число до вызова метода. `/orders/4` даёт заказ 4, а `/orders/01`
даёт заказ 1. А если перевести нельзя?

```bash
curl -i http://localhost:8080/orders/abc
```

```
HTTP/1.1 400
Content-Type: application/json
…

{"timestamp":"2026-12-19T14:40:57.961Z","status":400,"error":"Bad Request","path":"/orders/abc"}
```

`400` — запрос негодный. Метод `order` даже не вызывался: Spring
остановился раньше. Тело ошибки собрал Boot, и причины в нём нет.
Причину Spring пишет в лог сервиса:

```
WARN … Resolved [org.springframework.web.method.annotation.MethodArgumentTypeMismatchException:
Method parameter 'number': Failed to convert value of type 'java.lang.String' to required type 'int';
For input string: "abc"]
```

В логе это одна строка, здесь она разбита. «Не удалось перевести
строку в `int`». Непонятный `400` — первым делом смотри в лог.

Число бывает и правильным, а заказа с таким номером нет. Спроси
`/orders/11` — придёт `500`: стойка не нашла заказ и бросила исключение,
его никто не поймал. А `500` значит «сломалось у сервера», хотя сервер
в порядке: заказа просто нет. Правильный ответ здесь — `404`, его
сделаем в [статье 4 «Заказ с телефона»](https://hammerhall.io/ledger/spring/4-order).

### Точный адрес важнее переменной

Под `/menu/{name}` подходит и `/menu/prices` из статьи 2. Кто ответит?
Spring выбирает самый точный адрес: где меньше переменных. Цены
по-прежнему отдаёт метод `prices()`, а позиции с названием «prices»
метод `item` не увидит.

### Две переменные

Бариста хочет знать, сколько латте в заказе Глеба. Переменных в адресе
может быть сколько угодно:

```java
@GetMapping("/orders/{number}/items/{name}")             // заказ и позиция в нём
public Item item(@PathVariable("number") int number, @PathVariable("name") String name) {
    return counter.item(number, name);
}
```

```bash
curl http://localhost:8080/orders/4/items/латте
```

```
{"name":"латте","price":250,"qty":2}
```

---

## Часть 2. Общее начало адреса

В `OrderController` все адреса начинаются с `/orders`. Это общее
начало пишут один раз — над классом:

```java
@RestController
@RequestMapping("/orders")                               // общее начало всех адресов класса
public class OrderController {

    @GetMapping                                          // GET /orders
    public List<Order> orders(…) { … }

    @GetMapping("/{number}")                             // GET /orders/{number}
    public Order order(…) { … }

    @GetMapping("/{number}/bill")                        // GET /orders/{number}/bill
    public Bill bill(…) { … }
}
```

`@RequestMapping` над классом задаёт начало адреса, а `@GetMapping`
над методом — продолжение. `@GetMapping` без скобок — само начало,
`GET /orders`. Методы HTTP задаёт `@GetMapping` у каждого метода,
поэтому над классом стоит `@RequestMapping`: он годится для любого
метода HTTP. Переименуют `/orders` — править одну строку, а не каждую.

---

## Часть 3. Параметры запроса

### Обязательный: день

**Параметр запроса** (query parameter) идёт в адресе после `?`: пара
`имя=значение`, пары — через `&`. Путь называет, что спрашиваем:
«заказ 4». Параметры уточняют: «заказы за 19 декабря, только Анны».
Их порядок не важен, и не все обязательны.

Заказы за день отдаёт `GET /orders`. Стойка умеет отобрать их по дню
и гостю: метод `orders(day, guest)`, где `guest` равен `null` — все
гости.

```java
@GetMapping
public List<Order> orders(@RequestParam("day") LocalDate day,                        // ?day=…, обязательный
                          @RequestParam(name = "guest", required = false) String guest) {   // ?guest=…
    return counter.orders(day, guest);
}
```

`@RequestParam("day")` берёт из запроса параметр `day`. Как
и с переменной пути, Spring сам переводит текст в тип параметра —
здесь в дату `LocalDate`. Дату он понимает в виде ISO, как пишет её
Jackson (статья 2): `2026-12-19`.

```bash
curl "http://localhost:8080/orders?day=2026-12-18"
```

```
[]
```

Адрес с `?` бери в кавычки: без них консоль macOS (zsh) примет `?`
за знак подстановки в имени файла, и до curl дело не дойдёт.

Стойка хранит заказы только за 19 декабря, поэтому за 18-е — пустой
массив и статус `200`: спросили правильно, заказов просто нет.

Параметр с `@RequestParam` по умолчанию обязательный. Нет его — Spring
отвечает `400` и не зовёт метод. В логе — причина:

```
WARN … Resolved [org.springframework.web.bind.MissingServletRequestParameterException:
Required request parameter 'day' for method parameter type LocalDate is not present]
```

`?day=2026-12-32` — тоже `400`: такого дня нет. Кроме ISO Spring понимает
короткую дату на языке браузера или машины: при русском пройдёт
и `19.12.2026`, при английском — `12/19/26`. Чтобы вид даты не зависел
от языка, его задают аннотацией `@DateTimeFormat` перед параметром,
с образцом вроде того, что был у `@JsonFormat` в статье 2.

### Необязательный: гость

`required = false` делает параметр необязательным. Нет его в запросе —
в параметр метода придёт `null`, и стойка отдаст заказы всех гостей.
Есть — только заказы этого гостя:

```bash
curl -G --data-urlencode "day=2026-12-19" --data-urlencode "guest=Анна" http://localhost:8080/orders
```

```
[{"number":1,"guest":"Анна","items":[{"name":"латте","price":250,"qty":1},
{"name":"круассан","price":180,"qty":1}]},
{"number":5,"guest":"Анна","items":[{"name":"американо","price":170,"qty":1}]}]
```

Сервис шлёт тело одной строкой, длинные тела здесь разбиты.
`-G` велит curl собрать из `--data-urlencode` параметры после `?`
и закодировать русские буквы. Получится тот же запрос
`/orders?day=2026-12-19&guest=Анна`, только «Анна» — кодами.

⚠️ Путь curl кодирует сам, а параметры — нет. Напиши
`curl "http://localhost:8080/orders?day=2026-12-19&guest=Анна"` — и придёт
`400` со страницей HTML: запрос не пропустил сам Tomcat, до Spring
он не дошёл. Браузер кодирует и путь, и параметры. Если у тебя
и с `--data-urlencode` пришёл `[]`, дай имя кодами прямо в адресе:
`guest=%d0%90%d0%bd%d0%bd%d0%b0`.

### Число, которого может не быть: `max`

Позиции не дороже 200 ₽ отдаёт `GET /menu?max=200`, а без `max` —
всё меню:

```java
@GetMapping("/menu")
public List<Item> menu(@RequestParam(name = "max", required = false) Integer max) {   // Integer, не int
    if (max == null) {
        return menu.all();                               // max нет — всё меню
    }
    return menu.upTo(max);                               // позиции не дороже max
}
```

```bash
curl "http://localhost:8080/menu?max=200"
```

```
[{"name":"эспрессо","price":150,"qty":1},{"name":"американо","price":170,"qty":1},
{"name":"какао","price":200,"qty":1},{"name":"чай","price":120,"qty":1},
{"name":"круассан","price":180,"qty":1},{"name":"эклер","price":190,"qty":1}]
```

Почему `Integer`, а не `int`? У `int` нет «пусто»: `null` в него
не положишь. Объяви `int max` — и запрос без `max` упадёт с `500`.
В логе — `IllegalStateException`: «Optional int parameter 'max' is
present but cannot be translated into a null value due to being
declared as a primitive type». Spring сам советует взять
**класс-обёртку**: `Integer` для `int`, `Boolean` для `boolean`. В нём
«пусто» есть — это `null`.

### Умолчание: сколько порций

Приложение собирает заказ: две порции латте — какая это позиция?
Позиция `Item` знает, сколько штук: `qty`. Пусть `GET /menu/латте?qty=2`
отдаёт позицию на две порции, а без `qty` — на одну. Это **умолчание**
(`defaultValue`):

```java
@GetMapping("/menu/{name}")
public Item item(@PathVariable("name") String name,
                 @RequestParam(name = "qty", defaultValue = "1") int qty) {   // нет qty — значит 1
    Item item = menu.item(name);
    return new Item(item.name(), item.price(), qty);     // та же позиция, но qty штук
}
```

```bash
curl "http://localhost:8080/menu/латте?qty=2"
```

```
{"name":"латте","price":250,"qty":2}
```

Умолчание пишут строкой — так оно выглядело бы в адресе. С ним параметр
сам становится необязательным, и `int` здесь годится: пусто не бывает.
`?qty=` без значения тоже даёт умолчание, а `?qty=abc` — `400`.

Сведём:

| параметр | как объявить | нет в запросе | кривое значение |
|---|---|---|---|
| обязательный | `@RequestParam("day")` | `400` | `400` |
| необязательный | `required = false`, класс-обёртка | `null` | `400` |
| с умолчанием | `defaultValue = "1"` | умолчание | `400` |

🔑 Spring сам переводит путь, параметры и заголовки в типы параметров
метода. Не перевёл или обязательного нет — отвечает `400` и метод
не зовёт. В метод приходят уже готовые число, дата, строка.

---

## Часть 4. Заголовки

### Заголовок запроса: карта гостя

Гость открывает в приложении «Мои заказы». Путь и параметры говорят,
**что** спрашивают. А **кто** спрашивает, клиент сообщает заголовком —
как `Accept` из статьи 1 говорит, в каком виде нужен ответ. Приложение
шлёт номер карты гостя в своём заголовке `X-Card`. Свои заголовки часто
называют с `X-` в начале: так их видно среди стандартных.

```java
@GetMapping("/mine")                                     // GET /orders/mine
public ResponseEntity<List<Order>> mine(@RequestHeader("X-Card") int card) {   // номер карты из заголовка
    List<Order> orders = counter.orders(counter.day(), cards.owner(card));      // заказы владельца карты
    int total = 0;
    for (Order order : orders) {
        total += order.total();
    }
    return ResponseEntity.ok()                           // статус 200
            .header("X-Total", String.valueOf(total))    // свой заголовок ответа
            .body(orders);                               // тело — массив заказов
}
```

`@RequestHeader("X-Card")` работает как `@RequestParam`. Заголовок
по умолчанию обязателен: нет его — `400`. Текст Spring переводит в `int`,
и `abc` тоже даёт `400`. Служба карт знает, чья карта К-101: метод `owner(101)` отдаёт
«Анна». Адрес `/mine` не спутается с `/{number}`: точный адрес важнее
переменной.

```bash
curl -i -H "X-Card: 101" http://localhost:8080/orders/mine
```

```
HTTP/1.1 200
X-Total: 600
Content-Type: application/json
…

[{"number":1,"guest":"Анна","items":[{"name":"латте","price":250,"qty":1},
{"name":"круассан","price":180,"qty":1}]},
{"number":5,"guest":"Анна","items":[{"name":"американо","price":170,"qty":1}]}]
```

⚠️ В значении заголовка — латиница, цифры и знаки. Русские буквы
доедут до метода искажёнными: `-H "X-Guest: Анна"` приходит в метод
как `ÐÐ½Ð½Ð°`. Поэтому приложение шлёт номер карты без русской «К».

🔴 Заголовок клиент пишет какой захочет, и чужой номер карты тоже:
так любой увидит чужие заказы. Настоящий сервис узнаёт гостя по входу
с паролем, это отдельная тема. Здесь карта только показывает, как
читать заголовок.

### Свой заголовок в ответе

В ответе пришёл заголовок `X-Total: 600` — сумма заказов Анны по меню:
430 и 170. Почему не в теле? Экран «Мои заказы» ждёт массив, и итог
в массив не положишь. Обернуть массив в объект — сломать договор
с приложением. Итог едет рядом, заголовком.

Свой заголовок метод добавляет через **`ResponseEntity`** — ответ
целиком: статус, заголовки, тело. Метод возвращает уже не список,
а `ResponseEntity<List<Order>>`: в угловых скобках — что лежит в теле.
Ответ собирают по частям:

* `ResponseEntity.ok()` — статус `200`;
* `.header(имя, значение)` — заголовок;
* `.body(…)` — тело, его Jackson напишет как обычно.

Значение заголовка — всегда строка, поэтому число переводим
`String.valueOf`.
Со статусом через `ResponseEntity` поработаем в статье 4.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем переменная пути отличается от параметра запроса? Когда что
   выбрать?
2. Почему на `/orders/abc` приходит `400`, а на `/orders/11` — `500`?
   Где искать причину `400`?
3. Кто ответит на `GET /menu/prices`, если есть `/menu/{name}`, и почему?
4. Зачем `@RequestMapping` над классом и что значит `@GetMapping` без
   скобок?
5. Чем отличаются обязательный параметр, необязательный и параметр
   с умолчанием? Почему для необязательного `max` нужен `Integer`,
   а для `qty` годится `int`?
6. Почему `curl "…?guest=Анна"` получает `400` от Tomcat, а
   `curl /menu/латте` работает?
7. Что сообщают заголовки запроса и почему номер карты едет заголовком,
   а не параметром? Почему не годится заголовок с русским именем?
8. Как добавить в ответ свой заголовок и почему итог пришёл заголовком,
   а не в теле?

---

## Реши в кузнице

Задачи на то же самое — переменная пути, общее начало адреса, параметры
запроса и заголовки — в кузнице Spring Web Forge на платформе
Hammerhall:

* [`StoCode0005`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0005) · по подписке;
* [`StoCode0006`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0006) · по подписке;
* [`StoCode0007`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0007) · по подписке;
* [`AirCode0006`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0006) · по подписке.

## Что дальше

[Статья 4 «Заказ с телефона»](https://hammerhall.io/ledger/spring/4-order):
гость отправляет заказ телом запроса `POST`, сервис отвечает `201`
и адресом заказа. На отмену сервис ответит `204`, а на заказ, которого
нет, — `404`.

## Первоисточники

* [Spring Framework: Mapping Requests](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-requestmapping.html) —
  образцы адресов, переменные пути, `@RequestMapping` над классом,
  какой адрес точнее;
* [Spring Framework: @RequestParam](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/requestparam.html) —
  параметры запроса, `required` и `defaultValue`;
* [Spring Framework: @RequestHeader](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/requestheader.html) —
  заголовки запроса в параметрах метода;
* [Spring Framework: ResponseEntity](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/responseentity.html) —
  ответ целиком: статус, заголовки, тело;
* [RFC 3986, раздел 2](https://www.rfc-editor.org/rfc/rfc3986.html#section-2) —
  какие знаки можно писать в адресе и как кодируют остальные.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 3 — это её
полное состояние. От статьи 2 без изменений остаются `NakovalnyaApplication`,
`Item`, `Order`, `Guest` и `Bill`. В `Menu` добавились поиск по названию
и позиции не дороже суммы, в `Counter` — заказы за день и позиция заказа,
в `Cards` — владелец карты; оба контроллера получили новые адреса.
`pom.xml` прежний.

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
// src/main/java/example/nakovalnya/Counter.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.util.ArrayList;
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

    /** Заказы за день по порядку; guest — только этого гостя, null — всех. */
    public List<Order> orders(LocalDate day, String guest) {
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
    public Item item(int number, String name) {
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

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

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
