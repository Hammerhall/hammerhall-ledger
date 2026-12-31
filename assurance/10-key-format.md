# Свой формат ключа: приставка, контрольная сумма и правило для сканера секретов

> «Груз и ключи» · статья 10 · читать минут 25
>
> **Для кого.** Твой сервис выдаёт ключи, один попал в README, а сканер
> секретов промолчал. Для частей 1 и 2 хватит JDK 25. Для правила
> в части 3 нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Почему сканер узнаёт ключ в одном месте и не видит
> в другом; как устроить ключ, который узнают везде; правило для ворот
> и такое же правило для готового сканера.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем ключу клеймо

Ключ от городского склада полгода пролежал в README: в пример запроса
кто-то вставил настоящий. Сканер секретов всё это время запускался
на каждый пул-реквест и ни разу не покраснел.

Сломан он не был. Вот один и тот же ключ в десяти местах и два способа его
искать. Возьми из «Примера целиком» пять файлов: `CityKey`, `KeyScanner`,
`ByName`, `ByShape` и `TenPlaces`. Положи их по путям из первых строк
в папку `vorota`, а если песочницы нет — в пустую. Собирать ничего
не нужно, Java справится сама:

```bash
java src/main/java/example/vorota/TenPlaces.java
```

```
                    по имени  по форме
настройки           узнал     узнал
YAML                узнал     узнал
код на Java         узнал     узнал
JSON                узнал     узнал
README              —         узнал
заголовок запроса   —         узнал
адрес               —         узнал
SQL                 —         узнал
аргумент команды    —         узнал
лог                 —         узнал
узнал из 10         4         10
```

Сканер «по имени» похож на тот, что молчал. Он ждёт рядом с ключом слово
вроде `token` или `key`, а в README такого слова нет. Сканер «по форме»
смотрит на сам ключ, и соседи ему не нужны.

Но по форме узнают только то, у чего форма есть. Двадцать случайных букв
ничем не отличаются от номера заказа.

Если ты пришёл за одним ответом, вот он. Начинай каждый ключ со своей
приставки, заканчивай контрольной суммой и напиши сканеру одно правило
под эту форму. Ключи, выданные раньше, перевыпусти: по форме их не найдёт
никто.

В городе то же самое делает кузнец. На головке каждого ключа от склада он
ставит клеймо. Стража поднимет такой ключ на дороге и сразу знает, чей он
и куда бежать менять замок. О ключе без клейма остаётся гадать.

🔑 Сканер узнаёт то, чем ключ отличается от случайной строки. Дай ему
отличие.

Ключ в опытах ненастоящий, и ничего он не открывает. В статье и в файлах
примера его нет: код собирает его при запуске. Строк `import` в коротких
кусках кода нет, полные файлы — в «Примере целиком».

---

## Часть 1. Как узнают ключ

### Три приметы

Сканеров много, а примет, по которым они ищут, три. Так их перечисляет
документация detect-secrets, открытого сканера компании Yelp:

* **по имени** — рядом с ключом стоит слово `password`, `secret`
  или похожее;
* **по случайности** — строка слишком беспорядочна для слова. Меру
  беспорядка называют **энтропией**;
* **по форме** — у ключа есть устройство, и его описывают регулярным
  выражением.

У каждой приметы своя слепота:

| примета | что находит | где ошибается |
|---|---|---|
| имя | `sklad.token=…` | молчит в README и в адресе, шумит на `sort.key=…` |
| случайность | длинную случайную строку | шумит на SHA коммита, номерах и суммах файлов |
| форма | ключ знакомого вида, где бы он ни стоял | молчит о виде, которого ей не описали |

Готовые сканеры пользуются всеми тремя сразу. Описанных форм в них бывает
больше двухсот, но это формы известных сервисов. Про ключи твоего там
не написано ничего. Остаются имя и случайность.

### Что видит сканер по имени

Весь сканер — одно выражение:

