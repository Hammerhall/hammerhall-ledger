# Проверка, которая никогда не краснеет: continue-on-error, tee и ещё три способа

> «Проверка, которой можно верить» · статья 2 · читать минут 25
>
> **Для кого.** Проверки на GitHub зелёные, а плохое всё равно проехало.
> Часть 1 понятна без подготовки. Чтобы повторить примеры, нужна песочница
> `vorota` из [статьи 1](https://hammerhall.io/ledger/assurance/1-check-before-merge);
> там же объяснены код выхода, шаг workflow и обязательная проверка.
>
> **Что будет.** Пять способов, которыми проверка молча зеленеет:
> `|| true`, `continue-on-error`, `| tee`, маска мимо файлов и отменённый
> прогон. Три сразу запустишь у себя. Тест, который требует от каждого
> правила плохой образец. И короткая проба самих ворот на GitHub.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем проверять проверку

Город поставил у ворот стражу. Месяц она каждое утро докладывала: «Всё
чисто». Потом начальник стражи пришёл посмотреть сам и увидел, что
смотровое окно заколочено со времён ремонта. Никто не врал: чужого
и правда не видели.

Статья 1 закончилась таким же докладом. Вот он ещё проще, на песочнице
после статьи 1:

```bash
export PR_TITLE="Латте 270" PR_DESCRIPTION="Подорожало зерно"
java -cp target/classes example.vorota.Gate target/lavka main main
```

```
зелёное · без файла .env
зелёное · без пометки WIP
Итог: зелёное
```

Ворота сравнили `main` с самим собой. Смотреть было не на что, а ответ —
«зелёное». В жизни так выходит, когда тот же шаг ставят ещё и на push
в `main`: ветка сравнивается с собой, и проверка зелёная каждый день.

Само правило исправно: на `.env` из лавки оно краснело. Подвело то, что
ему дали.

Ошибка в самом продукте обычно что-нибудь ломает, и её замечают. Ошибка
в проверке не ломает ничего, проверка просто перестаёт находить.
Снаружи это выглядит как порядок.

Если такая зелёная проверка у тебя уже есть и надо быстро понять, где она
молчит, начни с таблицы «Пять способов рядом» в конце части 1.

🔑 Зелёному верят, только если видели, как та же проверка краснеет.

О тестах с той же болезнью — статья
[«Тест, который ничего не проверяет»](https://hammerhall.io/ledger/testing/5-test-that-checks-nothing)
серии «От красного к зелёному». Здесь речь о проверке в CI: о шаге, его
коде выхода и отменённом прогоне.

---

## Часть 1. Пять способов молча зеленеть

Возьми из «Примера целиком» новый `lavka.sh`: в ветке `work` теперь ещё
и файл `config/kassa.yml` с маркером конфликта. Остальное пока оставь
от статьи 1 и создай лавку заново.

Шаг `run` GitHub на Linux по умолчанию запускает командой `bash -e`.
Повторить это просто: сохрани текст шага в файл `shag.sh` и позови его
так же.

```bash
bash -e shag.sh; echo $?
```

Число в последней строке каждого вывода напечатал `echo $?`. Это код
выхода шага.

### Дописали `|| true`

```bash
java -cp target/classes example.vorota.Gate target/lavka main work || true
```

```
красное · без файла .env — файл с паролями: .env
зелёное · без пометки WIP
Итог: красное
0
```

`||` в bash — «если не вышло, сделай вот это», а `true` всегда выходит
с нулём. Ворота сказали «красное», шаг ответил «зелёное». Такое
дописывают, когда проверка мешает: старых нарушений много, разберём
потом. Но у зелёного шага никто не открывает лог, и «потом» не наступает.

### Разрешили падать

```yaml
# фрагмент: так красный шаг не остановит никого
- name: Спросить правила
  continue-on-error: true
  run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

Это `|| true`, только словами GitHub. По документации шаг остаётся
упавшим, а задача идёт дальше и заканчивается зелёной. Обязательная
проверка — это задача, значит, и она пройдена.

Новое правило, к которому команда ещё не готова, ставь отдельной
задачей и не делай обязательной. Она будет честно краснеть и никого
не остановит.

### Инструмент не запустился

Отчёт ворот решили сохранить в файл. Для этого есть `tee`: она печатает
то, что ей передали, и заодно пишет в файл.

```bash
java -cp target/clases example.vorota.Gate target/lavka main work | tee report.txt
```

```
Error: Could not find or load main class example.vorota.Gate
Caused by: java.lang.ClassNotFoundException: example.vorota.Gate
0
```

В пути опечатка, и не сработало ни одно правило. Без `| tee` шаг
упал бы: Java вышла с кодом 1. Но код у цепочки команд один — от последней,
а `tee` со своей работой справилась: записала пустой отчёт. По той же
причине цепочка спрятала бы и настоящее красное.

Помогает строка `shell: bash` у шага. С ней GitHub запускает bash
с настройкой `pipefail`, и цепочка падает, если упала любая её часть.
⚠️ Без этой строки запускается тот же bash, но без `pipefail`.

### Маска ничего не нашла

**Маркер конфликта** — строка `<<<<<<<`, которую git оставляет в файле,
когда не смог сам соединить две правки. Человек должен выбрать одну
и убрать маркер, а иногда забывает. Поищем его в настройках:

```bash
if grep -rq '^<<<<<<< ' --include='*.yaml' target/lavka/config; then
    echo "остался маркер конфликта"
    exit 1
fi
```

Маркер лежит в `kassa.yml`, а маска ищет `.yaml`. Шаг не печатает
ничего и выходит с нулём. `grep` отвечает «не нашёл» и когда файлы
чистые, и когда ни один файл под маску не подошёл.

А теперь пусть папку переименовали: поставь в том же шаге
`target/lavka/settings`.

```
grep: target/lavka/settings: No such file or directory
0
```

Сам `grep` ответил честно, кодом 2. У него три ответа, как у правил
песочницы: 0 — нашёл, 1 — не нашёл, 2 — не справился. А `if` различает
только ноль и не ноль, и «не справился» попало туда же, куда
«не нашёл».

### Прогон отменили

**`gh`** (GitHub CLI) — GitHub в терминале. Через неё скрипт делает то,
что человек делает кнопками: открывает пул-реквест, смотрит проверки,
вливает. У себя её ставят отдельно, а на раннерах GitHub она уже есть.

Допустим, пул-реквесты вливает скрипт, и сначала он спрашивает
о проверках:

```bash
if gh pr checks 7 --required; then
    echo "проверки прошли, сливаю"
fi
```

Обязательную проверку в это время отменили. Скрипт ответил так:

```
gates	fail	41s	https://github.example/gorod/lavka/actions/runs/1
проверки прошли, сливаю
```

Напечатано `fail`, а код выхода — 0. Единицу `gh` отдаёт, когда проверка
упала, восьмёрку — когда ещё идёт. Отменённая не упала и уже не идёт.
Так ведёт себя `gh` 2.108.0, последняя на 24 декабря 2026 года. Вывод снят
без GitHub: вместо него команде отвечал **двойник** — маленькая программа
на том же компьютере, отсюда и адрес `github.example`. Сам GitHub
отменённую проверку пройденной не считает, а скрипт, который верит коду, —
считает.

💡 На странице `gh pr checks` описан код 8, а о коде при отменённой
проверке не сказано ничего. Решаешь что-то по коду чужой команды —
сначала узнай, какие коды она обещает.

Спрашивай не код, а исход каждой проверки:

```bash
answer=$(gh pr checks 7 --required --json bucket --jq 'length > 0 and all(.[]; .bucket == "pass")')
if [ "$answer" = true ]; then
    echo "проверки прошли, сливаю"
fi
```

В поле `bucket` исход записан словом, и отменённый прогон там —
`cancel`. А `length > 0` нужен затем, что «все проверки прошли» верно
и для пустого списка.

Бывает и обратная ошибка. Автор поправил заголовок, проверка пошла
заново, а прежний прогон отменили. Если считать красным любой отменённый
прогон, тревога будет зря: следующий прогон той же проверки зелёный.
Смотри на последний.

### Пять способов рядом

| как молчит | что видно в логе | чем лечить |
|---|---|---|
| дописали `true` | «красное», а шаг зелёный | убрать; правило не готово — отдельная необязательная задача |
| разрешили падать | упавший шаг в зелёной задаче | то же |
| инструмент не запустился | ошибка Java | `shell: bash` |
| маска ничего не нашла | ничего | сказать, сколько файлов смотрели, — часть 2 |
| прогон отменили | `fail`, а код 0 | спрашивать исход, а не код |

В четырёх случаях из пяти правда лежала в логе. Но совет «читайте логи»
не поможет: у зелёного шага их никто не открывает.

---

## Часть 2. «Не проверено» вместо тишины

### Пустой привоз

Во всех пяти случаях проверка нашла плохое или не состоялась, а наружу
ушло «хорошо». Начнём чинить со своего правила. Пул-реквест без
единого файла никто не открывает. Если список пуст, смотрят не туда:

```java
public List<String> changedFiles() {
    if (diff().isEmpty()) {                                          // не привезли ничего — смотрим не туда
        throw new IllegalStateException("в пул-реквесте не нашлось ни одного файла");
    }
    return diff("--diff-filter=d");                                  // дальше — как в статье 1
}
```

`diff` — прежний вызов git, а настройки ему теперь дают снаружи. Сначала
считаем все файлы, вместе с удалёнными. Иначе пул-реквест, который
только убирает `.env`, застрял бы у ворот как «не проверено».

Исключение поймает `Gate.ask` из статьи 1. Замени `Request` файлом
из «Примера целиком», остальное пока не трогай. Собери и снова сравни
`main` с `main`:

```
не проверено · без файла .env — в пул-реквесте не нашлось ни одного файла
зелёное · без пометки WIP
Итог: не проверено
```

### Зелёное говорит, что смотрело

Правилу про маркеры нужны только файлы настроек. В пул-реквесте
с картинкой их нет, и закрывать ворота не за что. Но пусть правило
скажет об этом вслух:

```java
return Verdict.green("просмотрено файлов настроек: " + files.size());
```

Меняли `kassa.yml`, а в отчёте «просмотрено файлов настроек: 0» —
значит, правило смотрело мимо. По голому «зелёное» этого не увидеть.

Почему бы и здесь не ответить «не проверено»? Пустота бывает разная:

| что пусто | ответ | почему |
|---|---|---|
| весь пул-реквест | не проверено | такого не открывают: смотрим не туда |
| в нём нет файлов настроек | зелёное, «просмотрено: 0» | правилу и правда нечего смотреть |
| git не ответил | не проверено | о файлах неизвестно ничего |

Сделай ноль настроек красным, и пул-реквест с одной картинкой не пройдёт
никогда. Такое правило скоро отключат целиком.

---

## Часть 3. У каждого правила — плохой образец

### Правило без образца

Третье правило, `NoConflictMarkers`, ищет маркер в настройках. Код
с маркером не соберётся, об этом скажет компилятор. А настройки
до запуска никто не читает.

```java
public Verdict check(Request request) {
    List<String> files = request.changedFiles().stream().filter(NoConflictMarkers::isSettings).toList();
    List<String> found = files.stream().filter(file -> hasMarker(request.text(file))).toList();
    if (found.isEmpty()) {
        return Verdict.green("просмотрено файлов настроек: " + files.size());
    }
    return Verdict.red("остался маркер конфликта: " + String.join(", ", found));
}
```

Возьми из «Примера целиком» остальные файлы. Чтобы увидеть правило без
образцов, удали в `ControlTest` два последних, про маркеры конфликта.
У того, что остался последним, поставь в конце `)));` вместо `)),`.
Запусти `mvn verify`:

```
[ERROR]   ControlTest.everyRuleHasGoodAndBadSample:78 [образцы правила «без маркеров конфликта»]
Expecting ListN:
  []
