# Сколько прав нужно проверке: `permissions`, `GITHUB_TOKEN` и ответ 403

> «Проверка, которой можно верить» · статья 4 · читать минут 25
>
> **Для кого.** Проверка работает у тебя, а на GitHub получает отказ.
> Для первого опыта хватит двух скриптов. Для правила в части 3 нужна
> песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Почему проверка зелёная у тебя, а на GitHub получает
> `Resource not accessible by integration`; как дать её токену ровно
> столько прав, сколько нужно, и поймать лишние; что случится, если
> вложенный workflow попросит больше, чем ему дали.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем считать права

Начальник стражи велел сверять подорожную со складом: ждут ли там ещё
этот груз. Днём стражник ходил на склад со своим ключом, и всё сходилось.
Ночью на пост встал сменщик с пропуском, где написано одно слово:
«ворота». На склад его не пустили, а в журнале появилась запись «заказ
закрыт». Утром купец полдня доказывал, что его груз ждут.

В лавке вышло так же. К воротам добавили проверку: если в описании
пул-реквеста назван номер заявки, заявка должна быть открыта. У автора
скрипт работал, а на GitHub, в закрытом репозитории, получил отказ
с кодом 403.

Повторим обе попытки. Песочница для этого не нужна: положи `zayavka.sh`
и `dvojnik.sh` из «Примера целиком» в любую папку. Первый спрашивает
GitHub о заявке командой `gh`. Второй ставит вместо `gh` двойника, который
отвечает по правам из переменной `PRAVA`. Открой отдельный терминал:
настоящая `gh` в нём работать не будет. На Windows запускай в Git Bash:

```bash
bash dvojnik.sh
export PATH="$PWD/target/dvojnik:$PATH"
export PR_DESCRIPTION="Подорожало зерно, заявка #12"
PRAVA="issues: read" bash zayavka.sh
PRAVA="contents: read" bash zayavka.sh
```

```
Готово: target/dvojnik/gh
зелёное · заявка открыта — #12
не проверено · заявка открыта — #12, gh: Resource not accessible by integration (HTTP 403)
```

Скрипт один, заявка одна. Разные только права того, кто спрашивает:
сначала — твои, потом — те, что дал проверке `check.yml` из статьи 1,
`contents: read`.

`Resource not accessible by integration` — слова самого GitHub. Его
[документация](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api)
объясняет их коротко: у токена не хватает прав. Если ты пришёл за одним
ответом, вот он: допиши недостающее право в `permissions` у задачи
и не потеряй те, что там уже были.

```yaml
# фрагмент: ответ коротко, у задачи
permissions:
  contents: read                 # было: без него checkout ничего не скачает
  issues: read                   # дописали то, чего не хватило
```

Почему права так легко потерять, где их ставить и как найти лишние,
о которых GitHub не скажет ничего, — об этом статья.

Правило, которое сверяет права, зовётся `RightsByTable`, оно встанет
в песочницу после статьи 2. В коротких кусках кода нет строк `import`,
они в «Примере целиком».

---

## Часть 1. Git этого не знает

### Заявка открыта

**Заявка** (issue) — запись на GitHub о том, что надо сделать. У неё есть
номер и состояние, `open` или `closed`. Закрытая заявка в описании
пул-реквеста — это обычно опечатка в номере или работа, которую уже
сделал кто-то другой.

Правила статей 1 и 2 обходились git: всё, что им нужно, лежало
в скачанном репозитории. Заявок там нет, их хранит GitHub. Спросим
о них командой `gh`, в статье 2 она показывала проверки пул-реквеста:

```bash
if ! state=$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state 2>target/gh.txt); then
    echo "не проверено · заявка открыта — #$number, $(head -n 1 target/gh.txt)"
    exit 2
fi
```

* `gh api` отправляет запрос по адресу и печатает ответ. Ответ приходит
  в JSON, и `--jq .state` оставляет от него одно поле;
* `{owner}` и `{repo}` команда подставит сама, по репозиторию в текущей
  папке;
* `2>target/gh.txt` складывает отказ в файл. Первая его строка станет
  причиной.

