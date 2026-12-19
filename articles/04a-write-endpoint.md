# Ручка, которая принимает: тело запроса, проверка, `201` и `409`

> «От Java к Spring Boot» · статья 4а · читать минут 25
>
> **Для кого.** Ты прочитал статью 4: в песочнице `game-day` ручка
> по номеру отвечает JSON, ошибки идут через `ErrorHandler`, а срез
> `IncidentControllerTest` проверяет ручку с заглушкой Mockito.
>
> **Что будет.** Три вещи: как ручка принимает JSON в теле — запись-запрос
> и `@RequestBody`; как негодное тело получает `400` в той же форме, что
> и остальные ошибки, — Bean Validation и `@Valid`; что отвечать, когда
> получилось (`201` и `Location`) и когда нельзя (`409`), и как проверить
> это срезом.
>
> **Откуда статья.** Раздел «Буткемп / Лаборатория» — о том, как пишут
> код команды Hammerhall: буткемп работает в открытых репозиториях,
> лаборатория — в закрытых. Серия «От Java к Spring Boot» — то, что
> нужно новичку до первой задачи на Spring Boot 4. Все примеры
> можно повторить у себя.

---

## Зачем ручке тело

После статьи 4 журнал игрового дня умеет показать происшествие
по номеру. А завести новое может только сам: `main` при каждом запуске
пишет «Брокер не отвечает». Дежурный заметил, что упала база, —
и записать это ему некуда. Закрыть происшествие тоже нечем: `fixAll`
из статьи 3б зовут только из кода.

Нужны ручки, которые **принимают** данные и меняют журнал. У `GET` тела
нет (статья 4): он только спрашивает. Чтобы что-то прислать, нужен
другой метод и тело запроса — JSON с тем, что знает клиент.

В рабочем проекте такие ручки встречаются не реже, чем ручки на чтение.
У них свои ловушки: в теле может прийти что угодно, запрос можно
повторить, а действие может противоречить тому, что уже есть. Каждую
из них здесь разберём на примере.

Сквозной пример — две ручки:

* `POST /game-day/incidents` — «заведи происшествие»;
* `POST /game-day/incidents/{id}/fix` — «закрой происшествие».

---

## Часть 1. Тело запроса

### Запрос с телом

Вот как выглядит запрос, который заводит происшествие:

```
POST /game-day/incidents HTTP/1.1
Host: localhost:8080
Content-Type: application/json

{"title": "База не отвечает"}
```

Метод — `POST`, «прими и сделай» (статья 4). Заголовок `Content-Type`
ты видел в ответе. Здесь он стоит в запросе и говорит серверу, что
лежит в теле: JSON. Тело — после пустой строки.

В теле — только заголовок происшествия. Остальное знает сервер:

* **номер** выдаёт Hibernate при сохранении (`@GeneratedValue`, статья 3б);
* **время** — часы приложения, `Clock` (статья 1);
* **дежурного** — `DutyRoster` (статья 1).

🔑 **Клиент присылает только то, что знает сам. Номер, время
и дежурного ставит сервер.** Время, присланное клиентом, — это время
на его часах. Те могут спешить или отставать, а то и нарочно стоять
на вчерашнем дне. Дежурный из тела — подпись, которую может поставить
кто угодно.

### Запись-запрос

Тело читает тот же Jackson, что пишет ответы (статья 4), только
в обратную сторону. Ему нужен тип, в который читать, — **запись-запрос**:

```java
public record OpenIncidentRequest(String title) {     // тело POST: только то, что знает клиент
}
```

JSON `{"title": "База не отвечает"}` станет
`new OpenIncidentRequest("База не отвечает")`: поле JSON — поле записи,
по имени. Запись-запрос — договор с клиентом, как запись-ответ
`IncidentResponse`. Поэтому это не сущность `Incident`: в сущности есть
номер и время, а их клиент присылать не должен.

Что будет с полем, которого в записи нет? Пришлёт клиент
`{"title": "…", "dutyName": "admin"}` — Jackson 3 лишнее поле молча
пропустит. Дежурного так не подменить: в записи для него нет места.
Тест на это — в части 4.

Запись живёт в пакете журнала `example.gameday.journal`, рядом
с `IncidentResponse`. Строк `import` в коротких примерах, как и раньше,
нет — полные файлы в конце статьи.

### @PostMapping и @RequestBody

Ручки, которые меняют журнал, живут в своём контроллере. Ручку
по номеру из статьи 4 не трогаем:

```java
@RestController
public class IncidentChangeController {

    private final IncidentChangeService service;      // своя служба (ниже)

    public IncidentChangeController(IncidentChangeService service) {
        this.service = service;
    }

    @PostMapping("/game-day/incidents")                             // POST на этот путь
    public ResponseEntity<IncidentResponse> open(@Valid @RequestBody OpenIncidentRequest request) {
        IncidentResponse opened = service.open(request.title());    // завести — и получить заведённое
        URI location = URI.create("/game-day/incidents/" + opened.id());   // где теперь его искать
        return ResponseEntity.created(location).body(opened);       // 201, Location и тело
    }
}
```

* `@PostMapping("…")` — как `@GetMapping`, только для `POST`. Путь тот
  же, что у списка из статьи 4, — `/game-day/incidents`. `GET` на нём
  спрашивает, а `POST` добавляет. Что сделать, говорит метод, а не путь;