to contain:
  [GREEN, RED]
```

Покраснел новый тест, `ControlTest`. Проверку, которая проверяет другую
проверку, называют **контролем**. Этот обходит правила ворот и у каждого
ищет два **образца**: хороший, где правило зелёное, и плохой, где оно
красное. Нет плохого — никто не видел, как правило краснеет, и в ворота
его не берут:

```java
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
```

Почему не написать каждому правилу по обычному тесту, как `GateTest`
в статье 1? Обычный тест легко забыть, и сборка промолчит: она запускает
те тесты, что есть. `ControlTest` идёт от списка правил. Появилась строка
в `Gate.RULES` — с неё сразу спросят образцы.

Тот же приём для правил, которые читают файлы проекта, — в
[статье 11](https://hammerhall.io/ledger/articles/11-guard-tests) серии
«От Spring к системе».

### Образец — маленький пул-реквест

Верни оба образца на место. В образце сказано, какое правило спросить,
что привезли и что оно обязано ответить:

```java
new Sample("без маркеров конфликта", "обычные настройки",
        lavka -> lavka.commit("config/kassa.yml", "nds: 20\n").request("Касса", ""),
        Verdict.green("просмотрено файлов настроек: 1")),
new Sample("без маркеров конфликта", "маркер в настройках кассы",
        lavka -> lavka.commit("config/kassa.yml", "<<<<<<< HEAD\nnds: 20\n").request("Касса", ""),
        Verdict.red("остался маркер конфликта: config/kassa.yml")));
