# Кто создаёт объекты, если не ты

> «Кто собрал программу» · статья Б1 · читать минут 15
>
> **Для кого.** Ты знаешь основы Java: классы, конструкторы, методы,
> списки. Spring не видел. Программа здесь маленькая, без веба:
> она печатает строки в консоль.
>
> **Что будет.** Почему второй такой же объект ломает программу;
> что такое бин и кто его создаёт; как класс просит то, что ему нужно,
> и что пишет Spring, когда дать ему нечего.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем знать, кто создаёт объекты

Утром в кофейне «Наковальня» кончились круассаны. Бариста внёс их
в **стоп-лист** — список того, чего сегодня больше нет. Экран над
стойкой показал «сегодня нет», а касса продала ещё два. Хозяйке, Марте,
пришлось вернуть гостям 360 ₽.

Программу для стойки пишешь ты. Экран и касса в ней заглядывают
в стоп-лист, и условие у обоих написано верно. Ошибка в том, кто этот
стоп-лист создал и сколько раз.

Соберём программу руками и найдём, где она сломалась. А потом отдадим
сборку **Spring** — библиотеке, которая сама создаёт объекты программы
и передаёт их друг другу. На этом держится любое приложение на Spring.

---

## Часть 1. Собираем руками

### Проект

Пример живёт в отдельном проекте, `stoyka`. Заготовку собирает
**Spring Initializr**, сайт start.spring.io:

| поле | значение |
|---|---|
| Project | Maven |
| Language | Java |
| Spring Boot | 4.2.x — последняя 4.2 |
| Group | `example` |
| Artifact | `stoyka` |
| Package name | `example.stoyka` |
| Java | 25 |
| Dependencies | ничего не добавляй |