Дальше скрипт смотрит на `state`: `open` — зелёное, иначе красное. Коды
выхода те же, что у ворот. Из описания он берёт первый номер. Если номера
нет, отвечает зелёным с пометкой «в описании заявок нет».

### Чьими глазами смотрит gh

GitHub отвечает не всем одинаково. На твоём компьютере `gh` помнит твой
вход, а тебе в своём репозитории видно всё. На раннере тебя нет. Там `gh`
ждёт **токен** — строку, которая заменяет вход, — в переменной `GH_TOKEN`:

```yaml
- name: Спросить о заявке
  if: ${{ !cancelled() }}                                # и после красного шага: все причины сразу
  env:
    GH_TOKEN: ${{ github.token }}                        # от чьего имени спрашивать
    PR_DESCRIPTION: ${{ github.event.pull_request.body }}
  run: bash zayavka.sh
```

Ставить `gh` не нужно: на раннерах GitHub она уже есть. А `github.token` —
токен, который GitHub выписал этой задаче. О нём часть 2.

Отсюда и разница между «у меня» и «на GitHub». Дома скрипт проверили
с твоими правами, а работать ему с чужими.

### Двойник вместо GitHub

Получить такой отказ у себя трудно: твой вход пускают везде. Поэтому
вместо GitHub отвечает двойник, маленький скрипт с тем же именем `gh`.
`dvojnik.sh` кладёт его в `target/dvojnik`, а строка с `PATH` ставит эту
папку первой, и `zayavka.sh` находит двойника раньше настоящей команды.
Права двойник читает из переменной `PRAVA`:

```bash
if [[ ${PRAVA:-} != *"issues: read"* && ${PRAVA:-} != *"issues: write"* ]]; then
    echo "gh: Resource not accessible by integration (HTTP 403)" >&2
    exit 1
fi
```

⚠️ Частая ошибка — двойник без этой проверки. Он отвечает `open` кому
угодно, и скрипт зелёный везде, кроме GitHub.

Слова отказа в двойнике не придуманы. Настоящей `gh` 2.108.0 прислали
ответ 403 с текстом из документации, и строка вышла та же. Сам GitHub
в этом опыте не участвовал: ответил местный сервер.

Закончишь опыты — открой новый терминал, и `gh` снова будет настоящей.

### Почему не красное

Скрипт можно было написать короче, без ветки для отказа:

```bash
# фрагмент: отказ выдан за ответ
if [ "$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state)" != open ]; then
    echo "красное · заявка открыта — #$number закрыта"
    exit 1
fi
```

На ответ 403 он скажет «#12 закрыта». Это запись ночного сменщика. Автор
откроет заявку, увидит, что она открыта, и пойдёт искать ошибку у себя,
а ошибка в `check.yml`.

| что ответил GitHub | ответ скрипта | кому чинить |
|---|---|---|
| `open` | зелёное | никому |
| `closed` | красное | автору: поправить номер или открыть заявку |
| 403, 404, нет связи | не проверено | тому, кто ведёт `check.yml` |

Отказ ничего не говорит о заявке, ни хорошего, ни плохого.
«Не проверено» закрывает слияние так же, как красное (статья 1), но чинить
посылает проверку, а не правку автора.

404 стоит в той же строке нарочно. Так GitHub отвечает, когда заявки нет,
и так же — когда не хочет подтверждать, что закрытое от тебя вообще
существует.

💡 403 бывает и без нехватки прав: так GitHub отвечает на слишком частые
запросы. Поэтому в причину идёт его фраза, а не одно число.

---

## Часть 2. Пропуск на один день

### Токен задачи

**`GITHUB_TOKEN`** — токен, который GitHub сам выписывает задаче перед её
началом. Он годится только для своего репозитория и перестаёт работать,
когда задача закончилась. Заводить и прятать его не нужно. Обратиться
к нему можно двумя именами, `secrets.GITHUB_TOKEN` и `github.token`: это
одно и то же.

Что ему можно, решает блок `permissions`. Слева в нём **право**, то есть
куда пускают: `contents` — к коду репозитория, `issues` — к заявкам.
Всего прав больше полутора десятков. Справа уровень: `none`, `read` или
`write`. Кто может писать, может и читать.