```

Лавку создаёт `TestRepo` из статьи 1, а правило спрашивают так же, как
в настоящих воротах, — через `Gate.ask`:

```java
Verdict verdict = Gate.ask(rule, sample.request().apply(new TestRepo(dir)));

assertThat(verdict).isEqualTo(sample.expected());
```

Повтори ошибку из части 1: оставь в маске правила `.yaml` и `.properties`,
а `.yml` убери. Покраснеют оба образца:

```
expected: Verdict[color=GREEN, reason=просмотрено файлов настроек: 1]
 but was: Verdict[color=GREEN, reason=просмотрено файлов настроек: 0]
…
expected: Verdict[color=RED, reason=остался маркер конфликта: config/kassa.yml]
 but was: Verdict[color=GREEN, reason=просмотрено файлов настроек: 0]
```

Хороший образец получил своё зелёное, но с нулём файлов, и этого хватило.

### Покраснеть своей причиной

`isEqualTo` сравнивает и цвет, и причину. Одного цвета мало. Представь
контроль попроще: дали воротам плохой образец, получили код не ноль —
значит, правило работает. Теперь вспомни опечатку `target/clases`.
Java не нашла класс и вышла с кодом 1, тем же, что у красного ответа.
Контроль доволен, хотя правило даже не запускалось.

Поэтому в образце записано, какими словами правило обязано отказать.
За это платишь: поправил текст причины — поправь и образец.

### Сколько образцов нужно

Двух хватает, чтобы правило взяли в ворота, но мало, чтобы ему верить.
У `NoEnvFile` их пять:

| образец | какую ошибку в правиле ловит |
|---|---|
| новая цена и `.env.example` | красное на любом имени, где есть `.env` |
| `.env` | правило не находит ничего |
| `.env` в папке `настройки` | имя пришло в кавычках |
| только удаление | удалённый файл посчитан за привезённый |
| ничего не привезли | пустой список принят за чистый |

А `prod.env` из статьи 1 среди них нет. Начни с образца:

```java
// фрагмент: допиши в SAMPLES к остальным образцам «без файла .env»
new Sample("без файла .env", "prod.env",
        lavka -> lavka.commit("prod.env", "DB_PASSWORD=primer\n").request("Настройки", ""),
        Verdict.red("файл с паролями: prod.env")),
