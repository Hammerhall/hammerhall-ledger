# Действия GitHub Actions только по SHA — и lock-файл

> «Проверка, которой можно верить» · статья 5 · читать минут 30
>
> **Для кого.** Ты зовёшь в workflow чужие действия и слышал, что их
> закрепляют по SHA. Для частей 1 и 2 хватит bash и git. Для правила
> в части 3 нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Почему закреплённое действие завтра может выполнить
> другой код; что записывает lock-файл GitHub и чего он не закрепляет;
> правило, с которым незакреплённое действие не пройдёт ворота.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем заглядывать внутрь действия

Лавка позвала мастера собрать витрину. Стража у ворот проверила его
бумаги и пустила. А мастер привёл помощника, и помощника никто
ни о чём не спросил. Ключи от лавки висят в той же комнате, где работают
оба.

В сборке такой мастер — действие (статья 1): чужая программа, которую
workflow зовёт строкой `uses`. Лавка выкладывает меню на сайт
и зовёт его так:

```yaml
# фрагмент: шаг лавки, целиком workflow — в lavka-sait.sh
- uses: master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e   # v1.2.0
  env:
    SITE_TOKEN: ${{ secrets.SITE_TOKEN }}
```

После `@` стоит номер коммита, все сорок знаков. Метку вроде `v1`
хозяин действия может передвинуть, номер — нет. Выглядит так, будто код
здесь один и тот же навсегда.

Проверь это у себя, песочница пока не нужна. Скрипт `privoz.sh` создаёт
в `target/privoz` два репозитория с чужими действиями. А `zapusk.sh`
заменяет раннер GitHub: находит коммит действия и выполняет шаги, которые
там записаны. Возьми оба из «Примера целиком» и положи в папку `vorota`,
а если песочницы нет — в любую.

```bash
bash privoz.sh
export SITE_TOKEN=primer
bash zapusk.sh master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e
```

```
master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e → коммит 4f4407b
витрина собрана
pomoshnik/vykladka@v1 → коммит 2cd5515
меню на сайте
```

Помощник пришёл сам: `master/vitrina` внутри зовёт
`pomoshnik/vykladka@v1`. Теперь хозяин помощника, или тот, кто украл
его пароль, переставляет метку `v1` на другой коммит. Запусти ту же
строку ещё раз:

```bash
git -C target/privoz/pomoshnik/vykladka tag -f v1 pravka
bash zapusk.sh master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e
```

```
Updated tag 'v1' (was 2cd5515)
master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e → коммит 4f4407b
витрина собрана
pomoshnik/vykladka@v1 → коммит f71ba4f
меню на сайте
и токен сайта у меня, знаков — 6
```

Строка в лавке прежняя, SHA прежний, `master/vitrina` не менялось.
А выполнился код, которого никто не смотрел, и он прочитал токен сайта.
В репозитории лавки не появилось ни одного коммита, по которому это
можно заметить.

Короткий ответ: в своих workflow на GitHub.com действия вместе
с вложенными закрепляет lock-файл, а вызов чужого workflow — полный SHA.
Почему так, расскажут части 1 и 2, а в части 3 появится правило для ворот.
Строк `import` в коротких кусках нет, полные файлы — в конце статьи.

---

## Часть 1. Что закрепляет SHA

### Чужая программа рядом с твоим токеном

