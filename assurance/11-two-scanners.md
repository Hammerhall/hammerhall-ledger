# Два сканера секретов: как сравнить их на своих образцах и не обмануть себя

> «Груз и ключи» · статья 11 · читать минут 25
>
> **Для кого.** Ты выбираешь сканер секретов или меняешь один на другой
> и хочешь знать, не стало ли хуже. Для счёта хватит JDK 25. Чтобы
> прогнать тесты, нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Как собрать ящик строк с ответами; как посчитать, сколько
> ключей сканер пропустил и сколько раз поднял тревогу зря; откуда берутся
> красивые проценты, которым нельзя верить; как менять сканер без потерь.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем считать промахи

У ворот спорили два стражника: первый за день поднял тревогу восемь раз,
второй шесть. «Второй спокойнее, его и оставим», — рассудил писарь.
Начальник стражи спросил о другом: сколько ключей проехало мимо каждого?

С программами спор тот же. Поменяли сканер секретов, и находок стало
меньше. Стало чище или новый сканер слепее? По числу находок не понять:
тихий сканер и сканер, который ничего не видит, снаружи одинаковы.

Посмотрим на этих двоих ближе. Возьми из «Примера целиком» семь файлов:
`yashchik.txt`, `Box`, `ScannerTable`, `CityKey`, `KeyScanner`, `ByName`
и `ByShape`. Положи их по путям из первых строк в папку `vorota`, а если
песочницы нет — в пустую:

```bash
java src/main/java/example/vorota/ScannerTable.java
```

```
            склад     пароль    зря   полнота   точность
по имени    1 из 6    2 из 4    5     30 %      38 %
по форме    6 из 6    0 из 4    0     60 %      100 %
вместе      6 из 6    2 из 4    5     80 %      62 %
сменим «по имени» на «по форме» — потеряем строки [7, 8]
не узнал никто: [9, 10]
```

Первый сканер сработал восемь раз, и пять из них зря. Второй сработал
шесть раз, и все шесть верно. Писарь почти прав: ключи от склада второй
знает лучше. Но два пароля, которые раньше останавливали у ворот, теперь
проедут.

Если ты пришёл за одним ответом, вот он. Лучшего сканера «вообще» нет, есть
подходящий для твоих ключей. Собери двадцать своих строк, у каждой запиши
ответ, прогони оба сканера и смотри на три вещи: сколько пропустил,
сколько поднял зря и что потеряешь при смене.

🔑 Тише — не значит лучше. Считают и пропуски, и ложные тревоги.

Оба сканера свои и совсем короткие. «По имени» ищет слово вроде `key`
или `password` и значение за ним. «По форме» ищет ключ, который начинается
с `gorod_` и кончается контрольной суммой. Откуда у ключа такая
форма, в серии рассказано отдельно. Ключи в опытах ненастоящие, их собирает
код. Строк `import` в коротких кусках кода нет, полные файлы — в «Примере
целиком».

---

## Часть 1. Ящик с ответами

### Строка и ответ

Ящик — это файл, где про каждую строку заранее известно, есть ли в ней
ключ. Слева ответ, справа текст, который отдадут сканеру:

```text
склад  | Authorization: Bearer {ключ}
…
пароль | baza.password={пароль}
…
нет    | sort.key=ostatok-na-sklade
…
нет    | cache.key={sha}
```

Ответов три. `склад` и `пароль` — это ключи двух видов, `нет` — строка,
которая на ключ только похожа. Видов у тебя может быть больше: заведи
по слову на каждый.

Вместо значений стоят скобки, их заполняет код. Так сделано по двум
причинам. Файл лежит в git, и на годном ключе в нём покраснел бы твой же
сканер. А ещё случайное значение нельзя подогнать под ответ: каким выпадет,
таким и пойдёт в проверку. Зерно у случайных чисел постоянное, поэтому
ящик у тебя тот же, что в статье.

🔴 Настоящий ключ в ящик не клади, даже отозванный. Ящик читают все, кто
читает репозиторий, а проверять по нему, что именно отозвано, никто
не станет.

### Что в него положить

| что | зачем |
|---|---|
| каждый вид ключа, который есть у тебя | один вид сканер знает, а о другом молчит |
| один вид в разных местах: настройки, адрес, лог, README | в настройках ключ узнают по имени, в логе имени нет |
| похожее на ключ: SHA, UUID, суммы, заглушки | без похожего не увидеть ложных тревог |
| строки, на которых сканер уже ошибся | одна и та же ошибка возвращается с каждым обновлением |

