# Сначала проверка, потом слияние: обязательная проверка на GitHub

> «Проверка, которой можно верить» · статья 1 · читать минут 25
>
> **Для кого.** Ты пишешь на Java и открываешь пул-реквесты на GitHub.
> Зелёную галочку и красный крестик под ними видел, а свой workflow мог
> и не писать.
>
> **Что будет.** Почему красный крестик сам по себе не мешает влить
> пул-реквест и какая настройка это меняет. Как написать ворота —
> программу, которая смотрит пул-реквест, говорит «красное» и называет
> причину. И когда GitHub считает пройденной проверку, которой не было.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем проверять до слияния

Город, где стоит кофейня «Наковальня», живёт привозом: зерно, посуда,
вывески. Однажды вечером среди мешков в город въехала связка ключей
от чужого склада. Хватились утром. За ночь её видели все, кто разгружал
телегу, и менять пришлось замки.

С кодом то же. Разработчик кофейни поднял цену латте и закоммитил вместе
с ней `.env`, файл с паролем от базы. Ревьюер смотрел на цену.
Пул-реквест влили, а утром файл заметили и удалили следующим коммитом.
В папке его больше нет, но git помнит и прошлый коммит:

```bash
git show HEAD~1:.env
```

```
DB_PASSWORD=primer
```

Удаление добавило в историю ещё один коммит, а прежний остался на месте.
Он уже у всех, кто сделал `git pull`. Поэтому пароль меняют: документация
GitHub советует начинать с этого, а не с чистки истории.

Останься пул-реквест за воротами, автор убрал бы файл из своей ветки,
и в `main` его никогда бы не было.

🔑 Плохое дешевле не впустить, чем искать внутри. Поэтому проверка стоит
до слияния.

Если тебя привёл сюда красный крестик, который не помешал влить, причина
обычно одна: проверка не была обязательной. Включают это в настройках ветки,
в части 3 — по шагам.

🔴 С паролями ворота помогают наполовину. Ветка пул-реквеста уже лежит
на GitHub, и пароль из неё тоже меняют. Зато он не попал в `main`: его
не скачают остальные, и он не уедет в сборку.

Пример серии — песочница `vorota`, маленький проект Maven на Java 25.
Правила в нём — обычные классы, Spring в коде нет. Лавка для опытов —
маленький git-репозиторий с ветками `main` и `work`, его создаёт скрипт
`lavka.sh`. Всё это лежит в «Примере целиком» в конце статьи, там же
и строки `import`: в коротких кусках их нет.

---

## Часть 1. Правило — это класс

### Почему не одной строкой

Первая мысль — обойтись парой строк на bash. Спросить у git, какие файлы
изменились, и поискать среди них `.env`:

```bash
if git diff --name-only main...work | grep -q '\.env$'; then
    echo "красное: файл .env"
    exit 1
fi
```

`main...work` с тремя точками — что сделала ветка `work` с тех пор, как
отошла от `main`. `grep` ищет имена, которые кончаются на `.env`.

`exit 1` завершает скрипт с **кодом выхода** 1. Код выхода — число,
которое программа отдаёт системе в конце работы: ноль значит «всё
в порядке», любое другое — «нет». По нему судит и GitHub: шаг сборки,
который вышел не с нулём, красный.

Дадим этим строкам шесть пул-реквестов:

| что привезли | ответ | а нужно |
|---|---|---|
| `.env` | красное | красное |
| `prod.env` | красное | красное |
| `.env.example`: имена переменных без значений | зелёное | зелёное |
| `.env.local`: те же пароли, но для своей машины | зелёное | **красное** |
| `.env` в папке `настройки` | зелёное | **красное** |
| `.env`, но ветки `main` рядом нет | зелёное | **«не смог посмотреть»** |

С `.env.local` понятно: забыли имя. Папка `настройки` хитрее. Git берёт
имя с русскими буквами в кавычки, оно кончается уже не на `.env`,
а на `.env"`, и `grep` проходит мимо.

Последняя строка хуже всех. Git не нашёл ветку и вышел с ошибкой. `grep`
получил пустой список, ничего в нём не нашёл, и проверка ответила
«можно». Ошибку она напечатала, но кто читает лог зелёной проверки?

Починить это можно и в bash. Но за первым правилом придут другие,
и каждому нужны такая же таблица случаев и внятный отказ. Поэтому
правило здесь — класс на Java: его пишут и проверяют тестами, как любой
другой код. Платим за это сборкой, перед вопросом ворота надо собрать.