* `@RequestBody` — «прочитай тело запроса в этот параметр». Без неё
  Spring искал бы `title` в параметрах после `?`, и тело осталось бы
  непрочитанным;
* `@Valid` — «проверь, прежде чем звать метод». О ней — часть 2;
* `ResponseEntity.created(…)` — ответ `201` с заголовком `Location`.
  О нём — часть 3.

Почему отдельный класс, а не ещё один метод в `IncidentController`?
У ручек, которые меняют, своя служба и свои ошибки. Ручка по номеру
о них знать не должна, а её тест — тем более.

### Служба: заводит и закрывает

```java
@Service
@Transactional                                        // меняем данные: не readOnly, как у IncidentService
public class IncidentChangeService {

    private final IncidentRepository repository;      // хранилище из статьи 3б
    private final DutyRoster roster;                  // кто дежурит — статья 1
    private final Notifier notifier;                  // оповещение — статья 1
    private final Clock clock;                        // «сейчас» — только из часов

    // конструктор с четырьмя параметрами — как у IncidentLog, целиком в конце статьи

    public IncidentResponse open(String title) {
        Incident incident = repository.save(new Incident(title, clock.instant(), roster.currentDuty()));
        notifier.send(incident.getDutyName(), title + " — замечено " + incident.getDetectedAt());
        return IncidentResponse.of(incident);         // с номером, который выдала база
    }
}
```

`@Transactional` здесь без `readOnly`: служба пишет. Импорт — тот же,
Spring-овый (статья 4).

`open` делает то же, что `add` из `IncidentLog` в статье 3б: сохраняет
и оповещает. Разница одна, зато важная: `add` ничего не возвращает,
а ручке нужен номер для ответа. `save` отдаёт сохранённый объект, у него
номер уже есть.

💡 Две дороги к одной записи — повод для вопроса на ревью: правило
«заметили — оповести» теперь живёт в двух местах. В песочнице `add`
трогать не будем. В рабочем проекте такие дороги сводят в одну, чтобы
правило правили в одном месте.

---

## Часть 2. Проверка тела

### Что может прийти

Клиент — программа, а программы шлют что угодно. Что может прийти
в теле ручки «заведи происшествие»:

| тело | что будет без проверки |
|---|---|
| `{}` — заголовка нет | `title` — `null`, конструктор `Incident` бросит `IllegalArgumentException` — `500` |
| `{"title": "   "}` — одни пробелы | то же — `500` |
| заголовок в 201 знак | столбец — `VARCHAR(200)` (статья 3а): база откажет на записи — `500` |
| `{"title": "База` — JSON оборван | Jackson не прочтёт тело — тоже `500`, ниже — почему |
| `["База не отвечает"]` — массив вместо объекта | то же |
| пустое тело | то же |

В каждой строке виноват клиент, а ответ — `500`, «сломалось у нас».
По правилу из статьи 4 ошибка спрашивающего — это `400`. С кодом,
по которому программа клиента поймёт, что поправить.

Проверить заголовок можно и руками, `if` в контроллере. Только правило
«заголовок есть и не длиннее 200 знаков» тогда спрячется в коде
метода, и у каждой новой ручки будут свои `if` и свои тексты.

### Jakarta Validation

`@NotBlank` ты уже видел в статье 2, на записи настроек. Это **Jakarta
Validation** (его ещё зовут Bean Validation) — стандарт Java для
проверок: правило пишут аннотацией прямо на поле, а проверяет готовая
библиотека, **валидатор**. В Spring Boot это Hibernate Validator.

**Зачем.** Правило видно там, где объявлено поле, а не в середине
метода. Его прочтёт и ревьюер, и тот, кто через месяц добавит рядом
второе поле. И работает оно одинаково во всех ручках, где пришла эта
запись.

**Откуда берётся в проекте.** Стартер `spring-boot-starter-validation`
уже в `pom.xml` песочницы: его добавили в статье 2 ради проверки
настроек. В стартер веба он не входит (та же статья).

**Как запускается.** Сам по себе — никак. Настройки проверяла
`@Validated` на классе (статья 2), тело проверяет `@Valid` перед
параметром ручки. Без неё аннотации на полях — просто надписи.

Правила для записи-запроса:

```java
public record OpenIncidentRequest(
        @NotBlank(message = "Нужен заголовок происшествия")               // не null и не одни пробелы
        @Size(max = 200, message = "Заголовок — не длиннее 200 знаков")   // как VARCHAR(200) в базе
        String title) {
}
```

* `@NotBlank` — строка есть и в ней есть хоть что-то, кроме пробелов.
  Слабее — `@NotEmpty`: «хоть один знак», пробел подойдёт. Ещё слабее —
  `@NotNull`: годится и пустая строка;
* `@Size(max = 200)` — не длиннее 200 знаков. Число — как в миграции
  таблицы: проверка в коде отвечает раньше базы и понятнее неё;
* `message` — текст для человека, его отдаст ответ. Без него валидатор
  подставит свой, и язык выберет не код. Клиент просит язык заголовком
  `Accept-Language`, а без заголовка берётся язык машины, где запущено
  приложение: тот же `{}` получит то `must not be blank`, то
  `не должно быть пустым`.

