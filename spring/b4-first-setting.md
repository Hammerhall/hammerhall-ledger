# Первая настройка: сколько граммов на порцию

> «Кто собрал программу» · статья Б4 · читать минут 15
>
> **Для кого.** Ты прочитал [статью Б3](https://hammerhall.io/ledger/spring/b3-two-of-a-kind):
> умеешь описать бин методом `@Bean` и назвать его по имени, и у тебя
> есть песочница `stoyka`.
>
> **Что будет.** Как вынести число из кода в файл настроек; как назвать
> другое число при запуске, не трогая файл; как собрать несколько
> настроек в один объект.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем выносить число из кода

«Наковальня» сменила зерно для напитков на заказ. Старого машина клала
на порцию 18 граммов, нового нужно 20. Марта, хозяйка, звонит тебе:
поменяй одно число.

Число стоит в коде, в `StoykaConfig`: `new CoffeeMachine(clock, 18)`.
Ты откроешь проект, поправишь число, соберёшь программу и принесёшь
к стойке новую. Через неделю привезут следующую партию, и всё повторится.

Сколько класть зерна, знает бариста, а не программист. Уберём число
из кода и положим туда, где его поменяет тот, кто знает.

---

## Часть 1. Число живёт в файле

### application.yml

**Настройка** — это имя и значение, которые программа читает
при запуске. Например, имя `machine.grams` и значение `18`. Boot берёт
настройки из файла в папке `src/main/resources`.

Один такой файл уже есть: Initializr положил туда
`application.properties` с одной строкой, именем приложения. Удали его
и создай рядом `application.yml`:

```yaml
spring:
  application:
    name: stoyka              # имя приложения, оно было в старом файле

machine:
  grams: 18                   # граммов зерна на порцию
```

Это **YAML** — формат, в котором вложенность показывают отступом. Имя
настройки читают сверху вниз и соединяют точками: в `machine` лежит
`grams`, получается `machine.grams`. Правил три:

* каждый уровень сдвинут на два пробела; табуляцию YAML не принимает;
* после двоеточия нужен пробел. Напишешь `grams:18` — и настройки
  `machine.grams` в файле не будет;
* всё после `#` — пояснение для людей.

💡 `application.properties` — те же настройки в другой записи:
`machine.grams=18`. Держи в проекте один файл. Если их два, легко
поправить не тот: при споре Boot послушает `application.properties`.

### @Value: «дай значение настройки»

Число кофемашине передаёт метод `coffeeMachine` в `StoykaConfig`. Пусть
он больше не знает его сам, а просит:

```java
    @Bean
    public CoffeeMachine coffeeMachine(Clock clock, @Value("${machine.grams}") int grams) {
        return new CoffeeMachine(clock, grams);          // сколько — сказано в файле
    }
```

В статье Б2 параметром метода был бин: Spring видел `Clock` и находил
часы. Пометка `@Value` говорит о другом: сюда нужен не бин, а настройка.
Её имя стоит внутри `${…}`. Spring найдёт в файле текст `18`, сделает
из него число и передаст методу. Соседний `dripMachine` не трогаем: зерно
для термоса прежнее. Строк `import` в коротких примерах нет, полные
файлы — в «Примере целиком» в конце статьи.

Своему классу настройку дают так же: `@Value` ставят перед параметром
конструктора.

В `main` пока оставь одну машину. Кофемашин в приложении две, поэтому
просим её по имени, а рядом пишем тип:

```java
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        CoffeeMachine machine = context.getBean("coffeeMachine", CoffeeMachine.class);
        System.out.println(machine.brew("латте"));
```

```
Машина: 06:08, латте, зерна 18 г
```

Время у тебя будет своё. Поменяй в файле `18` на `20` и запусти ещё раз:

```
Машина: 06:09, латте, зерна 20 г
```

В классах не изменилось ни строчки. Верни в файл `18`: с этим числом
пойдём дальше.

💡 Во что превратить текст, решает тип параметра. Для `int` Spring
прочтёт число, для `String` возьмёт текст как есть. Понимает он
и размеры вроде `10MB`: для них есть тип `DataSize`.

### Нет настройки — нет запуска

Убери из файла строку `grams` и запусти программу. Она не поднимется
и напечатает длинный лог. Ищи в нём последнюю строку, которая начинается
с `Caused by` — «из-за чего»:

```
Caused by: org.springframework.util.PlaceholderResolutionException:
Could not resolve placeholder 'machine.grams' in value "${machine.grams}"
```

«Не нашёл, что подставить вместо `machine.grams`». В консоли это одна
строка, здесь она разбита. Причина почти всегда в файле: строки нет,
в имени опечатка, сбился отступ или потерян пробел после двоеточия.

С бином, которого не хватило, было так же: ошибка приходит при запуске
и называет, чего нет. Верни строку.

---

## Часть 2. Сказать при запуске

### Аргумент запуска

У стойки нет ни проекта, ни IDE. Там лежит готовая программа — один файл
`.jar`, внутри которого и классы, и `application.yml`. Собери его:

```bash
./mvnw package
```

В PowerShell — `.\mvnw.cmd package`. Файл появится в папке `target`.
Запусти его и скажи, сколько класть зерна:

```bash
java -jar target/stoyka-0.0.1-SNAPSHOT.jar --machine.grams=20
```

```
Машина: 06:09, латте, зерна 20 г
```

`--machine.grams=20` — **аргумент запуска**, то, что дописали после имени
программы. Два минуса, имя настройки, знак «равно» и значение; пробелов
внутри нет. В файле по-прежнему 18, но аргумент сильнее. Действует он
на один запуск: завтра программу запустят без него, и снова будет 18.

Так бариста меняет число сам. А ты у себя в IDE впиши аргумент в поле
Program arguments, оно есть в настройках запуска.

Теперь понятно, зачем в `main` стоит слово `args`. В него Java кладёт
аргументы запуска, а строка `SpringApplication.run(StoykaApplication.class, args)`
отдаёт их Boot. Сотри там `args` — программа запустится, но аргументов
не услышит.

### Переменная окружения

Мешка зерна хватает на неделю, и набирать аргумент каждое утро скучно.
Число можно один раз задать самому компьютеру. **Переменная окружения** —
имя и значение, которые хранит система и показывает каждой программе,
когда та запускается.

| где | как задать | как убрать |
|---|---|---|
| Git Bash, macOS, Linux | `export MACHINE_GRAMS=19` | `unset MACHINE_GRAMS` |
| PowerShell | `$env:MACHINE_GRAMS = 19` | `Remove-Item Env:MACHINE_GRAMS` |

Так переменная живёт, пока открыто окно консоли; навсегда её задают
в настройках системы. Запусти программу в том же окне, без аргумента:

```
Машина: 06:09, латте, зерна 19 г
```

Настройку зовут `machine.grams`, а переменную — `MACHINE_GRAMS`: точек
и дефисов в именах переменных не ставят. Имя переводят так: точку
заменяют подчёркиванием, дефис выбрасывают, буквы делают заглавными.

| настройка | переменная |
|---|---|
| `machine.grams` | `MACHINE_GRAMS` |
| `spring.main.banner-mode` | `SPRING_MAIN_BANNERMODE` |

Вторая — настройка самого Boot, о ней в части 4. Бывают и настройки-списки:
у их переменных в имени есть номер, это правило — в документации Boot.

### Кто сильнее

Переменную ты уже задал. Запусти программу ещё и с аргументом:

```bash
java -jar target/stoyka-0.0.1-SNAPSHOT.jar --machine.grams=20
```

```
Машина: 06:09, латте, зерна 20 г
```

| что сказано | сколько граммов |
|---|---|
| в файле 18 | 18 |
| в файле 18, в переменной 19 | 19 |
| в файле 18, в переменной 19, в аргументе 20 | 20 |

🔑 Аргумент запуска сильнее переменной окружения, а переменная сильнее
файла. Поэтому в файл кладут обычное значение, а особое называют
при запуске. Настройки, которых там не назвали, придут из файла.

Убери переменную, чтобы она не мешала дальше.

---

## Часть 3. Несколько настроек сразу

### Одна настройка внутри другой

Марта просит печатать на чеке название кофейни: сверху и ещё раз внизу,
в приглашении зайти снова. Название стоит на чеке дважды, но написать
его лучше один раз. Допиши в `application.yml`:

```yaml
cafe:
  name: Наковальня

receipt:
  header: Кофейня «${cafe.name}»              # сюда встанет «Наковальня»
  footer: «${cafe.name}» ждёт вас снова
```

`${…}` в файле читай так же, как в `@Value`: «подставь сюда эту
настройку». Поправишь `cafe.name` — изменятся обе строки чека.

### Раздел файла — в одну запись

Чек печатает новый класс, `ReceiptPrinter`. Ему нужны обе строки. Можно
попросить их двумя `@Value`, но скоро на чеке появятся адрес, телефон
и пароль от Wi-Fi, и конструктор превратится в список пометок. Проще
собрать весь раздел файла в запись:

```java
@ConfigurationProperties("receipt")                      // «заполни меня из раздела receipt»
public record ReceiptSettings(String header, String footer) {
}
```

Поля называются так же, как строки раздела: `header` придёт
из `receipt.header`, `footer` — из `receipt.footer`. Создаст запись Boot.
Принтер просит её, как любую зависимость, в конструкторе:

```java
@Component
public class ReceiptPrinter {

    private final ReceiptSettings settings;

    public ReceiptPrinter(ReceiptSettings settings) {    // «дайте мне настройки чека»
        this.settings = settings;
    }

    public String print(String line) {                   // \n — начать новую строку
        return settings.header() + "\n" + line + "\n" + settings.footer();
    }
}
```

`settings.header()` — так у записи спрашивают значение поля. Допиши
в `main` кассу и принтер:

```java
        CashBox cashBox = context.getBean(CashBox.class);
        ReceiptPrinter printer = context.getBean(ReceiptPrinter.class);
        System.out.println(printer.print(cashBox.sell("латте")));
```

### @ConfigurationPropertiesScan: «найди такие записи»

Запусти — и увидишь знакомую ошибку, в консоли она в одну строку:

```
Parameter 0 of constructor in example.stoyka.ReceiptPrinter required a bean of type
'example.stoyka.ReceiptSettings' that could not be found.
```

Запись есть, а бином она не стала. Spring ищет в твоём пакете классы
с `@Component`, а над записью стоит другая пометка. Для записей
с настройками поиск свой, и включают его отдельно:

```java
@SpringBootApplication
@ConfigurationPropertiesScan                             // «найди записи с настройками и заполни их»
public class StoykaApplication {
```

Смотрит он туда же: в пакет приложения и во всё, что внутри.

```
Машина: 06:09, латте, зерна 18 г
Кофейня «Наковальня»
Касса: латте — 250 ₽, чек пробит 26.12.2026 06:09
«Наковальня» ждёт вас снова
```

⚠️ Не чини эту ошибку пометкой `@Component` над записью. Тогда Spring
соберёт её как обычный бин и пойдёт искать для конструктора бины типа
`String`. Настроек он не увидит.

### @Value или запись

| что нужно | как попросить |
|---|---|
| одно значение | `@Value("${machine.grams}")` перед параметром |
| несколько значений одного раздела | запись с `@ConfigurationProperties` |

О настройках есть и отдельная статья, для тех, кто пишет сервисы:
[«Spring Boot 4 для самых маленьких»](https://hammerhall.io/ledger/articles/2-spring-boot-4).

---

## Часть 4. У Boot тоже есть настройки

Имя `spring.application.name` придумал не ты: его знает сам Boot. Таких
настроек у него сотни. Меняют их теми же тремя способами: файлом,
переменной, аргументом.

Вот пример. Бариста видит в консоли четыре строки программы, а над ними —
строки лога, которые ему ни к чему. У каждой такой строки есть
**уровень**, он написан сразу после времени. Обычные сообщения Boot
помечает `INFO`, предупреждения — `WARN`, ошибки — `ERROR`. Настройка
`logging.level.root` говорит, с какого уровня показывать. Собери `.jar`
заново и запусти:

```bash
java -jar target/stoyka-0.0.1-SNAPSHOT.jar --logging.level.root=warn
```

Строки `INFO` пропали. Остались заставка (слово Spring из значков)
и то, что печатает твоя программа; предупреждения и ошибки тоже придут,
если случатся. Заставку убирает настройка `spring.main.banner-mode: off`.

Слово `root` значит «все, кто пишет в лог». Уровень можно назначить
и одному пакету, тогда вместо `root` пишут его имя:
`logging.level.example.stoyka`. Общий уровень останется у остальных.

Так же настраивают и библиотеки, которые Boot подключает за тебя.
Чаще всего их настройки начинаются со `spring.`, а полный список есть
в документации Boot, ссылка ниже.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему граммам не место в коде? Кто их меняет и как часто?
2. Как зовут настройку, если в файле написано `cafe:`, а под ним
   с отступом — `name: Наковальня`?
3. В методе `coffeeMachine` два параметра. Откуда Spring берёт первый
   и откуда второй?
4. Программа не поднялась:
   `Could not resolve placeholder 'machine.grams'`. Что проверишь в файле?
5. В файле 18, в переменной 19, в аргументе 20. Сколько граммов возьмёт
   машина? А если запустить без аргумента?
6. Программу запустили с аргументом, а она взяла число из файла. Что
   могли забыть в `main`?
7. Как назвать переменную окружения для настройки `receipt.footer`?
8. Запись с `@ConfigurationProperties` написана, а Spring говорит, что
   такого бина нет. Чего не хватает?

---

## Реши в кузнице

Задачи на то же самое — значения из файла, переменные окружения
и запись с настройками — в кузнице Spring Context Forge на платформе
Hammerhall:

* [`AirCode0008`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0008) · по подписке;
* [`AirCode0017`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0017) · по подписке;
* [`AirCode0016`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0016) · по подписке;
* [`StoCode0008`](https://hammerhall.io/forge/spring-context-forge/task/StoCode0008) · по подписке.

## Что дальше

Число в файле теперь меняют часто, и это портит жизнь тестам: вчера
машина клала 18 граммов, сегодня 19. В
[статье Б5 «Профиль для теста: число, которое не меняется»](https://hammerhall.io/ledger/spring/b5-test-profile)
напишем первый тест на приложение и дадим ему своё число.

## Первоисточники

* [Spring Boot: Externalized Configuration](https://docs.spring.io/spring-boot/reference/features/external-config.html) —
  откуда Boot берёт настройки и кто кого сильнее; там же записи
  с `@ConfigurationProperties`;
* [Spring Framework: Using @Value](https://docs.spring.io/spring-framework/reference/core/beans/annotation-config/value-annotations.html) —
  пометка `@Value` во всех видах;
* [Spring Boot: Logging](https://docs.spring.io/spring-boot/reference/features/logging.html) —
  уровни лога и как их назначить;
* [Spring Boot: Common Application Properties](https://docs.spring.io/spring-boot/appendix/application-properties/index.html) —
  список настроек самого Boot. Читать подряд не нужно, в нём ищут.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б4 — это её полное состояние.
Поменялись `StoykaApplication` и `StoykaConfig`. Файл
`application.properties` удали: вместо него теперь `application.yml`.
Новые классы — `ReceiptSettings` и `ReceiptPrinter`. Остальные классы,
среди них `Barista` и `Practice`, и `pom.xml` прежние.

```
# src/main/resources/application.yml
spring:
  application:
    name: stoyka

cafe:
  name: Наковальня

machine:
  grams: 18

receipt:
  header: Кофейня «${cafe.name}»
  footer: «${cafe.name}» ждёт вас снова
```

```java
// src/main/java/example/stoyka/StoykaApplication.java
package example.stoyka;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.context.ApplicationContext;
import vendor.coffee.CoffeeMachine;

@SpringBootApplication
@ConfigurationPropertiesScan
public class StoykaApplication {

    public static void main(String[] args) {
        ApplicationContext context = SpringApplication.run(StoykaApplication.class, args);

        CoffeeMachine machine = context.getBean("coffeeMachine", CoffeeMachine.class);
        System.out.println(machine.brew("латте"));

        CashBox cashBox = context.getBean(CashBox.class);
        ReceiptPrinter printer = context.getBean(ReceiptPrinter.class);
        System.out.println(printer.print(cashBox.sell("латте")));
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

    @Bean
    public CoffeeMachine coffeeMachine(Clock clock, @Value("${machine.grams}") int grams) {
        return new CoffeeMachine(clock, grams);
    }

    @Bean
    public CoffeeMachine dripMachine(Clock clock) {
        return new CoffeeMachine(clock, 60);
    }
}
```

```java
// src/main/java/example/stoyka/ReceiptSettings.java
package example.stoyka;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Раздел receipt файла настроек: что напечатать на чеке сверху и внизу. */
@ConfigurationProperties("receipt")
public record ReceiptSettings(String header, String footer) {
}
```

```java
// src/main/java/example/stoyka/ReceiptPrinter.java
package example.stoyka;

import org.springframework.stereotype.Component;

/** Принтер чеков: печатает строку кассы, а над ней и под ней — тексты из настроек. */
@Component
public class ReceiptPrinter {

    private final ReceiptSettings settings;

    public ReceiptPrinter(ReceiptSettings settings) {
        this.settings = settings;
    }

    /** Чек целиком: три строки. */
    public String print(String line) {
        return settings.header() + "\n" + line + "\n" + settings.footer();
    }
}
```