```java
private static final Pattern NAMED = Pattern.compile(
        "(?i)(?:key|token|password|secret)[\"']?\\s*[=:]\\s*[\"']?([\\w.-]{10,})");
```

Сначала слово из списка, потом `=` или `:`, потом не меньше десяти знаков
подряд. В заголовке `Authorization: Bearer …` слова из списка нет, и ключ
проходит мимо.

Список хочется дополнить: дописать `bearer`, завтра `vhod`, послезавтра
`k` из адреса. Конца этому не будет. Ключ в логе вообще стоит без имени,
а каждое новое слово приносит ложные тревоги (статья 1).

### Чего не решает случайность

Энтропию считают в битах на знак: чем разнообразнее знаки в строке, тем она
больше. Кажется, что ключ должен выделяться. Посчитаем для четырёх строк:

| строка | бит на знак |
|---|--:|
| ключ городского склада, 36 знаков | 4,4 |
| `AbstractAnnotationConfigDispatcherServletInitializer`, класс из Spring | 4,1 |
| `25b5ae142ed8dd068295ed16bbb93f0562ed9a8a`, SHA коммита | 3,7 |
| `ostatok-na-sklade-zerna-i-moloka`, имя настройки | 3,6 |

Ключ впереди, но ненамного. Поставишь порог 3,5 — сканер поднимет тревогу
на всех четырёх. Поставишь 4,2 — лишнее уйдёт, а с ним и короткие секреты:
у пароля из десяти знаков больше 3,3 не бывает. Поэтому готовые сканеры
просят ещё одно условие: имя рядом или кавычки вокруг.

### Что ответили готовые сканеры

Разложи те же десять мест по файлам и запусти на них любой сканер, это
минута работы. 25 декабря 2026 года на настройках по умолчанию так
проверены два открытых сканера, Gitleaks 8.30.1 и detect-secrets 1.5.0.
Один узнал ключ в четырёх местах из десяти, второй ни в одном.

Оба исправны. Им никто не рассказал, как выглядит ключ от городского
склада.

⚠️ Ловушка здесь в зелёном цвете. Сканер поставлен, прогон зелёный,
и кажется, что свои ключи под присмотром. Проверь это плохим образцом
(статья 2): собери ненастоящий ключ своего вида и отправь его в пробном
пул-реквесте. Лучше положить его в README, а не в настройки, где поможет
имя.

---

## Часть 2. Ключ, который узнают

Ключ от городского склада складывают из трёх частей. Вот заглушка,
разрезанная на них:

```text
gorod_      primerprimerprimerprimer   000000
приставка   24 случайных знака         сумма, 6 знаков
```

### Приставка говорит, чей он

**Приставка** — несколько постоянных знаков в начале ключа. У городского
склада это `gorod_`. Случайная строка с неё не начнётся, поэтому искать
можно без оглядки на соседей.

Приём не новый. В апреле 2021 года на такие токены перешёл GitHub:
впереди у них три буквы и подчёркивание, по буквам видно вид токена.
В сентябре того же года то же сделал npm. Подчёркивание выбрано с умом,
и GitHub объяснил почему:

* в обычном Base64 такого знака нет, поэтому в случайной строке этого
  кодирования приставка сама не сложится;
* двойной щелчок мышью выделяет токен целиком, и копируют его без потерь.

Приставка нужна не только сканеру. Дежурный видит в логе `gorod_…`
и знает, на каком складе этот ключ отзывать. Видов ключей несколько —
дай каждому свою.

⚠️ Имя клиента, срок и права в приставку не клади. Её увидит каждый, кому
ключ попадётся на глаза.

💡 Есть и готовый стандарт, RFC 8959. Ключ по нему начинается со слов
`secret-token:`, и любая программа понимает, что перед ней секрет. Чей он,
по такой приставке не видно.

### Середина держит оборону

После приставки идут 24 случайных знака. От подбора защищают только они:

