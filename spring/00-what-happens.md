# Что происходит, когда гость открывает меню

> «Первый раз в Spring» · статья 0 · читать минут 15
>
> **Для кого.** Ты знаешь основы Java: классы, методы, `if`, циклы,
> списки. Spring-приложение не видел, а HTTP знаешь как «браузер
> открывает страницу». Этого хватит.
>
> **Что будет.** Что уходит с телефона гостя и что приходит обратно;
> что такое веб-приложение и какую работу за тебя делает Spring Boot;
> песочница `nakovalnya` — проект, который отвечает на первый запрос.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на Spring Web — в кузнице Spring Web Forge на платформе; здесь — то,
> что нужно знать, чтобы их решать. Пример во всех статьях — приложение
> кофейни «Наковальня»: оно растёт от статьи к статье, и каждый шаг
> можно повторить у себя.

---

## Зачем веб-приложение

В кофейне «Наковальня» двенадцать позиций в меню, постоянные гости
и очередь к стойке по утрам. Хозяйка, Марта, решила: пусть гости
смотрят меню и заказывают с телефона, а бариста видит заказ на планшете
у стойки.

На телефоне работает приложение, у кофейни — **сервис**: программа
на сервере, которая хранит меню и заказы и отвечает другим программам.
Говорят они на общем языке интернета — **HTTP**. В статье — что уходит
с телефона, что приходит обратно и кто в сервисе это принимает. В конце
у тебя будет песочница, которая отвечает меню на настоящий запрос.

---

## Часть 1. Запрос и ответ — это текст

### Запрос

Гость открыл меню, и телефон отправил сервису **запрос** (request).
Программу, которая спрашивает, называют **клиентом**; здесь клиент —
приложение на телефоне. Запрос — несколько строк обычного текста:

```
GET /menu HTTP/1.1
Host: localhost:8080
Accept: application/json
```

В первой строке — **метод** и **адрес**. Метод — слово HTTP, не путай
с методом Java. `GET` значит «дай», а `POST` значит «прими»: так телефон
отправит заказ. Адрес `/menu` — что именно. `HTTP/1.1` — версия языка.

Дальше — **заголовки** (headers), строки «имя: значение». `Host`
говорит, кому адресован запрос. `localhost` — твоя машина, так будет
в песочнице, а `8080` — порт, о нём в части 2. `Accept` — в каком виде
клиент хочет ответ: `application/json`, в JSON. После пустой строки
может идти **тело** (body) — сами данные. У `GET` его нет, а заказ
поедет телом запроса `POST`.

### Ответ

Сервис отвечает таким же текстом:

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 529

