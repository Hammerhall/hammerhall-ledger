# Профиль для теста: число, которое не меняется

> «Кто собрал программу» · статья Б5 · читать минут 15
>
> **Для кого.** Ты прочитал [статью Б4](https://hammerhall.io/ledger/spring/b4-first-setting):
> знаешь, что такое `application.yml` и аргумент запуска. Тестов мог
> не писать ни разу.
>
> **Что будет.** Первый тест, который поднимает приложение; что такое
> профиль и как дать тесту свои настройки; как одним словом поменять
> несколько настроек сразу.
>
> **Откуда серия.** Её пишет команда платформы Hammerhall. Задачи
> на контейнер Spring и Spring Boot — в кузнице Spring Context Forge
> на платформе; здесь — то, что нужно знать, чтобы их решать. Пример
> во всех статьях — программа для стойки кофейни «Наковальня»: она
> растёт от статьи к статье, и каждый шаг можно повторить у себя.

---

## Зачем тесту своё число

Утром бариста попробовал свежую партию зерна и попросил класть на порцию
не 18 граммов, а 19. Число лежит в файле настроек (статья Б4), и ты
поправил его за минуту. А через день бариста вернулся к 18.

Теперь представь, что программу сторожит тест, и в нём записано:
«машина кладёт 18 граммов». До правки он проходил, после неё упал,
а через день прошёл снова. Программа всё это время работала верно.

Тесту, который падает без причины, скоро перестают верить. Ему нужно
своё число, до которого утренние правки не дотянутся. А заодно узнаем,
как одной и той же программе давать разные настройки одним словом.

---

## Часть 1. Первый тест на приложение

### Тест поднимает приложение

**Тест** — код, который запускает твою программу и сверяет, что вышло,
с тем, что должно было выйти. Лежат тесты отдельно, в `src/test/java`,
и в готовый `.jar` не попадают. Две библиотеки для них Initializr уже
подключил: **JUnit** находит тесты и запускает, **AssertJ** сверяет.

Один тест в проекте есть, `StoykaApplicationTests`: он проверяет, что
приложение поднимается. Положи рядом второй, `PortionTest`:

```java
@SpringBootTest                                          // «подними приложение целиком»
class PortionTest {

    @Autowired                                           // «положи сюда бин этого типа…»
    @Qualifier("coffeeMachine")                          // «…с этим именем»
    CoffeeMachine machine;

    @Test                                                // «это тест, запусти его»
    void takesGramsFromSettings() {
        assertThat(machine.brew("латте")).endsWith("зерна 18 г");
    }
}
```

`assertThat(…)` читай как «проверь, что», а `endsWith` — «кончается на».
Начало строки не сверяем: там время, и оно каждый раз другое. Кофемашин
в приложении две, и тест называет нужную по имени, как бариста в статье
Б3. Строк `import` в коротких примерах нет, возьми их из «Примера
целиком» в конце статьи.

⚠️ В статье Б1 сказано, что в полях зависимости не просят. Тест —
исключение. Его объект создаёт не Spring, а JUnit. Spring поднимает
приложение и потом кладёт бины в поля с пометкой `@Autowired`.

Запусти тесты зелёным треугольником рядом с классом или командой
`./mvnw test`, в PowerShell — `.\mvnw.cmd test`. Среди последних строк
будет такая:

```
[INFO] Tests run: 2, Failures: 0, Errors: 0, Skipped: 0
```

Два теста прошли, упавших нет.

### Тест читает настоящий файл

Теперь сделай то, о чём просил бариста: поставь в `application.yml`
число 19 и запусти тесты ещё раз. `PortionTest` упадёт:

```
Expecting actual:
  "Машина: 06:03, латте, зерна 19 г"
to end with:
  "зерна 18 г"
```

«Ждал, что строка кончится на `зерна 18 г`, а пришла другая».
`@SpringBootTest` поднял то же самое приложение, и оно прочитало тот же
самый файл. А в файле уже 19.

Можно поправить число и в тесте. Но тогда их придётся править вместе
каждое утро. Лучше дать тесту свои настройки.

---

## Часть 2. Слово для теста

### Профиль и его файл

Одну программу можно запускать с разными настройками, и выбирают их
словом. Такое слово запуска называют **профилем** (profile). Придумываешь
его ты сам. Наше будет `test`.

К слову прилагается файл, и слово стоит в его имени:
`application-test.yml`. Когда программу запустили со словом `test`, Boot
читает оба файла, общий и этот. Настройку, которая есть в обоих, он
возьмёт из второго.

Создай папку `src/test/resources`, а в ней — `application-test.yml`:

```yaml
machine:
  grams: 15                   # число теста: зерно меняют, а оно остаётся
```

Больше сюда писать нечего. Название кофейни и тексты чека придут
из общего `application.yml`. А папка тестов выбрана не случайно: этот
файл нужен только им, и в готовую программу он не попадёт.

⚠️ Не назови этот файл просто `application.yml`. Два файла с одним
именем Boot вместе не читает: тот, что лежит у тестов, заслонит
настоящий. Граммы в нём есть, а всех остальных настроек тест не увидит.

### @ActiveProfiles: тест называет слово

Осталось сказать, что тест запускают с этим словом, и поправить число:

```java
@SpringBootTest
@ActiveProfiles("test")                                  // «подними приложение со словом test»
class PortionTest {

    @Autowired
    @Qualifier("coffeeMachine")
    CoffeeMachine machine;

    @Test
    void takesGramsFromSettings() {
        assertThat(machine.brew("латте")).endsWith("зерна 15 г");
    }
}
```

В `application.yml` всё ещё 19. Запусти тесты: оба проходят. Boot пишет
в лог, с каким словом поднялся. Найди строку, где стоит `PortionTest`;
начало строк лога здесь и дальше убрано:

```
The following 1 profile is active: "test"
```

Тест падает и всё равно видит 19? Проверь, убрал ли ты переменную
`MACHINE_GRAMS` из статьи Б4: она сильнее любого файла, и файла теста
тоже.

Верни в общий файл 18 — тест этого не заметит. А проверяет он
по-прежнему дело: число из настроек доходит до кофемашины. Впишет
кто-нибудь граммы обратно в код — тест упадёт.

🔑 Тест должен падать, когда сломалась программа, а не когда поменяли
её настройки. Поэтому числа, на которые он опирается, лежат у него.

---

## Часть 3. Слово для стойки

### Часть файла для одного слова

По средам напитки на заказ варят без кофеина. Такого зерна нужно
20 граммов, всё остальное — как в обычный день. Заведём для среды слово
`decaf`.

Можно создать `application-decaf.yml`, как мы сделали для теста. А можно
обойтись одним файлом и дописать в конец `application.yml` ещё часть:

```yaml
---
spring.config.activate.on-profile: decaf      # «эта часть — только для слова decaf»

machine:
  grams: 20
```

Три дефиса, `---`, начинают новую часть файла. Первая часть, без
пометки, действует всегда. Часть с пометкой `on-profile` Boot возьмёт,
только если назвали её слово. Имя настройки здесь написано в одну
строку, через точки, — в YAML можно и так.

Слово для запуска — тоже настройка, `spring.profiles.active`, и назвать
её можно аргументом. Собери программу заново, `./mvnw package`,
и запусти:

```bash
java -jar target/stoyka-0.0.1-SNAPSHOT.jar --spring.profiles.active=decaf
```

```
… The following 1 profile is active: "decaf" …
Машина: 06:10, латте, зерна 20 г
Кофейня «Наковальня»
Касса: латте — 250 ₽, чек пробит 26.12.2026 06:10
«Наковальня» ждёт вас снова
```

Граммы — из части для `decaf`, а чек прежний: о нём там ничего
не сказано. Переменная окружения тоже годится:
`SPRING_PROFILES_ACTIVE=decaf`.

💡 `./mvnw package` сначала прогоняет тесты. Упадёт хоть один — новой
программы не будет, и на стойку уедет только проверенная.

### Два слова и одно общее имя

По средам же Марта собирает отзывы: внизу чека вместо приглашения
печатают просьбу. Это другая забота, и слово у неё своё, `feedback`.
Допиши ещё одну часть в самый конец файла:

```yaml
---
spring.config.activate.on-profile: feedback

receipt:
  footer: Напишите нам, что понравилось
```

Слова называют через запятую:
`--spring.profiles.active=decaf,feedback`. А можно дать этой паре общее
имя, `wednesday`. Допиши его в раздел `spring`, в начале файла:

```yaml
spring:
  application:
    name: stoyka
  profiles:
    group:
      wednesday: decaf, feedback              # «wednesday — это сразу оба»
```

Это **группа профилей**. Собери программу ещё раз и запусти её с одним
словом:

```bash
java -jar target/stoyka-0.0.1-SNAPSHOT.jar --spring.profiles.active=wednesday
```

```
… The following 3 profiles are active: "wednesday", "decaf", "feedback" …
Машина: 06:10, латте, зерна 20 г
Кофейня «Наковальня»
Касса: латте — 250 ₽, чек пробит 26.12.2026 06:10
Напишите нам, что понравилось
```

Назвали одно слово, а действуют три.

### Когда слова не назвали

Запусти программу без слов и найди в логе строку, которая была там
с первой статьи:

```
No active profile set, falling back to 1 default profile: "default"
```

«Слов не назвали, беру слово по умолчанию — `default`». Это обычный
профиль. Под него тоже можно завести часть файла, с пометкой
`on-profile: default`: она действует, когда программу запустили
без единого слова.

Бывает и наоборот: слово нужно при любом запуске, что бы ни назвали.
Для этого есть настройка `spring.profiles.include`: слово из неё Boot
прибавит к остальным.

### Что где писать

| что нужно | как сделать |
|---|---|
| настройки для одного слова | файл `application-слово.yml` или часть файла с `on-profile` |
| назвать слово при запуске | `--spring.profiles.active=слово` |
| назвать слово в тесте | `@ActiveProfiles("слово")` |
| одно имя для нескольких слов | `spring.profiles.group` |
| слово при любом запуске | `spring.profiles.include` |

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему тест на 18 граммов упал, хотя программа работала верно?
2. Кто создаёт объект `PortionTest`, а кто кладёт в него кофемашину?
3. Почему тест сверяет только конец строки?
4. `PortionTest` поднял приложение со словом `test`. Из какого файла
   придут граммы, а из какого — название кофейни?
5. Файл `application-test.yml` случайно назвали `application.yml`. Что
   увидит тест?
6. Зачем в `application.yml` строка `---` и что значит пометка
   `on-profile` под ней?
7. Программу запустили со словом `wednesday`. Какие слова действуют
   и что поменялось в выводе?
8. В логе написано `No active profile set`. Это ошибка?

---

## Реши в кузнице

Задачи на то же самое — слова запуска и настройки для них — в кузнице
Spring Context Forge на платформе Hammerhall:

* [`AucCode0009`](https://hammerhall.io/forge/spring-context-forge/task/AucCode0009) · по подписке;
* [`StoCode0002`](https://hammerhall.io/forge/spring-context-forge/task/StoCode0002) · по подписке;
* [`AirCode0011`](https://hammerhall.io/forge/spring-context-forge/task/AirCode0011) · по подписке.

## Что дальше

Программа уже знает свои бины, свои настройки и слово запуска.
В [статье Б6 «От запуска до закрытия»](https://hammerhall.io/ledger/spring/b6-start-and-stop)
пройдём её день целиком: когда она создаёт объекты и что делает с ними
в конце.

## Первоисточники

* [Spring Boot: Profiles](https://docs.spring.io/spring-boot/reference/features/profiles.html) —
  слово запуска, группы и `include`;
* [Spring Boot: Externalized Configuration](https://docs.spring.io/spring-boot/reference/features/external-config.html) —
  файлы `application-….yml` и файл из нескольких частей;
* [Spring Boot: Testing Spring Boot Applications](https://docs.spring.io/spring-boot/reference/testing/spring-boot-applications.html) —
  всё о `@SpringBootTest`;
* [Spring Framework: @ActiveProfiles](https://docs.spring.io/spring-framework/reference/testing/annotations/integration-spring/annotation-activeprofiles.html) —
  как тест называет слово.

---

## Пример целиком

Запускай в песочнице `stoyka` после статьи Б5 — это её полное состояние.
Изменился `application.yml`, а в папке тестов появились `PortionTest`
и `application-test.yml`. Остальные файлы — как после статьи Б4.

```
# src/main/resources/application.yml
spring:
  application:
    name: stoyka
  profiles:
    group:
      wednesday: decaf, feedback

cafe:
  name: Наковальня

machine:
  grams: 18

receipt:
  header: Кофейня «${cafe.name}»
  footer: «${cafe.name}» ждёт вас снова
---
spring.config.activate.on-profile: decaf

machine:
  grams: 20
---
spring.config.activate.on-profile: feedback

receipt:
  footer: Напишите нам, что понравилось
```

```java
// src/test/java/example/stoyka/PortionTest.java
package example.stoyka;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import vendor.coffee.CoffeeMachine;

import static org.assertj.core.api.Assertions.assertThat;

/** Число из настроек доходит до кофемашины. */
@SpringBootTest
@ActiveProfiles("test")
class PortionTest {

    @Autowired
    @Qualifier("coffeeMachine")
    CoffeeMachine machine;

    @Test
    void takesGramsFromSettings() {
        assertThat(machine.brew("латте")).endsWith("зерна 15 г");
    }
}
```

```
# src/test/resources/application-test.yml
machine:
  grams: 15
```
