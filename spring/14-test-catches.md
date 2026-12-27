# Тест, который ловит поломку

> «Ручка всерьёз» · статья 14 · читать минут 15
>
> **Для кого.** Ты прочитал [статьи 0–13б](https://hammerhall.io/ledger/spring/13b-supplier-fails):
> песочница `nakovalnya` посылает поставщику заявку на молоко, а тест
> с `@WebMvcTest` и заглушкой ты писал в статье 6.
>
> **Что будет.** Как узнать, чего стоит зелёный тест. Какие случаи
> проверить у одного адреса. Как проверить то, чего случиться
> не должно.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем ломать свой код

В четверг в семь утра у двери кофейни стояли двести коробок овсяного.
Бариста заказывал двадцать, но лишний раз задел ноль. Марта, хозяйка
«Наковальни», платит за всё: заявку отправила кофейня, и поставщик её
выполнил.

Предел в двадцать коробок в сервисе был (статья 13а). В среду ты наводил
порядок в `MilkNeed`, и аннотация `@Max` потерялась. Перед выпуском ты
прогнал тесты, и все были зелёными.

Значит, тесты смотрели не туда. В статье напишем для заявки такие, что
заметят и эту поломку, и ещё четыре. А проверим их так: сломаем код
нарочно и посмотрим, кто покраснеет.

---

## Часть 1. Зелёный и бесполезный

### Тест, который был

Вот единственный тест, который сторожил адрес заявки. Это срез из статьи 6,
вместо поставщика — заглушка:

```java
// фрагмент: прежний тест
@Test
void milkIsOrdered() {
    when(supplier.request("oat", 2)).thenReturn(new MilkTicket("M-318", "07:30"));

    assertThat(mvc.post().uri("/milk/requests")
            .contentType(MediaType.APPLICATION_JSON)
            .content("""
                    {"code": "oat", "boxes": 2}"""))
            .hasStatusOk();                                 // пришёл 200 — и ладно
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи. Новый файл там один, `MilkControllerTest`.
Прежнего теста в нём нет: чтобы повторить опыт, допиши его туда сам.

Убери из `MilkNeed` аннотацию `@Max` вместе с её скобками, а `int boxes`
оставь. Запусти этот тест. Он зелёный. Тест просит две коробки, а они
проходят и с пределом, и без него. О пределе он ничего не знает.

### Сломай сильнее

Верни `@Max` и испорти контроллер. Пусть он всегда заказывает одну
коробку, сколько ни попроси:

```java
// фрагмент: поломка нарочно
return supplier.request(need.code(), 1);
```

Тест снова зелёный, хотя просили две. Заглушка научена отвечать
на `request("oat", 2)`. На чужой вопрос она вернула `null`, контроллер
отдал пустое тело, а статус у пустого тела — те же `200`. Тест
посмотрел только на статус.

Такой тест похож на пожарный датчик без батарейки. Он висит на месте,
молчит, и все спокойны.

🔑 Зелёный тест сам по себе ничего не доказал. Сломай то, что он
сторожит, — он обязан покраснеть. Потом верни код и убедись, что тест
снова зелёный.

Подробно о пустых тестах — в статье
[«Тест, который ничего не проверяет»](https://hammerhall.io/ledger/testing/5-test-that-checks-nothing)
серии «От красного к зелёному».

---

## Часть 2. Какие случаи проверить

### Сначала договор

Случаи не придумывают за клавиатурой, их выписывают из договора. Что
обещает `POST /milk/requests`:

| что прислал планшет | ответ | что с заявкой |
|---|---|---|
| молоко выбрано, коробок от 1 до 20 | `200`, номер и время машины | ушла поставщику как есть |
| коробок меньше или больше | `400` | не ушла |
| молоко не выбрано | `400` | не ушла |
| всё верно, но с поставщиком не вышло | `502`, причина в `detail` | — |

Каждая строка — хотя бы один тест. Прежний тест проверял из всей таблицы
одно число, `200` в первой строке.

Запрос во всех тестах один, меняются только код и число. Его выносят
в метод класса:

```java
private MvcTestResult ask(String code, int boxes) {         // заявка с планшета
    return mvc.post().uri("/milk/requests")
            .contentType(MediaType.APPLICATION_JSON)
            .content("""
                    {"code": "%s", "boxes": %d}""".formatted(code, boxes))   // подставить код и число
            .exchange();                                    // отправить и вернуть ответ
}
```

`formatted` (статья 10а) ставит код на место `%s`, а число — на место
`%d`. **`MvcTestResult`** — ответ, который ещё предстоит проверить. Его
отдают в `assertThat`, как раньше отдавали сам запрос.

### Ответ — целиком

Первая строка договора. Проверяем не только статус, а всё, что обещано:

```java
@Test
void ticketComesFromSupplier() {
    when(supplier.request("oat", 2)).thenReturn(TICKET);    // TICKET — заявка M-318 на 07:30

    assertThat(ask("oat", 2))
            .hasStatusOk()
            .bodyJson().isStrictlyEqualTo("""
                    {"number": "M-318", "arrives": "07:30"}""");
}
```

Теперь тест сторожит и то, что ушло поставщику. Заглушка ответит, только
если её спросят ровно о двух коробках `oat`. Проверь это поломкой:
контроллер снова заказывает одну коробку.

```
[ERROR] Errors:
[ERROR]   MilkControllerTest.ticketComesFromSupplier:45 » IllegalState org.json.JSONException:
Unparsable JSON string:
```

После двоеточия пусто: в теле ответа не было ни знака, и разбирать
нечего. Вместе с ним упадут ещё два новых теста, о них — в части 4. Верни
`need.boxes()`, и все снова зелёные.

⚠️ В задачах кузни сверка JSON целиком не работает: библиотеки для неё там
нет, и `isStrictlyEqualTo` бросит `No JSON assertion library found`.
Проверяй в них поля по одному, через `extractingPath`.

### Границы

Правило «от 1 до 20» ломается по краям. Кто-то напишет «меньше 20»
вместо «не больше 20», и двадцатая коробка станет запретной. Тест
на две коробки этого не увидит, и тест на двести — тоже. Поэтому берут
числа у самой **границы**, с обеих сторон: последнее, которое можно,
и первое, которое нельзя.

Проверка для них одна, числа разные. Такой тест пишут один раз:

```java
@ParameterizedTest                                          // один тест — несколько прогонов
@ValueSource(ints = {1, 20})                                // по прогону на каждое число
void edgeBoxesAreOrdered(int boxes) {
    when(supplier.request("oat", boxes)).thenReturn(TICKET);

    assertThat(ask("oat", boxes))
            .hasStatusOk()
            .bodyJson().extractingPath("$.number").isEqualTo("M-318");
}
```

**`@ParameterizedTest`** стоит вместо `@Test` и запускает метод несколько
раз. Числа из **`@ValueSource`** приходят в его параметр. JUnit считает
каждый прогон отдельным тестом. Упадёт только двадцатка — в отчёте будет
отмечен второй прогон: `edgeBoxesAreOrdered(int)[2]`.

Почему границ достаточно и как находить их в других правилах — в статье
[«Какие случаи проверять»](https://hammerhall.io/ledger/testing/4-which-cases)
серии «От красного к зелёному».

### Отказ поставщика

Последняя строка договора. Заглушка бросает исключение, как в статье 6:

```java
@Test
void refusalReachesBarista() {
    when(supplier.request("oat", 2)).thenThrow(new SupplierFailure("Поставщик сейчас закрыт"));

    assertThat(ask("oat", 2))
            .hasStatus(HttpStatus.BAD_GATEWAY)                              // 502
            .hasContentType(MediaType.APPLICATION_PROBLEM_JSON)             // заголовок Content-Type
            .bodyJson().extractingPath("$.detail").isEqualTo("Поставщик сейчас закрыт");
}
```

Срез поднимает и `CafeErrors` (статья 8), поэтому тест проходит весь путь
от исключения до ответа. Заголовок здесь тоже часть договора: по нему
планшет узнаёт, что в теле ProblemDetail.

---

## Часть 3. Чего случиться не должно

### Статус верный, а молоко едет

Осталось проверить `400`. Кажется, хватит статуса. Но вот ещё одна
поломка, и она из жизни. Ты убираешь `@Valid`, чтобы проверять всё
самому, а проверка встаёт после вызова:

```java
// фрагмент: поломка — сначала заявка, потом проверка
public MilkTicket request(@RequestBody MilkNeed need) {
    MilkTicket ticket = supplier.request(need.code(), need.boxes());        // уже ушло
    if (need.code().isBlank() || need.boxes() < 1 || need.boxes() > 20) {
        throw new ResponseStatusException(HttpStatus.BAD_REQUEST);          // исключение Spring: ответ 400
    }
    return ticket;
}
```

На двести коробок планшет получит честный `400`. Бариста увидит отказ
и закажет двадцать. А утром приедут и двадцать, и двести: первая заявка
ушла раньше, чем её проверили. Тест, который смотрит только на ответ,
останется зелёным.

### `verifyNoInteractions`

В договоре есть столбец «что с заявкой», и в нём сказано «не ушла». Это
тоже обещание, и его тоже проверяют:

```java
@ParameterizedTest
@ValueSource(ints = {0, 21})                                // первые числа, которые нельзя
void wrongBoxesNeverReachSupplier(int boxes) {
    assertThat(ask("oat", boxes)).hasStatus(HttpStatus.BAD_REQUEST);
    verifyNoInteractions(supplier);                         // к поставщику не обращались
}
```

**`verifyNoInteractions`** — проверка Mockito. Заглушка помнит все вызовы,
и проверка упадёт, если был хоть один. Поломка из прошлого раздела
теперь видна:

```
[ERROR]   MilkControllerTest.wrongBoxesNeverReachSupplier:63
No interactions wanted here:
-> at example.nakovalnya.MilkControllerTest.wrongBoxesNeverReachSupplier(MilkControllerTest.java:63)
But found these interactions on mock 'example.nakovalnya.MilkSupplier#0':
-> at example.nakovalnya.MilkController.request(MilkController.java:31)
```

Mockito говорит, что обращений не ждали, и называет строку контроллера,
откуда заявка ушла. Так же устроен тест на молоко, которое не выбрали:
вместо кода в нём пробелы.

Так проверяют не всякий вызов, а тот, который стоит денег или который
не отменить: заявку, письмо гостю, списание с карты. Лишнее чтение меню
никому не повредит, и тест о нём молчит.

---

## Часть 4. Проверка тестов

### Пять поломок

Тестов у заявки теперь пять. Ломаем код по одному месту, каждый раз
возвращая прежнее, и запускаем старый тест и новые:

```bash
./mvnw test -Dtest=MilkControllerTest
```

Флаг `-Dtest` запускает один класс тестов, без остальных. В PowerShell
его берут в кавычки: `"-Dtest=MilkControllerTest"`.

| поломка | тест, который был | кто покраснел из новых |
|---|---|---|
| контроллер всегда заказывает одну коробку | зелёный | `ticketComesFromSupplier`, `edgeBoxesAreOrdered` на 20, `refusalReachesBarista` |
| из `MilkNeed` пропал `@Max` | зелёный | `wrongBoxesNeverReachSupplier` на 21 |
| предел стал 19 | зелёный | `edgeBoxesAreOrdered` на 20 |
| проверка после вызова | зелёный | `wrongBoxesNeverReachSupplier`, `milkMustBeChosen` |
| из `CafeErrors` пропал обработчик | зелёный | `refusalReachesBarista` |

Старый тест не заметил ни одной поломки. Новые заметили все пять,
а имена упавших подсказывают, где искать.

💡 Поломки выбирай такие, какие сделал бы живой человек: потерял строку,
сдвинул число на единицу, переставил два действия. Сломать код так, чтобы
он не собрался, легко, но это поймает и компилятор.

### Тест, который краснеет зря

Есть и обратная беда. Допустим, в отказ добавили поле с телефоном
поставщика, а `title` переписали. Договор цел: планшет показывает
`detail`, а незнакомое поле пропустит. Но если тест сверял тело отказа
целиком, через `isStrictlyEqualTo`, он покраснеет.

Когда тесты падают на каждую безобидную правку, на них перестают смотреть.
Поэтому `refusalReachesBarista` проверяет то, что обещано: статус,
`Content-Type` и `detail`. У ответа с номером заявки поля обещаны все,
там строгая проверка на месте.

🔑 Тест сторожит договор. Договор нарушен — тест красный, договор цел —
зелёный, как бы ни переписали код внутри.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему тест `milkIsOrdered` остался зелёным, когда пропал `@Max`?
2. Контроллер заказал одну коробку вместо двух, а статус — `200`. Откуда
   он взялся?
3. Как проверить, что тест чего-то стоит?
4. Откуда берут случаи для тестов?
5. Почему для правила «от 1 до 20» взяли 0, 1, 20 и 21, а не 10 и 200?
6. Что делают `@ParameterizedTest` и `@ValueSource`?
7. Ответ — `400`, как и обещано. Почему этого мало и что проверяет
   `verifyNoInteractions`?
8. Когда строгая проверка тела вредит?

---

## Реши в кузнице

Задачи, где тест пишешь ты, а проверяют его на верном сервисе
и на сломанных, — в кузнице Spring Web Forge на платформе Hammerhall:

* [`StoCode0031`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0031) · по подписке;
* [`AucCode0036`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0036) · по подписке.

## Что дальше

На этом «Ручка всерьёз» закончена: сервис проверяет вход, отказывает
одним языком, сам звонит поставщику и сторожит себя тестами. Дальше в серии —
сервис, который работает весь день: второй филиал и старые версии
приложения у гостей.

## Первоисточники

* [JUnit: Parameterized Classes and Tests](https://docs.junit.org/current/user-guide/#writing-tests-parameterized-tests) —
  `@ParameterizedTest` и откуда брать значения;
* [Mockito: javadoc](https://javadoc.io/doc/org.mockito/mockito-core/latest/org/mockito/Mockito.html) —
  `verifyNoInteractions` и другие проверки вызовов;
* [Spring Framework: MockMvc — AssertJ Integration](https://docs.spring.io/spring-framework/reference/testing/mockmvc/assertj.html) —
  `MvcTestResult` и проверки ответа.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 14 — это её полное
состояние. `pom.xml` — тот же, что после статьи 13а. Новый файл один, тест
`MilkControllerTest`, он идёт первым. Сам сервис не изменился: остальные
файлы — те же, что после статьи 13б.

```java
// src/test/java/example/nakovalnya/MilkControllerTest.java
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.test.web.servlet.assertj.MvcTestResult;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@WebMvcTest(MilkController.class)
class MilkControllerTest {

    private static final MilkTicket TICKET = new MilkTicket("M-318", "07:30");

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private MilkSupplier supplier;

    /** Заявка с планшета: код молока и число коробок. */
    private MvcTestResult ask(String code, int boxes) {
        return mvc.post().uri("/milk/requests")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"code": "%s", "boxes": %d}""".formatted(code, boxes))
                .exchange();
    }

    @Test
    void ticketComesFromSupplier() {
        when(supplier.request("oat", 2)).thenReturn(TICKET);

        assertThat(ask("oat", 2))
                .hasStatusOk()
                .bodyJson().isStrictlyEqualTo("""
                        {"number": "M-318", "arrives": "07:30"}""");
    }

    @ParameterizedTest
    @ValueSource(ints = {1, 20})
    void edgeBoxesAreOrdered(int boxes) {
        when(supplier.request("oat", boxes)).thenReturn(TICKET);

        assertThat(ask("oat", boxes))
                .hasStatusOk()
                .bodyJson().extractingPath("$.number").isEqualTo("M-318");
    }

    @ParameterizedTest
    @ValueSource(ints = {0, 21})
    void wrongBoxesNeverReachSupplier(int boxes) {
        assertThat(ask("oat", boxes)).hasStatus(HttpStatus.BAD_REQUEST);
        verifyNoInteractions(supplier);
    }

    @Test
    void milkMustBeChosen() {
        assertThat(ask("   ", 2)).hasStatus(HttpStatus.BAD_REQUEST);
        verifyNoInteractions(supplier);
    }

    @Test
    void refusalReachesBarista() {
        when(supplier.request("oat", 2)).thenThrow(new SupplierFailure("Поставщик сейчас закрыт"));

        assertThat(ask("oat", 2))
                .hasStatus(HttpStatus.BAD_GATEWAY)
                .hasContentType(MediaType.APPLICATION_PROBLEM_JSON)
                .bodyJson().extractingPath("$.detail").isEqualTo("Поставщик сейчас закрыт");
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

`goat.json`:

```json
{"code":"goat","boxes":2}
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

`milk.json`:

```json
{"code":"oat","boxes":2}
```

`noqty.json`:

```json
{"guest":"Зоя","items":[{"name":"латте","price":250}]}
```

`oat.json`:

```json
{"kind":"drink","milk":"овсяное","toGo":true}
```

`preflight.txt`:

```
Origin: http://localhost:9000
Access-Control-Request-Method: POST
Access-Control-Request-Headers: content-type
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

    @ExceptionHandler(SupplierFailure.class)
    public ProblemDetail supplierFailure(SupplierFailure e, HttpServletRequest request) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_GATEWAY, e.getMessage());
        problem.setTitle("С поставщиком не вышло");
        return addressed(problem, "supplier", request);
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
// src/main/java/example/nakovalnya/MilkController.java
package example.nakovalnya;

import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** Молоко для планшета бариста: список и заявка поставщику. */
@RestController
@RequestMapping("/milk")
public class MilkController {

    private final MilkSupplier supplier;

    public MilkController(MilkSupplier supplier) {
        this.supplier = supplier;
    }

    @GetMapping
    public List<MilkOffer> offers() {
        return supplier.offers();
    }

    @PostMapping("/requests")
    public MilkTicket request(@Valid @RequestBody MilkNeed need) {
        return supplier.request(need.code(), need.boxes());
    }
}
```

```java
// src/main/java/example/nakovalnya/MilkNeed.java
package example.nakovalnya;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Positive;

/** Что просит бариста: код молока из списка и сколько коробок. */
public record MilkNeed(@NotBlank(message = "выберите молоко") String code,
                       @Positive(message = "нужна хотя бы одна коробка")
                       @Max(value = 20, message = "больше 20 коробок в холодильник не войдёт") int boxes) {
}
```

```java
// src/main/java/example/nakovalnya/MilkOffer.java
package example.nakovalnya;

/** Молоко из списка поставщика: его код, название, сколько литров в коробке. */
public record MilkOffer(String code, String title, int litres) {
}
```

```java
// src/main/java/example/nakovalnya/MilkRequest.java
package example.nakovalnya;

/** Заявка, как её ждёт поставщик: от кого, код молока, сколько коробок. */
public record MilkRequest(String shop, String code, int boxes) {
}
```

```java
// src/main/java/example/nakovalnya/MilkSupplier.java
package example.nakovalnya;

import org.springframework.http.HttpRequest;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.http.client.ClientHttpResponse;
import org.springframework.stereotype.Service;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;

import java.util.List;

/** Поставщик молока: спрашивает его сервис по HTTP. Не вышло — SupplierFailure. */
@Service
public class MilkSupplier {

    private final RestClient supplier;

    public MilkSupplier(RestClient supplier) {
        this.supplier = supplier;
    }

    /** Какое молоко можно заказать. */
    public List<MilkOffer> offers() {
        try {
            MilkOffer[] offers = supplier.get()
                    .uri("/milk")
                    .retrieve()
                    .onStatus(MilkSupplier::closed, MilkSupplier::refuse)
                    .body(MilkOffer[].class);
            return List.of(offers);
        } catch (ResourceAccessException e) {
            throw new SupplierFailure("Поставщик молчит. Открой список чуть позже");
        }
    }

    /** Заказать молоко на утро: boxes коробок с кодом code. */
    public MilkTicket request(String code, int boxes) {
        try {
            return supplier.post()
                    .uri("/requests")
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(new MilkRequest("Наковальня", code, boxes))
                    .retrieve()
                    .onStatus(status -> status.value() == 404, (request, response) -> {
                        throw new SupplierFailure("Молока «" + code + "» больше нет. Обнови список");
                    })
                    .onStatus(MilkSupplier::closed, MilkSupplier::refuse)
                    .body(MilkTicket.class);
        } catch (ResourceAccessException e) {
            throw new SupplierFailure("Поставщик молчит. Заявка могла дойти: позвони ему и проверь");
        }
    }

    /** 503 — поставщик закрыт. */
    private static boolean closed(HttpStatusCode status) {
        return status.value() == 503;
    }

    private static void refuse(HttpRequest request, ClientHttpResponse response) {
        throw new SupplierFailure("Поставщик сейчас закрыт. Попробуй позже");
    }
}
```

```java
// src/main/java/example/nakovalnya/MilkTicket.java
package example.nakovalnya;

/** Принятая заявка: её номер у поставщика и во сколько придёт машина. */
public record MilkTicket(String number, String arrives) {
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
// src/main/java/example/nakovalnya/SupplierConfig.java
package example.nakovalnya;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

import java.net.http.HttpClient;
import java.time.Duration;

/** Связь с поставщиком молока: где он живёт и сколько его ждать. */
@Configuration
public class SupplierConfig {

    @Bean
    public RestClient supplierClient(RestClient.Builder builder, @Value("${supplier.url}") String url) {
        HttpClient http = HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(2))
                .build();
        JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(http);
        factory.setReadTimeout(Duration.ofSeconds(4));
        return builder.baseUrl(url).requestFactory(factory).build();
    }
}
```

```java
// src/main/java/example/nakovalnya/SupplierFailure.java
package example.nakovalnya;

/** С поставщиком не вышло; текст — для бариста: что случилось и что делать. */
public class SupplierFailure extends RuntimeException {

    public SupplierFailure(String message) {
        super(message);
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
supplier.url=http://localhost:8081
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
// src/test/java/example/nakovalnya/MilkSupplierTest.java
package example.nakovalnya;

import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

import java.net.http.HttpTimeoutException;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.content;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withException;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

class MilkSupplierTest {

    private final RestClient.Builder builder = RestClient.builder().baseUrl("http://supplier.example");
    private final MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
    private final MilkSupplier supplier = new MilkSupplier(builder.build());

    @Test
    void offersTakeOnlyWhatCafeNeeds() {
        server.expect(requestTo("http://supplier.example/milk"))
                .andExpect(method(HttpMethod.GET))
                .andRespond(withSuccess("""
                        [{"code": "oat", "title": "Овсяное", "litres": 6, "boxes": 18}]
                        """, MediaType.APPLICATION_JSON));

        assertThat(supplier.offers()).containsExactly(new MilkOffer("oat", "Овсяное", 6));
    }

    @Test
    void requestGoesToSupplier() {
        server.expect(requestTo("http://supplier.example/requests"))
                .andExpect(method(HttpMethod.POST))
                .andExpect(content().json("""
                        {"shop": "Наковальня", "code": "oat", "boxes": 2}"""))
                .andRespond(withStatus(HttpStatus.CREATED)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body("""
                                {"number": "M-318", "arrives": "07:30", "driver": "Семён"}"""));

        assertThat(supplier.request("oat", 2)).isEqualTo(new MilkTicket("M-318", "07:30"));
        server.verify();
    }

    @Test
    void staleCodeIsNamed() {
        server.expect(requestTo("http://supplier.example/requests"))
                .andRespond(withStatus(HttpStatus.NOT_FOUND));

        assertThatThrownBy(() -> supplier.request("goat", 2))
                .isInstanceOf(SupplierFailure.class)
                .hasMessageContaining("goat");
    }

    @Test
    void closedSupplier() {
        server.expect(requestTo("http://supplier.example/milk"))
                .andRespond(withStatus(HttpStatus.SERVICE_UNAVAILABLE));

        assertThatThrownBy(() -> supplier.offers())
                .isInstanceOf(SupplierFailure.class)
                .hasMessageContaining("закрыт");
    }

    @Test
    void silenceAfterRequestSaysToCall() {
        server.expect(requestTo("http://supplier.example/requests"))
                .andRespond(withException(new HttpTimeoutException("молчит")));

        assertThatThrownBy(() -> supplier.request("oat", 2))
                .isInstanceOf(SupplierFailure.class)
                .hasMessageContaining("могла дойти");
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

```java
// supplier/Supplier.java
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.Executors;

/**
 * Поставщик молока для примера: отдельная маленькая программа, на чистом JDK и без Spring.
 * Запуск из папки проекта: java supplier/Supplier.java — работает; closed — переучёт, на всё отвечает 503;
 * slow — думает десять секунд. Порт — 8081, другой задаёт java -Dport=… supplier/Supplier.java.
 */
public class Supplier {

    private static final String MILK = """
            [{"code":"cow","title":"Молоко 3,2 %","litres":12,"boxes":40,"barcode":"2000000000015"},\
            {"code":"oat","title":"Овсяное","litres":6,"boxes":18,"barcode":"2000000000022"},\
            {"code":"coconut","title":"Кокосовое","litres":6,"boxes":7,"barcode":"2000000000039"}]""";

    private static final String TICKET = "{\"number\":\"M-%d\",\"arrives\":\"07:30\",\"driver\":\"Семён\"}";

    private static int number = 318;

    public static void main(String[] args) throws IOException {
        String mode = args.length == 0 ? "open" : args[0];
        int port = Integer.getInteger("port", 8081);
        HttpServer server = HttpServer.create(new InetSocketAddress(port), 0);
        server.setExecutor(Executors.newCachedThreadPool());
        server.createContext("/", exchange -> answer(exchange, mode));
        server.start();
        System.out.println("Поставщик слушает порт " + port + ", режим " + mode);
    }

    private static void answer(HttpExchange exchange, String mode) throws IOException {
        String line = exchange.getRequestMethod() + " " + exchange.getRequestURI();
        String body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        System.out.println("← " + line + " " + body);
        if (mode.equals("closed")) {
            reply(exchange, 503, "{\"error\":\"переучёт\"}");
            return;
        }
        if (mode.equals("slow")) {
            pause();
        }
        if (line.equals("GET /milk")) {
            reply(exchange, 200, MILK);
        } else if (line.equals("POST /requests") && body.matches(".*\"code\":\"(cow|oat|coconut)\".*")) {
            reply(exchange, 201, TICKET.formatted(number++));
        } else {
            reply(exchange, 404, "{\"error\":\"не знаю такого\"}");
        }
    }

    private static void reply(HttpExchange exchange, int status, String json) throws IOException {
        System.out.println("→ " + status + " " + json);
        byte[] bytes = json.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "application/json");
        exchange.sendResponseHeaders(status, bytes.length);
        exchange.getResponseBody().write(bytes);
        exchange.close();
    }

    private static void pause() {
        try {
            Thread.sleep(10_000);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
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