Аннотации — из пакета `jakarta.validation.constraints`, `@Valid` —
из `jakarta.validation`. Не из `javax` — об этой ловушке статья 2.

### @Valid: проверить до вызова

Вернёмся к сигнатуре ручки:

```java
public ResponseEntity<IncidentResponse> open(@Valid @RequestBody OpenIncidentRequest request)
```

Spring читает тело в запись и тут же отдаёт её валидатору. Нарушено
хоть одно правило — метод не вызывается вовсе. Вместо него Spring
бросает `MethodArgumentNotValidException`. В нём — все нарушенные
правила: какое поле и какой текст.

⚠️ Частая ошибка — забыть `@Valid`. Ничего не упадёт и ничего
не предупредит: аннотации на полях есть, а проверки нет. `{}` дойдёт
до службы, и клиент получит `500`. Поэтому в таблице случаев ручки
у каждого правила своя строка: забытую `@Valid` покажет красный тест,
а не дежурный в выходной.

### Ошибки тела — в той же форме

В статье 4 общий обработчик отвечал `404` на «такого нет», `400`
на «негодное» и `500` на всё остальное. Ошибки самого Spring он
пропускал дальше. И обещал в 💡: у ручек, которые принимают тело,
ошибок Spring больше. Вот они:

* `MethodArgumentNotValidException` — тело прочитано, правила нарушены.
  Оно помечено `ErrorResponse`, поэтому наш обработчик отдаст его Spring.
  Клиент получит `400`, но в форме Boot, без нашего `code`;
* `HttpMessageNotReadableException` — тело не прочитать: JSON оборван,
  массив вместо объекта, тела нет. Метки `ErrorResponse` у него нет.
  Значит, его поймает `unexpected`: `500` и строка `ERROR` в логе.
  Клиент прислал кривой JSON, а мы отвечаем «сломалось у нас» и тратим
  утро дежурного.

Обоим — свой метод в `ErrorHandler`, рядом с прежними:

```java
    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ErrorBody> invalidBody(MethodArgumentNotValidException e) {
        FieldError error = e.getBindingResult().getFieldError();          // первое нарушенное правило
        String message = error != null ? error.getDefaultMessage() : "Тело запроса не прошло проверку";
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(new ErrorBody("body_invalid", message));            // текст — из message правила
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ErrorBody> unreadableBody(HttpMessageNotReadableException e) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(new ErrorBody("body_unreadable", "Тело запроса — не тот JSON, который ждёт ручка"));
    }
```

* `getBindingResult()` — итог проверки: все нарушения разом.
  `getFieldError()` — первое из нарушений полей. Если оба правила
  нарушены сразу (201 пробел — и пустой, и длинный заголовок), ответ
  назовёт одно из них, и какое — не обещано. Для клиента это не беда:
  поправит одно — узнает о втором;
* `getDefaultMessage()` — тот самый текст из `message` у аннотации.
  `? :` — короткий `if`: условие, ответ «да», ответ «нет». Без него
  нарушение без поля, если такое когда-нибудь появится, дало бы
  `null` вместо текста;
* у `body_unreadable` текст свой, а не из исключения. Текст Jackson
  повторяет куски присланного — как `UUID.fromString` в статье 4. Наружу
  он не идёт.

Spring выбирает метод с самым близким типом (статья 4). У этих двух
исключений теперь свои методы, и до `unexpected` они не дойдут.
На остальные ошибки Spring по-прежнему отвечает сам. Скажем, тело
`text/plain` вместо JSON получит `415 Unsupported Media Type` — «не тот
формат тела».

Новые коды — `body_invalid` и `body_unreadable`. Это выбор песочницы.
В рабочем проекте коды ошибок — часть договора ручки, их называет
текст задачи.

---

## Часть 3. Ответ на запись

### 201 и Location

Ручка на чтение отвечает `200` — «вот ответ». Ручка, которая завела
новое, отвечает **`201 Created`** — «создал». И говорит, где теперь
это новое найти, — заголовком `Location`:

```
HTTP/1.1 201
Location: /game-day/incidents/b0feeae3-e3fe-472c-b5c6-4c3fc3f27696
Content-Type: application/json

{"id":"b0feeae3-e3fe-472c-b5c6-4c3fc3f27696","title":"База не отвечает",…}
```

`ResponseEntity.created(location)` ставит и статус, и заголовок.
`.body(opened)` кладёт в тело заведённое происшествие: клиент сразу
видит номер, время и дежурного, и второй запрос за ними не нужен.

Адрес в `Location` — без машины и порта, только путь. Так можно:
клиент допишет начало сам, из адреса, куда слал запрос. В песочнице
это ещё и проще проверить тестом.

### Закрыть: POST на действие

Теперь вторая ручка — «закрой происшествие». Какой метод взять? Кроме
`POST`, в HTTP есть ещё два, которые меняют:

* **`PUT`** — «замени целиком»: клиент присылает происшествие всё, как
  оно должно стать. Повтори `PUT` десять раз — итог как от одного.
  Такое свойство называют **идемпотентностью**;
* **`PATCH`** — «поменяй часть»: клиент присылает только то, что
  меняется, скажем `{"title": "…"}`.