```java
static String issue(RandomGenerator random) {
    StringBuilder key = new StringBuilder(PREFIX);
    for (int i = 0; i < RANDOM; i++) {
        key.append(ABC.charAt(random.nextInt(ABC.length())));
    }
    return key + sum(key.toString());
}
```

`ABC` — строка из 31 знака. В ней нет `i`, `l`, `o`, `0` и `1`: их путают,
когда ключ диктуют или переписывают с экрана. Знаков стало меньше, зато их
хватает: 24 места по 31 знаку — это 118 бит, перебрать столько нельзя.

🔴 В опыте случайные числа даёт `Random` с постоянным зерном, чтобы вывод
у тебя совпал со статьёй. Настоящий ключ так не выдают: кто знает зерно,
тот знает и ключ. Передай в `issue` объект `SecureRandom`, код менять
не придётся.

### Сумма ловит описку

Последние шесть знаков не случайны. Их считают из всего, что стоит перед
ними:

```java
CRC32 crc = new CRC32();
crc.update(text.getBytes(StandardCharsets.UTF_8));
long rest = crc.getValue();
StringBuilder sum = new StringBuilder();
for (int i = 0; i < SUM; i++) {
    sum.append(ABC.charAt((int) (rest % ABC.length())));
    rest /= ABC.length();
}
```

`CRC32` — быстрая **контрольная сумма**, она есть в стандартной библиотеке
почти любого языка. Цикл переводит число в те же 31 знак. Так
же поступают GitHub и npm: последние шесть знаков токена у них — CRC32.
В описании новых токенов GitLab сумма та же.

Зачем она нужна, если приставка уже есть? Приставку пишут и там, где ключа
нет: в документации, в тестах, в самом правиле для сканера. По сумме
видно, ключ это или похожая на него строка. Проверка идёт без сети
и без базы, хватает самого ключа.

Описку сумма тоже замечает. Тест `CityKeyTest` берёт ключ и меняет в нём
по одному знаку, всеми способами. Получается 900 ключей с опиской, и сумма
не сошлась ни у одного.

### Сумма не охраняет склад

⚠️ От вора она не защищает. CRC32 посчитает любой, кто прочёл этот код,
и соберёт строку, у которой всё сойдётся. Открыть ею ничего нельзя: такого
ключа склад не выдавал.

У каждого вопроса к ключу свой ответчик:

| вопрос | кто отвечает |
|---|---|
| чей он и куда идти его отзывать | приставка |
| ключ это или похожая строка | сумма |
| действует ли он сейчас | только склад, у него список выданных |

Поэтому сканер с суммой уверенно говорит «это ключ», но «живой» или
«отозван» он не скажет.

---

## Часть 3. Правило под форму

### Сканер по форме

```java
private static final Pattern SHAPE = Pattern.compile("\\bgorod_[a-hjkmnp-z2-9]{30}\\b");
…
return SHAPE.matcher(text).results()
        .map(MatchResult::group)
        .filter(CityKey::sumMatches)                     // форма та, а сумма нет — не ключ
        .toList();
```

* `\\b` с двух сторон — граница слова. Кусок длинной строки за ключ
  не сойдёт;
* `[a-hjkmnp-z2-9]` — те же знаки, что в `ABC`, с дырками на месте `i`,
  `l` и `o`;
* `{30}` — 24 случайных знака и шесть знаков суммы.

Форма здесь записана второй раз, хотя `CityKey` её знает. Так нарочно.
В жизни ключ выдаёт одна программа, ищет другая, и общего кода у них нет.
Разойдутся они молча, поэтому образец для сканера собирает тот код,
который выдаёт ключи.

### Правило KeyByShape

Правило просматривает файлы, которые привёз пул-реквест, строку
за строкой:

