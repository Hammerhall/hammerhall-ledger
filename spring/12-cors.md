# Меню на чужом сайте

> «Ручка всерьёз» · статья 12 · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–11](https://hammerhall.io/ledger/spring/11-types):
> песочница `nakovalnya` отдаёт меню и принимает заказ, а настройки
> веб-слоя живут в классе с `WebMvcConfigurer`.
>
> **Что будет.** Почему curl получает меню, а страница чужого сайта —
> нет. Как открыть этому сайту меню и заказ, и больше ничего. О чём
> браузер спрашивает сервис до запроса.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем пускать чужой сайт

Через дорогу от кофейни стоит бизнес-центр «Башня». На его сайте есть
страница «Где пообедать», и соседи хотят показать на ней меню
«Наковальни»: живое, с ценами, и с кнопкой «Заказать». Марта, хозяйка
кофейни, согласна.

Программист «Башни» проверил адрес `GET /menu` через curl: всё пришло.
Потом вставил запрос в страницу, а меню на ней пустое. Сервис работает,
адрес верный, а страница ничего не получила. В статье — кто её
не пустил, почему он прав и как открыть соседям ровно то, что им нужно.

---

## Часть 1. Кто не пустил

### Страница «Башни»

Кусочек одного сервиса на странице другого сайта называют **виджетом**.
Сыграем за соседей: их страница — файл `widget/index.html`, папка лежит
рядом с `src`. Возьми её из «Примера целиком». Это немного HTML
и JavaScript — языка, на котором пишут код для браузера. Знать его
не нужно, хватит одной строки:

```html
        const answer = await fetch(cafe + "/menu");      // запросить меню у кофейни
```

**`fetch`** — запрос из кода страницы, как curl — из окна консоли.

Раздать страницу поможет **`jwebserver`**: маленький веб-сервер, который
отдаёт файлы из текущей папки. Ставить его не надо, он входит в JDK.
Запусти песочницу, а во втором окне консоли набери из папки проекта:

```bash
cd widget
jwebserver -p 9000
```

Оба окна пусть работают, а для curl открой третье, тоже в папке
проекта. Дочитаешь статью — останови `jwebserver`, Ctrl+C в его окне.

Открой в браузере `http://localhost:9000`. Заголовок и кнопка на месте,
а меню пустое. Причину браузер пишет в своей консоли: нажми F12
(на Mac — Cmd+Option+I) и выбери вкладку Console.

```
Access to fetch at 'http://localhost:8080/menu' from origin 'http://localhost:9000'
has been blocked by CORS policy: No 'Access-Control-Allow-Origin' header is present
on the requested resource.
```

Так пишет Chrome, одной строкой. У других браузеров слова свои, а смысл
тот же: «доступ закрыт, нет заголовка `Access-Control-Allow-Origin`».

### Свой и чужой

**Origin** страницы — откуда она. Это начало её адреса, три части:
`http` или `https`, имя сайта и порт. Путь не в счёт. У страницы «Башни»
это `http://localhost:9000`, у сервиса — `http://localhost:8080`. Порт
другой, и для браузера это уже чужой сайт. Чужим он сочтёт и другое имя,
и `https` вместо `http`.

⚠️ Сам `jwebserver` при запуске печатает адрес `http://127.0.0.1:9000/`.
Он ведёт на тот же компьютер, но origin у такой страницы другой,
и разрешение из части 2 ей не поможет. Открывай `http://localhost:9000`.

### Почему браузер такой строгий

У гостя в браузере открыто много сайтов, и в почту или банк он уже
вошёл. Узнают они его по cookie (статья 10б): браузер сам прикладывает
её к запросам на этот сайт. Если бы страница могла читать любые ответы,
случайный сайт запросил бы твою почту и прочёл её.

Поэтому код страницы читает ответы только своего origin. Чужой ответ он
увидит, если разрешил тот, кто отвечает. Правила этого разрешения —
**CORS** (cross-origin resource sharing).

Разрешает сервис, а следит браузер. На запрос страницы сервис ответил
`200` и отдал меню целиком. Браузер ответ получил, разрешения в нём
не нашёл и коду страницы не показал. А curl ни за чем не следит, поэтому
у программиста всё работало.

🔴 CORS не закрывает сервис. Он бережёт гостя в его браузере, а curl
и любая программа обойдутся без разрешения. Кому можно видеть заказы,
решает вход с паролем, а не CORS.

---

## Часть 2. Открыть меню

### Разрешение

Правила для чужих сайтов — настройка веб-слоя. Место для неё —
`WebMvcConfigurer`, как у преобразователей в статье 11, только метод
другой:

```java
@Configuration
public class NeighbourSites implements WebMvcConfigurer {          // какие сайты и куда пускать

    private static final String TOWER = "http://localhost:9000";   // сайт «Башни»

    @Override
    public void addCorsMappings(CorsRegistry registry) {
        registry.addMapping("/menu/**")                            // куда: /menu и всё под ним
                .allowedOrigins(TOWER)                             // кому
                .allowedMethods("GET");                            // что: только читать
    }
}
```

Строк `import` в коротких примерах нет, полный файл — в «Примере
целиком» в конце статьи. Там правил два, второе понадобится в части 3,
а пока напиши одно. Для настоящего сайта вместо `http://localhost:9000`
стоял бы его адрес, `https://bashnya.example`. Пишут его без пути
и без `/` в конце.

Перезапусти сервис и обнови страницу: двенадцать строк меню на месте.

### Что изменилось в ответе

Браузер добавляет к запросу заголовок `Origin`. Код страницы подделать
его не может, а curl может:

```bash
curl -i -H "Origin: http://localhost:9000" http://localhost:8080/menu
```

```
HTTP/1.1 200
…
Access-Control-Allow-Origin: http://localhost:9000
Content-Type: application/json
…
```

`Access-Control-Allow-Origin` — это и есть разрешение: «странице с этого
сайта ответ можно показать». Тело ответа то же, что и раньше.

А вот сайт, которого Марта не знает:

```bash
curl -i -H "Origin: https://chuzhoj.example" http://localhost:8080/menu
```

```
HTTP/1.1 403
…

Invalid CORS request
```

Spring отказал сам, до метода контроллера. Запрос без `Origin` работает
как раньше: приложению гостей и curl разрешение не нужно.

⚠️ Строка `registry.addMapping("/**")` без сайтов — это не «пока никому».
Spring поймёт её как «всем» и ответит
`Access-Control-Allow-Origin: *`. Сайты называй сразу.

В чужом коде ты встретишь и аннотацию **`@CrossOrigin`** — над методом
или над контроллером. Она даёт то же разрешение, но одному месту. Общая
настройка удобнее, когда таких мест несколько: всё, что открыто чужим,
видно в одном файле.

---

## Часть 3. Заказ со страницы

### Кнопка «Заказать»

Меню видно. Кнопка для простоты заказывает одно и то же: латте для Зои.
Нажми её — и в консоли снова отказ:

```
Access to fetch at 'http://localhost:8080/orders' from origin 'http://localhost:9000'
has been blocked by CORS policy: Response to preflight request doesn't pass access
control check: No 'Access-Control-Allow-Origin' header is present on the requested resource.
```

Слова почти те же, но появился preflight request. И нового заказа
у стойки нет: до сервиса он не дошёл.

### Предварительный запрос

Меню браузер сначала получил, а потом решил, показать ли его странице.
С заказом так нельзя: он заведётся, даже если ответ потом спрятать.
Поэтому сперва браузер спрашивает сервис сам. Это **предварительный
запрос** (preflight), метод у него — `OPTIONS` (статья 10а).
А в заголовках — вопрос:

```
Origin: http://localhost:9000
Access-Control-Request-Method: POST
Access-Control-Request-Headers: content-type
```

«Я страница с такого-то сайта. Хочу прислать `POST` с заголовком
`Content-Type`. Можно?» Сам `POST` уйдёт, только если сервис разрешит.

Без вопроса браузер шлёт лишь то, что страницы умели всегда: `GET`
и отправку обычной формы. JSON в теле, `PUT`, `DELETE` или свой
заголовок — уже повод спросить.

Меню «Башне» открыто, а о заказах мы сервису ничего не сказали. Допишем
второе правило:

```java
        registry.addMapping("/orders")
                .allowedOrigins(TOWER)
                .allowedMethods("POST")                            // только заказать
                .allowedHeaders("Content-Type")                    // с каким заголовком запроса
                .exposedHeaders("Location");                       // какой заголовок ответа показать
```

Перезапусти сервис и спроси вместо браузера. Три заголовка лежат в файле
`preflight.txt`, curl читает их флагом `-H`:

```bash
curl -i -X OPTIONS -H "@preflight.txt" http://localhost:8080/orders
```

```
HTTP/1.1 200
…
Access-Control-Allow-Origin: http://localhost:9000
Access-Control-Allow-Methods: POST
Access-Control-Allow-Headers: content-type
Access-Control-Expose-Headers: Location
Access-Control-Max-Age: 1800
…
```

Кому, что и с какими заголовками — всё из нашего правила.
`Access-Control-Max-Age` — сколько секунд браузер помнит разрешение
и не спрашивает снова. Полчаса — умолчание Spring, своё ставят методом
`maxAge`. Отвечает на такой запрос сам Spring: метод `place` не вызван,
и номер заказа не потрачен.

Теперь нажми кнопку. На странице появится:

```
Заказ 11 принят. Адрес: /orders/11
```

### Заголовок, которого страница не видит

Адрес нового заказа приходит в `Location` (статья 4). Без
`exposedHeaders` страница написала бы другое:

```
Заказ 11 принят. Адрес: null
```

Заказ заведён, `Location` в ответе есть — curl его увидит. А код
страницы получает `null`. Чужой странице браузер показывает только
несколько общих заголовков, вроде `Content-Type`. Остальные сервис
называет сам, в `Access-Control-Expose-Headers`. Его и добавляет
`exposedHeaders`.

### Больше ничего

По тому же адресу `GET /orders` отдаёт заказы дня с именами гостей.
«Башне» они ни к чему, поэтому в правиле назван только `POST`. Проверь:

```bash
curl -i -H "Origin: http://localhost:9000" "http://localhost:8080/orders?day=2026-12-19"
```

```
HTTP/1.1 403
…

Invalid CORS request
```

А о книге дня в правилах ни слова. Спроси с тем же `Origin` адрес `/book` —
придёт `200` и первые заказы дня. Выходит, книга открыта? Нет: заголовка
`Access-Control-Allow-Origin` в ответе нет, и странице «Башни» браузер
этот ответ не покажет.

⚠️ Поэтому, когда проверяешь CORS, смотри на заголовки
`Access-Control-…`, а не только на статус: показать ли ответ, браузер
решает по ним.

### Cookie

`fetch` к чужому сайту cookie не прикладывает. Странице «Башни» они
и не нужны: меню и заказ у всех одинаковые. А если понадобятся,
согласиться должны обе стороны. Страница просит об этом в `fetch`,
а сервис разрешает методом `allowCredentials(true)`. Сайты тогда
называют поимённо. Со звёздочкой вместо сайта сервис запустится, но
на любой запрос к адресам этого правила ответит `500`: такое сочетание
Spring не принимает.

И этого мало. С чужих страниц браузеры обычно не шлют cookie, пока это
не разрешит сайт, который её поставил: у cookie есть своё правило,
`SameSite` (статья 10б).

Пускай чужую страницу с cookie, только когда иначе никак. С cookie она
действует от имени гостя, и верить ей надо, как своей.

🔑 Разрешение для чужого сайта — это заголовки ответа. Скажи в нём
точно, кому, куда и что можно, а остальное оставь закрытым.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему curl получил меню, а страница — нет? Кто именно отказал?
2. Из чего состоит origin? Свой или чужой для страницы
   `http://localhost:9000` сервис на `http://localhost:8080`?
3. От чего CORS бережёт гостя? Почему он не заменяет вход с паролем?
4. Какие три вещи названы в правиле для `/menu/**`? Что ответит сервис
   незнакомому сайту?
5. Чем опасно правило, в котором не названы сайты?
6. Зачем браузер шлёт `OPTIONS` перед заказом и почему не шлёт перед
   меню? Кто на него отвечает?
7. Почему страница прочла `null` вместо адреса заказа, хотя `Location`
   в ответе был?
8. Почему в правиле для `/orders` нет `GET`?

---

## Реши в кузнице

Задачи на то же самое — кому из чужих сайтов, куда и что открыто —
в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0026`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0026) · по подписке;
* [`AirCode0013`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0013) · по подписке;
* [`SupCode0031`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0031) · по подписке.

## Что дальше

[Статья 13а «Кофейня звонит сама»](https://hammerhall.io/ledger/spring/13a-rest-client):
сервис меняет роль — теперь он сам спрашивает у поставщика список
молока и посылает ему заявку.

## Первоисточники

* [Spring Framework: CORS](https://docs.spring.io/spring-framework/reference/web/webmvc-cors.html) —
  общая настройка, `@CrossOrigin` и как Spring обрабатывает такие
  запросы;
* [MDN: CORS](https://developer.mozilla.org/ru/docs/Web/HTTP/Guides/CORS) —
  то же со стороны браузера: простые и предварительные запросы, все
  заголовки;
* [Fetch Standard: CORS protocol](https://fetch.spec.whatwg.org/#http-cors-protocol) —
  сам стандарт;
* [JEP 408: Simple Web Server](https://openjdk.org/jeps/408) —
  что умеет `jwebserver`.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 12 — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новых файлов три, они
идут первыми: настройка `NeighbourSites`, страница «Башни»
`widget/index.html` и `preflight.txt` с заголовками предварительного
запроса. Страницу и `preflight.txt` клади рядом с `src`. Остальные файлы —
те же, что после статьи 11.

```java
// src/main/java/example/nakovalnya/NeighbourSites.java
package example.nakovalnya;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.CorsRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Каким чужим сайтам и что открыто. */
@Configuration
public class NeighbourSites implements WebMvcConfigurer {

    /** Сайт бизнес-центра. Пока за него — страница на своём компьютере. */
    private static final String TOWER = "http://localhost:9000";

    @Override
    public void addCorsMappings(CorsRegistry registry) {
        registry.addMapping("/menu/**")
                .allowedOrigins(TOWER)
                .allowedMethods("GET");
        registry.addMapping("/orders")
                .allowedOrigins(TOWER)
                .allowedMethods("POST")
                .allowedHeaders("Content-Type")
                .exposedHeaders("Location");
    }
}
```

`widget/index.html`:

```html
<!doctype html>
<html lang="ru">
<meta charset="utf-8">
<title>«Башня». Где пообедать</title>
<h1>Кофе через дорогу — «Наковальня»</h1>
<ul id="menu"></ul>
<button id="order">Заказать латте</button>
<p id="answer"></p>
<script>
    const cafe = "http://localhost:8080";

    async function showMenu() {
        const answer = await fetch(cafe + "/menu");
        for (const item of await answer.json()) {
            const line = document.createElement("li");
            line.textContent = item.name + " — " + item.price + " ₽";
            document.getElementById("menu").append(line);
        }
    }

    async function order() {
        const answer = await fetch(cafe + "/orders", {
            method: "POST",
            headers: {"Content-Type": "application/json"},
            body: JSON.stringify({guest: "Зоя", items: [{name: "латте", price: 250, qty: 1}]})
        });
        const order = await answer.json();
        document.getElementById("answer").textContent =
            "Заказ " + order.number + " принят. Адрес: " + answer.headers.get("Location");
    }

    document.getElementById("order").onclick = order;
    showMenu();
</script>
</html>
```

`preflight.txt`:

```
Origin: http://localhost:9000
Access-Control-Request-Method: POST
Access-Control-Request-Headers: content-type
```

Дальше — файлы без изменений.

`anna.json`:

```json
{"guest":"Анна","items":[{"name":"латте","price":250,"qty":1}]}
```

`blank.json`:

```json
{"guest":"   ","items":[]}
```

`invoice.csv`:

```
зерно;кг;цена
Бразилия Сантос;30;1450
Эфиопия Сидамо;12;1900
```

`ira.json`:

```json
{"guest":"Ира"}
```

`items.json`:

```json
{"items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
```

`noqty.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250}]}
```

`oat.json`:

```json
{"kind":"drink","milk":"овсяное","toGo":true}
```

```java
// src/main/java/example/nakovalnya/BadInvoice.java
package example.nakovalnya;

