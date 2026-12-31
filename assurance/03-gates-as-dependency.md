# Проверка — тоже зависимость: общий workflow по SHA, а не по метке

> «Проверка, которой можно верить» · статья 3 · читать минут 30
>
> **Для кого.** Одни и те же проверки нужны нескольким репозиториям,
> и ты решаешь, как их звать: веткой, меткой или по SHA. Чтобы повторить
> опыты, нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Как поставить одни ворота на много проектов; почему
> проект зовёт их по полному SHA, а не по метке; как до выпуска узнать,
> кого остановит новая версия и кому это чинить.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем следить за самими воротами

Вечером стража не пустила в кофейню телегу: среди мешков лежала связка
ключей. Утром та же телега с теми же мешками проехала. В кофейне за ночь
не меняли ничего. Поменялись ворота.

В коде **ворота** — программа, которая смотрит пул-реквест и отвечает
«зелёное» или «красное», а **лавка** — репозиторий проекта. Ветка `work`
в репозитории кофейни меняет цену латте и везёт забытый файл `.env`.
Вечером ворота ответили:

```
красное · без файла .env — файл с паролями: .env
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
Итог: красное
```

Утром их спросили ещё раз, о том же коммите:

```
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
Итог: зелёное
```

Правила про `.env` в ответе больше нет. Кофейня не держит ворота у себя:
она зовёт общие, городские, и в её настройках стоит «ворота, версия
`v1`». Ночью из городских ворот убрали одно правило. Оно мешало соседней
лавке, и его сняли «на день, потом вернём». А метку `v1` переставили
на новый коммит. Кофейню никто не предупредил, и сама она не заметит:
у зелёного редко читают, сколько в нём строк.

Библиотеку из `pom.xml` так не меняют. Она чужая, у неё есть версия,
и новую версию проект берёт сам, когда готов. Набор проверок — такая же
чужая программа. От неё зависит, вольют ли твою правку. Значит,
и обращаться с ней надо как с зависимостью: знать, какая версия стоит,
и самому решать, когда её менять.

Если нужен только ответ, метка или SHA, — зови по полному SHA, а чем
за это платят, скажет таблица в части 2. Здесь же весь путь. Сначала
поставим одни ворота на три лавки. Потом передвинем метку и увидим то,
что увидела кофейня. Потом посмотрим с другой стороны: ты хозяин ворот,
у тебя новое правило, и надо узнать, кого оно остановит, раньше, чем это
узнают лавки.

Воротами будет песочница `vorota`, теперь она живёт в своём репозитории.
Три лавки рядом создаст скрипт, и GitHub для опытов не нужен. Полные
файлы — в «Примере целиком», там же и строки `import`: в коротких кусках
их нет.

---

## Часть 1. Одни ворота на много лавок

### Копия у каждой лавки

Самое простое — скопировать `vorota` в каждый репозиторий. В первый день
это работает. Но вспомни статью 2: ворота отвечали «зелёное», когда
сравнивали `main` с самим собой, и это пришлось чинить. Теперь починку
надо перенести во все копии. В одной лавке про неё забудут. В другой правило
успели переделать под себя, и просто заменить файл уже нельзя. Через
полгода у всех «ворота», и у всех разные.

Поэтому правила держат в одном репозитории, а лавки их зовут. За это
тоже платят: одна неудачная правка достаётся сразу всем. Что с этим
делать — части 2–4.

### Workflow, который зовут

**Переиспользуемый workflow** (reusable workflow) — это workflow, который
запускает другой workflow. Похоже на метод: написан один раз, вызвать
можно откуда угодно. Обычный начинается с события, а у этого вместо
события — `workflow_call`. Лежит он в репозитории ворот:

```yaml
on:
  workflow_call:                                         # запустит тот, кто позовёт

jobs:
  gates:
    …
    steps:
      - name: Код лавки
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: lavka                                    # в папку lavka
          fetch-depth: 0
      - name: Ворота — тот коммит, который позвали
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: vorota                                   # в папку vorota, рядом
          repository: ${{ job.workflow_repository }}     # откуда этот workflow
          ref: ${{ job.workflow_sha }}                   # и какой это коммит
```

Дальше идут шаги из статьи 1: поставить JDK, собрать ворота, спросить
правила.

* первому `checkout` не сказано, что скачивать, и он берёт код лавки.
  Внутри вызванного workflow весь контекст `github` относится к той
  лавке, которая позвала. Ветка, заголовок и описание тоже её;
* а вот правила лежат в репозитории ворот, и за ними нужен второй
  `checkout`. `job.workflow_repository` и `job.workflow_sha` подставляет
  GitHub: из какого репозитория взят работающий workflow и на каком
  коммите.