```

```
expected: Verdict[color=RED, reason=файл с паролями: prod.env]
 but was: Verdict[color=GREEN, reason=просмотрено файлов: 1]
```

Теперь правь `isEnv`: вместо `name.equals(".env")` напиши
`name.endsWith(".env")`. Новый образец позеленеет, а пять прежних
проследят, чтобы ты не сломал старое. Начни с починки, и осталось бы
гадать, ловит ли образец хоть что-нибудь.

В «Примере целиком» этой правки нет, она твоя.

### Где хранить плохой образец

Проще всего положить плохой файл в `src/test/resources` и закоммитить.
С `.env` так не выйдет: пул-реквест не пустят свои же ворота.

```
красное · без файла .env — файл с паролями: src/test/resources/obrazec/.env
```

Чужой сканер паролей может поступить так же: он не знает, что это образец.
Сделать для папки исключение — значит завести место, где не заметят
и настоящий пароль.

Поэтому плохой файл пишет сам тест, во временную папку, и после теста
она исчезает. Значение в нём такое, что за настоящее его не примешь:
`DB_PASSWORD=primer`.

### Библиотека для следующих правил

Правилам этой статьи хватает git и обычных строк. Но многое, о чём стоит
спрашивать, записано в YAML: сами workflow, настройки ботов. Правило
о workflow должно знать, где там задача, где шаг, а где комментарий,
и `grep` этого не различает. Поэтому в песочницу добавилась **SnakeYAML** —
библиотека, которая читает YAML и отдаёт обычные `Map` и `List`. Spring
Boot сам разбирает ею `application.yml`, а её версию знает родитель
в `pom.xml`.

Воротам библиотека нужна и при запуске, а `java -cp target/classes`
о ней не знает. Поэтому плагин в `pom.xml` при каждой сборке кладёт её
в папку `target/lib`, и команда запуска теперь такая:

```bash
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