### Что везут

Пул-реквест — это ветка, которую просят влить в другую, и слова автора
о ней. Так его и запишем:

```java
public record Request(Path repo, String base, String head,          // где, куда вливают, что вливают
                      String title, String description) {           // слова автора
    …
```

Заголовок и описание — подорожная: по ней видно, что везут и зачем.
Файлы даёт тот же `git diff`:

```java
public List<String> changedFiles() {
    String output = Git.run(repo, "diff", "-z", "--name-only", "--diff-filter=d", base + "..." + head);
    return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
}
```

* `-z` ставит между именами нулевой символ и отдаёт их как есть, без
  кавычек. Папка `настройки` теперь на виду;
* `--diff-filter=d` — кроме удалённых. Убирать `.env` из репозитория
  не запрещено;
* `Git.run` запускает git и отдаёт то, что он напечатал. Если git вышел
  с ошибкой, `Git.run` бросает исключение. Пустым списком ошибка уже
  не притворится.

### Что отвечают

Ответов у правила три:

```java
public record Verdict(Color color, String reason) {                 // цвет и причина словами

    public enum Color {
        GREEN("зелёное", 0),                                         // проверили, хорошо
        RED("красное", 1),                                           // проверили, плохо
        NOT_CHECKED("не проверено", 2);                              // проверки не было
        …
```

Число рядом со словом — код выхода, с которым закончат ворота.

Почему не хватает двух? Вспомни последнюю строку таблицы: git не нашёл
ветку. Сказать «красное» нечестно, файла с паролем никто не видел.
Сказать «зелёное» опасно, его никто и не искал. «Не проверено» закрывает
ворота так же, как красное, но автор видит, что чинить надо проверку,
а не его правку.

### Первое правило

У правила есть имя для отчёта и один вопрос:

```java
public interface Rule {

    String name();

    Verdict check(Request request);                                  // что скажешь об этом пул-реквесте?
}
```

Класс `NoEnvFile` не пускает файл с паролями:

```java
public Verdict check(Request request) {
    List<String> found = request.changedFiles().stream().filter(NoEnvFile::isEnv).toList();
    if (found.isEmpty()) {
        return Verdict.green();
    }
    return Verdict.red("файл с паролями: " + String.join(", ", found));    // все находки, по именам
}

private static boolean isEnv(String file) {
    String name = file.substring(file.lastIndexOf('/') + 1);               // имя без папок
    return name.equals(".env") || name.startsWith(".env.") && !name.equals(".env.example");
}
```

Причина называет файл, но не то, что в нём лежит. Отчёт прочтёт каждый,
кто видит пул-реквест.

Второе правило, `NoWipMark`, читает слова автора. WIP — «work in
progress», «ещё делаю». Так помечают заголовок, чтобы показать коллегам
незаконченное, а потом пул-реквест с этой пометкой вливают по ошибке.
Если «WIP» нашлось в заголовке или в описании, правило отвечает
красным.

### Где правила ошибаются

Оба правила короткие, и оба ошибаются:

| пул-реквест | ответ | что не так |
|---|---|---|
| привезли `prod.env` | зелёное | пропуск: такого имени `isEnv` не знает |
| заголовок «Меню на SWIPE» | красное | ложная тревога: «WIP» нашлось внутри слова |

Четыре строки на bash `prod.env` поймали бы, а правило его потеряло.

Эти ошибки не равны. О ложной тревоге узнают сразу: автор упёрся
в ворота и пришёл разбираться. О пропуске не узнаёт никто, пока пароль
не всплывёт. Если сомневаешься, в какую сторону правилу ошибаться, пусть
изредка остановит зря.

💡 Не спеши учить `isEnv` имени `prod.env`. Как сделать это и не сломать
то, что уже работает, показано в статье 2.

### Что отдать воротам, а что — человеку

Ревьюер в начале статьи смотрел на цену и делал своё дело: верна ли
она, программа не знает. Воротам отдают вопросы с точным ответом. Есть
ли в пул-реквесте файл `.env`? Написано ли в заголовке «WIP»? Кто бы
такой вопрос ни задал, ответ один, а человек на сороковом файле задать
его забудет.

«Понятно ли названо» воротам не отдашь: два ревьюера ответят по-разному.
Из-за такого правила спорили бы в каждом пул-реквесте, и вскоре его
попросили бы убрать.

