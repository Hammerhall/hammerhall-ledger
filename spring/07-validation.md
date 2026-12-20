# Плохой заказ — внятный отказ

> «Ручка всерьёз» · статья 7 · читать минут 20
>
> **Для кого.** Ты прочитал [статьи 0–6](https://hammerhall.io/ledger/spring/6-test):
> песочница `nakovalnya` принимает заказ телом `POST`, правит его `PUT`,
> а адреса ты проверяешь curl и тестом.
>
> **Что будет.** Как записать правила тела прямо в записи и проверить
> их до вызова метода. Как ответить `400` с перечнем того, что не так.
> Как проверить параметр запроса и обойти две ловушки: Jackson 3
> и Spring 7.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем проверять тело

Приложение для телефона работает неделю. Вечером Марта листает заказы
дня и находит два странных. Заказ 11 — Иры, и в нём ни одной позиции:
бариста не знал, что варить. Заказ 12 записан на имя из трёх пробелов:
бариста выкрикнул номер, и никто не подошёл.

Сервис принял оба, потому что верит телу на слово. Тело Иры лежит
в файле `ira.json`, он в «Примере целиком», как и другие файлы статьи.
Запусти песочницу после статьи 6 и отправь его, как Зою в статье 4:

```bash
curl -i -H "Content-Type: application/json" -d "@ira.json" http://localhost:8080/orders
```

```
HTTP/1.1 201
Location: /orders/11
…

{"number":11,"guest":"Ира","items":null}
```

Поля `items` в теле нет, и Jackson положил в запись `null`. Счёт
к такому заказу — `500`: стойка складывает позиции, а их нет. В статье 5
правка без гостя тоже прошла, и заказ Веры стал ничьим.

Можно проверять тело руками: в начале `place` и `edit` спросить, есть ли
гость и позиции, и ответить `400`. Но правила тогда живут в середине
методов. У `POST` и `PUT` они одни и те же, а писать их придётся дважды.
В статье — как записать правила рядом с полями, проверить их до вызова
метода и сказать приложению, что именно не так.

---

## Часть 1. Правила рядом с полями

### Bean Validation

**Bean Validation** (его ещё зовут Jakarta Validation) — стандарт Java
для проверки данных. Правило пишут аннотацией прямо на поле, а проверяет
готовая библиотека — **валидатор**. В Spring Boot это Hibernate
Validator.

Правило видно там, где объявлено поле, и одно на все адреса, куда
приходит эта запись. В стартер веба валидатор не входит, его приносит
свой стартер. Допиши в `pom.xml`:

```xml
<dependency>                                <!-- проверка данных: Hibernate Validator -->
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-validation</artifactId>
</dependency>
```

Сам по себе валидатор ничего не проверяет: его зовёт Spring, когда
его об этом просят. Как — ниже. Подробно о Bean Validation — в статье
[«Ручка, которая принимает»](https://hammerhall.io/ledger/articles/4a-write-endpoint)
серии «От Java к Spring Boot».

### Правила заказа

Правила тела заказа — в записи `NewOrder` из статьи 4:

```java
public record NewOrder(
        @NotBlank(message = "назовите гостя")                       // есть, и не одни пробелы
        @Size(max = 20, message = "имя гостя — не длиннее 20 знаков")   // имя пишут на стакане
        String guest,
        @NotEmpty(message = "в заказе нет ни одной позиции")        // список есть, и в нём хоть что-то
        List<Item> items) {
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Аннотации правил лежат в пакете
`jakarta.validation.constraints`.

* `@NotBlank` — строка есть, и в ней есть хоть что-то, кроме пробелов.
  Слабее `@NotEmpty`: хватит одного знака, пробел тоже сойдёт. Ещё слабее
  `@NotNull`: сойдёт и пустая строка;
* `@Size(max = 20)` — не длиннее 20 знаков. У списка `@Size` меряет число
  элементов. Если поля нет вовсе, `@Size` молчит: за «поле есть» отвечает
  `@NotBlank`;
* `@NotEmpty` у списка — список есть, и в нём хоть один элемент;
* `message` — текст для человека. Без него валидатор подставит свой,
  например `must not be blank` или «не должно быть пустым», смотря
  по языку запроса.

⚠️ В интернете ты увидишь `javax.validation.constraints.NotBlank`. Это
Boot 2. С Boot 3 пакет — `jakarta.validation`, а с `javax` проект
не соберётся: `package javax.validation.constraints does not exist`.

### `@Valid`: проверить до вызова

Правила на полях — только надписи, пока их не проверят. Проверку тела
включает `@Valid` перед параметром:

```java
@PostMapping
public ResponseEntity<Order> place(@Valid @RequestBody NewOrder form) {   // проверить тело до вызова
```

То же — у `edit`, правки из статьи 5. **`@Valid`** (из пакета
`jakarta.validation`) велит Spring отдать запись валидатору сразу после
того, как Jackson прочитал тело. Нарушено хоть одно правило — метод
не вызывается. Spring бросает **`MethodArgumentNotValidException`**
и отвечает `400`.

Перезапусти сервис и отправь тело из `blank.json`: гость из трёх
пробелов, позиций нет.

```bash
curl -i -H "Content-Type: application/json" -d "@blank.json" http://localhost:8080/orders
```

```
HTTP/1.1 400
Content-Type: application/json
…

{"timestamp":"2026-12-19T21:35:16.323Z","status":400,"error":"Bad Request","path":"/orders"}
```

Заказ не заведён, и номер не потрачен: следующий заказ Зои получит 11.
Тело ответа собрал Boot, и причины в нём нет. Причину Spring пишет
в лог:

```
WARN … Resolved [org.springframework.web.bind.MethodArgumentNotValidException: Validation failed
for argument [0] in public … OrderController.place(example.nakovalnya.NewOrder) with 2 errors:
[Field error in object 'newOrder' on field 'guest': rejected value [   ]; … default message [назовите гостя]]
[Field error in object 'newOrder' on field 'items': rejected value [[]]; … default message
[в заказе нет ни одной позиции]] ]
```

В логе это одна длинная строка, здесь она разбита и сокращена. Ошибок
две: валидатор проверяет все правила, а не останавливается на первом.
И правка из статьи 5 теперь не пройдёт: `PUT /orders/3` с `items.json`,
где нет гостя, получит `400`, и заказ Веры останется её.

⚠️ Частая ошибка — забыть `@Valid`. Ничего не упадёт и ничего не
предупредит: аннотации на полях есть, а проверки нет. `blank.json`
снова получит `201`.

---

## Часть 2. Отказ, который можно прочитать

### Что не так — по полям

Приложение показывает форму заказа: имя, позиции, кнопку «Заказать».
На `400` от Boot оно может сказать гостю только «что-то не так». Ему
нужен ответ, где по каждому полю сказано, что с ним, — тогда приложение
подсветит поле и напишет текст под ним.

### `@ExceptionHandler`

Сейчас `MethodArgumentNotValidException` ловит сам Spring и отвечает
по-своему. Ответ можно собрать и самому. Метод с аннотацией
**`@ExceptionHandler`** — **обработчик исключения**. Spring зовёт его
вместо ответа, когда запрос к этому контроллеру кончился исключением
указанного класса. Неважно, бросил его сам метод или Spring, пока
готовил вызов. Что вернёт обработчик, то и уйдёт в ответ, как у обычного
метода. Допиши в `OrderController`:

```java
@ExceptionHandler(MethodArgumentNotValidException.class)          // тело не прошло проверку
@ResponseStatus(HttpStatus.BAD_REQUEST)                           // ответ — 400
public Map<String, List<String>> badOrder(MethodArgumentNotValidException e) {
    Map<String, List<String>> reasons = new TreeMap<>();          // поле → что с ним не так
    for (FieldError error : e.getFieldErrors()) {                 // все нарушения полей
        List<String> forField = reasons.computeIfAbsent(error.getField(), field -> new ArrayList<>());
        forField.add(error.getDefaultMessage());                  // текст из message правила
    }
    return reasons;
}
```

* исключение несёт итог проверки целиком: `getFieldErrors()` — все
  нарушения полей. У каждого **`FieldError`** есть имя поля
  (`getField()`) и текст из `message` правила (`getDefaultMessage()`);
* `computeIfAbsent` достаёт список сообщений поля, а если списка ещё
  нет, заводит новый. Второй аргумент — лямбда из статьи 5: «по имени
  поля — новый пустой список»;
* значение — список, потому что у одного поля бывает два нарушения
  сразу: имя из 25 пробелов и пустое, и слишком длинное;
* `TreeMap` держит поля по алфавиту, и порядок в ответе не скачет
  от запроса к запросу.

Перезапусти сервис и снова отправь `blank.json`:

```
HTTP/1.1 400
Content-Type: application/json
Content-Length: 107
…

{"guest":["назовите гостя"],"items":["в заказе нет ни одной позиции"]}
```

А тело Иры получит `{"items":["в заказе нет ни одной позиции"]}`.
Теперь приложение знает, какое поле подсветить и что написать. Строки
`WARN` в логе больше нет: исключение забрал обработчик, и отказ стал
обычным ответом.

Такой вид ответа — договор кофейни с приложением, как поля счёта
в статье 2. У другого сервиса договор будет свой.

Обработчик в контроллере работает только для методов этого контроллера.
Как отвечать на ошибки всего сервиса из одного места —
в [статье 8 «Ошибки одним языком»](https://hammerhall.io/ledger/spring/8-errors).

---

## Часть 3. Запись в записи

### Вложенная запись

Допустим, приложение присылает гостя не строкой, а объектом — имя
и номер карты, если она есть:

```json
{"guest":{"name":"Вера","card":103},"items":[{"name":"латте","price":250,"qty":1}]}
```

Тогда у гостя своя запись со своими правилами:

```java
// фрагмент: гость объектом — имя и номер карты
public record GuestCard(@NotBlank(message = "назовите гостя") String name,
                        @Positive(message = "номер карты — больше нуля") Integer card) {
}

public record NewOrder(@NotNull(message = "назовите гостя") @Valid GuestCard guest,   // проверить и гостя
                       @NotEmpty(message = "в заказе нет ни одной позиции") List<Item> items) {
}
```

`@Positive` — число больше нуля. Главное здесь — `@Valid` перед
вложенной записью. Без неё валидатор проверит только, что гость есть
(`@NotNull`), а в правила `GuestCard` не заглянет. Тогда заказ
с гостем `{"name":"   ","card":103}` получит `201`. С `@Valid` поле
в ответе получит имя `guest.name`: сначала поле заказа, за ним — поле
гостя:

```
{"guest.name":["назовите гостя"]}
```

Для элементов списка так же: `@Valid` ставят перед типом элемента.
Если бы к заказу приходил список добавок — сироп, лишний шот, — его
объявили бы `List<@Valid Extra>`, и валидатор проверил бы каждую
добавку по её правилам. В песочнице гость остаётся строкой, как
в статьях 4–6: этот вид тела — только для примера.

### Почему `Integer`, а не `int`

Карты бывает нет — тогда поля `card` в теле нет вовсе. Объяви его `int`,
и гость без карты не сможет заказать ничего:

```
HTTP/1.1 400
…

{"timestamp":"2026-12-19T21:35:52.094Z","status":400,"error":"Bad Request","path":"/orders"}
```

```
WARN … Resolved [org.springframework.http.converter.HttpMessageNotReadableException: JSON parse error:
Cannot map `null` into type `int`
(set `DeserializationFeature.FAIL_ON_NULL_FOR_PRIMITIVES` to 'false' to allow)]
```

«Нельзя положить `null` в `int`». Jackson 3 не кладёт «нет значения»
в число-примитив и отказывает телу целиком. До проверки дело не дошло,
и перечня полей в ответе нет — как у оборванного JSON из статьи 4.
В `Integer` «нет значения» есть — это `null`, как у параметра `max`
в статье 3.

В песочнице так уже сейчас. В `Item` количество — `int`, и позиция без
`qty` (файл `noqty.json`) получит такой же `400` с той же строкой в логе.

---

## Часть 4. Правила для параметров

### Ноль порций

Позицию для заказа приложение собирает запросом из статьи 3:
`/menu/латте?qty=2`. Ноль порций сервис тоже отдаёт послушно:

```bash
curl -i "http://localhost:8080/menu/латте?qty=0"
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 41
…

{"name":"латте","price":250,"qty":0}
```

Приложение положит такую позицию в заказ. Правило для параметра ставят
прямо перед ним, в `MenuController`:

```java
@GetMapping("/menu/{name}")
public Item item(@PathVariable("name") String name,
                 @RequestParam(name = "qty", defaultValue = "1") @Positive int qty) {   // больше нуля
```

`@Valid` здесь не нужен. Spring 7 сам проверяет ограничения на
параметрах метода — это **встроенная проверка параметров** (method
validation). Нарушено правило — метод не вызывается, Spring бросает
**`HandlerMethodValidationException`** и отвечает `400`. Сервис шлёт
тело одной строкой, длинные тела здесь разбиты:

```
HTTP/1.1 400
Content-Type: application/json
…

{"timestamp":"2026-12-19T21:36:07.841Z","status":400,"error":"Bad Request",
"path":"/menu/%d0%bb%d0%b0%d1%82%d1%82%d0%b5"}
```

В лог Spring об этом не пишет: ни `WARN`, ни причины.

Ноль и минус прямо в теле заказа стойка пока примет: у `Item` правил
нет, это общая запись меню и заказов. Правило для позиции в теле —
позже в серии, а пока ноль ловят раньше, когда приложение собирает
позицию.

### `@Validated` над контроллером

⚠️ В интернете ты увидишь `@Validated` над классом контроллера: без неё
ограничения на параметрах не работали. Так было до Spring 6.1, в Boot 2
и первых версиях Boot 3. В Spring 7 проверка встроена, а `@Validated`
над классом её выключает: Spring отдаёт параметры прежнему механизму.
В Boot `?qty=0` с ней получит `500`, а в логе будет
`ConstraintViolationException: item.qty: must be greater than 0`
(на русской системе — «должно быть больше 0»).
В задачах кузни приложение поднимает проверка, без Spring Boot. Там
с `@Validated` правило пропадёт молча, и `?qty=0` вернёт `200`.

🔑 Правила живут рядом с данными: на полях записи тела и на параметрах
метода. Spring проверяет их до вызова метода. Решать тебе — как сказать
клиенту, что не так.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем правила на полях записи лучше проверки `if` в начале `place`
   и `edit`?
2. Чем `@NotBlank` отличается от `@NotEmpty` и `@NotNull`? Что
   скажет `@Size`, если поля нет?
3. Что делает `@Valid`? Что будет, если её забыть?
4. Почему без обработчика приложение получает `400` без причины? Где
   эту причину найти?
5. Как обработчик собирает перечень полей? Откуда берётся текст
   сообщения и почему значение — список?
6. Зачем `@Valid` перед вложенной записью? Как в ответе назовётся поле
   внутри неё?
7. Почему необязательное число в своей записи тела — `Integer`, а не
   `int`? Что ответит сервис на позицию без `qty` и кто откажет —
   Jackson или валидатор?
8. Как проверить параметр запроса? Что сделает `@Validated` над
   контроллером в Boot, а что — в задачах кузни?

---

## Реши в кузнице

Задачи на то же самое — правила полей тела и параметров, `400`
с перечнем ошибок — в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0018`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0018) · по подписке;
* [`SupCode0011`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0011) · по подписке;
* [`AirCode0012`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0012) · по подписке;
* [`SupCode0015`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0015) · по подписке.

## Что дальше

[Статья 8 «Ошибки одним языком»](https://hammerhall.io/ledger/spring/8-errors):
позиция не из меню, неизвестная карта и заказ, которого нет, — свои
исключения, общий обработчик для всего сервиса и ответ в формате
ProblemDetail. И какой статус что значит.

## Первоисточники

* [Spring Boot: Validation](https://docs.spring.io/spring-boot/reference/io/validation.html) —
  стартер проверки и что Boot настраивает сам;
* [Spring Framework: Validation](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-validation.html) —
  `@Valid` на теле и встроенная проверка параметров метода;
* [Spring Framework: Exceptions](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-exceptionhandler.html) —
  `@ExceptionHandler` в контроллере;
* [Jakarta Validation 3.1](https://jakarta.ee/specifications/bean-validation/3.1/) —
  стандарт: все готовые правила и как они проверяют `null`;
* [Jackson Release 3.0](https://github.com/FasterXML/jackson/wiki/Jackson-Release-3.0) —
  чем Jackson 3 отличается от Jackson 2, в том числе умолчаниями.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 7 — это её полное
состояние. В `pom.xml` добавь стартер проверки, рядом со стартером веба:

```xml
<!-- pom.xml: в <dependencies> -->
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-validation</artifactId>
</dependency>
```

От статьи 6 без изменений остаются `NakovalnyaApplication`, `Item`,
`Menu`, `MenuRoutes`, `Order`, `NoSuchOrder`, `Counter`, `Guest`, `Cards`,
`Bill` и тест `OrderControllerTest`. Изменились `NewOrder` (правила
полей), `OrderController` (`@Valid` и обработчик `badOrder`)
и `MenuController` (`@Positive` у `qty`). Файлы `ira.json`, `blank.json`
и `noqty.json` положи в папку проекта, рядом с `pom.xml` и прежними
`zoya.json`, `vera.json`, `items.json`.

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
                .hasBodyTextEqualTo("");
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