Кавычки нужны, чтобы звёздочку прочла Java, а не bash. На Windows между
путями ставь `;` вместо `:`. То же поменялось в последней строке
`check.yml`. Прежние правила работают как работали, а новым `pom.xml`
трогать уже не придётся.

---

## Часть 4. Увидеть красное на GitHub

`ControlTest` идёт на каждом пул-реквесте: в `check.yml` шаг
`mvn verify` стоит раньше вопроса правилам. Весь контроль —
одиннадцать маленьких репозиториев и пара секунд.

Но тест ничего не знает о GitHub. Допиши `|| true` к последнему шагу
`check.yml`, и `mvn verify` останется зелёным. Не увидит он и того, что
набор правил ветки стоит на `Disabled`.

Можно написать ещё один тест, который ищет в `check.yml` строки `|| true`
и `continue-on-error`. Он поймает те слова, которые ты перечислил,
а настройки ветки в файле и вовсе не лежат. Поэтому тут нужен плохой
образец побольше — настоящий пул-реквест:

1. В новой ветке закоммить `.env` со строкой `DB_PASSWORD=primer`.
   Если git не берёт файл, добавь его через `git add -f`. Открой
   пул-реквест «Нарочно плохой пул-реквест». Обычный, а не черновик:
   черновик GitHub и так не даст влить.
2. Дождись красного `gates` и прочти причину в логе. Она должна быть
   про `.env`.
3. Проверь, что влить нельзя.
4. Закрой пул-реквест и удали ветку.

Повтори пробу, когда поменяешь `check.yml`, имя задачи или настройки
ветки. Правила при этом не менялись, и `ControlTest` о такой правке
не скажет ничего.

Чего не покажут ни контроль, ни проба: ошибки, о которой ты
не подумал. Образец проверяет только то, что в нём лежит. Поэтому, когда
плохое всё-таки проехало, сначала из него делают образец, а уже потом
чинят правило.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. После каждой поломки
верни всё как было.

**1. Убери правило из ворот.** Удали `new NoWipMark()` из `Gate.RULES`.
Само правило цело, его забыли позвать. Образцы остались, а спросить
некого:

```
[ERROR]   ControlTest.sampleGetsItsAnswer:70 [правила ворот]
Expecting ArrayList:
  ["без файла .env", "без маркеров конфликта"]
to contain:
  ["без пометки WIP"]
```