---

## Часть 2. Ворота закрыты или открыты

### Все причины сразу

Стражи у городских ворот может стоять сколько угодно, а открыть их
наполовину нельзя. У программы тоже один ответ, сколько бы ни было правил:

```java
static Color run(List<Rule> rules, Request request, PrintStream out) {
    List<Color> answers = new ArrayList<>();
    for (Rule rule : rules) {                                        // спросить всех, даже после красного
        Verdict verdict = ask(rule, request);
        out.println(verdict.color().word + " · " + rule.name() + verdict.tail());   // tail — причина
        answers.add(verdict.color());
    }
    …
```

Дальше метод складывает ответы в один. Хоть одно красное делает красным
весь итог. Если красного нет, но что-то не проверено, итог — «не
проверено». Зелёный остаётся для случая, когда зелёные все.

Останавливаться на первом красном незачем. Каждая попытка для автора —
коммит, push и ожидание. Три причины по одной — это три таких круга,
а списком — один.

### Правило упало

```java
static Verdict ask(Rule rule, Request request) {
    try {
        return rule.check(request);
    } catch (RuntimeException e) {                                   // упало — значит, ничего не проверило
        return Verdict.notChecked(e.getMessage());
    }
}
```

⚠️ Частая ошибка — записать исключение в лог и пойти дальше. Тогда
упавшее правило не отличить от довольного: оба не нашли ничего. Здесь
упавшее правило не мешает спросить остальные, но ворота закрыты.

У этого есть цена. Если сломается само правило, встанут все
пул-реквесты, даже те, где всё в порядке, пока его не починят. Её платят
сознательно: остановку видно сразу, а пропущенный пароль — нет.

### Попробуй у себя

Положи файлы из «Примера целиком» в папку `vorota`, их тринадцать. Собери
песочницу, создай лавку и спроси ворота. На Windows команды запускай
в Git Bash. Если вместо русских букв увидишь кракозябры, напиши сразу после
`java` флаг `-Dstdout.encoding=UTF-8`.

```bash
mvn verify
bash lavka.sh
export PR_TITLE="WIP: латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp target/classes example.vorota.Gate target/lavka main work
echo $?
```

```
красное · без файла .env — файл с паролями: .env
красное · без пометки WIP — WIP в заголовке: WIP: латте 270
Итог: красное
1
```

Скрипт повторил ошибку разработчика кофейни: в ветке `work` новая цена
и забытый `.env`. Слова автора ворота берут из переменных `PR_TITLE`
и `PR_DESCRIPTION` — так их передаст GitHub. `echo $?` печатает код
выхода.

---

## Часть 3. Ворота на GitHub

### Почему не у себя, перед коммитом

Спросить правила можно и раньше. Git умеет запускать скрипт перед каждым
коммитом или push — это **хук** (hook). Он отвечает сразу, и пароль даже
не уедет на GitHub.

Но хук лежит в папке `.git/hooks`, а чужих хуков `git clone` не приносит:
у коллеги его нет, пока он не поставит свой. А поставив, пропустит одним
флагом — `git commit --no-verify`. Хук бережёт время тому, кто его завёл.
Правило для всех держат ворота на GitHub. Хорошо, когда есть оба.

### Когда запускать

**GitHub Actions** — служба GitHub, которая запускает твои команды
в ответ на события в репозитории: открыли пул-реквест, влили ветку.
Ставить ничего не нужно. В открытых репозиториях обычные машины
бесплатны, в закрытых время прогона считают по тарифу.

Что и когда запускать, написано в **workflow** — файле в папке
`.github/workflows`. Выполняет его **раннер** — чистая машина, которую
GitHub даёт на время прогона.

```yaml
on:
  pull_request:
    types: [opened, synchronize, reopened, edited]       # открыли, новый коммит, открыли снова, правка слов

permissions:
  contents: read                                         # воротам хватит чтения кода

jobs:
  gates:                                                 # задача; её имя увидят под пул-реквестом
    runs-on: ubuntu-24.04
    timeout-minutes: 10                                  # зависнет — остановят; иначе — через шесть часов
```