Закрыть — не правка поля. Время закрытия ставит сервер, а у действия
есть правило: дважды не закрывают. Поэтому это не `PUT` и не `PATCH`,
а `POST` на адрес действия:

```java
    @PostMapping("/game-day/incidents/{id}/fix")      // действие над одним происшествием
    public IncidentResponse fix(@PathVariable("id") String id) {
        UUID incidentId = IncidentIds.parse(id);      // номер — строго, как в статье 4
        return service.fix(incidentId);               // 200 и происшествие уже закрытым
    }
```

Тела у этой ручки нет: всё, что нужно, — номер в пути. Номер разбирает
тот же `IncidentIds`, что у ручки по номеру, — с тем же `400` на мусор.

Деление частое: правка полей — `PATCH`, действие с правилом — `POST`
на `…/{id}/<действие>`. Встретишь и `PATCH` на действие. В рабочем
проекте новую ручку делают так же, как соседние, — одно правило
на приложение. Глагол в пути здесь не нарушает правило из статьи 4
«что сделать, говорит метод». Метод по-прежнему говорит «сделай»,
а путь называет, что именно.

### 409: противоречит тому, что уже есть

Что будет, если закрыть закрытое? Сущность это не пропустит: `fix`
из статьи 3б бросит `IllegalStateException`. Но обработчик такого
исключения не знает, и клиент получит `500`. А виноват не сервер:
просьба противоречит тому, что уже есть. Для этого в HTTP есть
**`409 Conflict`** (таблица статусов статьи 4).

Служба проверяет это сама, раньше сущности:

```java
    public IncidentResponse fix(UUID id) {
        Incident incident = repository.findById(id)
                .orElseThrow(() -> new NoSuchEntryException("incident_not_found", "Происшествие не найдено"));
        if (incident.getFixedAt() != null) {          // уже закрыто — это конфликт, а не поломка
            throw new ConflictException("incident_already_fixed", "Происшествие уже закрыто");
        }
        incident.fix(clock.instant());                // время закрытия — с часов сервера
        return IncidentResponse.of(repository.save(incident));
    }
```

`ConflictException` — третье своё исключение, устроено как
`NoSuchEntryException`: код и текст. В обработчике — свой метод, тоже
как у соседей:

```java
    @ExceptionHandler(ConflictException.class)
    public ResponseEntity<ErrorBody> conflict(ConflictException e) {
        return ResponseEntity.status(HttpStatus.CONFLICT)            // 409
                .body(new ErrorBody(e.getCode(), e.getMessage()));
    }
```

Проверка в службе не отменяет правила в сущности. Сущность сторожит
данные: кто бы её ни позвал, закрыть дважды не выйдет. Служба переводит
это правило на язык клиента — `409` с кодом.

💡 `POST` не идемпотентен. Нажал дежурный кнопку дважды или сеть
повторила запрос — в журнале два одинаковых происшествия. У «закрыть»
такой беды нет: второй раз ответит `409`, данные целы. Как защищают
от повтора «завести» — отдельная тема, побольше этой статьи.

### Все ответы двух ручек

| ручка | случай | ответ |
|---|---|---|
| завести | получилось | `201`, `Location`, происшествие в теле |
| завести | тело нарушает правило | `400`, `body_invalid` |
| завести | тело не прочитать | `400`, `body_unreadable` |
| завести | тело не JSON | `415`, ответ Spring |
| закрыть | получилось | `200`, происшествие с `fixedAt` |
| закрыть | кривой номер | `400`, `incident_id_invalid` |
| закрыть | нет такого | `404`, `incident_not_found` |
| закрыть | уже закрыто | `409`, `incident_already_fixed` |

Эта таблица и есть таблица случаев для теста. Тест — в части 4,
по строке на случай.

### Проверь руками: curl

Собери и запусти песочницу, как в статье 4: база — `docker run`
из статьи 3а, три переменные `SPRING_DATASOURCE_*`, потом
`./mvnw package` и `java -jar target/game-day-0.0.1-SNAPSHOT.jar`.

`curl` шлёт тело ключом `-d`, а заголовок — ключом `-H`. Без `-H`
curl назовёт тело формой, и ручка ответит `415`. Адрес можно
писать и без `http://`: curl допишет его сам.

```bash
curl -i -H 'Content-Type: application/json' -d '{"title":"База упала"}' localhost:8080/game-day/incidents
```

```
HTTP/1.1 201
Location: /game-day/incidents/dc5ccf2e-53b9-4ba7-9753-b1eafd088228
Content-Type: application/json
…

{"id":"dc5ccf2e-53b9-4ba7-9753-b1eafd088228","title":"База упала",
 "detectedAt":"2026-12-19T20:31:29.971788373Z","fixedAt":null,"dutyName":"duty-1"}
```

В `detectedAt` девять знаков после точки, а `GET` по этому номеру
вернёт шесть: `…29.971788Z`. Ответ собран из только что сохранённого
объекта, а база хранит время до микросекунды.

С `-d` curl сам шлёт `POST`. Номер у тебя свой — подставь его в адрес
закрытия:

```bash
curl -i -X POST http://localhost:8080/game-day/incidents/dc5ccf2e-53b9-4ba7-9753-b1eafd088228/fix
```