```java
List<String> lines = request.text(file).lines().toList();
for (int i = 0; i < lines.size(); i++) {
    for (String key : SCANNER.find(lines.get(i))) {
        found.add(file + ", строка " + (i + 1) + ": gorod_…");   // а сам ключ не пишем
    }
}
```

Теперь нужна песочница. Возьми из «Примера целиком» остальные файлы,
собери ворота и спроси их о лавке, где ключ лежит в README:

```bash
mvn verify
bash lavka-klejmo.sh
export PR_TITLE="Как заказать зерно" PR_DESCRIPTION="Пример запроса для новых лавок"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
Готово: target/lavka, ветки main и work
зелёное · без файла .env — просмотрено файлов: 1
зелёное · без пометки WIP
зелёное · без маркеров конфликта — просмотрено файлов настроек: 0
красное · без ключа от склада — отозвать ключей: 1
  README.md, строка 5: gorod_…
Итог: красное
```

В README стоит пример запроса, `curl` с заголовком `Authorization`. Слова
из списка рядом нет, а правило ключ нашло: файл и строка названы, сам ключ
не напечатан. Почему в причине «отозвать», а не «убрать», и что лежит
в старых коммитах, в серии рассказано отдельно.

### Образцы

| что привезли | ответ |
|---|---|
| заглушку в README | зелёное |
| ключ, у которого не сходится сумма | зелёное |
| ключ в README | красное, строка 3 |
| он же в JSON, под именем `vhod` | красное, строка 1 |
| ничего | не проверено |

Первые два образца здесь важнее остальных. Правило, которое краснеет
на каждой строчке с `gorod_`, отключат через неделю: в документации
к складу такая строчка на каждой странице.

Заглушка — это строка `gorod_primerprimerprimerprimer000000`. В ней есть
`i` и ноль, которых в ключах не бывает. Поэтому за ключ её не примет ни
правило, ни человек. Такую стоит придумать сразу, вместе с форматом,
и вписать во все примеры.

⚠️ Годного ключа в файле теста быть не должно, даже ненастоящего: на нём
покраснеет любой сканер, который знает форму. Образец собирают
при запуске:

```java
private static final String ISSUED = CityKey.issue(new Random(14));       // собран здесь, а не вписан
```

### То же правило для готового сканера

Своё правило в песочнице показывает, как это устроено. В настоящем
репозитории форму проще вписать в сканер, который уже стоит. Вот как она
выглядит у Gitleaks:

```toml
# фрагмент: .gitleaks.toml
[extend]
useDefault = true                                   # правила по умолчанию остаются

[[rules]]
id = "gorod-sklad"
description = "Ключ городского склада: gorod_, 24 знака и 6 знаков суммы"
regex = '''\bgorod_[a-hjkmnp-z2-9]{30}\b'''
keywords = ["gorod_"]                               # нет этого слова — текст не разбирают
```

Место для своей формы есть и у других:

| чем ищут | куда вписать форму |
|---|---|
| Gitleaks и его продолжение Betterleaks | `[[rules]]` в файле настроек |
| detect-secrets | класс на Python, наследник `RegexBasedDetector`; его подключают флагом `-p` |
| TruffleHog | раздел `detectors` в `config.yaml` |
| сам GitHub | свой шаблон, custom pattern: для организаций на платном тарифе с Secret Protection |

С таким правилом те же два сканера узнали ключ во всех десяти местах,
каждый.

⚠️ Ошибаются в этом файле двумя способами, и оба раза сканер молчит.
Забудешь `[extend]` — твоё правило заменит собой все остальные,
и чужие ключи он видеть перестанет. Опечатаешься в `keywords` — до твоего
правила дело не дойдёт никогда. Поэтому за правкой настроек всегда идёт
плохой образец.

Сумму регулярным выражением не посчитать. Готовый сканер покраснеет
и на ключе с опиской, а своё правило нет. Это разумная сторона для ошибки:
лишнюю тревогу разберут, а пропуск никто не заметит (статья 1).

---

## Часть 4. Чем платим