* `on` — на какие события запускать;
* `permissions` — что прогону можно делать с репозиторием. Воротам нужно
  прочесть код, и больше ничего. Подробно о правах —
  [статья 4](https://hammerhall.io/ledger/assurance/4-token-rights);
* `jobs` — **задачи** прогона, у каждой свой раннер и свои шаги. Здесь
  задача одна, `gates`.

`edited` дописан нарочно: по умолчанию workflow запускают только первые
три события. Без него автор уберёт «WIP» из заголовка, а проверка
останется красной, потому что второй раз её не позвали.

### Что запускать

Шаги задачи идут по порядку, и красный шаг останавливает остальные:

```yaml
steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
    with:
      fetch-depth: 0                                     # вся история, а не один коммит
  …
  - name: Собрать ворота
    run: mvn -B -ntp verify
  - name: Спросить правила
    env:
      BASE: origin/${{ github.base_ref }}                # ветка, в которую вливают
      PR_TITLE: ${{ github.event.pull_request.title }}
      PR_DESCRIPTION: ${{ github.event.pull_request.body }}
    run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

* `uses` зовёт готовое **действие** (action): `checkout` кладёт код
  на раннер, а `setup-java`, он под многоточием, ставит JDK 25. Номер
  после `@` — коммит этого действия. Почему не короткая метка `v7`,
  рассказывает [статья 3](https://hammerhall.io/ledger/assurance/3-gates-as-dependency);
* по умолчанию `checkout` скачивает один коммит, и сравнивать ветку
  не с чем. Поэтому `fetch-depth: 0`;
* `HEAD` здесь — пробное слияние. GitHub сам сливает ветку с `main`
  и проверяет то, что получится.

🔴 Заголовок пишет автор пул-реквеста, а в открытом репозитории это кто
угодно. Вставишь `${{ … }}` прямо в строку `run`, и GitHub подставит
заголовок в команду раньше, чем её прочтёт bash. Заголовок вида
`a"; ls; echo "` выполнится. Через `env` он остаётся текстом.

Ответ ищи в пул-реквесте, на вкладке **Checks**: там задача `gates`, её
шаги и лог каждого. В логе шага «Спросить правила» — те же строки, что
ворота печатали у тебя в консоли.

⚠️ Для события `pull_request` GitHub берёт workflow из самого
пул-реквеста, из того же пробного слияния. Так устроены GitHub Actions
в любом репозитории: правка `check.yml` действует уже в том пул-реквесте,
который её привёз. С классами правил то же, если они лежат рядом с кодом,
как в песочнице. Поэтому изменения в самой проверке читают глазами,
строка за строкой.

### Крестик красный, а влить можно

Положи `check.yml` в `main`, открой пул-реквест с файлом `.env`. Под ним
появится красный крестик с именем `gates`. А кнопка слияния работает,
как работала: по документации GitHub, пока проверка не обязательная,
влить можно в любой момент. Ответ показали, но останавливать никого
не стали.

Останавливает **обязательная проверка** (required status check): пока она
не прошла, влить нельзя. Её включают в настройках репозитория, в наборе
правил ветки (Settings → Rulesets → New branch ruleset):

1. Enforcement status — `Active`. ⚠️ Новый набор стоит на `Disabled`:
   правила записаны, но не действуют;
2. Target branches — ветка по умолчанию;
3. Require status checks to pass — добавить `gates`.

GitHub ждёт, что эта проверка хоть раз прошла за последние семь дней.
Поэтому сначала влей `check.yml` и дождись зелёного, потом включай
правило. В открытом репозитории наборы правил есть у всех, в закрытом —
только на платном тарифе.

### Зелёное на вчерашнем `main`

Два пул-реквеста зелёные, каждый сам по себе. Первый переименовал
`menu.txt` в `price.txt`, второй добавил скрипт, который читает
`menu.txt`. Git соединит их без конфликта, ведь правки в разных файлах.
А в `main` скрипт упадёт:

```
cat: menu.txt: No such file or directory
```

Второй пул-реквест проверяли, когда первый ещё не влили.

На этот случай рядом с обязательной проверкой есть галочка «Require
branches to be up to date before merging». С ней ветку, которая отстала
от `main`, сначала обновляют, и проверка идёт заново. Платишь за это
лишним прогоном после каждого чужого слияния. Чем чаще в проекте
вливают, тем это дороже.

### Пропущенная — не значит пройденная

Обязательную проверку можно ослабить одной строкой, которая выглядит
безобидно. Например, решили экономить минуты и не гонять ворота, когда
меняются только тексты. Дальше всё зависит от того, где написано
условие. Вот что говорит документация GitHub:

| что случилось | что видит GitHub | влить можно |
|---|---|---|
| задача прошла | `success` | да |
| задача упала | `failure` | нет |
| задачу пропустило её условие `if:` | `success` | **да** |
| задача ждала через `needs` другую, а та упала | задача пропущена | **бывает, что да** |
| workflow не запустился: фильтр `paths`, `branches` или `[skip ci]` в коммите | «Waiting for status to be reported» | нет, и ждать бесполезно |

Пропущенная задача ничего не проверила, а для GitHub она успешна.
С пропущенным workflow наоборот: ответа нет, и пул-реквест висит, пока
кто-нибудь не догадается почему.

Отсюда правило для `gates`: у задачи нет ни `if:`, ни `needs`,
у её workflow — ни `paths`, ни `branches`. Нужно что-то пропустить —
решай внутри: задача запускается всегда и сама говорит, что смотрела.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. После каждой поломки
верни всё как было.

**1. Спроси ворота после слияния.** Влей ветку и повтори вопрос:

```bash
bash lavka.sh
git -C target/lavka switch -q main
git -C target/lavka merge -q work
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp target/classes example.vorota.Gate target/lavka main work
```

```
зелёное · без файла .env
зелёное · без пометки WIP
Итог: зелёное
```

Пароль лежит в `main`, а ворота довольны. Ветку влили, `main...work`
пуст, и правилу `.env` смотреть не на что. Верно ли, что это «зелёное», —
с этого начнётся статья 2.

**2. Остановись на первом красном.** В `Gate.run` после `answers.add(…)`
допиши `if (verdict.color() == Color.RED) { break; }` и запусти
`mvn verify`:

```
[ERROR]   GateTest.allReasonsAtOnce:38
Expecting actual:
  "красное · без файла .env — файл с паролями: .env
Итог: красное
"
to contain:
  ["файл с паролями: .env", "WIP в заголовке: WIP: латте"]
```

Про WIP автор узнал бы только со второй попытки. А `GateTest` держит
не одно правило, а обещание ворот: все причины сразу.

**3. Забудь `fetch-depth: 0`.** Скачай лавку так, как это делает
`checkout` без настройки, — одним коммитом:

```bash
bash lavka.sh
git clone -q --depth 1 --branch work "file://$PWD/target/lavka" target/melko
java -cp target/classes example.vorota.Gate target/melko origin/main HEAD
```

```
fatal: ambiguous argument 'origin/main...HEAD': unknown revision or path not in the working tree.
…
не проверено · без файла .env — git diff не справился, код 128
зелёное · без пометки WIP
Итог: не проверено
```

Код выхода — 2, хотя `.env` в лавке есть. Поменяй в `ask` ответ
`notChecked` на `green()`, и те же ворота откроются: выйдет последняя
строка таблицы из части 1. Правда, `mvn verify` этого уже не пропустит,
покраснеет `brokenRuleIsNotGreen`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Файл с паролем удалили следующим коммитом. Почему пароль всё равно
   меняют? А если он дошёл только до пул-реквеста?
2. Проверка из четырёх строк на bash ответила «зелёное», хотя git вышел
   с ошибкой. Как так вышло?
3. Чем «не проверено» отличается от красного для автора и чем — для
   GitHub?
4. Что хуже для правила, пропуск или ложная тревога? Приведи по примеру
   из статьи.
5. Почему ворота спрашивают все правила, даже когда первое уже красное?
6. У тебя стоит хук, и он ни разу не пропустил `.env`. Зачем тогда
   ворота на GitHub?
7. Проверка красная, а пул-реквест влили. Что забыли включить?
8. Чем пропущенная задача отличается от пропущенного workflow? Что
   в каждом случае увидит автор?

---

## Что дальше

[Статья 2 «Проверка, которая никогда не краснеет»](https://hammerhall.io/ledger/assurance/2-check-that-never-fails):
в «Сломай сам» ворота назвали зелёным то, чего не смотрели. Откуда
берётся такое зелёное и как заставить каждое правило доказать, что оно
умеет краснеть.

## Первоисточники

* [GitHub: Troubleshooting required status checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks) —
  пропущенная задача, пропущенный workflow и правило семи дней;
* [GitHub: Creating rulesets for a repository](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository) —
  набор правил по шагам, с картинками;
* [GitHub: Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#pull_request) —
  на что запускается `pull_request` и какой коммит он проверяет;
* [Git: githooks](https://git-scm.com/docs/githooks) —
  какие бывают хуки и когда git их зовёт;
* [GitHub: Script injections](https://docs.github.com/en/actions/concepts/security/script-injections) —
  как заголовок пул-реквеста становится командой;
* [GitHub: Removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository) —
  что делать с паролем, который уже в истории.

---

## Пример целиком

Это песочница `vorota` после статьи 1. Нужны JDK 25, Maven и git.
Создай папку `vorota`, положи в неё файлы по путям из первых строк
и `pom.xml`:

```xml
<!-- pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- только ради версий JUnit, AssertJ и плагинов -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>vorota</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <properties>
        <java.version>25</java.version>
    </properties>
    <dependencies>
        <dependency>
            <groupId>org.junit.jupiter</groupId>
            <artifactId>junit-jupiter</artifactId>
            <scope>test</scope>
        </dependency>
        <dependency>
            <groupId>org.assertj</groupId>
            <artifactId>assertj-core</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>
</project>
```

```java
// src/main/java/example/vorota/Request.java
package example.vorota;

import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;

/** Пул-реквест: репозиторий, куда вливают, что вливают, заголовок и описание. */
public record Request(Path repo, String base, String head,
                      String title, String description) {

    /** Файлы, которые пул-реквест добавил или поменял. */
    public List<String> changedFiles() {
        String output = Git.run(repo, "diff", "-z", "--name-only", "--diff-filter=d", base + "..." + head);
        return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
    }
}
```

```java
// src/main/java/example/vorota/Git.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

/** Запускает git в папке репозитория и отдаёт то, что он напечатал. */
final class Git {

    private Git() {
    }

    static String run(Path repo, String... args) {
        List<String> command = new ArrayList<>(List.of("git", "-C", repo.toString()));
        command.addAll(List.of(args));
        try {
            Process process = new ProcessBuilder(command)
                    .redirectError(ProcessBuilder.Redirect.INHERIT)
                    .start();
            String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
            int code = process.waitFor();
            if (code != 0) {
                throw new IllegalStateException("git " + args[0] + " не справился, код " + code);
            }
            return output;
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("git " + args[0] + " прервали", e);
        }
    }
}
```

```java
// src/main/java/example/vorota/Verdict.java
package example.vorota;

/** Ответ одного правила: цвет и причина словами. */
public record Verdict(Color color, String reason) {

    /** Три ответа. У каждого — слово для отчёта и код выхода для GitHub. */
    public enum Color {
        GREEN("зелёное", 0),
        RED("красное", 1),
        NOT_CHECKED("не проверено", 2);

        final String word;
        final int code;

        Color(String word, int code) {
            this.word = word;
            this.code = code;
        }
    }

    static Verdict green() {
        return new Verdict(Color.GREEN, "");
    }

    static Verdict red(String reason) {
        return new Verdict(Color.RED, reason);
    }

    static Verdict notChecked(String reason) {
        return new Verdict(Color.NOT_CHECKED, reason);
    }

    /** Хвост строки отчёта: причина, если она есть. */
    String tail() {
        return reason.isEmpty() ? "" : " — " + reason;
    }
}
```

```java
// src/main/java/example/vorota/Rule.java
package example.vorota;

/** Одно правило ворот: как зовут и что скажет о пул-реквесте. */
public interface Rule {

    String name();

    Verdict check(Request request);
}
```

```java
// src/main/java/example/vorota/NoEnvFile.java
package example.vorota;

import java.util.List;

/** Файл .env с паролями в репозиторий не везут; образец .env.example — можно. */
public class NoEnvFile implements Rule {

    @Override
    public String name() {
        return "без файла .env";
    }

    @Override
    public Verdict check(Request request) {
        List<String> found = request.changedFiles().stream().filter(NoEnvFile::isEnv).toList();
        if (found.isEmpty()) {
            return Verdict.green();
        }
        return Verdict.red("файл с паролями: " + String.join(", ", found));
    }

    private static boolean isEnv(String file) {
        String name = file.substring(file.lastIndexOf('/') + 1);
        return name.equals(".env") || name.startsWith(".env.") && !name.equals(".env.example");
    }
}
```

```java
// src/main/java/example/vorota/NoWipMark.java
package example.vorota;

/** WIP (work in progress) — автор сам пометил, что не доделал. Такое не вливают. */
public class NoWipMark implements Rule {

    @Override
    public String name() {
        return "без пометки WIP";
    }

    @Override
    public Verdict check(Request request) {
        if (request.title() == null || request.description() == null) {
            return Verdict.notChecked("не передали заголовок или описание");
        }
        if (request.title().contains("WIP")) {
            return Verdict.red("WIP в заголовке: " + request.title());
        }
        if (request.description().contains("WIP")) {
            return Verdict.red("WIP в описании");
        }
        return Verdict.green();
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

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark());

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

```yaml
# .github/workflows/check.yml
name: check

on:
  pull_request:
    types: [opened, synchronize, reopened, edited]

permissions:
  contents: read

jobs:
  gates:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          fetch-depth: 0
      - uses: actions/setup-java@d1374f8ac74474200d16ef8ecee22c7ae7a51880   # v6.3.0
        with:
          distribution: temurin
          java-version: "25"
      - name: Собрать ворота
        run: mvn -B -ntp verify
      - name: Спросить правила
        env:
          BASE: origin/${{ github.base_ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
        run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

```bash
#!/usr/bin/env bash
# lavka.sh — собирает target/lavka: в main меню, в ветке work — новая цена и забытый .env
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "латте 250" >menu.txt
git add menu.txt
git commit -q -m "Меню"

git switch -q -c work
echo "латте 270" >menu.txt
echo "DB_PASSWORD=primer" >.env
git add -f menu.txt .env
git commit -q -m "Латте 270"

echo "Готово: target/lavka, ветки main и work"
```

Тестам нужна своя лавка: `TestRepo` создаёт её во временной папке,
а JUnit потом удаляет.

```java
// src/test/java/example/vorota/TestRepo.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;

/** Лавка для теста: репозиторий во временной папке, один коммит в main и ветка work поверх него. */
final class TestRepo {

    private final Path dir;

    TestRepo(Path dir) {
        this.dir = dir;
        Git.run(dir, "init", "-q", "-b", "main");
        Git.run(dir, "config", "user.name", "Курьер");
        Git.run(dir, "config", "user.email", "kurer@example.invalid");
        Git.run(dir, "config", "commit.gpgsign", "false");
        commit("menu.txt", "латте 250\n");
        Git.run(dir, "switch", "-q", "-c", "work");
    }

    /** Записать файл и закоммитить; -f — чтобы лёг и тот, что в .gitignore. */
    TestRepo commit(String file, String text) {
        Path path = dir.resolve(file);
        try {
            Files.createDirectories(path.getParent());
            Files.writeString(path, text);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        Git.run(dir, "add", "-f", file);
        Git.run(dir, "commit", "-q", "-m", "Привезли " + file);
        return this;
    }

    /** Пул-реквест из work в main. */
    Request request(String title, String description) {
        return new Request(dir, "main", "work", title, description);
    }
}
```

```java
// src/test/java/example/vorota/GateTest.java
package example.vorota;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** Ворота целиком: какие строки печатают и каким цветом отвечают. */
class GateTest {

    @TempDir
    Path dir;

    private final ByteArrayOutputStream bytes = new ByteArrayOutputStream();
    private final PrintStream out = new PrintStream(bytes, true, StandardCharsets.UTF_8);

    @Test
    void cleanRequestIsGreen() {
        Request request = new TestRepo(dir).commit("menu.txt", "латте 270\n")
                .request("Латте 270", "Подорожало зерно");

        assertThat(Gate.run(Gate.RULES, request, out)).isEqualTo(Color.GREEN);
    }

    @Test
    void allReasonsAtOnce() {
        Request request = new TestRepo(dir).commit(".env", "DB_PASSWORD=primer\n").request("WIP: латте", "");

        assertThat(Gate.run(Gate.RULES, request, out)).isEqualTo(Color.RED);
        assertThat(report()).contains("файл с паролями: .env", "WIP в заголовке: WIP: латте");
    }

    @Test
    void brokenRuleIsNotGreen() {
        Request good = new TestRepo(dir).commit("menu.txt", "латте 270\n").request("Латте 270", "");
        Request lost = new Request(good.repo(), "nowhere", "work", good.title(), good.description());

        assertThat(Gate.run(Gate.RULES, lost, out)).isEqualTo(Color.NOT_CHECKED);
        assertThat(report()).contains("не проверено · без файла .env");
    }

    private String report() {
        return bytes.toString(StandardCharsets.UTF_8);
    }
}
```

И последний файл. Лавка для опытов живёт в `target`, коммитить её
незачем, а `mvn clean` её сотрёт.

```text
# .gitignore
target/
```
