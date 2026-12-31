# Миграцию поправили задним числом: Flyway, checksum mismatch и проверка до слияния

> «Когда сборка врёт» · статья 15 · читать минут 25
>
> **Для кого.** Тесты зелёные, а стенд не поднялся: `Migration checksum
> mismatch`. Чтобы повторить, нужны JDK 25, Maven и Docker, а для правила —
> песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
> Без Docker пропускай запуски `dve-istorii.sh`.
>
> **Что будет.** Одна папка миграций на двух базах: пустая её принимает,
> база с историей — нет. Правило, которое замечает такую правку ещё
> до слияния. И что делать, если она уже в `main`.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем помнить, что уже выполнено

В городской книге нашли опечатку и подправили старую запись. Новые списки
с книги верные. А у соседей лежат прежние, и при сверке страницы
не сошлись.

В коде такая книга — папка миграций. Столбец с ценой когда-то назвали
`prise` вместо `price`. Опечатку исправили там же, где сделали,
в `V1__menu.sql`. Тесты прошли, пул-реквест влили, а стенд после выкатки
не поднялся.

Повтори это у себя. Возьми из «Примера целиком» три файла:
`lavka-migracii.sh`, `dve-istorii.sh` и `flyway-pom.xml`. Положи их в папку
`vorota`, а если песочницы нет — в пустую. Первый скрипт создаёт лавку,
маленький git-репозиторий: в `main` три миграции, в ветке `work` —
исправленная опечатка. Второй выполняет миграции из `work` на двух базах.
В первый раз он скачает образ Postgres и плагин Flyway, дальше хватает
полуминуты:

```bash
bash lavka-migracii.sh
bash dve-istorii.sh main work
```

```
Готово: target/lavka, ветки main и work
── пустая база, миграции из work
Successfully applied 3 migrations to schema "public", now at version v2
столбцы menu: name, price
── база с историей, миграции из work
Migration checksum mismatch for migration version 1
-> Applied to database : -982236298
-> Resolved locally    : -1903144550
столбцы menu: name, prise
```