**2. Упрости вызов git.** В `Request.diff` убери `"-z"` и дели вывод
по `"\n"` вместо `"\0"`. На файлах с латинскими именами разницы нет.
Краснеет один образец, `.env` в папке с русским именем:

```
expected: Verdict[color=RED, reason=файл с паролями: настройки/.env]
 but was: Verdict[color=GREEN, reason=просмотрено файлов: 1]
```

Git взял имя в кавычки, и файл стал называться `.env"`. Правило его
не узнало.

**3. Поверь цвету без причины.** В `sampleGetsItsAnswer` сравни только
цвет: `assertThat(verdict.color()).isEqualTo(sample.expected().color())`.
Потом снова убери `.yml` из маски. Плохой образец покраснеет, а хороший
останется зелёным: про ноль просмотренных файлов тест больше не узнает.
Контроль ослабили одной строкой, и заметил это только второй образец.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Правило `.env` уже краснело. Почему оно всё равно ответило
   «зелёное» там, где смотреть было не на что?
2. Чем `continue-on-error: true` похож на `|| true`? Как поставить
   правило на пробу и не соврать?
3. Почему шаг с `| tee report.txt` зелёный, хотя Java не запустилась?
   Что изменит `shell: bash`?
4. У `grep` три кода выхода. Какие два из них `if` не различает и чем
   это кончилось?
5. Почему скрипту мало кода выхода `gh pr checks`? Зачем в новом условии
   `length > 0`?
6. Пустой пул-реквест — «не проверено», а пул-реквест без настроек —
   зелёное. Почему ответы разные?
7. Чем «покраснело» отличается от «покраснело своей причиной»?
8. Правило пропустило плохой файл. Почему сначала пишут образец, а потом
   чинят правило?
9. Какую поломку ворот `ControlTest` не увидит и чем её поймать?

---

## Что дальше

