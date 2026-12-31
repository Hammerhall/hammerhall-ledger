# Скан смотрел на вчерашний образ: кеш Docker и старые пакеты

> «Проверка, которой можно верить» · статья 8 · читать минут 25
>
> **Для кого.** Скан образа красный, хотя пакеты ты обновил. Для частей
> 1–3 хватит Docker и JDK 25. Песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge)
> понадобится в конце части 3 и для правила в части 4.
>
> **Что будет.** Почему Docker кладёт в новый образ старый пакет; три
> места, где прячется старое, и что чинит каждое; правило, которое
> не даёт закрепить базу образа и забыть о ней.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем пересобирать то, что не меняли

Лавка каждое утро отправляет в дорогу ящик по списку: хлеб, фонарь,
масло со склада. Однажды масло на складе оказалось с водой, и бочку
заменили. Утром помощник открыл список, увидел, что в нём не поменялось
ни буквы, и отправил ящик, который собрал вчера. У ворот стража его
вскрыла и нашла воду в масле. Список был верный, бочка на складе —
хорошая.

В роли списка — `Dockerfile`, в роли ящика — образ. Вскрывает его
**скан образа**: программа читает, какие пакеты и библиотеки лежат внутри,
и сверяет их версии с базой известных уязвимостей. Если нашёлся старый
пакет, для которого уже вышло исправление, ответ красный.

С образом бывает так. Скан назвал пакет и версию. Разработчик
открывает `Dockerfile`, а там с первого дня стоит строка, которая
обновляет все пакеты системы:

```dockerfile
# фрагмент: обновить пакеты системы
RUN apk upgrade --no-cache
```

`apk` ставит и обновляет пакеты в Alpine — маленьком Linux, на котором
часто собирают образы. Исправление вышло давно. Разработчик собирает образ
заново, и скан опять красный, с той же версией. Тут легко решить, что скан
ошибся, и записать пакет в исключения. Но скан читал сам образ, и пакет
там действительно старый.

Если нужен только ответ: собери образ с `--no-cache`. Пакет обновился —
виноват старый слой, о нём части 1 и 2. Не обновился — дело в базе
или в библиотеке, это часть 3.

