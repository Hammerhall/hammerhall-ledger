# Проверь свой сервис тестом

> «Сервис отвечает» · статья 6 · читать минут 20
>
> **Для кого.** Ты прочитал [статьи 0–5](https://hammerhall.io/ledger/spring/5-methods):
> песочница `nakovalnya` показывает, принимает, правит и отменяет
> заказы, а ответы ты проверяешь curl.
>
> **Что будет.** Как проверить адрес сервиса тестом, без сервера
> и без curl; что такое заглушка службы и зачем она тесту; как проверить
> статус, JSON и заголовок и прочитать красный тест.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем тест

Вечером Марта спрашивает: «Ты сегодня правил заказы. „Мои заказы“
у Анны всё ещё работают?» Честный ответ — запустить сервис и пройти curl все адреса. Их
у сервиса уже больше десяти, и каждая правка может задеть любой: правил
`PUT`, а сломался `GET`. Руками это полчаса, и что-нибудь обязательно
забудешь.

**Тест** — код, который сам шлёт запросы и сам сверяет ответы.
Прогон занимает секунды и каждый раз проверяет одно и то же. Решения
задач кузни тоже проверяют тесты, похожие на те, что ты здесь напишешь.
В статье — тест веб-слоя: как отправить запрос без сервера, чем заменить
службы и как проверить статус, тело и заголовок ответа.

---

## Часть 1. Тест без сервера

### Что нужно в проекте

Тесты на Java пишут с **JUnit** — библиотекой, которая находит
в проекте методы с аннотацией `@Test` и запускает их по одному. Проверки
внутри теста пишут на **AssertJ**: `assertThat(что).каким должно быть()`.
Не совпало — проверка бросает ошибку, и тест краснеет. Подробно об обеих —
в статье [«Первый модульный тест»](https://hammerhall.io/ledger/testing/2-first-test)
серии «От красного к зелёному».

Обе библиотеки приносит тестовый стартер веба. В `pom.xml` песочницы
он уже стоит рядом со стартером веба; если у тебя его нет, добавь:

```xml
<dependency>                                <!-- тесты веба: JUnit, AssertJ, Mockito, MockMvc -->
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-webmvc-test</artifactId>
    <scope>test</scope>
</dependency>
```

`<scope>test</scope>` значит: библиотеки нужны только тестам, в сам
сервис они не попадут. Тесты лежат отдельно от кода сервиса —
в `src/test/java`, в том же пакете `example.nakovalnya`. Там уже есть
`NakovalnyaApplicationTests`, его создал Initializr.

### Срез: только веб

Начнём с заказа по номеру. Новый класс в `src/test/java/example/nakovalnya`:

```java
@WebMvcTest(OrderController.class)                       // поднять только веб и этот контроллер
class OrderControllerTest {

    @Autowired
    private MockMvcTester mvc;                           // шлёт запросы без сервера

    @Test
    void orderByNumber() {
        assertThat(mvc.get().uri("/orders/4")).hasStatusOk();   // GET /orders/4 — ждём 200
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. `assertThat` и `when` (о нём ниже) там
подключает `import static`: так статический метод зовут без имени
класса. IDE предложит несколько `assertThat`, нужен AssertJ:
`org.assertj.core.api.Assertions`.

**`@WebMvcTest`** — аннотация Spring Boot для теста веб-слоя. Она
поднимает Spring MVC, Jackson и контроллер из скобок, а служб
не поднимает: ни `Counter`, ни `Cards`, ни `Menu`. Такой тест называют
**срезом**: из приложения вырезан один слой. Tomcat не запускается,
порт не занимается.

**MockMvc** — инструмент Spring для тестов веба. Он передаёт запрос
прямо в Spring MVC, мимо Tomcat и сети. Дальше всё как в живом сервисе:
Spring ищет метод по адресу, переводит номер в `int`, Jackson пишет
JSON. **`MockMvcTester`** — тот же MockMvc с проверками AssertJ.
`@WebMvcTest` создаёт его бином, а тест просит его полем
с **`@Autowired`**: «положи сюда бин этого типа». Бины в тест обычно
просят полями с `@Autowired`: так короче.

⚠️ В интернете ты увидишь `@WebMvcTest` из пакета
`org.springframework.boot.test.autoconfigure.web.servlet`. Это Boot 2–3.
В Boot 4 у него свой стартер `spring-boot-starter-webmvc-test` и пакет
`org.springframework.boot.webmvc.test.autoconfigure`.

### Без службы контроллер не создать

Запусти тест треугольником у класса в IDE или командой `./mvnw test`,
о запуске подробно — в части 4. Тест упадёт раньше первого запроса:

```
APPLICATION FAILED TO START
…
Parameter 0 of constructor in example.nakovalnya.OrderController required a bean of type
'example.nakovalnya.Counter' that could not be found.
```

Строка «Parameter 0…» в логе одна, здесь она разбита.

Та же ошибка, что в статье 1 без `@Service`. Контроллеру нужна стойка,
а в срезе служб нет. Нет нарочно: тест проверяет адреса, а не стойку.
Вместо службы в срез кладут заглушку.

---

## Часть 2. Заглушка вместо службы

### Mockito

**Заглушка** — объект, который в тесте стоит вместо настоящего
и отвечает то, что ты ему велел. Написать её руками — значит повторить
все методы `Counter`. **Mockito** делает заглушку из любого класса
одной строкой. Ставить его не нужно: он входит в тестовый стартер.
Подробно о заглушках — в статье
[«Когда вокруг твоего кода другой код»](https://hammerhall.io/ledger/testing/6-stubs)
серии «От красного к зелёному».

В срез заглушку кладёт **`@MockitoBean`** над полем теста: «положи
в Spring заглушку этого типа и дай её мне». Контроллер получит её через
конструктор, как настоящую стойку. Допиши в класс два поля:

```java
    @MockitoBean
    private Counter counter;                             // заглушка вместо стойки

    @MockitoBean
    private Cards cards;                                 // и вместо карт гостей
```

Карты тесту заказа не нужны, но без них `OrderController` не создать:
его конструктор просит обе службы.

⚠️ В интернете ты увидишь `@MockBean`. Это Boot 2–3, в Boot 4.0 его
удалили. В Boot 4 — `@MockitoBean` из пакета
`org.springframework.test.context.bean.override.mockito`.

### Что отвечает заглушка

Заглушка отвечает только на те вопросы, которые ты ей задал в `when`.
Первый тест целиком:

```java
    @Test
    void orderByNumber() {
        when(counter.order(4))                           // когда спросят заказ 4,
                .thenReturn(new Order(4, "Глеб", List.of(new Item("латте", 250, 2))));   // отдай вот этот

        assertThat(mvc.get().uri("/orders/4"))           // GET /orders/4
                .hasStatusOk()                           // статус 200
                .hasContentType(MediaType.APPLICATION_JSON)                              // тело — JSON
                .bodyJson().extractingPath("$.guest").isEqualTo("Глеб");                 // поле guest
    }
```

`when(counter.order(4)).thenReturn(заказ)` читается так: «когда
у заглушки спросят `order(4)`, верни этот заказ». Вызов внутри `when`
понарошку: Mockito запоминает вопрос и ответит на него, когда спросит
контроллер. На вопрос, которого в `when` не было, заглушка отвечает
пустым: `null`, нулём или пустым списком. В документации Boot встретишь
`given(…).willReturn(…)` — это то же самое, другая запись.

Заглушка не знает десяти заказов дня. Глеб в ответе — потому что его
дал тест, а не стойка. Зато тест не зависит от данных стойки и падает,
только если сломан сам адрес.

💡 Можно поднять в срез и настоящие службы: `@Import({Counter.class,
Cards.class})` над классом теста вместо полей с `@MockitoBean`. Тогда тест
проверяет веб вместе со стойкой и её заказами. Заглушка удобнее, когда нужен ответ, которого у стойки нет:
скажем, заказ, которого не бывает, или сбой.

### Заказа нет: `thenThrow`

Заглушка умеет и бросить исключение — как стойка, которая не нашла
заказ:

```java
    @Test
    void unknownOrderIs404() {
        when(counter.order(42)).thenThrow(new NoSuchOrder(42));     // заказа 42 нет

        assertThat(mvc.get().uri("/orders/42"))
                .hasStatus(HttpStatus.NOT_FOUND)         // 404 — по правилу из статьи 4
                .hasBodyTextEqualTo("");                 // тело пустое
    }
```

`hasStatus(HttpStatus.NOT_FOUND)` — проверка статуса по имени, как
в `@ResponseStatus`. Для `200` есть короткая `hasStatusOk()`.

⚠️ curl на такой запрос показывал тело ошибки от Boot (статья 4), а тест
видит пустое тело. Это не поломка. Тело ошибки Boot собирает отдельным
заходом на служебный адрес `/error`, а MockMvc туда не ходит. Ошибки с телом
от Boot в срезе проверяют статусом.

---

## Часть 3. Что проверить в ответе

### JSON целиком

Правка заказа из статьи 5 — запрос с телом. Тело и ответ удобно писать
**текстовым блоком**: строкой между `"""` и `"""`. Она занимает
несколько строк, а кавычки внутри не нужно прятать за `\`.

Латте и эклер понадобятся не раз, их объявляют константами в начале
класса, над полями:

```java
    private static final Item LATTE = new Item("латте", 250, 1);
    private static final Item ECLAIR = new Item("эклер", 190, 1);
```

```java
    @Test
    void editReplacesWholeOrder() {
        when(counter.replace(3, "Вера", List.of(LATTE, ECLAIR)))
                .thenReturn(new Order(3, "Вера", List.of(LATTE, ECLAIR)));

        assertThat(mvc.put().uri("/orders/3")                          // PUT /orders/3
                .contentType(MediaType.APPLICATION_JSON)               // заголовок Content-Type
                .content("""
                        {"guest": "Вера",
                         "items": [{"name": "латте", "price": 250, "qty": 1},
                                   {"name": "эклер", "price": 190, "qty": 1}]}
                        """))                                          // тело запроса
                .hasStatusOk()
                .bodyJson().isStrictlyEqualTo("""
                        {"number": 3, "guest": "Вера",
                         "items": [{"name": "латте", "price": 250, "qty": 1},
                                   {"name": "эклер", "price": 190, "qty": 1}]}
                        """);                                          // ответ — JSON целиком
    }
```

`mvc.put()` — запрос `PUT`, для других методов есть `get()`, `post()`
и `delete()`. `.contentType(…)` и `.content(…)` — то же, что
`-H "Content-Type: application/json"` и `-d` у curl.
`MediaType.APPLICATION_JSON` — константа Spring для `application/json`.

Две проверки JSON:

* `extractingPath("$.guest")` — одно поле. `$` — весь JSON, `.guest` —
  его поле `guest`;
* `isStrictlyEqualTo("""…""")` — JSON целиком. Порядок полей и пробелы
  не важны. Важен порядок в массиве, и лишнего или пропущенного поля
  быть не должно. Мягкая
  проверка `isLenientlyEqualTo` пропустит ответ, где полей больше.

Заглушка здесь проверяет ещё и контроллер. Она ответит, только если
контроллер спросит ровно так: номер 3, Вера, латте и эклер. Перепутает
контроллер номер — заглушка вернёт `null`, тело ответа будет пустым,
и тест упадёт.

⚠️ В задачах кузни сверка JSON целиком не работает: библиотеки для неё
там нет. Обе проверки, строгая и мягкая, бросят
`No JSON assertion library found` даже на верном ответе. В задачах
проверяй поля по одному, через `extractingPath`.

### Заголовок

«Мои заказы» из статьи 3 — заголовок в запросе и заголовок в ответе:

```java
    @Test
    void mineSendsTotalInHeader() {
        LocalDate day = LocalDate.of(2026, 12, 19);
        when(cards.owner(101)).thenReturn("Анна");                     // карта 101 — Анны
        when(counter.day()).thenReturn(day);
        when(counter.orders(day, "Анна")).thenReturn(List.of(          // два заказа Анны
                new Order(1, "Анна", List.of(LATTE, new Item("круассан", 180, 1))),
                new Order(5, "Анна", List.of(new Item("американо", 170, 1)))));

        assertThat(mvc.get().uri("/orders/mine").header("X-Card", "101"))   // заголовок запроса
                .hasStatusOk()
                .hasHeader("X-Total", "600")                           // заголовок ответа
                .bodyJson().extractingPath("$[*].number").isEqualTo(List.of(1, 5));
    }
```

`.header(имя, значение)` добавляет заголовок к запросу, как `-H`
у curl. `hasHeader(имя, значение)` проверяет заголовок ответа. 600 —
сумма, которую контроллер посчитал сам из того, что дала заглушка:
430 и 170. `$[*].number` — номера всех заказов в массиве.

🔑 Тест веб-слоя проверяет то же, что ты смотрел в curl: статус, тело,
заголовки. Только делает это сам, за секунды, после каждой правки.

---

## Часть 4. Запуск и красный тест

### Запуск

В IDE нажми зелёный треугольник у класса теста или у одного метода.
Из папки проекта — `./mvnw test`, в PowerShell — `.\mvnw.cmd test`. Maven
соберёт проект, запустит все тесты и напишет итог:

```
[INFO] Tests run: 4, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 0.689 s -- in …OrderControllerTest
…
[INFO] Tests run: 5, Failures: 0, Errors: 0, Skipped: 0
…
[INFO] BUILD SUCCESS
```

Первая строка — итог класса, вторая — всех тестов проекта: четыре
наших и `NakovalnyaApplicationTests`. Счётчики:

* `Tests run` — сколько тестов запущено;
* `Failures` — сколько упало на проверке;
* `Errors` — сколько упало с исключением.

Секунды у тебя будут свои. Отчёт по каждому классу Maven кладёт
в `target/surefire-reports`.

⚠️ Выше итога в консоли будут строки `Mockito is currently
self-attaching…` и `WARNING: A Java agent has been loaded dynamically`.
Это предупреждения JDK и Mockito, тесты они не валят.

### Красный тест

Допустим, над методом `edit` ты по привычке написал
`@PostMapping("/{number}")`, а не `@PutMapping`. Сервис собирается
и запускается, а правка заказа не работает. Тест это заметит:

```
[ERROR] Failures:
[ERROR]   OrderControllerTest.editReplacesWholeOrder:65 [HTTP status code]
expected: 200
 but was: 405
```

Упал тест `editReplacesWholeOrder`, строка 65 его файла. Проверка —
статус ответа (`HTTP status code`): ждали `200`, пришёл `405`. Выше
в консоли MockMvc печатает запрос и ответ целиком. Там видно, что Spring
не принял `PUT`:

```
MockHttpServletResponse:
           Status = 405
    Error message = Method 'PUT' is not supported.
```

Верни `@PutMapping` — тест снова зелёный. Какие случаи проверять, чтобы
тест ловил больше поломок, — отдельный вопрос, о нём в продолжении серии.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем тест лучше проверки curl после каждой правки?
2. Что поднимает `@WebMvcTest(OrderController.class)`, а что нет? Почему
   тест без заглушек падает с `APPLICATION FAILED TO START`?
3. Как MockMvc отправляет запрос без Tomcat? Что Spring делает с таким
   запросом так же, как в живом сервисе?
4. Что делают `@MockitoBean`, `when(…).thenReturn(…)`
   и `when(…).thenThrow(…)`? Что заглушка ответит на вопрос, которого
   не было в `when`?
5. Почему curl на заказ 42 видит тело ошибки, а тест — пустое тело?
6. Чем `extractingPath` отличается от `isStrictlyEqualTo`? Чем
   `isStrictlyEqualTo` строже `isLenientlyEqualTo`?
7. Как отправить в тесте заголовок и тело запроса и как проверить
   заголовок ответа?
8. Тест упал с `expected: 200 but was: 405`. Где искать причину?

---

## Реши в кузнице

Задачи, где тест на `MockMvcTester` пишешь ты сам, — в кузнице Spring
Web Forge на платформе Hammerhall:

* [`StoCode0022`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0022) · по подписке;
* [`SupCode0014`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0014) · по подписке.

## Что дальше

[Статья 7 «Плохой заказ — внятный отказ»](https://hammerhall.io/ledger/spring/7-validation):
заказ без позиций, гость из одних пробелов и ноль порций — как ответить
на них внятным отказом.

## Первоисточники

* [Spring Boot: Testing Spring Boot Applications](https://docs.spring.io/spring-boot/reference/testing/spring-boot-applications.html) —
  срезы, `@WebMvcTest` и что в него попадает;
* [Spring Framework: MockMvc — AssertJ Integration](https://docs.spring.io/spring-framework/reference/testing/mockmvc/assertj.html) —
  `MockMvcTester`: запросы и проверки ответа;
* [Spring Framework: @MockitoBean and @MockitoSpyBean](https://docs.spring.io/spring-framework/reference/testing/annotations/integration-spring/annotation-mockitobean.html) —
  заглушки в контексте Spring;
* [Mockito: javadoc](https://javadoc.io/doc/org.mockito/mockito-core/latest/org/mockito/Mockito.html) —
  заглушки: `when`, `thenReturn`, `thenThrow`.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 6 — это её
полное состояние. Код сервиса и файлы JSON — те же, что после статьи 5. Новый файл
один — тест `OrderControllerTest` в `src/test/java/example/nakovalnya`.
`pom.xml` прежний: тестовый стартер веба в нём уже есть. Тест
`NakovalnyaApplicationTests` от Initializr не трогай. Запуск —
`./mvnw test`, сервис для этого запускать не нужно.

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