[{"name":"латте","price":250,"qty":1},{"name":"капучино","price":220,"qty":1},…]
```

Первая строка — версия и **статус**: число, которое говорит, чем
кончился запрос. `200` — «всё в порядке, вот ответ»; слово после числа,
`OK`, пишут не все серверы. Заголовки описывают тело: `Content-Type` —
что в нём лежит, `Content-Length` — сколько в нём байт. После пустой
строки — само тело, меню.

🔑 Запрос и ответ — обычный текст по правилам HTTP. Любая программа,
которая умеет такой текст прочитать и написать, может говорить
с телефоном гостя.

### Статусы

Первая цифра статуса — семейство. **2xx** — получилось. **4xx** —
ошибся тот, кто спрашивал. **5xx** — сломалось у сервера. В первых
статьях серии встретятся такие:

| статус | что значит |
|---|---|
| `200 OK` | вот ответ |
| `400 Bad Request` | запрос негодный: скажем, вместо номера заказа буквы |
| `404 Not Found` | по такому адресу ничего нет |
| `405 Method Not Allowed` | адрес есть, но такой метод не принимает |
| `500 Internal Server Error` | сломалось у сервера |

Статус читает программа на телефоне: по `200` рисует меню, по `404`
пишет «не нашлось», по `500` — «попробуйте позже». Неверный статус —
такая же ошибка, как неверное тело.

### JSON

Тело с меню — в формате **JSON**: это текст, в котором программы
передают друг другу данные. `{ … }` — **объект**, пары `"имя": значение`
через запятую. `[ … ]` — **массив**, значения по порядку. Строки —
в кавычках, числа, `true`, `false` и `null` («значения нет») — без.

Меню — массив объектов, по одному на позицию. У каждого три поля:
название `name`, цена в рублях `price` и `qty` — сколько штук, в меню
всегда одна.

---

## Часть 2. Веб-приложение и Spring Boot

### Программа, которая ждёт

Программы, которые ты писал на Java раньше, запускаются, считают и завершаются.
**Веб-приложение** запускается и ждёт запросов: ответило на один — ждёт
следующего, пока его не остановят. Ждёт оно на **порту** — номере «двери» машины,
по которому запрос находит свою программу. Песочница займёт порт `8080`.
Порт слушает **веб-сервер**; у приложения на Spring Boot он встроен
в само приложение — это **Tomcat**.

### Что пришлось бы писать самому

Без Spring на каждый запрос пришлось бы своими руками разрезать первую
строку на метод и адрес. Потом найти код для `GET /menu`, а на
неизвестный адрес ответить `404`. Собрать JSON из позиций — кавычки,
запятые, скобки. Написать статус, заголовки и тело. Для одного адреса
это сотня строк, а адресов у сервиса будут десятки.

### Что делает Spring Boot

**Spring** — библиотека, которая сама создаёт объекты приложения
и передаёт их друг другу; такой объект называют **бином** (bean).
**Spring Boot** — Spring с готовыми настройками. Подробно —
[«Зачем Spring»](https://hammerhall.io/ledger/articles/1-why-spring)
и [«Spring Boot 4 для самых маленьких»](https://hammerhall.io/ledger/articles/2-spring-boot-4)
из серии «От Java к Spring Boot». В веб-приложении Boot запускает
Tomcat на порту `8080`, находит твои классы с особыми пометками
и создаёт их. Каждый запрос дальше ведёт **Spring MVC** — часть Spring
для веба:

1. находит метод Java по методу HTTP и адресу; нет адреса — сам
   ответит `404`;
2. превращает то, что вернул метод, в тело ответа. JSON пишет
   **Jackson** — библиотека, которая переводит объекты Java в JSON
   и обратно;
3. пишет статус и заголовки.

🔑 Ты пишешь, **что** ответить. Как принять запрос, найти нужный метод
и отправить ответ, делает Spring.

---

## Часть 3. Песочница `nakovalnya`

### Проект со start.spring.io

Сервис будет расти в проекте-песочнице. Заготовку собирает
**Spring Initializr**, сайт start.spring.io:

| поле | значение |
|---|---|
| Project | Maven |
| Language | Java |
| Spring Boot | 4.2.x — последняя 4.2 |
| Group | `example` |
| Artifact | `nakovalnya` |
| Package name | `example.nakovalnya` |
| Java | 25 |
| Dependencies | Spring Web |

Задачи кузни — на тех же версиях Spring, что приносит Boot 4.2.
Generate скачает архив — распакуй его и открой в IDE папку с `pom.xml`.

**Maven** собирает проект: скачивает библиотеки по списку из `pom.xml`,
компилирует, запускает тесты. Ставить его не нужно, в архиве есть
обёртка `mvnw`. Подробно — в статье
[«Что нужно знать до Spring»](https://hammerhall.io/ledger/articles/0-before-spring)
серии «От Java к Spring Boot».

Нужен JDK 25. Проверь в консоли: `java -version` должна начинаться
с `openjdk version "25`, иначе сборка упадёт
с `release version 25 not supported`. `mvnw` берёт JDK не из настроек
IDE, а из `JAVA_HOME` или того же `java`: в IDE проект может собираться,
а в консоли — падать.

### Стартер веба