Статья о том, откуда он там берётся. Искать настоящую уязвимость
не понадобится: склад заведём на своём компьютере, а пакетом будет файл
с номером версии. Потом допишем воротам правило `BaseByDigest`. Что такое
образ, контейнер, слой и реестр, рассказано в статье
[«Стенд своими руками»](https://hammerhall.io/ledger/articles/6-stand).
Весь код — в «Примере целиком», там же и строки `import`: в коротких
кусках их нет.

---

## Часть 1. Вчерашний слой

### Склад на своём компьютере

Возьми из «Примера целиком» `sklad.sh`, `Dockerfile` и `menu.txt`. Положи
их в папку `vorota`, а если песочницы нет — в любую. Скрипт кладёт
на склад два файла:

```bash
echo "пакет $1" >target/sklad/paket.txt                 # имя всегда одно
echo "библиотека $1" >"target/sklad/biblioteka-$1.txt"  # номер версии — в имени
```

Имена разные нарочно. Пакеты системы обычно просят без номера: «обнови
всё до последнего». Библиотеку Java просят с номером, он записан
в `pom.xml`. От этого зависит, что починит пересборка, а что нет.

Отдавать файлы будет **`jwebserver`** — маленький веб-сервер из JDK,
он есть в ней с версии 18, ставить его не надо. Он раздаёт одну папку
и печатает каждый запрос, поэтому видно, ходил ли Docker на склад. Открой
в той же папке второе окно консоли:

```bash
bash sklad.sh 1.0
jwebserver -b 0.0.0.0 -p 8765 -d "$PWD/target/sklad"
```

`-d` — какую папку отдавать, полным путём, `-p` — порт. По умолчанию
сервер отвечает только своему компьютеру, и на Linux сборка до него
не достучится, поэтому нужен `-b 0.0.0.0`. Платишь тем, что папку видит
и твоя сеть. Закончишь — останови сервер через Ctrl+C.

### Dockerfile лавки

```dockerfile
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS sborka
RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt

FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS zapusk
RUN wget -qO /paket.txt http://sklad:8765/paket.txt
COPY --from=sborka /biblioteka.txt /biblioteka.txt
COPY menu.txt /menu.txt
CMD ["cat", "/etc/alpine-release", "/paket.txt", "/biblioteka.txt"]
```

Это обычный Dockerfile для Java, только маленький:

* ступень `sborka` в жизни собирает jar и качает для него библиотеки
  по номерам из `pom.xml`;
* ступень `zapusk` станет готовым образом. Её `wget` стоит на месте
  `apk upgrade`: просит то, что лежит на складе сейчас;
* `CMD` печатает три версии: самой Alpine, пакета и библиотеки.

`FROM` называет **базу** — образ, поверх которого собирают твой. После
`@` стоит её **digest**, сумма от содержимого образа. Он работает как
пломба на ящике: поменялось содержимое — поменялась и пломба. Метка
`3.25.0` ездит: издатель вправе повесить её на новый образ. Digest так
не передвинешь.
Пока он записан в `FROM`, база у каждой сборки одна и та же. За это её
и закрепляют.

### Собери дважды

Вывод в статье снят на Docker 29.9.3, на процессоре x86_64. Digest
в `Dockerfile` — от официального образа. Для вывода такую же базу собрали
из тех же архивов Alpine.

```bash
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
пакет 1.0
библиотека 1.0
```

`--add-host` говорит сборке, что под именем `sklad` скрывается твой
компьютер. Во втором окне появились две строки: за пакетом
и за библиотекой приходили.

Теперь на складе заменили бочку, вышла версия 1.1. А лавка подняла цену
латте, и ради этого образ собирают заново:

```bash
bash sklad.sh 1.1
echo "латте 270" >menu.txt
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
 => CACHED [zapusk 2/4] RUN wget -qO /paket.txt http://sklad:8765/paket.txt
 => CACHED [sborka 2/2] RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt
 => CACHED [zapusk 3/4] COPY --from=sborka /biblioteka.txt /biblioteka.txt
 => [zapusk 4/4] COPY menu.txt /menu.txt
…
3.25.0
пакет 1.0
библиотека 1.0
```

Вывод сборки здесь сокращён. Образ новый, и цена в нём новая. А пакет
прежний, хотя на складе уже 1.1. Во втором окне не прибавилось ни строки:
Docker на склад не ходил.

### Что сравнивает Docker

`CACHED` значит, что слой взят из **кеша** — запаса слоёв, которые
остались от прошлых сборок. Перед каждой строкой Docker решает, годится ли
старый слой, и сравнивает при этом разное:

| строка | что должно совпасть |
|---|---|
| `FROM` | digest базы |
| `COPY` | содержимое файлов |
| `RUN` | текст команды |

Для всех строк есть ещё одно условие: слой под ними тоже прежний.
Не совпала одна строка — заново выполняется она и всё, что стоит на ней.

Новую цену Docker заметил, потому что `COPY` сверяет файлы. А у `RUN` он
сверяет только текст. О том, что команда ходит на склад и что там лежит
сегодня, он не знает. Документация Docker предупреждает о том же:
у команды установки пакета и через неделю будет вчерашний результат.

Сложи одно с другим. Текст `RUN` не менялся. Слой под ним тоже: базу
закрепили. Значит, Docker будет отдавать этот слой, пока помнит его.
Digest тут не виноват, он сделал ровно то, для чего его ставили.

⚠️ Строке `apk upgrade --no-cache` её `--no-cache` не поможет. Это
настройка самого `apk`: не брать пакеты из своего кеша на диске. Docker
видит в ней ещё десяток букв команды, которая не изменилась.

### Когда собран слой

Кеш лежит там, где шла сборка. Раннер GitHub, по документации, для каждой
задачи новый: старому слою там взяться неоткуда, пока ты сам не принёс
его настройкой кеша. А ноутбук и любая машина, которая помнит прошлые
сборки, отдадут слой и через месяц. Отсюда спор, где правы оба:
из одного коммита у тебя собрался образ со старым пакетом, у коллеги —
с новым.

Возраст слоя покажет `docker history`:

```bash
docker history --format "table {{.CreatedSince}}\t{{.CreatedBy}}" lavka
```

```
CREATED         CREATED BY
2 seconds ago   CMD ["cat" "/etc/alpine-release" "/paket.txt…
2 seconds ago   COPY menu.txt /menu.txt # buildkit
3 minutes ago   COPY /biblioteka.txt /biblioteka.txt # build…
3 minutes ago   RUN /bin/sh -c wget -qO /paket.txt http://sk…
2 weeks ago     CMD ["/bin/sh"]
2 weeks ago     ADD alpine-minirootfs-3.25.0-x86_64.tar.gz /…
```

Читай снизу вверх. База собрана две недели назад, её строки приехали
вместе с ней. Над ней слой пакета, сверху — правка цены. Здесь между
сборками прошло три минуты, в жизни на этом месте бывают месяцы.

⚠️ Дата образа — это дата верхней строки. Она сегодняшняя после любой
правки кода и о пакетах не говорит ничего. Смотри на строку, где стоит
твой `RUN`.

---

## Часть 2. Собрать заново

Дальше четыре сборки. Вывод у них почти одинаковый, смотри на одну
строку: какой версии пакет.

### Всё сразу: `--no-cache`

```bash
docker build --no-cache --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
пакет 1.1
библиотека 1.0
```

Пакет свежий. Docker выполнил каждую команду заново, и во втором окне
снова два запроса. Следующая обычная сборка возьмёт из кеша уже новый
слой.

Платишь временем. Ступень `sborka` настоящего проекта качает плагины
Maven и все библиотеки, и теперь она делает это при каждой сборке.
При этом библиотека как была 1.0, так и осталась. За ней сходили зря,
а почему — в части 3.

### Одну ступень: `--no-cache-filter`

Пересборка обновляет только то, что просят без номера. Здесь так просит
одна ступень, `zapusk`. Её и собери заново:

```bash
bash sklad.sh 1.2
docker build --no-cache-filter zapusk --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
пакет 1.2
библиотека 1.0
```

Во втором окне один запрос:

```
… "GET /paket.txt HTTP/1.1" 200 -
```

Ступень с библиотеками Docker взял из кеша, и ничего не потерял: номер
в запросе прежний, пришёл бы тот же файл. Это середина между «всё старое»
и «всё качаем заново».

⚠️ Имя ступени Docker не проверяет. Ошибись в одной букве:

```bash
bash sklad.sh 1.3
docker build --no-cache-filter zapusc --add-host sklad=host-gateway -t lavka .
echo $?
docker run --rm lavka
```

```
0
3.25.0
пакет 1.2
библиотека 1.0
```

На складе 1.3, в образе 1.2. Ни ошибки, ни предупреждения, код выхода 0:
так ведёт себя Docker 29.9.3. Опечатка в пути из статьи 2 хотя бы оставила
ошибку в логе, эта проходит молча. Поэтому верь не настройке, а образу:
спроси версию у него.

### Только базу: `--pull`

В чужих инструкциях рядом с `--no-cache` стоит `--pull`. Он велит Docker
сходить в реестр и узнать, не перевесил ли издатель метку базы на образ
новее. На `RUN` он не действует. А когда в `FROM` стоит digest, узнавать
нечего, у одной пломбы одно содержимое:

```bash
docker build --pull --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

В выводе те же три строки, не поменялось ничего. Свежую базу `--pull`
принесёт тому, кто написал `FROM alpine:3.25` без digest. Стоит ли так
писать — в части 4.

---

## Часть 3. Откуда ещё берётся старое

### Старый слой — только одна причина

Образ собирали без кеша, а две строки из трёх так и не сдвинулись.
База всё ещё 3.25.0, хотя у Alpine вышла 3.25.1. Библиотека 1.0, хотя
на складе есть 1.3. Собери без кеша ещё десять раз — будет то же самое.
Обе названы по номеру, и Docker честно приносит, что просили.

Поэтому, если скан красный и после сборки без кеша, у старого другая
причина.

### Старая база

Часть пакетов никто в `Dockerfile` не ставил: они приехали внутри базы.
Такой, например, сам `apk`. Спроси две базы, какой он у них:

```bash
OLD=alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
NEW=alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
docker run --rm "$OLD" apk list -I apk-tools
docker run --rm "$NEW" apk list -I apk-tools
```

```
apk-tools-3.0.11-r0 x86_64 {apk-tools} (GPL-2.0-only) [installed]
apk-tools-3.0.12-r0 x86_64 {apk-tools} (GPL-2.0-only) [installed]
```

`apk list -I` — список того, что установлено. Если в `Dockerfile` нет
строки, которая обновляет пакеты, они останутся такими, какими были
в день, когда ты записал digest. Можно дописать `RUN apk upgrade`, и это
выручит, пока издатель не выпустил базу с исправлением. Но вместе с такой
строкой приходит первая причина, вчерашний слой. Надёжнее новый digest.
Узнать его можно, не скачивая образ:

```bash
docker buildx imagetools inspect alpine:3.25.1
```

Нужна строка `Digest:` в начале ответа. Поменяй базу в обеих строках
`FROM` и собери как обычно, с кешем:

```bash
sed -i.bak "s/$OLD/$NEW/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.1
пакет 1.3
библиотека 1.0
```

Вместе с базой обновился и пакет. Слой под `RUN` теперь другой, и старый
кеш к нему не подошёл. Поэтому после смены базы сборка без кеша не нужна.

### Старая библиотека в jar

Третья причина приезжает вместе с твоим кодом. Она есть и в самих
воротах: чтобы читать YAML, им нужна SnakeYAML (статья 2). Собери
песочницу и посмотри, что легло рядом:

```bash
mvn verify
ls target/lib
```

```
snakeyaml-2.7.jar
```

Номер 2.7 пришёл из `pom.xml`, точнее, от его родителя. Завтра выйдет 2.8,
а Maven и на чистой машине скачает 2.7, потому что её и просили. Такие
jar уезжают в образ строкой `COPY`. Скан заглядывает и в них: Maven,
собирая jar, обычно кладёт внутрь имя и версию библиотеки. Другие
сборщики — не всегда.

Чинит это новая версия в `pom.xml`, то есть обычная правка кода. В модели
вместо `pom.xml` — номер в имени файла:

```bash
sed -i.bak "s/biblioteka-1.0/biblioteka-1.3/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

Теперь свежие все три строки, и последняя — «библиотека 1.3».

### Что чем чинится

Каждое действие — на образе, где старое всё, а на складе уже лежит новое:

| что сделали | пакет | база | библиотека |
|---|---|---|---|
| собрали с кешем | старый | старая | старая |
| `--pull`, база по digest | старый | старая | старая |
| `--no-cache` или `--no-cache-filter zapusk` | **новый** | старая | старая |
| новый digest в `FROM` | **новый** | **новая** | старая |
| новый номер библиотеки | старый | старая | **новая** |

Строки, где новое всё, в таблице нет. Поэтому сначала узнай, что именно
нашёл скан:

1. Он назвал библиотеку из jar — правь `pom.xml`.
2. Он назвал пакет системы. Спроси базу через `apk list -I`: у неё та же
   версия, а в `Dockerfile` пакеты никто не обновляет — нужен новый digest.
3. `Dockerfile` пакеты обновляет, а версия всё равно старая — посмотри
   в `docker history`, когда собран этот слой.

---

## Часть 4. Закрепить и обновлять

### Почему не снять digest

Если закреплённое стареет, может, не закреплять? Напиши
`FROM alpine:3.25`, собирай с `--pull`, и база всегда свежая. Разница
в том, кто её меняет:

| | база по метке | база по digest |
|---|---|---|
| кто решает, что пора | издатель образа | ты, своим пул-реквестом |
| видно ли это в истории git | нет | да, отдельным коммитом |
| прошлый коммит соберётся | может быть, уже на другой базе | на той же |
| исправление придёт | само, со сборкой `--pull` | когда его кто-то принесёт |

Для песочницы, которую завтра сотрут, метки хватит. Для образа, который
поедет к людям, важнее второй столбец: утром упала сборка, и по истории
видно, меняли ли базу. Платишь за это последней строкой, исправление само
не придёт.

🔑 Закрепить и обновлять — два разных дела, и нужны оба. Закреплённая
база, которую никто не обновляет, стареет молча.

### Кто принесёт новое

Базу и библиотеки может возить **бот обновлений**. Он сравнивает номера
в репозитории с тем, что вышло, и открывает пул-реквест с новым. На GitHub
такой бот есть свой, Dependabot. Ставить его не надо, хватит файла
`.github/dependabot.yml`:

```yaml
version: 2
updates:
  - package-ecosystem: docker      # FROM: метка и digest базы
    directory: /
    schedule:
      interval: weekly             # число для примера, реши сам
  - package-ecosystem: maven       # pom.xml: библиотеки
    directory: /
    schedule:
      interval: weekly
```

По документации Docker бот меняет в `FROM` и метку, и digest. Его
пул-реквест проходит те же ворота, что и любой другой. Цена — ещё
несколько пул-реквестов в неделю, их надо читать и вливать.

Старый слой бот не увидит: в репозитории ничего не поменялось, и везти
нечего. Для него заводят сборку по расписанию. В workflow это событие
`schedule`: задача собирает ступень `zapusk` без кеша и отдаёт образ
скану, даже если за неделю не было ни одного коммита.

⚠️ В открытом репозитории, где 60 дней ничего не происходило, GitHub,
по документации, выключает расписание сам. Заглохнет оно как раз там, где
об образе давно не вспоминали.

### Правило `BaseByDigest`

Digest ставят один раз, а про бота вспоминают, когда скан уже красный.
Пусть об этом спросят ворота:

```java
public Verdict check(Request request) {
    List<String> files = files(request);                            // вся ветка, а не только привезённое
    List<String> loose = new ArrayList<>();
    int seen = 0;
    for (String file : files.stream().filter(BaseByDigest::isDockerfile).toList()) {
        for (String base : bases(request.text(file))) {             // что стоит в строках FROM
            seen++;
            if (!base.matches(".+@sha256:[0-9a-f]{64}")) {
                loose.add(base + " (" + file + ")");
            }
        }
    }
    if (!loose.isEmpty()) {
        return Verdict.red("не закреплена: " + String.join(", ", loose));
    }
    if (seen > 0 && !(files.contains(BOT) && botWatchesDocker(request.text(BOT)))) {
        return Verdict.red("обновлять базу некому: в " + BOT + " нет docker");
    }
    return Verdict.green("просмотрено баз: " + seen);
}
```

* `files` спрашивает у git все файлы ветки, а не только привезённые
  (статья 3): база стареет как раз там, где `Dockerfile` полгода
  не трогали;
* `bases` берёт образы из строк `FROM`. Имя прошлой ступени и `scratch`,
  пустую базу, он пропускает: их ни с какого склада не везут;
* `botWatchesDocker` разбирает YAML библиотекой и ищет
  `package-ecosystem: docker`. Искать эти слова в тексте файла нельзя:
  закомментированная строка выглядит так же.

Возьми из «Примера целиком» остальные файлы, верни на место `Dockerfile`,
собери ворота через `mvn verify` и спроси их про лавку, где базу
закрепили, а бота нет:

```bash
bash lavka.sh
cp Dockerfile target/lavka/
git -C target/lavka add Dockerfile
git -C target/lavka commit -q -m "Образ лавки"
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
красное · без файла .env — файл с паролями: .env
зелёное · без пометки WIP
красное · без маркеров конфликта — остался маркер конфликта: config/kassa.yml
красное · база закреплена и обновляется — обновлять базу некому: в .github/dependabot.yml нет docker
Итог: красное
```

Стоит у тебя правило из статьи 6 — покраснеет и оно: рядом
с `Dockerfile` нет `.dockerignore`. Возьми этот файл оттуда, он нужен
и лавке, и самой песочнице.

### Чего правило не увидит

Правило смотрит в файлы, а не в образ. Digest может быть годовалым,
а пул-реквесты бота — неделями висеть невлитыми, и ответ всё равно
зелёный. Не сверяет оно ни папку `directory`, ни образ, который позвали
строкой `COPY --from=…`.

Возраст пакетов знает только скан. Правило следит, чтобы было кому
обновлять, скан — чтобы обновили. Если выключить красный скан, о старом
не напомнит уже никто.

---

## Сломай сам

Начни с готовой песочницы и `Dockerfile` из «Примера целиком».

**1. Поменяй метку и забудь digest.** Так ошибаются, когда обновляют базу
руками:

```bash
sed -i.bak "s/3.25.0@/3.25.1@/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
…
```

В `Dockerfile` написано 3.25.1, внутри 3.25.0. Сборка прошла без единого
слова, и `BaseByDigest` тоже зелёное: пломба на месте. Docker верит
digest, а метка перед ним — подпись для человека.

**2. Смотри только привезённое.** В `check` замени `files(request)`
на `request.changedFiles()` и запусти `mvn verify`. Один образец из пяти
покраснеет, «Dockerfile не трогали, поменяли меню»:

```
expected: Verdict[color=RED, reason=не закреплена: alpine:3.25.0 (Dockerfile)]
 but was: Verdict[color=GREEN, reason=просмотрено баз: 0]
```

Остальные четыре привозят `Dockerfile` сами и разницы не заметят. Без
пятого образца правило молчало бы ровно там, где база стареет.

**3. Ищи бота по словам.** Пусть `botWatchesDocker` не разбирает файл,
а возвращает `yaml.contains("package-ecosystem: docker")`. Покраснеет
только образец «docker закомментирован»:

```
expected: Verdict[color=RED, reason=обновлять базу некому: в .github/dependabot.yml нет docker]
 but was: Verdict[color=GREEN, reason=просмотрено баз: 1]
```

Бота выключили решёткой, а слова в файле остались. Проверка по словам
поставила бы зелёное базе, которую никто не обновляет. Верни всё как было.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. В `Dockerfile` с первого дня есть `apk upgrade --no-cache`,
   исправление вышло, а пакет в образе старый. Почему?
2. Цену латте Docker заметил, а новый пакет — нет. Что он сравнивает
   у `COPY` и что у `RUN`?
3. Образ собран сегодня. Почему это ничего не говорит о пакетах и где
   посмотреть их возраст?
4. Чем `--no-cache-filter` дешевле `--no-cache`? Что будет, если
   ошибиться в имени ступени, и как это заметить?
5. Что обновит `--pull`, если база записана по digest? А если по метке?
6. Образ собрали без кеша, а скан всё ещё красный. Какие две причины
   остались и что чинит каждую?
7. В `FROM` поменяли digest, и вместе с базой обновился пакет. Почему
   хватило обычной сборки?
8. Зачем правилу `Dockerfile`, которого пул-реквест не касался? Чего
   о базе оно всё равно не узнает?

---

## Что дальше

Закреплённое обновляет бот, и каждое обновление — новый пул-реквест
у ворот. Отдельный вопрос — что именно он привозит и кто на это смотрит.

## Первоисточники

* [Docker: Build cache invalidation](https://docs.docker.com/build/cache/invalidation/) —
  что сравнивается у `RUN`, `COPY` и `ADD` и как заставить `RUN`
  выполниться заново;
* [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/) —
  что делают `--pull` и `--no-cache`, чем платят за digest и кто
  обновляет его на GitHub;
* [docker buildx build](https://docs.docker.com/reference/cli/docker/buildx/build/) —
  `--no-cache-filter` на нескольких ступенях и `--add-host`
  с `host-gateway`;
* [GitHub: Dependabot options reference](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference) —
  все настройки `dependabot.yml`.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.
Нужны JDK 25, Maven, git и запущенный Docker.

От статьи 2 без изменений остаются `pom.xml`, `check.yml`, `.gitignore`,
`lavka.sh`, `Rule`, `Request`, `Verdict`, `Git`, прежние правила и тесты
`TestRepo` и `GateTest`. Новые файлы — `BaseByDigest`, `Dockerfile`,
`menu.txt`, `sklad.sh` и `dependabot.yml`. В `Gate` и `ControlTest`
поменялось несколько строк.

```java
// src/main/java/example/vorota/BaseByDigest.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.yaml.snakeyaml.Yaml;

/** База образа закреплена по digest, и в репозитории названо, кто принесёт новую. */
public class BaseByDigest implements Rule {

    private static final String BOT = ".github/dependabot.yml";

    @Override
    public String name() {
        return "база закреплена и обновляется";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = files(request);
        List<String> loose = new ArrayList<>();
        int seen = 0;
        for (String file : files.stream().filter(BaseByDigest::isDockerfile).toList()) {
            for (String base : bases(request.text(file))) {
                seen++;
                if (!base.matches(".+@sha256:[0-9a-f]{64}")) {
                    loose.add(base + " (" + file + ")");
                }
            }
        }
        if (!loose.isEmpty()) {
            return Verdict.red("не закреплена: " + String.join(", ", loose));
        }
        if (seen > 0 && !(files.contains(BOT) && botWatchesDocker(request.text(BOT)))) {
            return Verdict.red("обновлять базу некому: в " + BOT + " нет docker");
        }
        return Verdict.green("просмотрено баз: " + seen);
    }

    /** Все файлы ветки, а не только привезённые: база стареет и там, где Dockerfile давно не трогали. */
    private static List<String> files(Request request) {
        String output = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(output.split("\0")).toList();
    }

    private static boolean isDockerfile(String file) {
        String name = file.substring(file.lastIndexOf('/') + 1);
        return name.equals("Dockerfile") || name.startsWith("Dockerfile.") || name.endsWith(".Dockerfile");
    }

    /** Что стоит в строках FROM. Прошлая ступень и scratch — не образы со склада. */
    private static List<String> bases(String dockerfile) {
        Set<String> stages = new HashSet<>(Set.of("scratch"));
        List<String> bases = new ArrayList<>();
        for (String line : dockerfile.lines().toList()) {
            String[] words = line.strip().split("\\s+");
            if (!words[0].equalsIgnoreCase("FROM")) {
                continue;
            }
            int image = words[1].startsWith("--") ? 2 : 1;
            if (!stages.contains(words[image])) {
                bases.add(words[image]);
            }
            if (words.length > image + 2) {
                stages.add(words[image + 2]);
            }
        }
        return bases;
    }

    private static boolean botWatchesDocker(String yaml) {
        Map<String, Object> settings = new Yaml().load(yaml);
        return settings.get("updates") instanceof List<?> updates
                && updates.stream().anyMatch(update ->
                        update instanceof Map<?, ?> bot && "docker".equals(bot.get("package-ecosystem")));
    }
}
```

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
            new BaseByDigest());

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

В `ControlTest` новые — константы `PINNED` и `BOT`, пять последних образцов
и метод `lastCommit`:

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

    private static final String PINNED = "FROM alpine:3.25.0@sha256:" + "0".repeat(64) + " AS zapusk\n";
    private static final String BOT = "updates:\n  - package-ecosystem: docker\n";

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

            new Sample("база закреплена и обновляется", "digest и бот",
                    lavka -> lavka.commit("Dockerfile", PINNED + "FROM zapusk\nFROM scratch\n")
                            .commit(".github/dependabot.yml", BOT).request("Образ", ""),
                    Verdict.green("просмотрено баз: 1")),
            new Sample("база закреплена и обновляется", "база по метке",
                    lavka -> lavka.commit("Dockerfile", "FROM alpine:3.25.0\n")
                            .commit(".github/dependabot.yml", BOT).request("Образ", ""),
                    Verdict.red("не закреплена: alpine:3.25.0 (Dockerfile)")),
            new Sample("база закреплена и обновляется", "digest есть, бота нет",
                    lavka -> lavka.commit("Dockerfile", PINNED).request("Образ", ""),
                    Verdict.red("обновлять базу некому: в .github/dependabot.yml нет docker")),
            new Sample("база закреплена и обновляется", "docker закомментирован",
                    lavka -> lavka.commit("Dockerfile", PINNED)
                            .commit(".github/dependabot.yml", BOT.replace("- ", "# - ")).request("Образ", ""),
                    Verdict.red("обновлять базу некому: в .github/dependabot.yml нет docker")),
            new Sample("база закреплена и обновляется", "Dockerfile не трогали, поменяли меню",
                    lavka -> lastCommit(lavka.commit("Dockerfile", "FROM alpine:3.25.0\n")
                            .commit("menu.txt", "латте 270\n").request("Латте 270", "")),
                    Verdict.red("не закреплена: alpine:3.25.0 (Dockerfile)")));

    /** Пул-реквест из одного последнего коммита: остальное уже лежит в main. */
    private static Request lastCommit(Request request) {
        return new Request(request.repo(), "work~1", "work", request.title(), request.description());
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

```yaml
# .github/dependabot.yml
version: 2
updates:
  - package-ecosystem: docker      # FROM: метка и digest базы
    directory: /
    schedule:
      interval: weekly             # число для примера, реши сам
  - package-ecosystem: maven       # pom.xml: библиотеки
    directory: /
    schedule:
      interval: weekly
```

```dockerfile
# Dockerfile
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS sborka
RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt

FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS zapusk
RUN wget -qO /paket.txt http://sklad:8765/paket.txt
COPY --from=sborka /biblioteka.txt /biblioteka.txt
COPY menu.txt /menu.txt
CMD ["cat", "/etc/alpine-release", "/paket.txt", "/biblioteka.txt"]
```

`menu.txt`:

```
латте 250
```

```bash
#!/usr/bin/env bash
# sklad.sh — кладёт на склад пакет и библиотеку одной версии: bash sklad.sh 1.0
set -euo pipefail

mkdir -p target/sklad
echo "пакет $1" >target/sklad/paket.txt                 # имя всегда одно
echo "библиотека $1" >"target/sklad/biblioteka-$1.txt"  # номер версии — в имени

echo "На складе: пакет $1, библиотека $1"
```
