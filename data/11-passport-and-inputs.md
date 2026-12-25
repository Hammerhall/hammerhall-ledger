# Паспорт, входы и граф наборов: как по sha256 узнать, что чужие данные подменили

> «Как сделать свою базу данных» · статья 11 · читать минут 20
>
> **Для кого.** Твоя база собирается из чужих файлов, и однажды из того же
> кода вышли другие числа. Чтобы повторить, нужны JDK 25, Maven, bash
> и песочница `velo` после
> [статьи 10](https://hammerhall.io/ledger/data/10-planted-dirt).
>
> **Что будет.** Паспорт набора — файл, который одинаково читают bash,
> Python и Java. Проверка, которая не начнёт сборку с чужим входом. И граф
> наборов: кого пересобрать, когда вышел новый сосед.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем набору паспорт

Осенью к отчёту о велопрокате добавили погоду. Её взяли у соседей: набор
`weather-data-v1`, один файл, день и температура. В декабре отчёт собрали
ещё раз, из того же кода и того же `weather-data-v1`, а числа разошлись.
На первое июня раньше было 18 градусов, теперь 19.

Соседи нашли у себя ошибку, поправили её и выложили файл на прежнее место.
Они сделали данные лучше. Только имя выпуска об этом промолчало, и отчёт
собрали из других данных, не заметив.

Велопроката в фабрике `hammerhall-data` нет — это пример для статьи.
Погода тоже выдумана. А наборы, которые собраны один из другого, там есть,
и до них мы дойдём в части 3.

От подмены станций `velo` уже защищён.
В [статье 2](https://hammerhall.io/ledger/data/2-source-snapshot) рядом
со снимком легла его сумма sha256 — строка из 64 знаков, которую считают
по всем байтам файла. Поменялся один байт — сумма другая.

Но спрятана она глубоко, в описании одного снимка. А вопрос «из чего собран
этот набор» задают снаружи: человек, скрипт сборки, сосед, который сам
берёт наши данные. Ответ нужен в одном месте и для всех входов сразу.

Если ты пришёл за одним ответом, вот он. Положи в корень проекта маленький
файл, паспорт набора, и назови в нём каждый чужой файл, из которого
собираешь. Рядом с именем запиши сумму. Пусть сборка начинает с того, что
сверяет суммы.

🔑 Имя выпуска ничего не доказывает, а сумма доказывает. Поэтому вход
записывают парой: откуда взяли и какая у него сумма.

---

## Часть 1. Паспорт

### Что в нём записано

**Паспорт** — маленький файл в корне проекта, который отвечает на вопросы
о наборе раньше, чем запущена хоть одна программа. У `velo` это
`dataset.properties`:

```properties
code=velo
title=Велопрокат Ольховска
version=velo-data-v1
license=CC0-1.0
profiles=small medium full

# Входы — чужие данные. Сумма считается по содержимому: сожмут файл иначе — вход тот же, поменяют
# хоть одну строку — сборка не начнётся.
inputs=stations
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
```

| ключ | на какой вопрос отвечает |
|---|---|
| `code`, `title` | что это за набор |
| `version` | под каким именем его отдадут |
| `license` | что с ним можно делать |
| `profiles` | какие бывают размеры |
| `inputs` | из чего он собран |

Вход — это чужой файл, который набор берёт готовым (статья 1). Входов
может быть много, поэтому в `inputs` стоят их имена через пробел,
а о каждом сказано своими строками `input.<имя>.…`.

Почему это не константы в Java? Чтобы узнать версию из константы, проект
надо собрать. Скрипту, который складывает архив, это ни к чему, ему хватит
одной строки. Возьми файлы из «Примера целиком», их шесть, положи
их в `velo` поверх прежних, собери проект и спроси:

```bash
mvn verify
sed -n 's/^version=//p' dataset.properties
```

```
velo-data-v1
```

Команда `sed` нашла строку, которая начинается с `version=`, и напечатала
остаток.

### Один файл — разные ответы

Формат «ключ=значение» в Java знаком всем, и для него есть готовый класс
`Properties`. Беда в том, что он добрее остальных. Запиши в файл несколько
строк, спроси у `Properties` и у того же `sed`, и ответы разойдутся:

| строка в файле | `Properties` | `sed` |
|---|---|---|
| `code=velo` | `velo` | `velo` |
| `code = velo` | `velo` | ничего |
| `code:velo` | `velo` | ничего |
| `code= velo` | `velo` | пробел и `velo` |
| `path=C:\velo` | `C:velo` | `C:\velo` |
| `code=velo`, ниже `code=bike` | `bike` | обе строки |

Ни одна программа не ошиблась. У `Properties` в документации так
и написано: пробелы вокруг ключа не в счёт, разделителем бывает
и двоеточие, а обратная косая черта начинает особый знак. Но сборка
на Java и скрипт на bash назвали бы один набор по-разному, и ни та,
ни другой не пожаловались бы.

Описание снимка из статьи 2 читает как раз `Properties`, и там он на месте:
этот файл открывает одна Java. Паспорт открывают все.

⚠️ Не читай такой файл командой `source`: она его выполнит. На строке
`title=Велопрокат Ольховска` bash решит, что `Ольховска` — это программа,
которую надо запустить. Вот первая из его жалоб:

```
dataset.properties: line 5: Ольховска: command not found
```

В Git Bash вместо букв здесь бывают коды вроде `\236`. Повезло, что такой
программы нет.

### Строгий разбор

Договор простой: в паспорте можно писать только то, что все прочтут
одинаково. Держит его новый класс `Passport`. Вот середина разбора, для
строки номер `n`. Полные файлы — в «Примере целиком» в конце. Там
же строки `import`: в коротких кусках их нет.

```java
int eq = line.indexOf('=');
String key = eq < 0 ? line : line.substring(0, eq);
String value = eq < 0 ? "" : line.substring(eq + 1);
…
boolean bad = eq < 0 || !KEY.matcher(key).matches()
        || !value.equals(value.strip()) || value.contains("\\");
if (bad) throw new IllegalArgumentException(FILE + ":" + n + ": не «ключ=значение»: " + line);
if (values.putIfAbsent(key, value) != null) {
    throw new IllegalArgumentException(FILE + ":" + n + ": ключ " + key + " — второй раз");
}
```

Ключ — это строчная латиница, цифры, точка и подчёркивание. Значение —
без пробелов по краям и без `\`. Из таблицы выше разбор примет только
первую строку, а на остальных назовёт файл и номер. Поставь в паспорте
пробелы вокруг `=` у версии и запусти сборку набора:

```bash
java -cp target/classes example.velo.Main out small
```

```
Exception in thread "main" java.lang.IllegalArgumentException: dataset.properties:6: не «ключ=значение»: version = velo-data-v1
```

Строгость здесь дешевле доброты: опечатку видно сразу, а не после того,
как архив уехал под пустым именем. Убери пробелы и пойдём дальше.

Так же устроен паспорт в фабрике. Один и тот же файл там читают
[скрипт на bash](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/ci/passport.sh),
[программа на Python](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/graph.py)
и тест на Java. Ключей больше, а правила те же: без пробелов вокруг `=`,
без экранирования, комментарий отдельной строкой.

---

## Часть 2. Вход и его сумма

### Сверить до первой строки

Новый класс `InputFiles` идёт по входам паспорта и сверяет каждый файл:

```java
for (Passport.Input in : passport.inputs()) {
    Path file = root.resolve(in.file());
    …
    boolean content = in.sha256Tsv() != null; // сумма содержимого или сумма файла
    String expected = content ? in.sha256Tsv() : in.sha256();
    …
    // у несжатого файла содержимое — это он сам
    boolean unzip = content && in.file().endsWith(".gz");
    String actual = unzip ? Hashes.sha256Tsv(file) : Hashes.sha256(file);
    if (!actual.equals(expected)) {
        throw new IllegalStateException("вход %s не тот: в паспорте %.16s…, у файла %.16s…"
                .formatted(in.name(), expected, actual));
    }
}
```

На месте многоточий ещё два отказа: файла нет и в паспорте не записана
сумма. Вход без суммы — тоже отказ, а не «поверим на слово».

В `Main` эта проверка стоит самой первой, раньше генератора:

```java
Passport passport = Passport.read(Path.of(Passport.FILE)); // запускаем из корня проекта
int inputs = InputFiles.check(Path.of(""), passport);      // чужой вход — сборка не начнётся
System.out.println(passport.get("version") + ": входов проверено " + inputs);
```

```bash
java -cp target/classes example.velo.Main out small
```

```
velo-data-v1: входов проверено 1
заложено: конец раньше начала — 10 (0.83 %), записана дважды — 6 (0.50 %)
…
```

Теперь поменяй в паспорте первую цифру суммы, `0ba1…` на `1ba1…`,
и запусти `Main` ещё раз:

```
Exception in thread "main" java.lang.IllegalStateException: вход stations не тот: в паспорте 1ba1570129392b43…, у файла 0ba1570129392b43…
```

До генератора дело не дошло: строки «заложено» в выводе нет. Верни цифру
на место.

⚠️ Запускай `Main` из корня проекта: и паспорт, и пути внутри него ищутся
от текущей папки.

### Погода вышла заново

Побудь соседом и выпусти погоду. Генератор её не читает, нам нужна только
сама проверка:

```bash
printf 'day\tt\n2026-06-01\t18\n' | gzip > target/weather.tsv.gz
gzip -dc target/weather.tsv.gz | sha256sum
```

```
33ae1212da0b9dfecc84bd4d8da086e61473db07958c878057f70e9e79feae26  -
```

В Git Bash перед прочерком встанет звёздочка, сумма от этого не меняется.

Впиши погоду в паспорт. В `inputs` добавь второе имя, а три строки о ней
допиши в конец файла:

```properties
inputs=stations weather
…
input.weather.release=weather-data-v1
input.weather.file=target/weather.tsv.gz
input.weather.sha256_tsv=33ae1212da0b9dfecc84bd4d8da086e61473db07958c878057f70e9e79feae26
```

Запусти `Main`. Он ответит «входов проверено 2». Потом сосед поправил
градусы и выложил файл на то же место:

```bash
printf 'day\tt\n2026-06-01\t19\n' | gzip > target/weather.tsv.gz
java -cp target/classes example.velo.Main out small
```

```
Exception in thread "main" java.lang.IllegalStateException: вход weather не тот: в паспорте 33ae1212da0b9dfe…, у файла ec2e492f83fd58cc…
```

Имя выпуска, имя файла и даже его длина прежние, а сборка стоит. Строку
`release` наш код не читает. Она для человека: по ней видно, что имя
не поменялось и ничем не помогло.

### Сосед только пережал файл

Бывает и безобидный случай: данные те же, а файл сжали другой программой.
Верни 18 градусов, но сожми слабее, `gzip -1`:

```bash
printf 'day\tt\n2026-06-01\t18\n' | gzip -1 > target/weather.tsv.gz
java -cp target/classes example.velo.Main out small
```

Снова «входов проверено 2», хотя байты у файла другие. Помнишь две суммы
из [статьи 5](https://hammerhall.io/ledger/data/5-content-not-bytes)?
Сумма файла отвечает, доехал ли он целым, сумма содержимого — те ли это
данные. Паспорту важно второе, поэтому и ключ называется `sha256_tsv`:

| ключ | что считают | когда годится |
|---|---|---|
| `sha256_tsv` | строки таблицы после распаковки | вход — таблица, её могут пережать |
| `sha256` | байты файла как есть | вход — архив или картинка: «содержимого» отдельно нет |

В фабрике правило то же. Выпуск соседнего набора сверяют по содержимому,
а снимок источника, обычно один архив, — по байтам файла.

Верни паспорт как был: одно имя в `inputs` и ни строки о погоде.

### Одна сумма в двух местах

Сумма станций записана теперь дважды: в описании снимка и в паспорте. Две
записи одного и того же когда-нибудь разойдутся, если их не держать
вместе. Держит тест:

```java
Passport velo = Passport.read(Path.of(Passport.FILE));

assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(1);
assertThat(velo.inputs().getFirst().sha256Tsv())
        .isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
```

Можно было оставить сумму в одном паспорте. Но снимок читают и без него,
например в модульном тесте станций, и защита нужна там же. Мы заплатили
за это повтором и тестом. Когда источник снимут заново, сумму поменяют
в двух файлах, и забыть второй тест не даст.

---

## Часть 3. Соседи

### Когда вход — чужой выпуск

У `velo` один вход, и тот — файл из своего же проекта. Интереснее, когда
набор берёт выпуск другого набора. Вот вход магазина `sto` из фабрики:

```properties
inputs=airports
input.airports.file=airports.tsv.gz
input.airports.release=air-data-v1
input.airports.sha256_tsv=97cc510bc0c24e7eb14abf0c44b9f0cae875e4bcec66cf8cf46e2d0eca89aa10
```

Это три знакомых ключа
из [его паспорта](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/sto/dataset.properties).
Магазин берёт у авиаперевозок список аэропортов. Перед сборкой скрипт
скачивает файл из выпуска, считает сумму и сверяет. Не сошлось — отказ, и смысл
у него тот же, что у нашего:

```bash
# фрагмент: tools/ci/inputs.sh
[ "$HAVE" = "$WANT" ] || fail "вход $NAME ($FILE): $SUM $HAVE, в паспорте $WANT — не тот файл"
```

### Граф наборов

У авиаперевозок свои входы: страны и города из набора «Мир». А у магазина
берёт города аукционный дом. Из паспортов складывается **граф** — точки
и стрелки между ними. Точка здесь — набор, стрелка ведёт от входа к тому,
кто из него собран:

```
wld ───▶ air ───▶ sto ───▶ auc
 │        │        │
 └────────┴────────┴─────▶ mov
```

Это мир, авиаперевозки, магазин, аукционный дом и кино — пять наборов
из десяти, что были в фабрике 8 декабря 2026 года. Полная картинка — в
[README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md)
на том же коммите. Рисует её программа, и рисует по паспортам. Руками
такую картинку вести бесполезно: устареет с первым же новым входом.

По картинке видно, кто кого ждёт: магазин не собрать раньше авиаперевозок,
а кино — раньше магазина.

⚠️ Круга в графе быть не должно. Если аукционному дому нужны города
магазина, а магазину что-нибудь от аукционного дома, то каждый ждёт
сумму другого, и первым не выйдет никто. Фабрика ищет круг раньше, чем
начнёт сборку, и отказывает.

### Вышел новый сосед

Авиаперевозки выпустили набор заново. Кого пересобирать? На рисунке это
магазин, аукционный дом и кино. На полной картинке стрелок двадцать пять,
и глазами по ним уже не пройдёшь. Поэтому у фабрики есть программа, которая
отвечает списком. Вот его начало, снятое на том же коммите:

```bash
python3 -X utf8 -I tools/graph.py --after air
```

```
после нового выпуска air-data-v1 — по порядку; набор пересобрать, если сумма его входа изменилась (иначе он и всё после него через него — как были):
  1. sto — вход airports (airports.tsv.gz из air-data-v1)
  2. auc — вход cities (cities.tsv.gz из sto-data-v1)
```

Всего в списке восемь наборов из десяти, и собирать их все заново — это
часы. Но важнее списка условие в первой строке: «если сумма его входа
изменилась».

Допустим, у авиаперевозок поправили только рейсы. Магазин берёт
аэропорты, а их файл прежний, и сумма та же. Магазин не трогаем, а вместе
с ним и аукционный дом: через магазин до него ничего не дойдёт. Кино
берёт у авиаперевозок и рейсы, его пересобрать придётся.

Без сумм так не решить. Известно было бы одно: сосед вышел заново.
Значит, пересобирай всех. Сумма останавливает волну там, где данные
на самом деле не поменялись.

---

## Часть 4. Чего сумма не скажет

### Что именно поменялось

Сумма отвечает «другой», и только. Был ли там один градус или вся таблица,
по 64 знакам не понять. Чтобы сравнить, нужен прежний файл. Поэтому
скачанный вход хранят у себя, а не рассчитывают скачать ещё раз.

Надеяться на чужое место и правда нельзя. На GitHub файл в выпуске
заменяют одной командой: у `gh release upload` есть флаг `--clobber`,
который удаляет старый файл и кладёт новый под тем же именем. Автор может
это запретить и сделать выпуски неизменяемыми. Но решает он, а не ты.

### Хорошие ли это данные

Первую сумму ты записал сам, когда скачал файл. Если в нём уже была
ошибка, сумма честно охраняет ошибку. Она доказывает, что файл
не поменялся с того дня, и ничего больше. Хорош ли он был в тот день,
проверяют правилами: разбором снимка (статья 2) и инвариантами
([статья 10](https://hammerhall.io/ledger/data/10-planted-dirt)).

### Брать ли новое

Сборка встала. Самое быстрое — посчитать сумму нового файла, вписать
в паспорт, и всё зелёное. В конце концов так и делают, но сначала три
вопроса:

1. Что поменялось? Распакуй старый и новый файл и сравни через `diff`.
2. Нужно ли это нам? Если нет, оставайся на прежнем файле, он у тебя есть.
3. Что станет с нашим набором? Вход другой — и данные другие. Оставишь им
   прежнее имя — сам станешь соседом, с которого началась эта статья.

После этого меняй сумму. В коммите это одна строка, и по ней через год
видно, когда и на что перешли.

Новое имя для новых данных — совет не бесплатный, и фабрика сама его
не держалась. Свои `…-data-v1` она перевыпускала на месте, это видно
по её тегам. Цена — новые суммы в паспортах у всех, кто брал прежний
выпуск.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Код отчёта и имя `weather-data-v1` прежние, а числа другие. Как так
   вышло и что нужно было записать осенью?
2. Почему версия набора лежит в файле, а не в константе?
3. Что `Properties` и `sed` ответят на строку `code = velo`? Чем опасно,
   что ни один не пожалуется?
4. Сосед пережал файл, строки те же. Что скажет сборка с `sha256_tsv`
   и что с `sha256`?
5. Зачем нужен тест, который сравнивает паспорт с описанием снимка?
6. Почему в графе наборов не бывает круга?
7. Вышли новые авиаперевозки, но файл аэропортов прежний. Пересобирать ли
   магазин и аукционный дом?
8. Сумма сошлась. Значит ли это, что данные верные?

---

## Что дальше

[Статья 12 «Выпуск»](https://hammerhall.io/ledger/data/12-release): набор
проверен, входы записаны. Осталось отдать его так, чтобы по дороге ничего
не потерялось, а самый большой файл пролез в предел площадки.

## Первоисточники

* [Java 25: Properties](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Properties.html) —
  как читаются пробелы, двоеточие и обратная косая черта, раздел
  `load(Reader)`;
* [GitHub CLI: gh release upload](https://cli.github.com/manual/gh_release_upload) —
  флаг `--clobber`;
* [GitHub: Immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) —
  что нельзя поменять в неизменяемом выпуске.

---

## Пример целиком

Это песочница `velo` после статьи 11. Новых файлов пять: паспорт, `Passport`,
`InputFiles` и по тесту на каждый класс. `Main` замени целиком, всё прочее
остаётся от статьи 10.

Паспорт лежит в корне проекта, рядом с `pom.xml`.
`dataset.properties`:

```properties
# Паспорт набора: что это, под какой лицензией, какие бывают размеры и что нужно на вход.
# Формат — «ключ=значение»: без пробелов вокруг «=», комментарий — отдельной строкой.
# Тогда файл одинаково читают bash, Python и Java.
code=velo
title=Велопрокат Ольховска
version=velo-data-v1
license=CC0-1.0
profiles=small medium full

# Входы — чужие данные. Сумма считается по содержимому: сожмут файл иначе — вход тот же, поменяют
# хоть одну строку — сборка не начнётся.
inputs=stations
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=0ba1570129392b43928a0f51eba1434eb81f9bbda98daf1038074db62f3401f3
```

Разбор паспорта и список входов:

```java
// src/main/java/example/velo/passport/Passport.java
package example.velo.passport;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * Паспорт набора — файл {@code dataset.properties}: что за набор, версия, лицензия, профили, что нужно
 * на вход. Строки «ключ=значение» без пробелов вокруг «=» и без экранирования, «#» — комментарий: так
 * паспорт одинаково читают bash, Python и Java.
 */
public record Passport(Map<String, String> values) {
    /** Имя файла паспорта в корне проекта. */
    public static final String FILE = "dataset.properties";

    // ключ — строчная латиница, цифры, «_» и «.»: «code = velo» с пробелом сюда не пролезет
    private static final Pattern KEY = Pattern.compile("[a-z][a-z0-9_.]*");

    /** Вход: имя, файл и эталонная сумма — {@code sha256_tsv} (содержимого) или {@code sha256} (файла). */
    public record Input(String name, String file, String sha256Tsv, String sha256) {
    }

    public Passport {
        // порядок ключей — как в файле: так понятнее сообщения и печать
        values = Collections.unmodifiableMap(new LinkedHashMap<>(values));
    }

    /** Прочитать паспорт из файла (UTF-8). */
    public static Passport read(Path file) throws IOException {
        return parse(Files.readAllLines(file, StandardCharsets.UTF_8));
    }

    /** Разобрать строки паспорта; кривая строка или ключ дважды — исключение с номером строки. */
    public static Passport parse(List<String> lines) {
        Map<String, String> values = new LinkedHashMap<>();
        for (int n = 1; n <= lines.size(); n++) {
            String line = lines.get(n - 1);
            if (line.isBlank() || line.strip().startsWith("#")) continue; // пусто или комментарий
            int eq = line.indexOf('=');
            String key = eq < 0 ? line : line.substring(0, eq);
            String value = eq < 0 ? "" : line.substring(eq + 1);
            // пробел перед значением bash сохранит, а Properties съест — они разойдутся; «\» — экранирование
            boolean bad = eq < 0 || !KEY.matcher(key).matches()
                    || !value.equals(value.strip()) || value.contains("\\");
            if (bad) throw new IllegalArgumentException(FILE + ":" + n + ": не «ключ=значение»: " + line);
            if (values.putIfAbsent(key, value) != null) {
                throw new IllegalArgumentException(FILE + ":" + n + ": ключ " + key + " — второй раз");
            }
        }
        return new Passport(values);
    }

    /** Значение ключа; ключа нет — исключение: паспорт неполный. */
    public String get(String key) {
        String v = values.get(key);
        if (v == null) throw new IllegalArgumentException(FILE + ": нет ключа " + key);
        return v;
    }

    /** Значение через пробел — список: {@code profiles=small medium full}; ключа нет — пустой список. */
    public List<String> list(String key) {
        String v = values.getOrDefault(key, "");
        return v.isEmpty() ? List.of() : List.of(v.split(" +"));
    }

    /** Входы из {@code inputs=…} — каждый со своими {@code input.<имя>.*}. */
    public List<Input> inputs() {
        List<Input> out = new ArrayList<>();
        for (String name : list("inputs")) {
            String k = "input." + name + ".";
            String file = get(k + "file");
            out.add(new Input(name, file, values.get(k + "sha256_tsv"), values.get(k + "sha256")));
        }
        return out;
    }
}
```

Сверка входов с паспортом:

```java
// src/main/java/example/velo/passport/InputFiles.java
package example.velo.passport;

import example.velo.io.Hashes;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * Проверка входов до сборки: лежит ли файл и тот ли он, что записан в паспорте. Чужой набор мог выйти заново
 * под прежним именем — имя об этом не скажет, скажет сумма.
 */
public final class InputFiles {
    private InputFiles() {
    }

    /** Проверить все входы паспорта; пути — от папки {@code root}. Вернуть, сколько проверено. */
    public static int check(Path root, Passport passport) throws IOException {
        for (Passport.Input in : passport.inputs()) {
            Path file = root.resolve(in.file());
            if (!Files.isRegularFile(file)) {
                throw new IllegalStateException("вход " + in.name() + ": нет файла " + in.file());
            }
            boolean content = in.sha256Tsv() != null; // сумма содержимого или сумма файла
            String expected = content ? in.sha256Tsv() : in.sha256();
            if (expected == null) {
                throw new IllegalStateException("вход " + in.name() + ": в паспорте нет суммы");
            }
            // у несжатого файла содержимое — это он сам
            boolean unzip = content && in.file().endsWith(".gz");
            String actual = unzip ? Hashes.sha256Tsv(file) : Hashes.sha256(file);
            if (!actual.equals(expected)) {
                throw new IllegalStateException("вход %s не тот: в паспорте %.16s…, у файла %.16s…"
                        .formatted(in.name(), expected, actual));
            }
        }
        return passport.inputs().size();
    }
}
```

В `Main` новые три строки, про паспорт и входы:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/** Собрать набор: {@code java -cp target/classes example.velo.Main ПАПКА [small|medium|full]}. */
public final class Main {
    /** Начальное число случайности. Поменяешь — выйдет другой набор. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("запуск: java -cp target/classes example.velo.Main ПАПКА [small|medium|full]");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        Passport passport = Passport.read(Path.of(Passport.FILE)); // запускаем из корня проекта
        int inputs = InputFiles.check(Path.of(""), passport);      // чужой вход — сборка не начнётся
        System.out.println(passport.get("version") + ": входов проверено " + inputs);
        // не сказали какой — берём маленький: он собирается за секунду
        Profile profile = args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL;
        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("заложено: " + invariants.report());
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("ссылок проверено %d, номера заняли %d байт%n", refs.checked(), refs.bytes());
    }

    /** Сначала проверить таблицу, потом записать: набор с битой ссылкой до диска не доходит. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d строк  содержимое %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

Тест паспорта перебирает строки, на которых читатели разошлись бы:

```java
// src/test/java/example/velo/passport/PassportTest.java
package example.velo.passport;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class PassportTest {

    @Test
    void readsKeysListsAndInputs() {
        Passport p = Passport.parse(List.of(
                "# паспорт",
                "code=velo",
                "",
                "profiles=small medium full",
                "inputs=stations",
                "input.stations.file=stations.tsv",
                "input.stations.sha256=abc"));
        assertThat(p.get("code")).isEqualTo("velo");
        assertThat(p.list("profiles")).containsExactly("small", "medium", "full");
        assertThat(p.inputs()).containsExactly(new Passport.Input("stations", "stations.tsv", null, "abc"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"code = velo", "code =velo", "code= velo", "code", "Code=velo", "path=C:\\velo"})
    void rejectsWhatBashAndJavaWouldReadDifferently(String line) {
        assertThatThrownBy(() -> Passport.parse(List.of("# шапка", line)))
                .hasMessageContaining("dataset.properties:2");
    }

    @Test
    void rejectsKeyTwice() {
        assertThatThrownBy(() -> Passport.parse(List.of("code=velo", "code=bike")))
                .hasMessageContaining("второй раз");
    }

    @Test
    void missingKeyIsAnError() {
        assertThatThrownBy(() -> Passport.parse(List.of("code=velo")).get("version"))
                .hasMessageContaining("нет ключа version");
    }
}
```

Тест входов сам выпускает погоду, перевыпускает её и пережимает:

```java
// src/test/java/example/velo/passport/InputFilesTest.java
package example.velo.passport;

import example.velo.io.Hashes;
import example.velo.snapshot.Snapshot;
import example.velo.source.StationSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.zip.Deflater;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** Вход — набор-сосед: погода Ольховска, выпуск {@code weather-data-v1}. */
class InputFilesTest {
    private static final String WEATHER = "day\tt\n2026-06-01\t18\n";

    @TempDir
    Path dir;
    private Path file;

    @BeforeEach
    void neighbourIsReleased() throws IOException {
        file = dir.resolve("weather.tsv.gz");
        write(WEATHER, Deflater.DEFAULT_COMPRESSION);
    }

    private void write(String text, int level) throws IOException {
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(file)) {
            {
                def.setLevel(level);
            }
        }) {
            out.write(text.getBytes(StandardCharsets.UTF_8));
        }
    }

    private static Passport passport(String sumLine) {
        return Passport.parse(List.of("inputs=weather", "input.weather.file=weather.tsv.gz", sumLine));
    }

    @Test
    void rightFilePasses() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));

        assertThat(InputFiles.check(dir, p)).isEqualTo(1);
    }

    /** Сосед вышел заново под прежним именем: было 18 градусов, стало 19. */
    @Test
    void releaseReplacedInPlaceIsNoticed() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        write(WEATHER.replace("18", "19"), Deflater.DEFAULT_COMPRESSION);

        assertThatThrownBy(() -> InputFiles.check(dir, p))
                .hasMessageStartingWith("вход weather не тот: в паспорте");
    }

    /** Те же данные, другое сжатие: сумма содержимого не заметит, сумма файла — заметит. */
    @Test
    void contentSumSurvivesRecompression() throws IOException {
        Passport byContent = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        Passport byFile = passport("input.weather.sha256=" + Hashes.sha256(file));
        write(WEATHER, Deflater.NO_COMPRESSION);

        assertThat(InputFiles.check(dir, byContent)).isEqualTo(1);
        assertThatThrownBy(() -> InputFiles.check(dir, byFile)).hasMessageStartingWith("вход weather не тот");
    }

    @Test
    void inputWithoutSumOrFileIsRefused() throws IOException {
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("вход weather: в паспорте нет суммы");
        Files.delete(file);
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("вход weather: нет файла weather.tsv.gz");
    }

    /** Паспорт самого velo: вход на месте, и его сумма — та же, что в описании снимка. */
    @Test
    void ownPassportMatchesTheSnapshot() throws IOException {
        Passport velo = Passport.read(Path.of(Passport.FILE));

        assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(1);
        assertThat(velo.inputs().getFirst().sha256Tsv())
                .isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
    }
}
```
