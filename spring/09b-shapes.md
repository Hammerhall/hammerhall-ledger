# Один ответ — разные виды

> «Ручка всерьёз» · статья 9б · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–9а](https://hammerhall.io/ledger/spring/9a-lists):
> песочница `nakovalnya` отдаёт записи в JSON и принимает их телом
> запроса, а поле ты умеешь переименовать и спрятать.
>
> **Что будет.** Как писать в JSON своё слово вместо имени из Java.
> Как положить в один список напитки и десерты. Как одной записью
> ответить коротко и подробно. И как всё это прочитать обратно из тела.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем разные виды

Гость нажимает в меню на латте, и ничего не происходит: приложение
показывает только строчки, название и цену. Марта, хозяйка «Наковальни»,
хочет, чтобы открывалась карточка. У латте в ней объём и молоко на выбор,
у круассана — вес и «можно подогреть». А гость, который заказывает, пусть
сразу выберет, как ему сделать.

Одной записью `Item` тут не обойтись. У напитка и десерта разные поля.
В списке нужна половина карточки, а в открытой карточке — вся. Молоко
в коде удобно держать перечислением, но слово `OAT` гостю не покажешь.
В статье — три приёма Jackson, по одному на каждую из этих бед.

---

## Часть 1. Своё слово

### Перечисление в JSON

Молоко бывает трёх видов, и это перечисление. Карточка напитка несёт
список: какое молоко можно попросить.

```java
public enum Milk { COW, OAT, COCONUT }            // обычное, овсяное, кокосовое
```

Перечисление Jackson пишет именем (статья 2), и телефон получит вот что:

```
"milk":["COW","OAT","COCONUT"]
```

Гость такого не прочитает, и переводить имена в русские слова придётся
самому приложению. К тому же имя константы — дело кода. Переименуешь
`COW` в `REGULAR` — и договор с приложением сломан.

### `@JsonValue`

Пусть у константы будет своё слово, и в JSON уходит оно:

```java
public enum Milk {
    COW("обычное"),                               // константа и её слово
    OAT("овсяное"),
    COCONUT("кокосовое");

    private final String word;

    Milk(String word) {                           // конструктор: его зовёт каждая константа
        this.word = word;
    }

    @JsonValue                                    // в JSON вместо имени — это значение
    public String word() {
        return word;
    }
    …
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Новых классов одиннадцать. Возьми их оттуда
сразу все, дальше разберём по частям.

У констант перечисления могут быть поля и методы, как у обычного класса.
**`@JsonValue`** над методом говорит Jackson: этот объект в JSON — одно
значение, вот оно. Теперь в ответе слова:

```
"milk":["обычное","овсяное","кокосовое"]
```

Имена констант снова принадлежат только коду. И слово живёт в одном
месте: оно пригодится самому сервису в части 4.

---

## Часть 2. Напиток или десерт

### Два вида в одном списке

Карточек два вида, и поля у них разные:

```java
public record DrinkCard(String name, int price, int volume, List<Milk> milk) …     // объём в мл, молоко
public record DessertCard(String name, int price, int weight, boolean warm) …      // вес в г, подогреть ли
```

Чтобы положить их в один список, нужен общий тип. Это интерфейс:

```java
public sealed interface ItemCard permits DrinkCard, DessertCard {   // карточка — одна из двух
    String name();                                                  // название есть у обеих
}
```

**`sealed`** — «закрытый»: после `permits` перечислены все, кому можно
быть карточкой, третьего вида нет. Обе записи дописывают
`implements ItemCard`, а служба `MenuCards` хранит их одним списком
`List<ItemCard>`.

Отдай такой список как есть — и латте с круассаном придут так:

```
{"name":"латте","price":250,"volume":300,"milk":["обычное","овсяное","кокосовое"]}
{"name":"круассан","price":180,"weight":70,"warm":true}
```

Что из этого напиток? Придётся гадать: есть `volume` — значит, напиток.
Но завтра у десерта тоже появится объём, и догадка сломается.

### `@JsonTypeInfo`

Вид карточки надо назвать прямо. Это делают две аннотации:

```java
@JsonTypeInfo(use = JsonTypeInfo.Id.NAME, property = "kind")        // вид — словом, в поле kind
public sealed interface ItemCard permits DrinkCard, DessertCard { … }

@JsonTypeName("drink")                                              // слово этого вида
public record DrinkCard(…) implements ItemCard { }

@JsonTypeName("dessert")
public record DessertCard(…) implements ItemCard { }
```

```
{"kind":"drink","name":"латте","price":250,"volume":300,"milk":["обычное","овсяное","кокосовое"]}
{"kind":"dessert","name":"круассан","price":180,"weight":70,"warm":true}
```

* **`@JsonTypeInfo`** ставят над общим типом. `Id.NAME` — вид называют
  словом, `property` — в каком поле;
* **`@JsonTypeName`** — слово для своей записи.

Самого поля `kind` в записях нет: его добавляет Jackson. Приложение
сначала читает `kind`, а потом рисует нужный экран.

Кто может быть карточкой, Jackson 3 узнал из `permits`. В чужом коде
чаще встретишь список над общим типом: `@JsonSubTypes` и в нём пары
«класс — слово». Он нужен, когда интерфейс не `sealed`; делает
то же самое.

🔴 В интернете ты увидишь `use = JsonTypeInfo.Id.CLASS`. Тогда в `kind`
уходит имя класса Java: `"example.nakovalnya.DrinkCard"`. Клиенту видно,
как устроен сервис, а переименование класса ломает договор. Хуже, когда
такой JSON приходит в теле запроса: какой класс создать, решает тот, кто
его прислал. На этом ломали настоящие сервисы. Вид называют словом.

---

## Часть 3. Коротко и подробно

### Одна запись, два ответа

Теперь адресов два. `GET /menu/cards` — список, в нём хватит названия
и цены. `GET /menu/cards/латте` — открытая карточка, в ней всё. Можно
завести короткую запись и подробную. Но напиток и десерт — уже две
записи, и стало бы их четыре, наполовину одинаковых.

Второй путь — одна запись, а у каждого поля пометка, в каком виде ответа
оно нужно. **Вид ответа** (view) — это пустой интерфейс, просто метка:

```java
public interface CardView {
    interface Short { }                    // коротко: для списка
    interface Full extends Short { }       // подробно: всё из короткого и ещё
}
```

**`@JsonView`** ставят дважды: у поля и у метода контроллера.

```java
@JsonTypeName("drink")
public record DrinkCard(@JsonView(CardView.Short.class) String name,        // есть в обоих видах
                        @JsonView(CardView.Short.class) int price,
                        @JsonView(CardView.Full.class) int volume,          // только в подробном
                        @JsonView(CardView.Full.class) List<Milk> milk) implements ItemCard {
}
```

```java
@GetMapping                                          // GET /menu/cards
@JsonView(CardView.Short.class)                      // ответить коротко
public List<ItemCard> all() {
    return cards.all();
}

@GetMapping("/{name}")                               // GET /menu/cards/{name}
@JsonView(CardView.Full.class)                       // ответить подробно
public ItemCard card(@PathVariable("name") String name) {
    return cards.card(name);
}
```

Контроллер отдаёт те же объекты, а лишнее для этого вида ответа Jackson
пропускает. Перезапусти сервис и спроси оба адреса:

```bash
curl http://localhost:8080/menu/cards
curl http://localhost:8080/menu/cards/латте
```

```
[{"kind":"drink","name":"латте","price":250},{"kind":"drink","name":"капучино","price":220},
{"kind":"dessert","name":"круассан","price":180},{"kind":"dessert","name":"чизкейк","price":320}]
```

```
{"kind":"drink","name":"латте","price":250,"volume":300,"milk":["обычное","овсяное","кокосовое"]}
```

Тело приходит одной строкой, длинные здесь разбиты. Карточки пока есть
у четырёх позиций из двенадцати. `Full` наследует `Short`, поэтому
в подробный ответ попали и поля короткого. А `kind` — не поле записи,
и `@JsonView` его не касается.

⚠️ Поле без `@JsonView` в такой ответ не попадёт вовсе — ни в короткий,
ни в подробный. Забудешь пометить `name` — карточка молча придёт без
названия. Пометил одно поле — помечай все.

### Вид ответа или своя запись

`@JsonView` хороша, когда ответы отличаются только набором полей.
Отличаются имена полей или само устройство — нужна своя запись, как
`BookRow` в статье 9а. И цена у `@JsonView` есть: чтобы понять, что
уходит по адресу, надо смотреть сразу и в контроллер, и в запись.

🔑 Запись описывает данные, а аннотации Jackson — как они выглядят
в JSON: каким словом, с каким `kind`, с какими полями. Код Java при этом
не меняется.

---

## Часть 4. То же самое в теле запроса

### Выбор гостя

Гость открыл карточку и выбирает, как ему сделать. Для латте это молоко
и «с собой», для круассана — подогреть ли. Бариста увидит выбор словами,
подписью на стакане. Тело опять двух видов:

```java
@JsonTypeInfo(use = JsonTypeInfo.Id.NAME, property = "kind")
public sealed interface GuestChoice permits DrinkChoice, DessertChoice {
    String words();                                                 // тот же выбор словами
}
```

`DrinkChoice(Milk milk, boolean toGo)` и `DessertChoice(boolean warm)`
помечены теми же словами, `drink` и `dessert`. Принимает их один метод:

```java
@PostMapping("/{name}/label")                        // POST /menu/cards/{name}/label
public CupLabel label(@PathVariable("name") String name, @RequestBody GuestChoice choice) {
    return new CupLabel(cards.card(name).name() + ": " + choice.words());
}
```

Параметр — интерфейс, а создать надо запись. Какую, Jackson узнаёт
из `kind`:

```bash
curl -H "Content-Type: application/json" -d "@oat.json" http://localhost:8080/menu/cards/латте/label
curl -H "Content-Type: application/json" -d "@warm.json" http://localhost:8080/menu/cards/круассан/label
```

В `oat.json` лежит `{"kind":"drink","milk":"овсяное","toGo":true}`,
в `warm.json` — `{"kind":"dessert","warm":true}`. Файлы — в «Примере
целиком».

```
{"text":"латте: овсяное молоко, с собой"}
{"text":"круассан: подогреть"}
```

В методе нет ни одного `if` о том, напиток это или десерт. У каждой
записи свой `words()`, и вызовется тот, чья запись пришла. Подпись
сервис только составляет и ничего не заводит, поэтому статус — `200`,
а не `201`. Подходит ли выбор к позиции, песочница не проверяет.

### `@JsonCreator`: прочитать по-своему

Чтобы прочитать «овсяное» обратно в `Milk.OAT`, хватило бы и одной
`@JsonValue`: у перечисления она работает в обе стороны. Но слово тогда
должно совпасть точно. Пришлёт телефон «Овсяное» с большой буквы —
и получит `400`, как за любое тело, которое не разобрать (статья 4).

Как из слова получить константу, можно решить самому:

```java
@JsonCreator                                         // так Jackson получает Milk из JSON
public static Milk of(String word) {
    for (Milk milk : values()) {                     // все константы по очереди
        if (milk.word.equalsIgnoreCase(word)) {      // большая буква или маленькая — не важно
            return milk;
        }
    }
    throw new IllegalArgumentException("Молока «" + word + "» нет");
}
```

**`@JsonCreator`** — метод, которым Jackson создаёт объект при чтении.
`@JsonValue` пишет, `@JsonCreator` читает, и вместе они — договор
об одном значении. Поменяй слово в `oat.json` и проверь: «Овсяное»
проходит, а на «козье» по-прежнему придёт `400`. Причина, наш текст,
будет в логе:

```
WARN … HttpMessageNotReadableException: JSON parse error: Cannot construct instance of
`example.nakovalnya.Milk`, problem: Молока «козье» нет]
```

Строка здесь сокращена и разбита.

🔑 Слово для JSON и правило, как его читать, живут в самом типе. Ни один
контроллер о них не знает, а тела новых адресов получат их даром.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Чем плохо отдавать приложению имена констант? Что меняет
   `@JsonValue`?
2. Зачем в карточке поле `kind`, если вид можно угадать по другим полям?
   Откуда оно берётся?
3. Что значит `sealed` и чем это помогло Jackson? Когда нужен
   `@JsonSubTypes`?
4. Чем опасен `Id.CLASS` в ответе и чем — в теле запроса?
5. Почему `Full` наследует `Short`? Что будет с полем, которое забыли
   пометить?
6. Когда хватит `@JsonView`, а когда нужна своя запись ответа?
7. Как метод с параметром-интерфейсом получает готовую запись?
8. Что делает `@JsonCreator` и чем он дополняет `@JsonValue`?

---

## Реши в кузнице

Задачи на то же самое — состав полей ответа и тело разных видов —
в кузнице Spring Web Forge на платформе Hammerhall:

* [`AucCode0014`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0014) · по подписке;
* [`AirCode0010`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0010) · по подписке;
* [`StoCode0023`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0023) · по подписке.

## Что дальше

[Статья 10а «Не только JSON»](https://hammerhall.io/ledger/spring/10a-formats):
выручка дня таблицей для бухгалтера и меню файлом для печати — один
адрес, разные форматы.

## Первоисточники

* [Spring Framework: Jackson JSON](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/jackson.html) —
  `@JsonView` над методом контроллера;
* [Jackson Annotations](https://github.com/FasterXML/jackson-annotations/wiki/Jackson-Annotations) —
  все аннотации, среди них `@JsonValue`, `@JsonCreator` и `@JsonTypeInfo`;
* [Jackson Release 3.0](https://github.com/FasterXML/jackson/wiki/Jackson-Release-3.0) —
  что изменилось в Jackson 3;
* [Java: Sealed Classes](https://docs.oracle.com/en/java/javase/25/language/sealed-classes-and-interfaces.html) —
  закрытые интерфейсы и `permits`.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 9б — это её полное
состояние. `pom.xml` — тот же, что после статьи 7. Новые файлы идут
первыми: молоко `Milk`, карточки `CardView`, `ItemCard`, `DrinkCard`,
`DessertCard` и служба `MenuCards`, выбор гостя `GuestChoice`,
`DrinkChoice`, `DessertChoice` и `CupLabel`, контроллер
`MenuCardController`. Файлы `oat.json` и `warm.json` положи рядом
с `pom.xml`. Остальные файлы — те же, что после статьи 9а.

`oat.json`:

```json
{"kind":"drink","milk":"овсяное","toGo":true}
```

`warm.json`:

```json
{"kind":"dessert","warm":true}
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
// src/main/java/example/nakovalnya/CupLabel.java
package example.nakovalnya;

/** Подпись на стакан или тарелку. */
public record CupLabel(String text) {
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
