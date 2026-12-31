# Hammerhall Ledger

[![Сборка и примеры статей](https://github.com/Hammerhall/hammerhall-ledger/actions/workflows/site.yml/badge.svg?branch=main)](https://github.com/Hammerhall/hammerhall-ledger/actions/workflows/site.yml)

Статьи для начинающих Java-разработчиков от Hammerhall: Stream API шаг за шагом,
алгоритмы на стримах, Spring Boot и веб-сервис с нуля, дорога
к Spring Boot, тесты, проверки пул-реквеста,
своя база данных.

**Читать удобнее на сайте → [hammerhall.io/ledger](https://hammerhall.io/ledger)**

**English edition → [en/README.md](en/README.md)** · [hammerhall.io/en/ledger](https://hammerhall.io/en/ledger)

Здесь лежат те же тексты в Markdown. Ссылки внутри статей ведут на сайт:
там соседние статьи и задачи для практики. Код из статей —
в [`examples/`](examples/): его собирает и запускает каждый прогон.

---

# Кузни

Теория к задачам кузниц Stream Forge, Spring Context Forge и Spring Web
Forge. Пример во всех статьях — кофейня «Наковальня»: её заказы,
а в «Spring шаг за шагом» — программа для стойки и приложение.

## Стримы в Java

Java Stream API от первого `filter` до своего коллектора и сборщиков —
шагов конвейера с памятью. Сквозной пример — заказы кофейни. Код каждого
примера прогнан на JDK 25.

### Стримы по шагам

Конвейер и ленивость, `Optional`, сортировка, `flatMap`, группировки
и коллекторы, числа, две коллекции.

| № | Статья | Текст |
|---|---|---|
| 1 | [Стрим вместо цикла: конвейер для коллекций](https://hammerhall.io/ledger/streams/1-stream-instead-of-loop) | [md](streams/01-stream-instead-of-loop.md) |
| 2 | [`filter`, `map` и `Optional` без страха](https://hammerhall.io/ledger/streams/2-filter-map-optional) | [md](streams/02-filter-map-optional.md) |
| 3 | [Сортировка: компараторы и ловушка `reversed`](https://hammerhall.io/ledger/streams/3-sorting) | [md](streams/03-sorting.md) |
| 4 | [`flatMap`: списки внутри объектов](https://hammerhall.io/ledger/streams/4-flatmap) | [md](streams/04-flatmap.md) |
| 5 | [`groupingBy` и `toMap`: раскладываем по группам](https://hammerhall.io/ledger/streams/5-grouping) | [md](streams/05-grouping.md) |
| 6 | [Коллекторы внутри группы](https://hammerhall.io/ledger/streams/6-downstream-collectors) | [md](streams/06-downstream-collectors.md) |
| 7 | [Стрим по `Map`: сортировка по значению и «топ-N»](https://hammerhall.io/ledger/streams/7-streams-over-maps) | [md](streams/07-streams-over-maps.md) |
| 8 | [Числа: `IntStream`, суммы и переполнение](https://hammerhall.io/ledger/streams/8-number-streams) | [md](streams/08-number-streams.md) |
| 9 | [Две коллекции: индекс вместо стрима в стриме](https://hammerhall.io/ledger/streams/9-two-collections) | [md](streams/09-two-collections.md) |
| 10 | [Свой коллектор и когда цикл лучше](https://hammerhall.io/ledger/streams/10-own-collector) | [md](streams/10-own-collector.md) |

### Gatherers: новый шаг конвейера

Шаг конвейера с памятью: готовые и свои сборщики, медленный сервис,
параллельный стрим и время в стриме.

| № | Статья | Текст |
|---|---|---|
| 11 | [`gather`: окна, нарастающий итог и свёртка](https://hammerhall.io/ledger/streams/11-gather) | [md](streams/11-gather.md) |

## Алгоритмы на стримах

Как сравнивать коллекции, считать по порядку и судить о каждом по опоре —
и сколько стоит каждое решение, когда данных становится вдвое больше.
Пример — месяц заказов кофейни «Наковальня». Код прогнан на JDK 25.

### Сравнить коллекции

Множества, пары, сходство.

| № | Статья | Текст |
|---|---|---|
| 1 | [Множества как алгебра: пересечение, разность, подмножество](https://hammerhall.io/ledger/algorithms/1-set-algebra) | [md](algorithms/01-set-algebra.md) |
| 2 | [Множество как ключ карты: самые популярные комбо](https://hammerhall.io/ledger/algorithms/2-set-as-key) | [md](algorithms/02-set-as-key.md) |
| 3 | [Пары «все со всеми»: почему n² не взлетает](https://hammerhall.io/ledger/algorithms/3-all-pairs) | [md](algorithms/03-all-pairs.md) |
| 4 | [Пары внутри записи и обратный индекс](https://hammerhall.io/ledger/algorithms/4-inverted-index) | [md](algorithms/04-inverted-index.md) |
| 5 | [Сходство множеств: коэффициент Жаккара](https://hammerhall.io/ledger/algorithms/5-jaccard) | [md](algorithms/05-jaccard.md) |
| 6 | [Векторы: косинус, расстояние, ближайшие соседи](https://hammerhall.io/ledger/algorithms/6-vectors) | [md](algorithms/06-vectors.md) |

### Порядок и соседи

Сосед слева, два указателя, серии, окна и первое появление.

| № | Статья | Текст |
|---|---|---|
| 7 | [Отсортируй и пройди: соседи, два указателя, слияние](https://hammerhall.io/ledger/algorithms/7-sort-and-scan) | [md](algorithms/07-sort-and-scan.md) |
| 8 | [Серии и разрывы](https://hammerhall.io/ledger/algorithms/8-runs-and-gaps) | [md](algorithms/08-runs-and-gaps.md) |
| 9 | [Окно: наивное и инкрементальное, префиксные суммы](https://hammerhall.io/ledger/algorithms/9-sliding-window) | [md](algorithms/09-sliding-window.md) |
| 10 | [Первое появление и накопительное объединение](https://hammerhall.io/ledger/algorithms/10-first-seen) | [md](algorithms/10-first-seen.md) |

### Опора и отклонение

Доли и округление, среднее, медиана, ранги, разброс, концентрация и связь двух величин.

| № | Статья | Текст |
|---|---|---|
| 11 | [Числа без сюрпризов: проценты, округление, `double`](https://hammerhall.io/ledger/algorithms/11-numbers) | [md](algorithms/11-numbers.md) |
| 12 | [Две фазы: опора, потом оценка](https://hammerhall.io/ledger/algorithms/12-two-passes) | [md](algorithms/12-two-passes.md) |
| 13 | [Медиана и перцентили](https://hammerhall.io/ledger/algorithms/13-median-and-percentiles) | [md](algorithms/13-median-and-percentiles.md) |
| 14 | [Ранги и ничьи](https://hammerhall.io/ledger/algorithms/14-ranks-and-ties) | [md](algorithms/14-ranks-and-ties.md) |
| 15 | [Top-k: сортировка или куча](https://hammerhall.io/ledger/algorithms/15-top-k) | [md](algorithms/15-top-k.md) |
| 16 | [Разброс и z-оценка](https://hammerhall.io/ledger/algorithms/16-spread-and-z-score) | [md](algorithms/16-spread-and-z-score.md) |
| 17 | [Концентрация: доля лидеров, HHI, Джини, энтропия](https://hammerhall.io/ledger/algorithms/17-concentration) | [md](algorithms/17-concentration.md) |
| 18 | [Исключение по одному](https://hammerhall.io/ledger/algorithms/18-leave-one-out) | [md](algorithms/18-leave-one-out.md) |
| 19 | [Корреляция и регрессия](https://hammerhall.io/ledger/algorithms/19-correlation) | [md](algorithms/19-correlation.md) |

## Spring шаг за шагом

Spring Boot 4 с нуля: кто создаёт объекты программы и как веб-сервис
отвечает на запрос. Теория к задачам двух кузниц: «Кто собрал программу» —
Spring Context Forge, остальные части — Spring Web Forge. Пример — кофейня
«Наковальня»: проект Maven на Spring Boot 4.2, который растёт от статьи
к статье; его код собирает и проверяет каждый прогон.

Части стоят в порядке чтения. У статей о Boot номера с буквой: Б1, Б2.

### Кто собрал программу

Для тех, кто Spring ещё не видел: что такое бин, кто создаёт объекты
программы и отдаёт их друг другу, откуда она берёт настройки и что делает
от запуска до закрытия.

| № | Статья | Текст | Код |
|---|---|---|---|
| Б1 | [Кто создаёт объекты, если не ты](https://hammerhall.io/ledger/spring/b1-who-creates) | [md](spring/b1-who-creates.md) | [пример](examples/spring/b1-who-creates) |
| Б2 | [Как сделать бином чужой класс](https://hammerhall.io/ledger/spring/b2-foreign-class) | [md](spring/b2-foreign-class.md) | [пример](examples/spring/b2-foreign-class) |
| Б3 | [Две кофемашины: какую получит бариста](https://hammerhall.io/ledger/spring/b3-two-of-a-kind) | [md](spring/b3-two-of-a-kind.md) | [пример](examples/spring/b3-two-of-a-kind) |
| Б4 | [Первая настройка: сколько граммов на порцию](https://hammerhall.io/ledger/spring/b4-first-setting) | [md](spring/b4-first-setting.md) | [пример](examples/spring/b4-first-setting) |
| Б5 | [Профиль для теста: число, которое не меняется](https://hammerhall.io/ledger/spring/b5-test-profile) | [md](spring/b5-test-profile.md) | [пример](examples/spring/b5-test-profile) |
| Б6 | [От запуска до закрытия](https://hammerhall.io/ledger/spring/b6-start-and-stop) | [md](spring/b6-start-and-stop.md) | [пример](examples/spring/b6-start-and-stop) |

### Сервис отвечает

Для тех, кто Spring-приложение ещё не видел: запрос и ответ, контроллер,
JSON, адрес и параметры, тело запроса и статусы, методы одного адреса
и первый тест.

| № | Статья | Текст | Код |
|---|---|---|---|
| 0 | [Что происходит, когда гость открывает меню](https://hammerhall.io/ledger/spring/0-what-happens) | [md](spring/00-what-happens.md) | [пример](examples/spring/00-what-happens) |
| 1 | [Меню по адресу](https://hammerhall.io/ledger/spring/1-menu) | [md](spring/01-menu.md) | [пример](examples/spring/01-menu) |
| 2 | [Как запись становится JSON](https://hammerhall.io/ledger/spring/2-json) | [md](spring/02-json.md) | [пример](examples/spring/02-json) |
| 3 | [Что говорит адрес](https://hammerhall.io/ledger/spring/3-address) | [md](spring/03-address.md) | [пример](examples/spring/03-address) |
| 4 | [Заказ с телефона](https://hammerhall.io/ledger/spring/4-order) | [md](spring/04-order.md) | [пример](examples/spring/04-order) |
| 5 | [Один заказ — разные действия](https://hammerhall.io/ledger/spring/5-methods) | [md](spring/05-methods.md) | [пример](examples/spring/05-methods) |
| 6 | [Проверь свой сервис тестом](https://hammerhall.io/ledger/spring/6-test) | [md](spring/06-test.md) | [пример](examples/spring/06-test) |

### Ручка всерьёз

Сервисом пользуются всерьёз. Как проверить запрос и отказать внятно,
отдать длинный список, файл и ответ нужного вида, открыть меню чужому
сайту, самому спросить другой сервис и написать тест, который ловит
поломку.

| № | Статья | Текст | Код |
|---|---|---|---|
| 7 | [Плохой заказ — внятный отказ](https://hammerhall.io/ledger/spring/7-validation) | [md](spring/07-validation.md) | [пример](examples/spring/07-validation) |
| 8 | [Ошибки одним языком](https://hammerhall.io/ledger/spring/8-errors) | [md](spring/08-errors.md) | [пример](examples/spring/08-errors) |
| 9а | [Длинный список](https://hammerhall.io/ledger/spring/9a-lists) | [md](spring/09a-lists.md) | [пример](examples/spring/09a-lists) |
| 9б | [Один ответ — разные виды](https://hammerhall.io/ledger/spring/9b-shapes) | [md](spring/09b-shapes.md) | [пример](examples/spring/09b-shapes) |
| 10а | [Не только JSON](https://hammerhall.io/ledger/spring/10a-formats) | [md](spring/10a-formats.md) | [пример](examples/spring/10a-formats) |
| 10б | [Что ещё присылает клиент](https://hammerhall.io/ledger/spring/10b-requests) | [md](spring/10b-requests.md) | [пример](examples/spring/10b-requests) |
| 11 | [Свои типы в адресе и в теле](https://hammerhall.io/ledger/spring/11-types) | [md](spring/11-types.md) | [пример](examples/spring/11-types) |
| 12 | [Меню на чужом сайте](https://hammerhall.io/ledger/spring/12-cors) | [md](spring/12-cors.md) | [пример](examples/spring/12-cors) |
| 13а | [Кофейня звонит сама](https://hammerhall.io/ledger/spring/13a-rest-client) | [md](spring/13a-rest-client.md) | [пример](examples/spring/13a-rest-client) |
| 13б | [Поставщик не отвечает](https://hammerhall.io/ledger/spring/13b-supplier-fails) | [md](spring/13b-supplier-fails.md) | [пример](examples/spring/13b-supplier-fails) |
| 14 | [Тест, который ловит поломку](https://hammerhall.io/ledger/spring/14-test-catches) | [md](spring/14-test-catches.md) | [пример](examples/spring/14-test-catches) |

---

# Фабрика данных

Как сделать свой набор данных: взять чужое по лицензии, придумать
остальное, проверить и отдать. Приёмы — из открытого репозитория
[hammerhall-data](https://github.com/Hammerhall/hammerhall-data), а пример
свой — песочница `velo`: генератор данных выдуманного велопроката
на Java 25, без Spring. Он растёт от статьи к статье.

## Как сделать свою базу данных

От лицензии чужого набора до своей базы в Postgres, которую можно отдать
другому.

| № | Статья | Текст | Код |
|---|---|---|---|
| 1 | [Почему свои данные: лицензия чужого набора и слово NonCommercial](https://hammerhall.io/ledger/data/1-why-own-data) | [md](data/01-why-own-data.md) | [пример](examples/data/01-why-own-data) |
| 2 | [Снимок источника: почему прошлый отчёт перестал сходиться и при чём тут sha256](https://hammerhall.io/ledger/data/2-source-snapshot) | [md](data/02-source-snapshot.md) | [пример](examples/data/02-source-snapshot) |
| 3 | [Одно описание схемы: CREATE TABLE, файл TSV и тест, который не даёт им разойтись](https://hammerhall.io/ledger/data/3-one-schema) | [md](data/03-one-schema.md) | [пример](examples/data/03-one-schema) |
| 4 | [Случайность, которая повторяется: seed и генератор тестовых данных на Java](https://hammerhall.io/ledger/data/4-repeatable-randomness) | [md](data/04-repeatable-randomness.md) | [пример](examples/data/04-repeatable-randomness) |
| 5 | [Содержимое, а не байты: почему у одинаковых данных разная сумма sha256](https://hammerhall.io/ledger/data/5-content-not-bytes) | [md](data/05-content-not-bytes.md) | [пример](examples/data/05-content-not-bytes) |
| 6 | [Номера, которые не съезжают: стабильные id в своём наборе данных](https://hammerhall.io/ledger/data/6-stable-ids) | [md](data/06-stable-ids.md) | [пример](examples/data/06-stable-ids) |
| 7 | [Правдоподобные тестовые данные: сезон, дни недели и цена](https://hammerhall.io/ledger/data/7-plausible-data) | [md](data/07-plausible-data.md) | [пример](examples/data/07-plausible-data) |
| 8 | [Ссылки на сотни миллионов строк: как проверить внешние ключи и уместиться в память](https://hammerhall.io/ledger/data/8-references-at-scale) | [md](data/08-references-at-scale.md) | [пример](examples/data/08-references-at-scale) |
| 9 | [Три размера одного набора: на маленьких тестовых данных зелёное, на полных падает](https://hammerhall.io/ledger/data/9-three-sizes) | [md](data/09-three-sizes.md) | [пример](examples/data/09-three-sizes) |
| 10 | [Нарочная грязь: зачем портить тестовые данные и как не испортить лишнего](https://hammerhall.io/ledger/data/10-planted-dirt) | [md](data/10-planted-dirt.md) | [пример](examples/data/10-planted-dirt) |
| 11 | [Паспорт, входы и граф наборов: как по sha256 узнать, что чужие данные подменили](https://hammerhall.io/ledger/data/11-passport-and-inputs) | [md](data/11-passport-and-inputs.md) | [пример](examples/data/11-passport-and-inputs) |
| 12 | [Выпуск: как разрезать файл больше 2 ГиБ для GitHub Releases и собрать обратно](https://hammerhall.io/ledger/data/12-release) | [md](data/12-release.md) | [пример](examples/data/12-release) |
| 13 | [Проверка у того, кто скачал: почему манифеста мало и как загрузить набор в Postgres](https://hammerhall.io/ledger/data/13-check-after-download) | [md](data/13-check-after-download.md) | [пример](examples/data/13-check-after-download) |
| 14 | [Имена, которых нет: выдуманные люди в тестовых данных и внутренние слова в выпуске](https://hammerhall.io/ledger/data/14-names-that-dont-exist) | [md](data/14-names-that-dont-exist.md) | [пример](examples/data/14-names-that-dont-exist) |
| 15 | [Спецификация, код и сверка: почему описание данных врёт и как поймать это тестом](https://hammerhall.io/ledger/data/15-spec-code-reconcile) | [md](data/15-spec-code-reconcile.md) | [пример](examples/data/15-spec-code-reconcile) |

## Когда данные меняются

База загружена, а на следующий день в ней что-то поменялось.

| № | Статья | Текст | Код |
|---|---|---|---|
| 16 | [История изменений: почему `UPDATE` переписывает прошлое](https://hammerhall.io/ledger/data/16-history) | [md](data/16-history.md) | [пример](examples/data/16-history) |
| 17 | [Журнал изменений: копия базы без ночной перезаливки](https://hammerhall.io/ledger/data/17-change-log) | [md](data/17-change-log.md) | [пример](examples/data/17-change-log) |
| 18 | [Одна база на несколько наборов: схемы и ключи между ними](https://hammerhall.io/ledger/data/18-one-database) | [md](data/18-one-database.md) | [пример](examples/data/18-one-database) |
| 19 | [Производственный календарь: почему рабочую субботу нельзя вычислить](https://hammerhall.io/ledger/data/19-work-calendar) | [md](data/19-work-calendar.md) | [пример](examples/data/19-work-calendar) |
| 20 | [Сырой ответ в JSONB: что хранить целиком, а что столбцами](https://hammerhall.io/ledger/data/20-raw-json) | [md](data/20-raw-json.md) | [пример](examples/data/20-raw-json) |
| 21 | [Таблица, которая не помещается в память: поток в Java и секции в Postgres](https://hammerhall.io/ledger/data/21-big-events) | [md](data/21-big-events.md) | [пример](examples/data/21-big-events) |

---

# Assurance

Как держать порядок в мире, где живёт код: проверки пул-реквеста, которым
можно верить. Пример — город, у ворот которого смотрят, что везут в его
лавки: песочница `vorota` с правилами на Java 25. У каждого правила есть
плохой образец, и каждый прогон проверяет, что правило на нём краснеет.

## Проверка, которой можно верить

Проверки, которые стоят между пул-реквестом и `main`, — и как узнать, что
зелёное у них настоящее.

| № | Статья | Текст | Код |
|---|---|---|---|
| 1 | [Сначала проверка, потом слияние: обязательная проверка на GitHub](https://hammerhall.io/ledger/assurance/1-check-before-merge) | [md](assurance/01-check-before-merge.md) | [пример](examples/assurance/01-check-before-merge) |
| 2 | [Проверка, которая никогда не краснеет: continue-on-error, tee и ещё три способа](https://hammerhall.io/ledger/assurance/2-check-that-never-fails) | [md](assurance/02-check-that-never-fails.md) | [пример](examples/assurance/02-check-that-never-fails) |
| 3 | [Проверка — тоже зависимость: общий workflow по SHA, а не по метке](https://hammerhall.io/ledger/assurance/3-gates-as-dependency) | [md](assurance/03-gates-as-dependency.md) | [пример](examples/assurance/03-gates-as-dependency) |
| 4 | [Сколько прав нужно проверке: `permissions`, `GITHUB_TOKEN` и ответ 403](https://hammerhall.io/ledger/assurance/4-token-rights) | [md](assurance/04-token-rights.md) | [пример](examples/assurance/04-token-rights) |
| 5 | [Действия GitHub Actions только по SHA — и lock-файл](https://hammerhall.io/ledger/assurance/5-pinned-actions) | [md](assurance/05-pinned-actions.md) | [пример](examples/assurance/05-pinned-actions) |
| 6 | [Секрет, который «удалили» следующим слоем: что остаётся в образе Docker](https://hammerhall.io/ledger/assurance/6-secret-in-a-layer) | [md](assurance/06-secret-in-a-layer.md) | [пример](examples/assurance/06-secret-in-a-layer) |
| 7 | [Откуда взялся Maven: `mvnw`, контрольная сумма и зеркало](https://hammerhall.io/ledger/assurance/7-build-wrapper) | [md](assurance/07-build-wrapper.md) | [пример](examples/assurance/07-build-wrapper) |
| 8 | [Скан смотрел на вчерашний образ: кеш Docker и старые пакеты](https://hammerhall.io/ledger/assurance/8-stale-layer) | [md](assurance/08-stale-layer.md) | [пример](examples/assurance/08-stale-layer) |

## Груз и ключи

Что приезжает в сборку вместе с твоим кодом и как не потерять ключи от складов.

| № | Статья | Текст | Код |
|---|---|---|---|
| 9 | [Лицензия, которую никто не читал: чужой код в сборке Maven](https://hammerhall.io/ledger/assurance/9-dependency-license) | [md](assurance/09-dependency-license.md) | [пример](examples/assurance/09-dependency-license) |
| 10 | [Свой формат ключа: приставка, контрольная сумма и правило для сканера секретов](https://hammerhall.io/ledger/assurance/10-key-format) | [md](assurance/10-key-format.md) | [пример](examples/assurance/10-key-format) |
| 11 | [Два сканера секретов: как сравнить их на своих образцах и не обмануть себя](https://hammerhall.io/ledger/assurance/11-two-scanners) | [md](assurance/11-two-scanners.md) | [пример](examples/assurance/11-two-scanners) |
| 12 | [Сканер не узнал библиотеку: имя внутри jar и координаты Maven](https://hammerhall.io/ledger/assurance/12-two-names) | [md](assurance/12-two-names.md) | [пример](examples/assurance/12-two-names) |

## Когда сборка врёт

Красное, в котором код не виноват, и зелёное, которому рано верить.

| № | Статья | Текст | Код |
|---|---|---|---|
| 13 | [База в тесте не поднялась за срок: виноват код или раннер](https://hammerhall.io/ledger/assurance/13-code-or-runner) | [md](assurance/13-code-or-runner.md) | [пример](examples/assurance/13-code-or-runner) |
| 14 | [Сборка зелёная, а тесты не шли: `skipTests`, порог и строка в `pom.xml`](https://hammerhall.io/ledger/assurance/14-softer-build) | [md](assurance/14-softer-build.md) | [пример](examples/assurance/14-softer-build) |
| 15 | [Миграцию поправили задним числом: Flyway, checksum mismatch и проверка до слияния](https://hammerhall.io/ledger/assurance/15-past-migrations) | [md](assurance/15-past-migrations.md) | [пример](examples/assurance/15-past-migrations) |

---

# Буткемп / Лаборатория

Как пишут код команды Hammerhall: буткемп работает в открытых
репозиториях, лаборатория — в закрытых. Серии «От … к …» — то, что
нужно новичку до первой задачи. Статьи идут по порядку, и пример у них
один, растущий от статьи к статье: проект-пример «Игровой день»,
со статьи 12 — CRM спортивного клуба. У серии о тестах свой
пример — «зачёт по сроку».

## От Java к Spring Boot

Что нужно знать до Spring, зачем он вообще нужен, как устроен
Spring Boot 4, как приложение хранит данные и отвечает по HTTP.

| № | Статья | Текст | Код |
|---|---|---|---|
| 0 | [Что нужно знать до Spring](https://hammerhall.io/ledger/articles/0-before-spring) | [md](articles/00-before-spring.md) | [пример](examples/articles/00-before-spring) |
| 1 | [Зачем Spring](https://hammerhall.io/ledger/articles/1-why-spring) | [md](articles/01-why-spring.md) | [пример](examples/articles/01-why-spring) |
| 2 | [Spring Boot 4 для самых маленьких](https://hammerhall.io/ledger/articles/2-spring-boot-4) | [md](articles/02-spring-boot-4.md) | [пример](examples/articles/02-spring-boot-4) |
| 3а | [Данные, часть 1: таблица и миграция](https://hammerhall.io/ledger/articles/3a-table-and-migration) | [md](articles/03a-table-and-migration.md) | [пример](examples/articles/03a-table-and-migration) |
| 3б | [Данные, часть 2: сущность, хранилище, транзакция](https://hammerhall.io/ledger/articles/3b-entity-and-transaction) | [md](articles/03b-entity-and-transaction.md) | [пример](examples/articles/03b-entity-and-transaction) |
| 4 | [Первая ручка: как приложение отвечает по HTTP](https://hammerhall.io/ledger/articles/4-web) | [md](articles/04-web.md) | [пример](examples/articles/04-web) |
| 4а | [Ручка, которая принимает: тело запроса, проверка, `201` и `409`](https://hammerhall.io/ledger/articles/4a-write-endpoint) | [md](articles/04a-write-endpoint.md) | [пример](examples/articles/04a-write-endpoint) |
| 5 | [Ручка целиком: слои, доступ, страницы, тесты всех слоёв](https://hammerhall.io/ledger/articles/5-full-endpoint) | [md](articles/05-full-endpoint.md) | [пример](examples/articles/05-full-endpoint) |

## От Spring к системе

Следующий шаг: как приложение живёт среди других программ — стенд,
события, метрики и тесты, которые сторожат правила проекта.

| № | Статья | Текст | Код |
|---|---|---|---|
| 6 | [Стенд своими руками: Docker, образ, compose, `.env`, скрипты bash](https://hammerhall.io/ledger/articles/6-stand) | [md](articles/06-stand.md) | [пример](examples/articles/06-stand) |
| 7 | [События: JSON всерьёз — Jackson 3, `sealed`, `switch` по образцу, эталоны](https://hammerhall.io/ledger/articles/7-events-json) | [md](articles/07-events-json.md) | [пример](examples/articles/07-events-json) |
| 8 | [Объекты-значения: приведение, проверки, маскировка](https://hammerhall.io/ledger/articles/8-value-objects) | [md](articles/08-value-objects.md) | [пример](examples/articles/08-value-objects) |
| 9 | [Данные дальше: конвертеры JPA, JSON в столбце, выборки по времени, индексы](https://hammerhall.io/ledger/articles/9-data-further) | [md](articles/09-data-further.md) | [пример](examples/articles/09-data-further) |
| 10 | [Метрики: счётчик, датчик, таймер, теги — и дежурство в игровой день](https://hammerhall.io/ledger/articles/10-metrics) | [md](articles/10-metrics.md) | [пример](examples/articles/10-metrics) |
| 11 | [Тесты-сторожа: тесты, которые проверяют правила проекта](https://hammerhall.io/ledger/articles/11-guard-tests) | [md](articles/11-guard-tests.md) | [пример](examples/articles/11-guard-tests) |

## От системы к делу

Как правила дела — сроки, деньги, обещания людям — живут в коде.

| № | Статья | Текст | Код |
|---|---|---|---|
| 12 | [Что делает CRM: следующий шаг с датой](https://hammerhall.io/ledger/articles/12-what-crm-does) | [md](articles/12-what-crm-does.md) | [пример](examples/articles/12-what-crm-does) |
| 13 | [Статусы лида: какие ставит человек, а какой — только система](https://hammerhall.io/ledger/articles/13-lead-statuses) | [md](articles/13-lead-statuses.md) | [пример](examples/articles/13-lead-statuses) |
| 14 | [Деньги в коде: копейки, скидки, округление](https://hammerhall.io/ledger/articles/14-money-in-code) | [md](articles/14-money-in-code.md) | [пример](examples/articles/14-money-in-code) |
| 15 | [Правила продаж — в настройках](https://hammerhall.io/ledger/articles/15-sales-rules-in-settings) | [md](articles/15-sales-rules-in-settings.md) | [пример](examples/articles/15-sales-rules-in-settings) |
| 16 | [Оплата, о которой никто не сообщил](https://hammerhall.io/ledger/articles/16-unreported-payment) | [md](articles/16-unreported-payment.md) | [пример](examples/articles/16-unreported-payment) |
| 16а | [Задание без человека: почему ночной опрос получил бы `401`](https://hammerhall.io/ledger/articles/16a-job-without-a-person) | [md](articles/16a-job-without-a-person.md) | [пример](examples/articles/16a-job-without-a-person) |
| 17 | [Lombok и MapStruct: код, который пишут за тебя](https://hammerhall.io/ledger/articles/17-lombok-and-mapstruct) | [md](articles/17-lombok-and-mapstruct.md) | [пример](examples/articles/17-lombok-and-mapstruct) |
| 18 | [Миграции помнят решения](https://hammerhall.io/ledger/articles/18-migrations-remember) | [md](articles/18-migrations-remember.md) | [пример](examples/articles/18-migrations-remember) |

## От красного к зелёному

Как работать с тестами на проекте: писать их, читать красную сборку
и верить зелёному тесту, только если видел его красным.

| № | Статья | Текст | Код |
|---|---|---|---|
| 1 | [Зачем тесты и чего от тебя ждут на проекте](https://hammerhall.io/ledger/testing/1-why-tests) | [md](testing/01-why-tests.md) | [пример](examples/testing/01-why-tests) |
| 2 | [Первый модульный тест: от пустого файла до зелёного отчёта](https://hammerhall.io/ledger/testing/2-first-test) | [md](testing/02-first-test.md) | [пример](examples/testing/02-first-test) |
| 3 | [Тест покраснел: что делать](https://hammerhall.io/ledger/testing/3-red-test) | [md](testing/03-red-test.md) | [пример](examples/testing/03-red-test) |
| 4 | [Какие случаи проверять](https://hammerhall.io/ledger/testing/4-which-cases) | [md](testing/04-which-cases.md) | [пример](examples/testing/04-which-cases) |
| 5 | [Тест, который ничего не проверяет](https://hammerhall.io/ledger/testing/5-test-that-checks-nothing) | [md](testing/05-test-that-checks-nothing.md) | [пример](examples/testing/05-test-that-checks-nothing) |
| 6 | [Когда вокруг твоего кода другой код](https://hammerhall.io/ledger/testing/6-stubs) | [md](testing/06-stubs.md) | [пример](examples/testing/06-stubs) |
| 7 | [Тест с настоящей базой](https://hammerhall.io/ledger/testing/7-real-database) | [md](testing/07-real-database.md) | [пример](examples/testing/07-real-database) |

---

## Прочитал — закрепи

К статьям о стримах и алгоритмах есть задачи в кузнице **Stream Forge**,
к «Spring шаг за шагом» — в кузницах **Spring Context Forge** и **Spring Web
Forge**. Ссылки на задачи — в конце статей.
→ **[Начать бесплатно на hammerhall.io](https://hammerhall.io/register)**

Хочешь учиться в команде, на настоящем проекте, —
→ **[буткемп Hammerhall](https://hammerhall.io/bootcamp)**

## Новые статьи

Тексты появляются здесь в день выхода на сайте. Чтобы не пропустить
новые, поставь ⭐ и нажми Watch.

## Лицензия

Тексты — [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.ru):
делись и переделывай с указанием автора, не для продажи, на тех же
условиях. Код из статей и примеров — [MIT](LICENSE-CODE). Подробно —
[LICENSE.md](LICENSE.md).