Первая строка таблицы самая важная. Перечисли, чем открывают твои базы,
очереди, почту и соседние сервисы. Чего в списке нет, о том не будет
и ответа.

Похожего клади не меньше, чем ключей. В жизни его больше в сотни раз,
и сканер проводит среди него почти всё время. Придумывать похожее
не нужно, оно уже лежит в твоём репозитории:

```bash
git grep -hiE '(key|token|secret|password)[a-z_.-]* *[=:]' | sort | uniq -c | sort -rn | head -20
```

Команда покажет двадцать самых частых строк, где рядом с опасным словом
что-то присвоили. Почти все они окажутся не ключами: порядок сортировки,
имя столбца, подпись к полю. Возьми из них те, что похожи сильнее прочих.
Вывод никуда не вставляй: среди этих строк может найтись и настоящий ключ.
Тогда ящик подождёт, сначала ключ отзывают.

### Кто пишет ответы

⚠️ Ответы пишет человек, который сканер не выбирает. Тот, кто уже решил
в пользу одного, невольно положит в ящик его любимые строки. Врать для
этого не нужно, хватит вспомнить те случаи, где он себя показал.

Второй человек читает ответы на ревью. Ошибка в ответе страшнее ошибки
сканера: она хвалит того, кто промахнулся.

---

## Часть 2. Таблица

### Четыре исхода

У каждой строки в ящике один из четырёх исходов:

| | сканер сработал | сканер промолчал |
|---|---|---|
| **в строке ключ** | нашёл | пропуск |
| **ключа нет** | ложная тревога | промолчал верно |

О пропуске и ложной тревоге говорит статья 1: первый опаснее, потому что
о нём никто не узнает. Здесь у них появятся числа.

### Две доли

**Полнота** (recall) — какую часть ключей сканер нашёл. **Точность**
(precision) — какая часть его тревог верна. Для сканера «по имени»:

```text
полнота  = нашёл / всего ключей  = 3 / 10 = 30 %
точность = нашёл / всего тревог  = 3 / 8  = 38 %
```

Полнота отвечает на вопрос, сколько ключей проедет мимо. Точность
говорит, сколько раз стражу разбудят зря. Тянут они в разные стороны.
Добавь сканеру «по имени» слов, и он найдёт больше, но и тревог
на пустом месте прибавится.

Поэтому числа приводят парой. Сто процентов точности у второго сканера
означают только одно: зря он не будил. О шести ключах из десяти, которые
он узнал, и о четырёх, которые проспал, точность молчит.

### Какая ошибка дороже

Зависит от места, где сканер стоит, и от того, кто разбирает тревогу:

| где стоит | кто разбирает | что важнее |
|---|---|---|
| хук перед push | автор, сию минуту | точность: после третьей ложной тревоги хук отключат |
| пул-реквест | автор и ревьюер | обе: пропуск уедет, а ложную тревогу чинят в правиле |
| поиск по всей истории | один человек, один раз | полнота: лишнее он отсеет глазами |

Поэтому «какой сканер лучше» — вопрос без ответа, пока не сказано, где он
будет стоять. Тот, что годится для разового поиска по старым коммитам,
в хуке не проживёт и недели.

### Как это считает код

Для таблицы нужно знать, на каких строках сканер сработал. Дальше остаётся
сверить номера с ответами:

```java
static Alarms of(KeyScanner scanner, Box box) {
    return new Alarms(scanner.name(), box.lines().stream()
            .filter(line -> !scanner.find(line.text()).isEmpty())
            .map(Box.Line::number)
            .collect(Collectors.toCollection(TreeSet::new)));
}
```

Сканер получает только текст. Ответа он не видит, и это условие честного
счёта: программа, которой показали ответы, ошибаться перестанет.

### Смотри по видам

Общая полнота прячет главное. Шестьдесят процентов у сканера «по форме» —
это не «узнаёт чуть больше половины». Он узнаёт все ключи от склада
и ни одного пароля. Если паролей у тебя нет, он идеален, а если нет ключей
с приставкой — бесполезен.

Поэтому в таблице есть столбец на каждый вид. Читай её слева направо:
сначала нули в этих столбцах, потом тревоги зря, и только потом доли. Ноль
слева важнее любого процента справа.