### Старые ключи остаются без клейма

Форму получат ключи, которые выдадут завтра. О вчерашних сканер молчит
по-прежнему. Когда новый формат завёл npm, он попросил всех удалить старые
токены и выпустить новые. Порядок такой:

1. Сервис выдаёт ключи нового вида, а принимает оба.
2. По логу входов видно, кто ещё приходит со старым. Приставка и здесь
   помогает: старый узнают по её отсутствию.
3. Владельцам старых ключей называют срок.
4. В этот день старые перестают действовать.

Пока четвёртый шаг не сделан, правило по имени не снимай. Без него
вчерашние ключи не увидит никто.

### Приставку видит и чужой

Кто найдёт ключ, сразу поймёт, от чего он. Это цена, и она невелика:
подобрать к ключу замок можно и без подсказки, а свои без неё не узнают
ничего.

Приставка может сработать и на тебя. У GitHub есть программа для сервисов,
которые выдают ключи: сервис сообщает форму, а GitHub ищет её в открытых
репозиториях и предупреждает владельца сервиса. Среди советов в ней те же
три части: своя приставка, случайная середина, 32-битная сумма.

### Форма — это надолго

Ключ вырос до 36 знаков. Проверь, влезет ли он в столбец базы и в поле
формы. Дальше о форме узнают сканер, документация и программы клиентов,
и поменять её тихо уже не выйдет. Понадобится другая длина — заведи новую
приставку, а старую оставь доживать.

### Кому это не поможет

Паролю, который человек придумал сам, приставку не дашь: здесь остаются
имя и случайность. Ключам чужих сервисов тоже, у них форма своя, и готовые
сканеры многие из них знают. А если сервис выдаёт ключи десяти соседним
программам и ни один не выходит за стены, перевыпуск может стоить дороже
пользы. Тогда заведи форму только для новых.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. После каждой поломки
верни всё как было.

**1. Перестань сверять сумму.** В `ByShape` удали строку
с `.filter(CityKey::sumMatches)` и запусти `mvn verify`. Краснеет один
образец, «форма та, а сумма не сходится»:

```
expected: 
  Verdict[color=GREEN, reason=просмотрено файлов: 1]
 but was: 
  Verdict[color=RED, reason=отозвать ключей: 1
    README.md, строка 1: gorod_…]
```

Это ложная тревога. Плохие образцы её не заметили, они и должны быть
красными.

**2. Опечатайся в приставке.** В `ByShape` напиши `gorid_` вместо
`gorod_`. Краснеют оба плохих образца и `CityKeyTest`:

```
expected: 
  Verdict[color=RED, reason=отозвать ключей: 1
    README.md, строка 3: gorod_…]
 but was: 
  Verdict[color=GREEN, reason=просмотрено файлов: 1]
```

Сканер по-прежнему работает и по-прежнему зелёный, только ищет то, чего
не бывает. Заметили это образцы, потому что ключ для них собирает
`CityKey`, а не автор правила.

**3. Напечатай находку.** В `KeyByShape` замени `": gorod_…"`
на `": " + key`. Автору удобнее: видно, какой ключ искать. Запусти
`mvn verify` и посмотри на отказ:

```
expected: 
  Verdict[color=RED, reason=отозвать ключей: 1
    README.md, строка 3: gorod_…]
 but was: 
  Verdict[color=RED, reason=отозвать ключей: 1
    README.md, строка 3: gorod_3…]
```

Вместо последнего многоточия у тебя стоит весь ключ. Правило, которое
искало утечку, само стало утечкой: лог прочтёт каждый, кто видит прогон.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему сканер по имени узнал ключ в YAML и не узнал в README?
2. Готовый сканер знает сотни форм. Почему он молчит о ключе твоего
   сервиса?
