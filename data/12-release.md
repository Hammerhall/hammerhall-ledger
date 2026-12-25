# Выпуск: как разрезать файл больше 2 ГиБ для GitHub Releases и собрать обратно

> «Как сделать свою базу данных» · статья 12 · читать минут 20
>
> **Для кого.** Набор данных готов, а файл с большой таблицей площадка
> не принимает. Или папка есть, но непонятно, что положить рядом
> с таблицами. Чтобы повторить, нужны JDK 25, Maven и песочница `velo`
> после
> [статьи 11](https://hammerhall.io/ledger/data/11-passport-and-inputs).
>
> **Что будет.** Где раздают большие файлы и сколько туда помещается.
> Почему режут файл, а не таблицу, и как собрать части обратно. Манифест —
> опись, по которой скачавший проверит, что доехало всё.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем резать файл

В наборе о банках из `hammerhall-data` есть таблица проводок, в ней
144 миллиона строк. Сжатая, она весит 2,85 ГБ. А GitHub, откуда набор
скачивают, принимает файлы меньше 2 ГиБ, это примерно 2,15 ГБ. Программа,
которая пишет набор, отработала, проверки зелёные, но отдать таблицу
нельзя.

Выбросить лишние строки не выйдет. Остаток на счёте — это сумма его
проводок, и без любой из них он не сойдётся. Остаётся резать.

Если ты пришёл за одним ответом, вот он. Нужны три команды: первую
запускает тот, кто отдаёт файл, две другие — тот, кто скачал.

```bash
split -b 1900M -a 3 --numeric-suffixes=1 big.tsv.gz big.tsv.gz.    # части .001, .002, …
cat big.tsv.gz.??? > big.tsv.gz                                    # собрать обратно
sha256sum big.tsv.gz                                               # сверить с суммой целого файла
```

Последняя команда печатает сумму файла — строку, которая меняется
от любого изменённого байта
([статья 2](https://hammerhall.io/ledger/data/2-source-snapshot)).
Скачавшему нужно ещё знать, какой она должна быть. Поэтому рядом с файлами
кладут опись.

Дальше пройдём весь путь на `velo`, генераторе данных выдуманного
велопроката в городе Ольховске. Велопроката в `hammerhall-data` нет — это
пример для статьи. Сейчас `velo` кладёт в папку четыре таблицы: станции,
велосипеды, клиентов и поездки. Каждая — текст со столбцами через
табуляцию, сжатый программой `gzip`, отсюда и `.tsv.gz`. По такой папке
не понять, какая это версия и всё ли на месте. К концу статьи она станет
выпуском — папкой, которую не стыдно отдать другим (статья 1).

Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Куда выложить большой файл

### Почему не рядом с кодом

Первая мысль — закоммитить папку в репозиторий. О файле больше 50 МиБ
GitHub предупредит, а больше 100 МиБ не примет вовсе.

Маленькому файлу там тоже не место. Git хранит каждую версию. Поправил
генератор десять раз — в истории лежат десять наборов, и обычный
`git clone` скачает их вместе с кодом. А нужен человеку один.

### GitHub Releases

**GitHub Releases** — раздел репозитория, где к версии кода прикладывают
готовые файлы. Они лежат отдельно от истории, и `git clone` их
не скачивает. Ставить ничего не нужно, раздел уже есть на странице
репозитория. Выпуск держится за **тег**, имя одного коммита. По тегу
видно, каким кодом собраны файлы.

Пределы названы на странице документации «About releases»:

* в одном выпуске — до 1000 файлов;
* каждый файл — меньше 2 ГиБ;
* общий размер не ограничен.

⚠️ Соседняя страница, «About large files on GitHub», говорит иначе. По
ней файл выпуска должен быть меньше предела Git LFS на твоём тарифе.
Git LFS — отдельное хранилище GitHub для больших файлов. Его предел —
2 ГБ на тарифах Free и Pro, 4 ГБ на Team и 5 ГБ на Enterprise Cloud.
Какая из страниц точнее, GitHub не говорит. Держись меньшего числа, 2 ГБ.

Читая такие числа, смотри на букву «и». Гибибайт считают степенями 1024,
гигабайт — степенями 1000:

```
2 ГиБ    = 2 × 1024 × 1024 × 1024 = 2 147 483 648 байт
2 ГБ     = 2 × 1000 × 1000 × 1000 = 2 000 000 000 байт
1900 МиБ = 1900 × 1024 × 1024     = 1 992 294 400 байт
```

В `hammerhall-data` режут по 1900 МиБ. Такая часть проходит по обеим
страницам, как их ни читай.

---

## Часть 2. Режем файл, а не таблицу

### Почему не по строкам

Напрашивается другой способ: первые сто миллионов строк положить в один
файл, остальные — во второй. Каждый кусок останется таблицей, его можно
открыть сам по себе. Сравним:

| что происходит | режем таблицу по строкам | режем файл по байтам |
|---|---|---|
| кусок без остальных | читается | не читается |
| заголовок со столбцами | только в первом файле | один, как был |
| сумма содержимого | у каждого куска своя | одна на таблицу |
| сменился предел площадки | другие куски и другие суммы | другой только список частей |

С заголовком беда тихая. Программа, которая ждёт его первой строкой,
во втором куске примет за заголовок поездку и выбросит её. Можно повторить
заголовок в каждом файле. Тогда в склеенной таблице он окажется ещё раз,
посередине.

Важнее две последние строки. Сумма содержимого считается по разжатому
тексту и отвечает на вопрос, те ли это данные
([статья 5](https://hammerhall.io/ledger/data/5-content-not-bytes)).
Предел сменила площадка, в таблице не изменилось ничего. А суммы кусков
скажут, что данные другие.

🔑 Режут файл, а не таблицу. Предел — забота площадки, и данные о нём
знать не должны.

### Кусок байт

В `velo` этим занят класс `Parts`. Метод `split` считает, сколько нужно
частей, и копирует байты по порядку:

```java
long count = (size + limit - 1) / limit; // деление с округлением вверх
…
    for (int n = 1; n <= count; n++) {
        Path p = part(file, n);
        long left = Math.min(limit, size - (n - 1) * limit); // последняя часть — остаток
        …
```

Что внутри файла, метод не смотрит: он режет сжатые байты, а не строки.
Файл не больше предела он не трогает, а большой после разрезания удаляет.
Иначе в выпуске лежали бы и целый файл, и его части, и кто-нибудь скачал
бы всё сразу.

Предел в `velo` — 16 КиБ. Он нарочно маленький, чтобы части появились
уже на маленьком наборе.

### Три цифры в имени

```java
return file.resolveSibling(file.getFileName() + "." + String.format(Locale.ROOT, "%03d", n));
```

Из `ride.tsv.gz` выходят `ride.tsv.gz.001` и `ride.tsv.gz.002`. Нули
впереди нужны для порядка. Звёздочку в `cat ride.tsv.gz.*` bash заменяет
именами файлов по алфавиту. Вот двенадцать частей без нулей:

```
ride.tsv.gz.1 ride.tsv.gz.10 ride.tsv.gz.11 ride.tsv.gz.12 ride.tsv.gz.2 ride.tsv.gz.3 …
```

Десятая часть встала сразу за первой, и склеится уже другой файл. Пока
частей девять, всё сходится. Ошибка дождётся большого набора. С тремя
цифрами порядок имён и порядок частей — одно и то же.

Трёх цифр хватает на 999 частей, дальше `Parts.split` отказывается резать.
Больше тысячи файлов в один выпуск GitHub и сам не возьмёт. А `Locale.ROOT`
просит обычные цифры на любой машине: с египетской локалью та же строка
даёт «٠٠١».

### Попробуй у себя

Возьми файлы из «Примера целиком», шесть новых и два изменённых, и положи
их в `velo` поверх прежних. На Windows запускай команды в Git Bash. Если
вместо русских букв видишь кракозябры, напиши сразу после `java` два флага,
`-Dstdout.encoding=UTF-8 -Dstderr.encoding=UTF-8`: второй — для исключений.
Прежнюю папку `out` удали: сборка пишет только в пустую.

```bash
mvn verify
java -cp target/classes example.velo.Main out small
```

```
velo-data-v1: входов проверено 1
заложено: конец раньше начала — 10 (0.83 %), записана дважды — 6 (0.50 %)
station.tsv.gz       16 строк, частей 0, содержимое 0ba1570129392b43…
bike.tsv.gz         200 строк, частей 0, содержимое 593334be3915ef9c…
rider.tsv.gz         69 строк, частей 0, содержимое 807e4d29112cd682…
ride.tsv.gz        1209 строк, частей 2, содержимое 31be23ec3a39c546…
ссылок проверено 5036
```

Слово `small` — маленький размер набора
([статья 9](https://hammerhall.io/ledger/data/9-three-sizes)). Строка
«заложено» говорит о нарочных ошибках в поездках
([статья 10](https://hammerhall.io/ledger/data/10-planted-dirt)).

Разрезаны только поездки: остальные три файла меньше 16 КиБ. Склей части
и сверь сумму с описью, файлом `manifest.json` в той же папке:

```bash
cat out/ride.tsv.gz.??? | sha256sum
grep -A 3 '"table": "ride"' out/manifest.json
```

```
cbdd76f5a98c294e8095b05889192cab54d81be227aab0cfb47e5fa5bb773dd8  -
      "table": "ride",
      "rows": 1209,
      "bytes": 25578,
      "sha256": "cbdd76f5a98c294e8095b05889192cab54d81be227aab0cfb47e5fa5bb773dd8",
```

Команда `cat` печатает файлы подряд. `.???` в имени — **маска**: каждый
`?` заменяет один любой знак. Твоя сумма может отличаться от этой: сжатые
байты зависят от библиотеки, которая их сжала. Но сумма склеенного файла
и сумма в твоей описи обязаны совпасть. Звёздочка в Git Bash — не часть
суммы.

⚠️ Маска `ride.tsv.gz.0*` здесь тоже сработала бы, а на полном наборе
подвела. Там частей больше ста, с нуля начинаются только 99, и файл выйдет
короче. Пиши `.???`.

⚠️ В PowerShell на Windows `cat` — другая команда: она читает текст,
а не байты. В обычной командной строке части склеивает
`copy /b ride.tsv.gz.001 + ride.tsv.gz.002 ride.tsv.gz`. Без `/b` команда
`copy` считает файлы текстом и останавливается на первом байте 26,
а в сжатом файле он встретится почти наверняка.

### Что внутри одной части

Попробуй прочитать части по отдельности:

```bash
gzip -dc < out/ride.tsv.gz.001 | tail -n 2
```

```
gzip: stdin: unexpected end of file
771	99	21	12	14	2026-07-30T04:14:52Z	2026-07-30T04:38:48Z	205.78
772	107	3
```

Из 1209 поездок первая часть отдала 771, а 772-я оборвалась на номере
клиента. Со второй ещё хуже:

```bash
gzip -dc < out/ride.tsv.gz.002
```

```
gzip: stdin: not in gzip format
```

Метка, по которой `gzip` узнаёт свои файлы, стоит в начале и осталась
в первой части. Поэтому из второй не прочесть ни строки.

Это и есть цена. Потерял одну часть — потерял таблицу. И места на диске
нужно вдвое больше: под части и под целый файл. От второй беды спасает
чтение на лету, `cat out/ride.tsv.gz.??? | gzip -dc`. В Java то же делает
`Parts.open`: отдаёт один поток, который читает части по очереди.

### Другой предел, тот же набор

Проверим обещание из таблицы. Поменяй в `Parts` предел `16 * 1024`
на `8 * 1024`, собери выпуск в другую папку и сравни описи:

```bash
mvn -q compile
java -cp target/classes example.velo.Main out-8k small
diff out/manifest.json out-8k/manifest.json
```

```
41c41
<       "parts": ["ride.tsv.gz.001", "ride.tsv.gz.002"]
---
>       "parts": ["ride.tsv.gz.001", "ride.tsv.gz.002", "ride.tsv.gz.003", "ride.tsv.gz.004"]
```

Частей стало четыре, и только это попало в опись. Число строк, размер
целого файла и обе суммы прежние. Верни предел на место и собери: `mvn -q compile`.

---

## Часть 3. Манифест: опись выпуска

### Что в нём

**Манифест** — файл со списком всего, что отдали: что это за набор, какие
в нём файлы и какие у них суммы. С такой описью ездит груз. Получатель
сверяет ящики со списком и видит, чего не хватает.

Манифест `velo` пишет сама сборка, в файл `manifest.json`. **JSON** —
текстовый формат из пар «имя: значение», его читают программы на любом
языке. Вот он без первых трёх таблиц:

```json
{
  "dataset": "velo",
  "version": "velo-data-v1",
  "profile": "small",
  "seed": 42,
  "files": [
    …
    {
      "name": "ride.tsv.gz",
      "table": "ride",
      "rows": 1209,
      "bytes": 25578,
      "sha256": "cbdd76f5a98c294e8095b05889192cab54d81be227aab0cfb47e5fa5bb773dd8",
      "sha256_tsv": "31be23ec3a39c5463bbb03e4bd4869a4c83a5346f3f0ed821a6b3ff7e70ab6ba",
      "parts": ["ride.tsv.gz.001", "ride.tsv.gz.002"]
    }
  ]
}
```

* Верхние строки отвечают, что это за набор: версия, размер и `seed`,
  начальное число случайности
  ([статья 4](https://hammerhall.io/ledger/data/4-repeatable-randomness)).
* `sha256` — сумма файла, `sha256_tsv` — сумма содержимого. Обе у целого
  файла, а не у частей. Склеил, сверил один раз — и знаешь, что все части
  на месте и порядок верный.
* За это тоже платим. Сумма не скажет, какая из частей испорчена,
  и скачивать придётся обе.

Даты сборки в манифесте нет намеренно. С ней два прогона одной программы
давали бы разные файлы, и покраснел бы тест
`twoBuildsGiveTheSameRelease`. Он собирает выпуск дважды и требует
одинаковых байтов во всех файлах. Ради таких тестов сборка в `Main`
вынесена в отдельный метод `build`.

Текст JSON класс `Manifest` складывает сам: ради десятка полей библиотека
не нужна. ⚠️ Трудное место здесь одно — кавычка внутри значения. В JSON
перед ней ставят обратную косую черту. Забудешь — и файл перестанет
читаться на первом же названии с кавычками. Для этого есть метод `quote`
и тест `quotesWhatJsonNeeds`.

### Манифест пишут последним

```java
for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));   // LICENSE, SOURCE.md
Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
        List.copyOf(files));
m.write(dir);                                                                        // последняя запись
```

Сломаем сборку перед самым концом. Спрячь `SOURCE.md`, описание набора,
и собери выпуск в новую папку:

```bash
mv release/SOURCE.md SOURCE.bak
java -cp target/classes example.velo.Main out-broken small
ls out-broken
mv SOURCE.bak release/SOURCE.md
```

```
…
Exception in thread "main" java.nio.file.NoSuchFileException: release/SOURCE.md
…
LICENSE
bike.tsv.gz
ride.tsv.gz.001
ride.tsv.gz.002
rider.tsv.gz
station.tsv.gz
```

Все таблицы на месте, и папка похожа на готовую. Но `manifest.json` в ней
нет. По этому признаку недособранный выпуск узнаёт любой, даже не зная,
что пошло не так. Напиши манифест первым — и недособранная папка выглядела
бы целой.

### Папка обязана быть пустой

Запусти сборку в `out` ещё раз:

```bash
java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalStateException: папка выпуска не пуста: out
```

Перезаписать файлы кажется удобнее. Но представь, что прошлый выпуск
лежал тремя частями, а новый — двумя. Первые две перезапишутся, третья
останется от прошлого раза. Маска `.???` подхватит и её.

Мы проверили, что будет дальше. `gzip` распакует такой файл, вернёт все
строки и лишь предупредит о мусоре в конце. А сумма не сойдётся.
Скачавший решит, что виновата сеть, и пойдёт качать заново.

Чистить папку сама программа тоже не станет. Однажды ей передадут не тот
путь, и она сотрёт чужое. Отказ дешевле.

### Как это в `hammerhall-data`

Там режет не Java, а
[шаг сборки на GitHub](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L407-L424).
Главное в нём — проверка самого себя:

```bash
# фрагмент: hammerhall-data, .github/workflows/data.yml
split -n "$n" -a 3 --numeric-suffixes=1 "$f" "$f."
want=$(sha256sum < "$f" | cut -d' ' -f1)
have=$(cat "$f".[0-9][0-9][0-9] | sha256sum | cut -d' ' -f1)
[ "$want" = "$have" ] || { echo "::error::$f: части не склеиваются в тот же файл"; exit 1; }
```

Части склеивают ещё до того, как выложить. Сумма не сошлась — выпуска
не будет. Таблица проводок из начала статьи лежит там двумя частями.

Есть и отличие. Там режут, когда манифест уже записан, поэтому частей
в нём нет. О них говорят заметки к выпуску, там же стоит команда склейки.
В `velo` части названы в манифесте, и недостающую найдёт программа.

### Выложить

Собери полный набор и поставь тег. Папку `out-full` от статьи 9 сначала удали.
Выпуск создаст `gh`, программа GitHub для терминала:

```bash
java -cp target/classes example.velo.Main out-full full
git tag velo-data-v1
git push origin velo-data-v1
gh release create velo-data-v1 out-full/* --verify-tag --draft \
    --title velo-data-v1 --notes-file release/SOURCE.md
```

Последние две команды для этой статьи не запускали: им нужен твой
репозиторий на GitHub. Флаги взяты из справки `gh`. `--draft` создаёт черновик:
посмотри список файлов глазами и потом опубликуй. `--verify-tag`
останавливает команду, если тега на GitHub нет. Без него `gh` поставит
тег сам, на последний коммит главной ветки.

Поездки полного `velo` у нас легли 135 частями, у другой сборки Java — 136:
она сжимает иначе. Предел здесь нарочно мал. В своём наборе поставь
1900 МиБ, и частей почти никогда не будет.

🔴 Опубликованное скачают. Выпуск можно убрать со страницы, но не с чужих
дисков. Поэтому до публикации открой `SOURCE.md` и `LICENSE` и проверь,
что в папке нет лишнего. О нарочных ошибках `SOURCE.md` предупреждает
одной строкой. Ни видов, ни чисел в текстах выпуска нет, это держит тест
`plantedSharesStayOutOfTheRelease`.

Нашёл ошибку после публикации — выпускай `velo-data-v2`, а не меняй файлы
под старым именем. Почему и чего стоит обратное, рассказала
[статья 11](https://hammerhall.io/ledger/data/11-passport-and-inputs).

💡 GitHub умеет запретить такую подмену. В настройках репозитория включают
неизменяемые выпуски, и после публикации файл уже не добавить, не заменить
и не удалить.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Почему файл набора не кладут в репозиторий рядом с кодом, даже если он
   маленький?
2. Файл весит 2 100 000 000 байт. Поместится ли он в выпуск GitHub
   по странице «About releases»? А по странице «About large files»
   на бесплатном тарифе?
3. Таблицу разрезали по строкам на три файла, заголовок есть в первом.
   Что потеряет программа, которая ждёт заголовок в каждом?
4. Части назвали `.1`, `.2` … `.15`. Почему на маленьком наборе всё
   сошлось, а на большом нет?
5. Предел части уменьшили вдвое. Что изменится в манифесте и что
   останется?
6. Сборка упала на середине. По какому признаку это увидит тот, кому
   досталась папка?
7. В папке осталась лишняя часть от прошлого выпуска. `gzip` файл
   распаковал. Почему это всё равно беда?

---

## Что дальше

[Статья 13 «Проверка у того, кто скачал»](https://hammerhall.io/ledger/data/13-check-after-download):
манифест лежит в той же папке, что и таблицы. Кто заменит таблицы, заменит
и его, и всё сойдётся. Как узнать, что это тот самый выпуск, и загрузить
его в свою базу.

## Первоисточники

* [GitHub: About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) —
  что такое выпуск и пределы на файл;
* [GitHub: About large files on GitHub](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github) —
  пределы для файлов в репозитории и второе чтение предела для выпусков;
* [GitHub CLI: gh release create](https://cli.github.com/manual/gh_release_create) —
  все флаги команды, которой выкладывают выпуск;
* [Microsoft: copy](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/copy) —
  как склеить файлы на Windows и зачем нужен `/b`;
* [hammerhall-data: README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md) —
  состав настоящего выпуска и команды для скачавшего.

---

## Пример целиком

Это песочница `velo` после статьи 12. Нужны JDK 25 и Maven, а для команд —
`cat`, `gzip` и `sha256sum`: в Linux и в Git Bash они уже есть. Остальные
файлы — из [статей 1–11](https://hammerhall.io/ledger/data/1-why-own-data),
они не меняются. Новых файлов шесть, `Main.java` замени целиком.

В `release/SOURCE.md` перед «Ссылками на авторов» добавь раздел
`## Осторожно`. Скачавшему он говорит, что ошибки в данных не случайны:

```
В поездках есть ошибки, заложенные нарочно: настоящие данные чистыми не бывают. Какие и сколько — не пишем:
их ищут.
```

Опись, разрезание и сборка папки:

```java
// src/main/java/example/velo/release/Manifest.java
package example.velo.release;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * {@code manifest.json} выпуска: что за набор и какие в нём файлы. JSON пишем руками — библиотека ради
 * десятка полей не нужна. Порядок полей и отступы постоянны, времени сборки нет: два прогона дают один
 * и тот же файл, до байта.
 */
public record Manifest(String dataset, String version, String profile, long seed, List<TableFile> files) {
    /** Имя файла манифеста в папке выпуска. */
    public static final String FILE = "manifest.json";

    /**
     * Файл таблицы: строки данных (без заголовка), байты и sha256 файла {@code .tsv.gz}, sha256 разжатого TSV
     * и части, если файл лежит частями ({@link Parts}); суммы и байты — целого файла, не частей.
     */
    public record TableFile(String name, String table, long rows, long bytes, String sha256, String sha256Tsv,
                            List<String> parts) {
    }

    /** Текст манифеста: поля по одному на строке, в конце — перевод строки. */
    public String toJson() {
        List<String> list = new ArrayList<>();
        for (TableFile f : files) {
            list.add(object("    ", List.of(
                    "\"name\": " + quote(f.name()),
                    "\"table\": " + quote(f.table()),
                    "\"rows\": " + f.rows(),
                    "\"bytes\": " + f.bytes(),
                    "\"sha256\": " + quote(f.sha256()),
                    "\"sha256_tsv\": " + quote(f.sha256Tsv()),
                    "\"parts\": " + array(f.parts()))));
        }
        String fileList = list.isEmpty() ? "[]" : "[\n" + String.join(",\n", list) + "\n  ]";
        return object("", List.of(
                "\"dataset\": " + quote(dataset),
                "\"version\": " + quote(version),
                "\"profile\": " + quote(profile),
                "\"seed\": " + seed,
                "\"files\": " + fileList)) + "\n";
    }

    /** Записать {@code manifest.json} в папку выпуска (UTF-8). */
    public Path write(Path dir) throws IOException {
        return Files.writeString(dir.resolve(FILE), toJson(), StandardCharsets.UTF_8);
    }

    /** Объект JSON: каждое поле — своей строкой, с отступом на два пробела глубже скобок. */
    private static String object(String indent, List<String> fields) {
        String sep = ",\n" + indent + "  ";
        return indent + "{\n" + indent + "  " + String.join(sep, fields) + "\n" + indent + "}";
    }

    /** Массив строк JSON в одну строку: {@code ["a", "b"]}. */
    private static String array(List<String> items) {
        List<String> quoted = new ArrayList<>();
        for (String s : items) quoted.add(quote(s));
        return "[" + String.join(", ", quoted) + "]";
    }

    /** Строка JSON: у «"» и «\» впереди — обратная косая черта, управляющие знаки — числовым кодом. */
    static String quote(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            if (c == '"' || c == '\\') sb.append('\\').append(c);
            // перевод строки, табуляция и прочие управляющие знаки
            else if (c < 0x20) sb.append(String.format(Locale.ROOT, "\\u%04x", (int) c));
            else sb.append(c); // кириллица — как есть: JSON — это UTF-8
        }
        return sb.append('"').toString();
    }
}
```

```java
// src/main/java/example/velo/release/Parts.java
package example.velo.release;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.SequenceInputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.stream.Stream;

/**
 * Большой файл выпуска — частями {@code <файл>.001}, {@code <файл>.002}, …: кусками байт по порядку.
 * Склеенные, части дают тот же файл (sha256 — тот же); таблица не меняется, меняется только то, как файл
 * лежит в выпуске. Настоящий предел ставит площадка: GitHub, например, принимает файлы меньше 2 ГиБ.
 */
public final class Parts {
    /** Предел части — 16 КиБ, нарочно маленький: чтобы части появились уже на {@code small}. */
    public static final long DEFAULT_LIMIT = 16 * 1024;

    private Parts() {
    }

    /** Имя части номер {@code n}: {@code ride.tsv.gz} → {@code ride.tsv.gz.001}. */
    public static Path part(Path file, int n) {
        return file.resolveSibling(file.getFileName() + "." + String.format(Locale.ROOT, "%03d", n));
    }

    /**
     * Файл больше {@code limit} байт заменить частями не больше {@code limit} и вернуть их по порядку; файл
     * не больше предела остаётся как есть — пустой список.
     */
    public static List<Path> split(Path file, long limit) throws IOException {
        long size = Files.size(file);
        if (size <= limit) return List.of();
        long count = (size + limit - 1) / limit; // деление с округлением вверх
        if (count > 999) throw new IllegalArgumentException(file + ": частей " + count + " — больше 999");
        List<Path> parts = new ArrayList<>();
        byte[] buf = new byte[8192];
        try (InputStream in = Files.newInputStream(file)) {
            for (int n = 1; n <= count; n++) {
                Path p = part(file, n);
                long left = Math.min(limit, size - (n - 1) * limit); // последняя часть — остаток
                try (OutputStream out = Files.newOutputStream(p)) {
                    while (left > 0) {
                        int got = in.read(buf, 0, (int) Math.min(buf.length, left));
                        if (got < 0) throw new IOException(file + ": файл стал короче, пока резали");
                        out.write(buf, 0, got);
                        left -= got;
                    }
                }
                parts.add(p);
            }
        }
        Files.delete(file); // в выпуске лежат только части
        return parts;
    }

    /** Части файла по порядку: {@code .001}, {@code .002}, …; нет ни одной — пусто, пропущена — ошибка. */
    public static List<Path> find(Path file) throws IOException {
        String prefix = file.getFileName() + ".";
        List<Path> parts = new ArrayList<>();
        try (Stream<Path> s = Files.list(file.toAbsolutePath().getParent())) {
            s.map(p -> p.getFileName().toString())
                    .filter(n -> n.startsWith(prefix) && n.substring(prefix.length()).matches("[0-9]{3}"))
                    .sorted() // три цифры с нулями впереди: порядок строк — порядок номеров
                    .forEach(n -> parts.add(file.resolveSibling(n)));
        }
        for (int i = 0; i < parts.size(); i++) {
            // дыра («.001», «.003») — выпуск испорчен: склеили бы не тот файл
            if (!parts.get(i).equals(part(file, i + 1))) {
                throw new IOException(file + ": нет части " + part(file, i + 1).getFileName());
            }
        }
        return parts;
    }

    /** Склеить части по порядку в {@code file} — как {@code cat file.??? > file}. */
    public static Path join(Path file) throws IOException {
        List<Path> parts = find(file);
        if (parts.isEmpty()) throw new IOException(file + ": нет ни одной части");
        try (OutputStream out = Files.newOutputStream(file)) {
            for (Path p : parts) Files.copy(p, out);
        }
        return file;
    }

    /** Прочитать файл целиком, лежит он одним куском или частями (части склеиваются на лету). */
    public static InputStream open(Path file) throws IOException {
        if (Files.isRegularFile(file)) return Files.newInputStream(file);
        List<InputStream> in = new ArrayList<>();
        for (Path p : find(file)) in.add(Files.newInputStream(p));
        if (in.isEmpty()) throw new IOException(file + ": нет ни файла, ни частей");
        return new SequenceInputStream(Collections.enumeration(in));
    }
}
```

```java
// src/main/java/example/velo/release/Release.java
package example.velo.release;

import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.io.TsvGzWriter;
import example.velo.passport.Passport;
import example.velo.schema.Table;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

/** Папка выпуска: таблицы (большие — частями), {@code manifest.json}, лицензия и рассказ об источниках. */
public final class Release {
    /** Тексты выпуска; лежат в репозитории, в папке {@code release}. */
    static final List<String> TEXTS = List.of("LICENSE", "SOURCE.md");

    private final Path dir;
    private final long partLimit;
    private final RefCheck refs = new RefCheck();
    private final List<Manifest.TableFile> files = new ArrayList<>();

    /** Начать выпуск. Папка обязана быть пустой: от прошлой сборки могла остаться лишняя часть. */
    public Release(Path dir, long partLimit) throws IOException {
        Files.createDirectories(dir);
        try (Stream<Path> old = Files.list(dir)) {
            if (old.findAny().isPresent()) throw new IllegalStateException("папка выпуска не пуста: " + dir);
        }
        this.dir = dir;
        this.partLimit = partLimit;
    }

    /** Проверить ссылки, записать таблицу и, если файл велик, разрезать. */
    public <T> Manifest.TableFile table(Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow(); // набор с битой ссылкой до диска не доходит
        TsvGzWriter.Info i = TsvGzWriter.write(dir, table, rows);
        List<String> parts = Parts.split(dir.resolve(i.file()), partLimit).stream()
                .map(p -> p.getFileName().toString()).toList();
        var file = new Manifest.TableFile(i.file(), i.table(), i.rows(), i.bytes(),
                i.sha256(), i.sha256Tsv(), parts);
        files.add(file);
        return file;
    }

    /** Положить тексты и манифест. Манифест — последним: он есть — значит, выпуск собран до конца. */
    public Manifest finish(Passport passport, Profile profile, long seed) throws IOException {
        for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));
        Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
                List.copyOf(files));
        m.write(dir);
        return m;
    }

    /** Сколько ссылок проверено. */
    public long checkedRefs() {
        return refs.checked();
    }
}
```

Сборка теперь идёт через `Release`:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

/** Собрать выпуск: {@code java -cp target/classes example.velo.Main ПАПКА [small|medium|full]}. */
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
        // не сказали какой — берём маленький: он собирается за секунду
        build(Path.of(args[0]), args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL);
    }

    /** Весь путь: входы → данные → правила дела → файлы → манифест. Запускать из корня проекта. */
    public static Manifest build(Path out, Profile profile) throws IOException {
        Passport passport = Passport.read(Path.of(Passport.FILE));
        int inputs = InputFiles.check(Path.of(""), passport); // чужой вход — сборка не начнётся
        System.out.println(passport.get("version") + ": входов проверено " + inputs);

        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("заложено: " + invariants.report());

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        System.out.println("ссылок проверено " + release.checkedRefs());
        return release.finish(passport, profile, SEED);
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d строк, частей %d, содержимое %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Тесты:

```java
// src/test/java/example/velo/release/ManifestTest.java
package example.velo.release;

import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class ManifestTest {

    @Test
    void jsonByHand() {
        Manifest m = new Manifest("velo", "velo-data-v1", "small", 42, List.of(
                new Manifest.TableFile("ride.tsv.gz", "ride", 3, 120, "aa", "bb",
                        List.of("ride.tsv.gz.001", "ride.tsv.gz.002"))));
        assertThat(m.toJson()).isEqualTo("""
                {
                  "dataset": "velo",
                  "version": "velo-data-v1",
                  "profile": "small",
                  "seed": 42,
                  "files": [
                    {
                      "name": "ride.tsv.gz",
                      "table": "ride",
                      "rows": 3,
                      "bytes": 120,
                      "sha256": "aa",
                      "sha256_tsv": "bb",
                      "parts": ["ride.tsv.gz.001", "ride.tsv.gz.002"]
                    }
                  ]
                }
                """);
    }

    @Test
    void quotesWhatJsonNeeds() {
        assertThat(Manifest.quote("Станция \"Север\"\\1\t"))
                .isEqualTo("\"Станция \\\"Север\\\"\\\\1\\u0009\"");
    }
}
```

Предупреждение `Failed to delete all temporary files` на Windows — не ошибка,
о нём сказано в статье 5.

```java
// src/test/java/example/velo/release/PartsTest.java
package example.velo.release;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.Random;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class PartsTest {

    static String sha256(byte[] bytes) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }

    @Test
    void splitAndJoinGiveTheSameFile(@TempDir Path dir) throws Exception {
        byte[] data = new byte[250_000];
        new Random(7).nextBytes(data);
        Path file = Files.write(dir.resolve("ride.tsv.gz"), data);

        List<Path> parts = Parts.split(file, 100_000);

        assertThat(parts).extracting(p -> p.getFileName().toString())
                .containsExactly("ride.tsv.gz.001", "ride.tsv.gz.002", "ride.tsv.gz.003");
        assertThat(parts).extracting(Files::size).containsExactly(100_000L, 100_000L, 50_000L);
        assertThat(file).doesNotExist();
        try (InputStream in = Parts.open(file)) { // читать можно и не склеивая
            assertThat(sha256(in.readAllBytes())).isEqualTo(sha256(data));
        }
        assertThat(sha256(Files.readAllBytes(Parts.join(file)))).isEqualTo(sha256(data));
    }

    @Test
    void smallFileStaysWhole(@TempDir Path dir) throws IOException {
        Path file = Files.write(dir.resolve("station.tsv.gz"), new byte[100]);
        assertThat(Parts.split(file, 100)).isEmpty();
        assertThat(file).hasSize(100);
    }

    @Test
    void missingPartIsAnError(@TempDir Path dir) throws IOException {
        Path file = Files.write(dir.resolve("ride.tsv.gz"), new byte[300]);
        List<Path> parts = Parts.split(file, 100);
        Files.delete(parts.get(1));
        assertThatThrownBy(() -> Parts.join(file)).hasMessageContaining("нет части ride.tsv.gz.002");
    }
}
```

```java
// src/test/java/example/velo/release/ReleaseTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Stream;

import static example.velo.io.Hashes.sha256;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ReleaseTest {
    @TempDir
    Path dir;

    /** Файлы папки: имя → сумма. */
    private static Map<String, String> sums(Path folder) throws IOException {
        Map<String, String> out = new TreeMap<>();
        try (Stream<Path> files = Files.list(folder)) {
            for (Path p : files.toList()) out.put(p.getFileName().toString(), sha256(p));
        }
        return out;
    }

    /** Две сборки подряд дают один и тот же выпуск — все файлы, до байта. */
    @Test
    void twoBuildsGiveTheSameRelease() throws IOException {
        Main.build(dir.resolve("first"), Profile.SMALL);
        Main.build(dir.resolve("second"), Profile.SMALL);

        assertThat(sums(dir.resolve("first"))).isEqualTo(sums(dir.resolve("second")))
                .containsKeys("LICENSE", "SOURCE.md", "manifest.json", "station.tsv.gz", "ride.tsv.gz.001");
    }

    /** Поездки лежат частями; склеили — файл тот самый, что записан в манифесте. */
    @Test
    void partsGiveBackTheFileFromTheManifest() throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);
        Manifest.TableFile rides = m.files().getLast();

        assertThat(rides.parts()).hasSizeGreaterThan(1);
        assertThat(dir.resolve("ride.tsv.gz")).doesNotExist();
        assertThat(sha256(Parts.join(dir.resolve("ride.tsv.gz")))).isEqualTo(rides.sha256());
    }

    /** Заложенные ошибки — дело лога сборки: в текстах выпуска о них нет ни чисел, ни видов. */
    @Test
    void plantedSharesStayOutOfTheRelease() throws IOException {
        Main.build(dir, Profile.SMALL);

        for (String text : List.of("manifest.json", "SOURCE.md", "LICENSE")) {
            assertThat(Files.readString(dir.resolve(text)))
                    .doesNotContain("раньше начала", "дважды", "planted");
        }
    }

    @Test
    void oldFolderIsRefused() throws IOException {
        Files.writeString(dir.resolve("ride.tsv.gz.009"), "часть от прошлой сборки");

        assertThatThrownBy(() -> Main.build(dir, Profile.SMALL))
                .hasMessageStartingWith("папка выпуска не пуста");
    }
}
```