Строка «вместе» показывает, что будет, если оставить обоих. Полнота
поднялась до 80 %, но пять ложных тревог никуда не делись: их принёс
первый. Это цена, и о ней решают вслух.

Последняя строка вывода называет девятую и десятую. Там пароль стоит
внутри адреса базы и сразу за флагом `-p`. Не узнал их никто, и без ответов
в ящике об этом не узнал бы и ты. Каждая такая строка — готовая задача:
написать правило или убрать пароли из таких мест.

---

## Часть 3. Как обмануть себя

### Ящик под одного

В ящике шесть ключей от склада и четыре пароля. Почему не наоборот? Так
решил автор статьи, и сканеру «по форме» с автором повезло. Поменяй
в `yashchik.txt` две строки, с SQL и с логом, на два пароля:

```text
пароль | SKLAD_PASSWORD={пароль}
пароль | kassa.secret: {пароль}
```

Снова запусти таблицу:

```
            склад     пароль    зря   полнота   точность
по имени    1 из 4    4 из 6    5     50 %      50 %
по форме    4 из 4    0 из 6    0     40 %      100 %
вместе      4 из 4    4 из 6    5     80 %      62 %
сменим «по имени» на «по форме» — потеряем строки [5, 6, 7, 8]
не узнал никто: [9, 10]
```

Сканеры те же, а впереди по полноте теперь другой. Столбцы по видам при
этом говорят прежнее: один знает склад, другой пароли. Общий процент
зависит от того, что положили в ящик, и доверять ему можно ровно настолько,
насколько ящик похож на твой репозиторий. Верни строки на место.

### Чужие проценты

По той же причине мало стоят числа из чужих сравнений. Они посчитаны
на чужом ящике: другие сервисы, другие места, другое похожее. Из такой
статьи бери образцы, а не проценты.

И эта статья не исключение. Двадцать строк ящика придуманы, чтобы показать
приём, судить по ним о настоящей программе нельзя.

### Одно число вместо двух

Две доли хочется сложить в одну. Самая простая — сколько всего ответов
верны. Проверим её на сканере, который молчит всегда.

В ящике десять строк из двадцати — не ключи. Молчун прав в половине
случаев. Теперь возьми репозиторий, где на 10 000 строк приходится пять
ключей:

```text
верных ответов = (10 000 − 5) / 10 000 = 99,95 %
полнота        = 0 / 5 = 0 %
```

Почти сто процентов у программы, которая не делает ничего. На это
натыкаются все, кто ищет редкое. Google, объясняя эти доли, приводит такой
же пример: молчун набирает 99 % и ни на что не годен.

Есть формулы хитрее, они сводят полноту и точность в одно среднее. Беда
у них та же. Среднее не сдвинулось, а какая из двух ошибок выросла, уже
не видно.

### Правка под ящик

Сканер ошибся на строке, ему дописали правило, и строка стала верной. Так
и надо. Но процент с этой минуты врёт: правило писали, глядя в ответы.
Поправь так пять строк подряд, и на ящике будет сто процентов,
а в репозитории всё останется почти как было.

Выход простой. Собери второй ящик, поменьше, и не заглядывай в него, пока
пишешь правила. По первому чинят, по второму меряют.

### Маленький ящик

Ключей в ящике десять, значит, одна строка стоит десять процентов полноты.
Разница между 60 и 70 — это один образец, и спорить из-за неё рано. Хочешь
точнее — клади больше строк, но разных. Как растёт процент от повторов,
видно в «Сломай сам».

---

## Часть 4. Сменить без потерь

### Подключить готовый сканер

Настоящему сканеру хватит того же файла. `ScannerTable` записывает ящик
с подставленными значениями в `target/yashchik.txt`, по строке на образец.
Почти любой сканер называет номер строки, где сработал. Номера складывают
в файл и отдают таблице:

```bash
# фрагмент: нужны gitleaks, detect-secrets и jq
gitleaks dir target/yashchik.txt --report-format json --report-path target/otchet.json
jq '.[].StartLine' target/otchet.json | sort -nu >target/pervyj.txt
detect-secrets scan --no-verify target/yashchik.txt >target/otchet-2.json
jq '.results[][].line_number' target/otchet-2.json | sort -nu >target/vtoroj.txt
java src/main/java/example/vorota/ScannerTable.java \
    pervyj=target/pervyj.txt vtoroj=target/vtoroj.txt
```