Блок можно не писать совсем. Тогда права придут из настроек репозитория
или организации, а там бывает одно из двух: читать код и пакеты — или
читать и менять всё. По самому файлу не узнаешь, что досталось тебе.

### Назвал одно — остальное стало нулём

В статье 1 у файла стояло `contents: read`. О заявках там ни слова, вот
и 403. Первая мысль — дописать у задачи то, чего не хватило:

```yaml
# фрагмент: заявки видно, а код пропал
permissions:
  contents: read
jobs:
  gates:
    permissions:
      issues: read
```

Выглядит как сложение: код был, добавили заявки. Но блок задачи
не дополняет блок файла, а заменяет его. И в каждом блоке действует одно
правило: стоит назвать хоть одно право, как все неназванные становятся
`none`. У задачи названы только заявки. Значит, кода ей больше
не видно, и в закрытом репозитории `checkout` ничего не скачает.

🔑 Токен получает ровно то, что названо. Поэтому у задачи перечисляют
всё, что ей нужно, а не то, чего не хватило в прошлый раз.

### Открытый репозиторий прощает, форк отнимает

⚠️ В открытом репозитории эту ошибку не увидишь. Его заявки GitHub
показывает любому, и по документации такой запрос проходит там без права
`issues`. Проверка зелёная год, потом репозиторий закрывают, и она
получает 403 в день, когда её файл никто не трогал. Пиши права так, будто
репозиторий уже закрыт.

С форком наоборот: прав окажется меньше, чем в файле. На пул-реквест
из чужой копии репозитория GitHub по умолчанию даёт токен, в котором
каждое `write` заменено на `read`. Проверка, которой нужно что-то
записать, споткнётся на первом же таком пул-реквесте.

### У задачи, а не у файла

Пока задача одна, всё равно, где стоит блок. Добавим вторую, `sborka`.
Она скачивает код и запускает `mvn verify`:

```yaml
# фрагмент: права у файла — одни на всех
permissions:
  contents: read
  issues: read
jobs:
  gates:
    …
  sborka:
    …
```

Теперь `sborka` тоже читает заявки, хотя ей незачем. Допустим, завтра
`gates` понадобится вешать на пул-реквест ярлык, и у файла появится
`pull-requests: write`. Писать сможет и `sborka`. А в ней работают
плагины Maven, библиотеки тестов и код автора пул-реквеста.

Поэтому файлу не даём ничего, а каждой задаче — своё:

```yaml
permissions: {}                                          # файлу целиком — ничего

jobs:
  gates:
    …
    permissions:
      contents: read                                     # checkout: скачать код
      issues: read                                       # zayavka.sh: узнать, открыта ли заявка
```

Забудешь блок у новой задачи — она останется без прав и в закрытом
репозитории споткнётся на первом же запросе. Такую ошибку видно сразу.

Мельче задачи права не делятся, у шага своего `permissions` нет. Если
запись нужна одному шагу из десяти, вынеси его в отдельную задачу,
где не запускают чужой код.

---

## Часть 3. Таблица: шаг, право, зачем

### Лишнее право не краснеет

Недостающее право в закрытом репозитории найдётся само, первый же прогон
получит 403. А напиши `contents: write` вместо `read`, и не изменится
ничего: все шаги зелёные, сегодня и через год.

🔴 Пользуется этим правом не только твой код. Готовое действие может
взять токен задачи само, через `github.token`, даже если ты ему ничего
не передавал. Так сказано в документации. Действие — чужая программа.
Ошибётся она или её подменят, и границей будет только то, что ты написал
в `permissions`.

Раз прогон о лишнем не скажет, нужное количество придётся записать.

### Таблица в коде

Запишем его строками «шаг, права, зачем»:

```java
static final List<Need> TABLE = List.of(
        new Need("actions/checkout", Map.of("contents", "read"), "скачать код"),
        new Need("actions/setup-java", Map.of(), "ставит JDK, репозиторий не читает"),
        new Need("Собрать ворота", Map.of(), "Maven не спрашивает GitHub"),
        new Need("Спросить правила", Map.of(), "правилам хватает git"),
        new Need("Спросить о заявке", Map.of("issues", "read"), "узнать, открыта ли она"),
        // … ещё одна строка — в части 4
```