Здесь тела нет, поэтому метод называют явно: `-X POST`. Первый раз —
`200` и `fixedAt` с временем. Повтори — `409`
и `{"code":"incident_already_fixed","message":"Происшествие уже закрыто"}`.

И кривой JSON — кавычка не закрыта:

```bash
curl -i -H 'Content-Type: application/json' -d '{"title":"База' localhost:8080/game-day/incidents
```

`400` и `body_unreadable`. Загляни в лог: строк `ERROR` нет. Виноват
клиент, а не мы.

⚠️ Одинарные кавычки вокруг JSON — для Git Bash, macOS и Linux.
В Windows PowerShell и `cmd` кавычки устроены иначе. Работай в Git Bash,
как в статье 4.

---

## Часть 4. Тест среза с телом

### Запрос с телом в тесте

Срез — как в статье 4: `@WebMvcTest` с одним контроллером и заглушка
службы через `@MockitoBean`. Новое только в запросе:

```java
        assertThat(mvc.post().uri("/game-day/incidents")    // POST вместо get()
                .contentType(MediaType.APPLICATION_JSON)      // заголовок Content-Type
                .content("""
                        {"title": "Брокер не отвечает"}
                        """))                                 // тело — текстом
                .hasStatus(HttpStatus.CREATED)                // 201
                .hasHeader("Location", "/game-day/incidents/7d1e3c52-9a4b-4f10-8c2d-1b2a3c4d5e6f")
                .bodyJson().isStrictlyEqualTo("""…""");      // JSON целиком, как в статье 4
```

* `mvc.post()` — запрос `POST`, как `get()` в статье 4;
* `.contentType(…)` и `.content(…)` — заголовок и тело. Тело — просто
  текст: тест шлёт его как есть, даже кривой;
* `hasHeader("Location", …)` — заголовок есть и равен этой строке.

### Таблица негодных тел

Строки таблицы из части 3 про негодное тело — одним тестом, как
в статье 0:

```java
    @ParameterizedTest(name = "{0} → 400 {1}")
    @CsvSource(delimiter = '|', textBlock = """
            {}                          | body_invalid
            '{"title": "   "}'          | body_invalid
            '{"title": "Брокер'         | body_unreadable
            '["Брокер не отвечает"]'    | body_unreadable
            ''                          | body_unreadable
            """)
    void badBodyIs400(String body, String code) {
        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.APPLICATION_JSON)
                .content(body))
                .hasStatus(HttpStatus.BAD_REQUEST)
                .bodyJson().extractingPath("$.code").isEqualTo(code);
        verifyNoInteractions(service);                // до службы дело не дошло
    }
```

* Одинарные кавычки — кавычки самой таблицы. Внутри них запятые,
  пробелы и двойные кавычки JSON — часть значения. `''` — пустая строка:
  запрос без тела;
* `verifyNoInteractions(service)` — тело отвергнуто **до** службы.
  Забудь `@Valid`, и строки `{}` и пробелов покраснеют: негодный
  заголовок дойдёт до службы, а вместо `400` придёт `500`.

Заголовок в 201 знак в таблицу не влезает — у него свой тест:
`"x".repeat(201)` собирает строку из 201 буквы, а проверяется
`$.message` — текст из `@Size`. Свои тесты и у остального: лишние
поля пропущены, `text/plain` — `415`, у «закрыть» — `200`, `400`,
`404`, `409`. Все — в конце статьи.