⚠️ Вместо второй строки рука тянется написать `ref: main`. Тогда лавка
закрепит у себя только файл workflow, а сами правила будут каждый раз
приезжать свежие. Всё, что ниже сказано про SHA, перестанет работать,
и заметить это из лавки нельзя.

### Лавка зовёт одной строкой

В лавке от прежнего `check.yml` остаётся немного:

```yaml
jobs:
  gates:
    uses: gorod/vorota/.github/workflows/gates.yml@v1    # чей, какой файл, какая версия
```

`uses` здесь стоит у задачи, а не у шага. Ни `runs-on`, ни шагов у такой
задачи нет: всё это написано в воротах. До `@` — владелец, репозиторий
и путь к файлу. После `@` — **ссылка**: ветка, метка или SHA коммита.
Весь остаток статьи — про неё.

На настоящем GitHub спотыкаются в двух местах. Оба — по документации:
на своём компьютере их не увидеть.

* у проверки меняется имя. Было `gates`, стало `gates / gates`: задача
  лавки, косая черта, задача ворот. В наборе правил ветки имя надо
  поправить, иначе GitHub будет ждать прежнюю проверку, а она больше
  не придёт;
* закрытый репозиторий ворот надо открыть для вызова: Settings →
  Actions → General → Access. И второму `checkout` понадобится свой токен:
  тот, что GitHub выдаёт на прогон, читает только репозиторий лавки.
  В примере ворота открытые. Какие права нужны проверке, рассказывает
  [статья 4](https://hammerhall.io/ledger/assurance/4-token-rights).

### GitHub на своём компьютере

Для опытов хватит двух скриптов. `gorod.sh` создаёт в `target/gorod` три
лавки — кофейню, пекарню и книжную. Каждая — свой репозиторий,
и в каждом `check.yml` зовёт ворота. Что поставить после `@`, решает
аргумент скрипта.

`pozovi.sh` делает за GitHub его часть работы:

```bash
call=$(git -C "$1" show "$3:.github/workflows/check.yml" | grep 'uses: gorod/vorota/' || true)
ref=${call##*@}                                          # то, что после @
…
git clone -q . "$tmp/vorota"                             # ворота — заново на каждый прогон
git -C "$tmp/vorota" switch -q --detach "$ref"           # тот коммит, на который указывает ссылка
…
(cd "$tmp/vorota" && mvn -q compile)
java -cp "$tmp/vorota/target/classes:$tmp/vorota/target/lib/*" example.vorota.Gate "$1" "$2" "$3"
```

Он читает строку `uses` в той ветке, которую вливают, достаёт названный
коммит ворот, собирает его и спрашивает правила. На Windows в `java -cp`
вместо двоеточия нужна точка с запятой.

---

## Часть 2. Что стоит после `@`

### Метку передвинули

Возьми песочницу после статьи 2, положи в неё `gates.yml` и оба скрипта.
Остальное пока не трогай. Закоммить это, поставь метку, открой лавки
и спроси ворота о кофейне:

```bash
git init -q -b main
git add .
git commit -q -m "Ворота города"
git tag v1
bash gorod.sh v1
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
bash pozovi.sh target/gorod/kofejnya main work
```

Выйдет красное из начала статьи, а над ним — какой коммит ворот отвечал.
SHA у тебя будут другие:

```
Ворота @v1, коммит 58e8218
```

Теперь ты — хозяин ворот, который спешит. Убери `new NoEnvFile()`
из `Gate.RULES`, закоммить и переставь метку:

```bash
git commit -q -am "Убрали на день правило про .env"
git tag -f v1
bash pozovi.sh target/gorod/kofejnya main work
```

```
Updated tag 'v1' (was 58e8218)
Ворота @v1, коммит 450eaaf
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
Итог: зелёное
```

В репозитории кофейни по-прежнему два коммита, оба старые. Пароль
проходит. Искать причину в кофейне бесполезно: в её истории следа
не осталось.

⚠️ Сбивает и своя копия ворот, скачанная раньше. Раннер берёт ворота
заново на каждый прогон и видит метку на новом месте. А обычный
`git fetch` метку, которая у тебя уже есть, не трогает, и `git log v1`
покажет старый коммит, где правило на месте.

Злой умысел для этого не нужен. **Метка** (tag) — имя, которое указывает
на коммит, и `git tag -f` переставляет его одной командой. Документация
GitHub сама советует авторам действий двигать `v1` на каждую новую
версию `1.x`: пользователи получают исправления, ничего не делая. Здесь
они получили дыру — тем же путём.

💡 В настройках репозитория GitHub можно включить неизменяемые выпуски
(immutable releases): пока выпуск есть, его метку не передвинуть
и не удалить. Но включает это хозяин ворот, и по строке `uses` лавка
не узнает, включил ли.

### По полному SHA

**SHA** — номер коммита, 40 знаков. Git считает его из содержимого: файлов,
автора, даты, прошлого коммита. Поменяется хоть одна буква — получится
другой коммит с другим номером. Поэтому переставить SHA на другое
содержимое нельзя.

Открой лавки заново, на этот раз с SHA прежних ворот. Метка `v1` всё ещё
показывает на новые:

```bash
bash gorod.sh "$(git rev-parse HEAD~1)"
bash pozovi.sh target/gorod/kofejnya main work
```

```
Ворота @58e82189ca3ff6fc191cdc29ffe37341087e4f2e, коммит 58e8218
красное · без файла .env — файл с паролями: .env
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
Итог: красное
```

В воротах с тех пор ничего не чинили, а кофейня защищена, как вечером.
Верни в ворота правило, а метку поставь на место:

```bash
git revert --no-edit HEAD
git tag -f v1
```

SHA пишут целиком. Локальный git поймёт и семь знаков, а GitHub
требует все сорок.

### Кто решает, когда обновить

| после `@` | когда у лавки меняются проверки | чем платишь |
|---|---|---|
| ветка `main` | с каждым коммитом ворот | недоделанное сразу у всех |
| метка `v1` | когда её переставят | исправления приходят сами, ослабленные правила — тоже |
| полный SHA | когда лавка поменяет строку | обновляться надо самому |

🔑 По метке решает хозяин ворот, сразу за всех. По SHA решает каждая
лавка за себя.

Цена у SHA настоящая. В воротах нашли ошибку и исправили, а лавка живёт
со старыми, пока в ней не поменяют строку. Напоминать может бот
обновлений: Dependabot, например, обновляет и вызовы чужих workflow.
Но пул-реквест бота тоже кто-то должен влить. Лавка, в которую годами
никто не заходит, останется со старыми воротами. Поэтому хозяину ворот
нужен список: какая лавка что пишет после `@`. Если ворота и все проекты
ведёт один человек и он готов чинить всё сразу, ему хватит и метки.

Строку меняют пул-реквестом, а не коммитом в `main`, и вот почему.
По документации GitHub для события `pull_request` берёт workflow
из пробного слияния, то есть уже с новой строкой. Так же делает
и `pozovi.sh`. Выходит, что новые ворота первым делом проверяют тот самый
пул-реквест, который их привёз. Если они не подошли, красным будет он
один. Остальные ветки лавки живут со старыми воротами и ничего
не заметят.

🔴 Строку вызова может поменять и автор пул-реквеста. Правку
в `.github/workflows` обязательно читает человек (статья 1).

### Ещё о ссылке

⚠️ С меткой повтор прогона зависит от кнопки. По документации GitHub,
«Re-run all jobs» берёт ворота оттуда, куда метка указывает сейчас,
а «Re-run failed jobs» — тот коммит, что был в первый раз. Один
и тот же прогон может ответить по-разному. С SHA разницы нет.

💡 У действий, которые зовут в шагах, есть ещё lock-файл GitHub: в нём
записан коммит каждого. Вызов чужого workflow он не закрепляет,
и документация велит писать здесь полный SHA.

---

## Часть 3. Репетиция перед выпуском

### Новое правило: вызовы по SHA

Хозяин ворот сделал вывод: пусть лавки зовут чужие workflow только
по полному SHA, и пусть за этим следит правило. Класс `GatesByCommit`
собирает все вызовы и ищет те, где после `@` не 40 знаков SHA:

```java
public Verdict check(Request request) {
    List<String> calls = new ArrayList<>();
    for (String file : workflows(request)) {                         // все workflow лавки
        calls.addAll(calls(request.text(file)));                     // кого зовут из этого
    }
    List<String> found = calls.stream().filter(call -> !call.matches(FULL_SHA)).toList();
    if (found.isEmpty()) {
        return Verdict.green("просмотрено вызовов: " + calls.size());
    }
    return Verdict.red("после @ не полный SHA: " + String.join(", ", found));
}
```

Правило смотрит не правку, а всю ветку. Вызов по метке мог появиться год
назад, и сегодняшний пул-реквест его не трогал. Опасен он всё равно
сегодня. Поэтому список файлов даёт не `git diff`, а `git ls-tree`: он
печатает, что лежит в папке на этом коммите.

У такого взгляда есть цена. В первый день покраснеют пул-реквесты людей,
которые этих строк не писали и не трогали. Поэтому старые нарушения
сначала чинят отдельным пул-реквестом, а правило включают следом.

```java
// фрагмент: первый вариант двух методов
private static List<String> workflows(Request request) {
    String output = Git.run(request.repo(),
            "ls-tree", "-r", "-z", "--name-only", request.head(), ".github/workflows/");
    return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
}

private static List<String> calls(String text) {
    Map<String, Map<String, Map<String, Object>>> workflow = new Yaml().load(text);
    Map<String, Map<String, Object>> jobs = workflow.get("jobs");    // имя задачи → её поля
    return jobs.values().stream()
            .filter(job -> job.containsKey("uses"))                  // задача зовёт чужой workflow
            .map(job -> job.get("uses").toString())
            .toList();
}
```

YAML читает SnakeYAML (статья 2). Искать `uses:` регулярным выражением
было бы короче, но `uses` бывает и у шагов: там зовут действия, а правилу
нужны только задачи. Разобранный файл прямо говорит, где чьё поле. Длинный
тип слева и есть устройство файла: раздел `jobs`, в нём имя задачи,
в ней поля.

Возьми из «Примера целиком» остальные файлы. Там правило уже
исправленное. Чтобы получить первый вариант, верни в `ls-tree` флаг
`"-r"` после `"ls-tree"` и убери строку со `startsWith`. В `ControlTest`
удали два последних образца, а у того, что остался последним, поставь
в конце `)));` вместо `)),`. Останутся три: полный SHA — зелёное, метка
и короткий SHA — красное.

Запусти `mvn verify`. Всё зелёное: на хорошем образце и на двух плохих
правило ответило, как обещало.

### Почему зелёных тестов мало

Образцы придумал автор правила, и в них только то, до чего он додумался.
В лавках лежит и другое.

Можно выпустить правило и посмотреть. Раз лавки зовут по SHA, чужие
пул-реквесты не встанут, покраснеет только тот, что привезёт новые
ворота. Но в каждой лавке это случится в свой день, и каждая придёт
к тебе с одним вопросом: чинить ей или тебе? А если ошиблись ворота,
понадобится ещё одна версия, и те, кто успел перейти, переходят заново.

**Репетиция** отвечает раньше. Старым и новым воротам задают один и тот
же вопрос о копии проекта и смотрят, где ответы разошлись. Сам проект
при этом не меняется.

### Репетиция на копиях

О чём спросить? О самой безобидной правке: в лавку добавили файл с одним
словом «привет». Старые ворота её пропустят. Если новые остановят, дело
не в правке, а в том, что лежит в лавке давно.

Скрипт `repeticiya.sh` собирает обе версии ворот и обходит лавки. Главное
в нём — вот это:

```bash
git clone -q --branch main "$shop" "$tmp/lavka"          # копия лавки
…
echo "привет" >"$tmp/lavka/privet.txt"                   # самая безобидная правка
…
ask starye >"$tmp/bylo"
ask novye >"$tmp/stalo"
grep -Fxv -f "$tmp/bylo" "$tmp/stalo" >"$tmp/raznica" || true
```

* `ask` запускает ворота одной версии и печатает их ответ;
* `grep -Fxv -f` оставляет от второго файла строки, которых не было
  в первом. Старые правила отвечают одинаково и в отчёт не попадают;
* `|| true` здесь честный: у `grep` код 1 значит «разницы нет», а судит
  скрипт не по коду, а по тому, что оказалось в файле.

Закоммить ворота, открой лавки заново и запусти. Лавки уже зовут ворота
по SHA старой версии, а она стоит под меткой `v1`:

```bash
git add .
git commit -q -m "Правило: вызовы по SHA"
bash gorod.sh "$(git rev-parse v1)"
bash repeticiya.sh v1 main target/gorod/*
```

```
Старые ворота: c6e3d5b, новые: 6e19e85

knigi
не проверено · вызовы по SHA — Cannot invoke "java.util.Map.values()" because "jobs" is null

kofejnya
красное · вызовы по SHA — после @ не полный SHA: ./.github/workflows/build.yml

pekarnya
красное · вызовы по SHA — после @ не полный SHA: gorod/dostavka/.github/workflows/deploy.yml@main

Новые ворота остановят лавок: 3 из 3
```

Свои тесты зелёные, а «привет» не проехал бы ни в одну лавку. Код выхода
у скрипта — 1: с такими воротами выпускаться рано.

---

## Часть 4. Верная находка или ложная тревога

### Одно правило, три разных ответа

Проще всего сейчас написать всем трём: «почините у себя». Но сначала
прочти каждую причину и спроси: правда ли это?

**Пекарня.** Доставку она выкладывает чужим workflow `gorod/dostavka`
и зовёт его по ветке `main`. Открой `deploy.yml`, и строка там есть. Это
**верная находка**: правило сказало правду, поправить строку должна
пекарня.

**Кофейня.** Её обвиняют из-за `./.github/workflows/build.yml`. Этот файл
лежит в самой кофейне. Свой workflow зовут по пути, без `@`,
и по документации GitHub он берётся из того же коммита, что и вызвавший.
SHA здесь написать некуда. Причина неверна, это **ложная тревога**
(статья 1).

**Книжная.** `jobs is null` — это не о книжной, а о внутренностях самого
правила. Оно упало, и `Gate.ask` ответил «не проверено»
(статья 1). Смотрим, на чём: в `.github/workflows/nightly` у книжной
лежит список полок, обычный YAML без всяких задач. GitHub ищет workflow
только в самой папке, без подпапок, а правило с флагом `-r` заглянуло
и туда. Тоже ложная тревога.

| | верная находка | ложная тревога |
|---|---|---|
| что в причине | правда: такая строка в лавке есть | неправда, или правило само упало |
| кому чинить | лавке, вместе со сменой ссылки на ворота | хозяину ворот, до выпуска |
| что останется | исправленная строка | образец в `ControlTest` |

⚠️ «Красное сразу у многих» ещё не значит, что виноваты ворота. Лавки
часто начинают с одной и той же заготовки и носят в себе одну и ту же
ошибку. Решает только сверка причины с проектом.

### Чиним ворота, а не лавки

Обе ложные тревоги чинятся в `GatesByCommit`. Из `ls-tree` уходит `-r`:
без него git показывает только саму папку, как и GitHub. А вызовы своих
файлов отсеивает новая строка:

```java
return jobs.values().stream()
        .filter(job -> job.containsKey("uses"))
        .map(job -> job.get("uses").toString())
        .filter(call -> !call.startsWith("./") && !call.startsWith("$/"))   // свой файл, тот же коммит
        .toList();
```

`$/` — второй способ позвать свой workflow, на GitHub он значит то же,
что `./`.

Поправить правило мало. Следующий автор его «упростит», и всё вернётся.
Каждую ложную тревогу записывают образцом в `ControlTest`, и дальше её
помнит `mvn verify`:

```java
new Sample("вызовы по SHA", "свой workflow рядом",
        lavka -> lavka.commit(".github/workflows/check.yml",
                        call("./.github/workflows/build.yml"))
                .request("Сборка", ""),
        Verdict.green("просмотрено вызовов: 0")),
new Sample("вызовы по SHA", "не workflow, а список в подпапке",
        lavka -> lavka.commit(".github/workflows/nightly/shelves.yml", "shelves: [проза]\n")
                .request("Полки", ""),
        Verdict.green("просмотрено вызовов: 0")));
```

Верни `GatesByCommit` и `ControlTest` из «Примера целиком», собери,
закоммить и повтори репетицию:

```bash
mvn verify
git commit -q -am "Свои workflow и подпапки — не нарушение"
bash repeticiya.sh v1 main target/gorod/*
```

```
…
knigi
зелёное · вызовы по SHA — просмотрено вызовов: 1

kofejnya
зелёное · вызовы по SHA — просмотрено вызовов: 1

pekarnya
красное · вызовы по SHA — после @ не полный SHA: gorod/dostavka/.github/workflows/deploy.yml@main

Новые ворота остановят лавок: 1 из 3
```

Осталась одна находка, и она верная.

### Выпуск и переход

Ждать пекарню не нужно. Выпуск — это новая метка `v2` на том коммите,
который репетировали, чтобы людям было на что сослаться. А `v1` остаётся,
где была, поэтому у лавок от выпуска не меняется ничего. Дальше каждая
открывает свой пул-реквест, когда ей удобно. У кофейни и книжной в нём
одна строка. У пекарни — две: ссылка на ворота и SHA вместо `main`
у доставки.

У репетиции есть граница. Она спрашивает правила и не видит того, что
вокруг них: прав токена, имени обязательной проверки, самого раннера.
Поменялся `gates.yml` — такое покажет только настоящий прогон на GitHub.

Платишь за неё временем: на каждый выпуск надо обойти все проекты
и разобрать каждую строку. Пока проектов два, можно открыть оба
и посмотреть глазами. Репетиция окупается, когда хозяин ворот уже
не помнит, что лежит в каждом репозитории.

---

## Сломай сам

Начни с готовой песочницы: правило исправлено, всё закоммичено. После
каждой поломки верни всё как было.

**1. Поставь `main` вместо SHA.** Потом удали в `NoEnvFile` точку
с запятой после `return "без файла .env"` и закоммить: в воротах
недописанная правка.

```bash
bash gorod.sh main
git commit -q -am "Допишу завтра"
bash pozovi.sh target/gorod/kofejnya main work
```

```
Ворота @main, коммит f27a8e4
[ERROR] COMPILATION ERROR : 
[ERROR] …/src/main/java/example/vorota/NoEnvFile.java:[11,32] ';' expected
…
```

Код выхода — 1, для GitHub это красное. Но в выводе нет ни одного
правила и нет строки «Итог»: ворота не собрались. По ветке `main` встали
бы все лавки сразу, по SHA — ни одна. Убери коммит:
`git reset --hard HEAD~1`.

**2. Сравни ворота с самими собой.** Удали в `repeticiya.sh` проверку
`if [ "$old" = "$new" ]`, от `if` до `fi`, и перепутай версии:

```bash
bash repeticiya.sh v1 v1 target/gorod/*
```

```
Старые ворота: c6e3d5b, новые: c6e3d5b

knigi

kofejnya

pekarnya

Новые ворота остановят лавок: 0 из 3
```

Код выхода — 0. Ноль здесь значит «разницы нет», а читается как «можно
выпускать». Это та же ловушка, что `main` против `main` в статье 2. Пока
проверка на месте, скрипт отвечает «не проверено» и выходит с кодом 2.

**3. Ослабь само правило.** В `FULL_SHA` поменяй `{40}` на `+`, «любое
число знаков», и запусти `mvn verify`:

```
expected: Verdict[color=RED, reason=после @ не полный SHA: gorod/vorota/.github/workflows/gates.yml@9999999]
 but was: Verdict[color=GREEN, reason=просмотрено вызовов: 1]
```

Покраснел один образец, короткий SHA. Метка `v1` промолчала: `v` —
не цифра из SHA, и ослабленное правило её всё ещё ловит. Одного плохого
образца здесь было бы мало.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Кофейня не меняла ни строки, а ответ ворот стал другим. Что произошло
   и почему в истории кофейни этого не найти?
2. Почему метку переставить можно, а SHA — нет?
3. Лавка зовёт ворота по полному SHA, а в `gates.yml` у второго
   `checkout` написано `ref: main`. Что из этого выйдет?
4. Чем платит лавка, которая зовёт ворота по SHA? Кому хватит метки?
5. Почему ссылку на ворота меняют пул-реквестом? Кто проверит этот
   пул-реквест, старые ворота или новые?
6. У ворот зелёные тесты. Зачем ещё и репетиция?
7. Почему на репетиции спрашивают о самой безобидной правке, а не
   о настоящей?
8. Новые ворота остановили две лавки. Как узнать, где находка верная,
   а где тревога ложная? Почему нельзя судить по числу красных?

---

## Что дальше

[Статья 4 «Сколько прав нужно проверке»](https://hammerhall.io/ledger/assurance/4-token-rights): ворота
запускаются в чужом репозитории с токеном этого репозитория. Что им
можно, что нет и как выглядит проверка, которой прав не хватило.

## Первоисточники

* [GitHub: Reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows) —
  `workflow_call`, как записать вызов и что бывает после `@`;
* [GitHub: Reusing workflow configurations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations) —
  доступ к закрытым репозиториям, чей контекст `github` внутри вызова,
  что берёт повторный прогон;
* [GitHub: Contexts, `job`](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#job-context) —
  `job.workflow_sha` и пример, как workflow скачивает свой же
  репозиторий;
* [GitHub: Workflow dependency lockfiles](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles) —
  что закрепляет lock-файл и почему вызов workflow в него не входит;
* [GitHub: Using immutable releases and tags](https://docs.github.com/en/actions/how-tos/create-and-publish-actions/using-immutable-releases-and-tags-to-manage-your-actions-releases) —
  когда метку двигают намеренно и как это запретить;
* [Git: git-tag](https://git-scm.com/docs/git-tag) —
  `-f` и раздел «On Re-tagging»: почему у других метка останется старой.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.
Нужны JDK 25, Maven и git.

Без изменений остаются `pom.xml`, `check.yml`, `Rule`, `Request`,
`Verdict`, `Git`, `NoEnvFile`, `NoWipMark`, `NoConflictMarkers`,
`TestRepo`, `GateTest`, `lavka.sh` и `.gitignore`. Новые файлы —
`gates.yml`, `gorod.sh`, `pozovi.sh`, `repeticiya.sh` и `GatesByCommit`.

Ворота для чужих репозиториев:

```yaml
# .github/workflows/gates.yml
name: gates

on:
  workflow_call:

permissions:
  contents: read

jobs:
  gates:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - name: Код лавки
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: lavka
          fetch-depth: 0
      - name: Ворота — тот коммит, который позвали
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: vorota
          repository: ${{ job.workflow_repository }}
          ref: ${{ job.workflow_sha }}
      - uses: actions/setup-java@d1374f8ac74474200d16ef8ecee22c7ae7a51880   # v6.3.0
        with:
          distribution: temurin
          java-version: "25"
      - name: Собрать ворота
        working-directory: vorota
        run: mvn -B -ntp compile
      - name: Спросить правила
        env:
          BASE: origin/${{ github.base_ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
        run: java -cp "vorota/target/classes:vorota/target/lib/*" example.vorota.Gate lavka "$BASE" HEAD
```

```java
// src/main/java/example/vorota/GatesByCommit.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

import org.yaml.snakeyaml.Yaml;

/** Чужой workflow зовут по полному SHA: он всегда ведёт к одному коду. */
public class GatesByCommit implements Rule {

    private static final String FULL_SHA = ".+@[0-9a-f]{40}";

    @Override
    public String name() {
        return "вызовы по SHA";
    }

    @Override
    public Verdict check(Request request) {
        List<String> calls = new ArrayList<>();
        for (String file : workflows(request)) {
            calls.addAll(calls(request.text(file)));
        }
        List<String> found = calls.stream().filter(call -> !call.matches(FULL_SHA)).toList();
        if (found.isEmpty()) {
            return Verdict.green("просмотрено вызовов: " + calls.size());
        }
        return Verdict.red("после @ не полный SHA: " + String.join(", ", found));
    }

    /** Workflow, которые увидит GitHub: файлы YAML прямо в .github/workflows, без подпапок. */
    private static List<String> workflows(Request request) {
        String output = Git.run(request.repo(),
                "ls-tree", "-z", "--name-only", request.head(), ".github/workflows/");
        return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
    }

    /** Кого зовут задачи этого workflow. Свой файл, ./ или $/, GitHub берёт из того же коммита. */
    private static List<String> calls(String text) {
        Map<String, Map<String, Map<String, Object>>> workflow = new Yaml().load(text);
        Map<String, Map<String, Object>> jobs = workflow.get("jobs");
        return jobs.values().stream()
                .filter(job -> job.containsKey("uses"))
                .map(job -> job.get("uses").toString())
                .filter(call -> !call.startsWith("./") && !call.startsWith("$/"))
                .toList();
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
            new GatesByCommit());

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

В `ControlTest` добавились пять образцов и метод `call`:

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

    private static final String GATES = "gorod/vorota/.github/workflows/gates.yml@";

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

            new Sample("вызовы по SHA", "полный SHA",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "9".repeat(40)))
                            .request("Ворота", ""),
                    Verdict.green("просмотрено вызовов: 1")),
            new Sample("вызовы по SHA", "метка",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "v1"))
                            .request("Ворота", ""),
                    Verdict.red("после @ не полный SHA: " + GATES + "v1")),
            new Sample("вызовы по SHA", "короткий SHA",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "9999999"))
                            .request("Ворота", ""),
                    Verdict.red("после @ не полный SHA: " + GATES + "9999999")),
            new Sample("вызовы по SHA", "свой workflow рядом",
                    lavka -> lavka.commit(".github/workflows/check.yml",
                                    call("./.github/workflows/build.yml"))
                            .request("Сборка", ""),
                    Verdict.green("просмотрено вызовов: 0")),
            new Sample("вызовы по SHA", "не workflow, а список в подпапке",
                    lavka -> lavka.commit(".github/workflows/nightly/shelves.yml", "shelves: [проза]\n")
                            .request("Полки", ""),
                    Verdict.green("просмотрено вызовов: 0")));

    /** Workflow с одной задачей, которая зовёт другой workflow. */
    private static String call(String uses) {
        return "jobs:\n  gates:\n    uses: " + uses + "\n";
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

Город из трёх лавок:

```bash
#!/usr/bin/env bash
# gorod.sh — собирает target/gorod: три лавки. Что написать в них после @ — первый аргумент, без него — v1
set -euo pipefail

ref=${1:-v1}
city=$PWD/target/gorod
rm -rf "$city"

# Новая лавка: репозиторий, где check.yml зовёт ворота. Дальше команды идут в её папке
lavka() {
    mkdir -p "$city/$1/.github/workflows"
    cd "$city/$1"
    git init -q -b main
    git config user.name "Курьер"
    git config user.email "kurer@example.invalid"
    git config commit.gpgsign false
    cat >.github/workflows/check.yml <<YML
name: check

on:
  pull_request:
    types: [opened, synchronize, reopened, edited]

permissions:
  contents: read

jobs:
  gates:
    uses: gorod/vorota/.github/workflows/gates.yml@$ref
YML
}

commit() {
    git add -f .
    git commit -q -m "$1"
}

# Кофейня: сборка вынесена в свой workflow, он лежит рядом. В ветке work — новая цена и забытый .env
lavka kofejnya
cat >>.github/workflows/check.yml <<'YML'
  build:
    uses: ./.github/workflows/build.yml
YML
cat >.github/workflows/build.yml <<'YML'
name: build

on:
  workflow_call:

jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
      - run: mvn -B -ntp verify
YML
echo "латте 250" >menu.txt
commit "Кофейня открылась"
git switch -q -c work
echo "латте 270" >menu.txt
echo "DB_PASSWORD=primer" >.env
commit "Латте 270"

# Пекарня: доставку выкладывает ещё один общий workflow города, и зовут его по ветке main
lavka pekarnya
cat >.github/workflows/deploy.yml <<'YML'
name: deploy

on:
  push:
    branches: [main]

jobs:
  deploy:
    uses: gorod/dostavka/.github/workflows/deploy.yml@main
YML
commit "Пекарня открылась"

# Книжная: в подпапке лежит список полок для ночной сверки, это не workflow
lavka knigi
mkdir .github/workflows/nightly
echo "shelves: [проза, стихи]" >.github/workflows/nightly/shelves.yml
commit "Книжная открылась"

echo "Готово: target/gorod, ворота зовут по $ref"
```

```bash
#!/usr/bin/env bash
# pozovi.sh — вместо GitHub: читает в лавке, какие ворота позвать, берёт этот коммит, собирает и спрашивает
# Запуск из папки ворот: bash pozovi.sh <лавка> <куда вливают> <что вливают>
set -euo pipefail

call=$(git -C "$1" show "$3:.github/workflows/check.yml" | grep 'uses: gorod/vorota/' || true)
ref=${call##*@}
ref=${ref%% *}
if [ -z "$ref" ]; then
    echo "не проверено — лавка не зовёт ворота" >&2
    exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone -q . "$tmp/vorota"
git -C "$tmp/vorota" switch -q --detach "$ref"
echo "Ворота @$ref, коммит $(git -C "$tmp/vorota" rev-parse --short HEAD)"

(cd "$tmp/vorota" && mvn -q compile)
java -cp "$tmp/vorota/target/classes:$tmp/vorota/target/lib/*" example.vorota.Gate "$1" "$2" "$3"
```

Репетиция — что новые ворота скажут иначе, чем старые:

```bash
#!/usr/bin/env bash
# repeticiya.sh — что новые ворота скажут иначе, чем старые: bash repeticiya.sh <старые> <новые> <лавка>…
# Лавки не меняет: спрашивает о копиях.
# Код 0 — никого не остановят, 1 — кого-то остановят, 2 — сравнивать нечего
set -euo pipefail

old=$(git rev-parse --short "$1^{commit}")
new=$(git rev-parse --short "$2^{commit}")
shift 2
if [ "$old" = "$new" ]; then
    echo "не проверено — обе версии ворот это $old"
    exit 2
fi
echo "Старые ворота: $old, новые: $new"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Собрать одну версию ворот в своей папке
build() {
    git clone -q . "$tmp/$1"
    git -C "$tmp/$1" switch -q --detach "$2"
    (cd "$tmp/$1" && mvn -q compile)
}
build starye "$old"
build novye "$new"

# Ответы одной версии о копии лавки, без строки «Итог»
ask() {
    java -cp "$tmp/$1/target/classes:$tmp/$1/target/lib/*" example.vorota.Gate "$tmp/lavka" main repeticiya \
        | grep -v '^Итог' || true
}

export PR_TITLE="Репетиция" PR_DESCRIPTION=""
stopped=0
for shop in "$@"; do
    echo
    basename "$shop"
    rm -rf "$tmp/lavka"
    git clone -q --branch main "$shop" "$tmp/lavka"
    git -C "$tmp/lavka" switch -q -c repeticiya
    echo "привет" >"$tmp/lavka/privet.txt"
    git -C "$tmp/lavka" add privet.txt
    git -C "$tmp/lavka" -c user.name="Репетиция" -c user.email="repeticiya@example.invalid" \
        commit -q -m "Привет"
    ask starye >"$tmp/bylo"
    ask novye >"$tmp/stalo"
    grep -Fxv -f "$tmp/bylo" "$tmp/stalo" >"$tmp/raznica" || true
    cat "$tmp/raznica"
    if grep -qE '^(красное|не проверено)' "$tmp/raznica"; then
        stopped=$((stopped + 1))
    fi
done

echo
echo "Новые ворота остановят лавок: $stopped из $#"
[ "$stopped" -eq 0 ]
```
