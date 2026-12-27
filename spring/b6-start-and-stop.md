# От запуска до закрытия

> «Кто собрал программу» · статья Б6 · читать минут 20
>
> **Для кого.** Ты прочитал [статью Б5](https://hammerhall.io/ledger/spring/b5-test-profile):
> знаешь, что такое бин, настройка и профиль, и у тебя есть
> песочница `stoyka`.
>
> **Что будет.** Что успевает сделать `run` до первой строки твоего кода;
> как создать объект не при запуске, а по просьбе, и как — каждый раз
> новый; кто прогреет кофемашину утром и промоет вечером.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем знать, что когда происходит

Марта, хозяйка «Наковальни», придумала дегустационный набор: эспрессо,
американо и раф стоят на стойке, и любой гость может попробовать
по глотку. В программе прибавились набор и подписи на стаканах,
и в первый же день случились три неприятности:

* набор сварился сам, ещё до открытия, хотя его никто не просил.
  К первому гостю он остыл, и 54 грамма зерна пропали;
* гость заказал чай, а на стакане было написано «латте, чай»;
* первый латте вышел холодным, и термос для очереди тоже: машины никто
  не прогрел. А вечером их забыли промыть.

Каждый класс по отдельности написан верно. Дело в другом: **когда**
приложение создаёт объекты, сколько их делает и что с ними бывает
в конце. Разберём три случая по порядку.

---

## Часть 1. Что делает run

### Набор, который сварился сам

Создать набор — значит сварить три чашки. Поэтому варит их конструктор:

```java
@Component
public class TastingSet {

    public TastingSet(@Qualifier("coffeeMachine") CoffeeMachine machine) {   // набору нужна кофемашина
        System.out.println(machine.brew("эспрессо"));
        System.out.println(machine.brew("американо"));
        System.out.println(machine.brew("раф"));
    }

    public String serve() {                              // подать гостю
        return "Набор: эспрессо, американо, раф — пробуйте";
    }
}
```

Строк `import` в коротких примерах нет, полные файлы — в «Примере
целиком» в конце статьи.

В `main` оставь только запуск и две отметки, до него и после:

```java
        System.out.println("до run");
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);
        System.out.println("после run");
```

Вот что выйдет. Строки лога здесь укорочены, часть убрана, а время
у тебя будет своё:

```
до run
… Starting StoykaApplication using Java 25.0.4 …
Машина: 06:10, эспрессо, зерна 18 г
Машина: 06:10, американо, зерна 18 г
Машина: 06:10, раф, зерна 18 г
… Started StoykaApplication in … seconds …
после run
```

Набор у приложения никто не просил, а зерно уже смолото.

### Четыре шага запуска

Между «до run» и «после run» Boot успевает многое. Главное — четыре шага:

1. **Читает настройки:** файл `application.yml`, переменные окружения
   и аргументы запуска.
2. **Составляет список бинов.** Просматривает твой пакет, находит классы
   с пометками и методы `@Bean`. Объектов ещё нет, есть только описания:
   что создать и что для этого нужно.
3. **Создаёт бины по списку.** Все, один за другим. Если бину нужен
   другой, сначала создаёт тот.
4. **Пишет в лог `Started …`** и возвращает готовый контейнер. Дальше
   работает твой код.

Набор попал в список на втором шаге, а сварился на третьем. Просить его
для этого не нужно: по умолчанию Spring создаёт все бины сразу.

Так задумано не зря. Программа либо собралась целиком, либо
не поднялась. В статье Б1 забытую пометку над меню нашёл запуск, а не
гость у кассы. Меню, касса и часы нужны каждый день — пусть создаются
с утра. А набор просят не всегда, и варить его заранее незачем.

---

## Часть 2. Не при запуске, а по просьбе

### @Lazy: «подожди, пока попросят»

Поставь над набором ещё одну пометку:

```java
@Component
@Lazy                                                    // «создай, когда попросят в первый раз»
public class TastingSet {
    // … внутри всё как было
}
```

По-английски lazy — «ленивый»; так и говорят: **ленивый бин**. Допиши
в `main`, после отметки «после run», две просьбы подряд:

```java
        TastingSet set = context.getBean(TastingSet.class);              // попросили в первый раз
        System.out.println(set.serve());
        System.out.println(context.getBean(TastingSet.class).serve());   // и ещё раз
```

```
до run
… Started StoykaApplication in … seconds …
после run
Машина: 06:10, эспрессо, зерна 18 г
Машина: 06:10, американо, зерна 18 г
Машина: 06:10, раф, зерна 18 г
Набор: эспрессо, американо, раф — пробуйте
Набор: эспрессо, американо, раф — пробуйте
```

Запуск прошёл без единой чашки. Набор сварили, когда его попросили,
и один раз: на вторую просьбу Spring отдал тот же объект. Бин как был
один на всё приложение, так и остался. Сдвинулось только время, когда
он появился.

Над методом `@Bean` пометка `@Lazy` значит то же самое: метод вызовут,
когда бин попросят впервые.

### Одна настройка на всё приложение

Иногда подождать могут все бины. Скажем, ты правишь кассу
и перезапускаешь программу по двадцать раз в день. Экран, бариста и обе
машины в это время не нужны, а создаются каждый раз. Ставить `@Lazy`
над каждым классом ради этого не придётся: у Boot есть такая настройка.
Впиши её первой строкой в `application.yml`:

```yaml
spring.main.lazy-initialization: true
```

Именно первой. В конце файла идёт часть для слова `feedback`, и там
настройка действовала бы только вместе с ним.

Теперь на третьем шаге не создаётся ни один твой бин. Проверь на наборе:
сними с него на минуту `@Lazy` и запусти программу. До строки
«после run» всё равно не сварено ни одной чашки.

А если бы `main` просил только кассу, появились бы касса, меню, стоп-лист
и часы: без них ей не обойтись. Экран, бариста и обе машины никому
не понадобились бы, значит, их бы и не было.

По умолчанию настройка выключена, и в рабочей программе её включают
редко: пусть лучше всё соберётся до первого гостя. Попробовал — убери
строку и верни набору `@Lazy`.

---

## Часть 3. Каждому — новый

### Один стакан на двоих

На бумажном стакане бариста пишет, что налил и когда. Время нужно
брать у часов, а часы — бин. Кажется логичным сделать бином и стакан:

```java
@Component
public class Cup {

    private final Clock clock;
    private final List<String> marks = new ArrayList<>();        // что написано на стакане

    public Cup(Clock clock) {
        this.clock = clock;
    }

    public void pour(String drink) {                             // налить и подписать
        String time = LocalTime.now(clock).format(DateTimeFormatter.ofPattern("HH:mm"));
        marks.add(drink + " " + time);
    }

    public String label() {
        return "Стакан: " + String.join(", ", marks);            // все надписи через запятую
    }
}
```

Отметки и набор из `main` убери. Пусть после запуска придут двое гостей,
и для каждого мы попросим стакан:

```java
        Cup first = context.getBean(Cup.class);                  // первому гостю
        first.pour("латте");
        System.out.println(first.label());

        Cup second = context.getBean(Cup.class);                 // второму
        second.pour("чай");
        System.out.println(second.label());
```

```
Стакан: латте 06:10
Стакан: латте 06:10, чай 06:10
```

Второй гость получил стакан первого. Ошибки у Spring здесь нет: бин
он создаёт один раз, и обе просьбы вернули один и тот же объект. Для
стоп-листа это то, что надо. Для стакана — нет.

### @Scope: сколько объектов нужно

Сколько объектов создать и как долго каждый из них отдавать, решает
**область** бина (scope). Пока ты ничего не написал, область —
`singleton`: один объект на всё приложение. Стакану нужна другая,
`prototype`: новый объект на каждую просьбу.

```java
@Component
@Scope("prototype")                                              // «каждый раз новый»
public class Cup {
    // … внутри всё как было
}
```

```
Стакан: латте 06:10
Стакан: чай 06:10
```

Теперь стаканов два. При запуске Spring их не создаёт: пока никто
не попросил, нет ни одного. А часы каждому новому стакану он передаст
сам.

Пометку `@Scope` можно поставить и над методом `@Bean`. Тогда метод
вызовут не один раз, а на каждую просьбу.

💡 Нужно такое редко. Позиций меню `Item` тоже много, но от приложения
им ничего не нужно, и их создают обычным `new`. Область меняют, когда
объекту нужны другие бины, а делить его на всех нельзя.

Здесь стакан просит `main`. О бине, который раздаёт стаканы сам, —
в продолжении серии.

### Что когда

| над классом или методом | когда создадут | сколько объектов |
|---|---|---|
| ничего | при запуске | один |
| `@Lazy` | при первой просьбе | один |
| `@Scope("prototype")` | при каждой просьбе | столько, сколько просьб |

---

## Часть 4. Прогреть и промыть

### Холодный латте

Поставщик прислал новую версию класса `CoffeeMachine`, а к ней —
инструкцию. До первой чашки машину один раз прогревают, после последней
один раз промывают. Для этого в классе есть два метода: `warmUp()`
и `rinse()`. Возьми новый `CoffeeMachine.java` из «Примера целиком»
и положи на место старого.

Менять в нём по-прежнему нельзя ничего. В `main` пусть пройдёт один
короткий день: бариста наполнит термос для очереди и сварит латте.

```java
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);
        System.out.println("Дверь открыта");

        Barista barista = context.getBean(Barista.class);
        CashBox cashBox = context.getBean(CashBox.class);
        System.out.println(barista.fillThermos());
        System.out.println(cashBox.sell("латте"));
        System.out.println(barista.make("латте"));

        System.out.println("Дверь закрыта");
```

```
Дверь открыта
Машина: 06:10, чёрный кофе, зерна 60 г, вода холодная
Касса: латте — 250 ₽, чек пробит 26.12.2026 06:10
Машина: 06:10, латте, зерна 18 г, вода холодная
Дверь закрыта
```

Вода холодная у обеих машин. Тест `PortionTest` из статьи Б5 теперь тоже
упадёт: строка машины кончается уже не граммами.

Можно позвать `warmUp()` у каждой машины в `main`, сразу после `run`.
Но к этому времени бины уже созданы, и кто-то из них мог сварить кофе
раньше: без `@Lazy` это сделал бы набор, и все три чашки вышли бы
холодными. А вечером нужно ещё не забыть про `rinse()`. Пусть об этом
помнит тот, кто машины создал, — приложение.

### Первое дело и последнее

В `StoykaConfig` уже написано, как машины создать. Допиши там же, с чего
каждой начинать и чем заканчивать:

```java
    @Bean(initMethod = "warmUp", destroyMethod = "rinse")        // первое дело и последнее
    public CoffeeMachine coffeeMachine(Clock clock, @Value("${machine.grams}") int grams) {
        return new CoffeeMachine(clock, grams);
    }

    @Bean(initMethod = "warmUp", destroyMethod = "rinse")        // и у капельной то же самое
    public CoffeeMachine dripMachine(Clock clock) {
        return new CoffeeMachine(clock, 60);
    }
```

`initMethod` Spring вызовет, как только машина создана, и лишь потом
отдаст её тем, кто просил. `destroyMethod` — когда приложение
закрывается. Класс поставщика ты не трогаешь, только называешь его
методы. Запусти тот же день ещё раз:

```
Машина: прогрета
Машина: прогрета
… Started StoykaApplication in … seconds …
Дверь открыта
Машина: 06:11, чёрный кофе, зерна 60 г
Касса: латте — 250 ₽, чек пробит 26.12.2026 06:11
Машина: 06:11, латте, зерна 18 г
Дверь закрыта
Машина: промыта
Машина: промыта
```

Ни `warmUp()`, ни `rinse()` в `main` нет. Прогрели машины на третьем шаге
запуска, до строки `Started`. А промыли, когда `main` уже закончился.
И `PortionTest` снова проходит.

Имена методов здесь — обычные строки, как имя в `@Qualifier`. Опечатку
найдёт не компилятор, а запуск. Напиши над `coffeeMachine` слово
`"warmup"`, с маленькой `u`, — и программа не поднимется. Причина опять
в последней строке `Caused by`:

```
Could not find an init method named 'warmup' on bean with name 'coffeeMachine'
```

🔑 Когда создать объект, сколько раз и чем с ним закончить — всё это
говорит описание бина. Сам объект об этом не знает.

Осталась тренировка из статьи Б3, `Practice`. Там машину создаёшь ты, через
`new`, и Spring о ней не знает. Поэтому греть и промывать её тоже тебе:
`warmUp()` — до капучино, `rinse()` — после. Готовый класс возьми
в «Примере целиком».

### Когда приложение закрывается

Последняя строка `main` выполнена, больше делать нечего — программа
завершается. Перед этим Boot закрывает приложение: прощается с бинами
и промывает машины. Программу, которая работает весь день, останавливают
в консоли клавишами Ctrl+C, и закроется она так же.

⚠️ А если программу снять силой, через диспетчер задач, или выдернуть
шнур, `rinse()` не вызовет никто. Поэтому то, что нельзя потерять,
на прощание не откладывают: чек записывают сразу, а не вечером.

### Срок на прощание

Промывку Spring дождётся: пока `rinse()` не закончит, программа
не завершится. Но бывают службы, которые доделывают начатое сами по себе,
в стороне от остальных. Так работает веб-сервер: гость уже нажал
«Заказать», а ответ ему ещё готовится.

При остановке Boot даёт таким службам закончить, но не бесконечно.
Останавливает он их группами, одну за другой, и каждую группу ждёт
не дольше 30 секунд. Не успели — закрывается дальше без них. Срок
меняет настройка:

```yaml
spring.lifecycle.timeout-per-shutdown-phase: 45s
```

Пишут его числом с единицей: `45s` — сорок пять секунд, `2m` — две
минуты. Это предел, а не пауза: справились раньше — ждать остаток никто
не будет. В программе для стойки таких служб нет, так что эту строку
в файл не добавляй.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему набор сварился до открытия, хотя `main` его не просил? На каком
   шаге запуска?
2. Зачем Spring создаёт бины сразу, а не когда они понадобятся?
3. Набор с пометкой `@Lazy` попросили три раза. Сколько чашек сварено?
4. Чем строка `spring.main.lazy-initialization: true` отличается
   от `@Lazy` над одним классом?
5. Почему второй гость получил стакан первого? Что изменит
   `@Scope("prototype")`?
6. Почему `Item` создают через `new`, а не просят у Spring?
7. Кто и когда вызывает `warmUp()`? Чем хуже вызвать его самому
   в `main`?
8. Днём программу сняли через диспетчер задач. Промыты ли машины?

---

## Реши в кузнице

Задачи на то же самое — когда бин появляется, сколько их и сколько
времени есть на прощание — в кузнице Spring Context Forge на платформе
Hammerhall:

* [`StoCode0003`](https://hammerhall.io/forge/spring-context-forge/task/StoCode0003) · по подписке;
* [`AirCode0025`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0025) · по подписке;
* [`StoCode0012`](https://hammerhall.io/forge/spring-context-forge/task/StoCode0012) · по подписке.

## Что дальше

Программа для стойки собрана: ты знаешь, кто создаёт её объекты, когда
и чем всё заканчивается. Дальше гость откроет меню с телефона. Об этом
цикл «Сервис отвечает», его начинает
[статья 0 «Что происходит, когда гость открывает меню»](https://hammerhall.io/ledger/spring/0-what-happens).

## Первоисточники

* [Spring Framework: Lazy-initialized Beans](https://docs.spring.io/spring-framework/reference/core/beans/dependencies/factory-lazy-init.html) —
  почему бины создаются сразу и как отложить один из них;
* [Spring Framework: Bean Scopes](https://docs.spring.io/spring-framework/reference/core/beans/factory-scopes.html) —
  `singleton`, `prototype` и другие области;
* [Spring Framework: Using the @Bean Annotation](https://docs.spring.io/spring-framework/reference/core/beans/java/bean-annotation.html) —
  `initMethod`, `destroyMethod` и область у метода `@Bean`;
* [Spring Boot: SpringApplication](https://docs.spring.io/spring-boot/reference/features/spring-application.html) —
  что происходит при запуске и как включить ленивый запуск;
* [Spring Boot: Graceful Shutdown](https://docs.spring.io/spring-boot/reference/web/graceful-shutdown.html) —
  как веб-сервер заканчивает работу и сколько его ждут.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б6 — это её полное состояние.
Новые классы — набор `TastingSet` и стакан `Cup`. У кофемашины новая
версия класса, в `StoykaConfig` поменялись строки над обеими машинами,
а в `Practice` машину греют и промывают. В `main` — весь день подряд:
термос, касса, латте, два стакана и набор. Остальные классы, тесты,
`application.yml` и `pom.xml` — как после статьи Б5.

```java
// src/main/java/example/stoyka/StoykaApplication.java
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.context.ApplicationContext;

@SpringBootApplication
@ConfigurationPropertiesScan
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);
        System.out.println("Дверь открыта");

        Barista barista = context.getBean(Barista.class);
        CashBox cashBox = context.getBean(CashBox.class);
        System.out.println(barista.fillThermos());
        System.out.println(cashBox.sell("латте"));
        System.out.println(barista.make("латте"));

        Cup first = context.getBean(Cup.class);
        first.pour("латте");
        System.out.println(first.label());

        Cup second = context.getBean(Cup.class);
        second.pour("чай");
        System.out.println(second.label());

        TastingSet set = context.getBean(TastingSet.class);
        System.out.println(set.serve());

        System.out.println("Дверь закрыта");
    }
}
```

```java
// src/main/java/example/stoyka/StoykaConfig.java
package example.stoyka;

import org.springframework.beans.factory.annotation.Value;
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

    @Bean(initMethod = "warmUp", destroyMethod = "rinse")
    public CoffeeMachine coffeeMachine(Clock clock, @Value("${machine.grams}") int grams) {
        return new CoffeeMachine(clock, grams);
    }

    @Bean(initMethod = "warmUp", destroyMethod = "rinse")
    public CoffeeMachine dripMachine(Clock clock) {
        return new CoffeeMachine(clock, 60);
    }
}
```

```java
// src/main/java/example/stoyka/TastingSet.java
package example.stoyka;

import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.context.annotation.Lazy;
import org.springframework.stereotype.Component;
import vendor.coffee.CoffeeMachine;

/** Дегустационный набор: три чашки, из которых гостям наливают по глотку. Создать набор — сварить все три. */
@Component
@Lazy
public class TastingSet {

    public TastingSet(@Qualifier("coffeeMachine") CoffeeMachine machine) {
        System.out.println(machine.brew("эспрессо"));
        System.out.println(machine.brew("американо"));
        System.out.println(machine.brew("раф"));
    }

    /** Подать набор гостю. */
    public String serve() {
        return "Набор: эспрессо, американо, раф — пробуйте";
    }
}
```

```java
// src/main/java/example/stoyka/Cup.java
package example.stoyka;

import org.springframework.context.annotation.Scope;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;

/** Бумажный стакан: на нём пишут, что налили и когда. */
@Component
@Scope("prototype")
public class Cup {

    private final Clock clock;
    private final List<String> marks = new ArrayList<>();

    public Cup(Clock clock) {
        this.clock = clock;
    }

    /** Налить и подписать стакан. */
    public void pour(String drink) {
        String time = LocalTime.now(clock).format(DateTimeFormatter.ofPattern("HH:mm"));
        marks.add(drink + " " + time);
    }

    /** Что написано на стакане. */
    public String label() {
        return "Стакан: " + String.join(", ", marks);
    }
}
```

```java
// src/main/java/vendor/coffee/CoffeeMachine.java
package vendor.coffee;

import java.time.Clock;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;

/** Кофемашина, новая версия класса от поставщика: в нём ничего не меняем. */
public class CoffeeMachine {

    private final Clock clock;
    private final int grams;
    private boolean hot = false;

    public CoffeeMachine(Clock clock, int grams) {
        this.clock = clock;
        this.grams = grams;
    }

    /** Прогреть. Вызвать один раз, до первой чашки. */
    public void warmUp() {
        hot = true;
        System.out.println("Машина: прогрета");
    }

    /** Сварить один напиток: строка на экранчике машины. */
    public String brew(String drink) {
        String time = LocalTime.now(clock).format(DateTimeFormatter.ofPattern("HH:mm"));
        String line = "Машина: " + time + ", " + drink + ", зерна " + grams + " г";
        return hot ? line : line + ", вода холодная";
    }

    /** Промыть. Вызвать один раз, после последней чашки. */
    public void rinse() {
        hot = false;
        System.out.println("Машина: промыта");
    }
}
```

```java
// src/main/java/example/stoyka/Practice.java
package example.stoyka;

import vendor.coffee.CoffeeMachine;

import java.time.Clock;
import java.time.ZoneId;

/** Тренировка для новых бариста: одна машина, без Spring. Прогреть и промыть её здесь некому, кроме нас. */
public class Practice {

    public static void main(String[] args) {
        Clock clock = Clock.system(ZoneId.of("Europe/Moscow"));
        CoffeeMachine machine = new CoffeeMachine(clock, 18);
        machine.warmUp();
        Barista barista = new Barista(machine);
        System.out.println(barista.make("капучино"));
        machine.rinse();
    }
}
```