**Зависимость** — библиотека, которую проект берёт по списку
из `pom.xml`. Найди там зависимость веба:

```xml
<dependency>                                <!-- веб: Spring MVC, Tomcat, Jackson -->
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-webmvc</artifactId>
</dependency>
```

**Стартер** — набор библиотек одним пакетом. Этот приносит Spring MVC,
Tomcat и Jackson. Версию подставляет Spring Boot из строки `<parent>`
в начале файла.

⚠️ В интернете ты увидишь `spring-boot-starter-web`. Это Boot 2–3.
В Boot 4 стартер веба — `spring-boot-starter-webmvc`, старое имя
устарело.

### Класс приложения

Initializr создал класс приложения:

```java
@SpringBootApplication
public class NakovalnyaApplication {

    public static void main(String[] args) {
        SpringApplication.run(NakovalnyaApplication.class, args);   // поднять Spring, а с ним Tomcat
    }
}
```

Строка над классом — **аннотация**: пометка с `@` и именем. Сама она
ничего не делает; её читает тот, кто знает, что с ней делать, — здесь
Spring. `@SpringBootApplication` значит: «это приложение на Boot; ищи
мои классы в этом пакете и ниже». Поэтому все классы песочницы лежат
в пакете `example.nakovalnya`.

### Чёрный ящик: меню