* `Need` — запись из трёх полей: шаг, права, зачем. Она объявлена в том же
  классе;
* `Map.of()` без аргументов — права не нужны. Строка всё равно есть: шаг
  посмотрели и решили, а не забыли;
* готовое действие записано без номера после `@`, поэтому его обновление
  таблицу не трогает. Просит ли новая версия новых прав, смотри
  в её описании;
* «зачем» читает ревьюер. Вопрос «для чего этому шагу запись» лучше
  услышать до слияния.

Откуда взять саму строку? У действия — из его описания. У запроса —
со страницы документации о нём, там перечислены нужные права. Есть
и третий способ: `gh api -i` печатает заголовки ответа, и среди них бывает
`X-Accepted-GitHub-Permissions`. В нём GitHub сам называет право, которого
ждёт этот адрес.

### Правило RightsByTable

Правило читает все workflow ветки и сравнивает каждую задачу с таблицей.
Оно смотрит и файлы, которых пул-реквест не касался: старое нарушение
опасно и сегодня (статья 3).

YAML читает SnakeYAML (статья 2). Искать `issues: read` через `grep` было
бы проще, но `grep` найдёт эту строку и у соседней задачи,
и в комментарии.

В правиле два прохода. Первый идёт по шагам задачи, второй —
по правам, которые ей дали:

```java
for (String step : steps) {
    Need need = TABLE.stream().filter(n -> n.step().equals(step)).findFirst().orElse(null);
    if (need == null) {
        found.add("в таблице нет шага «" + step + "»");
        continue;
    }
    need.permissions().forEach((right, level) -> {
        if (less(rights.get(right), level)) {                    // дали меньше, чем просит шаг
            found.add("не хватает " + right + ": " + level + " — «" + step + "»: " + need.reason());
        }
        total.merge(right, level, (a, b) -> less(a, b) ? b : a);     // запомнить больший уровень
    });
}
rights.forEach((right, level) -> {
    if (less(total.get(right), level)) {                         // дали больше, чем нужно всем шагам
        found.add("лишнее " + right + ": " + level);
    }
});
```

`rights` — что дали задаче, `total` — что ей нужно по таблице. `less`
сравнивает уровни, и неназванное право для неё — `none`. Свои права
задача берёт из своего блока, а если его нет — из блока файла, как
у GitHub. Нет ни того ни другого — правило отвечает «права не названы»,
потому что настроек репозитория из файла не видно.

### 403 до пуша

Возьми из «Примера целиком» остальные файлы. В своём `check.yml` пока
поменяй одно: допиши в конец шаг «Спросить о заявке» из части 1, а права
не трогай. Запусти `mvn verify`:

```
expected: Verdict[color=GREEN, reason=просмотрено задач: 1]
 but was: Verdict[color=RED, reason=gates: не хватает issues: read — «Спросить о заявке»: узнать, открыта ли она]
```

Это та же ошибка, что дала 403, только найдена на твоей машине и названа
словами. Поправь права, как в конце части 2, и сборка станет зелёной.

Покраснел образец «свой check.yml»: он отдаёт правилу настоящий файл
песочницы. Остальные образцы — маленькие workflow, в плохих по одной
ошибке:

```java
new Sample("права по таблице", "лишняя запись",
        workflow(job("permissions: {contents: write, issues: read}")),
        Verdict.red("gates: лишнее contents: write")),
```

`job` вставляет строку `permissions` в задачу из двух шагов, а `workflow`
делает из текста пул-реквест. Скобки `{…}` — тот же YAML, записанный
в строку.

### Чем платим

Таблицу ведут руками. Новый шаг без строки — красное, даже если прав ему
не нужно. Для одного workflow с двумя строчками прав это лишняя работа,
там хватит глаз ревьюера. Таблица окупается, когда задач несколько
и правят их разные люди.

Правило сверяет файл с таблицей, а не с GitHub. Если ошибёшься в новой
строке и повторишь ошибку в файле, всё будет зелёным. Об этом скажет
только первый прогон на GitHub.

---

## Часть 4. Вложенный workflow просит больше

### Вызов