Проверь, что таблица ловит то, ради чего написана. Убери из обработчика
метод для `HttpMessageNotReadableException` и запусти тест:
три строки покраснеют с `500` вместо `400`. Тест, который не краснел,
ничего не доказал. Подробно об этом — в
[статье 5 «Тест, который ничего не проверяет»](https://hammerhall.io/ledger/testing/5-test-that-checks-nothing)
серии «От красного к зелёному». Посмотрел — верни метод на место.

### Служба — без Spring

Правила службы — время с часов, дежурный из графика, `409` на второе
закрытие — проверяют без Spring и без базы. Хранилище и оповещение —
заглушки Mockito. Spring здесь нет, поэтому их делает не `@MockitoBean`,
а `mock(IncidentRepository.class)` прямо в поле теста. Часы —
остановленные (статья 1):

```java
    @Test
    void refusesToFixTwice() {
        Incident incident = new Incident("Брокер не отвечает", T0, "duty-1");
        incident.fix(T1);                                         // уже закрыто
        when(repository.findById(ID)).thenReturn(Optional.of(incident));

        assertThatThrownBy(() -> serviceAt(T1).fix(ID))           // ждём исключение
                .isInstanceOf(ConflictException.class)
                .hasMessage("Происшествие уже закрыто");
        verify(repository, never()).save(any(Incident.class));    // и ничего не записано
    }
```

* `serviceAt(T1)` — маленький метод теста: служба с часами,
  остановленными на `T1` (целиком — в конце статьи);
* `assertThatThrownBy(() -> …)` — AssertJ: «этот код бросит
  исключение»; дальше — какого типа и с каким текстом;
* `verify(repository, never()).save(…)` — Mockito: `save` не звали
  ни разу. Отказ должен случиться раньше записи;
* `any(Incident.class)` — «с любым происшествием».

**Запуск.** Оба класса — без базы и без Docker:
`./mvnw test -Dtest='IncidentChange*Test'`. Звёздочка — шаблон имени,
кавычки — чтобы её не тронул bash.

Здесь — приём, а не полный набор: в рабочем проекте таблицу случаев
ручки даёт текст задачи, и тест повторяет каждую её строку.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему в теле «заведи происшествие» только заголовок? Что плохого,
   если время и дежурного пришлёт клиент?
2. Чем запись-запрос отличается от сущности `Incident` и зачем она
   отдельная?
3. Что делают `@RequestBody` и `@Valid`? Что будет, если забыть каждую
   из них?
4. Чем `@NotBlank` отличается от `@NotNull`? Почему `@Size(max = 200)`,
   если базе и так не дать длинный заголовок?
5. Кривой JSON без нового метода обработчика получил бы `500`. Почему
   именно `500`, а `{}` — `400`, хоть и в чужой форме?
6. Почему ручка «заведи» отвечает `201`, а не `200`? Что в `Location`
   и зачем он клиенту?
7. Чем `POST`, `PUT` и `PATCH` отличаются друг от друга? Почему «закрыть»
   — `POST` на `…/{id}/fix`?
8. Второе закрытие — `409`. Почему служба проверяет это сама, если
   сущность всё равно не даст закрыть дважды?

---

## Что дальше

Дальше — [статья 5 «Ручка целиком»](https://hammerhall.io/ledger/articles/5-full-endpoint):
слои, список со страницами, вход и роли, тесты каждого слоя. Она
продолжает песочницу после статьи 4: ручек этой статьи в ней нет.

## Первоисточники

* [RFC 9110: HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html) —
  `POST`, `PUT` и идемпотентность — раздел 9; `201 Created`, `409 Conflict` —
  раздел 15; заголовок `Location` — раздел 10.2.2;
* [RFC 5789: PATCH Method for HTTP](https://www.rfc-editor.org/rfc/rfc5789.html) —
  чем `PATCH` отличается от `PUT`;
* [Spring Framework: @RequestBody](https://docs.spring.io/spring-framework/reference/web/webmvc/mvc-controller/ann-methods/requestbody.html) —
  чтение тела и проверка через `@Valid`;
* [Spring Boot: Validation](https://docs.spring.io/spring-boot/reference/io/validation.html) —
  что включает стартер проверки;
* [Jakarta Bean Validation 3.1](https://jakarta.ee/specifications/bean-validation/3.1/) —
  стандарт и список встроенных правил;
* [Spring Framework: MockMvc — AssertJ Integration](https://docs.spring.io/spring-framework/reference/testing/mockmvc/assertj.html) —
  запросы с телом и проверки заголовков в `MockMvcTester`.

---

## Пример целиком — с импортами

Пример. Запускай в песочнице `game-day` после статьи 4 — лучше
в отдельной ветке git или в копии папки. Статья 5 продолжает песочницу
после статьи 4. Её охрана закрывает всё, чего нет в её таблице
ручек, — и с ручками этой статьи её тест периметра покраснеет.

От статьи 4 всё остаётся как было: `pom.xml`, сущность, хранилище,
`IncidentController`, `IncidentService`, миграция, тесты. Зависимостей
добавлять не нужно: `spring-boot-starter-validation` в `pom.xml` есть
со статьи 2. Ниже — три новых класса в `example.gameday.journal`,
`ConflictException` и `ErrorHandler` целиком, два новых теста.
Docker нужен только тестам на базе из прошлых статей; эти два — без него.

```java
// src/main/java/example/gameday/ConflictException.java
package example.gameday;

/** «Противоречит тому, что уже есть»: обработчик ответит 409. Код — для машины, текст — для человека. */
public class ConflictException extends RuntimeException {

    private final String code;

    public ConflictException(String code, String message) {
        super(message);
        this.code = code;
    }

    public String getCode() {
        return code;
    }
}
```

```java
// src/main/java/example/gameday/ErrorHandler.java
package example.gameday;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.TypeMismatchException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.ErrorResponse;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class ErrorHandler {

    private static final Logger logger = LoggerFactory.getLogger(ErrorHandler.class);

    @ExceptionHandler(NoSuchEntryException.class)
    public ResponseEntity<ErrorBody> noSuchEntry(NoSuchEntryException e) {
        return ResponseEntity.status(HttpStatus.NOT_FOUND)
                .body(new ErrorBody(e.getCode(), e.getMessage()));
    }

    @ExceptionHandler(InvalidInputException.class)
    public ResponseEntity<ErrorBody> invalidInput(InvalidInputException e) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(new ErrorBody(e.getCode(), e.getMessage()));
    }

    @ExceptionHandler(ConflictException.class)
    public ResponseEntity<ErrorBody> conflict(ConflictException e) {
        return ResponseEntity.status(HttpStatus.CONFLICT)
                .body(new ErrorBody(e.getCode(), e.getMessage()));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ErrorBody> invalidBody(MethodArgumentNotValidException e) {
        FieldError error = e.getBindingResult().getFieldError();
        String message = error != null ? error.getDefaultMessage() : "Тело запроса не прошло проверку";
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(new ErrorBody("body_invalid", message));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ErrorBody> unreadableBody(HttpMessageNotReadableException e) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                .body(new ErrorBody("body_unreadable", "Тело запроса — не тот JSON, который ждёт ручка"));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorBody> unexpected(Exception e) throws Exception {
        if (e instanceof ErrorResponse || e instanceof TypeMismatchException) {
            throw e;
        }
        logger.error("Непредвиденная ошибка", e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(new ErrorBody("unexpected_error", "Непредвиденная ошибка"));
    }
}
```

```java
// src/main/java/example/gameday/journal/OpenIncidentRequest.java
package example.gameday.journal;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Тело POST /game-day/incidents: что заметили. Время и дежурного ставит сервер. */
public record OpenIncidentRequest(
        @NotBlank(message = "Нужен заголовок происшествия")
        @Size(max = 200, message = "Заголовок — не длиннее 200 знаков")
        String title) {
}
```

```java
// src/main/java/example/gameday/journal/IncidentChangeService.java
package example.gameday.journal;

import example.gameday.ConflictException;
import example.gameday.NoSuchEntryException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.util.UUID;

@Service
@Transactional
public class IncidentChangeService {

    private final IncidentRepository repository;
    private final DutyRoster roster;
    private final Notifier notifier;
    private final Clock clock;

    public IncidentChangeService(IncidentRepository repository, DutyRoster roster,
                                 Notifier notifier, Clock clock) {
        this.repository = repository;
        this.roster = roster;
        this.notifier = notifier;
        this.clock = clock;
    }

    public IncidentResponse open(String title) {
        Incident incident = repository.save(new Incident(title, clock.instant(), roster.currentDuty()));
        notifier.send(incident.getDutyName(), title + " — замечено " + incident.getDetectedAt());
        return IncidentResponse.of(incident);
    }

    public IncidentResponse fix(UUID id) {
        Incident incident = repository.findById(id)
                .orElseThrow(() -> new NoSuchEntryException("incident_not_found", "Происшествие не найдено"));
        if (incident.getFixedAt() != null) {
            throw new ConflictException("incident_already_fixed", "Происшествие уже закрыто");
        }
        incident.fix(clock.instant());
        return IncidentResponse.of(repository.save(incident));
    }
}
```

```java
// src/main/java/example/gameday/journal/IncidentChangeController.java
package example.gameday.journal;

import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import java.net.URI;
import java.util.UUID;

@RestController
public class IncidentChangeController {

    private final IncidentChangeService service;

    public IncidentChangeController(IncidentChangeService service) {
        this.service = service;
    }

    @PostMapping("/game-day/incidents")
    public ResponseEntity<IncidentResponse> open(@Valid @RequestBody OpenIncidentRequest request) {
        IncidentResponse opened = service.open(request.title());
        URI location = URI.create("/game-day/incidents/" + opened.id());
        return ResponseEntity.created(location).body(opened);
    }

    @PostMapping("/game-day/incidents/{id}/fix")
    public IncidentResponse fix(@PathVariable("id") String id) {
        UUID incidentId = IncidentIds.parse(id);
        return service.fix(incidentId);
    }
}
```

```java
// src/test/java/example/gameday/journal/IncidentChangeControllerTest.java
package example.gameday.journal;

import example.gameday.ConflictException;
import example.gameday.NoSuchEntryException;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

import java.time.Instant;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@WebMvcTest(IncidentChangeController.class)
class IncidentChangeControllerTest {

    private static final UUID ID = UUID.fromString("7d1e3c52-9a4b-4f10-8c2d-1b2a3c4d5e6f");
    private static final Instant T0 = Instant.parse("2026-10-14T10:05:00Z");

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private IncidentChangeService service;

    @Test
    void opensIncident() {
        when(service.open("Брокер не отвечает"))
                .thenReturn(new IncidentResponse(ID, "Брокер не отвечает", T0, null, "duty-1"));

        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"title": "Брокер не отвечает"}
                        """))
                .hasStatus(HttpStatus.CREATED)
                .hasHeader("Location", "/game-day/incidents/7d1e3c52-9a4b-4f10-8c2d-1b2a3c4d5e6f")
                .bodyJson().isStrictlyEqualTo("""
                        {"id": "7d1e3c52-9a4b-4f10-8c2d-1b2a3c4d5e6f",
                         "title": "Брокер не отвечает",
                         "detectedAt": "2026-10-14T10:05:00Z",
                         "fixedAt": null,
                         "dutyName": "duty-1"}
                        """);
    }

    @Test
    void ignoresFieldsTheServerSetsItself() {
        when(service.open("Брокер не отвечает"))
                .thenReturn(new IncidentResponse(ID, "Брокер не отвечает", T0, null, "duty-1"));

        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"title": "Брокер не отвечает",
                         "dutyName": "admin",
                         "detectedAt": "2020-01-01T00:00:00Z"}
                        """))
                .hasStatus(HttpStatus.CREATED)
                .bodyJson().extractingPath("$.dutyName").isEqualTo("duty-1");
    }

    @ParameterizedTest(name = "{0} → 400 {1}")
    @CsvSource(delimiter = '|', textBlock = """
            {}                          | body_invalid
            '{"title": "   "}'          | body_invalid
            '{"title": "Брокер'         | body_unreadable
            '["Брокер не отвечает"]'    | body_unreadable
            ''                          | body_unreadable
            """)
    void badBodyIs400(String body, String code) {
        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.APPLICATION_JSON)
                .content(body))
                .hasStatus(HttpStatus.BAD_REQUEST)
                .bodyJson().extractingPath("$.code").isEqualTo(code);
        verifyNoInteractions(service);
    }

    @Test
    void tooLongTitleIs400() {
        String title = "x".repeat(201);

        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"title\": \"" + title + "\"}"))
                .hasStatus(HttpStatus.BAD_REQUEST)
                .bodyJson().extractingPath("$.message").isEqualTo("Заголовок — не длиннее 200 знаков");
        verifyNoInteractions(service);
    }

    @Test
    void notJsonIs415() {
        assertThat(mvc.post().uri("/game-day/incidents")
                .contentType(MediaType.TEXT_PLAIN)
                .content("Брокер не отвечает"))
                .hasStatus(HttpStatus.UNSUPPORTED_MEDIA_TYPE);
        verifyNoInteractions(service);
    }

    @Test
    void fixesIncident() {
        when(service.fix(ID)).thenReturn(new IncidentResponse(ID, "Брокер не отвечает",
                T0, Instant.parse("2026-10-14T10:40:00Z"), "duty-1"));

        assertThat(mvc.post().uri("/game-day/incidents/{id}/fix", ID))
                .hasStatusOk()
                .bodyJson().extractingPath("$.fixedAt").isEqualTo("2026-10-14T10:40:00Z");
    }

    @Test
    void fixingTwiceIs409() {
        when(service.fix(ID))
                .thenThrow(new ConflictException("incident_already_fixed", "Происшествие уже закрыто"));

        assertThat(mvc.post().uri("/game-day/incidents/{id}/fix", ID))
                .hasStatus(HttpStatus.CONFLICT)
                .bodyJson().extractingPath("$.code").isEqualTo("incident_already_fixed");
    }

    @Test
    void fixingUnknownIs404() {
        when(service.fix(ID))
                .thenThrow(new NoSuchEntryException("incident_not_found", "Происшествие не найдено"));

        assertThat(mvc.post().uri("/game-day/incidents/{id}/fix", ID))
                .hasStatus(HttpStatus.NOT_FOUND)
                .bodyJson().extractingPath("$.code").isEqualTo("incident_not_found");
    }

    @Test
    void fixingBadIdIs400() {
        assertThat(mvc.post().uri("/game-day/incidents/{id}/fix", "abc"))
                .hasStatus(HttpStatus.BAD_REQUEST)
                .bodyJson().extractingPath("$.code").isEqualTo("incident_id_invalid");
        verifyNoInteractions(service);
    }
}
```

```java
// src/test/java/example/gameday/journal/IncidentChangeServiceTest.java
package example.gameday.journal;

import example.gameday.ConflictException;
import example.gameday.NoSuchEntryException;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class IncidentChangeServiceTest {

    private static final UUID ID = UUID.fromString("7d1e3c52-9a4b-4f10-8c2d-1b2a3c4d5e6f");
    private static final Instant T0 = Instant.parse("2026-10-14T10:05:00Z");
    private static final Instant T1 = Instant.parse("2026-10-14T10:40:00Z");

    private final IncidentRepository repository = mock(IncidentRepository.class);
    private final Notifier notifier = mock(Notifier.class);

    private IncidentChangeService serviceAt(Instant now) {
        return new IncidentChangeService(repository, new DutyRoster("duty-1"), notifier,
                Clock.fixed(now, ZoneOffset.UTC));
    }

    @Test
    void opensWithServerTimeAndDuty() {
        when(repository.save(any(Incident.class))).thenAnswer(call -> call.getArgument(0));

        IncidentResponse opened = serviceAt(T0).open("Брокер не отвечает");

        assertThat(opened.detectedAt()).isEqualTo(T0);
        assertThat(opened.dutyName()).isEqualTo("duty-1");
        assertThat(opened.fixedAt()).isNull();
        verify(notifier).send("duty-1", "Брокер не отвечает — замечено 2026-10-14T10:05:00Z");
    }

    @Test
    void fixesOpenIncident() {
        Incident incident = new Incident("Брокер не отвечает", T0, "duty-1");
        when(repository.findById(ID)).thenReturn(Optional.of(incident));
        when(repository.save(any(Incident.class))).thenAnswer(call -> call.getArgument(0));

        IncidentResponse fixed = serviceAt(T1).fix(ID);

        assertThat(fixed.fixedAt()).isEqualTo(T1);
    }

    @Test
    void refusesToFixTwice() {
        Incident incident = new Incident("Брокер не отвечает", T0, "duty-1");
        incident.fix(T1);
        when(repository.findById(ID)).thenReturn(Optional.of(incident));

        assertThatThrownBy(() -> serviceAt(T1).fix(ID))
                .isInstanceOf(ConflictException.class)
                .hasMessage("Происшествие уже закрыто");
        verify(repository, never()).save(any(Incident.class));
    }

    @Test
    void unknownIncidentIsNotFound() {
        when(repository.findById(ID)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> serviceAt(T1).fix(ID))
                .isInstanceOf(NoSuchEntryException.class);
    }
}
```