[Статья 3 «Проверка — тоже зависимость»](https://hammerhall.io/ledger/assurance/3-gates-as-dependency):
ворота стоят в одной лавке, а лавок в городе много. Как дать всем одни
ворота и не сломать каждую лавку их новой версией.

## Первоисточники

* [GitHub: Workflow syntax, `shell`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idstepsshell) —
  какой командой запускается шаг и когда включён `pipefail`;
* [GitHub: Contexts, `steps`](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#steps-context) —
  чем `outcome` шага отличается от `conclusion` при `continue-on-error`;
* [GitHub CLI: gh pr checks](https://cli.github.com/manual/gh_pr_checks) —
  поле `bucket` и коды выхода;
* [GNU grep: Exit Status](https://www.gnu.org/software/grep/manual/grep.html#Exit-Status) —
  три кода `grep`;
* [Bash: Pipelines](https://www.gnu.org/software/bash/manual/bash.html#Pipelines) —
  чей код выхода у цепочки команд и что меняет `pipefail`.

---

## Пример целиком

Это песочница `vorota` после статьи 2. От статьи 1 без изменений
остаются `.gitignore`, `Rule`, `Git`, `NoWipMark` и тест `GateTest`.
Новые файлы — `NoConflictMarkers` и `ControlTest`. Остальные ниже замени
целиком.

В `pom.xml` добавились SnakeYAML и плагин, который кладёт её
в `target/lib`:

```xml
<!-- pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- только ради версий библиотек и плагинов -->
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
        <dependency>                              <!-- читает YAML; версию даёт родитель -->
            <groupId>org.yaml</groupId>
            <artifactId>snakeyaml</artifactId>
        </dependency>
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
    <build>
        <plugins>
            <plugin>                              <!-- кладёт библиотеки в target/lib -->
                <groupId>org.apache.maven.plugins</groupId>
                <artifactId>maven-dependency-plugin</artifactId>
                <executions>
                    <execution>
                        <goals>
                            <goal>copy-dependencies</goal>
                        </goals>
                        <configuration>
                            <includeScope>runtime</includeScope>
                            <outputDirectory>${project.build.directory}/lib</outputDirectory>
                        </configuration>
                    </execution>
                </executions>
            </plugin>
        </plugins>
    </build>
</project>
```

В `check.yml` поменяй одну строку, последнюю:

```yaml
# .github/workflows/check.yml: последняя строка
        run: java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD
```

В `Request` новое — проверка на пустой пул-реквест и метод `text`:

```java
// src/main/java/example/vorota/Request.java
package example.vorota;

import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/** Пул-реквест: репозиторий, куда вливают, что вливают, заголовок и описание. */
public record Request(Path repo, String base, String head,
                      String title, String description) {

    /** Файлы, которые пул-реквест добавил или поменял. Пул-реквест без единого файла — не проверено. */
    public List<String> changedFiles() {
        if (diff().isEmpty()) {
            throw new IllegalStateException("в пул-реквесте не нашлось ни одного файла");
        }
        return diff("--diff-filter=d");
    }

    /** Содержимое файла — каким его привёз пул-реквест. */
    public String text(String file) {
        return Git.run(repo, "show", head + ":" + file);
    }

    private List<String> diff(String... options) {
        List<String> args = new ArrayList<>(List.of("diff", "-z", "--name-only"));
        args.addAll(List.of(options));
        args.add(base + "..." + head);
        String output = Git.run(repo, args.toArray(String[]::new));
        return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
    }
}
```

В `Verdict` зелёное научилось говорить, что смотрело:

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
        return green("");
    }

    /** Зелёное, которое говорит, что оно смотрело. */
    static Verdict green(String seen) {
        return new Verdict(Color.GREEN, seen);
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
        List<String> files = request.changedFiles();
        List<String> found = files.stream().filter(NoEnvFile::isEnv).toList();
        if (found.isEmpty()) {
            return Verdict.green("просмотрено файлов: " + files.size());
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
// src/main/java/example/vorota/NoConflictMarkers.java
package example.vorota;

import java.util.List;

/** Маркер конфликта в файле настроек: код с ним не соберётся, а настройки до запуска никто не читает. */
public class NoConflictMarkers implements Rule {

    private static final List<String> SETTINGS = List.of(".yml", ".yaml", ".properties");

    @Override
    public String name() {
        return "без маркеров конфликта";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = request.changedFiles().stream().filter(NoConflictMarkers::isSettings).toList();
        List<String> found = files.stream().filter(file -> hasMarker(request.text(file))).toList();
        if (found.isEmpty()) {
            return Verdict.green("просмотрено файлов настроек: " + files.size());
        }
        return Verdict.red("остался маркер конфликта: " + String.join(", ", found));
    }

    private static boolean isSettings(String file) {
        return SETTINGS.stream().anyMatch(file::endsWith);
    }

    private static boolean hasMarker(String text) {
        return text.lines().anyMatch(line -> line.startsWith("<<<<<<< "));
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

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers());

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

В `TestRepo` добавился метод `delete`:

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

    /** Удалить файл и закоммитить. */
    TestRepo delete(String file) {
        Git.run(dir, "rm", "-q", file);
        Git.run(dir, "commit", "-q", "-m", "Убрали " + file);
        return this;
    }

    /** Пул-реквест из work в main. */
    Request request(String title, String description) {
        return new Request(dir, "main", "work", title, description);
    }
}
```

`@FieldSource` в `ControlTest` берёт образцы из поля `SAMPLES`
и запускает тест на каждом:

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
                    Verdict.red("остался маркер конфликта: config/kassa.yml")));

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

```bash
#!/usr/bin/env bash
# lavka.sh — собирает target/lavka: в ветке work — новая цена, забытый .env и настройки с маркером конфликта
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
mkdir config
cat >config/kassa.yml <<'YML'
<<<<<<< HEAD
nds: 20
=======
nds: 22
>>>>>>> main
YML
git add -f menu.txt .env config
git commit -q -m "Латте 270"

echo "Готово: target/lavka, ветки main и work"
```