Ворота нужны не одной лавке. Чтобы не копировать их, лавка зовёт
переиспользуемый workflow из другого репозитория
([статья 3](https://hammerhall.io/ledger/assurance/3-gates-as-dependency)).
Вместо шагов задача называет его адрес:

```yaml
# фрагмент: лавка зовёт ворота города
jobs:
  gates:
    permissions:
      contents: read
    uses: gorod/vorota/.github/workflows/gates.yml@…     # здесь коммит
```

Внутри `gates.yml` свои задачи со своими `permissions`. По дороге права
могут только убывать: вложенный workflow вправе взять меньше, чем дал
вызов, но не больше. Сменщик с пропуском «ворота» не выпишет помощнику
пропуск на склад.

### Не красное, а тишина: «The nested job is requesting…»

Пусть ворота города тоже спрашивают о заявке, и их задача просит
`issues: read`. Лавка дала только `contents: read`. Ждёшь 403? До него
не дойдёт. GitHub сравнит права ещё до запуска и откажет целиком. Такой
отказ в 2023 году привели в
[рассылке разработчиков Eclipse](https://www.eclipse.org/lists/platform-dev/msg03867.html):

```
The nested job 'message-check' is requesting 'pull-requests: read', but is only allowed 'pull-requests: none'.
```

По-русски: вложенная задача просит читать пул-реквесты, а ей не разрешено
ничего. У лавки из примера на этих местах стояли бы задача ворот
и `issues`.

Ни одна задача не началась, поэтому нет ни шагов, ни лога. Во вкладке
Actions остаётся упавший запуск, а среди проверок пул-реквеста новой
строки не появляется. Обязательную проверку GitHub ждёт, как ждал её
от пропущенного workflow (статья 1), и слияние закрыто.

⚠️ Необязательной просто нет в списке, и заметить это некому.

Прогнать этот случай на своём компьютере нельзя, вложенные workflow
запускает только GitHub. Поэтому раздел написан по документации
и открытым сообщениям.

### Кто чинит

Упали ворота города, а править надо файл лавки: дописать `issues: read`
в вызов. Легче всего попасть в это при обновлении. Новая версия ворот
научилась спрашивать о заявках, лавка поменяла коммит в `uses`, а о праве
никто не сказал. Поэтому новое право называют в описании выпуска ворот
и дописывают тем же пул-реквестом, что и новый коммит.

Таблице хватит одной строки. Для правила такой вызов — задача из одного
шага:

```java
new Need("gorod/vorota/.github/workflows/gates.yml", Map.of("contents", "read", "issues", "read"),
        "столько просят его задачи"));
```

Образец «вызов ворот без права на заявки» краснеет словами «не хватает
issues: read». Сравни, что видно без правила и с ним:

| ошибка | что видно на GitHub | что говорит правило |
|---|---|---|
| шагу не хватило права | 403 в логе шага | не хватает `issues: read` |
| назвали одно, потеряли другое | `checkout` не скачал код | не хватает `contents: read` |
| вызов дал меньше, чем просит вложенный | ни одной задачи, лога нет | не хватает `issues: read` |
| дали больше, чем нужно | всё зелёное | лишнее `contents: write` |

---

## Сломай сам

Начни с готовой песочницы, `mvn verify` в ней зелёный. После каждой
поломки верни всё как было.

**1. Подними права к файлу.** В `check.yml` убери блок `permissions`
у `gates`, а файлу вместо пустого `permissions: {}` дай те же два права:
`contents: read` и `issues: read`. `mvn verify` зелёный: задача одна,
и прав ей ровно столько. Теперь допиши в конец вторую:

```yaml
  # фрагмент: вторая задача, прав своих не называет
  sborka:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
      - name: Собрать ворота
        run: mvn -B -ntp verify
```

```
expected: Verdict[color=GREEN, reason=просмотрено задач: 1]
 but was: Verdict[color=RED, reason=sborka: лишнее issues: read]
```

Файл с правами наверху был верен, пока не появилась соседка. Саму строку
с правами никто не менял.

**2. Ошибись дважды одинаково.** Убери `issues: read` из `check.yml`
и из строки «Спросить о заявке» в таблице, оставь там `Map.of()`. Образец
«свой check.yml» зелёный: файл и таблица согласны. Но краснеют шесть
соседних. Вот что ответил «забыли право на заявки»:

```
expected: Verdict[color=RED, reason=gates: не хватает issues: read — «Спросить о заявке»: узнать, открыта ли она]
 but was: Verdict[color=GREEN, reason=просмотрено задач: 1]
```

Свой файл таблицу не проверяет: ошибку в оба внёс один человек. Проверяет
образец, где ответ записан отдельно.

**3. Испорти само правило.** Удали в `problems` второй проход,
от `rights.forEach` до его конца. Краснеют два образца из одиннадцати,
«лишняя запись» и «права у файла, а задач две». У первого:

```
expected: Verdict[color=RED, reason=gates: лишнее contents: write]
 but was: Verdict[color=GREEN, reason=просмотрено задач: 1]
```

Остальные промолчат. Промолчит и GitHub: 403 за лишнее право не бывает.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Скрипт зелёный у тебя и получает 403 на GitHub. Чем отличаются эти два
   запуска, если код один?
2. Почему 403 — «не проверено», а не красное? Кто в каждом из двух
   случаев идёт чинить?
3. Чем плох двойник, который всегда отвечает `open`?
4. У файла стоит `contents: read`, у задачи — `issues: read`. Что задача
   сможет и чего не сможет?
5. Почему в открытом репозитории забытое право можно не заметить годами?
6. Зачем писать права у задачи, если задача в файле одна?
7. Какую ошибку в правах не покажет ни один прогон на GitHub? Как её
   находит `RightsByTable`?
8. Вложенный workflow не запустился. Где искать причину, если лога нет,
   и чей файл править?

---

## Что дальше

[Статья 5 «Действия GitHub Actions только по SHA»](https://hammerhall.io/ledger/assurance/5-pinned-actions):
права ограничивают то, что достанется чужому действию. А что в самом
действии закрепляет SHA и что остаётся открытым?

## Первоисточники

* [GitHub: Workflow syntax, `permissions`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions) —
  все права, их уровни и порядок, в котором GitHub их считает;
* [GitHub: GITHUB_TOKEN](https://docs.github.com/en/actions/concepts/security/github_token) —
  откуда берётся токен задачи и сколько живёт;
* [GitHub: Troubleshooting the REST API](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api) —
  `Resource not accessible by integration`, заголовок с нужными правами
  и почему вместо 403 бывает 404;
* [GitHub: Get an issue](https://docs.github.com/en/rest/issues/issues#get-an-issue) —
  какое право нужно запросу и что открытые заявки видны без него;
* [GitHub: Reusing workflow configurations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations) —
  права вложенных workflow;
* [GitHub: Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use) —
  почему токену дают самое малое и что достаётся готовым действиям.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

От статьи 2 без изменений остаются `pom.xml`, `Request`, `Git`, `Verdict`,
`Rule`, `NoEnvFile`, `NoWipMark`, `NoConflictMarkers`, `TestRepo`,
`GateTest`, `lavka.sh` и `.gitignore`. Новые файлы — `RightsByTable`,
`zayavka.sh` и `dvojnik.sh`.

```java
// src/main/java/example/vorota/RightsByTable.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import org.yaml.snakeyaml.Yaml;

/** Токен задачи получает ровно те права, что нужны её шагам по таблице. */
public class RightsByTable implements Rule {

    /** Строка таблицы: шаг, его права и зачем они. Готовое действие и чужой workflow — по имени из uses. */
    record Need(String step, Map<String, String> permissions, String reason) {
    }

    static final List<Need> TABLE = List.of(
            new Need("actions/checkout", Map.of("contents", "read"), "скачать код"),
            new Need("actions/setup-java", Map.of(), "ставит JDK, репозиторий не читает"),
            new Need("Собрать ворота", Map.of(), "Maven не спрашивает GitHub"),
            new Need("Спросить правила", Map.of(), "правилам хватает git"),
            new Need("Спросить о заявке", Map.of("issues", "read"), "узнать, открыта ли она"),
            new Need("gorod/vorota/.github/workflows/gates.yml", Map.of("contents", "read", "issues", "read"),
                    "столько просят его задачи"));

    private static final List<String> ORDER = List.of("none", "read", "write");

    @Override
    public String name() {
        return "права по таблице";
    }

    @Override
    public Verdict check(Request request) {
        List<String> found = new ArrayList<>();
        int seen = 0;
        for (String file : workflows(request)) {
            Map<String, Object> workflow = new Yaml().load(request.text(file));
            for (Map.Entry<String, Object> entry : map(workflow.get("jobs")).entrySet()) {
                Map<String, Object> job = map(entry.getValue());
                Object given = job.getOrDefault("permissions", workflow.get("permissions"));
                problems(steps(job), given).forEach(problem -> found.add(entry.getKey() + ": " + problem));
                seen++;
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("просмотрено задач: " + seen);
        }
        return Verdict.red(String.join("; ", found));
    }

    private static List<String> problems(List<String> steps, Object given) {
        if (!(given instanceof Map<?, ?> rights)) {
            return List.of(given == null ? "права не названы" : "права не перечислены: " + given);
        }
        List<String> found = new ArrayList<>();
        Map<String, String> total = new TreeMap<>();
        for (String step : steps) {
            Need need = TABLE.stream().filter(n -> n.step().equals(step)).findFirst().orElse(null);
            if (need == null) {
                found.add("в таблице нет шага «" + step + "»");
                continue;
            }
            need.permissions().forEach((right, level) -> {
                if (less(rights.get(right), level)) {
                    found.add("не хватает " + right + ": " + level + " — «" + step + "»: " + need.reason());
                }
                total.merge(right, level, (a, b) -> less(a, b) ? b : a);
            });
        }
        rights.forEach((right, level) -> {
            if (less(total.get(right), level)) {
                found.add("лишнее " + right + ": " + level);
            }
        });
        return found;
    }

    /** Права a меньше, чем b. Не названо — всё равно что none. */
    private static boolean less(Object a, Object b) {
        return ORDER.indexOf(a == null ? "none" : a) < ORDER.indexOf(b);
    }

    /** Шаги задачи по именам. Вызов чужого workflow — задача из одного шага. */
    private static List<String> steps(Map<String, Object> job) {
        if (job.containsKey("uses")) {
            return List.of(nameOf(job));
        }
        return ((List<?>) job.get("steps")).stream().map(step -> nameOf(map(step))).toList();
    }

    private static String nameOf(Map<String, Object> step) {
        if (step.containsKey("uses")) {
            return step.get("uses").toString().split("@")[0];
        }
        return step.getOrDefault("name", step.get("run")).toString();
    }

    private static List<String> workflows(Request request) {
        String output = Git.run(request.repo(),
                "ls-tree", "-z", "--name-only", request.head(), ".github/workflows/");
        return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> map(Object yaml) {
        return (Map<String, Object>) yaml;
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
            new RightsByTable());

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

В `ControlTest` прибавились одиннадцать образцов и три маленьких метода
к ним:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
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

    private static final String CHECK = ".github/workflows/check.yml";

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

            new Sample("права по таблице", "workflow не привезли",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").request("Латте 270", ""),
                    Verdict.green("просмотрено задач: 0")),
            new Sample("права по таблице", "свой check.yml",
                    workflow(ownCheck()),
                    Verdict.green("просмотрено задач: 1")),
            new Sample("права по таблице", "прав ровно столько",
                    workflow(job("permissions: {contents: read, issues: read}")),
                    Verdict.green("просмотрено задач: 1")),
            new Sample("права по таблице", "забыли право на заявки",
                    workflow(job("permissions: {contents: read}")),
                    Verdict.red("gates: не хватает issues: read "
                            + "— «Спросить о заявке»: узнать, открыта ли она")),
            new Sample("права по таблице", "назвали заявки, потеряли код",
                    workflow(job("permissions: {issues: read}")),
                    Verdict.red("gates: не хватает contents: read — «actions/checkout»: скачать код")),
            new Sample("права по таблице", "лишняя запись",
                    workflow(job("permissions: {contents: write, issues: read}")),
                    Verdict.red("gates: лишнее contents: write")),
            new Sample("права по таблице", "все права одним словом",
                    workflow(job("permissions: write-all")),
                    Verdict.red("gates: права не перечислены: write-all")),
            new Sample("права по таблице", "права не названы",
                    workflow(job("")),
                    Verdict.red("gates: права не названы")),
            new Sample("права по таблице", "шаг, которого нет в таблице",
                    workflow(job("permissions: {contents: read, issues: read}")
                            + "      - name: Отправить отчёт\n"),
                    Verdict.red("gates: в таблице нет шага «Отправить отчёт»")),
            new Sample("права по таблице", "права у файла, а задач две",
                    workflow("permissions: {contents: read, issues: read}\n" + job("") + """
                              sborka:
                                steps:
                                  - uses: actions/checkout@v7
                                  - name: Собрать ворота
                            """),
                    Verdict.red("sborka: лишнее issues: read")),
            new Sample("права по таблице", "вызов ворот без права на заявки",
                    workflow("""
                            jobs:
                              gates:
                                permissions: {contents: read}
                                uses: gorod/vorota/.github/workflows/gates.yml@v1
                            """),
                    Verdict.red("gates: не хватает issues: read "
                            + "— «gorod/vorota/.github/workflows/gates.yml»: столько просят его задачи")));

    /** Пул-реквест, который привёз такой check.yml. */
    private static Function<TestRepo, Request> workflow(String text) {
        return lavka -> lavka.commit(CHECK, text).request("Ворота", "");
    }

    /** Задача из двух шагов с такой строкой permissions. */
    private static String job(String permissions) {
        return """
                jobs:
                  gates:
                    %s
                    steps:
                      - uses: actions/checkout@v7
                      - name: Спросить о заявке
                """.formatted(permissions);
    }

    /** Настоящий check.yml песочницы: правило смотрит и на него. */
    private static String ownCheck() {
        try {
            return Files.readString(Path.of(CHECK));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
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

В `check.yml` убери строки с минусом и добавь строки с плюсом. Права
уехали из файла в задачу, а в конце появился новый шаг:

```diff
# .github/workflows/check.yml: что поменять
     types: [opened, synchronize, reopened, edited]
 
-permissions:
-  contents: read
+permissions: {}
 
 jobs:
…
     runs-on: ubuntu-24.04
     timeout-minutes: 10
+    permissions:
+      contents: read
+      issues: read
     steps:
       - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
…
           PR_DESCRIPTION: ${{ github.event.pull_request.body }}
         run: java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD
+      - name: Спросить о заявке
+        if: ${{ !cancelled() }}
+        env:
+          GH_TOKEN: ${{ github.token }}
+          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
+        run: bash zayavka.sh
```

```bash
#!/usr/bin/env bash
# zayavka.sh — открыта ли первая заявка из описания: 0 — зелёное, 1 — красное, 2 — не проверено
set -euo pipefail

if [[ ! $PR_DESCRIPTION =~ \#([0-9]+) ]]; then
    echo "зелёное · заявка открыта — в описании заявок нет"
    exit 0
fi
number=${BASH_REMATCH[1]}

mkdir -p target
if ! state=$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state 2>target/gh.txt); then
    echo "не проверено · заявка открыта — #$number, $(head -n 1 target/gh.txt)"
    exit 2
fi
if [ "$state" != open ]; then
    echo "красное · заявка открыта — #$number закрыта"
    exit 1
fi
echo "зелёное · заявка открыта — #$number"
```

```bash
#!/usr/bin/env bash
# dvojnik.sh — кладёт в target/dvojnik двойника gh: он отвечает по правам из переменной PRAVA
set -euo pipefail

mkdir -p target/dvojnik
cat >target/dvojnik/gh <<'GH'
#!/usr/bin/env bash
# Заявка 12 открыта, 13 закрыта. Без права issues — отказ теми же словами, что у настоящей gh.
if [[ ${PRAVA:-} != *"issues: read"* && ${PRAVA:-} != *"issues: write"* ]]; then
    echo "gh: Resource not accessible by integration (HTTP 403)" >&2
    exit 1
fi
case "$*" in
    *"/issues/12 "*) echo open ;;
    *"/issues/13 "*) echo closed ;;
    *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
GH
chmod +x target/dvojnik/gh
echo "Готово: target/dvojnik/gh"
```