В таблице появятся ещё две строки, а «не узнал никто» посчитают по всем
четверым. Если твой сканер называет только файл, разложи ящик по одной
строке на файл, и номером станет имя.

25 декабря 2026 года на настройках по умолчанию Gitleaks 8.30.1
и detect-secrets 1.5.0 узнали на этом ящике разное. Общий ключ у них нашёлся
один, в восьмой строке. Девятую, с адресом базы, узнал только один сканер.
А десятую по-прежнему не узнал никто. Кто из них лучше, отсюда не следует:
ящик чужой для обоих, а про ключи с `gorod_` им никто не рассказывал.

### Месяц рядом

Повод для смены бывает и внешний. Автор Gitleaks написал в описании
проекта, что новых возможностей в нём не будет, только исправления
безопасности, а сам он занят Betterleaks. Это повод сравнить, а не менять
не глядя. Порядок такой:

1. Новый сканер ставят рядом. Старый по-прежнему останавливает слияние,
   новый только пишет, что нашёл.
2. Каждое расхождение между ними разбирают и кладут в ящик строкой
   с ответом. За месяц там окажется то, что встречается у тебя, а не
   в статьях.
3. Список потерь пуст — старый снимают. Не пуст — новому дописывают
   правило, и счёт повторяют.

Список потерь считает код:

```java
static Set<Integer> lost(Box box, Alarms old, Alarms fresh) {
    return box.lines().stream()
            .filter(line -> line.isKey() && old.lines().contains(line.number()))
            .map(Box.Line::number)
            .filter(number -> !fresh.lines().contains(number))
            .collect(Collectors.toCollection(TreeSet::new));
}
```

Полнота у нового может быть и выше, но список всё равно читают. В опыте
она выросла с 30 до 60 %, а два пароля потерялись.

### Сканер, который звонит на склад

⚠️ Некоторые сканеры умеют проверить находку: берут найденный ключ
и спрашивают сам сервис, действует ли он. Так делает TruffleHog, у него
для своих ключей можно назвать адрес, куда отправить найденное. Умеют это
Betterleaks и detect-secrets, у последнего проверку выключает флаг
`--no-verify`.

Польза понятна: живой ключ отзывают сразу, а отозванный подождёт. Но ради
ответа ключ уходит из сборки наружу, иногда ещё до того, как о находке
узнал человек. Реши заранее, каким ключам это можно, и запиши решение
рядом с настройками сканера.

### Ящик живёт дольше сканера

Сканер обновляют, правила в нём меняются, и вчерашние проценты устаревают
без предупреждения. Поэтому счёт записан тестом, и `mvn verify` сверяет
его при каждой сборке. Теперь нужна песочница: возьми из «Примера целиком»
`ScannerTableTest` и собери её.

```java
assertThat(ScannerTable.lost(box, byName, byShape)).containsExactly(7, 8);
assertThat(ScannerTable.unseen(box, List.of(byName, byShape))).containsExactly(9, 10);
```

Изменится сканер или ящик — тест покраснеет, и новое число придётся
вписать руками. Это и есть минута, когда на него посмотрят. Стало меньше
потерь — впиши и радуйся. Стало больше — сначала выясни, какую строку
перестали узнавать, а потом решай, обновлять ли сканер.

В пул-реквесте такая правка видна сразу: было `(7, 8)`, стало `(8)`,
и в строке таблицы прибавился один пароль. Ревьюеру не нужно запускать
сканер, чтобы понять, что изменилось.

### Чем платим

* **Временем.** Месяц рядом — это двойной шум и разбор каждого
  расхождения.
* **Уходом за ящиком.** Завёл сервис новый вид ключа — строку в ящик
  кладут в тот же день. Иначе таблица честно считает то, чего уже нет.
* **Уверенностью.** Сто процентов на ящике не обещают ста процентов
  в репозитории. Ящик отвечает только про то, что в него положили.

Если ключей у тебя один вид, а сканер стоит давно и никого не будит зря,
месяц рядом не окупится. Сделай ящик из десяти строк и убедись, что свой
ключ он узнаёт.

---

## Сломай сам

Начни с готовой песочницы, она зелёная целиком. Во всех трёх поломках
меняется только `yashchik.txt`. После каждой верни его как было.

**1. Убери похожее.** Удали все строки, которые начинаются с `нет`,
и запусти таблицу:

