# Секрет, который «удалили» следующим слоем: что остаётся в образе Docker

> «Проверка, которой можно верить» · статья 6 · читать минут 25
>
> **Для кого.** Ты собираешь образы Docker, и секрет однажды попал
> в сборку. Для опытов с образом хватит Docker. Для правила в части 4
> нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
> Что такое образ, рассказано в статье
> [«Стенд своими руками»](https://hammerhall.io/ledger/articles/6-stand).
>
> **Что будет.** Как достать из образа файл, который удалили при сборке;
> как дать сборке ключ и не оставить его в образе; правило для Dockerfile
> и поиск секрета в готовом образе.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем смотреть внутрь образа

Мастерская отправляла в соседний город ящик посуды. Перед самой отправкой
упаковщик заметил, что среди чашек лежит ключ от склада. Перебирать посуду
было некогда, поэтому он положил сверху лист «ключа здесь нет» и забил
крышку. Ящик уехал вместе с ключом.

В коде лавки то же самое уместилось в две строки. Программа, которая
печатает меню, поедет к покупателям образом, и в ветке `work` появился
Dockerfile:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY . .
RUN rm .env
CMD ["cat", "menu.txt"]
```

`busybox` — крошечная база: оболочка и набор простых команд, для опыта
больше не нужно. Длинная строка после `@` — digest, сумма от содержимого
образа: по ней база у каждой сборки одна и та же. `COPY . .` берёт папку
целиком, а в папке лежит `.env`, файл с паролем от базы. Автор о нём
помнит и следующей строкой его удаляет.

Возьми из «Примера целиком» `lavka-obraz.sh`, `sloi.sh`, `poisk.sh`
и папку `obraz`, а остальное пока оставь от статьи 2. Создай лавку
и спроси ворота. Если песочницы нет, пропусти `java`: для опытов с образом
хватит этих файлов и Docker.

```bash
bash lavka-obraz.sh
export PR_TITLE="Меню в образе" PR_DESCRIPTION="Лавка печатает меню"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
Готово: target/lavka, ветки main и work
зелёное · без файла .env — просмотрено файлов: 1
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
Итог: зелёное
```

Правила ответили верно. Они смотрят на то, что привезли в git, а `.env`
записан в `.gitignore` и в пул-реквест не попал. Собери образ и загляни
в контейнер:

```bash
docker build -q -t lavka:1 target/lavka
docker run --rm lavka:1 ls -A
```

```
…
.git
.gitignore
Dockerfile
menu.txt
```

Вместо `…` будет номер образа: с флагом `-q` сборка печатает только его.
Файла `.env` в контейнере нет. Ворота зелёные, `ls` чистый, а пароль
от базы всё равно лежит в образе. Достанет его любой, кто этот образ
скачал. Через минуту ты сделаешь это сам.

Образ с секретом уже в реестре? Начни с раздела «Образ уже уехал».

Весь вывод в статье снят на Docker 29.9.3, на процессоре x86_64. Правила
и скрипты — в «Примере целиком», там же строки `import`: в коротких
кусках их нет.

---

## Часть 1. Что лежит в слое

### Образ — это архив

Образ — это стопка **слоёв**: каждая инструкция, которая меняет файлы,
кладёт сверху свой. В контейнере слоёв не видно, Docker показывает их
сложенными, как одну обычную папку.

Разобрать стопку помогает **`docker save`** — команда, которая записывает
образ в архив tar. Обычно ею переносят образ на машину, до которой
не дотянуться через **реестр**, общий склад образов. Здесь она покажет,
что внутри: описание образа и по отдельному архиву на каждый слой.

Скрипт `sloi.sh` раскладывает их по папкам. Главное в нём — вот это:

```bash
docker save "$1" | tar -xf - -C target/arhiv                # образ — архив
…
for layer in $layers; do
    number=$((number + 1))
    mkdir "target/sloi/$number"
    tar -xf "target/arhiv/$layer" -C "target/sloi/$number"  # и каждый слой — архив
done
```

Порядок слоёв записан в том же архиве, в файле `manifest.json`. Оттуда
скрипт и берёт `$layers`. Разложи образ и открой два последних слоя:

```bash
bash sloi.sh lavka:1
ls -A target/sloi/3/app target/sloi/4/app
cat target/sloi/3/app/.env
```

```
слоёв: 4
target/sloi/3/app:
.env
.git
.gitignore
Dockerfile
menu.txt

target/sloi/4/app:
.wh..env
DB_PASSWORD=primer
```

Первый слой — сам `busybox`, второй — `WORKDIR`. Третий положила строка
`COPY . .`, четвёртый — `RUN rm .env`. Пароль лежит в третьем, целый.

### Записка «этого файла нет»

Файл `.wh..env` в четвёртом слое — это и есть удаление. Стандарт образов
зовёт такой файл **whiteout**, «замазка». Внутри он пустой, всё сказано
именем: приставка `.wh.` значит «в слоях ниже был `.env`, не показывай
его». Docker записку читает и файл в контейнере прячет. Третий слой
при этом никто не трогал, и в архиве он прежний.

🔑 Слой не переписывают, на него кладут следующий. Что попало в слой,
уехало ко всем, кто скачал образ.

В статье 1 так же вёл себя git: файл удалили коммитом, а в истории он
остался. С образом хуже в одном. Историю git читают те, кого пустили
к коду, а образ скачивают ещё стенд, заказчик и подрядчик. Из открытого
реестра его возьмёт кто угодно.

💡 Посмотри на третий слой ещё раз: `COPY . .` прихватила и `.git`. Вместе
с меню уехала вся история проекта, и в ней всё, что когда-то «удалили»
коммитом.

### Почему не склеить в одну строку

Хочется удалить файл в той же строке, где он появился. Для `RUN` это
работает: в слой ложится то, что осталось, когда команда закончилась.
Скачал архив, распаковал и стёр одной строкой через `&&` — и архива
в слое нет.

С `COPY` так не выйдет. Оболочка её не выполняет, поэтому дописать
`&& rm` некуда, а слой закрывается раньше, чем начнётся следующая
инструкция. Остаётся одно: не пускать лишний файл в сборку. Об этом —
часть 4.

### Образ уже уехал

🔴 Сначала смени секрет, потом берись за образ. Выпусти новый пароль
и отзови старый: с этой минуты копия в чужих руках ничего не открывает.
С того же советует начинать GitHub, когда пароль попал в репозиторий
(статья 1). Дальше по порядку:

1. Посмотри в логе базы, кто входил со старым паролем, пока он
   действовал.
2. Почини Dockerfile и собери образ заново.
3. Удали из реестра прежние образы. Не один последний: пароль есть
   в каждом, который собрали с той же строкой `COPY`.

Рука тянется начать с третьего пункта, но толку от этого мало. Из реестра
образ пропадёт, а на машинах, которые успели его скачать, останется.

---

## Часть 2. Секрет, которого не видно среди файлов

### Ключ через `ARG`

Пароль от базы сборке не нужен, он приехал случайно. Бывает иначе: сборка
идёт за библиотекой на закрытый склад, и без ключа её туда не пустят.
Настоящего склада в примере нет, поэтому команда только проверяет,
что ключ до неё дошёл, и пишет `zerno.txt` вместо библиотеки. Сам ключ
ненастоящий, `lavka-obraz.sh` положил его в `target/sklad.key`.

Первым под руку попадается **`ARG`** — переменная сборки. Её объявляют
в Dockerfile, а значение дают флагом `--build-arg`:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
ARG SKLAD_KEY
WORKDIR /app
RUN test -n "$SKLAD_KEY" && echo "зерно со склада" >zerno.txt
CMD ["cat", "zerno.txt"]
```

```bash
docker build -q -t lavka:arg -f obraz/arg.Dockerfile \
    --build-arg SKLAD_KEY="$(cat target/sklad.key)" target/lavka
docker history --no-trunc --format '{{.CreatedBy}}' lavka:arg
```

```
…
CMD ["cat" "zerno.txt"]
RUN |1 SKLAD_KEY=primer-ne-klyuch /bin/sh -c test -n "$SKLAD_KEY" && echo "зерно со склада" >zerno.txt # buildkit
WORKDIR /app
ARG SKLAD_KEY=primer-ne-klyuch
BusyBox 1.38.0 (glibc), Debian 13
```

Флаг `-f` говорит, какой Dockerfile взять, а последней стоит папка,
из которой собирают. **`docker history`** печатает, какой инструкцией
создан каждый слой; последняя — сверху. С `--no-trunc` длинные строки
не обрезаны.

Файла с ключом нет ни в одном слое. Но история лежит в самом образе,
в его описании, и Docker записал туда инструкцию вместе со значением. Кто
скачал образ, тот прочтёт ключ одной командой, даже не запуская контейнер.

Второй след остаётся в логе сборки. Там значение подставлено прямо
в строку шага: `RUN test -n "primer-ne-klyuch" && …`.

С `ENV` ещё проще: эта переменная попадает и в описание, и в каждый
контейнер, где её печатает команда `env`.

Docker такое замечает и пишет в конце сборки предупреждение:

```
SecretsUsedInArgOrEnv: Do not use ARG or ENV instructions for sensitive data (ARG "SKLAD_KEY") (line 3)
```

⚠️ Предупреждение никого не останавливает: код выхода у такой сборки — 0.
Красной её сделает строка `# check=error=true` в самом начале Dockerfile.
Судит Docker по имени: назови тот же аргумент `SKLAD_PROPUSK`,
и предупреждения не будет.

### Выброшенная ступень

Многоступенчатая сборка выглядит как выход. Первая ступень
берёт всю папку и собирает, вторая забирает у неё только готовое:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5 AS build
WORKDIR /src
COPY . .
RUN sed 's/^/Сегодня: /' menu.txt >vitrina.txt

FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY --from=build /src/vitrina.txt .
CMD ["cat", "vitrina.txt"]
```

Собери и поищи пароль во всех слоях:

```bash
docker build -q -t lavka:2 -f obraz/stupeni.Dockerfile target/lavka
bash sloi.sh lavka:2
grep -r DB_PASSWORD target/sloi || echo "не нашлось"
```

```
…
слоёв: 3
не нашлось
```

В итоговый образ пошла только вторая ступень, а `.env` остался в первой.
Но саму первую ступень никто не стёр: она лежит в кеше сборки, чтобы
в другой раз не собирать её заново. Попроси её по имени:

```bash
docker build -q --target build -t lavka:build -f obraz/stupeni.Dockerfile target/lavka
docker run --rm lavka:build cat .env
```

```
…
DB_PASSWORD=primer
```

`--target` останавливает сборку на названной ступени. Собирать Docker
ничего не стал: все шаги взял из кеша, и пароль вместе с ними.

На твоей машине это не беда, `.env` и так лежит рядом. Беда начинается,
когда уезжает сама ступень или её кеш. Раннер GitHub каждый раз новый
(статья 1), и чтобы не собирать всё с нуля, кеш выгружают в реестр флагом
`--cache-to`. По умолчанию, в режиме `mode=min`, туда идут только слои
итогового образа. В режиме `mode=max` идут слои всех ступеней, и `.env`
вместе с ними. Прочтёт его каждый, кому открыт кеш.

⚠️ `ARG` из первой ступени в истории итогового образа не виден, но может
остаться в **паспорте сборки** (provenance), подробной записи о том, чем
и из чего собрали образ. По документации, готовые действия Docker
для GitHub прикладывают его сами, если репозиторий открытый.

---

## Часть 3. Секрет на одну команду

### `RUN --mount=type=secret`

Ключ нужен сборке на несколько секунд, пока идёт одна команда. Для этого
в Docker есть **секрет сборки** (build secret) — файл, который подключают
к одной инструкции `RUN`. В слой он не ложится: закончилась команда —
файл отключили.

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
RUN --mount=type=secret,id=sklad,required=true \
    test -s /run/secrets/sklad && echo "зерно со склада" >zerno.txt
CMD ["cat", "zerno.txt"]
```

* `id` — имя секрета. Команда увидит его файлом
  `/run/secrets/sklad`;
* `required=true` — без секрета шаг не запустится. По умолчанию файла
  просто не будет, и о пропаже ты узнаешь из ошибки самой команды, если
  она вообще её заметит;
* `test -s` проверяет, что файл есть и не пустой. На этом месте
  в настоящей сборке стоит команда, которая идёт на склад.

Для Maven и закрытого склада библиотек строка была бы такой. Секретом
становится весь `settings.xml`, а `target` кладёт его туда, где Maven его
ищет:

```text
RUN --mount=type=secret,id=maven,required=true,target=/root/.m2/settings.xml mvn -B package
```

Сам ключ даёт тот, кто собирает, флагом `--secret`:

```bash
docker build -q -t lavka:3 -f obraz/sekret.Dockerfile --secret id=sklad,src=target/sklad.key target/lavka
docker history --no-trunc --format '{{.CreatedBy}}' lavka:3
```

```
…
CMD ["cat" "zerno.txt"]
RUN /bin/sh -c test -s /run/secrets/sklad && echo "зерно со склада" >zerno.txt # buildkit
WORKDIR /app
BusyBox 1.38.0 (glibc), Debian 13
```

В истории остался только путь к файлу. Взять ключ можно
и из переменной окружения: `--secret id=sklad,env=SKLAD_KEY`. Так
удобнее на раннере, где секрет приходит переменной.

### Чем платим

Просто скачать проект и собрать его больше нельзя: каждому нужны свой ключ
и длинный флаг. Кто про флаг забыл, увидит:

```
ERROR: failed to build: failed to solve: secret sklad: not found
```

⚠️ Новый ключ Docker изменением не считает. Ты сменил ключ, запустил
сборку, а шаг взялся из кеша. Сборка зелёная, хотя подходит ли новый ключ,
никто не проверял. После смены собери один раз с `--no-cache`.

Секретом сборки дают только то, без чего не собрать. Пароль от базы
образу не нужен вовсе, его передают контейнеру при запуске.

### Где что остаётся

| как секрет попал в сборку | в итоговом образе | где ещё |
|---|---|---|
| `COPY`, потом `RUN rm` | в слое | в кеше |
| `ENV` | в описании | в каждом контейнере |
| `ARG` | в описании | в логе сборки |
| файл в первой ступени | нет | в самой ступени и её кеше |
| `ARG` в первой ступени | в подробном паспорте сборки, если он есть | в логе сборки |
| `RUN --mount=type=secret` | нет | нет |

Последняя строка верна, пока команда не скопирует ключ сама. Это увидишь
в «Сломай сам».

---

## Часть 4. Две проверки

### Первая дверь — `.dockerignore`

Файлы, которые могут взять `COPY` и `ADD`, Docker зовёт **контекстом
сборки**. По умолчанию это вся папка, а `.dockerignore` говорит, чего
из неё не давать. Чего в контексте нет, того не скопирует ни одна строка
ни в одной ступени. Лавке хватит трёх строк:

```
.git
**/.env*
**/*.key
```

⚠️ Похоже на `.gitignore`, но читается иначе. В `.gitignore` строка `.env`
закрывает файл в любой папке, а в `.dockerignore` — только в корне.
«В любой папке» там пишут двумя звёздочками. Положи рядом с `.env` ещё
`.env.prod` и `config/.env` — и вот что окажется в образе:

| строка в `.dockerignore` | что попало в образ |
|---|---|
| `.env` | `.env.prod`, `config/.env` |
| `.env*` | `config/.env` |
| `**/.env` | `.env.prod` |
| `**/.env*` | ничего |

Закрыл дверь — убери из Dockerfile строку `RUN rm .env`. Удалять больше
нечего, и сборка на ней упадёт.

### Правило для Dockerfile

Про `.dockerignore` легко забыть: сборка без него зелёная, а ревьюер
в пул-реквесте видит только то, что поменяли. Поэтому дверь проверяют
ворота. Правило `NoPasswordInLayer` читает оба файла из ветки, которую
вольют:

```java
public Verdict check(Request request) {
    String tree = Git.run(request.repo(), "ls-tree", "--name-only", request.head());
    List<String> root = tree.lines().toList();                                // имена в корне ветки
    if (!root.contains("Dockerfile")) {
        return Verdict.green("в корне нет Dockerfile");
    }
    List<String> instructions = instructions(request.text("Dockerfile"));     // без комментариев, «\» склеен
    List<String> found = new ArrayList<>(secretNames(instructions));          // имена в ARG и ENV
    if (instructions.stream().anyMatch(NoPasswordInLayer::takesFolder)) {     // есть COPY или ADD из папки
        found.addAll(openDoors(ignoreFile(request, root)));                   // чего нет в .dockerignore
    }
    …
```

* `git ls-tree` печатает имена файлов в корне ветки, а не только
  привезённое. Старый Dockerfile покраснеет и на правке цены латте: образ
  после неё соберут из него же (статья 3);
* какую именно папку берёт `COPY`, правило не разбирает. Есть хоть одна
  такая инструкция — в `.dockerignore` обязаны быть обе строки, и про
  `.env`, и про ключи. Лишняя строка ничему не мешает, а пути пришлось бы
  угадывать;
* строка с `!` возвращает закрытый файл назад. Разбирать такие исключения
  правило не умеет и поэтому не пропускает ни одного.

Имена переменных оно проверяет так:

```java
private static final Pattern SECRET = Pattern.compile("(^|_)(KEY|TOKEN|PASSWORD|SECRET)(_|$)");
```

`SKLAD_KEY` подходит, `KEYBOARD` — нет. Как и Docker, правило судит
по имени: `SKLAD_PROPUSK` пройдёт и здесь.

Возьми остальные файлы из «Примера целиком», пересобери песочницу
и спроси ворота ещё раз:

```
зелёное · без файла .env — просмотрено файлов: 1
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
красное · без паролей в слоях — в .dockerignore нет строки **/.env*; в .dockerignore нет строки **/*.key
Итог: красное
```

Закоммить `.dockerignore` из начала этой части, убери из Dockerfile
`RUN rm .env` — и правило ответит зелёным: «просмотрено инструкций
Dockerfile: 4».

Образцов в `ControlTest` у него семь: два хороших и пять плохих. Вот
плохой — тот самый `.env*` без двух звёздочек:

```java
new Sample("без паролей в слоях", "закрыт только .env в корне",
        lavka -> lavka.commit(".dockerignore", ".env*\n**/*.key\n")
                .commit("Dockerfile", DOCKERFILE).request("Образ", ""),
        Verdict.red("в .dockerignore нет строки **/.env*")),
```

`DOCKERFILE` — готовый текст с `COPY . .` и секретом сборки, один на все
образцы. Сам Docker для `mvn verify` не нужен: правило читает только текст.

### Поиск в готовом образе

Правило читает рецепт, а готового образа не видит. Поэтому вторая
проверка смотрит сам образ, перед отправкой в реестр.

Готовые сканеры ищут секреты по виду: у ключей известных сервисов своя
приметная форма. `DB_PASSWORD=primer` ни на одну не похож, и сканер его
может пропустить. Зато свой секрет ты знаешь, и в момент сборки он лежит
у тебя в файле. Его и ищи, буква в букву. Скрипту `poisk.sh` дают образ и файл
с секретом, а главное в нём — вот это:

```bash
secret=$(tr -d '\r' <"$2" | grep -v '^$') || not_checked "искать нечего: $2 пуст или его нет"
layers=$(bash sloi.sh "$image") || not_checked "не разложился по слоям"

found=$(grep -rlaF -f <(printf '%s\n' "$secret") target/sloi)
```

* первая строка читает секрет и выбрасывает пустые строки. Искать
  нечего — ответ «не проверено». Голый `grep` с пустым файлом не нашёл бы
  ничего, и это сошло бы за «чисто»;
* `sloi.sh` кладёт рядом со слоями `opisanie.txt` — описание образа
  вместе с историей и паспортом сборки. Поиск смотрит и туда, иначе
  `ARG` он бы пропустил;
* `-r` ищет по всем папкам, `-a` заглядывает и в двоичные файлы,
  а с `-F` точка и звёздочка в секрете — обычные буквы;
* `-l` — печатать только имена файлов, чтобы секрет не попал в лог;
* `-f` берёт искомое из файла. Секрет прямо в команде увидит каждый,
  кто смотрит список процессов машины.

```bash
bash poisk.sh lavka:1 target/lavka/.env
bash poisk.sh lavka:arg target/sklad.key
bash poisk.sh lavka:3 target/sklad.key
```

```
красное · образ lavka:1 — секрет лежит здесь:
target/sloi/3/app/.env
красное · образ lavka:arg — секрет лежит здесь:
target/sloi/opisanie.txt
зелёное · образ lavka:3 — секрета нет, слоёв: 3
```

Два первых образа — плохие образцы. Третьему зелёному можно верить, потому
что ты только что видел красное (статья 2). Коды выхода те же, что
у ворот: 0, 1 и 2. На раннере шаг с поиском ставят между `docker build`
и `docker push`: после отправки он скажет только, что ключ уже уехал.

### Честно о границах

* Правило знает один Dockerfile, тот, что в корне. Лежит он в другой
  папке — ответ будет зелёным, но со словами «в корне нет Dockerfile».
* Поиск знает только те секреты, которые ты ему дал. Чужой ключ, забытый
  в папке, он не заметит. Для такого и нужен сканер по виду.
* Каждую строку файла поиск ищет отдельно. Дай ему целый `.env`,
  и безобидное `TZ=UTC` тоже окажется находкой. Оставь в файле одни
  секреты.
* В архивы внутри образа он не заглядывает: пароль
  из `application.properties` в `app.jar` сжат вместе с остальным,
  и `grep` его не узнает. То же с секретом, записанным в base64.

Отсюда и две проверки. Правило отвечает за секунды и до слияния, но верит
рецепту. Поиск дороже и приходит позже, зато смотрит на то, что увезут.

---

## Сломай сам

Начни с готовой песочницы и собранных образов.

**1. Пусть команда заберёт ключ себе.** В `obraz/sekret.Dockerfile`
замени `test -s /run/secrets/sklad` на
`cp /run/secrets/sklad .`, собери образ той же командой с меткой
`lavka:5` и поищи в нём ключ:

```bash
bash poisk.sh lavka:5 target/sklad.key
```

```
красное · образ lavka:5 — секрет лежит здесь:
target/sloi/3/app/sklad
```

Секрет подключён верно, правило такой Dockerfile пропустит. Но файл
скопировали, и копия легла в слой, как любой другой файл. Так же
сработает команда, которая записывает ключ в свои настройки. Рецепт этого
не показал, показал образ.

**2. Ищи, не распаковывая слои.** В `poisk.sh` замени в строке с `grep`
папку `target/sloi` на `target/arhiv` и спроси про самый первый образ:

```bash
bash poisk.sh lavka:1 target/lavka/.env
```

```
зелёное · образ lavka:1 — секрета нет, слоёв: 4
```

Пароль в архиве есть, но слои в нём сжаты, и `grep` букв не узнаёт.
Бывает и Docker, который держит слои несжатыми: там та же строка ответит
«красное», и поломку ты не заметишь. Выдал её плохой образец. На чистом
образе испорченный поиск выглядит как исправный.

**3. Читай Dockerfile построчно.** В `NoPasswordInLayer.instructions`
убери `.replaceAll("\\\\[ \\t]*\\n", " ")`, который склеивает перенесённые
строки, и запусти `mvn verify`:

```
expected: Verdict[color=GREEN, reason=просмотрено инструкций Dockerfile: 5]
 but was: Verdict[color=GREEN, reason=просмотрено инструкций Dockerfile: 6]
…
expected: Verdict[color=RED, reason=секрет в ENV: DB_PASSWORD]
 but was: Verdict[color=GREEN, reason=просмотрено инструкций Dockerfile: 3]
```

Пароль стоял во второй строке `ENV`, и правило приняло её за отдельную
инструкцию с неизвестным именем. Остальные пять образцов промолчали: в них
или нет переноса, или он ничего не решает.

После каждой поломки верни всё как было.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. `docker run … ls -A` не показывает `.env`, а в образе он есть. Где он
   лежит и что лежит в слое над ним?
2. Почему скачать, распаковать и стереть архив можно одной строкой `RUN`,
   а `COPY` и удаление так не склеить?
3. Образ с паролем уже в реестре. Что делают первым и почему удаление
   образа этого не заменит?
4. Чем след от `ARG` отличается от следа `COPY`? Чем ты увидишь каждый?
5. Секрет остался в первой ступени, итоговый образ чист. Когда он всё-таки
   уедет?
6. Почему после смены ключа сборка может быть зелёной, хотя новый ключ
   никуда не подходит?
7. Чем строка `.env` в `.dockerignore` отличается от такой же
   в `.gitignore`?
8. Зачем поиск в готовом образе, если правило уже прочло Dockerfile?
   А зачем правило, если есть поиск?

---

## Что дальше

[Статья 7 «Откуда взялся Maven»](https://hammerhall.io/ledger/assurance/7-build-wrapper): сборка
начинается раньше твоего кода и качает Maven. Тот ли файл пришёл,
проверяют редко.

## Первоисточники

* [Docker: Build secrets](https://docs.docker.com/build/building/secrets/) —
  как подключить секрет файлом или переменной и откуда его взять;
* [Dockerfile reference](https://docs.docker.com/reference/dockerfile/) —
  `RUN --mount=type=secret`, `check=error=true` и предупреждение
  о секретах в разделе `ARG`;
* [Docker: Build context](https://docs.docker.com/build/concepts/context/) —
  как читаются строки `.dockerignore`;
* [Docker: Cache storage backends](https://docs.docker.com/build/cache/backends/) —
  что уходит в общий кеш в режимах `min` и `max`;
* [OCI: Image Layer Filesystem Changeset](https://github.com/opencontainers/image-spec/blob/main/layer.md) —
  стандарт слоя, раздел Whiteouts;
* [GitHub: Removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository) —
  почему начинают со смены секрета.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

Нужны JDK 25, Maven, git и Docker. База `busybox` скачается сама
при первой сборке. На Windows команды запускай в Git Bash.

```java
// src/main/java/example/vorota/NoPasswordInLayer.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.stream.Stream;

/** Dockerfile не кладёт секрет в слой: ни файлом из папки, ни значением в ARG и ENV. */
public class NoPasswordInLayer implements Rule {

    private static final List<String> CLOSED = List.of("**/.env*", "**/*.key");
    private static final Pattern SECRET = Pattern.compile("(^|_)(KEY|TOKEN|PASSWORD|SECRET)(_|$)");

    @Override
    public String name() {
        return "без паролей в слоях";
    }

    @Override
    public Verdict check(Request request) {
        String tree = Git.run(request.repo(), "ls-tree", "--name-only", request.head());
        List<String> root = tree.lines().toList();
        if (!root.contains("Dockerfile")) {
            return Verdict.green("в корне нет Dockerfile");
        }
        List<String> instructions = instructions(request.text("Dockerfile"));
        List<String> found = new ArrayList<>(secretNames(instructions));
        if (instructions.stream().anyMatch(NoPasswordInLayer::takesFolder)) {
            found.addAll(openDoors(ignoreFile(request, root)));
        }
        if (found.isEmpty()) {
            return Verdict.green("просмотрено инструкций Dockerfile: " + instructions.size());
        }
        return Verdict.red(String.join("; ", found));
    }

    /** Инструкции без комментариев; перенос строки через «\» склеен. */
    private static List<String> instructions(String dockerfile) {
        String text = dockerfile.lines()
                .filter(line -> !line.strip().startsWith("#"))
                .collect(Collectors.joining("\n"));
        return text.replaceAll("\\\\[ \\t]*\\n", " ").lines()
                .map(String::strip)
                .filter(line -> !line.isEmpty())
                .toList();
    }

    /** ARG и ENV, в имени которых есть слово key, token, password или secret. */
    private static List<String> secretNames(List<String> instructions) {
        List<String> found = new ArrayList<>();
        for (String instruction : instructions) {
            String[] words = instruction.split("\\s+");
            String kind = words[0].toUpperCase(Locale.ROOT);
            if (!kind.equals("ARG") && !kind.equals("ENV")) {
                continue;
            }
            Stream.of(words).skip(1)
                    .map(word -> word.replaceFirst("=.*", ""))
                    .filter(name -> SECRET.matcher(name.toUpperCase(Locale.ROOT)).find())
                    .forEach(name -> found.add("секрет в " + kind + ": " + name));
        }
        return found;
    }

    /** COPY и ADD берут файлы из папки; COPY --from — из другой ступени или другого образа. */
    private static boolean takesFolder(String instruction) {
        String text = instruction.toUpperCase(Locale.ROOT);
        return (text.startsWith("COPY ") || text.startsWith("ADD ")) && !text.contains(" --FROM=");
    }

    /** Файл Dockerfile.dockerignore, если он есть, Docker берёт вместо .dockerignore. */
    private static List<String> ignoreFile(Request request, List<String> root) {
        return Stream.of("Dockerfile.dockerignore", ".dockerignore").filter(root::contains).findFirst()
                .map(file -> request.text(file).lines().map(String::strip).toList())
                .orElse(List.of());
    }

    private static List<String> openDoors(List<String> ignore) {
        List<String> found = new ArrayList<>();
        CLOSED.stream().filter(line -> !ignore.contains(line))
                .forEach(line -> found.add("в .dockerignore нет строки " + line));
        if (ignore.stream().anyMatch(line -> line.startsWith("!"))) {
            found.add("в .dockerignore есть исключение с «!»");
        }
        return found;
    }
}
```

В `Gate` поменялся только список правил:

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
            new NoPasswordInLayer());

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

В `ControlTest` добавились `DOCKERFILE` и семь образцов в конце списка:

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

    /** Dockerfile лавки: берёт папку, а ключ от склада даёт одной команде. */
    static final String DOCKERFILE = """
            FROM busybox:1.38
            WORKDIR /app
            COPY . .
            RUN --mount=type=secret,id=sklad,required=true \\
                test -s /run/secrets/sklad && echo "зерно со склада" >zerno.txt
            CMD ["cat", "zerno.txt"]
            """;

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

            new Sample("без паролей в слоях", "папка закрыта, ключ — одной команде",
                    lavka -> lavka.commit(".dockerignore", ".git\n**/.env*\n**/*.key\n")
                            .commit("Dockerfile", DOCKERFILE).request("Образ", ""),
                    Verdict.green("просмотрено инструкций Dockerfile: 5")),
            new Sample("без паролей в слоях", "Dockerfile нет",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").request("Латте 270", ""),
                    Verdict.green("в корне нет Dockerfile")),
            new Sample("без паролей в слоях", "COPY без .dockerignore",
                    lavka -> lavka.commit("Dockerfile", DOCKERFILE).request("Образ", ""),
                    Verdict.red("в .dockerignore нет строки **/.env*; в .dockerignore нет строки **/*.key")),
            new Sample("без паролей в слоях", "закрыт только .env в корне",
                    lavka -> lavka.commit(".dockerignore", ".env*\n**/*.key\n")
                            .commit("Dockerfile", DOCKERFILE).request("Образ", ""),
                    Verdict.red("в .dockerignore нет строки **/.env*")),
            new Sample("без паролей в слоях", "исключение возвращает .env",
                    lavka -> lavka.commit(".dockerignore", "**/.env*\n**/*.key\n!config/.env\n")
                            .commit("Dockerfile", DOCKERFILE).request("Образ", ""),
                    Verdict.red("в .dockerignore есть исключение с «!»")),
            new Sample("без паролей в слоях", "ключ через ARG",
                    lavka -> lavka.commit("Dockerfile", "FROM busybox:1.38\nARG SKLAD_KEY\n")
                            .request("Образ", ""),
                    Verdict.red("секрет в ARG: SKLAD_KEY")),
            new Sample("без паролей в слоях", "пароль второй строкой ENV",
                    lavka -> lavka
                            .commit("Dockerfile",
                                    "FROM busybox:1.38\nENV TZ=UTC \\\n    DB_PASSWORD=primer\n")
                            .request("Образ", ""),
                    Verdict.red("секрет в ENV: DB_PASSWORD")));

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

Лавка новая. Пароля в git у неё нет, он лежит рядом с кодом, в папке:

```bash
#!/usr/bin/env bash
# lavka-obraz.sh — собирает target/lavka: в ветке work — Dockerfile, а .env лежит в папке, но не в git
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
printf 'primer-ne-klyuch\n' >target/sklad.key
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "латте 250" >menu.txt
echo ".env" >.gitignore
git add menu.txt .gitignore
git commit -q -m "Меню"

git switch -q -c work
cat >Dockerfile <<'DOCKER'
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY . .
RUN rm .env
CMD ["cat", "menu.txt"]
DOCKER
git add Dockerfile
git commit -q -m "Меню в образе"

echo "DB_PASSWORD=primer" >.env

echo "Готово: target/lavka, ветки main и work"
```

Три Dockerfile для опытов. Папка для сборки у всех одна, `target/lavka`:

```dockerfile
# obraz/arg.Dockerfile — ключ от склада передали аргументом
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
ARG SKLAD_KEY
WORKDIR /app
RUN test -n "$SKLAD_KEY" && echo "зерно со склада" >zerno.txt
CMD ["cat", "zerno.txt"]
```

```dockerfile
# obraz/stupeni.Dockerfile — первая ступень берёт всю папку, вторая — только готовое
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5 AS build
WORKDIR /src
COPY . .
RUN sed 's/^/Сегодня: /' menu.txt >vitrina.txt

FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY --from=build /src/vitrina.txt .
CMD ["cat", "vitrina.txt"]
```

```dockerfile
# obraz/sekret.Dockerfile — ключ от склада дали одной команде
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
RUN --mount=type=secret,id=sklad,required=true \
    test -s /run/secrets/sklad && echo "зерно со склада" >zerno.txt
CMD ["cat", "zerno.txt"]
```

И два скрипта, которые смотрят готовый образ:

```bash
#!/usr/bin/env bash
# sloi.sh — раскладывает образ: target/sloi/1, 2, 3… — слои, target/sloi/opisanie.txt — описание
set -euo pipefail

rm -rf target/arhiv target/sloi
mkdir -p target/arhiv target/sloi
docker save "$1" | tar -xf - -C target/arhiv                # образ — архив

# Порядок слоёв записан в manifest.json: "Layers":["blobs/sha256/…","blobs/sha256/…"]
layers=$(sed 's/.*"Layers":\[\([^]]*\)\].*/\1/; s/[",]/ /g' target/arhiv/manifest.json)
number=0
for layer in $layers; do
    number=$((number + 1))
    mkdir "target/sloi/$number"
    tar -xf "target/arhiv/$layer" -C "target/sloi/$number"  # и каждый слой — архив
done

for blob in target/arhiv/blobs/sha256/*; do                 # что не слой, то описание образа
    case "$layers" in
        *"${blob##*/}"*) ;;
        *) cat "$blob"; echo ;;
    esac
done >target/sloi/opisanie.txt

chmod -R u+rwX target/sloi                                  # у файла-записки прав нет вовсе
echo "слоёв: $number"
```

```bash
#!/usr/bin/env bash
# poisk.sh — ищет секрет во всём, что лежит в образе: bash poisk.sh <образ> <файл с секретом>
# Код выхода — как у ворот: 0 — зелёное, 1 — красное, 2 — не проверено.
set -uo pipefail

image=$1
not_checked() { echo "не проверено · образ $image — $1"; exit 2; }

secret=$(tr -d '\r' <"$2" | grep -v '^$') || not_checked "искать нечего: $2 пуст или его нет"
layers=$(bash sloi.sh "$image") || not_checked "не разложился по слоям"

found=$(grep -rlaF -f <(printf '%s\n' "$secret") target/sloi)
code=$?
if [ -n "$found" ]; then
    echo "красное · образ $image — секрет лежит здесь:"
    sort <<<"$found"
    exit 1
fi
[ "$code" -eq 1 ] || not_checked "grep не справился, код $code"
echo "зелёное · образ $image — секрета нет, $layers"
```

Опыты закончены — убери за собой:

```bash
docker image rm lavka:1 lavka:2 lavka:3 lavka:5 lavka:arg lavka:build
```
