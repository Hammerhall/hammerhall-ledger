# Что ещё присылает клиент

> «Ручка всерьёз» · статья 10б · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–10а](https://hammerhall.io/ledger/spring/10a-formats):
> песочница `nakovalnya` читает путь, параметры, заголовки и JSON в теле
> запроса, а отвечает не только в JSON.
>
> **Что будет.** Как принять файл и где поставить ему предел. Как
> попросить браузер что-то запомнить и прочитать это в следующий раз.
> Как ответить на языке гостя.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем смотреть дальше JSON

За зерно Марта, хозяйка «Наковальни», платит по накладной. Поставщик
присылает её файлом, таблицей CSV, и перед оплатой Марта сверяет
килограммы и сумму. Сейчас — на калькуляторе.

А в зале появились туристы. Приложения кофейни у них нет: они наводят
камеру на QR-код на столе, и меню открывается в браузере. Спрашивают они
одно и то же. Можно ли меню по-английски? И почему каждый раз надо
заново выбирать размер стакана?

Файл, память браузера и язык гостя приходят в запросе, каждый в своём
месте. В статье — где их искать и как прочитать.

---

## Часть 1. Файл от клиента

### Форма с файлом

Накладная — таблица, как выручка из статьи 10а: сорт, килограммы, цена
за килограмм.

```
зерно;кг;цена
Бразилия Сантос;30;1450
Эфиопия Сидамо;12;1900
```

Вместе с файлом надо назвать и поставщика. Тело у запроса одно,
а положить в него нужно и то и другое, поэтому тело делят на части. Так
устроен тип **`multipart/form-data`**. Им браузер отправляет форму,
в которой есть файл:

```
POST /grain/invoice HTTP/1.1
Content-Type: multipart/form-data; boundary=----igtY1d

------igtY1d
Content-Disposition: form-data; name="supplier"

Обжарка на Лесной
------igtY1d
Content-Disposition: form-data; name="invoice"; filename="invoice.csv"
Content-Type: text/csv

зерно;кг;цена
…
------igtY1d--
```

`boundary` — строка-граница между частями, клиент придумывает её сам.
В теле перед ней стоят ещё два дефиса, а в самом конце — два и после неё.
У каждой части свои заголовки. Знакомый `Content-Disposition` здесь
называет часть, а у файла — ещё и имя файла.

### `MultipartFile`

Разбирать такое тело руками не нужно. Части приходят в метод
параметрами:

```java
@PostMapping(path = "/grain/invoice", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)   // только форма
public InvoiceTotal check(@RequestParam("supplier") String supplier,                     // поле формы
                          @RequestPart("invoice") MultipartFile invoice) throws IOException {   // файл
    String text = new String(invoice.getBytes(), StandardCharsets.UTF_8);                // байты — в текст
    return invoices.total(supplier, text);
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Новые файлы — там же, возьми их сразу все.
И замени `CafeErrors`: в нём появился обработчик для накладной.

* **`consumes`** — пара к `produces` из статьи 10а: какое тело метод
  принимает. Тело другого типа получит `415`, а метод не вызовется;
* текстовое поле формы читает знакомый `@RequestParam`;
* **`@RequestPart`** берёт часть тела по имени, а **`MultipartFile`** —
  это присланный файл: его байты (`getBytes()`), размер (`getSize()`),
  тип и имя.

Считает служба `InvoiceCheck`: режет текст на строки, строки — на ячейки
и складывает. Не разобрала строку — бросает исключение `BadInvoice`
с её номером, а ответ на него собирает `CafeErrors`, как в статье 8.

Перезапусти сервис и отправь накладные. Форму curl собирает из флагов
`-F`, по одному на часть. Знак `@` значит «возьми файл», как и в `-d`.
Метод `POST`, тип тела и границу curl поставит сам:

```bash
curl -F "supplier=Обжарка на Лесной" -F "invoice=@invoice.csv" http://localhost:8080/grain/invoice
curl -i -F "supplier=Обжарка на Лесной" -F "invoice=@words.csv" http://localhost:8080/grain/invoice
```

```
{"supplier":"Обжарка на Лесной","lines":2,"kg":42,"sum":66300}
```

```
HTTP/1.1 400
Content-Type: application/problem+json
…

{"detail":"Строку 3 накладной не разобрать","instance":"/grain/invoice","status":400,
"title":"Накладную не разобрать","type":"https://nakovalnya.example/problems/bad-invoice","line":3}
```

В `words.csv` вместо числа стоит «двенадцать». Марта видит номер строки,
а не просто «файл плохой».

🔴 Имя файла и его тип присылает клиент, и в них может быть что угодно.
Имя `../../application.properties` — тоже имя. Не собирай из него путь
на своём диске, а хранишь файл — дай ему своё имя.

### Предел размера

`getBytes()` кладёт в память весь файл. Накладная весит сотню байт, а кто-то
по ошибке отправит фильм. Поэтому у файла есть предел. По умолчанию
в Boot это 1 МБ, а накладной хватит и ста килобайт. Допиши строку в файл
настроек `src/main/resources/application.properties`:

```properties
spring.servlet.multipart.max-file-size=100KB
```

Перезапусти сервис. Файл побольше сделает команда `head`, а curl его
отправит:

```bash
head -c 150000 /dev/zero > big.csv
curl -i -F "supplier=Обжарка на Лесной" -F "invoice=@big.csv" http://localhost:8080/grain/invoice
```

```
HTTP/1.1 413
Content-Length: 0
…
```

**`413 Content Too Large`** — тело больше, чем сервис готов принять. Метод
не вызван, а в логе — `MaxUploadSizeExceededException`. Команда `head` есть
в Linux, macOS и Git Bash; в PowerShell возьми любой файл больше ста
килобайт, но меньше мегабайта.

🔑 Присланному файлу не верят на слово. Сначала проверяют тип тела
и размер, потом каждую строку.

---

## Часть 2. Cookie: пусть запомнит браузер

### Сервис не помнит гостя

Турист выбрал большой стакан, а назавтра выбирает снова. Каждый запрос
для сервиса — как первый: кто его прислал, он не знает. Карты у туриста
нет, а заводить ради размера стакана вход с паролем странно.

Зато может помнить браузер. Сервис присылает в ответе заголовок
`Set-Cookie`, а в нём — короткую запись «имя=значение». Это **cookie**.
Браузер сохраняет её и сам прикладывает к каждому следующему запросу
на этот же сайт, заголовком `Cookie`.

### Поставить: `ResponseCookie`

```java
@PutMapping                                                      // PUT /cup?size=L
public ResponseEntity<CupChoice> remember(@RequestParam("size") CupSize size) {
    ResponseCookie cookie = ResponseCookie.from("cup", size.name())   // имя и значение
            .path("/")                                           // слать на все адреса сайта
            .maxAge(Duration.ofDays(90))                         // хранить девяносто дней
            .httpOnly(true)                                      // скрипту страницы не показывать
            .sameSite("Lax")                                     // чужим сайтам не помогать
            .build();
    return ResponseEntity.ok()
            .header(HttpHeaders.SET_COOKIE, cookie.toString())   // cookie — в заголовок ответа
            .body(new CupChoice(SIZES, size));
}
```

`CupSize` — перечисление `S`, `M`, `L`, а `SIZES` — все они списком.
Строку заголовка собирает **`ResponseCookie`**:

```bash
curl -i -X PUT "http://localhost:8080/cup?size=L"
```

```
HTTP/1.1 200
Set-Cookie: cup=L; Path=/; Max-Age=7776000; Expires=Thu, 25 Mar 2027 22:52:12 GMT; HttpOnly; SameSite=Lax
Content-Type: application/json
…

{"sizes":["S","M","L"],"usual":"L"}
```

Кроме значения едут правила:

* `Max-Age` — сколько секунд хранить, 90 дней. В коде срок задаёт
  **`Duration`** — длительность из пакета `java.time`. Без срока браузер
  забудет cookie, когда его закроют. `Expires` — тот же срок датой, его
  Spring добавил для старых браузеров;
* `HttpOnly` — код на странице эту cookie не прочтёт. Размер стакана
  не тайна, но хорошая привычка — открывать только то, что нужно;
* `SameSite=Lax` — браузер не приложит её к запросам, которые
  отправляют страницы чужих сайтов. А если гость сам перейдёт оттуда
  по ссылке — приложит.

На настоящем сайте добавь и `secure(true)`: тогда cookie ходит только
по HTTPS. Песочница работает без него.

### Прочитать: `@CookieValue`

```java
@GetMapping                                                      // GET /cup
public CupChoice cup(@CookieValue(name = "cup", required = false) CupSize usual) {
    return new CupChoice(SIZES, usual);                          // null — ещё не выбирал
}
```

**`@CookieValue`** работает как `@RequestParam`. По умолчанию cookie
обязательна, и без неё придёт `400`. С `required = false` придёт `null`.
Текст Spring и здесь переводит в тип параметра. Браузер изображает curl
с флагом `-b`:

```bash
curl http://localhost:8080/cup
curl -b "cup=L" http://localhost:8080/cup
```

```
{"sizes":["S","M","L"],"usual":null}
{"sizes":["S","M","L"],"usual":"L"}
```

🔴 Cookie лежит у клиента, и поправить её можно руками, как любой
заголовок. Верить ей можно не больше, чем параметру. На `cup=XL` сервис
ответит `400`. А цену, скидку или номер чужой карты в cookie не кладут.

🔑 Cookie — память клиента, а не сервиса: сервис просит её сохранить
и каждый раз читает заново.

---

## Часть 3. Язык гостя

### `Accept-Language`

Просить меню по-английски туристу не нужно, браузер уже попросил. К каждому
запросу он прикладывает заголовок **`Accept-Language`** — языки, которые
понимает гость. Берёт их из настроек телефона. Устроен он как `Accept`,
только вместо формата в нём язык: `en-GB` — английский, как в Британии.

Язык в Java — объект **`Locale`**. Попроси его параметром метода, без
аннотаций, и Spring соберёт его из заголовка:

```java
@GetMapping("/menu/board")
public MenuBoard board(Locale locale) {              // язык гостя
```

### `MessageSource`

Писать в коде `if (locale.equals(…))` на каждую строку — путь в никуда:
строк много, языков станет больше. Тексты выносят из кода в файлы,
по одному на язык. Лежат они рядом с `application.properties`. Сохрани
их в UTF-8: в этой кодировке их читает Boot.

```properties
# messages.properties — одинаково на всех языках
menu.price={0} ₽
```

```properties
# messages_ru.properties
menu.title=Меню на сегодня
```

```properties
# messages_en.properties
menu.title=Menu for today
menu.латте=Latte
menu.капучино=Cappuccino
…
```

Слева ключ, справа текст, а язык — в имени файла. `{0}` — место, куда
подставят значение. Достаёт тексты **`MessageSource`** — бин, который
Boot заводит сам, как только видит `messages.properties`. Контроллер
получает его через конструктор, в поле `texts`:

```java
for (Item item : menu.all()) {
    String name = texts.getMessage("menu." + item.name(), null, item.name(), locale);    // или имя из меню
    String price = texts.getMessage("menu.price", new Object[] {item.price()}, locale);  // цена — вместо {0}
    rows.add(new MenuRow(name, price));
}
return new MenuBoard(texts.getMessage("menu.title", null, locale), rows);
```

`getMessage` просит ключ, значения для `{0}`, `{1}` и дальше (нечего
подставлять — `null`) и язык. Сначала он ищет в файле этого языка, потом
в общем. Ещё один параметр, третий, — что взять, если ключа нет нигде.
Поэтому русские названия второй раз не записаны: они уже есть в меню.

```bash
curl -H "Accept-Language: en-GB" http://localhost:8080/menu/board
curl -H "Accept-Language: ru" http://localhost:8080/menu/board
```

```
{"title":"Menu for today","rows":[{"name":"Latte","price":"250 ₽"},
{"name":"Cappuccino","price":"220 ₽"},{"name":"Espresso","price":"150 ₽"},…]}
```

```
{"title":"Меню на сегодня","rows":[{"name":"латте","price":"250 ₽"},
{"name":"капучино","price":"220 ₽"},{"name":"эспрессо","price":"150 ₽"},…]}
```

Тела здесь разбиты и сокращены. Гость просил британский английский,
а файл есть просто английский, и он подошёл. Появится меню на китайском —
добавишь файл `messages_zh.properties`, а код останется прежним.

⚠️ `messages.properties` нужен, даже если общих строк нет. Boot ищет
именно его. Без него бина с текстами не будет, и `/menu/board` ответит
`500`, хотя файлы языков лежат на месте. А без Spring Boot, как во многих
задачах кузни, `MessageSource` объявляют бином сами.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Зачем тело формы с файлом делят на части? Что такое `boundary`?
2. Чем `consumes` отличается от `produces`? Что получит клиент, который
   прислал накладную в JSON?
3. Почему имени присланного файла нельзя верить?
4. Зачем файлу предел? Кто отказывает, когда он превышен, и каким
   статусом?
5. Кто хранит cookie и кто решает, когда её прислать? Какими заголовками
   она ездит?
6. Что изменится без `Max-Age`? А без `required = false` у
   `@CookieValue`?
7. Откуда берётся `Locale` в параметре метода? Где `MessageSource` ищет
   строку сначала, а где потом?
8. Что нужно, чтобы меню заговорило на третьем языке?

---

## Реши в кузнице

Задачи на то же самое — файл в теле запроса, cookie и язык ответа —
в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0024`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0024) · по подписке;
* [`AucCode0015`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0015) · по подписке;
* [`StoCode0021`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0021) · по подписке;
* [`SupCode0013`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0013) · по подписке.

## Что дальше

[Статья 11 «Свои типы в адресе и в теле»](https://hammerhall.io/ledger/spring/11-types):
как «350 мл» из адреса становится объёмом стакана, а время приготовления
уходит в JSON словами — «4 мин 30 с».

## Первоисточники

* [Spring Framework: Multipart](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/multipart-forms.html) —
  `MultipartFile` и `@RequestPart`;
* [Spring Framework: @CookieValue](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/cookievalue.html) —
  cookie параметром метода;
* [MDN: Using HTTP cookies](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/Cookies) —
  как живёт cookie и что значат её правила;
* [Spring Boot: Internationalization](https://docs.spring.io/spring-boot/reference/features/internationalization.html) —
  файлы `messages` и их настройки;
* [RFC 7578: multipart/form-data](https://www.rfc-editor.org/rfc/rfc7578.html) —
  как устроено тело из частей.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 10б — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новые и изменённые
файлы идут первыми. Накладная — `InvoiceTotal`, `BadInvoice`,
`InvoiceCheck` и `GrainController`; стакан — `CupSize`, `CupChoice`
и `CupController`; доска с меню — `MenuRow`, `MenuBoard`
и `MenuBoardController`. Изменились `CafeErrors` (обработчик `badInvoice`)
и `application.properties` (предел файла). Три файла `messages` положи
рядом с `application.properties`, а `invoice.csv` и `words.csv` — рядом
с `pom.xml`. Остальные файлы — те же, что после статьи 10а.

`invoice.csv`:

```
зерно;кг;цена
Бразилия Сантос;30;1450
Эфиопия Сидамо;12;1900
```

`words.csv`:

```
зерно;кг;цена
Бразилия Сантос;30;1450
Эфиопия Сидамо;двенадцать;1900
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
# src/main/resources/messages_ru.properties — названия позиций уже по-русски, берём их из меню
menu.title=Меню на сегодня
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

```java
// src/main/java/example/nakovalnya/InvoiceTotal.java
package example.nakovalnya;

/** Итог накладной: поставщик, сколько строк, сколько килограммов и на какую сумму. */
public record InvoiceTotal(String supplier, int lines, int kg, int sum) {
}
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
// src/main/java/example/nakovalnya/CupSize.java
package example.nakovalnya;

/** Размер стакана: маленький, средний, большой. */
public enum CupSize {
    S, M, L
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
// src/main/java/example/nakovalnya/MenuRow.java
package example.nakovalnya;

/** Строка доски: название на языке гостя и цена текстом. */
public record MenuRow(String name, String price) {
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

Дальше — файлы без изменений.

`anna.json`:

```json
{"guest":"Анна","items":[{"name":"латте","price":250,"qty":1}]}
```

`blank.json`:

```json
{"guest":"   ","items":[]}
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
// src/main/java/example/nakovalnya/CupLabel.java
package example.nakovalnya;

/** Подпись на стакан или тарелку. */
public record CupLabel(String text) {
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

`zoya.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```
