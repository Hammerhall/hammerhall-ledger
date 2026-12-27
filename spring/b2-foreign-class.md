# Как сделать бином чужой класс

> «Кто собрал программу» · статья Б2 · читать минут 15
>
> **Для кого.** Ты прочитал [статью Б1](https://hammerhall.io/ledger/spring/b1-who-creates):
> знаешь, что такое бин и `@Component`, и у тебя есть песочница `stoyka`.
>
> **Что будет.** Как описать бин методом, когда пометить класс нельзя;
> откуда такой метод берёт то, что ему нужно; что Spring находит сам,
> а о чём ему надо сказать.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем нужны чужие классы

К Марте, хозяйке «Наковальни», вернулся гость с чеком: говорит, за латте
с него взяли дважды. Чек есть, а когда его пробили, не написано —
ни даты, ни времени. Найти продажу не вышло. Марта просит тебя: пусть
на чеке стоит время.

Время кассе подскажут часы, и писать их не придётся. В Java есть класс
`Clock` из пакета `java.time`: у него спрашивают, который час. Но
в статье Б1 бин получался из класса с пометкой `@Component`, а сюда её
не поставить. Код `Clock` не твой, он лежит внутри Java.

С той же бедой придёт и новая кофемашина: её класс прислал поставщик.
В этой статье сделаем бины из классов, в которых нельзя поменять
ни строчки.

---

## Часть 1. Часы для кассы

### Касса просит часы

Часы касса просит так же, как меню и стоп-лист, — в конструкторе:

```java
@Component
public class CashBox {

    private final Menu menu;
    private final StopList stopList;
    private final Clock clock;                           // часы: у них спрашивают время

    public CashBox(Menu menu, StopList stopList, Clock clock) {
        this.menu = menu;
        this.stopList = stopList;
        this.clock = clock;
    }

    public String sell(String name) {
        if (stopList.contains(name)) {
            return "Касса: " + name + " — не продаём";
        }
        String time = LocalDateTime.now(clock).format(DateTimeFormatter.ofPattern("dd.MM.yyyy HH:mm"));
        return "Касса: " + name + " — " + menu.price(name) + " ₽, чек пробит " + time;
    }
}
```

`LocalDateTime.now(clock)` — дата и время, которые сейчас показывают
эти часы. `ofPattern` говорит, как их записать: день, месяц, год, часы
и минуты. Строк `import` в коротких примерах нет, полные файлы —
в «Примере целиком» в конце статьи.

💡 Есть и просто `LocalDateTime.now()`, без часов. Часовой пояс тогда
возьмётся из настроек компьютера, и время на чеке будет зависеть от того,
где запустили программу. Чем это плохо, увидишь в разделе «Какие часы
взять».

Запусти программу. Она не поднимется, и ошибка уже знакомая:

```
Parameter 2 of constructor in example.stoyka.CashBox required a bean of type 'java.time.Clock'
that could not be found.
```

В консоли это одна строка, здесь она разбита. Кассе нужен бин `Clock`,
а его нет. Заодно посмотри, чего делать не пришлось: искать по программе
`new CashBox(…)` и дописывать туда часы. Кассу создаёт Spring, и новый
параметр он увидел сам.

### @Configuration и @Bean

Как сделать часы, расскажем Spring сами — напишем для этого метод:

```java
@Configuration                                           // «в этом классе описаны бины»
public class StoykaConfig {

    @Bean                                                // «то, что вернёт метод, — бин»
    public Clock clock() {
        return Clock.system(ZoneId.of("Europe/Moscow")); // часы по московскому времени
    }
}
```

Класс с пометкой `@Configuration` называют **конфигурацией**: в нём
написано, что есть в приложении. Пометка `@Bean` над методом значит:
«вызови меня и храни то, что я верну». Вызывает метод Spring, один раз,
при запуске. Дальше это бин, как любой другой: часы в приложении одни,
и получит их каждый, кто попросит `Clock`.

Положи `StoykaConfig` рядом с остальными классами. Spring найдёт его
сам: внутри `@Configuration` тоже спрятана `@Component`. А в `main`
оставь одну кассу:

```java
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        CashBox cashBox = context.getBean(CashBox.class);
        System.out.println(cashBox.sell("латте"));
```

```
Касса: латте — 250 ₽, чек пробит 26.12.2026 01:19
```

Кофейня в этот час закрыта: чек пробный. У тебя время будет своё.

### Какие часы взять

⚠️ Часы бывают разные. `Clock.systemDefaultZone()` — «часы с поясом
компьютера». На ноутбуке в Москве разницы не заметить. А серверы часто
живут по UTC, всемирному времени, и оно отстаёт от московского на три
часа. Вот тот же чек, пробитый в ту же минуту на таком сервере:

```
Касса: латте — 250 ₽, чек пробит 25.12.2026 22:19
```

На чеке не только другой час, но и вчерашнее число. То же напечатал бы
`LocalDateTime.now()`. Поэтому пояс кофейни называем прямо,
в конфигурации. Хочешь увидеть разницу у себя — поставь на минуту
`Clock.system(ZoneId.of("UTC"))`.

---

## Часть 2. Кофемашина от поставщика

### Бину нужен другой бин

«Наковальня» купила кофемашину. Вместе с ней поставщик прислал класс
`CoffeeMachine` из своего пакета, `vendor.coffee`. Возьми
`CoffeeMachine.java` и `Grinder.java` из «Примера целиком» и положи
в `src/main/java/vendor/coffee`; этих папок ещё нет, создай их. В жизни
такие классы приходят готовой библиотекой, поэтому и здесь договоримся:
менять в них нельзя ничего.

Конструктор у машины такой:

```java
public CoffeeMachine(Clock clock, int grams)             // часы и граммы зерна на порцию
```

Часы в приложении уже есть. А граммы — просто число, и Spring его
не угадает: его назначает бариста. Значит, снова нужен метод,
в `StoykaConfig`:

```java
    @Bean
    public CoffeeMachine coffeeMachine(Clock clock) {    // «дайте мне часы»
        return new CoffeeMachine(clock, 18);             // 18 граммов на порцию
    }
```

Параметр у метода `@Bean` работает как параметр конструктора. Spring
видит `Clock`, находит такой бин и передаёт его методу. Порядок опять
за ним: сначала часы, потом машина.

Внутри метода — обычная Java. Там может быть и одна строка, и десять:
создать объект, что-то в него добавить, вернуть. Бином станет то, что
метод вернул.

### Одни часы на всех

Допиши в `main` кофемашину:

```java
        CoffeeMachine machine = context.getBean(CoffeeMachine.class);
        System.out.println(machine.brew("латте"));
```

```
Касса: латте — 250 ₽, чек пробит 26.12.2026 01:19
Машина: 01:19, латте, зерна 18 г
```

А теперь опыт. Замени в `StoykaConfig` идущие часы на стоячие:

```java
        return Clock.fixed(Instant.parse("2026-12-26T05:40:00Z"), ZoneId.of("Europe/Moscow"));
```

`Clock.fixed` — часы, которые всегда показывают одно и то же. `Instant` —
момент времени, он тоже из пакета `java.time`. Буква `Z` значит UTC, так
что в Москве на этих часах 08:40:

```
Касса: латте — 250 ₽, чек пробит 26.12.2026 08:40
Машина: 08:40, латте, зерна 18 г
```

Поменялась одна строка в одном классе, а время стало другим у всех.
Ни касса, ни машина об этом не знают: они просили часы и получили часы.

🔑 Класс говорит, что ему нужно. Что он получит, решает конфигурация.

Верни `Clock.system(…)`: чек со стоячими часами Марте не поможет.

### У бина есть имя

Каждый бин лежит в приложении под своим именем. Spring придумывает
его сам:

| как описан бин | откуда имя | пример |
|---|---|---|
| метод с `@Bean` | имя метода | `clock`, `coffeeMachine` |
| класс с `@Component` | имя класса с маленькой буквы | `cashBox`, `stopList` |

Можно назвать и по-своему: `@Bean("barMachine")` или
`@Component("mainCash")`. По имени бин тоже можно попросить у контейнера:
`context.getBean("cashBox")`. А для параметра конструктора Spring ищет
бин по типу. Пока бин каждого типа один, имя тут ни на что не влияет;
оно понадобится, когда кофемашин станет две.

---

## Часть 3. Что Spring находит сам

### Где он ищет

`StoykaConfig` Spring нашёл сам, а классы поставщика — нет. Он
просматривает пакет, где лежит `StoykaApplication`, и всё, что внутри:
`example.stoyka`, потом, скажем, `example.stoyka.report`. Пакет
`vendor.coffee` снаружи. Да и пометок на этих классах нет.

Включает поиск аннотация `@ComponentScan` над конфигурацией:
«просмотри мой пакет». Ты её не писал, потому что она уже есть внутри
`@SpringBootApplication`.

### @Import: «возьми и этот класс»

Вместе с машиной приехала кофемолка. Её конструктор просит только часы:

```java
public Grinder(Clock clock)
```

Можно снова написать метод с `@Bean`. Но рассказывать в нём нечего: всё,
что нужно кофемолке, в приложении уже есть. Достаточно назвать класс:

```java
@Configuration
@Import(Grinder.class)                                   // «сделай бином и этот класс»
public class StoykaConfig {
    // … методы clock() и coffeeMachine() как были
}
```

Spring прочитает конструктор `Grinder` и соберёт кофемолку сам,
как собирал кассу. Пометка на классе для этого не нужна. Имя у такого
бина длинное — полное имя класса, `vendor.coffee.Grinder`. Допиши
в `main` кофемолку и запусти всё вместе:

```java
        Grinder grinder = context.getBean(Grinder.class);
        System.out.println(grinder.grind(18));
```

```
Касса: латте — 250 ₽, чек пробит 26.12.2026 01:19
Машина: 01:19, латте, зерна 18 г
Кофемолка: 01:19, смолото 18 г
```

С кофемашиной так не выйдет. Проверь: убери метод `coffeeMachine`,
а в `@Import` назови оба класса, списком в фигурных скобках —
`@Import({Grinder.class, CoffeeMachine.class})`. Приложение
не запустится:

```
Parameter 1 of constructor in vendor.coffee.CoffeeMachine required a bean of type 'int'
that could not be found.
```

Spring искал число граммов среди бинов и не нашёл. Взяться ему
неоткуда, пока ты сам его не назовёшь. Верни метод и прежний `@Import`.

Тем же `@Import` подключают и целую конфигурацию из чужого пакета.
Скажем, поставщик прислал бы свою — `VendorConfig`. Тогда хватило бы
`@Import(VendorConfig.class)`: всё, что описано в ней методами `@Bean`,
появилось бы и в твоём приложении.

### Что когда

| какой класс | как сделать из него бин |
|---|---|
| свой | `@Component` над классом |
| чужой, и всё, что ему нужно, — бины | `@Import(Класс.class)` над конфигурацией |
| чужой, и нужны данные: число, строка, пояс | метод с `@Bean` в конфигурации |

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему `Clock` нельзя сделать бином с помощью `@Component`?
2. Кто вызывает метод `clock()` и сколько раз? Что станет бином?
3. Касса стала просить часы. Почему не пришлось искать `new CashBox(…)`?
4. На чеке время на три часа меньше, чем на часах в зале. Где искать
   ошибку?
5. Откуда метод `coffeeMachine(Clock clock)` берёт часы?
6. Почему кофемолке хватило `@Import`, а кофемашине нужен метод?
7. Как зовут бин кассы и бин часов? Откуда взялись эти имена?
8. Класс с `@Component` лежит в пакете `vendor.coffee`. Найдёт ли его
   Spring? Что делать?

---

## Реши в кузнице

Задачи на то же самое — `@Configuration`, методы `@Bean`, `@Import`
и имена бинов — в кузнице Spring Context Forge на платформе Hammerhall:

* [`AucCode0001`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0001) · по подписке;
* [`AirCode0003`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0003) · по подписке;
* [`AucCode0008`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0008) · по подписке;
* [`AirCode0007`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0007) · по подписке.

## Что дальше

Кофейня купит вторую кофемашину. Бинов одного типа станет два, и Spring
остановится на вопросе: какую из них отдать? Ответит
[статья Б3 «Две кофемашины: какую получит бариста»](https://hammerhall.io/ledger/spring/b3-two-of-a-kind).

## Первоисточники

* [Spring Framework: Basic Concepts: @Bean and @Configuration](https://docs.spring.io/spring-framework/reference/core/beans/java/basic-concepts.html) —
  что значат обе пометки, на самом коротком примере;
* [Spring Framework: Using the @Bean Annotation](https://docs.spring.io/spring-framework/reference/core/beans/java/bean-annotation.html) —
  параметры метода, имя бина и всё остальное о `@Bean`;
* [Spring Framework: Composing Java-based Configurations](https://docs.spring.io/spring-framework/reference/core/beans/java/composing-configuration-classes.html) —
  `@Import` и приложение из нескольких конфигураций;
* [Java 25: java.time.Clock](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/time/Clock.html) —
  какие бывают часы: `system`, `systemDefaultZone`, `fixed`.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б2 — это её полное состояние.
От статьи Б1 без изменений остаются `Item`, `Menu`, `StopList`
и `MenuBoard`. Касса научилась ставить на чек время. Новые — конфигурация
`StoykaConfig` и два класса поставщика в пакете `vendor.coffee`.
`pom.xml` прежний.

```java
// src/main/java/example/stoyka/StoykaApplication.java
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.ApplicationContext;
import vendor.coffee.CoffeeMachine;
import vendor.coffee.Grinder;

@SpringBootApplication
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        CashBox cashBox = context.getBean(CashBox.class);
        System.out.println(cashBox.sell("латте"));

        CoffeeMachine machine = context.getBean(CoffeeMachine.class);
        System.out.println(machine.brew("латте"));

        Grinder grinder = context.getBean(Grinder.class);
        System.out.println(grinder.grind(18));
    }
}
```

```java
// src/main/java/example/stoyka/StoykaConfig.java
package example.stoyka;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;
import vendor.coffee.CoffeeMachine;
import vendor.coffee.Grinder;

import java.time.Clock;
import java.time.ZoneId;

/** Бины из чужих классов: часы, кофемашина, кофемолка. */
@Configuration
@Import(Grinder.class)
public class StoykaConfig {

    @Bean
    public Clock clock() {
        return Clock.system(ZoneId.of("Europe/Moscow"));
    }

    @Bean
    public CoffeeMachine coffeeMachine(Clock clock) {
        return new CoffeeMachine(clock, 18);
    }
}
```

```java
// src/main/java/example/stoyka/CashBox.java
package example.stoyka;

import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

/** Касса: пробивает чек с датой и временем. */
@Component
public class CashBox {

    private final Menu menu;
    private final StopList stopList;
    private final Clock clock;

    public CashBox(Menu menu, StopList stopList, Clock clock) {
        this.menu = menu;
        this.stopList = stopList;
        this.clock = clock;
    }

    /** Продать одну штуку: строка чека или отказ. */
    public String sell(String name) {
        if (stopList.contains(name)) {
            return "Касса: " + name + " — не продаём";
        }
        String time = LocalDateTime.now(clock).format(DateTimeFormatter.ofPattern("dd.MM.yyyy HH:mm"));
        return "Касса: " + name + " — " + menu.price(name) + " ₽, чек пробит " + time;
    }
}
```

```java
// src/main/java/vendor/coffee/CoffeeMachine.java
package vendor.coffee;

import java.time.Clock;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;

/** Кофемашина. Класс прислал поставщик: в нём ничего не меняем. */
public class CoffeeMachine {

    private final Clock clock;
    private final int grams;

    public CoffeeMachine(Clock clock, int grams) {
        this.clock = clock;
        this.grams = grams;
    }

    /** Сварить один напиток: строка на экранчике машины. */
    public String brew(String drink) {
        String time = LocalTime.now(clock).format(DateTimeFormatter.ofPattern("HH:mm"));
        return "Машина: " + time + ", " + drink + ", зерна " + grams + " г";
    }
}
```

```java
// src/main/java/vendor/coffee/Grinder.java
package vendor.coffee;

import java.time.Clock;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;

/** Кофемолка того же поставщика: в классе ничего не меняем. */
public class Grinder {

    private final Clock clock;

    public Grinder(Clock clock) {
        this.clock = clock;
    }

    /** Смолоть: строка на экранчике кофемолки. */
    public String grind(int grams) {
        String time = LocalTime.now(clock).format(DateTimeFormatter.ofPattern("HH:mm"));
        return "Кофемолка: " + time + ", смолото " + grams + " г";
    }
}
```
