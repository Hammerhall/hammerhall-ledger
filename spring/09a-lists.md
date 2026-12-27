# Длинный список

> «Ручка всерьёз» · статья 9а · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–8](https://hammerhall.io/ledger/spring/8-errors):
> песочница `nakovalnya` читает параметры запроса, проверяет их
> и отказывает одним языком — ProblemDetail.
>
> **Что будет.** Как отдать длинный список страницами и где поставить
> предел. Как отобрать строки по необязательным условиям. Как дать
> клиенту выбрать порядок и не принять лишнего.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем страницы

Вечером Марта, хозяйка «Наковальни», сверяет с телефона книгу дня: кто
заказал и на какую сумму. Заказы за день сервис уже отдаёт — это
`GET /orders?day=…` из статьи 3. Сегодня их десять, и ответ весит
1064 байта. В предновогоднюю субботу заказов будет двести. Ответ
вырастет в двадцать раз, а на экран телефона поместится от силы десяток
строк.

Да и нужны Марте не все. Сначала она смотрит крупные заказы, потом
спрашивает про одного гостя. Значит, сервис должен отдавать список
кусками, отбирать в нём нужное и ставить в том порядке, в каком просят.

В статье — новый адрес `GET /book`, книга дня. Адрес `/orders`
не трогаем: его массив уже читает приложение гостей.

---

## Часть 1. Страница

### Строка книги

В заказе лежат все его позиции, а книге нужны номер, гость и сумма.
Поэтому у её строки своя запись:

```java
public record BookRow(int number, String guest, int total) {   // номер заказа, гость, сумма

    static BookRow of(Order order) {                           // строка книги из заказа
        return new BookRow(order.number(), order.guest(), order.total());
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Новых файлов шесть. Возьми их оттуда сразу
все, а дальше разберём их по частям.

`Order` описывает заказ так, как его хранит стойка. `BookRow` описывает
то, что уходит Марте. Появится у заказа новое поле — в книгу оно само
не попадёт: в ответе только то, что перечислено в `BookRow`. А суммы
в JSON заказа не было (статья 2), здесь же она — обычное поле.

### Конверт

**Страница** (page) — кусок списка, столько-то строк подряд. Одних строк
телефону мало. Ему нужно написать «страница 1 из 3», а Марте — сколько
всего заказов и на какую сумму. В массив этого не положишь, и строки
кладут в объект рядом с итогами. Такую обёртку называют **конвертом**
(envelope):

```java
public record BookPage(List<BookRow> orders,   // строки этой страницы
                       int page,               // номер страницы
                       int pages,              // сколько всего страниц
                       int found,              // сколько заказов нашлось
                       int sum) {              // на какую сумму они все
}
```

`found` и `sum` считают по всем заказам, что нашлись, а не по строкам
одной страницы. Иначе вместо выручки за день Марта увидит выручку
за один экран.

💡 Единого вида у конверта нет. У одного сервиса поля называются
`items` и `total`, у другого итоги едут заголовками, как `X-Total`
в статье 3. Вид — договор с клиентом, и у книги он такой.

### Номер и размер

Какую страницу отдать, говорят два параметра:

```java
@GetMapping("/book")
public BookPage book(…
        @RequestParam(name = "page", defaultValue = "1") int page,      // какая страница, с первой
        @RequestParam(name = "size", defaultValue = "4") int size) {    // сколько на ней строк
```

У обоих есть умолчание: `GET /book` без параметров — первая страница
из четырёх строк. Четыре — чтобы страницы было видно и на десяти
заказах; в жизни взяли бы двадцать. Страницы считаем с единицы, как их
видит человек. Многие сервисы считают с нуля, и это тоже договор.

Страницу отрезает служба `DayBook` — книга дня. `found` здесь — список
заказов, что нашлись:

```java
int from = Math.min((page - 1) * size, found.size());     // сколько строк пропустить
int to = Math.min(from + size, found.size());             // на какой строке остановиться
List<BookRow> rows = new ArrayList<>();
for (Order order : found.subList(from, to)) {             // кусок списка: с from до to
    rows.add(BookRow.of(order));
}
return new BookPage(rows, page, Math.ceilDiv(found.size(), size), found.size(), sum);
```

* перед третьей страницей стоят две по четыре строки. Их и пропускаем:
  (3 − 1) × 4 = 8;
* `Math.min` держит обе границы внутри списка. На третьей странице
  строк две, а не четыре. А девятой нет вовсе, и кусок выйдет пустым.
  Без `Math.min` метод `subList` бросил бы исключение, а сервис
  ответил бы `500`;
* `Math.ceilDiv` делит с округлением вверх: десять заказов по четыре —
  три страницы.

Перезапусти сервис и спроси третью страницу:

```bash
curl "http://localhost:8080/book?page=3"
```

```
{"orders":[{"number":9,"guest":"Борис","total":660},{"number":10,"guest":"Жанна","total":200}],
"page":3,"pages":3,"found":10,"sum":4490}
```

Сервис шлёт тело одной строкой, длинные тела здесь разбиты. А на девятую
страницу придёт `200` и пустой список:

```
{"orders":[],"page":9,"pages":3,"found":10,"sum":4490}
```

Это не ошибка. Спросили правильно, строк там просто нет, как и заказов
за 18 декабря в статье 3.

### Предел

Приложение может прислать и `?size=1000000`. Без предела такой запрос
снова вытянул бы всё, и страницы ничего бы не дали. А `?page=0` просит
пропустить минус четыре строки и получил бы `500`. Правила для
параметров ты знаешь из статьи 7. Они стоят прямо перед параметром:

```java
        @RequestParam(name = "page", defaultValue = "1") @Positive @Max(1000) int page,
        @RequestParam(name = "size", defaultValue = "4") @Positive @Max(20) int size) {
```

`@Max(20)` — число не больше 20. Эта аннотация лежит там же, где
`@Positive`, в `jakarta.validation.constraints`. Предел есть и у номера:
тысячи страниц за один день не бывает.

```bash
curl -i "http://localhost:8080/book?size=1000"
```

```
HTTP/1.1 400
Content-Type: application/json
…

{"timestamp":"2026-12-25T22:03:05.830Z","status":400,"error":"Bad Request","path":"/book"}
```

Отказал сам Spring, а тело собрал Boot, как на `?qty=0` в статье 7.

Можно не отказывать, а взять предел. Тогда ответ обязан сказать,
сколько строк на странице на самом деле. Иначе приложение попросит
тысячу строк, получит двадцать и решит, что заказов больше нет. Отказ
проще: ошибку видно сразу.

🔑 У длинного списка всегда есть умолчание и предел. Кто ничего
не сказал, получит первую страницу, а не весь список.

---

## Часть 2. Отбор

### Условие, которого может не быть

Марта спрашивает: какие заказы сегодня на 500 ₽ и больше? Потом: что
брала Вера? Потом — и то и другое сразу. Каждое условие необязательно,
и сочетаться они могут как угодно:

```java
public BookPage book(@RequestParam(name = "guest", required = false) String guest,
                     @RequestParam(name = "minTotal", required = false) Integer minTotal,
                     …
```

Нет параметра — в метод придёт `null` (статья 3), поэтому сумма здесь
`Integer`, а не `int`. Условия собраны в одну запись `BookQuery`,
и она сама отвечает, подходит ли заказ:

```java
boolean fits(Order order) {
    if (guest != null && !order.guest().equals(guest)) {        // гость задан, а заказ не его
        return false;
    }
    if (minTotal != null && order.total() < minTotal) {         // граница задана, а сумма меньше
        return false;
    }
    if (items != null && !names(order).containsAll(items)) {    // об этом условии — ниже
        return false;
    }
    return true;                                                // ни одно условие не против
}
```

Каждое условие начинается с `!= null`: его не задали — оно молчит.
Условий три, сочетаний из них восемь, а `if` по-прежнему три. Писать
отдельный метод на каждое сочетание не нужно.

```bash
curl "http://localhost:8080/book?minTotal=500"
```

```
{"orders":[{"number":4,"guest":"Глеб","total":820},{"number":6,"guest":"Дина","total":650},
{"number":8,"guest":"Вера","total":890},{"number":9,"guest":"Борис","total":660}],
"page":1,"pages":1,"found":4,"sum":3020}
```

### Параметр, который повторяют

Марта задумала пару «латте и чизкейк» со скидкой. Берут ли их вместе
и без неё? Один и тот же параметр в адресе можно повторить:
`?item=латте&item=чизкейк`. Принимает его список:

```java
                     @RequestParam(name = "item", required = false) List<String> items,
```

`names(order)` в условии выше — названия позиций заказа, а `containsAll`
проверяет, что среди них есть все названные.

```bash
curl -G --data-urlencode "item=латте" --data-urlencode "item=чизкейк" http://localhost:8080/book
```

```
{"orders":[{"number":4,"guest":"Глеб","total":820},{"number":8,"guest":"Вера","total":890}],
"page":1,"pages":1,"found":2,"sum":1710}
```

Два заказа из десяти. Что значит повтор — «все сразу» или «хотя бы
один», — Spring не знает. Он только собрал значения в список. Смысл
задаёт твой код, и его записывают в договор.

### Сначала отобрать, потом отрезать

Порядок шагов в `DayBook` важен: отобрать заказы, посчитать итоги,
расставить по порядку и только потом отрезать страницу. Отрежь её
первой, а в ней ищи заказы Веры, — и ответ будет такой:

```
{"orders":[{"number":3,"guest":"Вера","total":220}],"page":1,"pages":1,"found":1,"sum":220}
```

Статус — `200`, в логе тихо. А заказ 8 на 890 ₽ пропал: он лежит
на второй странице, и отбор до него не дошёл. Такую ошибку легко
не заметить на трёх заказах и трудно найти на трёхстах.

---

## Часть 3. Порядок

### Слово из перечисления

Крупные заказы Марта хочет видеть сверху. Порядков у книги три, и это
перечисление:

```java
public enum BookSort {
    NUMBER, BIGGEST, GUEST        // по номеру, сначала большие, по имени гостя
}
```

Параметр метода — сразу `BookSort`:

```java
                     @RequestParam(name = "sort", defaultValue = "NUMBER") BookSort sort,
```

Текст из адреса Spring переводит в число и в дату, а здесь — в слово
перечисления с тем же именем. Правило сравнения для каждого слова
выбирает `DayBook`:

```java
private static Comparator<Order> rule(BookSort sort) {
    return switch (sort) {
        case NUMBER -> Comparator.comparingInt(Order::number);             // меньший номер раньше
        case BIGGEST -> Comparator.comparingInt(Order::total).reversed();  // большая сумма раньше
        case GUEST -> Comparator.comparing(Order::guest);                  // по алфавиту
    };
}
```

* **`Comparator`** — правило, по которому сравнивают два объекта.
  `comparingInt` строит его по числу, `comparing` — по строке
  или другому значению, `reversed()` переворачивает;
* `Order::total` — **ссылка на метод**: «возьми у заказа `total()`».
  Короткая запись лямбды `order -> order.total()` из статьи 5;
* `switch` здесь возвращает значение и требует ветку на каждое слово
  перечисления. Добавишь четвёртый порядок и забудешь о правиле —
  проект не соберётся.

Дальше одна строка: `found.sort(rule(sort))`. У одного гостя заказы
останутся по номеру: равные элементы `sort` не переставляет.

```bash
curl "http://localhost:8080/book?sort=BIGGEST"
```

```
{"orders":[{"number":8,"guest":"Вера","total":890},{"number":4,"guest":"Глеб","total":820},
{"number":9,"guest":"Борис","total":660},{"number":6,"guest":"Дина","total":650}],
"page":1,"pages":3,"found":10,"sum":4490}
```

### Чужое слово

А на `?sort=price` придёт `400`. Слова `price` в `BookSort` нет, и метод
не вызывается. Причина — в логе:

```
WARN … Resolved [org.springframework.web.method.annotation.MethodArgumentTypeMismatchException:
Method parameter 'sort': Failed to convert value of type 'java.lang.String'
to required type 'example.nakovalnya.BookSort'; …]
```

В логе это одна строка, здесь она разбита и сокращена.

Почему не принять имя любого поля и не сортировать по нему? Тогда имена
полей внутри сервиса станут частью договора: переименуешь поле — сломаешь
клиентов. Клиент сможет попросить порядок и по полю, которого в ответе
нет, и по этому порядку догадаться о его значениях. Перечисление —
**белый список**: порядок бывает только такой, какой в нём назван.

⚠️ Слово сверяется точно, вместе с большими буквами: `?sort=biggest` —
тоже `400`. Как принимать в адресе свои слова —
в [статье 11 «Свои типы в адресе и в теле»](https://hammerhall.io/ledger/spring/11-types).

⚠️ Ошибка в самом имени параметра молчит. На `?srot=BIGGEST` придёт `200`
и обычный порядок: о параметре, которого метод не ждёт, Spring
не сообщает. Странный ответ со статусом `200` — первым делом сверь имена
в адресе.

### Всё вместе

Самый крупный заказ Веры — это отбор, порядок и размер в одном запросе:

```bash
curl -G --data-urlencode "guest=Вера" -d "sort=BIGGEST" -d "size=1" http://localhost:8080/book
```

```
{"orders":[{"number":8,"guest":"Вера","total":890}],"page":1,"pages":2,"found":2,"sum":1110}
```

Флаг `-G` велит curl положить в адрес и то, что задано через `-d`. Нашлось
два заказа на 1110 ₽, на странице — один. Нового кода для такого
вопроса не понадобилось.

🔑 Отобрать, посчитать, расставить, отрезать — всегда в этом порядке.
Клиент просит словами, которые назвал сервис: чего не сказал, для того
есть умолчание, а чужое значение получит `400`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Зачем книге своя запись `BookRow`, если есть `Order`?
2. Почему строки страницы кладут в конверт, а не отдают массивом?
   По каким заказам считают `found` и `sum`?
3. Сколько строк пропустить перед пятой страницей, если на странице
   десять? Что ответит книга на страницу, которой нет, и почему это
   не ошибка?
4. Зачем предел у `size`? Чем плохо взять предел и не сказать об этом
   в ответе?
5. Как `BookQuery` обходится тремя `if` на восемь сочетаний условий?
   Почему `minTotal` — `Integer`?
6. Что придёт в метод на `?item=латте&item=чизкейк`? Кто решает, нужны
   оба или хватит одного?
7. Что увидит Марта, если сначала отрезать страницу, а потом отбирать?
   Почему такую ошибку трудно заметить?
8. Чем перечисление лучше имени любого поля в `sort`?

---

## Реши в кузнице

Задачи на то же самое — страницы, предел, необязательные условия
и порядок по договору — в кузнице Spring Web Forge на платформе
Hammerhall:

* [`StoCode0016`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0016) · по подписке;
* [`StoCode0017`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0017) · по подписке;
* [`AucCode0019`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0019) · по подписке;
* [`SupCode0012`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0012) · по подписке.

## Что дальше

[Статья 9б «Один ответ — разные виды»](https://hammerhall.io/ledger/spring/9b-shapes):
карточка позиции коротко и подробно, молоко русским словом вместо имени
из Java, напиток и десерт в одном списке.

## Первоисточники

* [Spring Framework: @RequestParam](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/requestparam.html) —
  умолчания, необязательные параметры и параметры списком;
* [Spring Framework: Type Conversion](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/typeconversion.html) —
  как текст из адреса становится числом, датой и словом перечисления;
* [Spring Framework: Validation](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-validation.html) —
  правила перед параметрами метода;
* [Java: Comparator](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Comparator.html) —
  как строить правила сравнения и сочетать их.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 9а — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новых файлов шесть,
они идут первыми: `BookRow`, `BookPage`, `BookSort`, `BookQuery`, `DayBook`
и `DayBookController`. Остальные файлы — те же, что после статьи 8.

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
// src/main/java/example/nakovalnya/BookPage.java
package example.nakovalnya;

import java.util.List;

/** Страница книги: её строки, номер, сколько всего страниц, сколько заказов нашлось и на какую сумму. */
public record BookPage(List<BookRow> orders, int page, int pages, int found, int sum) {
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
// src/main/java/example/nakovalnya/Guest.java
package example.nakovalnya;

import com.fasterxml.jackson.annotation.JsonIgnore;

/** Гость: имя, номер карты, скидка по карте в процентах. */
public record Guest(String name, @JsonIgnore String card, int discount) {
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

`zoya.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250,"qty":1},{"name":"круассан","price":180,"qty":1}]}
```
