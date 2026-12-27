# Две кофемашины: какую получит бариста

> «Кто собрал программу» · статья Б3 · читать минут 15
>
> **Для кого.** Ты прочитал [статью Б2](https://hammerhall.io/ledger/spring/b2-foreign-class):
> умеешь описать бин методом `@Bean`, знаешь, что у бина есть имя,
> и у тебя есть песочница `stoyka`.
>
> **Что будет.** Почему приложение не запускается, когда подходят сразу
> два бина; как назвать тот, который нужен; какой конструктор возьмёт
> Spring, если у класса их два.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем выбирать из двух

По утрам у стойки очередь, и Марта, хозяйка «Наковальни», решила угощать
тех, кто ждёт, чёрным кофе. Для него купили вторую машину, капельную:
она варит сразу целый термос. Ты описал её в программе рядом с первой,
запустил — и программа не поднялась. А вчера работала.

Опечатки нет ни в одной строчке. Просто машин стало две, а бариста
по-прежнему просит «кофемашину». Какую из двух ему отдать, нигде
не сказано.

Пройдём этот путь по шагам, прочитаем ошибку и научим бариста просить
точнее.

---

## Часть 1. Бинов стало два

### Бариста просит машину

В статье Б2 кофемашину доставал из контейнера `main`. Но варит кофе
бариста. Заведём для него класс, и пусть машину просит он:

```java
@Component
public class Barista {

    private final CoffeeMachine machine;

    public Barista(CoffeeMachine machine) {              // дайте мне кофемашину
        this.machine = machine;
    }

    public String make(String drink) {
        return machine.brew(drink);
    }
}
```

Положи его рядом с кассой. В коротких примерах нет строк `import`,
полные файлы — в «Примере целиком» в конце статьи.

В `main` машина больше не нужна. Убери две строки про `CoffeeMachine`,
на их место поставь бариста:

```java
        Barista barista = context.getBean(Barista.class);
        System.out.println(barista.make("латте"));
```

```
Касса: латте — 250 ₽, чек пробит 26.12.2026 01:41
Машина: 01:41, латте, зерна 18 г
Кофемолка: 01:41, смолото 18 г
```

Бариста попросил `CoffeeMachine`. Такой бин в приложении один, его
Spring и отдал.

### Вторая машина

Капельную машину сделал тот же поставщик, и класс у неё тот же. Разница
в числе: на термос уходит 60 граммов зерна. Допиши в `StoykaConfig`
ещё один метод:

```java
    @Bean
    public CoffeeMachine dripMachine(Clock clock) {
        return new CoffeeMachine(clock, 60);             // 60 граммов на термос
    }
```

Теперь в приложении два бина типа `CoffeeMachine`. Имена у них разные,
по именам методов: `coffeeMachine` и `dripMachine`. Запусти программу.
Она не поднимется:

```
Description:

Parameter 0 of constructor in example.stoyka.Barista required a single bean, but 2 were found:
	- coffeeMachine: defined by method 'coffeeMachine' in class path resource
	  [example/stoyka/StoykaConfig.class]
	- dripMachine: defined by method 'dripMachine' in class path resource
	  [example/stoyka/StoykaConfig.class]

Action:

Consider marking one of the beans as @Primary, updating the consumer to accept multiple beans,
or using @Qualifier to identify the bean that should be consumed
```

Длинные строки здесь разбиты. `Description` говорит: «первому параметру
конструктора `Barista` нужен один бин, а нашлось два». Дальше оба
названы по имени, и у каждого указано, где он описан. Запомни это место:
имена из этого списка сейчас понадобятся.

У себя ты увидишь ещё несколько строк, про флаг `-parameters`. Это
настройка компилятора, и в твоём проекте она уже включена. Причина
у нас другая.

### Почему Spring не взял любую

Подходят обе машины, и для Spring они одинаковы: тип один, а что такое
«на заказ» и «в термос», он не знает. Возьми он машину наугад,
программа бы запустилась. Только в термос могло попасть 18 граммов зерна
вместо 60. Первой об этом узнала бы очередь.

Отказ при запуске лучше: его увидишь ты, а не гости.

Ошибка при этом не в `StoykaConfig`. Две машины в одном приложении друг
другу не мешают: пока никто не просит `CoffeeMachine`, программа спокойно
запускается. Споткнулся Spring на просьбе. Значит, и чинить будем того,
кто просит.

---

## Часть 2. Скажи, какую

### @Qualifier: «дайте ту, которую зовут…»

В `Action` три совета. Возьмём последний — пометку `@Qualifier`.
Её ставят перед параметром, а в скобках пишут имя бина:

```java
    public Barista(@Qualifier("coffeeMachine") CoffeeMachine machine) {   // машину с этим именем
        this.machine = machine;
    }
```

Просьба стала точнее. Раньше было «дайте кофемашину», теперь — «дайте
кофемашину, которую зовут `coffeeMachine`». Запусти: программа
поднялась, латте снова сварен на 18 граммах.

Посмотри, чего менять не пришлось. Обе машины описаны как были, класс
поставщика никто не трогал. Уточнилась одна просьба в одном
конструкторе.

### Обе машины сразу

Но бариста нужны обе машины. Пусть просит две, и у каждой просьбы будет
своё имя:

```java
@Component
public class Barista {

    private final CoffeeMachine bar;                     // напитки на заказ
    private final CoffeeMachine drip;                    // термос для очереди

    public Barista(@Qualifier("coffeeMachine") CoffeeMachine bar,
                   @Qualifier("dripMachine") CoffeeMachine drip) {
        this.bar = bar;
        this.drip = drip;
    }

    public String make(String drink) {
        return bar.brew(drink);
    }

    public String fillThermos() {
        return drip.brew("чёрный кофе");
    }
}
```

В `main` после латте добавь термос:

```java
        System.out.println(barista.make("латте"));       // эта строка уже есть
        System.out.println(barista.fillThermos());       // а эта новая
```

Касса и кофемолка печатают то же, что раньше, а машины — вот что:

```
Машина: 01:43, латте, зерна 18 г
Машина: 01:43, чёрный кофе, зерна 60 г
```

Каждая машина занята своим делом. Утром очередь пьёт чёрный кофе,
а бариста спокойно варит латте.

🔑 Spring подбирает бин по типу. Если подходит несколько, нужный
называют по имени.

Имя бина ты уже умеешь узнавать: это имя метода с `@Bean` или имя
класса с маленькой буквы. Есть и подсказка — список в тексте ошибки.

### Ошибка в имени

Имя в скобках — обычная строка, и компилятор её не проверяет. Ошибись
на букву: напиши `@Qualifier("dripMashine")`. Программа соберётся,
но не запустится:

```
Parameter 1 of constructor in example.stoyka.Barista required a bean of type
'vendor.coffee.CoffeeMachine' that could not be found.

The injection point has the following annotations:
	- @org.springframework.beans.factory.annotation.Qualifier("dripMashine")

The following candidates were found but could not be injected:
	- User-defined bean method 'coffeeMachine' in 'StoykaConfig'
	- User-defined bean method 'dripMachine' in 'StoykaConfig'
```

Первая фраза знакома по статье Б1: «такого бина нет». Странно читать
это, когда кофемашин в приложении две. Разгадка ниже, в пометке: Spring
искал машину с именем `dripMashine`, а такой действительно нет. Под ней
Boot перечислил те, что есть, но не подошли. Сверь имя с этим списком
и исправь.

💡 Первый совет из `Action`, `@Primary`, — это пометка над самим бином:
«этот — главный». У нас главной машины нет, у каждой своя работа.
Подробности —
[в документации Spring](https://docs.spring.io/spring-framework/reference/core/beans/annotation-config/autowired-primary.html).

---

## Часть 3. Два конструктора

### Тренировка на одной машине

По вечерам Марта ставит руку новым бариста. Машина для тренировки одна,
и программа к ней крошечная, без Spring. Она осталась со вчерашнего дня,
когда и `Barista` просил одну машину. Положи `Practice` рядом
с остальными классами:

```java
public class Practice {

    public static void main(String[] args) {
        Clock clock = Clock.system(ZoneId.of("Europe/Moscow"));
        Barista barista = new Barista(new CoffeeMachine(clock, 18));   // машина одна
        System.out.println(barista.make("капучино"));
    }
}
```

Сегодня она не компилируется: конструктор `Barista` ждёт две машины.
Вернём и прежний, с одной:

```java
    public Barista(CoffeeMachine only) {                 // одна машина — и на заказ, и в термос
        this(only, only);
    }
```

`this(…)` в первой строке конструктора вызывает другой конструктор
того же класса. Поля заполнит он, а машину мы передали дважды.

Запусти `Practice` зелёным треугольником рядом с её `main`. Она снова
работает:

```
Машина: 01:44, капучино, зерна 18 г
```

А теперь запусти `StoykaApplication`. Она упадёт, и на этот раз без
аккуратного блока с `Description`. В логе будет длинная простыня. Главное
в ней — конец первой строки:

```
Failed to instantiate [example.stoyka.Barista]: No default constructor found
```

«Не нашёл конструктора без параметров». Странно: такого конструктора
у `Barista` никогда не было, и Spring на это не жаловался.

### Какой конструктор возьмёт Spring

Раньше выбирать было не из чего. Конструктор один — Spring берёт его.
Когда их несколько, ему нужна подсказка:

| какие у класса конструкторы | что сделает Spring |
|---|---|
| один | возьмёт его |
| несколько, над одним стоит `@Autowired` | возьмёт помеченный |
| несколько, пометок нет | возьмёт пустой, без параметров; нет пустого — приложение не запустится |

У бариста третий случай. Поставь `@Autowired` над тем конструктором,
который нужен приложению:

```java
    @Autowired                                           // «приложение, собирай меня этим конструктором»
    public Barista(@Qualifier("coffeeMachine") CoffeeMachine bar,
                   @Qualifier("dripMachine") CoffeeMachine drip) {
        this.bar = bar;
        this.drip = drip;
    }
```

Приложение поднялось, обе машины на месте. `Practice` тоже работает:
она вызывает конструктор сама, через `new`, и пометок не читает. Для неё
выбор прост: сколько машин передали, такой конструктор и сработал.

В статье Б1 мы говорили, что над единственным конструктором `@Autowired`
не нужна. Это по-прежнему так. Её место здесь, где конструкторов больше
одного.

⚠️ Самая коварная строка таблицы — третья. Будь у `Barista` пустой
конструктор, ошибки ты бы не увидел: Spring молча взял бы его.
Приложение запустилось бы, но `coffeeMachine` и `dripMachine` бариста
бы не получил. Если класс не видит бинов, которые ему положены, посчитай
его конструкторы.

💡 Над чужим классом `@Autowired` не поставить. Если конструкторов у него
несколько, `@Import` из статьи Б2 споткнётся так же. Опиши такой класс
методом `@Bean`: там `new` пишешь ты сам. Какой конструктор вызвал, такой
и сработал.

### Три ошибки запуска

За три статьи набралось три отказа. Вот как их различать:

| что написано | что случилось | что делать |
|---|---|---|
| `required a bean of type … that could not be found` | подходящего бина нет | опиши бин; если стоит `@Qualifier`, проверь имя |
| `required a single bean, but 2 were found` | подходят несколько | назови нужный: `@Qualifier` |
| `No default constructor found` | конструкторов несколько, и ни один не помечен | поставь `@Autowired` над нужным |

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Ты добавил в `StoykaConfig` верный метод, а программа перестала
   запускаться. Почему?
2. В приложении две кофемашины, и никто их не просит. Запустится ли оно?
3. Почему Spring не берёт наугад любую из двух подходящих машин?
4. Что значит `@Qualifier("dripMachine")` перед параметром? Откуда
   взялось это имя?
5. Имя в `@Qualifier` написано с ошибкой. Кто её заметит и когда?
6. Когда над конструктором нужна `@Autowired`, а когда нет?
7. У класса два конструктора, один из них пустой, пометок нет. Каким
   Spring создаст объект? Чем это опасно?
8. Почему программе `Practice` всё равно, над каким конструктором стоит
   `@Autowired`?

---

## Реши в кузнице

Задачи на то же самое — какой конструктор возьмёт Spring и под каким
именем лежит бин — в кузнице Spring Context Forge на платформе
Hammerhall:

* [`AirCode0005`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0005) · по подписке;
* [`AucCode0006`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0006) · по подписке;
* [`AucCode0007`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0007) · по подписке.

## Что дальше

Сколько граммов класть на порцию, записано прямо в коде. Привезут другое
зерно — число станет другим, и ради него придётся править класс.
В [статье Б4 «Первая настройка: сколько граммов на порцию»](https://hammerhall.io/ledger/spring/b4-first-setting)
оно переедет в файл настроек.

## Первоисточники

* [Spring Framework: Fine-tuning Annotation-based Autowiring with Qualifiers](https://docs.spring.io/spring-framework/reference/core/beans/annotation-config/autowired-qualifiers.html) —
  всё о `@Qualifier`, на примере каталога фильмов;
* [Spring Framework: Using @Autowired](https://docs.spring.io/spring-framework/reference/core/beans/annotation-config/autowired.html) —
  какой конструктор берёт Spring, когда их несколько;
* [Spring Boot: Spring Beans and Dependency Injection](https://docs.spring.io/spring-boot/reference/using/spring-beans-and-dependency-injection.html) —
  короткий пример класса с двумя конструкторами.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б3 — это её полное состояние.
Из статей Б1 и Б2 без изменений остаются `Item`, `Menu`, `StopList`,
`MenuBoard`, `CashBox` и оба класса поставщика, `CoffeeMachine`
и `Grinder`. В `StoykaConfig` прибавилась вторая машина. Новые классы —
`Barista` и `Practice`. `pom.xml` прежний.

```java
// src/main/java/example/stoyka/StoykaApplication.java
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.ApplicationContext;
import vendor.coffee.Grinder;

@SpringBootApplication
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        CashBox cashBox = context.getBean(CashBox.class);
        System.out.println(cashBox.sell("латте"));

        Barista barista = context.getBean(Barista.class);
        System.out.println(barista.make("латте"));
        System.out.println(barista.fillThermos());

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

/** Бины из чужих классов: часы, кофемашины, кофемолка. */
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

    @Bean
    public CoffeeMachine dripMachine(Clock clock) {
        return new CoffeeMachine(clock, 60);
    }
}
```

```java
// src/main/java/example/stoyka/Barista.java
package example.stoyka;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.stereotype.Component;
import vendor.coffee.CoffeeMachine;

/** Бариста: варит на двух машинах. */
@Component
public class Barista {

    private final CoffeeMachine bar;
    private final CoffeeMachine drip;

    /** Машина одна: на ней варят и на заказ, и в термос. */
    public Barista(CoffeeMachine only) {
        this(only, only);
    }

    /** Две машины: этим конструктором бариста собирает приложение. */
    @Autowired
    public Barista(@Qualifier("coffeeMachine") CoffeeMachine bar,
                   @Qualifier("dripMachine") CoffeeMachine drip) {
        this.bar = bar;
        this.drip = drip;
    }

    /** Напиток на заказ. */
    public String make(String drink) {
        return bar.brew(drink);
    }

    /** Термос чёрного кофе для тех, кто ждёт в очереди. */
    public String fillThermos() {
        return drip.brew("чёрный кофе");
    }
}
```

```java
// src/main/java/example/stoyka/Practice.java
package example.stoyka;

import vendor.coffee.CoffeeMachine;

import java.time.Clock;
import java.time.ZoneId;

/** Тренировка для новых бариста: одна машина, без Spring. */
public class Practice {

    public static void main(String[] args) {
        Clock clock = Clock.system(ZoneId.of("Europe/Moscow"));
        Barista barista = new Barista(new CoffeeMachine(clock, 18));
        System.out.println(barista.make("капучино"));
    }
}
```