/** Строку накладной не разобрать. */
public class BadInvoice extends RuntimeException {

    private final int line;

    public BadInvoice(int line) {
        super("Строку " + line + " накладной не разобрать");
        this.line = line;
    }

    public int line() {
        return line;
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
// src/main/java/example/nakovalnya/BookPage.java
package example.nakovalnya;

import java.util.List;

/** Страница книги: её строки, номер, сколько всего страниц, сколько заказов нашлось и на какую сумму. */
public record BookPage(List<BookRow> orders, int page, int pages, int found, int sum) {
}
```

```java
// src/main/java/example/nakovalnya/BookQuery.java
package example.nakovalnya;

import java.util.ArrayList;
import java.util.List;

/** Условия отбора: гость, сумма не меньше, позиции — все сразу. null — такого условия нет. */
public record BookQuery(String guest, Integer minTotal, List<String> items) {

    /** Подходит ли заказ: проверяются только заданные условия, и подойти он должен под все. */
    boolean fits(Order order) {
        if (guest != null && !order.guest().equals(guest)) {
            return false;
        }
        if (minTotal != null && order.total() < minTotal) {
            return false;
        }
        if (items != null && !names(order).containsAll(items)) {
            return false;
        }
        return true;
    }

    /** Названия позиций заказа. */
    private static List<String> names(Order order) {
        List<String> names = new ArrayList<>();
        for (Item item : order.items()) {
            names.add(item.name());
        }
        return names;
    }
}
```

```java
// src/main/java/example/nakovalnya/BookRow.java
package example.nakovalnya;

/** Строка книги дня: номер заказа, гость, сумма в рублях. */
public record BookRow(int number, String guest, int total) {

    static BookRow of(Order order) {
        return new BookRow(order.number(), order.guest(), order.total());
    }
}
```

```java
// src/main/java/example/nakovalnya/BookSort.java
package example.nakovalnya;

/** Порядок книги: по номеру, сначала большие, по имени гостя. */
public enum BookSort {
    NUMBER, BIGGEST, GUEST
}
```

```java
// src/main/java/example/nakovalnya/BrewController.java
package example.nakovalnya;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class BrewController {

    private final BrewGuide guide;

    public BrewController(BrewGuide guide) {
        this.guide = guide;
    }

    @GetMapping("/brew/{drink}")
    public Brewing brew(@PathVariable("drink") String drink,
                        @RequestParam("cup") Volume cup,
                        @RequestParam(name = "milk", defaultValue = "обычное") Milk milk) {
        return new Brewing(drink, cup, milk, guide.time(drink, cup, milk));
    }
}
```

```java
// src/main/java/example/nakovalnya/BrewGuide.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.time.Duration;
import java.util.Map;

/** Шпаргалка бариста: сколько готовить напиток. */
@Service
public class BrewGuide {

    /** Сколько уходит на сам кофе, без молока. */
    private final Map<String, Duration> coffee = Map.of(
            "латте", Duration.ofSeconds(60),
            "капучино", Duration.ofSeconds(60),
            "раф", Duration.ofSeconds(90));

    /** Время на стакан такого объёма; напитка в шпаргалке нет — NoSuchItem. */
    public Duration time(String drink, Volume cup, Milk milk) {
        Duration base = coffee.get(drink);
        if (base == null) {
            throw new NoSuchItem(drink, "Сколько готовить «" + drink + "», не записано");
        }
        Duration time = base.plusSeconds(cup.ml() * 6 / 10);
        return milk == Milk.COW ? time : time.plusSeconds(30);
    }
}
```

```java
// src/main/java/example/nakovalnya/BrewTimeSerializer.java
package example.nakovalnya;

import tools.jackson.core.JsonGenerator;
import tools.jackson.databind.SerializationContext;
import tools.jackson.databind.ValueSerializer;

import java.time.Duration;

/** Время приготовления словами: «3 мин 30 с», «4 мин», «45 с». */
public class BrewTimeSerializer extends ValueSerializer<Duration> {

    @Override
    public void serialize(Duration time, JsonGenerator json, SerializationContext context) {
        String minutes = time.toMinutes() + " мин";
        String seconds = time.toSecondsPart() + " с";
        if (time.toMinutes() == 0) {
            json.writeString(seconds);
        } else if (time.toSecondsPart() == 0) {
            json.writeString(minutes);
        } else {
            json.writeString(minutes + " " + seconds);
        }
    }
}
```

```java
// src/main/java/example/nakovalnya/Brewing.java
package example.nakovalnya;

import tools.jackson.databind.annotation.JsonSerialize;

import java.time.Duration;

/** Ответ планшету бариста: напиток, стакан, молоко и сколько готовить. */
public record Brewing(String drink,
                      Volume cup,
                      Milk milk,
                      @JsonSerialize(using = BrewTimeSerializer.class) Duration time) {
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

    @ExceptionHandler(BadInvoice.class)
    public ProblemDetail badInvoice(BadInvoice e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, e.getMessage());
        problem.setTitle("Накладную не разобрать");
        problem.setProperty("line", e.line());
        return addressed(problem, "bad-invoice", request);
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
// src/main/java/example/nakovalnya/CafeFormats.java
package example.nakovalnya;

import org.springframework.context.annotation.Configuration;
import org.springframework.format.FormatterRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** Как текст из запроса становится типами кофейни. */
@Configuration
public class CafeFormats implements WebMvcConfigurer {

    @Override
    public void addFormatters(FormatterRegistry registry) {
        registry.addConverter(new VolumeConverter());
        registry.addConverter(String.class, Milk.class, Milk::of);
    }
}
```

```java
// src/main/java/example/nakovalnya/CardView.java
package example.nakovalnya;

/** Виды карточки: пустые интерфейсы, нужны только как метки для @JsonView. */
public interface CardView {

    /** Коротко — для списка. */
    interface Short {
    }

    /** Подробно — для открытой карточки: всё, что в коротком виде, и ещё. */
    interface Full extends Short {
    }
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
// src/main/java/example/nakovalnya/CupChoice.java
package example.nakovalnya;

import java.util.List;

/** Какие стаканы есть и какой гость берёт обычно; ещё не выбирал — null. */
public record CupChoice(List<CupSize> sizes, CupSize usual) {
}
```

```java
// src/main/java/example/nakovalnya/CupController.java
package example.nakovalnya;

import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseCookie;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CookieValue;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Duration;
import java.util.List;

/** Обычный стакан гостя. Помнит его браузер, в cookie cup. */
@RestController
@RequestMapping("/cup")
public class CupController {

    private static final List<CupSize> SIZES = List.of(CupSize.values());

    @GetMapping
    public CupChoice cup(@CookieValue(name = "cup", required = false) CupSize usual) {
        return new CupChoice(SIZES, usual);
    }

    @PutMapping
    public ResponseEntity<CupChoice> remember(@RequestParam("size") CupSize size) {
        ResponseCookie cookie = ResponseCookie.from("cup", size.name())
                .path("/")
                .maxAge(Duration.ofDays(90))
                .httpOnly(true)
                .sameSite("Lax")
                .build();
        return ResponseEntity.ok()
                .header(HttpHeaders.SET_COOKIE, cookie.toString())
                .body(new CupChoice(SIZES, size));
    }
}
```

```java
// src/main/java/example/nakovalnya/CupLabel.java
package example.nakovalnya;

/** Подпись на стакан или тарелку. */
public record CupLabel(String text) {
}
```

```java
// src/main/java/example/nakovalnya/CupSize.java
package example.nakovalnya;

/** Размер стакана: маленький, средний, большой. */
public enum CupSize {
    S, M, L
}
```

```java
// src/main/java/example/nakovalnya/DayBook.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

/** Книга дня: отбирает заказы стойки, ставит их по порядку и отдаёт страницами. */
@Service
public class DayBook {

    private final Counter counter;

    public DayBook(Counter counter) {
        this.counter = counter;
    }

    /** Страница page (с первой) по size строк — из заказов, что подошли под условия. */
    public BookPage page(BookQuery query, BookSort sort, int page, int size) {
        List<Order> found = new ArrayList<>();
        int sum = 0;
        for (Order order : counter.orders(counter.day(), null)) {
            if (query.fits(order)) {
                found.add(order);
                sum += order.total();
            }
        }
        found.sort(rule(sort));

        int from = Math.min((page - 1) * size, found.size());
        int to = Math.min(from + size, found.size());
        List<BookRow> rows = new ArrayList<>();
        for (Order order : found.subList(from, to)) {
            rows.add(BookRow.of(order));
        }
        return new BookPage(rows, page, Math.ceilDiv(found.size(), size), found.size(), sum);
    }

    /** Правило сравнения для каждого порядка. */
    private static Comparator<Order> rule(BookSort sort) {
        return switch (sort) {
            case NUMBER -> Comparator.comparingInt(Order::number);
            case BIGGEST -> Comparator.comparingInt(Order::total).reversed();
            case GUEST -> Comparator.comparing(Order::guest);
        };
    }
}
```

```java
// src/main/java/example/nakovalnya/DayBookController.java
package example.nakovalnya;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Positive;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
public class DayBookController {

    private final DayBook book;

    public DayBookController(DayBook book) {
        this.book = book;
    }

    @GetMapping("/book")
    public BookPage book(@RequestParam(name = "guest", required = false) String guest,
                         @RequestParam(name = "minTotal", required = false) Integer minTotal,
                         @RequestParam(name = "item", required = false) List<String> items,
                         @RequestParam(name = "sort", defaultValue = "NUMBER") BookSort sort,
                         @RequestParam(name = "page", defaultValue = "1") @Positive @Max(1000) int page,
                         @RequestParam(name = "size", defaultValue = "4") @Positive @Max(20) int size) {
        return book.page(new BookQuery(guest, minTotal, items), sort, page, size);
    }
}
```

```java
// src/main/java/example/nakovalnya/DessertCard.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeName;
import com.fasterxml.jackson.annotation.JsonView;

/** Карточка десерта: название, цена, вес в граммах, можно ли подогреть. */
@JsonTypeName("dessert")
public record DessertCard(@JsonView(CardView.Short.class) String name,
                          @JsonView(CardView.Short.class) int price,
                          @JsonView(CardView.Full.class) int weight,
                          @JsonView(CardView.Full.class) boolean warm) implements ItemCard {
}
```

```java
// src/main/java/example/nakovalnya/DessertChoice.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeName;

/** Каким подать десерт: подогреть или нет. */
@JsonTypeName("dessert")
public record DessertChoice(boolean warm) implements GuestChoice {

    @Override
    public String words() {
        return warm ? "подогреть" : "не греть";
    }
}
```

```java
// src/main/java/example/nakovalnya/DrinkCard.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeName;
import com.fasterxml.jackson.annotation.JsonView;

import java.util.List;

/** Карточка напитка: название, цена, объём в мл, какое молоко можно попросить. */
@JsonTypeName("drink")
public record DrinkCard(@JsonView(CardView.Short.class) String name,
                        @JsonView(CardView.Short.class) int price,
                        @JsonView(CardView.Full.class) int volume,
                        @JsonView(CardView.Full.class) List<Milk> milk) implements ItemCard {
}
```

```java
// src/main/java/example/nakovalnya/DrinkChoice.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeName;

/** Каким сделать напиток: молоко (не сказано — обычное) и с собой ли. */
@JsonTypeName("drink")
public record DrinkChoice(Milk milk, boolean toGo) implements GuestChoice {

    @Override
    public String words() {
        String word = milk == null ? Milk.COW.word() : milk.word();
        return word + " молоко" + (toGo ? ", с собой" : ", в зале");
    }
}
```

```java
// src/main/java/example/nakovalnya/GrainController.java
package example.nakovalnya;

import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.charset.StandardCharsets;

@RestController
public class GrainController {

    private final InvoiceCheck invoices;

    public GrainController(InvoiceCheck invoices) {
        this.invoices = invoices;
    }

    @PostMapping(path = "/grain/invoice", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public InvoiceTotal check(@RequestParam("supplier") String supplier,
                              @RequestPart("invoice") MultipartFile invoice) throws IOException {
        String text = new String(invoice.getBytes(), StandardCharsets.UTF_8);
        return invoices.total(supplier, text);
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
// src/main/java/example/nakovalnya/GuestChoice.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeInfo;

/** Выбор гостя: каким сделать напиток или десерт. */
@JsonTypeInfo(use = JsonTypeInfo.Id.NAME, property = "kind")
public sealed interface GuestChoice permits DrinkChoice, DessertChoice {

    /** Тот же выбор словами — для подписи. */
    String words();
}
```

```java
// src/main/java/example/nakovalnya/InvoiceCheck.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

/** Сверка накладных на зерно: строка таблицы — сорт, килограммы, цена за килограмм. */
@Service
public class InvoiceCheck {

    /** Итог накладной; строку не разобрать — BadInvoice с её номером. */
    public InvoiceTotal total(String supplier, String text) {
        String[] lines = text.split("\\R");
        int kg = 0;
        int sum = 0;
        for (int i = 1; i < lines.length; i++) {
            String[] cells = lines[i].split(";");
            try {
                int weight = Integer.parseInt(cells[1]);
                kg += weight;
                sum += weight * Integer.parseInt(cells[2]);
            } catch (NumberFormatException | ArrayIndexOutOfBoundsException e) {
                throw new BadInvoice(i + 1);
            }
        }
        return new InvoiceTotal(supplier, lines.length - 1, kg, sum);
    }
}
```

```java
// src/main/java/example/nakovalnya/InvoiceTotal.java
package example.nakovalnya;

/** Итог накладной: поставщик, сколько строк, сколько килограммов и на какую сумму. */
public record InvoiceTotal(String supplier, int lines, int kg, int sum) {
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
// src/main/java/example/nakovalnya/ItemCard.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonTypeInfo;

/** Карточка позиции: напиток или десерт. Какой из двух — в поле kind. */
@JsonTypeInfo(use = JsonTypeInfo.Id.NAME, property = "kind")
public sealed interface ItemCard permits DrinkCard, DessertCard {

    String name();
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
// src/main/java/example/nakovalnya/MenuBoard.java
package example.nakovalnya;

import java.util.List;

/** Доска с меню: заголовок и строки на языке гостя. */
public record MenuBoard(String title, List<MenuRow> rows) {
}
```

```java
// src/main/java/example/nakovalnya/MenuBoardController.java
package example.nakovalnya;

import org.springframework.context.MessageSource;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

@RestController
public class MenuBoardController {

    private final Menu menu;
    private final MessageSource texts;

    public MenuBoardController(Menu menu, MessageSource texts) {
        this.menu = menu;
        this.texts = texts;
    }

    @GetMapping("/menu/board")
    public MenuBoard board(Locale locale) {
        List<MenuRow> rows = new ArrayList<>();
        for (Item item : menu.all()) {
            String name = texts.getMessage("menu." + item.name(), null, item.name(), locale);
            String price = texts.getMessage("menu.price", new Object[] {item.price()}, locale);
            rows.add(new MenuRow(name, price));
        }
        return new MenuBoard(texts.getMessage("menu.title", null, locale), rows);
    }
}
```

```java
// src/main/java/example/nakovalnya/MenuCardController.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonView;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/menu/cards")
public class MenuCardController {

    private final MenuCards cards;

    public MenuCardController(MenuCards cards) {
        this.cards = cards;
    }

    @GetMapping
    @JsonView(CardView.Short.class)
    public List<ItemCard> all() {
        return cards.all();
    }

    @GetMapping("/{name}")
    @JsonView(CardView.Full.class)
    public ItemCard card(@PathVariable("name") String name) {
        return cards.card(name);
    }

    @PostMapping("/{name}/label")
    public CupLabel label(@PathVariable("name") String name, @RequestBody GuestChoice choice) {
        return new CupLabel(cards.card(name).name() + ": " + choice.words());
    }
}
```

```java
// src/main/java/example/nakovalnya/MenuCards.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.util.List;

/** Карточки позиций. Пока их четыре; цены — из меню. */
@Service
public class MenuCards {

    private final List<ItemCard> cards;

    public MenuCards(Menu menu) {
        this.cards = List.of(
                new DrinkCard("латте", menu.item("латте").price(), 300, List.of(Milk.values())),
                new DrinkCard("капучино", menu.item("капучино").price(), 250, List.of(Milk.COW, Milk.OAT)),
                new DessertCard("круассан", menu.item("круассан").price(), 70, true),
                new DessertCard("чизкейк", menu.item("чизкейк").price(), 120, false));
    }

    /** Все карточки по порядку. */
    public List<ItemCard> all() {
        return cards;
    }

    /** Карточка позиции; такой нет — NoSuchItem. */
    public ItemCard card(String name) {
        for (ItemCard card : cards) {
            if (card.name().equals(name)) {
                return card;
            }
        }
        throw new NoSuchItem(name, "Карточки «" + name + "» пока нет");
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
// src/main/java/example/nakovalnya/MenuPrintController.java
package example.nakovalnya;

import org.springframework.http.ContentDisposition;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.nio.charset.StandardCharsets;

/** Меню для печати: текстом, который браузер откроет, а сохранит под русским именем. */
@RestController
public class MenuPrintController {

    private final Menu menu;

    public MenuPrintController(Menu menu) {
        this.menu = menu;
    }

    @GetMapping("/menu/print")
    public ResponseEntity<String> print() {
        StringBuilder sheet = new StringBuilder("НАКОВАЛЬНЯ. МЕНЮ\n\n");
        for (Item item : menu.all()) {
            sheet.append("%-10s %4d ₽\n".formatted(item.name(), item.price()));
        }
        ContentDisposition file = ContentDisposition.inline()
                .filename("Меню Наковальни.txt", StandardCharsets.UTF_8)
                .build();
        return ResponseEntity.ok()
                .contentType(new MediaType("text", "plain", StandardCharsets.UTF_8))
                .headers(headers -> headers.setContentDisposition(file))
                .body(sheet.toString());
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
// src/main/java/example/nakovalnya/MenuRow.java
package example.nakovalnya;

/** Строка доски: название на языке гостя и цена текстом. */
public record MenuRow(String name, String price) {
}
```

```java
// src/main/java/example/nakovalnya/Milk.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

/** Молоко к напитку: в коде — константа, в JSON — русское слово. */
public enum Milk {
    COW("обычное"),
    OAT("овсяное"),
    COCONUT("кокосовое");

    private final String word;

    Milk(String word) {
        this.word = word;
    }

    /** Слово для JSON и для подписи на стакане. */
    @JsonValue
    public String word() {
        return word;
    }

    /** Константа по слову; большая буква или маленькая — не важно. */
    @JsonCreator
    public static Milk of(String word) {
        for (Milk milk : values()) {
            if (milk.word.equalsIgnoreCase(word)) {
                return milk;
            }
        }
        throw new IllegalArgumentException("Молока «" + word + "» нет");
    }
}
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
// src/main/java/example/nakovalnya/Takings.java
package example.nakovalnya;

import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;

/** Выручка дня: что и на сколько продали. */
@Service
public class Takings {

    private final Menu menu;
    private final Counter counter;

    public Takings(Menu menu, Counter counter) {
        this.menu = menu;
        this.counter = counter;
    }

    /** Проданные позиции в порядке меню. */
    public List<TakingsLine> today() {
        List<TakingsLine> lines = new ArrayList<>();
        for (Item position : menu.all()) {
            int qty = 0;
            int sum = 0;
            for (Order order : counter.orders(counter.day(), null)) {
                for (Item item : order.items()) {
                    if (item.name().equals(position.name())) {
                        qty += item.qty();
                        sum += item.price() * item.qty();
                    }
                }
            }
            if (qty > 0) {
                lines.add(new TakingsLine(position.name(), qty, sum));
            }
        }
        return lines;
    }
}
```

```java
// src/main/java/example/nakovalnya/TakingsController.java
package example.nakovalnya;

import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** Выручка дня: объектами для приложения, таблицей для бухгалтера. */
@RestController
public class TakingsController {

    private final Takings takings;

    public TakingsController(Takings takings) {
        this.takings = takings;
    }

    @GetMapping(path = "/takings", produces = MediaType.APPLICATION_JSON_VALUE)
    public List<TakingsLine> forPhone() {
        return takings.today();
    }

    @GetMapping(path = "/takings", produces = "text/csv;charset=UTF-8")
    public String forAccountant() {
        StringBuilder table = new StringBuilder("позиция;штук;сумма\n");
        for (TakingsLine line : takings.today()) {
            table.append(line.csv());
        }
        return table.toString();
    }
}
```

```java
// src/main/java/example/nakovalnya/TakingsLine.java
package example.nakovalnya;

/** Строка выручки: позиция, сколько штук продано, на какую сумму. */
public record TakingsLine(String name, int qty, int sum) {

    /** Та же строка для таблицы: поля через точку с запятой. */
    String csv() {
        return name + ";" + qty + ";" + sum + "\n";
    }
}
```

```java
// src/main/java/example/nakovalnya/Volume.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonValue;

/** Объём стакана в миллилитрах — от 50 мл до литра. */
public record Volume(int ml) {

    public Volume {
        if (ml < 50 || ml > 1000) {
            throw new IllegalArgumentException("Стакана на " + ml + " мл не бывает");
        }
    }

    /** Объём словами — в JSON. */
    @JsonValue
    public String text() {
        return ml + " мл";
    }
}
```

```java
// src/main/java/example/nakovalnya/VolumeConverter.java
package example.nakovalnya;

import org.springframework.core.convert.converter.Converter;

/** Объём из текста: буква нашего стакана или надпись с чужой кружки — «350 мл», «0,35 л». */
public class VolumeConverter implements Converter<String, Volume> {

    @Override
    public Volume convert(String text) {
        return switch (text) {
            case "S" -> new Volume(250);
            case "M" -> new Volume(300);
            case "L" -> new Volume(400);
            default -> new Volume(millilitres(text));
        };
    }

    /** Надпись с кружки — в миллилитры. */
    private static int millilitres(String text) {
        if (text.endsWith(" мл")) {
            return Integer.parseInt(text.replace(" мл", ""));
        }
        if (text.endsWith(" л")) {
            double litres = Double.parseDouble(text.replace(" л", "").replace(',', '.'));
            return (int) Math.round(litres * 1000);
        }
        throw new IllegalArgumentException("Объём не разобрать: " + text);
    }
}
```

```properties
# src/main/resources/application.properties
spring.application.name=nakovalnya
spring.servlet.multipart.max-file-size=100KB
```

```properties
# src/main/resources/messages.properties — одинаково на всех языках
menu.price={0} ₽
```

```properties
# src/main/resources/messages_en.properties
menu.title=Menu for today
menu.латте=Latte
menu.капучино=Cappuccino
menu.эспрессо=Espresso
menu.американо=Americano
menu.раф=Raf coffee
menu.какао=Cocoa
menu.матча=Matcha
menu.чай=Tea
menu.круассан=Croissant
menu.чизкейк=Cheesecake
menu.сырник=Syrniki
menu.эклер=Eclair
```

```properties
# src/main/resources/messages_ru.properties — названия позиций уже по-русски, берём их из меню
menu.title=Меню на сегодня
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

`vera.json`:

```json
{"guest":"Вера","items":[{"name":"латте","price":250,"qty":1},{"name":"эклер","price":190,"qty":1}]}
```

`warm.json`:

```json
{"kind":"dessert","warm":true}
```

`words.csv`:

```
зерно;кг;цена
Бразилия Сантос;30;1450
Эфиопия Сидамо;двенадцать;1900
```

`zoya.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```
