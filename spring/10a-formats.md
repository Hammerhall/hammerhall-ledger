# Не только JSON

> «Ручка всерьёз» · статья 10а · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–9б](https://hammerhall.io/ledger/spring/9b-shapes):
> песочница `nakovalnya` отвечает JSON, а заголовок ответа ты ставишь
> через `ResponseEntity`.
>
> **Что будет.** Как отдать один отчёт в двух форматах и кто выбирает
> формат. Как отдать файл, у которого русское имя. Как узнать об ответе
> всё, не скачивая его.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем другие форматы

Касса закрыта, и Марта, хозяйка «Наковальни», смотрит выручку дня: что
продали и на сколько. Приложению для этого нужен JSON. А раз в неделю
те же числа уходят бухгалтеру, и он просит таблицу: JSON его программа
не откроет.

Меню Марте нужно и на бумаге — на стойку, для гостей без телефона.
На печать объект со скобками не отправишь, нужен лист с названиями
и ценами. И сохраниться он должен под именем, по которому файл потом
найдут.

В статье — как один адрес отдаёт разные форматы, как отдать файл и что
Spring умеет ответить об адресе сам.

---

## Часть 1. Один отчёт, два формата

### Выручка дня

Строка отчёта — позиция, сколько штук продано и на какую сумму:

```java
public record TakingsLine(String name, int qty, int sum) {   // позиция, штук, рублей

    String csv() {                                            // та же строка для таблицы
        return name + ";" + qty + ";" + sum + "\n";
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Собирает строки служба `Takings`: проходит меню
по порядку и складывает каждую позицию по всем заказам дня. Она
и остальные новые классы — там же, всего их четыре. Возьми сразу все.

### CSV: таблица текстом

Бухгалтеру нужен **CSV** — таблица, записанная обычным текстом. Строка
таблицы — строка текста, ячейки разделены одним и тем же знаком. Первая
строка обычно называет столбцы. Такой файл понимает почти любая
программа для таблиц.

Разделителем бывает запятая, отсюда и имя: comma-separated values. Но
в русских таблицах запятая отделяет копейки, поэтому берут точку
с запятой. Её и пишет `csv()`.

💡 Разделитель внутри самой ячейки сломал бы таблицу. В меню кофейни
точек с запятой нет. Если у твоих данных они бывают, такую ячейку берут
в кавычки — как именно, говорит договор с тем, кто файл читает.

### `Accept` выбирает метод

Для таблицы можно завести второй адрес. Но то, о чём спрашивают, одно —
выручка дня. Отличается только формат, а его клиент называет заголовком
`Accept` (статья 1). Поэтому адрес один, а методов два:

```java
@GetMapping(path = "/takings", produces = MediaType.APPLICATION_JSON_VALUE)   // кому нужен JSON
public List<TakingsLine> forPhone() {
    return takings.today();
}

@GetMapping(path = "/takings", produces = "text/csv;charset=UTF-8")           // кому нужна таблица
public String forAccountant() {
    StringBuilder table = new StringBuilder("позиция;штук;сумма\n");          // названия столбцов
    for (TakingsLine line : takings.today()) {
        table.append(line.csv());
    }
    return table.toString();                                                  // строку Spring отдаёт как есть
}
```

**`produces`** — что метод умеет отдавать. Это условие: Spring выбирает
метод не только по адресу, но и по `Accept`. Адрес в такой аннотации
пишут с именем, `path`: раньше он стоял один, а теперь рядом второе
свойство. `MediaType.APPLICATION_JSON_VALUE` — готовая строка
`"application/json"`, чтобы не ошибиться в букве.

Перезапусти сервис и спроси одно и то же дважды:

```bash
curl -i -H "Accept: application/json" http://localhost:8080/takings
curl -i -H "Accept: text/csv" http://localhost:8080/takings
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 348
…

[{"name":"латте","qty":4,"sum":1000},{"name":"капучино","qty":4,"sum":880},…]
```

```
HTTP/1.1 200
Content-Type: text/csv;charset=UTF-8
Content-Length: 198
…

позиция;штук;сумма
латте;4;1000
капучино;4;880
эспрессо;3;450
американо;1;170
раф;1;290
какао;1;200
круассан;3;540
чизкейк;3;960
```

JSON здесь сокращён. Считает оба ответа одна и та же служба, поэтому
числа в них разойтись не могут.

⚠️ Кодировку в `produces` пиши сам: `charset=UTF-8`. Spring Boot взял бы
UTF-8 и без подсказки, а Spring MVC без Boot пишет строку в старой
кодировке ISO-8859-1. Русских букв в ней нет, и вместо «латте» уйдёт
`?????`. Во многих задачах кузни Boot нет, приложение поднимает проверка.

### `406`: такого формата нет

А если попросить то, чего сервис не умеет?

```bash
curl -i -H "Accept: application/pdf" http://localhost:8080/takings
```

```
HTTP/1.1 406
Accept: text/csv;charset=UTF-8, application/json
Content-Length: 0
…
```

**`406 Not Acceptable`** — «в таком формате не отдам». Ни один метод
не вызван, а в заголовке `Accept` Spring сам перечислил, какие форматы
есть. Тело пустое.

Не путай с `415` из статьи 4. `415` — про то, что клиент прислал: такое
тело сервис не читает. `406` — про то, что клиент просит: так сервис
не ответит.

🔑 Адрес называет, о чём спрашивают, а `Accept` — в каком формате ответить.
Новый формат — ещё один метод с тем же адресом и своим `produces`.

---

## Часть 2. Файл

### Меню на печать

Лист для печати — обычный текст: заголовок и двенадцать строк. Собирает
его `MenuPrintController`:

```java
StringBuilder sheet = new StringBuilder("НАКОВАЛЬНЯ. МЕНЮ\n\n");
for (Item item : menu.all()) {
    sheet.append("%-10s %4d ₽\n".formatted(item.name(), item.price()));
}
```

`formatted` подставляет значения в образец: `%-10s` — строка шириной
десять знаков, прижатая влево, `%4d` — число шириной четыре. Цены встают
ровным столбцом.

Верни этот текст как есть, и браузер его покажет. Но Марта нажмёт
«Сохранить» и получит файл `print`: имя браузер берёт из адреса.

### `Content-Disposition`

Что делать с ответом и как назвать файл, говорит заголовок
**`Content-Disposition`**. Первое слово в нём — одно из двух:

* `inline` — показать прямо в окне;
* `attachment` — не показывать, а сразу сохранить.

После слова идёт имя файла. Меню нужно печатать, поэтому пусть
откроется:

```java
ContentDisposition file = ContentDisposition.inline()                         // показать в окне
        .filename("Меню Наковальни.txt", StandardCharsets.UTF_8)              // имя — в UTF-8
        .build();
return ResponseEntity.ok()
        .contentType(new MediaType("text", "plain", StandardCharsets.UTF_8))  // text/plain;charset=UTF-8
        .headers(headers -> headers.setContentDisposition(file))              // заголовок с именем
        .body(sheet.toString());
```

Заголовок собирает класс **`ContentDisposition`** из пакета
`org.springframework.http`, а `ResponseEntity` кладёт его в ответ.
Лямбда в `headers(…)` получает все заголовки ответа и дописывает к ним
свой.

```bash
curl -i http://localhost:8080/menu/print
```

```
HTTP/1.1 200
Content-Disposition: inline; filename="____ __________.txt";
  filename*=UTF-8''%D0%9C%D0%B5%D0%BD%D1%8E%20%D0%9D%D0%B0%D0%BA%D0%BE%D0%B2%D0%B0%D0%BB%D1%8C%D0%BD%D0%B8.txt
Content-Type: text/plain;charset=UTF-8
Content-Length: 344
…

НАКОВАЛЬНЯ. МЕНЮ

латте       250 ₽
капучино    220 ₽
…
```

Заголовок `Content-Disposition` приходит одной строкой, здесь он разбит,
а меню сокращено.

### Почему имён два

Русским буквам в заголовке не место (статья 3), поэтому имя едет дважды:

* `filename*` — настоящее имя: названа кодировка, а буквы записаны
  кодами, как в адресе. Его и берут нынешние браузеры;
* `filename` — запасное, для старых программ, которые `filename*`
  не понимают. Чего не записать латиницей, то заменено на `_`.

⚠️ Не собирай этот заголовок строкой. Напишешь
`.header("Content-Disposition", "attachment; filename=\"Меню.txt\"")` —
и клиент не получит его вовсе. Tomcat не отправляет заголовок с русскими
буквами: статус — `200`, тело на месте, а заголовка нет. То же случится
с `filename("Меню.txt")` без кодировки.

🔑 Тело говорит, что внутри, а заголовки — что с этим делать:
`Content-Type` называет формат, `Content-Disposition` — открыть
или сохранить и под каким именем.

---

## Часть 3. Спросить, не скачивая

### `HEAD`: только заголовки

Рядом с кнопкой «Меню» приложение хочет написать размер файла. Качать
ради этого сам файл незачем. Для такого вопроса в HTTP есть метод
**`HEAD`** — тот же `GET`, но без тела. У curl это флаг `-I`:

```bash
curl -I http://localhost:8080/menu/print
```

```
HTTP/1.1 200
Content-Disposition: inline; filename="____ __________.txt"; filename*=UTF-8''%D0%9C…
Content-Type: text/plain;charset=UTF-8
Content-Length: 344
…
```

Заголовки те же, что у `GET`, а тела нет. Писать для этого ничего
не пришлось: где есть `@GetMapping`, там Spring отвечает и на `HEAD`.

### `OPTIONS`: что здесь можно

Метод **`OPTIONS`** спрашивает, какие методы принимает адрес:

```bash
curl -i -X OPTIONS http://localhost:8080/orders/3
```

```
HTTP/1.1 200
Allow: PUT,DELETE,GET,HEAD,OPTIONS
…
```

Ответ — в заголовке `Allow`, том же, что приходит с `405` (статья 5).
Его Spring тоже собрал сам, по методам контроллера. Порядок в списке
ничего не значит. Чаще всего `OPTIONS` шлёт не человек, а браузер, когда
страница одного сайта обращается к другому. Об этом —
[статья 12 «Меню на чужом сайте»](https://hammerhall.io/ledger/spring/12-cors).

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему у отчёта один адрес и два метода, а не два адреса?
2. Что делает `produces`? По чему Spring выбирает метод, когда адрес
   один?
3. Почему в CSV кофейни разделитель — точка с запятой?
4. Зачем писать `charset=UTF-8`, если Boot ставит её сам?
5. Чем `406` отличается от `415`? Что полезного лежит в ответе `406`?
6. Чем `inline` отличается от `attachment`? Зачем в заголовке два имени
   файла?
7. Что получит клиент, если собрать `Content-Disposition` строкой
   с русским именем?
8. Чем `HEAD` отличается от `GET`? Где в ответе на `OPTIONS` список
   методов?

---

## Реши в кузнице

Задачи на то же самое — формат по `Accept`, таблица CSV, файл с именем,
методы адреса — в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0023`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0023) · по подписке;
* [`SupCode0018`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0018) · по подписке;
* [`StoCode0020`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0020) · по подписке;
* [`SupCode0016`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0016) · по подписке.

## Что дальше

[Статья 10б «Что ещё присылает клиент»](https://hammerhall.io/ledger/spring/10b-requests):
накладная поставщика файлом, размер стакана в cookie и меню на языке
гостя.

## Первоисточники

* [Spring Framework: Mapping Requests](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-requestmapping.html) —
  `produces`, а также `HEAD` и `OPTIONS`, на которые Spring отвечает сам;
* [Spring Framework: ResponseEntity](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/responseentity.html) —
  ответ с заголовками и файлом;
* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  `Accept`, `406`, `HEAD` и `OPTIONS`;
* [RFC 6266: Content-Disposition](https://www.rfc-editor.org/rfc/rfc6266.html) —
  `inline`, `attachment`, `filename` и `filename*`;
* [RFC 4180: CSV](https://www.rfc-editor.org/rfc/rfc4180.html) —
  как обычно устроен CSV и как прячут разделитель внутри ячейки.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 10а — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новые файлы идут
первыми: выручка `TakingsLine`, `Takings` и `TakingsController`, меню
для печати `MenuPrintController`. Остальные файлы — те же, что после
статьи 9б.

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