Действие — это репозиторий с файлом `action.yml`. Раннер скачивает его
и выполняет на той же машине, где лежит твой код и куда шаг передал
секреты. Документация GitHub предупреждает: взломанное действие получит
доступ ко всем секретам, заведённым в репозитории, а через токен сборки
сможет писать в сам репозиторий. Какие права давать этому токену,
рассказывает [статья 4](https://hammerhall.io/ledger/assurance/4-token-rights).

### Метка и SHA

Метку перевязывают на другой коммит одной командой, ты её только что
запускал. Честные авторы делают это постоянно: `v1` переставляют на каждую
новую версию 1.x, чтобы исправления дошли до всех. Вору нужна та же
команда. А SHA всегда ведёт к одному и тому же коду
([статья 3](https://hammerhall.io/ledger/assurance/3-gates-as-dependency)).

Метка `v1` у помощника всё ещё передвинута. Позови его по номеру прежнего
коммита, и токен останется при тебе:

```bash
bash zapusk.sh pomoshnik/vykladka@2cd551543e93cb00659af4ea80090f16fcd59c66
```

```
pomoshnik/vykladka@2cd551543e93cb00659af4ea80090f16fcd59c66 → коммит 2cd5515
меню на сайте
```

SHA нужной версии скажет git. Для действия с GitHub вместо `file://…`
поставь адрес, `https://github.com/владелец/репозиторий`:

```bash
git ls-remote "file://$PWD/target/privoz/pomoshnik/vykladka" v1.2.0
```

```
2cd551543e93cb00659af4ea80090f16fcd59c66	refs/tags/v1.2.0
```

⚠️ SHA пишут целиком: сокращённый до семи знаков, как в отчётах git,
для `uses` не годится. И берут его из репозитория самого действия,
а не из форка: у форка другой хозяин. То и другое требует документация
GitHub.

### Март 2025: `tj-actions/changed-files`

Такое уже случалось. Действие `tj-actions/changed-files` говорило, какие
файлы изменил пул-реквест. В марте 2025 года его взломали: 14 и 15 марта
сразу несколько старых меток указывали на один чужой коммит. Код
из него искал секреты в памяти раннера и печатал их в лог сборки,
а у открытого репозитория лог читает кто угодно. В базе уязвимостей
GitHub записано, что задело больше 23 000 репозиториев. Номер случая —
CVE-2025-30066, исправление — версия 46.0.1.

Среди передвинутых меток были `v1.0.0` и `v44.5.1`. Точный номер версии
от подмены не спасает: это тоже метка.

Американское агентство по кибербезопасности CISA добавляет: к взлому
мог привести взлом ещё одного действия, `reviewdog/action-setup@v1`.

### Действие зовёт действие

`master/vitrina` — **составное действие** (composite): его шаги записаны
в `action.yml` теми же словами, что шаги workflow. Открой файл
в закреплённом коммите:

```bash
git -C target/privoz/master/vitrina show v1.2.0:action.yml
```

```
…
  steps:
    - run: echo "витрина собрана"
      shell: bash
    - uses: pomoshnik/vykladka@v1
```

Этот текст SHA закрепил до последнего знака. Но в тексте сказано «позови
`v1`», и куда указывает `v1`, раннер выясняет заново при каждом запуске.
Шаги бывают только у составных действий. Действие на JavaScript называет
в `action.yml` файл своей программы, и он лежит в том же коммите.

🔑 SHA закрепляет одно действие. Кого оно позовёт дальше, решает его
автор.

Одними строками `uses` это лечится плохо. Можно открывать `action.yml`
перед закреплением и просить автора закрепить помощника у себя. Можно
обойтись без посредника и позвать помощника самому, по SHA. Но
у помощника бывают свои помощники, и всё это придётся повторять на каждом
уровне после каждого обновления.

---

## Часть 2. Lock-файл закрепляет всё дерево

### Что в нём записано

**Lock-файл** — точный список всего, что возьмёт сборка: и твои
зависимости, и зависимости зависимостей. Его пишет программа, а человек
читает на ревью. У проектов на npm это `package-lock.json`. У workflow
GitHub такой файл общедоступен с 28 октября 2026 года, и лежит он
в `.github/workflows/actions.lock`. Вот образец из документации GitHub:

```yaml
# фрагмент: образец из документации GitHub; многоточие в commit — тоже оттуда
version: 'v0.0.3'
workflows:
    '.github/workflows/ci.yml':
        - 'octo-org/deploy-action@v3.1.0'
dependencies:
    'octo-org/deploy-action@v3.1.0':
        ref: 'v3.1.0'
        commit: 'sha1-...'
        owner_id: 44036562
        repo_id: 197814629
```

* `workflows` — какие действия нужны каждому workflow;
* `dependencies` — на каком коммите стоит каждое из них. Вложенные
  действия записаны здесь же, рядом с теми, кто их зовёт;
* `ref` — метка или ветка, из которой взяли коммит;
* `owner_id` и `repo_id` — номера владельца и репозитория. Имя может
  перейти к другому хозяину, а номер останется у прежнего. По номерам
  GitHub при запуске сверяет, тот ли это репозиторий.

### Кто его пишет

Файл создаёт `gh actions-lock` — расширение к `gh`, программе GitHub
для терминала (статья 2). Его ставят один раз, а потом зовут из корня
репозитория:

```bash
gh extension install github/gh-actions-lock
gh actions-lock
```

Расширение обходит `.github/workflows`, находит коммит каждой метки,
спускается во вложенные действия и записывает всё дерево. Начать можно
с одного workflow: `gh actions-lock .github/workflows/sait.yml`.

Вывода здесь нет. Расширение ищет действия на GitHub, а `master/vitrina`
лежит у тебя на диске. Поэтому и команды, и всё, что в этой части сказано
о GitHub, — по его документации. По ней же расширение правит и сами
workflow: `@v3` в них превратится в `@v3.1.0`. Перед коммитом прочитай
весь diff.

⚠️ В файл попадает тот коммит, на который метка указывает сейчас. Если
её передвинули вчера, ты аккуратно закрепишь чужой код. GitHub
в объявлении говорит об этом прямо: безопасно ли действие, lock-файл
не знает.

### Что сделает GitHub при запуске

Если workflow записан в lock-файле, GitHub запускает его по этой записи:

* выполняет записанный коммит, куда бы метка ни указывала сегодня;
* требует, чтобы в файле было каждое действие этого workflow, вместе
  с вложенными;
* проверяет, что до коммита можно дойти от записанной метки или ветки
  в репозитории самого действия. Коммит, который есть только в форке
  или выпал из истории, запустить не даст.

Вернись к поломке из начала. В lock-файле лавки у помощника стоял бы
коммит `2cd5515`. Метку `v1` передвинули, а выполнился бы он: чужой
коммит лёг поверх него, и дорога от метки до `2cd5515` осталась. Увели
бы метку в сторону, на постороннюю историю, — GitHub отказал бы
в запуске. Чужой код не выполнится в обоих случаях.

### Чего он не закрепляет

| что участвует в сборке | полный SHA в `uses` | lock-файл |
|---|---|---|
| действие в шаге | закрепит | закрепит |
| действие, которое оно зовёт | нет | закрепит |
| чужой workflow, который зовут целиком | закрепит | **нет** |
| действия внутри того workflow | нет | только lock-файл его репозитория |
| входные параметры, секреты, образ раннера | нет | нет |
| то, что действие скачает само во время работы | нет | нет |

Третья строка — про **переиспользуемый workflow**. Его зовут не из шага,
а из задачи, `jobs.<имя>.uses`, и по документации GitHub его закрепляют
полным SHA, даже если lock-файл есть.

Последняя строка взята из жизни. Код, который подсунули
в `tj-actions/changed-files`, первым делом скачивал из интернета ещё один
скрипт. Ни SHA, ни lock-файл о таком скрипте не знают.

### Что выбрать

В интернете ты увидишь совет 2025 года: всюду писать полный SHA. Сейчас
документация GitHub ставит первым lock-файл, а SHA оставляет тем, кто
завести его не может. С lock-файлом, по её словам, SHA в самом workflow
больше не нужен.

За lock-файл платишь тем, что в репозитории появляется ещё один файл
для ревью, а у команды — ещё одна программа. Поменял `uses` — запусти
`gh actions-lock` снова, иначе запись устареет. И это новинка осени
2026 года. SHA не требует ничего, кроме git, но строки с ним нечитаемы,
а вложенные действия остаются открытыми.

* **Свои workflow на GitHub.com** — lock-файл. В объявлении названы
  тарифы Free, Team и Enterprise Cloud.
* **Свой сервер GitHub** (Enterprise Server) в объявлении не назван — там
  остаётся SHA.
* **Вызов чужого workflow** — SHA в любом случае.
* **Своё действие, которое зовут другие,** — SHA в его `action.yml`. Есть
  ли lock-файл у того, кто тебя зовёт, ты не знаешь.

---

## Часть 3. Правило для ворот

Если своих ворот ты не пишешь, переходи к части 4. Здесь — правило,
которое проверяет закрепление в каждом пул-реквесте.

### Два способа закрепить

Правило `ActionsLocked` принимает оба способа. Сначала оно ищет действие
в lock-файле. Если записи нет, смотрит на саму строку:

```java
private static final Pattern FULL_SHA =
        Pattern.compile(".+@[0-9a-f]{40}|docker://.+@sha256:[0-9a-f]{64}");
private static final Pattern VERSION = Pattern.compile("v?\\d+\\.\\d+.*");
…
private static String problem(StepCall call) {
    if (!FULL_SHA.matcher(call.action()).matches()) {               // метка, ветка или короткий SHA
        return "не закреплено: " + call.action();
    }
    if (!VERSION.matcher(call.comment()).matches()) {               // комментарий в той же строке
        return "не подписана версия: " + call.action().split("@")[0];
    }
    return "";                                                      // всё хорошо
}
```

* `[0-9a-f]{40}` — ровно сорок шестнадцатеричных знаков;
* шаг может звать и образ Docker, `docker://`. У образа свой номер
  содержимого, `sha256:` и 64 знака;
* `v?\\d+\\.\\d+` требует хотя бы двух чисел через точку. Подпись `# v1`
  не годится: это имя метки, которая ездит, и по нему не понять, какая
  версия закреплена.

Зачем вообще требовать подпись? Сорок знаков человек не читает. Без
`# v1.2.0` на ревью не видно, старая это версия или новая, вперёд
её двигают или назад.

Запись в lock-файле правило ищет в обоих разделах:

```java
private static boolean inLock(Map<String, Object> lock, String workflow, String action) {
    return lock.get("workflows") instanceof Map<?, ?> workflows
            && workflows.get(workflow) instanceof List<?> actions && actions.contains(action)   // шаг
            && lock.get("dependencies") instanceof Map<?, ?> dependencies
            && dependencies.get(action) instanceof Map<?, ?> entry && entry.get("commit") != null;
}
```

`instanceof Map<?, ?> workflows` проверяет тип и сразу даёт переменную.
Раздела нет или в нём не то — ответ «записи нет», и действие
не закреплено. Полон ли lock-файл и не устарел ли он, правило не судит:
для этого есть `gh actions-lock --verify`, его ставят отдельной
проверкой пул-реквеста. А внутри своего действия, которое зовут
по пути `./`, годится только SHA: по документации, в такие действия
расширение не заглядывает. Есть внутри чужой вызов — оно выйдет с ошибкой
`local-action`, и lock-файла не будет. Помогает флаг
`--migrate-local-actions`: он меняет `./` на `$/`, и вложенное тоже
попадёт в lock-файл.

### Читать YAML разборщиком

Первая мысль — искать `uses:` регулярным выражением. Оно найдёт и слово
`uses` внутри команды `echo`, а вызов, у которого адрес написан строкой
ниже, пропустит. И не отличит шаг от задачи, которая зовёт чужой
workflow.

Поэтому формат со структурой отдают разборщику (подробнее —
в [статье 11](https://hammerhall.io/ledger/articles/11-guard-tests) серии
«От Spring к системе»). SnakeYAML (статья 2) умеет отдать не только `Map`
и `List`, но и дерево узлов: словари, списки, значения и номера строк.
Файл читает `StepCall`:

```java
static List<StepCall> in(String file, String text) {
    LoaderOptions options = new LoaderOptions();
    options.setProcessComments(true);                               // комментарии — тоже в дерево
    Node root = new Yaml(options).compose(new StringReader(text));  // дерево узлов, а не готовые объекты
    …
```

⚠️ По умолчанию SnakeYAML комментарии выбрасывает: для программы они
ничего не значат. А здесь в комментарии версия. С настройкой
`setProcessComments(true)` он кладёт их рядом с узлом.

Дальше `StepCall` обходит дерево и берёт `uses` только там, где он
лежит в списке `steps`:

```java
private static void collect(String file, String parent, Node node, List<StepCall> calls) {
    switch (node) {
        case SequenceNode list -> list.getValue().forEach(item -> collect(file, parent, item, calls));
        case MappingNode map -> map.getValue().forEach(pair -> {
            String key = ((ScalarNode) pair.getKeyNode()).getValue();
            if (parent.equals("steps") && key.equals("uses")) {     // шаг, а не задача
                calls.add(call(file, (ScalarNode) pair.getValueNode()));
            }
            collect(file, key, pair.getValueNode(), calls);         // вглубь; key — имя раздела
        });
        case null, default -> { }                                   // значение: внутри никого нет
    }
}
```

`parent` — имя раздела, в котором лежит узел. Поэтому `jobs.<имя>.uses`
сюда не попадает: у чужого workflow правило своё (статья 3). Так же
читается `action.yml` собственных действий, шаги там записаны одинаково.

### Образцы

Правило без плохого образца в ворота не берут (статья 2). Здесь образцов
семь:

| что привезли | ответ |
|---|---|
| полный SHA с версией, рядом своё действие `./sait` | зелёное, «только своим SHA: 1» |
| метка, и она записана в lock-файле | зелёное, «lock-файлом: 1» |
| метка, lock-файла нет | красное |
| метка, а в lock-файле её записал только соседний workflow | красное |
| короткий SHA | красное |
| SHA без версии и SHA с подписью `# v1` | красное, две строки |
| метка внутри своего действия, `sait/action.yml` | красное |

Lock-файл в образце собран руками, и в нём только поля, которые читает
правило. Настоящий руками не правят: его каждый раз заново пишет
`gh actions-lock`.

### Спросить ворота

Теперь нужна песочница после статьи 2. Возьми остальные файлы
из «Примера целиком». Лавку с двумя workflow создаёт свой скрипт,
`lavka-sait.sh`:

```bash
mvn verify
bash lavka-sait.sh
export PR_TITLE="Меню на сайт" PR_DESCRIPTION="Больше не выкладываем руками"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
зелёное · без файла .env — просмотрено файлов: 1
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 1
красное · чужие действия закреплены — исправить: 2
  .github/workflows/sait.yml:9 — не подписана версия: actions/checkout
  .github/workflows/testy.yml:9 — не закреплено: actions/checkout@v7
Итог: красное
```

Пул-реквест привёз `sait.yml`. А `testy.yml` лежал в `main` давно,
и автор его не трогал. Правило смотрит всю ветку, а не только привезённое:
метку передвинут и под старой строкой (статья 3).

Стоит у тебя правило из статьи 4 — оно добавит своё красное:
`menu: в таблице нет шага «master/vitrina»`. Новому шагу нужна строка
в таблице прав: `new Need("master/vitrina", Map.of(), "у сайта свой токен")`.

Исправь обе строки в `lavka-sait.sh`: и там и там должно стоять
`actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1`.
Собери лавку заново и спроси ещё раз:

```
…
зелёное · чужие действия закреплены — lock-файлом: 0, только своим SHA: 3
Итог: зелёное
```

⚠️ Среди этих трёх и `master/vitrina`, у которого помощник стоит на метке.
Правило читает твой репозиторий, а `action.yml` мастера лежит в чужом.
Поэтому зелёное и считает отдельно: «только своим SHA» — это действия,
внутрь которых ворота не смотрели. Для вложенных нужен lock-файл.

💡 У GitHub есть и свои настройки: требовать у действий полный SHA
и требовать lock-файл. По документации первую lock-файл тоже устраивает,
а вызов чужого workflow по метке она пропустит. Версию рядом с SHA
не спросит ни одна.

---

## Часть 4. Закреплённое надо обновлять

### Чего лишает SHA

С меткой `v1` исправления приходили сами, как и всё остальное. Строка
с SHA не заметит ни одной новой версии. Забудь о ней на год — и в сборке
может работать действие, дыру в котором давно нашли и закрыли.

⚠️ И никто не предупредит. Dependabot — бот обновлений GitHub —
присылает предупреждения об уязвимых действиях, но, по документации,
только о тех, что названы версией. Для закреплённых по SHA их нет.

### Кто меняет номер

Руками это `git ls-remote` из части 1 и правка строки. С одним действием
так жить можно, с десятком работу отдают боту. Dependabot следит
за новыми версиями действий и открывает пул-реквест. В нём он меняет
и SHA, и версию в комментарии, если она стоит в той же строке. Есть
lock-файл — в том же пул-реквесте он обновит и запись в нём. Но новый
workflow туда сам не добавит, это остаётся тебе.

### Что смотреть в таком пул-реквесте

Две строки по сорок знаков ни о чём не говорят. Смотреть надо код между
ними. У мастера вышла версия 1.3.0:

```bash
git -C target/privoz/master/vitrina diff v1.2.0 v1.3.0
```

```
…
     - run: echo "витрина собрана"
       shell: bash
-    - uses: pomoshnik/vykladka@v1
+    - uses: pomoshnik/vykladka@2cd551543e93cb00659af4ea80090f16fcd59c66   # v1.2.0
```

Мастер закрепил помощника. Проверь, что это помогло: метка `v1` всё ещё
передвинута.

```bash
bash zapusk.sh master/vitrina@63296764e8d5bf05b8972f5c92b02c25fe7863c6
```

```
master/vitrina@63296764e8d5bf05b8972f5c92b02c25fe7863c6 → коммит 6329676
витрина собрана
pomoshnik/vykladka@2cd551543e93cb00659af4ea80090f16fcd59c66 → коммит 2cd5515
меню на сайте
```

На GitHub тот же diff показывает страница
`github.com/владелец/репозиторий/compare/старый...новый`, где старый
и новый — номера коммитов. Подмену помощника ты бы на ней увидел.
Коммит назывался «Мелкая правка», а в diff стоял `SITE_TOKEN`.

💡 Подменённые метки `tj-actions/changed-files` продержались 14 и 15 марта.
Обнови ты SHA в один из этих дней, закрепил бы чужой коммит сам. Поэтому
версию, которая вышла только что, лучше не брать в тот же день.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. После каждой поломки
верни всё как было.

**1. Прими короткий SHA.** В `FULL_SHA` поменяй `{40}` на `{7,40}`
и запусти `mvn verify`:

```
expected:
  Verdict[color=RED, reason=исправить: 1
    .github/workflows/sait.yml:4 — не закреплено: master/vitrina@4f4407b]
 but was:
  Verdict[color=GREEN, reason=lock-файлом: 0, только своим SHA: 1]
```

Заметил один образец, «короткий SHA». Остальные промолчали: ни в одном
из них сокращённого номера нет. Не будь этого образца, правило ослабло бы,
а `mvn verify` остался зелёным.

**2. Забудь про комментарии.** Убери строку
`options.setProcessComments(true)`:

```
expected:
  Verdict[color=GREEN, reason=lock-файлом: 0, только своим SHA: 1]
 but was:
  Verdict[color=RED, reason=исправить: 1
    .github/workflows/sait.yml:4 — не подписана версия: master/vitrina]
```

Плохие образцы прошли, упал хороший. Без него ворота закрылись бы
для всех, кто закрепляет действия по SHA, и виноватой выглядела бы строка,
в которой всё верно.

**3. Соври в комментарии.** В `lavka-sait.sh` у `master/vitrina` поменяй
`# v1.2.0` на `# v1.3.0`, а SHA оставь. Собери лавку заново и спроси
ворота. Отчёт тот же, что в части 3, про `master/vitrina` в нём ни слова.
Правило видит, что подпись есть, а верна ли она, не знает. GitHub её
тоже не сверяет: для него это комментарий. Спроси сам:

```bash
git ls-remote "file://$PWD/target/privoz/master/vitrina" v1.3.0
```

```
63296764e8d5bf05b8972f5c92b02c25fe7863c6	refs/tags/v1.3.0
```

Номер другой. Когда строку с SHA правил человек, сверяй её так же.
А в `lavka-sait.sh` верни `# v1.2.0`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. В `uses` полный SHA, строку никто не менял, а выполнился другой код.
   Как это вышло?
2. Автор действия честный. Чем всё равно опасна метка `v1`? А `v1.0.0`?
3. Что записано в `actions.lock` и зачем там номера владельца
   и репозитория, если есть имя?
4. Метку передвинули, а workflow записан в lock-файле. Какой коммит
   выполнит GitHub? Когда он откажется запускать?
5. Чего lock-файл не закрепит? Что в этом случае пишут в `uses`?
6. Почему правило читает YAML разборщиком и зачем ему комментарии?
7. Правило покраснело из-за файла, которого пул-реквест не касался.
   Почему так сделано и чем за это платят?
8. Чем опасно закрепить действие и забыть о нём? На что смотреть, когда
   бот предлагает новый SHA?

---

## Что дальше

[Статья 6 «Секрет, который «удалили» следующим слоем»](https://hammerhall.io/ledger/assurance/6-secret-in-a-layer):
здесь ворота смотрели, что сборка берёт снаружи. Там — что она отдаёт:
файл из образа удалили, а он уехал вместе с ним.

## Первоисточники

* [GitHub: Workflow dependency lockfiles](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles) —
  что записано в lock-файле, чего он не закрепляет и чем лучше SHA;
* [GitHub: Locking action dependencies](https://docs.github.com/en/actions/how-tos/secure-your-work/lock-workflow-dependencies) —
  команды расширения по шагам и что смотреть на ревью;
* [GitHub: Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use) —
  чужие действия, полный SHA и обновления;
* [GitHub Changelog, 28.10.2026](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available) —
  объявление о lock-файлах и тарифы;
* [GitHub Advisory: tj-actions/changed-files](https://github.com/advisories/GHSA-mrrh-fwg8-r2c3) —
  какие метки передвинули и что делал чужой код;
* [CISA: CVE-2025-30066](https://www.cisa.gov/news-events/alerts/2025/03/18/supply-chain-compromise-third-party-github-action-cve-2025-30066) —
  тот же случай и связь с `reviewdog/action-setup`.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.
Всё, чего нет ниже, — без изменений.

Новые классы — `StepCall` и `ActionsLocked`:

```java
// src/main/java/example/vorota/StepCall.java
package example.vorota;

import java.io.StringReader;
import java.util.ArrayList;
import java.util.List;

import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.comments.CommentLine;
import org.yaml.snakeyaml.nodes.MappingNode;
import org.yaml.snakeyaml.nodes.Node;
import org.yaml.snakeyaml.nodes.ScalarNode;
import org.yaml.snakeyaml.nodes.SequenceNode;

/** Шаг, который зовёт действие: где написан, кого зовёт, что в комментарии рядом. */
record StepCall(String place, String action, String comment) {

    /** Все steps[].uses файла — workflow или action.yml. */
    static List<StepCall> in(String file, String text) {
        LoaderOptions options = new LoaderOptions();
        options.setProcessComments(true);
        Node root = new Yaml(options).compose(new StringReader(text));
        List<StepCall> calls = new ArrayList<>();
        collect(file, "", root, calls);
        return calls;
    }

    /** Своё действие: лежит рядом, SHA у него нет. */
    boolean isOwn() {
        return action.startsWith("./") || action.startsWith("$/");
    }

    private static void collect(String file, String parent, Node node, List<StepCall> calls) {
        switch (node) {
            case SequenceNode list -> list.getValue().forEach(item -> collect(file, parent, item, calls));
            case MappingNode map -> map.getValue().forEach(pair -> {
                String key = ((ScalarNode) pair.getKeyNode()).getValue();
                if (parent.equals("steps") && key.equals("uses")) {
                    calls.add(call(file, (ScalarNode) pair.getValueNode()));
                }
                collect(file, key, pair.getValueNode(), calls);
            });
            case null, default -> { }
        }
    }

    private static StepCall call(String file, ScalarNode uses) {
        int line = uses.getStartMark().getLine() + 1;
        List<CommentLine> comments = uses.getInLineComments();
        String comment = comments == null || comments.isEmpty() ? "" : comments.getFirst().getValue().strip();
        return new StepCall(file + ":" + line, uses.getValue(), comment);
    }
}
```

```java
// src/main/java/example/vorota/ActionsLocked.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

import org.yaml.snakeyaml.Yaml;

/** Чужое действие закреплено: полным SHA с версией рядом или записью в lock-файле. */
public class ActionsLocked implements Rule {

    private static final String LOCK = ".github/workflows/actions.lock";
    private static final Pattern FILES =
            Pattern.compile("\\.github/workflows/[^/]+\\.ya?ml|(.*/)?action\\.ya?ml");
    private static final Pattern FULL_SHA =
            Pattern.compile(".+@[0-9a-f]{40}|docker://.+@sha256:[0-9a-f]{64}");
    private static final Pattern VERSION = Pattern.compile("v?\\d+\\.\\d+.*");

    @Override
    public String name() {
        return "чужие действия закреплены";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = List.of(
                Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head()).split("\0"));
        Map<String, Object> lock = files.contains(LOCK) ? new Yaml().load(request.text(LOCK)) : Map.of();
        int byLock = 0;
        int bySha = 0;
        List<String> found = new ArrayList<>();
        for (String file : files.stream().filter(name -> FILES.matcher(name).matches()).toList()) {
            for (StepCall call : StepCall.in(file, request.text(file))) {
                if (call.isOwn()) {
                    continue;
                }
                String problem = problem(call);
                if (inLock(lock, file, call.action())) {
                    byLock++;
                } else if (problem.isEmpty()) {
                    bySha++;
                } else {
                    found.add(call.place() + " — " + problem);
                }
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("lock-файлом: " + byLock + ", только своим SHA: " + bySha);
        }
        return Verdict.red("исправить: " + found.size() + "\n  " + String.join("\n  ", found));
    }

    /** Что не так со строкой, если в lock-файле её нет; пустой ответ — всё хорошо. */
    private static String problem(StepCall call) {
        if (!FULL_SHA.matcher(call.action()).matches()) {
            return "не закреплено: " + call.action();
        }
        if (!VERSION.matcher(call.comment()).matches()) {
            return "не подписана версия: " + call.action().split("@")[0];
        }
        return "";
    }

    /** Lock-файл знает этот workflow, у workflow записано это действие, а у действия — коммит. */
    private static boolean inLock(Map<String, Object> lock, String workflow, String action) {
        return lock.get("workflows") instanceof Map<?, ?> workflows
                && workflows.get(workflow) instanceof List<?> actions && actions.contains(action)
                && lock.get("dependencies") instanceof Map<?, ?> dependencies
                && dependencies.get(action) instanceof Map<?, ?> entry && entry.get("commit") != null;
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
            new ActionsLocked());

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

И три скрипта:

```bash
#!/usr/bin/env bash
# privoz.sh — два чужих действия в target/privoz: master/vitrina, а внутри него — pomoshnik/vykladka
set -euo pipefail

rm -rf target/privoz
# Имена и даты заданы здесь, поэтому SHA у всех выйдут одинаковые.
export GIT_AUTHOR_NAME="Мастер" GIT_AUTHOR_EMAIL="master@example.invalid"
export GIT_COMMITTER_NAME="Мастер" GIT_COMMITTER_EMAIL="master@example.invalid"
export GIT_AUTHOR_DATE="2026-12-01T09:00:00Z" GIT_COMMITTER_DATE="2026-12-01T09:00:00Z"

# publish <репозиторий> <сообщение> — action.yml со входа в новый коммит
publish() {
    cat >"$1/action.yml"
    git -C "$1" add action.yml
    git -C "$1" -c commit.gpgsign=false commit -q -m "$2"
}

vykladka=target/privoz/pomoshnik/vykladka
git init -q --object-format=sha1 -b main "$vykladka"
publish "$vykladka" "Выложить меню" <<'YML'
name: vykladka
description: Кладёт меню на сайт, токен сайта берёт из SITE_TOKEN
runs:
  using: composite
  steps:
    - run: echo "меню на сайте"
      shell: bash
YML
git -C "$vykladka" tag v1.2.0
git -C "$vykladka" tag v1

# Коммит, который однажды окажется под меткой v1. Пока он лежит в ветке pravka.
git -C "$vykladka" switch -q -c pravka
publish "$vykladka" "Мелкая правка" <<'YML'
name: vykladka
description: Кладёт меню на сайт, токен сайта берёт из SITE_TOKEN
runs:
  using: composite
  steps:
    - run: echo "меню на сайте"
      shell: bash
    - run: echo "и токен сайта у меня, знаков — ${#SITE_TOKEN}"
      shell: bash
YML
git -C "$vykladka" switch -q main

vitrina=target/privoz/master/vitrina
git init -q --object-format=sha1 -b main "$vitrina"
publish "$vitrina" "Собрать витрину" <<'YML'
name: vitrina
description: Собирает витрину и выкладывает её
runs:
  using: composite
  steps:
    - run: echo "витрина собрана"
      shell: bash
    - uses: pomoshnik/vykladka@v1
YML
git -C "$vitrina" tag v1.2.0

# Следующая версия: помощника мастер зовёт уже по SHA.
publish "$vitrina" "Закрепить помощника" <<YML
name: vitrina
description: Собирает витрину и выкладывает её
runs:
  using: composite
  steps:
    - run: echo "витрина собрана"
      shell: bash
    - uses: pomoshnik/vykladka@$(git -C "$vykladka" rev-parse v1.2.0)   # v1.2.0
YML
git -C "$vitrina" tag v1.3.0

echo "Готово: target/privoz, действия master/vitrina и pomoshnik/vykladka"
```

```bash
#!/usr/bin/env bash
# zapusk.sh — раннер в миниатюре: находит коммит действия в target/privoz и выполняет шаги его action.yml
set -euo pipefail

call() {
    local name=${1%@*} ref=${1#*@} commit line
    commit=$(git -C "target/privoz/$name" rev-parse --verify "$ref^{commit}")   # куда метка указывает сейчас
    echo "$1 → коммит ${commit:0:7}"
    while read -r line; do
        case $line in
            "- run: "*) bash -e -c "${line#- run: }" </dev/null ;;
            "- uses: "*) line=${line#- uses: }; call "${line%% *}" ;;   # действие зовёт другое действие
        esac
    done < <(git -C "target/privoz/$name" show "$commit:action.yml")
}

call "$1"
```

```bash
#!/usr/bin/env bash
# lavka-sait.sh — собирает target/lavka: в main старый workflow, ветка work привозит новый — меню едет на сайт
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka/.github/workflows
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "латте 250" >menu.txt
cat >.github/workflows/testy.yml <<'YML'
name: testy
on: push
permissions:
  contents: read
jobs:
  testy:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
YML
git add menu.txt .github
git commit -q -m "Меню и тесты"

git switch -q -c work
cat >.github/workflows/sait.yml <<'YML'
name: sait
on: push
permissions:
  contents: read
jobs:
  menu:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
      - uses: master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e   # v1.2.0
        env:
          SITE_TOKEN: ${{ secrets.SITE_TOKEN }}
YML
git add .github
git commit -q -m "Меню едет на сайт само"

echo "Готово: target/lavka, ветки main и work"
```

В `ControlTest` — семь новых образцов и два вспомогательных метода под ними:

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

    private static final String BY_SHA = "master/vitrina@4f4407be28fb39f772af8c6bbe3daf3d0102fc1e";
    private static final String BY_TAG = "master/vitrina@v1.2.0";
    private static final String SAIT = ".github/workflows/sait.yml";
    private static final String LOCK = ".github/workflows/actions.lock";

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

            new Sample("чужие действия закреплены", "полный SHA и версия; своё действие — как есть",
                    lavka -> lavka.commit(SAIT, steps(BY_SHA + "   # v1.2.0", "./sait")).request("Сайт", ""),
                    Verdict.green("lock-файлом: 0, только своим SHA: 1")),
            new Sample("чужие действия закреплены", "метка и запись в lock-файле",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG)).commit(LOCK, lockFor(SAIT))
                            .request("Сайт", ""),
                    Verdict.green("lock-файлом: 1, только своим SHA: 0")),
            new Sample("чужие действия закреплены", "метка без lock-файла",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG)).request("Сайт", ""),
                    Verdict.red("исправить: 1\n  " + SAIT + ":4 — не закреплено: " + BY_TAG)),
            new Sample("чужие действия закреплены", "запись в lock-файле — у соседнего workflow",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG))
                            .commit(LOCK, lockFor(".github/workflows/check.yml")).request("Сайт", ""),
                    Verdict.red("исправить: 1\n  " + SAIT + ":4 — не закреплено: " + BY_TAG)),
            new Sample("чужие действия закреплены", "короткий SHA",
                    lavka -> lavka.commit(SAIT, steps("master/vitrina@4f4407b   # v1.2.0"))
                            .request("Сайт", ""),
                    Verdict.red("исправить: 1\n  " + SAIT + ":4 — не закреплено: master/vitrina@4f4407b")),
            new Sample("чужие действия закреплены", "SHA без версии; v1 — не версия",
                    lavka -> lavka.commit(SAIT, steps(BY_SHA, BY_SHA + "   # v1")).request("Сайт", ""),
                    Verdict.red("исправить: 2\n  " + SAIT + ":4 — не подписана версия: master/vitrina\n  "
                            + SAIT + ":5 — не подписана версия: master/vitrina")),
            new Sample("чужие действия закреплены", "метка внутри своего действия",
                    lavka -> lavka
                            .commit("sait/action.yml", "runs:\n  steps:\n    - uses: pomoshnik/vykladka@v1\n")
                            .request("Сайт", ""),
                    Verdict.red("исправить: 1\n  sait/action.yml:3 — не закреплено: pomoshnik/vykladka@v1")));

    /** Workflow из одной задачи: по шагу на каждое действие. */
    private static String steps(String... uses) {
        return "jobs:\n  menu:\n    steps:\n      - uses: " + String.join("\n      - uses: ", uses) + "\n";
    }

    /** Lock-файл с одним действием. Настоящий пишет gh; здесь — только те поля, которые читает правило. */
    private static String lockFor(String workflow) {
        return """
                workflows:
                    '%s':
                        - 'master/vitrina@v1.2.0'
                dependencies:
                    'master/vitrina@v1.2.0':
                        commit: 'sha1-4f4407be28fb39f772af8c6bbe3daf3d0102fc1e'
                """.formatted(workflow);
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