Отвечать сервису пока нечем. Возьми из «Примера целиком» в конце статьи
три файла: `Item.java`, `Menu.java` и `MenuController.java`. Положи их
рядом с `NakovalnyaApplication`. Как они устроены, разберём
в [статье 1 «Меню по адресу»](https://hammerhall.io/ledger/spring/1-menu);
пока это чёрный ящик, который отвечает меню на `GET /menu`.

Посмотри только на позицию меню:

```java
public record Item(String name, int price, int qty) {   // название, цена за штуку в рублях, сколько штук
}
```

Это **запись** (`record`) — класс, который просто хранит данные: поля
перечислены в скобках, остальное Java пишет сама. Имена полей ты увидишь
в ответе сервиса.

### Запуск

В IDE запусти `NakovalnyaApplication` зелёным треугольником рядом
с `main`. Из папки проекта — `./mvnw spring-boot:run`, в PowerShell —
`.\mvnw.cmd spring-boot:run`. Побегут строки **лога**: приложение пишет
о своей работе. Главное — в конце двух строк:

```
Tomcat started on port 8080 (http) with context path '/'
Started NakovalnyaApplication in 4.287 seconds (process running for 4.94)
```

Tomcat слушает порт `8080`; секунды у тебя будут свои. И программа
не завершилась: консоль занята, сервис ждёт запросов. Остановить его —
`Ctrl+C` или красный квадрат в IDE. Пока не останавливай.

⚠️ Второй запуск, пока жив первый, упадёт со строкой
`Web server failed to start. Port 8080 was already in use.` Порт занят
первым сервисом: найди его и останови.

### curl: запрос своими руками

Браузер из адресной строки отправляет только `GET`, а статус
и заголовки прячет. **curl** — программа командной строки, которая
отправляет запрос и печатает ответ целиком. Она уже есть в Git Bash,
macOS и Linux, в Windows 10 и 11 — как `curl.exe`. Во втором окне
консоли спроси меню:

```bash
curl -i http://localhost:8080/menu
```

`-i` — печатать статус и заголовки, а не только тело:

```
HTTP/1.1 200
Content-Type: application/json
Content-Length: 529
Date: Sat, 19 Dec 2026 12:27:48 GMT

[{"name":"латте","price":250,"qty":1},{"name":"капучино","price":220,"qty":1},
{"name":"эспрессо","price":150,"qty":1},{"name":"американо","price":170,"qty":1},
…
{"name":"сырник","price":210,"qty":1},{"name":"эклер","price":190,"qty":1}]
```

Всё как в части 1. Тело приходит одной строкой, здесь оно разбито
и сокращено. `Date` — когда сервис ответил.

Ключ `-v` печатает разговор целиком:

```bash
curl -v http://localhost:8080/menu
```

Строки с `>` ушли от curl, с `<` пришли от сервиса, строки со `*` —
служебные, о соединении. Вот запрос:

```
> GET /menu HTTP/1.1
> Host: localhost:8080
> User-Agent: curl/8.5.0
> Accept: */*
>
```

Тот самый текст из части 1. `Accept: */*` — curl согласен на любой вид
ответа, и Spring выбрал JSON.

### Когда отвечает сам Spring

Спроси адрес, которого нет, и меню методом `POST` (`-X POST`):

```bash
curl -i http://localhost:8080/nothing
curl -i -X POST http://localhost:8080/menu
```

На первый запрос сервис ответит `404`, на второй — `405` с заголовком
`Allow: GET`: адрес `/menu` есть, но принимает только `GET`.

```
HTTP/1.1 405
Allow: GET
…

{"timestamp":"2026-12-19T12:27:48.312Z","status":405,"error":"Method Not Allowed","path":"/menu"}
```

Этих ответов ты не писал: их дал Spring, а тело ошибки собрал Boot.
Вопрос к сервису — это метод и адрес вместе.

⚠️ В Windows PowerShell `curl` — другая команда с тем же именем: пиши
`curl.exe`. Если вместо русских букв мусор, виновата консоль, а не
сервис: в Git Bash буквы верные, в PowerShell и cmd попробуй
`chcp 65001`.

Посмотрел — останови сервис: `Ctrl+C`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Из каких частей состоит запрос за меню? Где в нём сказано «что»,
   а где «в каком виде»?
2. Чем метод HTTP отличается от метода Java? Почему у `GET /menu` нет
   тела?
3. Чем ответ `404` отличается от `405`? Почему неверный статус — такая
   же ошибка, как неверное тело?
4. Почему веб-приложение не завершается само? Что такое порт и почему
   второй запуск сервиса падает?
5. Что пришлось бы написать самому, чтобы ответить на `GET /menu`
   без Spring, и что из этого делает Spring Boot?
6. Зачем `curl`, если меню можно открыть в браузере? Что печатают `-i`
   и `-v`?

---

## Реши в кузнице

Задачи на то же самое — запрос `GET`, статус `200`, JSON в теле
ответа — в кузнице Spring Web Forge на платформе Hammerhall:

* [`SupCode0002`](https://hammerhall.io/forge/spring-web-forge/task/SupCode0002) · по подписке;
* [`AirCode0002`](https://hammerhall.io/forge/spring-web-forge/task/AirCode0002) · по подписке.

## Что дальше

[Статья 1 «Меню по адресу»](https://hammerhall.io/ledger/spring/1-menu)
открывает чёрный ящик: как метод Java становится адресом и почему один
ответ уходит текстом, а другой — JSON.

## Первоисточники

* [MDN: An overview of HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP/Overview) —
  запрос, ответ, заголовки и статусы;
* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  стандарт HTTP, методы описаны в разделе 9, статусы — в разделе 15;
* [Spring Boot: Developing Your First Spring Boot Application](https://docs.spring.io/spring-boot/tutorial/first-application/index.html) —
  первый проект со стартером веба от авторов Boot;
* [curl: man page](https://curl.se/docs/manpage.html) — все ключи curl.

---

## Пример целиком

Запускай в песочнице `nakovalnya` после статьи 0 — это её
полное состояние: проект со start.spring.io (Maven, Spring Boot 4.2.x,
Java 25, зависимость Spring Web) и три файла меню рядом с классом
приложения. `pom.xml` — тот, что положил Initializr; в нём, среди
прочего, стартер веба:

```xml
<!-- pom.xml: в <dependencies> -->
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-webmvc</artifactId>
</dependency>
```

Тест `NakovalnyaApplicationTests`, который тоже создал Initializr, не трогай:
он проверяет, что приложение поднимается.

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
}
```
