# Меню по адресу

> «Первый раз в Spring» · статья 1 · читать минут 15
>
> **Для кого.** Ты прочитал [статью 0](https://hammerhall.io/ledger/spring/0-what-happens):
> знаешь, из чего состоят запрос и ответ, и у тебя есть песочница
> `nakovalnya`, которая отвечает на `GET /menu`.
>
> **Что будет.** Как метод Java становится адресом и кто создаёт
> контроллер; почему строка уходит как есть, а запись и список — JSON;
> при чём тут заголовок `Accept`.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем контроллер

Марта показала меню на телефоне трём постоянным гостям. Все трое первым
делом спросили пароль от Wi-Fi. Глеб ещё хотел проверить свой заказ,
но до заказов серия дойдёт позже.

Сервису нужен второй адрес — для пароля. В статье 0 сервис уже отвечал
на `GET /menu`, но как — осталось чёрным ящиком. Откроем его. Кто
решает, что запрос достаётся именно этому методу? Откуда у метода меню?
Как список позиций стал JSON? Сквозной пример статьи — два адреса:
`GET /menu` и `GET /wifi`.

---

## Часть 1. Контроллер изнутри

### Метод отвечает на адрес

Открой `MenuController.java` из статьи 0:

```java
@RestController                                   // класс отвечает на запросы
public class MenuController {

    private final Menu menu;                      // меню — служба, о ней ниже

    public MenuController(Menu menu) {            // меню приходит через конструктор
        this.menu = menu;
    }

    @GetMapping("/menu")                          // на GET /menu отвечает этот метод
    public List<Item> menu() {
        return menu.all();                        // что вернул метод — то и тело ответа
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи.

**Контроллер** — класс, методы которого отвечают на запросы, по методу
на адрес. Работают на это две аннотации — пометки с `@`, которые читает
Spring:

* `@RestController` над классом делает его контроллером: «что вернёт
  метод, то и отправь телом ответа». Такой класс Spring находит при
  запуске сам, как и другие помеченные классы в пакете
  `example.nakovalnya`;
* `@GetMapping("/menu")` над методом привязывает его к адресу: «на `GET`
  по адресу `/menu` зови этот метод». Для других методов HTTP есть
  `@PostMapping`, `@PutMapping` и `@DeleteMapping`. Они встретятся
  дальше в серии.

Имя метода — любое: Spring смотрит на аннотацию, а не на имя.

Без `@RestController` класс останется обычным классом. Spring его
не создаст, и адреса `/menu` не будет. На запрос придёт `404`, как
на `/nothing` в статье 0. Ни ошибки при запуске, ни строки в логе:
просто такого адреса нет.

### Кто создаёт контроллер

`new MenuController(…)` ты нигде не писал. Контроллер создаёт Spring —
при запуске и один раз на всё приложение. Это бин: объект, который
Spring создал и держит у себя.

Конструктору `MenuController` нужен `Menu`. Spring видит параметр
и ищет бин такого типа. Класс `Menu` помечен `@Service`:

```java
@Service                                          // «Spring, создай меня сам»
public class Menu {

    private final List<Item> items = List.of(
            new Item("латте", 250, 1),
            // … ещё десять позиций
            new Item("эклер", 190, 1));

    public List<Item> all() {                     // все позиции по порядку
        return items;
    }
}
```

Поэтому сначала Spring создаёт `Menu`, потом `MenuController` и передаёт
меню в его конструктор. Это **внедрение через конструктор**: объект
не создаёт то, что ему нужно, а получает готовое. Зачем так — в статье
[«Зачем Spring»](https://hammerhall.io/ledger/articles/1-why-spring)
серии «От Java к Spring Boot».

`@Service` — то же, что `@Component` из той статьи: «создай меня сам
и сделай бином». Имя подсказывает читателю кода, что внутри данные
и правила. Такой бин в серии зовём **службой**. Не путай с сервисом,
то есть со всей программой кофейни: служба — один её класс.

Забудь `@Service` — бина `Menu` не будет, Spring не сможет создать
контроллер, и приложение не запустится:

```
***************************
APPLICATION FAILED TO START
***************************

Description:

Parameter 0 of constructor in example.nakovalnya.MenuController required a bean of type
'example.nakovalnya.Menu' that could not be found.
```

«Параметру 0 конструктора `MenuController` нужен бин типа `Menu`,
а его нет». Параметры Spring считает с нуля. В логе это одна строка,
здесь она разбита. Ошибка приходит сразу при запуске, а не на первом
запросе гостя: сломанный сервис не начнёт работать.

---

## Часть 2. Что вернул метод — то и тело ответа

### Строка — текст: пароль от Wi-Fi

Допиши в `MenuController` второй метод:

```java
    @GetMapping("/wifi")                          // второй адрес в том же контроллере
    public String wifi() {
        return "Сеть Nakovalnya-Guest, пароль: kofe2026";
    }
```

Адресов у контроллера может быть сколько угодно, по методу на каждый.
Меню и пароль лежат рядом и на столиках кофейни, поэтому и в коде они
в одном классе.

Перезапусти сервис: правку Spring увидит только после нового запуска.
Спроси пароль:

```bash
curl -i http://localhost:8080/wifi
```

```
HTTP/1.1 200
Content-Type: text/plain;charset=UTF-8
Content-Length: 49
Date: Sat, 19 Dec 2026 13:26:47 GMT

Сеть Nakovalnya-Guest, пароль: kofe2026
```

Метод вернул строку, и Spring отправил её как есть, без кавычек.
`text/plain` — «обычный текст». `charset=UTF-8` — **кодировка**, то
есть как буквы записаны байтами. В UTF-8 латиница, цифры, пробелы
и знаки занимают по байту, русская буква — два. Поэтому
`Content-Length` — 49: в пароле 39 знаков, и десять из них русские.
Кодировку UTF-8 Spring Boot ставит сам.

💡 В задачах кузни приложение поднимает проверка, без Spring Boot.
Там строка уходит в UTF-8, только если клиент об этом попросил:
`Accept: text/plain;charset=UTF-8`. В условиях задач этот заголовок
уже стоит.

💡 Пароль в коде — упрощение: чтобы его сменить, придётся пересобрать
сервис. В рабочих проектах такое держат в настройках — о них статья
[«Spring Boot 4 для самых маленьких»](https://hammerhall.io/ledger/articles/2-spring-boot-4).

### Список и запись — JSON

Метод `menu()` возвращает список `List<Item>`, а ответ на `GET /menu`
ты видел в статье 0:

```
HTTP/1.1 200
Content-Type: application/json
…

[{"name":"латте","price":250,"qty":1},{"name":"капучино","price":220,"qty":1},…]
```

Объект Java по сети не отправишь: телефону нужен текст. Перевод делает
**Jackson** — библиотека, которая превращает объекты Java в JSON
и обратно. Руками JSON писать долго и опасно: пропустил кавычку —
телефон не разберёт ответ. Jackson приезжает со стартером веба,
добавлять ничего не нужно. Правила у него такие:

* запись — объект JSON. Каждый **компонент** записи (так зовут то, что
  перечислено в скобках после её имени) становится полем с тем же
  именем: `name`, `price`, `qty`;
* список — массив JSON, в том же порядке;
* строка внутри записи — в кавычках, `int` — числом.

Строку, которую вернул сам метод, Jackson не трогает: её Spring отдаёт
как есть. В кавычки попадают только строки внутри записи, как название
позиции.

Позиция меню и позиция заказа в программе кофейни — одна запись `Item`:
что, почём за штуку и сколько штук. В меню штука одна, отсюда `"qty":1`.
Поля идут в порядке компонент записи. Телефону порядок неважен: поле
в JSON ищут по имени.

Вместе с телом Spring выбирает и заголовок `Content-Type`. Вот что
приходит на запрос curl, который согласен на любой вид ответа
(`Accept: */*`):

| метод вернул | тело ответа | `Content-Type` |
|---|---|---|
| строку | текст как есть | `text/plain;charset=UTF-8` |
| запись | объект JSON `{…}` | `application/json` |
| список | массив JSON `[…]` | `application/json` |

### Тип ответа выбирает и клиент

`Content-Type` зависит не только от метода, но и от заголовка `Accept`.
Телефон из статьи 0 просит JSON. Спроси пароль так же, как он: ключ
`-H` добавляет к запросу заголовок.

```bash
curl -i -H "Accept: application/json" http://localhost:8080/wifi
```

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 49
…

Сеть Nakovalnya-Guest, пароль: kofe2026
```

⚠️ В заголовке `application/json`, а в теле та же строка без кавычек,
и это не JSON. Приложение на телефоне попробует его прочитать
и споткнётся. Клиенту, который ждёт JSON, строку отдают внутри записи;
как назвать и оформить поля — в продолжении серии.

🔑 Что лежит в теле, решает тип, который вернул метод: строку Spring
отдаёт как есть, запись и список Jackson пишет в JSON. `Content-Type`
Spring выбирает и по этому типу, и по заголовку `Accept` клиента.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Что делают `@RestController` и `@GetMapping("/menu")`? Что будет,
   если убрать первую?
2. Кто создаёт `MenuController` и откуда у него меню? Почему без
   `@Service` над `Menu` приложение не запускается?
3. Чем ответ curl на `/wifi` отличается от ответа на `/menu`: тело,
   `Content-Type`?
4. Почему `Content-Length` у ответа на `/wifi` — 49, хотя знаков
   в пароле 39?
5. Откуда берутся имена полей в JSON меню? Почему пароль в ответе
   без кавычек, а название позиции — в кавычках?
6. Телефон просит `/wifi` с `Accept: application/json`. Что придёт
   в `Content-Type` и в теле и почему это плохо?

---

## Реши в кузнице

Задачи на то же самое — `@RestController`, `@GetMapping`, строка
и запись в ответе — в кузнице Spring Web Forge на платформе Hammerhall:

* [`SupCode0001`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0001) · по подписке;
* [`StoCode0002`](https://hammerhall.io/forge/spring-web-forge/task/StoCode0002) · по подписке;
* [`AucCode0001`](https://hammerhall.io/forge/spring-web-forge/task/AucCode0001) · по подписке.

## Что дальше

[Статья 2 «Как запись становится JSON»](https://hammerhall.io/ledger/spring/2-json):
заказ дня с позициями и суммой, имена и форматы полей, даты и деньги.

## Первоисточники

* [Spring Framework: Annotated Controllers](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller.html) —
  контроллеры Spring MVC и их методы;
* [Spring Framework: Mapping Requests](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-requestmapping.html) —
  `@GetMapping` и родня: как метод привязывают к адресу;
* [Spring Boot: Spring Beans and Dependency Injection](https://docs.spring.io/spring-boot/reference/using/spring-beans-and-dependency-injection.html) —
  как Boot находит классы и передаёт им зависимости через конструктор;
* [Spring Boot: JSON](https://docs.spring.io/spring-boot/reference/features/json.html) —
  Jackson в Spring Boot.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 1 — это её
полное состояние. От статьи 0 без изменений остаются `NakovalnyaApplication`,
`Item` и `Menu`; в `MenuController` добавился адрес `/wifi`. `pom.xml`
прежний: всё нужное принёс стартер веба.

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

import java.util.List;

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
}
```

```java
// src/main/java/example/nakovalnya/MenuController.java
package example.nakovalnya;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
public class MenuController {

    private final Menu menu;

    public MenuController(Menu menu) {
        this.menu = menu;
    }

    @GetMapping("/menu")
    public List<Item> menu() {
        return menu.all();
    }

    @GetMapping("/wifi")
    public String wifi() {
        return "Сеть Nakovalnya-Guest, пароль: kofe2026";
    }
}
```