Файлы одни и те же, а ответы разные. Пустая база — это твои тесты: они
каждый раз создают её заново и выполняют все миграции подряд. Вторая
база — стенд. Там `V1` выполнили давно, вместе с опечаткой, и Flyway
запомнил её сумму. Что это за сумма и почему применённую миграцию
не правят, рассказано в статье
[«Данные, часть 1: таблица и миграция»](https://hammerhall.io/ledger/articles/3a-table-and-migration)
серии «От Java к Spring Boot». Здесь вопрос другой: почему правку никто
не заметил раньше стенда.

🔑 Тест начинает историю с начала, а стенд продолжает свою.

Если стенд уже лежит, вот короткий ответ. Верни файл буква в букву таким,
каким он был, а исправление напиши новой миграцией. Как это сделать —
в части 4.

Вывод в статье снят на Flyway 12.11.0 и PostgreSQL 16, который стоял прямо
на компьютере, без контейнера. Скрипт поднимает `postgres:17-alpine`.
На Windows команды запускай в Git Bash. Строк `import` в коротких примерах
нет, полные файлы — в конце.

---

## Часть 1. Чего не видит тест

### Чем отличаются две базы

Обе создаёт `dve-istorii.sh`, и разница между ними — две строки:

```bash
migrate stend "$STOIT" >/dev/null                               # на стенде уже стоит прошлая ветка…
baza -d stend -c "INSERT INTO orders (item) VALUES ('латте')"   # …и есть заказ
```

После этого обе получают один и тот же набор файлов. `migrate` зовёт
плагин Flyway для Maven и печатает из его лога только главное. Последней
идёт строка со столбцами `menu`, по ней видно, чем всё кончилось. В пустой
базе столбец уже `price`, а на стенде остался `prise`. Flyway сверяет
прошлое до того, как что-нибудь менять, поэтому упал, не тронув ничего.

### Пять правок и один ответ

Исправить опечатку — только один способ задеть прошлое. Вот что те же две
базы отвечают на разные правки папки:

| что сделали | пустая база | база с историей |
|---|---|---|
| дописали `V3` | приняла | приняла |
| поправили `R__sales.sql` | приняла | приняла и выполнила заново |
| поправили `V1`, хватит и комментария | приняла | `Migration checksum mismatch` |
| переименовали `V1__menu.sql` в `V1__prices.sql` | приняла | `Migration description mismatch` |
| удалили `V1` | приняла | `Detected applied migration not resolved locally` |

В среднем столбце пять раз одно и то же слово. Дописанное от переписанного
тест на пустой базе не отличает: для него всё написано только что.

`R__sales.sql` из второй строки — **повторяемая миграция**. Номера у неё
нет. По документации, Flyway выполняет её заново каждый раз, когда
поменялось содержимое, и всегда после миграций с номерами. Так держат то,
что проще создать целиком ещё раз, например представления и функции.
Править её на месте можно, для того она и придумана.

### Кто помнит прошлое

Тест при этом не сломан. Он проверяет, что с нуля получается верная база,
и новому стенду это нужно. О том, что миграция где-то уже выполнена, ему
просто не от кого узнать.

Зато есть у кого спросить тебе. Файл лежит в `main` — значит, его могли
выполнить: на стенде, на боевом, на ноутбуке коллеги. Где именно, git
не скажет, но хватит и того, что могли. Спроси, что ветка сделала
с файлами:

```bash
git -C target/lavka diff --name-status main...work
```

```
M	src/main/resources/db/migration/V1__menu.sql
```

Буква `M` значит, что файл изменили. У добавленного стоит `A`,
у удалённого — `D`. Чтобы увидеть правку старой миграции, не нужны ни база,
ни Docker. Осталось научить этому ворота.

---

## Часть 2. Правило `PastUntouched`

### Папку только дополняют

Правило читает те же буквы и делит файлы на привезённые и испорченные:

```java
List<String> diff = git(request, "diff", "--name-status", "--no-renames", "-z",
        request.base() + "..." + request.head(), "--", FOLDER);
for (int i = 0; i < diff.size(); i += 2) {                  // пары: буква и файл
    String file = diff.get(i + 1);
    switch (diff.get(i)) {
        case "A" -> added.add(file);
        case "D" -> found.add("пропала " + file);
        default -> {
            if (!file.startsWith("R__")) {                  // повторяемую правят на месте
                found.add("переписана " + file);
            }
        }
    }
}
```

* Три точки сравнивают ветку не с самой `main`, а с коммитом, от которого
  ветка отошла. Если сосед успел влить свою миграцию, в твоих правках её
  не будет.
* `-z` отдаёт имена без кавычек (статья 2). Метод `git` делит такой ответ
  на поля и оставляет от путей только имена файлов.
* В `default` попадает всё, что не добавили и не удалили. Обычно
  это `M`.

Почему не взять готовый `request.changedFiles()`? Удалённых файлов в его
списке нет: в статье 1 их отсеяли нарочно, чтобы пул-реквест мог выбросить
`.env`. Здесь удаление — как раз одна из бед.

### Переименование git угадывает

Записи «файл переименовали» в истории git нет. `git diff` видит, что один
файл исчез, а другой появился, и сравнивает их. Если совпало больше
половины, он пишет одну строку:

```
R100	V1__menu.sql	V1__prices.sql
```

Папки здесь убраны, а число после `R` — сходство. Переименуй файл
и перепиши его посильнее, и вместо этой строки придут две, `D` и `A`.
То же самое выйдет, если на компьютере стоит настройка
`diff.renames=false`. Один и тот же пул-реквест у тебя и на раннере дал бы
разные буквы.

`--no-renames` выключает догадки. Переименование всегда выглядит так:
один файл пропал, другой появился. Правилу этого достаточно, ведь
пропавшая миграция — уже красное.

### Образцы

| что привезли | ответ |
|---|---|
| новую миграцию, до слияния поправили её вторым коммитом | зелёное |
| правку повторяемой `R__` | зелёное |
| новую миграцию, а в `main` тем временем влили чужую | зелёное |
| правку старой | красное |
| удаление старой | красное |
| старую под новым именем | красное |
| новую с занятым номером | красное |
| новую, чей номер успел занять сосед | красное |
| ветку, а `main` не скачали | не проверено |

Первая строка бережёт от ложной тревоги. Пока своя миграция не влита,
править её можно хоть десять раз: в `main` её ещё не было, и для git она
просто новая. О занятых номерах — в части 3.

### Спросить ворота

Теперь нужна песочница. Возьми остальные файлы из «Примера целиком», собери
ворота и спроси их о ветке, из-за которой упал стенд. Если начинал в пустой
папке, перенеси в песочницу свои три файла и создай лавку ещё раз.

```bash
mvn verify
export PR_TITLE="Столбец с ценой" PR_DESCRIPTION="В имени была опечатка"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
зелёное · без файла .env — просмотрено файлов: 1
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
красное · прошлое на месте — переписана V1__menu.sql
Итог: красное
```

База для этого не понадобилась. Теперь исправь ту же опечатку новой
миграцией, в ветке от `main`, и спроси ворота и обе базы:

```bash
cd target/lavka
M=src/main/resources/db/migration
git switch -q -c pravka main
echo 'ALTER TABLE menu RENAME COLUMN prise TO price;' >$M/V3__price.sql
git add . && git commit -q -m "Столбец с ценой — price"
cd ../..
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main pravka
bash dve-istorii.sh main pravka
```

```
…
зелёное · прошлое на месте — новых миграций: 1, всего: 4
Итог: зелёное
── пустая база, миграции из pravka
Successfully applied 4 migrations to schema "public", now at version v3
столбцы menu: name, price
── база с историей, миграции из pravka
Successfully applied 1 migration to schema "public", now at version v3
столбцы menu: name, price
```

Смотри на столбцы: теперь они совпали. Пустая база прошла весь путь,
с опечаткой и исправлением, а стенд — только последний шаг.

На GitHub для нового правила менять нечего. `check.yml` из статьи 1 уже
спрашивает ворота на каждом пул-реквесте и скачивает всю историю. Без
`fetch-depth: 0` git не нашёл бы `main`, и правило ответило бы
«не проверено».

⚠️ Правило видит только то, что меняет сам пул-реквест. Если прошлое
переписали раньше, оно промолчит. Поэтому, прежде чем ставить его
в живой проект, найди коммиты, где старые файлы правили, удаляли
или переименовывали. В лавке такой один, в ветке `work`:

```bash
git -C target/lavka log --oneline --diff-filter=MDR work -- src/main/resources/db/migration
```

```
… Опечатка в столбце с ценой
```

В своём проекте вместо `work` спроси о `main`. Коммиты с одними `R__`
пропускай.

---

## Часть 3. У новой миграции тоже есть прошлое

### В таблице уже лежат строки

Лавка завела стаканы разного размера, и заказу нужен новый столбец. Ветка
опять начинается от `main`, исправление цены туда ещё не влили:

```bash
cd target/lavka
M=src/main/resources/db/migration
git switch -q -c stakan main
echo 'ALTER TABLE orders ADD COLUMN cup TEXT NOT NULL;' >$M/V3__cup.sql
git add . && git commit -q -m "Размер стакана"
cd ../..
bash dve-istorii.sh main stakan
```

```
── пустая база, миграции из stakan
Successfully applied 4 migrations to schema "public", now at version v3
столбцы menu: name, prise
── база с историей, миграции из stakan
Message    : ERROR: column "cup" of relation "orders" contains null values
столбцы menu: name, prise
```

Старых файлов никто не трогал, а стенд снова не поднялся. В пустой базе
заказов нет, и требовать размер не у кого. На стенде лежит один латте,
и размера у него нет. Что делает `NOT NULL` с таблицей, где есть данные,
разобрано в статье
[«Данные дальше»](https://hammerhall.io/ledger/articles/9-data-further)
серии «От Spring к системе». Здесь хватит умолчания для старых строк:

```bash
cd target/lavka
echo "ALTER TABLE orders ADD COLUMN cup TEXT NOT NULL DEFAULT 'M';" >$M/V3__cup.sql
git commit -q -a --amend --no-edit
cd ../..
bash dve-istorii.sh main stakan
```

Теперь обе базы дошли до `v3`.

⚠️ Правило такой ошибки не увидит. Оно смотрит на имена файлов, а SQL
внутри не читает. Новую миграцию прогони сам на базе, где уже что-то
лежит.

### Один номер на двоих

Ветки `pravka` и `stakan` отошли от одного места, и обе взяли следующий
свободный номер, третий. Влей первую и спроси ворота о второй:

```bash
git -C target/lavka switch -q main
git -C target/lavka merge -q pravka
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main stakan
```

```
…
зелёное · прошлое на месте — новых миграций: 1, всего: 4
Итог: зелёное
```

В самой ветке `V3` одна, о соседней она не знает. Но на GitHub ворота
смотрят не ветку, а **пробное слияние** (статья 1): что получится, если
влить её прямо сейчас. Сделай такое же:

```bash
git -C target/lavka switch -q -c proba main
git -C target/lavka merge -q -m "Проба" stakan
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main proba
```

```
…
красное · прошлое на месте — номер занят: V3__cup.sql, V3__price.sql
Итог: красное
```

Git соединил ветки молча: имена у файлов разные, спорить не о чем. А Flyway
на двух `V3` останавливается, даже если база пустая. Так что тут покраснели
бы и тесты, но правило сразу называет оба файла:

```java
for (String file : added) {
    List<String> same = all.stream().filter(other -> sameNumber(file, other)).toList();
    if (same.size() > 1) {                                  // один — это он сам
        found.add("номер занят: " + String.join(", ", same));
    }
}
```

`added` — то, что привезли, а `all` — вся папка после слияния. Чинит это
тот, кто вливает вторым. Он переименовывает свой файл в `V4__cup.sql`: пока
миграция не влита, она только его.

⚠️ Пробное слияние помнит `main` такой, какой она была в минуту прогона.
Сосед влил свою `V3` через час после твоего зелёного — зелёное об этом
не узнает. Для такого случая есть галочка «Require branches to be up
to date before merging» (статья 1).

### Ноль вместо единицы

Зелёное не зря говорит, сколько миграций увидело. Назови файл
`V3_price.sql`, с одним подчёркиванием, и Flyway его не выполнит, причём
молча. Правило ответит «новых миграций: 0».

Красным такой файл оно не считает: в этой папке бывают и другие файлы без
номера. Например, `afterMigrate.sql` Flyway выполняет, когда миграции
закончились. Платишь вниманием: привёз миграцию, а в отчёте ноль — ищи
ошибку в имени.

А если ноль и новых, и всего, правило смотрит не в ту папку. Оно знает одну,
`src/main/resources/db/migration`, как у Flyway по умолчанию. Миграции лежат
в другом месте — поменяй `FOLDER`.

---

## Часть 4. Ошибка уже в `main`

### Стенд лежит

Скрипт показал не всё, что сказал Flyway. Дальше в его сообщении идёт
совет:

```
Either revert the changes to the migration, or run repair to update the schema history.
```

Выбирай первое, верни файл. Команда `repair` перепишет сумму в истории,
а таблицу не тронет. Стенд поднимется, но столбец в нём так и останется
`prise`.

Прежний файл лежит в истории git:

```bash
# фрагмент: вместо <коммит> — последний коммит до правки, его покажет git log
git restore --source <коммит> -- src/main/resources/db/migration/V1__menu.sql
```

Исправление поедет следом новой миграцией, как `V3__price.sql` в части 2.

⚠️ Возврат — тоже правка старого файла, и правило на нём покраснеет.
Поэтому порядок такой: сначала верни файл, потом ставь правило.

Есть и обратная сторона. Базы, которые создали между правкой и возвратом,
помнят уже исправленный файл, и теперь не поднимутся они. Чаще всего это
базы на ноутбуках, их проще создать заново.

### Миграцию откатили через `git revert`

Другой случай: `V3__price.sql` влили, стенд её выполнил, а потом правку
решили отменить. `git revert` удалит файл вместе с остальным:

```bash
git -C target/lavka switch -q -c otkat main
git -C target/lavka revert --no-edit HEAD
bash dve-istorii.sh main otkat
```

```
…
── пустая база, миграции из otkat
Successfully applied 3 migrations to schema "public", now at version v2
столбцы menu: name, prise
── база с историей, миграции из otkat
Schema "public" has a version (3) that is newer than the latest available migration (2) !
Schema "public" is up to date. No migration necessary.
столбцы menu: name, price
```

Стенд поднялся, и это хуже, чем если бы он упал. Код после отката снова
спрашивает `prise`. В тестах такой столбец есть, а на стенде уже нет.
Flyway заметил, что база ушла вперёд, но написал об этом в лог одно
предупреждение. Ошибкой он по умолчанию считает другое: когда пропала
миграция не последняя, как в таблице части 1.

Ворота строже, для них пропажа есть пропажа:

```bash
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main otkat
```

```
…
красное · прошлое на месте — пропала V3__price.sql
Итог: красное
```

Откат миграции — это ещё одна миграция. `V3__price.sql` остаётся на месте,
а `V4` называет столбец по-старому. Код возвращай как обычно, в том же
пул-реквесте.

### Чем платим

* **Папка хранит и ошибку, и её исправление.** `prise` останется в `V1`
  навсегда. Кто читает миграции подряд, сначала прочтёт опечатку, а через
  два файла узнает, что её больше нет.
* **Иногда новый файл лишний.** Миграцию влили час назад, и ни одна база
  её ещё не видела. Правило всё равно покраснеет, ведь знает оно одно:
  файл в `main`. Написать ещё одну миграцию дешевле, чем обойти
  все базы и убедиться.
* **Новая миграция тоже может остановить работу.** По документации
  PostgreSQL, `ALTER TABLE`, если не сказано другое, запирает таблицу
  самой строгой блокировкой, и ждут даже запросы на чтение.

И помни, о чём говорит зелёное. Прошлое не переписали — это да. Поднимется
ли стенд, знает только его база.

---

## Сломай сам

Начни с готовой песочницы: `mvn verify` зелёный.

**1. Не смотри на удалённые.** В `PastUntouched` допиши после
`"--no-renames"` ещё один флаг, `"--diff-filter=d"`, и запусти
`mvn verify`. С этим флагом спрашивает git и метод `changedFiles`.
Замолчат два плохих образца, удаление и переименование:

```
expected: Verdict[color=RED, reason=пропала V2__orders.sql]
 but was: Verdict[color=GREEN, reason=новых миграций: 0, всего: 2]
…
expected: Verdict[color=RED, reason=пропала V1__menu.sql]
 but was: Verdict[color=GREEN, reason=новых миграций: 1, всего: 3]
```

Правку на месте такое правило ещё ловит, поэтому выглядит исправным.
О переименовании оно и вовсе отчиталось как о новой миграции.

**2. Поставь две точки.** Замени `"..."` на `".."`. Покраснеет хороший
образец, тот, где в `main` влили чужую миграцию:

```
expected: Verdict[color=GREEN, reason=новых миграций: 1, всего: 4]
 but was: Verdict[color=RED, reason=пропала V3__price.sql]
```

С двумя точками `git diff` сравнивает концы веток. Всё, чего нет в твоей,
выглядит удалённым, и за чужую миграцию пришлось бы отвечать тебе.

**3. Забудь про `R__`.** Замени весь `default` одной строкой:
`default -> found.add("переписана " + file);`. Покраснеет правка
повторяемой:

```
expected: Verdict[color=GREEN, reason=новых миграций: 0, всего: 3]
 but was: Verdict[color=RED, reason=переписана R__sales.sql]
```

Это ложная тревога на честной работе. Отчёт правят часто, и после третьего
такого красного правило попросят выключить.

После каждой поломки верни всё как было.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему пустая база приняла исправленную `V1`, а база с историей — нет?
2. Какие правки папки с миграциями тест на пустой базе не отличит
   от честной новой миграции?
3. Правило не знает, выполнена ли миграция. На что оно опирается вместо
   этого и чем за это платят?
4. Почему `--no-renames` надёжнее, чем читать букву `R`?
5. Своя миграция ещё в ветке, и ты поправил её вторым коммитом. Почему
   правило молчит?
6. Две ветки взяли `V3`. Почему ворота на самой ветке зелёные и когда
   покраснеют?
7. Чем плох `repair`, если стенд после него поднимается?
8. Последнюю миграцию удалили через `git revert`, и стенд запустился.
   Что в нём не так?

---

## Что дальше

Здесь правило красное с первого дня. А бывает, что старых находок сотни,
и включить проверку сегодня нельзя. Как назначить предупреждению день,
с которого оно станет ошибкой, серия ещё расскажет.

## Первоисточники

* [Flyway: Versioned migrations](https://documentation.red-gate.com/fd/versioned-migrations-273973333.html) —
  зачем нужна сумма и почему у номера один хозяин;
* [Flyway: Repeatable migrations](https://documentation.red-gate.com/fd/repeatable-migrations-273973335.html) —
  когда выполняются `R__` и что в них кладут;
* [Flyway: Validate](https://documentation.red-gate.com/fd/validate-277578898.html) —
  на чём сверка падает;
* [git diff](https://git-scm.com/docs/git-diff) —
  три точки, буквы статуса и поиск переименований;
* [PostgreSQL 17: ALTER TABLE](https://www.postgresql.org/docs/17/sql-altertable.html) —
  какая блокировка нужна каждой форме команды.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

Новые файлы — `PastUntouched`, два скрипта и `flyway-pom.xml`. Остальное,
кроме `Gate` и `ControlTest`, — как после статьи 2.

```java
// src/main/java/example/vorota/PastUntouched.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Миграции из main где-то уже выполнены, поэтому папку только дополняют. Повторяемые R__ править можно. */
public class PastUntouched implements Rule {

    private static final String FOLDER = "src/main/resources/db/migration";
    private static final Pattern NUMBERED = Pattern.compile("V0*(\\d+)__.+\\.sql");

    @Override
    public String name() {
        return "прошлое на месте";
    }

    @Override
    public Verdict check(Request request) {
        Set<String> found = new LinkedHashSet<>();
        List<String> added = new ArrayList<>();
        List<String> diff = git(request, "diff", "--name-status", "--no-renames", "-z",
                request.base() + "..." + request.head(), "--", FOLDER);
        for (int i = 0; i < diff.size(); i += 2) {                  // пары: буква и файл
            String file = diff.get(i + 1);
            switch (diff.get(i)) {
                case "A" -> added.add(file);
                case "D" -> found.add("пропала " + file);
                default -> {
                    if (!file.startsWith("R__")) {                  // повторяемую правят на месте
                        found.add("переписана " + file);
                    }
                }
            }
        }
        List<String> all = git(request, "ls-tree", "-r", "--name-only", "-z", request.head(), FOLDER);
        for (String file : added) {
            List<String> same = all.stream().filter(other -> sameNumber(file, other)).toList();
            if (same.size() > 1) {                                  // один — это он сам
                found.add("номер занят: " + String.join(", ", same));
            }
        }
        if (!found.isEmpty()) {
            return Verdict.red(String.join("; ", found));
        }
        return Verdict.green("новых миграций: " + count(added) + ", всего: " + count(all));
    }

    /** Ответ git по папке миграций; от путей оставляем имена файлов, буквы статуса проходят как есть. */
    private static List<String> git(Request request, String... args) {
        return Arrays.stream(Git.run(request.repo(), args).split("\0"))
                .filter(field -> !field.isEmpty())
                .map(field -> field.substring(field.lastIndexOf('/') + 1))
                .toList();
    }

    /** Номер из имени V3__price.sql; у R__ и у посторонних файлов его нет. */
    private static String number(String file) {
        Matcher name = NUMBERED.matcher(file);
        return name.matches() ? name.group(1) : "";
    }

    private static boolean sameNumber(String file, String other) {
        return !number(file).isEmpty() && number(file).equals(number(other));
    }

    private static long count(List<String> files) {
        return files.stream().filter(file -> file.startsWith("R__") || !number(file).isEmpty()).count();
    }
}
```

В `Gate` поменялась одна строка, список правил:

```java
// src/main/java/example/vorota/Gate.java
package example.vorota;

import java.io.PrintStream;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import example.vorota.Verdict.Color;

/** Ворота: спрашивают все правила, печатают все ответы и отвечают одним кодом выхода. */
public class Gate {

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers(),
            new PastUntouched());

    static Color run(List<Rule> rules, Request request, PrintStream out) {
        List<Color> answers = new ArrayList<>();
        for (Rule rule : rules) {
            Verdict verdict = ask(rule, request);
            out.println(verdict.color().word + " · " + rule.name() + verdict.tail());
            answers.add(verdict.color());
        }
        Color total = Color.GREEN;
        if (answers.contains(Color.NOT_CHECKED)) {
            total = Color.NOT_CHECKED;
        }
        if (answers.contains(Color.RED)) {
            total = Color.RED;
        }
        out.println("Итог: " + total.word);
        return total;
    }

    /** Правило упало — значит, ничего не проверило. */
    static Verdict ask(Rule rule, Request request) {
        try {
            return rule.check(request);
        } catch (RuntimeException e) {
            return Verdict.notChecked(e.getMessage());
        }
    }

    public static void main(String[] args) {
        Request request = new Request(Path.of(args[0]), args[1], args[2],
                System.getenv("PR_TITLE"), System.getenv("PR_DESCRIPTION"));
        System.exit(run(RULES, request, System.out).code);
    }
}
```

Лавка с тремя миграциями и правкой задним числом:

```bash
#!/usr/bin/env bash
# lavka-migracii.sh — собирает target/lavka: в main три миграции, в ветке work в первой исправили опечатку
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka/src/main/resources/db/migration
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

cd src/main/resources/db/migration
cat >V1__menu.sql <<'SQL'
CREATE TABLE menu (
    name  TEXT    PRIMARY KEY,
    prise INTEGER NOT NULL
);
SQL
cat >V2__orders.sql <<'SQL'
CREATE TABLE orders (
    id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    item TEXT    NOT NULL
);
SQL
cat >R__sales.sql <<'SQL'
CREATE OR REPLACE VIEW sales AS
SELECT item, count(*) AS sold FROM orders GROUP BY item;
SQL
git add .
git commit -q -m "Меню и заказы"

git switch -q -c work
sed -i.bak "s/prise/price/" V1__menu.sql && rm V1__menu.sql.bak
git commit -q -a -m "Опечатка в столбце с ценой"

echo "Готово: target/lavka, ветки main и work"
```

Две базы, одна пустая и одна с историей:

```bash
#!/usr/bin/env bash
# dve-istorii.sh — <что стоит> <что везут>: миграции ветки на двух базах, пустой и с историей
set -euo pipefail

STOIT=$1
VEZUT=$2
MIGRACII=src/main/resources/db/migration

baza() { docker exec dve-istorii psql -q -At -U postgres "$@"; }

# migrate <база> <ветка> — выполнить миграции ветки; из лога Maven показать только слова Flyway
migrate() {
    local code=0 log=target/istorii/maven.log
    local slova='applied [0-9]|newer than|up to date|mismatch|\] -> [AR]|Detected|more than one|Message '
    mvn -B -ntp -f flyway-pom.xml flyway:migrate -Dbaza="$1" -Dvetka="$2" >"$log" 2>&1 || code=$?
    grep -E "$slova" "$log" | sed -E 's/^\[[A-Z]+\] //; s/ \(execution time.*//; s/.*FlywayException: //' ||
        { cat "$log"; return 99; }                              # Flyway не сказал ничего — показать весь лог
    echo "столбцы menu: $(baza -d "$1" -c "SELECT string_agg(column_name, ', ' ORDER BY ordinal_position)
        FROM information_schema.columns WHERE table_name = 'menu'")"
    return "$code"
}

rm -rf target/istorii
for vetka in "$STOIT" "$VEZUT"; do
    mkdir -p "target/istorii/$vetka"
    git -C target/lavka archive "$vetka" "$MIGRACII" | tar -x -C "target/istorii/$vetka"
done

trap 'docker rm -fv dve-istorii >/dev/null 2>&1 || true' EXIT   # контейнер живёт, пока идёт скрипт
docker run -d --name dve-istorii -e POSTGRES_PASSWORD=vorota-local -p 127.0.0.1:5433:5432 \
    postgres:17-alpine >/dev/null
until docker exec dve-istorii pg_isready -q -h 127.0.0.1; do sleep 0.5; done

baza -c "CREATE DATABASE pustaya"
baza -c "CREATE DATABASE stend"
migrate stend "$STOIT" >/dev/null                               # на стенде уже стоит прошлая ветка…
baza -d stend -c "INSERT INTO orders (item) VALUES ('латте')"   # …и есть заказ

echo "── пустая база, миграции из $VEZUT"
migrate pustaya "$VEZUT" || true
echo "── база с историей, миграции из $VEZUT"
migrate stend "$VEZUT"
```

Отдельный `pom.xml` только для плагина Flyway: воротам база не нужна.

```xml
<!-- flyway-pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- только ради версий Flyway и драйвера -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>istorii</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <packaging>pom</packaging>
    <build>
        <plugins>
            <plugin>
                <groupId>org.flywaydb</groupId>
                <artifactId>flyway-maven-plugin</artifactId>
                <configuration>                   <!-- какая база и чьи миграции — от dve-istorii.sh -->
                    <url>jdbc:postgresql://127.0.0.1:5433/${baza}</url>
                    <user>postgres</user>
                    <password>vorota-local</password>
                    <locations>
                        <location>filesystem:target/istorii/${vetka}</location>
                    </locations>
                </configuration>
                <dependencies>
                    <dependency>
                        <groupId>org.flywaydb</groupId>
                        <artifactId>flyway-database-postgresql</artifactId>
                        <version>${flyway.version}</version>
                    </dependency>
                    <dependency>
                        <groupId>org.postgresql</groupId>
                        <artifactId>postgresql</artifactId>
                        <version>${postgresql.version}</version>
                    </dependency>
                </dependencies>
            </plugin>
        </plugins>
    </build>
</project>
```

В `ControlTest` — девять новых образцов и то, из чего они собраны:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.nio.file.Path;
import java.util.List;
import java.util.function.Function;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** Контроль ворот: у каждого правила есть образцы, и на каждый оно отвечает ровно то, что обещало. */
class ControlTest {

    /** Образец: какое правило спрашиваем, что везут, какой ответ обязаны получить. */
    record Sample(String rule, String cargo, Function<TestRepo, Request> request, Verdict expected) {

        @Override
        public String toString() {
            return rule + ": " + cargo;
        }
    }

    private static final String MIGRATIONS = "src/main/resources/db/migration/";

    static final List<Sample> SAMPLES = List.of(
            new Sample("без файла .env", "новая цена и .env.example",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").commit(".env.example", "DB_PASSWORD=\n")
                            .request("Латте 270", ""),
                    Verdict.green("просмотрено файлов: 2")),
            new Sample("без файла .env", "файл .env",
                    lavka -> lavka.commit(".env", "DB_PASSWORD=primer\n").request("Настройки", ""),
                    Verdict.red("файл с паролями: .env")),
            new Sample("без файла .env", ".env в папке с русским именем",
                    lavka -> lavka.commit("настройки/.env", "DB_PASSWORD=primer\n").request("Настройки", ""),
                    Verdict.red("файл с паролями: настройки/.env")),
            new Sample("без файла .env", "только удаление",
                    lavka -> lavka.delete("menu.txt").request("Меню больше нет", ""),
                    Verdict.green("просмотрено файлов: 0")),
            new Sample("без файла .env", "ничего не привезли",
                    lavka -> lavka.request("Пусто", ""),
                    Verdict.notChecked("в пул-реквесте не нашлось ни одного файла")),

            new Sample("без пометки WIP", "готовая правка",
                    lavka -> lavka.request("Латте 270", "Подорожало зерно"),
                    Verdict.green()),
            new Sample("без пометки WIP", "WIP в заголовке",
                    lavka -> lavka.request("WIP: латте 270", ""),
                    Verdict.red("WIP в заголовке: WIP: латте 270")),
            new Sample("без пометки WIP", "WIP в описании",
                    lavka -> lavka.request("Латте 270", "WIP, цена ещё не решена"),
                    Verdict.red("WIP в описании")),
            new Sample("без пометки WIP", "заголовок не передали",
                    lavka -> lavka.request(null, null),
                    Verdict.notChecked("не передали заголовок или описание")),

            new Sample("без маркеров конфликта", "обычные настройки",
                    lavka -> lavka.commit("config/kassa.yml", "nds: 20\n").request("Касса", ""),
                    Verdict.green("просмотрено файлов настроек: 1")),
            new Sample("без маркеров конфликта", "маркер в настройках кассы",
                    lavka -> lavka.commit("config/kassa.yml", "<<<<<<< HEAD\nnds: 20\n").request("Касса", ""),
                    Verdict.red("остался маркер конфликта: config/kassa.yml")),

            new Sample("прошлое на месте", "новая миграция, поправленная до слияния",
                    lavka -> havingPast(lavka)
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cap TEXT;\n")
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Стаканы", ""),
                    Verdict.green("новых миграций: 1, всего: 4")),
            new Sample("прошлое на месте", "правка повторяемой",
                    lavka -> havingPast(lavka).commit(MIGRATIONS + "R__sales.sql", "-- другой отчёт\n")
                            .request("Отчёт", ""),
                    Verdict.green("новых миграций: 0, всего: 3")),
            new Sample("прошлое на месте", "пока писали, в main влили чужую миграцию",
                    lavka -> neighbourBrings(havingPast(lavka), "V3__price.sql")
                            .commit(MIGRATIONS + "V4__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Стаканы", ""),
                    Verdict.green("новых миграций: 1, всего: 4")),
            new Sample("прошлое на месте", "старую поправили",
                    lavka -> havingPast(lavka).commit(MIGRATIONS + "V1__menu.sql", "-- без опечатки\n")
                            .request("Опечатка", ""),
                    Verdict.red("переписана V1__menu.sql")),
            new Sample("прошлое на месте", "старую удалили",
                    lavka -> havingPast(lavka).delete(MIGRATIONS + "V2__orders.sql")
                            .request("Заказов нет", ""),
                    Verdict.red("пропала V2__orders.sql")),
            new Sample("прошлое на месте", "старую переименовали",
                    lavka -> havingPast(lavka).delete(MIGRATIONS + "V1__menu.sql")
                            .commit(MIGRATIONS + "V1__prices.sql", "-- меню\n").request("Имя получше", ""),
                    Verdict.red("пропала V1__menu.sql")),
            new Sample("прошлое на месте", "номер занят",
                    lavka -> havingPast(lavka)
                            .commit(MIGRATIONS + "V2__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Стаканы", ""),
                    Verdict.red("номер занят: V2__cup.sql, V2__orders.sql")),
            new Sample("прошлое на месте", "номер занял сосед, пробное слияние",
                    lavka -> trialMerge(neighbourBrings(havingPast(lavka), "V3__price.sql")
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Стаканы", "")),
                    Verdict.red("номер занят: V3__cup.sql, V3__price.sql")),
            new Sample("прошлое на месте", "main не скачали",
                    lavka -> new Request(lavka.request("", "").repo(), "origin/main", "work", "", ""),
                    Verdict.notChecked("git diff не справился, код 128")));

    /** В main уже есть миграции, и ветка work начинается после них. */
    private static TestRepo havingPast(TestRepo lavka) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(MIGRATIONS + "V1__menu.sql", "-- меню\n")
                .commit(MIGRATIONS + "V2__orders.sql", "-- заказы\n")
                .commit(MIGRATIONS + "R__sales.sql", "-- отчёт\n");
        Git.run(repo, "switch", "-q", "-C", "work");
        return lavka;
    }

    /** Чужая миграция ложится сразу в main, а ветка work о ней не знает. */
    private static TestRepo neighbourBrings(TestRepo lavka, String file) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(MIGRATIONS + file, "-- чужая\n");
        Git.run(repo, "switch", "-q", "work");
        return lavka;
    }

    /** Пробное слияние, как на GitHub: ветка proba — свежая main, в которую влили work. */
    private static Request trialMerge(Request request) {
        Git.run(request.repo(), "switch", "-q", "-c", "proba", "main");
        Git.run(request.repo(), "merge", "-q", "--no-ff", "-m", "Проба", "work");
        return new Request(request.repo(), "main", "proba", request.title(), request.description());
    }

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample, @TempDir Path dir) {
        assertThat(Gate.RULES).as("правила ворот").extracting(Rule::name).contains(sample.rule());
        Rule rule = Gate.RULES.stream().filter(r -> r.name().equals(sample.rule())).findFirst().orElseThrow();

        Verdict verdict = Gate.ask(rule, sample.request().apply(new TestRepo(dir)));

        assertThat(verdict).isEqualTo(sample.expected());
    }

    @Test
    void everyRuleHasGoodAndBadSample() {
        for (Rule rule : Gate.RULES) {
            List<Color> colors = SAMPLES.stream()
                    .filter(sample -> sample.rule().equals(rule.name()))
                    .map(sample -> sample.expected().color())
                    .toList();
            assertThat(colors).as("образцы правила «%s»", rule.name()).contains(Color.GREEN, Color.RED);
        }
    }
}
```