3. На какой вопрос отвечает приставка, а на какой — сумма?
4. Сумма сошлась. Почему из этого не следует, что ключ действует?
5. Зачем заглушке буква, которой в ключах не бывает?
6. Почему форма записана дважды, в `CityKey` и в `ByShape`, и что ловит
   расхождение?
7. В настройках сканера появилось своё правило, прогон зелёный. Назови
   две причины не верить ему сразу.
8. Почему правило по имени оставляют, даже когда новые ключи уже
   с приставкой?

---

## Что дальше

Теперь сканеров два, и находят они разное. Дальше в серии — как сравнить
их на своих образцах: сколько ключей каждый пропустил и сколько раз поднял
тревогу зря.

## Первоисточники

* [GitHub: Behind GitHub’s new authentication token formats](https://github.blog/engineering/platform-security/behind-githubs-new-authentication-token-formats/) —
  зачем приставка, подчёркивание и сумма;
* [GitHub: Announcing npm’s new access token format](https://github.blog/security/announcing-npms-new-access-token-format/) —
  то же у npm и просьба перевыпустить старые токены;
* [GitLab: Routable Tokens](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/cells/routable_tokens/) —
  устройство токена, сумма в котором считается вместе с приставкой;
* [GitHub: Secret scanning partner program](https://docs.github.com/en/code-security/tutorials/secret-scanning-partner-program) —
  советы тем, кто выдаёт ключи;
* [RFC 8959](https://www.rfc-editor.org/rfc/rfc8959.html) —
  приставка `secret-token:` как стандарт;
* [detect-secrets](https://github.com/Yelp/detect-secrets) —
  три приметы, по которым ищут секрет;
* [Gitleaks](https://github.com/gitleaks/gitleaks) —
  все поля своего правила.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

От статьи 2 остаются без изменений все файлы, кроме `Gate`
и `ControlTest`. Новые — `CityKey`, `KeyScanner`, `ByName`, `ByShape`,
`TenPlaces`, `KeyByShape`, `CityKeyTest` и `lavka-klejmo.sh`.

Ключ и два сканера:

```java
// src/main/java/example/vorota/CityKey.java
package example.vorota;

import java.nio.charset.StandardCharsets;
import java.util.Random;
import java.util.random.RandomGenerator;
import java.util.zip.CRC32;

/** Ключ от городского склада: приставка gorod_, 24 случайных знака и 6 знаков суммы. */
final class CityKey {

    private static final String PREFIX = "gorod_";
    private static final String ABC = "abcdefghjkmnpqrstuvwxyz23456789";   // без похожих: i, l, o, 0, 1
    private static final int RANDOM = 24;
    private static final int SUM = 6;

    private CityKey() {
    }

    /** Склад выдаёт новый ключ. */
    static String issue(RandomGenerator random) {
        StringBuilder key = new StringBuilder(PREFIX);
        for (int i = 0; i < RANDOM; i++) {
            key.append(ABC.charAt(random.nextInt(ABC.length())));
        }
        return key + sum(key.toString());
    }

    /** Сходится ли сумма. Действует ли ключ, отсюда не узнать: это знает только склад. */
    static boolean sumMatches(String key) {
        int start = key.length() - SUM;
        return key.substring(start).equals(sum(key.substring(0, start)));
    }

    /** CRC32 буквами ключа. В шесть знаков влезает остаток, а не вся сумма: на описки хватает. */
    private static String sum(String text) {
        CRC32 crc = new CRC32();
        crc.update(text.getBytes(StandardCharsets.UTF_8));
        long rest = crc.getValue();
        StringBuilder sum = new StringBuilder();
        for (int i = 0; i < SUM; i++) {
            sum.append(ABC.charAt((int) (rest % ABC.length())));
            rest /= ABC.length();
        }
        return sum.toString();
    }

    /** Ненастоящий ключ для опыта: зерно постоянное, у всех он один. Настоящему нужен SecureRandom. */
    public static void main(String[] args) {
        System.out.println(issue(new Random(14)));
    }
}
```

```java
// src/main/java/example/vorota/KeyScanner.java
package example.vorota;

import java.util.List;

/** Сканер секретов: какие куски текста он считает ключами. */
interface KeyScanner {

    String name();

    List<String> find(String text);
}
```

```java
// src/main/java/example/vorota/ByName.java
package example.vorota;

import java.util.List;
import java.util.regex.Pattern;

/** Узнаёт ключ по соседу: рядом стоит слово key, token, password или secret, а за ним значение. */
final class ByName implements KeyScanner {

    private static final Pattern NAMED = Pattern.compile(
            "(?i)(?:key|token|password|secret)[\"']?\\s*[=:]\\s*[\"']?([\\w.-]{10,})");

    @Override
    public String name() {
        return "по имени";
    }

    @Override
    public List<String> find(String text) {
        return NAMED.matcher(text).results().map(found -> found.group(1)).toList();
    }
}
```

```java
// src/main/java/example/vorota/ByShape.java
package example.vorota;

import java.util.List;
import java.util.regex.MatchResult;
import java.util.regex.Pattern;

/** Узнаёт ключ по нему самому: приставка, длина, буквы и сумма. Что стоит рядом, неважно. */
final class ByShape implements KeyScanner {

    private static final Pattern SHAPE = Pattern.compile("\\bgorod_[a-hjkmnp-z2-9]{30}\\b");

    @Override
    public String name() {
        return "по форме";
    }

    @Override
    public List<String> find(String text) {
        return SHAPE.matcher(text).results()
                .map(MatchResult::group)
                .filter(CityKey::sumMatches)                     // форма та, а сумма нет — не ключ
                .toList();
    }
}
```

Опыт из начала статьи:

```java
// src/main/java/example/vorota/TenPlaces.java
package example.vorota;

import java.util.List;
import java.util.Random;

/** Один и тот же ключ в десяти местах: кто его узнает. */
public class TenPlaces {

    record Place(String name, String text) {
    }

    private static final List<Place> PLACES = List.of(
            new Place("настройки", "sklad.token=%s"),
            new Place("YAML", "sklad:\n  key: %s\n"),
            new Place("код на Java", "String token = \"%s\";"),
            new Place("JSON", "{\"token\": \"%s\"}"),
            new Place("README", "Ключ от склада: %s, меняем раз в год."),
            new Place("заголовок запроса", "Authorization: Bearer %s"),
            new Place("адрес", "https://sklad.example/zerno?k=%s"),
            new Place("SQL", "INSERT INTO sklad VALUES ('%s');"),
            new Place("аргумент команды", "bash zavezti.sh %s"),
            new Place("лог", "10:05 склад ответил 200 на %s"));

    public static void main(String[] args) {
        String key = CityKey.issue(new Random(14));
        List<KeyScanner> scanners = List.of(new ByName(), new ByShape());
        System.out.printf("%-20s%-10s%s%n", "", scanners.get(0).name(), scanners.get(1).name());
        int[] found = new int[scanners.size()];
        for (Place place : PLACES) {
            StringBuilder row = new StringBuilder("%-20s".formatted(place.name()));
            for (int i = 0; i < scanners.size(); i++) {
                boolean yes = scanners.get(i).find(place.text().formatted(key)).contains(key);
                row.append("%-10s".formatted(yes ? "узнал" : "—"));
                found[i] += yes ? 1 : 0;
            }
            System.out.println(row.toString().stripTrailing());
        }
        System.out.printf("%-20s%-10d%d%n", "узнал из " + PLACES.size(), found[0], found[1]);
    }
}
```

Правило для ворот:

```java
// src/main/java/example/vorota/KeyByShape.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;

/** В пул-реквесте нет ключа от склада, где бы он ни стоял: в настройках, в коде или в README. */
public class KeyByShape implements Rule {

    private static final KeyScanner SCANNER = new ByShape();

    @Override
    public String name() {
        return "без ключа от склада";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = request.changedFiles();
        List<String> found = new ArrayList<>();
        for (String file : files) {
            List<String> lines = request.text(file).lines().toList();
            for (int i = 0; i < lines.size(); i++) {
                for (String key : SCANNER.find(lines.get(i))) {
                    found.add(file + ", строка " + (i + 1) + ": gorod_…");   // а сам ключ не пишем
                }
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("просмотрено файлов: " + files.size());
        }
        return Verdict.red("отозвать ключей: " + found.size() + "\n  " + String.join("\n  ", found));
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
            new KeyByShape());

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

В `ControlTest` прибавились ключ для образцов и пять образцов:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.nio.file.Path;
import java.util.List;
import java.util.Random;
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

    private static final String ISSUED = CityKey.issue(new Random(14));       // собран здесь, а не вписан
    private static final String SPOILED = ISSUED.substring(0, ISSUED.length() - 1) + "b";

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

            new Sample("без ключа от склада", "заглушка в README",
                    lavka -> lavka.commit("README.md", "Ключ: gorod_primerprimerprimerprimer000000\n")
                            .request("Как заказать", ""),
                    Verdict.green("просмотрено файлов: 1")),
            new Sample("без ключа от склада", "форма та, а сумма не сходится",
                    lavka -> lavka.commit("README.md", "Ключ: " + SPOILED + "\n").request("Как заказать", ""),
                    Verdict.green("просмотрено файлов: 1")),
            new Sample("без ключа от склада", "ключ в README",
                    lavka -> lavka.commit("README.md", "# Склад\n\nКлюч: " + ISSUED + "\n")
                            .request("Как заказать", ""),
                    Verdict.red("отозвать ключей: 1\n  README.md, строка 3: gorod_…")),
            new Sample("без ключа от склада", "он же в JSON",
                    lavka -> lavka.commit("config/sklad.json", "{\"vhod\": \"" + ISSUED + "\"}\n")
                            .request("Склад", ""),
                    Verdict.red("отозвать ключей: 1\n  config/sklad.json, строка 1: gorod_…")),
            new Sample("без ключа от склада", "ничего не привезли",
                    lavka -> lavka.request("Пусто", ""),
                    Verdict.notChecked("в пул-реквесте не нашлось ни одного файла")));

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

```java
// src/test/java/example/vorota/CityKeyTest.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/** Сумма в ключе: у выданного сходится, у ключа с опечаткой — нет. */
class CityKeyTest {

    private final String key = CityKey.issue(new Random(14));

    @Test
    void issuedKeyIsRecognised() {
        assertThat(new ByShape().find("ключ: " + key + ".")).containsExactly(key);
    }

    @Test
    void oneTypoIsEnough() {
        List<String> typos = new ArrayList<>();
        for (int i = "gorod_".length(); i < key.length(); i++) {
            for (char letter : "abcdefghjkmnpqrstuvwxyz23456789".toCharArray()) {
                if (letter != key.charAt(i)) {
                    typos.add(key.substring(0, i) + letter + key.substring(i + 1));
                }
            }
        }

        assertThat(typos).hasSize(900).noneMatch(CityKey::sumMatches);
    }
}
```

Лавка, где ключ попал в README:

```bash
#!/usr/bin/env bash
# lavka-klejmo.sh — собирает target/lavka: в ветке work в README попал ключ от склада
set -euo pipefail

klyuch=$(java src/main/java/example/vorota/CityKey.java)     # ключа в скрипте нет, его выдаёт «склад»

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Курьер"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "# Лавка" >README.md
git add .
git commit -q -m "Лавка"

git switch -q -c work
cat >>README.md <<TEKST

Заказать мешок зерна:

    curl -H "Authorization: Bearer $klyuch" https://sklad.example/zerno
TEKST
git commit -q -a -m "Как заказать зерно"

echo "Готово: target/lavka, ветки main и work"
```