```
            склад     пароль    зря   полнота   точность
по имени    1 из 6    2 из 4    0     30 %      100 %
по форме    6 из 6    0 из 4    0     60 %      100 %
```

У обоих сто процентов точности. Лучше сканер «по имени» не стал, ему
просто не на чем ошибиться. `mvn verify` это заметит: в `ScannerTableTest`
есть условие, что похожего не меньше, чем ключей.

**2. Повтори лёгкое.** Скопируй первую строку, с `sklad.token`, чтобы
её стало десять:

```
            склад     пароль    зря   полнота   точность
по имени    10 из 15  2 из 4    5     63 %      71 %
по форме    15 из 15  0 из 4    0     79 %      100 %
```

Полнота «по имени» выросла вдвое, а нового он не узнал ничего. Повторы
тест тоже ловит, каждая строка в ящике обязана быть одна.

**3. Ошибись в ответе.** У строки `sort.key=ostatok-na-sklade` поменяй
`нет` на `пароль`:

```
            склад     пароль    зря   полнота   точность
по имени    1 из 6    3 из 5    4     36 %      50 %
по форме    6 из 6    0 из 5    0     55 %      100 %
```

Ложная тревога превратилась в находку. Сканер «по имени» похорошел, «по
форме» сдал, а в самих сканерах не изменилось ни буквы. Тест покраснеет,
потому что счёт не совпал с записанным. Но кто прав, ящик или сканер, он
не скажет. Поэтому ответы и читают вдвоём.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Новый сканер поднимает тревогу реже старого. Почему это ещё ничего
   не значит?
2. Сканер сработал восемь раз, три раза верно, а ключей в ящике десять.
   Посчитай полноту и точность.
3. Точность — сто процентов. Может ли такой сканер пропустить половину
   ключей?
4. Почему сканеру, который всегда молчит, достаётся 99,95 % верных
   ответов?
5. Чем опасен ящик, который собрал человек, уже выбравший сканер?
6. Две строки в ящике поменяли, и впереди оказался другой сканер. Какие
   столбцы при этом не соврали?
7. Полнота у нового выше. Зачем всё равно смотреть список потерь?
8. Что уходит наружу, когда сканер проверяет находку у сервиса?

---

## Что дальше

Сканер выбран и стоит. Остался вопрос, кто может его выключить:
обязательную проверку снимают в настройках GitHub «на час», а в git об этом
ни строчки. До настроек серия ещё дойдёт.

## Первоисточники