Кнопка Generate скачает архив. Распакуй его и открой в IDE папку
с `pom.xml` — списком библиотек проекта. Скачает их **Maven**, программа
сборки; отдельно ставить её не нужно. А вот JDK 25 нужен: проверь
в консоли командой `java -version`. Подробнее — в статье
[«Что нужно знать до Spring»](https://hammerhall.io/ledger/articles/0-before-spring).

Свои классы клади в `src/main/java/example/stoyka`. Там уже лежит
`StoykaApplication` — его создал Initializr. До части 2 его не трогай.

### Меню, стоп-лист, экран

Классов в программе четыре: меню, стоп-лист, экран и касса. Меню `Menu`
знает цены: `price("латте")` вернёт 250. Внутри у него двенадцать позиций,
каждая — запись `Item`. **Запись** (`record`) — класс, который просто
хранит данные. Файлы `Menu.java` и `Item.java` возьми из «Примера
целиком» в конце статьи. Пометку `@Component` над `Menu` пока не замечай:
она понадобится в части 2.

Стоп-лист помнит, что кончилось:

```java
public class StopList {

    private final Set<String> names = new HashSet<>();   // набор названий без повторов

    public void add(String name) {                       // кончилось
        names.add(name);
    }

    public boolean contains(String name) {               // кончилось ли
        return names.contains(name);
    }
}
```

В коротких примерах нет строк `package` и `import`, полные файлы —
в «Примере целиком».

Экран над стойкой показывает позицию и цену. Если позиция в стоп-листе,
он пишет, что сегодня её нет:

```java
public class MenuBoard {

    private final Menu menu;
    private final StopList stopList;

    public MenuBoard(Menu menu, StopList stopList) {     // меню и стоп-лист дают экрану готовыми
        this.menu = menu;
        this.stopList = stopList;
    }

    public String line(String name) {
        if (stopList.contains(name)) {
            return "Экран: " + name + " — сегодня нет";
        }
        return "Экран: " + name + " — " + menu.price(name) + " ₽";
    }
}
```

### Касса создала свой стоп-лист

Кассу ты писал первой, и всё нужное она создаёт сама:

```java
public class CashBox {

    private final Menu menu = new Menu();
    private final StopList stopList = new StopList();    // свой собственный

    public String sell(String name) {
        if (stopList.contains(name)) {
            return "Касса: " + name + " — не продаём";
        }
        return "Касса: " + name + " — " + menu.price(name) + " ₽, чек пробит";
    }
}
```

Собирает программу метод `main` в отдельном классе, `HandMade`:

```java
public class HandMade {

    public static void main(String[] args) {
        Menu menu = new Menu();
        StopList stopList = new StopList();
        MenuBoard board = new MenuBoard(menu, stopList);
        CashBox cashBox = new CashBox();

        stopList.add("круассан");                        // бариста: круассаны кончились
        System.out.println(board.line("круассан"));
        System.out.println(cashBox.sell("круассан"));
    }
}
```

Запусти `HandMade` зелёным треугольником рядом с `main`:

```
Экран: круассан — сегодня нет
Касса: круассан — 180 ₽, чек пробит
```

Вот и утренняя история. Стоп-листов в программе два: бариста пишет
в один, а касса смотрит в другой, и он всегда пустой. Компилятор молчит:
для него всё верно.

### Не создавай, а попроси

Касса не должна создавать стоп-лист. Пусть просит его в конструкторе,
как это делает экран:

```java
    private final Menu menu;
    private final StopList stopList;

    public CashBox(Menu menu, StopList stopList) {       // дайте мне меню и стоп-лист
        this.menu = menu;
        this.stopList = stopList;
    }
```

В `main` меняется одна строка:

```java
        CashBox cashBox = new CashBox(menu, stopList);   // тот же стоп-лист, что у экрана
```

```
Экран: круассан — сегодня нет
Касса: круассан — не продаём
```

То, без чего объект не может работать, называют его **зависимостями**.
У кассы их две: меню и стоп-лист. Приём, когда объект получает
зависимости готовыми, называется **внедрением через конструктор**
(constructor injection).

### Кто теперь отвечает за сборку

Всё создаёт и раздаёт `main`. В четырёх строках это легко, но в рабочей
программе объектов сотни, и с ними приходят три заботы:

* **порядок.** Сначала создают то, что нужно другим: меню раньше
  экрана;
* **правки.** Понадобится кассе третья зависимость — ищи и правь все
  места, где написано `new CashBox(…)`;
* **копии.** Кто-нибудь снова напишет `new StopList()`, и утренняя
  история повторится. Найдёт её опять гость с чеком.

---

## Часть 2. Собирает Spring

### Контейнер и бин

В Spring есть **контейнер** — объект, который создаёт другие объекты,
передаёт им зависимости и хранит их, пока программа работает.
Он как старший смены: до открытия ставит каждого на место, а стоп-лист
вешает один на всех. Другое его имя — **контекст приложения**, отсюда
тип `ApplicationContext`.

**Бин** (bean) — объект, который создал и хранит контейнер. В условиях
задач это сказано так: «объект, который создаёт и хранит приложение».

**Spring Boot** — Spring с готовыми настройками. Он одной строкой
**поднимает** контейнер, то есть создаёт его вместе со всеми бинами.
В `pom.xml` Boot уже вписал Initializr.

### @Component: «создай меня сам»

Как контейнер узнает, из каких классов делать бины? Их помечают:

```java
@Component                                               // «создай объект этого класса и храни его»
public class StopList {
    // … внутри всё как было
}
```

Строка с `@` — **аннотация**, пометка в коде. Сама она ничего не делает:
её читает тот, кому она адресована. Здесь это Spring.

Поставь `@Component` над `StopList`, `MenuBoard` и `CashBox`; над `Menu`
она уже есть. Больше в классах не меняется ничего. Над `Item` пометка
не нужна: позиция меню — это данные, её создаёт само меню.

При запуске Spring просматривает пакет приложения и всё, что внутри
него, и находит помеченные классы. Потом читает их конструкторы. Касса
просит `Menu` и `StopList` — значит, сначала нужны они. Spring создаст
меню и стоп-лист, а затем сам вызовет конструктор кассы и передаст их.

⚠️ В интернете ты увидишь `@Autowired` («дай сюда бин») над конструктором
или прямо над полем. Над единственным конструктором она не нужна: Spring
и так возьмёт его. А в полях зависимости не просят: создашь объект через
`new` — и такое поле останется пустым.

### Запуск

Открой `StoykaApplication` и допиши `main`:

```java
@SpringBootApplication                                   // «это приложение на Boot, бины ищи в моём пакете»
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);   // собрать всё

        StopList stopList = context.getBean(StopList.class);   // StopList.class — сам тип: дай такой бин
        MenuBoard board = context.getBean(MenuBoard.class);
        CashBox cashBox = context.getBean(CashBox.class);

        stopList.add("круассан");
        System.out.println(board.line("круассан"));
        System.out.println(cashBox.sell("круассан"));
        System.out.println(cashBox.sell("латте"));
    }
}
```

Ни одного `new` здесь нет. `SpringApplication.run` запускает Boot, тот
поднимает контейнер и возвращает его. `getBean` достаёт бин по типу.

Запусти `StoykaApplication` из IDE. Или из папки проекта — командой
`./mvnw spring-boot:run`, в PowerShell — `.\mvnw.cmd spring-boot:run`.
Сначала побегут строки **лога**: Boot пишет о своей работе. После них —
твои:

```
Экран: круассан — сегодня нет
Касса: круассан — не продаём
Касса: латте — 250 ₽, чек пробит
```

Вместо русских букв вопросики? Дело в кодировке консоли: запусти из IDE.
Программа сделала дело и завершилась. `HandMade` больше не нужен,
удали его.

💡 `getBean` здесь — окошко, чтобы заглянуть в контейнер снаружи.
Внутри программы так не делают: класс просит нужное в конструкторе.

### Увидеть сборку своими глазами

Поставь на минуту в конструктор каждого из четырёх классов строчку
вроде `System.out.println("создан CashBox");`. У `Menu` и `StopList`
конструктора нет — допиши его, с одной этой строчкой. А в `main` сразу
после `run` напечатай «дальше мой код». Вот что выйдет; лишнее из вывода
здесь убрано, а секунды у каждого свои:

```
создан Menu
создан StopList
создан CashBox
создан MenuBoard
… Started StoykaApplication in … seconds …
дальше мой код
```

Видно три вещи. Бины появились раньше первой строки твоего кода,
при запуске. Меню и стоп-лист созданы первыми, потому что нужны другим:
порядок нашёл Spring. И каждый создан один раз, хотя меню просили двое.

🔑 Spring создаёт обычный бин один раз и отдаёт всем, кто его просит,
один и тот же объект. Бариста пишет в тот самый стоп-лист, в который
смотрит касса.

⚠️ `new` при этом работает как всегда. Напишешь `new StopList()` —
получишь ещё один список, о котором Spring не знает, и утренняя история
вернётся. Если объект уже есть в контейнере, его просят, а не создают.

Строчки из конструкторов теперь убери.

---

## Часть 3. Когда дать нечего

### Забытая пометка

Убери `@Component` над `Menu` и запусти программу. Она не поднимется.
Найди в логе такой блок:

```
***************************
APPLICATION FAILED TO START
***************************

Description:

Parameter 0 of constructor in example.stoyka.CashBox required a bean of type 'example.stoyka.Menu'
that could not be found.


Action:

Consider defining a bean of type 'example.stoyka.Menu' in your configuration.
```

`Description` — что случилось: «параметру 0 конструктора `CashBox` нужен
бин типа `Menu`, а его нет». Параметры считают с нуля, так что речь
о первом. В консоли это одна строка, здесь она разбита. `Action` —
совет: опиши такой бин.

Причин обычно две. Либо над классом нет пометки, либо он лежит
не в пакете приложения, а рядом, скажем в `example.tools`: туда Spring
не заглядывает.

Ошибка удобная: приходит при запуске, до первого гостя, и называет
обоих — кто просил и чего не хватило. Верни `@Component` на место.

### А кто создал мой контроллер?

С этим вопросом сюда приходят из статей о вебе. **Контроллер** — класс,
который отвечает на запросы: гость открыл меню на телефоне, и ответ
собрал контроллер. Строки `new MenuController(…)` нигде нет, а он
работает.

Над ним стоит `@RestController`, а внутри этой аннотации спрятана
`@Component`. Для Spring это такой же класс, как касса: он создаст его
при запуске, один раз, и передаст в конструктор всё, что тот попросил.
`@Service` из тех же статей — тоже `@Component` под другим именем.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему касса продала круассан, хотя бариста внёс его в стоп-лист?
   В каком классе была ошибка?
2. Что значит «внедрение через конструктор»? Назови зависимости экрана.
3. Чем бин отличается от объекта, который ты создал через `new`?
4. Как Spring узнал, что меню нужно создать раньше кассы?
5. Почему над `Item` нет `@Component`?
6. Экран и касса просят `StopList`. Сколько стоп-листов создаст Spring?
   А если кто-то напишет `new StopList()`?
7. Программа не запустилась: кассе не хватило бина `StopList`. Что
   проверишь?
8. Кто создаёт контроллер веб-приложения и когда?

---

## Реши в кузнице

Задачи на то же самое — `@Component` и зависимости, которые приходят
через конструктор, — в кузнице Spring Context Forge на платформе
Hammerhall:

* [`AirCode0004`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0004) · по подписке;
* [`AucCode0005`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0005) · по подписке;
* [`AucCode0010`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0010) · по подписке.

## Что дальше

`@Component` ставят над своим классом. А если класс чужой и править его
нельзя? Об этом
[статья Б2 «Как сделать бином чужой класс»](https://hammerhall.io/ledger/spring/b2-foreign-class):
кассе понадобятся часы, а «Наковальне» — новая кофемашина.

## Первоисточники

* [Spring Framework: Introduction to the Spring IoC Container and Beans](https://docs.spring.io/spring-framework/reference/core/beans/introduction.html) —
  что такое контейнер и бин, словами авторов Spring;
* [Spring Framework: Classpath Scanning and Managed Components](https://docs.spring.io/spring-framework/reference/core/beans/classpath-scanning.html) —
  `@Component` и его родня, как Spring находит помеченные классы;
* [Spring Boot: Spring Beans and Dependency Injection](https://docs.spring.io/spring-boot/reference/using/spring-beans-and-dependency-injection.html) —
  бины и внедрение через конструктор глазами Boot, на одной странице.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б1 — это её полное
состояние: проект со start.spring.io (Maven, Spring Boot 4.2.x, Java 25,
без зависимостей) и шесть файлов. `pom.xml` — тот, что положил
Initializr, в нём ничего не меняется. Тест `StoykaApplicationTests`,
который тоже создал Initializr, не трогай: он проверяет, что приложение
поднимается.

```java
// src/main/java/example/stoyka/StoykaApplication.java
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.ApplicationContext;

@SpringBootApplication
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        StopList stopList = context.getBean(StopList.class);
        MenuBoard board = context.getBean(MenuBoard.class);
        CashBox cashBox = context.getBean(CashBox.class);

        stopList.add("круассан");
        System.out.println(board.line("круассан"));
        System.out.println(cashBox.sell("круассан"));
        System.out.println(cashBox.sell("латте"));
    }
}
```

```java
// src/main/java/example/stoyka/Item.java
package example.stoyka;

/** Позиция: напиток или десерт, цена за штуку в рублях, сколько штук. */
public record Item(String name, int price, int qty) {
}
```

```java
// src/main/java/example/stoyka/Menu.java
package example.stoyka;

import org.springframework.stereotype.Component;

import java.util.List;

/** Меню «Наковальни»: двенадцать позиций, цена за одну штуку. */
@Component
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

    /** Сколько стоит одна штука. */
    public int price(String name) {
        for (Item item : items) {
            if (item.name().equals(name)) {
                return item.price();
            }
        }
        throw new IllegalArgumentException("Нет в меню: " + name);
    }
}
```

```java
// src/main/java/example/stoyka/StopList.java
package example.stoyka;

import org.springframework.stereotype.Component;

import java.util.HashSet;
import java.util.Set;

/** Стоп-лист: что на сегодня кончилось. */
@Component
public class StopList {

    private final Set<String> names = new HashSet<>();

    /** Кончилось: больше не продаём. */
    public void add(String name) {
        names.add(name);
    }

    /** Кончилось ли. */
    public boolean contains(String name) {
        return names.contains(name);
    }
}
```

```java
// src/main/java/example/stoyka/MenuBoard.java
package example.stoyka;

import org.springframework.stereotype.Component;

/** Экран с меню над стойкой: что можно заказать и почём. */
@Component
public class MenuBoard {

    private final Menu menu;
    private final StopList stopList;

    public MenuBoard(Menu menu, StopList stopList) {
        this.menu = menu;
        this.stopList = stopList;
    }

    /** Строка экрана про одну позицию. */
    public String line(String name) {
        if (stopList.contains(name)) {
            return "Экран: " + name + " — сегодня нет";
        }
        return "Экран: " + name + " — " + menu.price(name) + " ₽";
    }
}
```

```java
// src/main/java/example/stoyka/CashBox.java
package example.stoyka;

import org.springframework.stereotype.Component;

/** Касса: пробивает чек. */
@Component
public class CashBox {

    private final Menu menu;
    private final StopList stopList;

    public CashBox(Menu menu, StopList stopList) {
        this.menu = menu;
        this.stopList = stopList;
    }

    /** Продать одну штуку: строка чека или отказ. */
    public String sell(String name) {
        if (stopList.contains(name)) {
            return "Касса: " + name + " — не продаём";
        }
        return "Касса: " + name + " — " + menu.price(name) + " ₽, чек пробит";
    }
}
```