* [Google: Accuracy, recall, precision](https://developers.google.com/machine-learning/crash-course/classification/accuracy-precision-recall) —
  формулы и пример, где 99 % верных ответов ничего не стоят;
* [detect-secrets](https://github.com/Yelp/detect-secrets) —
  три способа искать секрет и флаг `--no-verify`;
* [Gitleaks](https://github.com/gitleaks/gitleaks) —
  что будет с проектом дальше;
* [Betterleaks](https://github.com/betterleaks/betterleaks) —
  продолжение от того же автора, с проверкой находок;
* [TruffleHog: Custom detectors](https://trufflesecurity.com/docs/custom-detectors) —
  куда уходит найденный ключ, когда включена проверка.

---

## Пример целиком

Это песочница `vorota` после статьи 2 и таблица рядом с ней. `Gate`
и `ControlTest` не меняются: таблица сравнивает сканеры, а не пул-реквест.
Если `CityKey`, `KeyScanner`, `ByName` и `ByShape` у тебя уже есть из этой
серии, они те же.

Ящик:

```text
# yashchik.txt — строки с ответами: склад и пароль — ключи, нет — похожее. В {скобки} код подставит значение
склад  | sklad.token={ключ}
склад  | {"vhod": "{ключ}"}
склад  | Authorization: Bearer {ключ}
склад  | https://sklad.example/zerno?k={ключ}
склад  | INSERT INTO sklad VALUES ('{ключ}');
склад  | 10:05 склад ответил 200 на {ключ}
пароль | baza.password={пароль}
пароль | {"secret": "{пароль}"}
пароль | postgres://lavka:{пароль}@baza.example/menu
пароль | mysql -u lavka -p{пароль} menu
нет    | sort.key=ostatok-na-sklade
нет    | login.password=vvedite-parol
нет    | idempotency.key={uuid}
нет    | cache.key={sha}
нет    | sklad.token=gorod_primerprimerprimerprimer000000
нет    | Merge commit {sha}
нет    | заказ {uuid} собран
нет    | образ меню, сумма sha256:{sha}{sha}
нет    | так выглядел прежний ключ: {описка}
нет    | Ключ от склада меняем раз в год.
```

Как его читают и заполняют:

```java
// src/main/java/example/vorota/Box.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Random;
import java.util.UUID;
import java.util.function.Supplier;
import java.util.stream.IntStream;

/** Ящик с ответами: про каждую строку заранее известно, ключ в ней или нет. */
record Box(List<Line> lines) {

    static final String NOT_A_KEY = "нет";

    /** Строка ящика: номер, вид и текст, в котором ищут. */
    record Line(int number, String kind, String text) {

        boolean isKey() {
            return !kind.equals(NOT_A_KEY);
        }
    }

    static Box read(Path file) {
        try {
            return of(Files.readAllLines(file));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** Значения подставляем здесь, поэтому в git ключей нет. Зерно постоянное: ящик у всех одинаковый. */
    static Box of(List<String> rows) {
        Random random = new Random(15);
        List<String> samples = rows.stream().filter(row -> !row.isBlank() && !row.startsWith("#")).toList();
        return new Box(IntStream.range(0, samples.size()).mapToObj(i -> {
            String[] part = samples.get(i).split("\\s*\\|\\s*", 2);
            return new Line(i + 1, part[0], fill(part[1], random));
        }).toList());
    }

    List<String> kinds() {
        return lines.stream().filter(Line::isKey).map(Line::kind).distinct().toList();
    }

    private static String fill(String text, Random random) {
        String filled = replace(text, "{ключ}", () -> CityKey.issue(random));
        filled = replace(filled, "{описка}", () -> typo(CityKey.issue(random)));
        filled = replace(filled, "{пароль}", () -> CityKey.issue(random).substring(6, 22));
        filled = replace(filled, "{uuid}", () -> new UUID(random.nextLong(), random.nextLong()).toString());
        return replace(filled, "{sha}",
                () -> "%016x%016x%08x".formatted(random.nextLong(), random.nextLong(), random.nextInt()));
    }

    private static String replace(String text, String what, Supplier<String> value) {
        String result = text;
        while (result.contains(what)) {
            int at = result.indexOf(what);
            result = result.substring(0, at) + value.get() + result.substring(at + what.length());
        }
        return result;
    }

    private static String typo(String key) {
        return key.substring(0, key.length() - 1) + (key.endsWith("a") ? "b" : "a");
    }
}
```

Таблица:

```java
// src/main/java/example/vorota/ScannerTable.java
package example.vorota;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import java.util.stream.Collectors;

/** Сканеры на одном ящике: сколько ключей узнал каждый и сколько раз поднял тревогу зря. */
public class ScannerTable {

    /** Итог одного сканера: на каких строках ящика он сработал. */
    record Alarms(String name, Set<Integer> lines) {

        static Alarms of(KeyScanner scanner, Box box) {
            return new Alarms(scanner.name(), box.lines().stream()
                    .filter(line -> !scanner.find(line.text()).isEmpty())
                    .map(Box.Line::number)
                    .collect(Collectors.toCollection(TreeSet::new)));
        }

        Alarms with(Alarms other) {
            Set<Integer> both = new TreeSet<>(lines);
            both.addAll(other.lines);
            return new Alarms("вместе", both);
        }

        long found(Box box) {
            return box.lines().stream().filter(line -> line.isKey() && lines.contains(line.number())).count();
        }

        long found(Box box, String kind) {
            return box.lines().stream()
                    .filter(line -> line.kind().equals(kind) && lines.contains(line.number()))
                    .count();
        }

        long inVain(Box box) {
            return lines.size() - found(box);
        }
    }

    static String table(Box box, List<Alarms> scanners) {
        StringBuilder out = new StringBuilder("%-12s".formatted(""));
        box.kinds().forEach(kind -> out.append("%-10s".formatted(kind)));
        out.append("%-6s%-10s%s%n".formatted("зря", "полнота", "точность"));
        for (Alarms alarms : scanners) {
            out.append("%-12s".formatted(alarms.name()));
            for (String kind : box.kinds()) {
                long all = box.lines().stream().filter(line -> line.kind().equals(kind)).count();
                out.append("%-10s".formatted(alarms.found(box, kind) + " из " + all));
            }
            long keys = box.lines().stream().filter(Box.Line::isKey).count();
            out.append("%-6d%-10s%s%n".formatted(alarms.inVain(box),
                    percent(alarms.found(box), keys), percent(alarms.found(box), alarms.lines().size())));
        }
        return out.toString();
    }

    /** Ключи, которые узнал старый сканер и не узнал новый: их потеряем при смене. */
    static Set<Integer> lost(Box box, Alarms old, Alarms fresh) {
        return box.lines().stream()
                .filter(line -> line.isKey() && old.lines().contains(line.number()))
                .map(Box.Line::number)
                .filter(number -> !fresh.lines().contains(number))
                .collect(Collectors.toCollection(TreeSet::new));
    }

    /** Ключи, о которых промолчали все. Узнать о них можно только из ответов в ящике. */
    static Set<Integer> unseen(Box box, List<Alarms> scanners) {
        return box.lines().stream()
                .filter(Box.Line::isKey)
                .map(Box.Line::number)
                .filter(number -> scanners.stream().noneMatch(alarms -> alarms.lines().contains(number)))
                .collect(Collectors.toCollection(TreeSet::new));
    }

    private static String percent(long part, long all) {
        return all == 0 ? "—" : Math.round(100.0 * part / all) + " %";
    }

    /** Без аргументов — два своих сканера. Готовый добавляют так: имя=файл с номерами его строк. */
    public static void main(String[] args) throws IOException {
        Box box = Box.read(Path.of("yashchik.txt"));
        Files.createDirectories(Path.of("target"));
        Files.write(Path.of("target/yashchik.txt"), box.lines().stream().map(Box.Line::text).toList());

        Alarms byName = Alarms.of(new ByName(), box);
        Alarms byShape = Alarms.of(new ByShape(), box);
        List<Alarms> scanners = new ArrayList<>(List.of(byName, byShape, byName.with(byShape)));
        for (String arg : args) {
            String[] part = arg.split("=", 2);
            scanners.add(new Alarms(part[0], Files.readAllLines(Path.of(part[1])).stream()
                    .map(Integer::valueOf).collect(Collectors.toCollection(TreeSet::new))));
        }
        System.out.print(table(box, scanners));
        System.out.println("сменим «по имени» на «по форме» — потеряем строки " + lost(box, byName, byShape));
        System.out.println("не узнал никто: " + unseen(box, scanners));
    }
}
```

Тест, который держит счёт:

```java
// src/test/java/example/vorota/ScannerTableTest.java
package example.vorota;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import org.junit.jupiter.api.Test;

import example.vorota.ScannerTable.Alarms;

import static org.assertj.core.api.Assertions.assertThat;

/** Ящик и таблица: ответы на месте, похожее на месте, повторов нет, и счёт тот, что записан. */
class ScannerTableTest {

    private static final Path FILE = Path.of("yashchik.txt");

    private final Box box = Box.read(FILE);
    private final Alarms byName = Alarms.of(new ByName(), box);
    private final Alarms byShape = Alarms.of(new ByShape(), box);

    @Test
    void lookalikesAreNoFewerThanKeys() {
        long keys = box.lines().stream().filter(Box.Line::isKey).count();

        assertThat(keys).isPositive();
        assertThat(box.lines().size() - keys).as("строк с ответом «нет»").isGreaterThanOrEqualTo(keys);
    }

    @Test
    void everySampleIsThereOnce() throws IOException {
        assertThat(Files.readAllLines(FILE)).doesNotHaveDuplicates();
    }

    @Test
    void countsAreTheRecordedOnes() {
        String table = ScannerTable.table(box, List.of(byName, byShape));

        assertThat(table.lines().map(line -> line.replaceAll(" {2,}", " | ")))
                .containsExactly(" | склад | пароль | зря | полнота | точность",
                        "по имени | 1 из 6 | 2 из 4 | 5 | 30 % | 38 %",
                        "по форме | 6 из 6 | 0 из 4 | 0 | 60 % | 100 %");
    }

    @Test
    void switchingLosesPasswords() {
        assertThat(ScannerTable.lost(box, byName, byShape)).containsExactly(7, 8);
        assertThat(ScannerTable.unseen(box, List.of(byName, byShape))).containsExactly(9, 10);
    }
}
```

Ключ склада и два сканера:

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
