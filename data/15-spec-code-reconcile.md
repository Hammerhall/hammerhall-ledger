# Спецификация, код и сверка: почему описание данных врёт и как поймать это тестом

> «Как сделать свою базу данных» · статья 15 · читать минут 20
>
> **Для кого.** У твоего набора данных есть описание, и писал его человек.
> Набор с тех пор менялся, а описание — неизвестно. Чтобы повторить, нужны
> JDK 25, Maven и песочница `velo` после
> [статьи 14](https://hammerhall.io/ledger/data/14-names-that-dont-exist),
> а для последней части — Python 3 и Postgres.
>
> **Что будет.** Тест, который сверяет слова и числа описания с кодом.
> Граница: чего он не заметит. И конец цикла: своя база в Postgres, готовый
> файл с ней для другого человека и список того, что к нему приложить.
>
> **Откуда серия.** Команда Hammerhall делает открытые наборы данных: код
> лежит в [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> Приёмы — оттуда, а пример `velo` написан для этих статей: его можно
> собрать и сломать у себя.

---

## Зачем сверять описание

Автору набора приходит письмо: «Скачал ваш велопрокат, посчитал поездки.
Вышло 1209, а в описании 1203. У вас шесть лишних строк, файл битый?»

Файл целый. Число 1203 было верным, когда описание писали: столько поездок
`velo` давал после статьи 9. Потом в набор нарочно заложили ошибки, и шесть
поездок записались дважды
([статья 10](https://hammerhall.io/ledger/data/10-planted-dirt)). Генератор
поправили, тесты позеленели, а об одной строке в `SOURCE.md` никто
не вспомнил. Она ничего не сломала, поэтому и не напомнила о себе.

Всё, что о наборе обещано словами, — его **спецификация**: какие есть
таблицы, сколько строк, чьи данные и под какой лицензией. Скачавший читает
её раньше данных. Соврёт она в одном числе, и он перестанет верить
остальным.

Если ты пришёл за одним ответом, вот он. Для каждого числа и имени
в описании найди место в коде, где записано то же самое, и сравни их
тестом. Не с чем сравнить — пусть этот кусок пишет программа. Не выходит
и так — подумай, нужно ли число вообще.

Проверим это на `velo`, генераторе данных выдуманного велопроката в городе
Ольховске. Велопроката в `hammerhall-data` нет — это пример для статьи.
Полные файлы — в «Примере целиком» в конце. Там же строки `import`:
в коротких кусках их нет.

---

## Часть 1. Одно обещание в двух местах

### Перепись обещаний

Начни со списка: что о наборе обещано и где это записано. У `velo`
за четырнадцать статей набралось вот что:

| что обещано | где записано | кто сверяет |
|---|---|---|
| таблицы и столбцы | `schema/velo.sql` | `DdlTest`, статья 3 |
| какие таблицы грузить и в каком порядке | `schema/load.psql` | `LoadFileTest`, статья 13 |
| сумма входа | `dataset.properties` | `InputFilesTest`, статья 11 |
| содержимое `small` | `expected/…-small.tsv` | `ExpectedTest`, статья 13 |
| лицензия выпуска | `LICENSE` и `SOURCE.md` | `ReleaseFilesTest`, статья 1 |
| версия, лицензия, список размеров | `dataset.properties` | никто |
| список файлов, автор станций | `SOURCE.md` | никто |

Пять строк под присмотром. Две последние писал человек, и держатся они
на его памяти. К ним сейчас добавится третья. Чисел строк в `SOURCE.md`
до сих пор не было, и письмо о шести строках нам только грозило.
А скачавший ищет эти числа первыми.

### Написать программой или проверить тестом

Способов два, и выбирают по тому, что в файле остаётся человеку:

| | пишет программа | проверяет тест |
|---|---|---|
| пример | `velo.sql` | `SOURCE.md` |
| что добавляет человек | ничего | объясняет, предупреждает, ссылается |
| что меняют при правке | описание в коде | и код, и текст |
| как узнают о расхождении | файл в репозитории не тот, что пишет программа | в тексте нет нужной строки |

Схему базы пишет программа, и править её руками незачем. `SOURCE.md` другой:
числа там стоят среди обычного текста. Печатай его программой, и все
объяснения переедут в строки Java. В `hammerhall-data` на это пошли: таблиц
в наборе бывает и сорок, и описание целиком печатает генератор.
У `velo` таблиц четыре. Текст остаётся человеку, а тест держит за руку
только числа и имена.

🔑 Число в описании — тоже код. Либо его сверяет тест, либо однажды оно
соврёт.

---

## Часть 2. Тест договора

### Размеры

**Тест договора** (contract test) сравнивает обещание, записанное словами,
с тем, что делает код. У веб-сервисов так зовут другую проверку, о запросах
между двумя программами. Здесь договор — между автором набора и тем, кто его
скачал.

Сначала дадим ему что проверять. Открой `release/SOURCE.md` и перед
разделом «Осторожно» добавь новый, `## Размеры`:

```
| таблица | small | medium | full |
|---|--:|--:|--:|
| `station` | 16 | 16 | 16 |
| `bike` | 200 | 200 | 200 |
| `rider` | 69 | 688 | 6875 |
| `ride` | 1209 | 11875 | 111632 |

Станции и велосипеды во всех размерах одни; клиентов и поездок в `small` — примерно сотая часть от `full`,
в `medium` — десятая.
```

`small`, `medium` и `full` — профили, три размера одного набора
([статья 9](https://hammerhall.io/ledger/data/9-three-sizes)). Верные
числа для каждого уже лежат в ожиданиях, файлах `expected/*.tsv`
([статья 13](https://hammerhall.io/ledger/data/13-check-after-download)).
Осталось их сравнить. Этим занят новый класс `VeloContractTest`:

```java
for (Table<?> t : VeloSchema.tables()) {
    String name = t.name();
    assertThat(source).contains("| `%s` | %s | %s | %s |".formatted(name, small.get(name).get(1),
            medium.get(name).get(1), full.get(name).get(1)));
}
```

`source` — текст `SOURCE.md`, а `small`, `medium` и `full` — разобранные
ожидания: имя таблицы и её строка. Тест составляет строку, какой она обязана
быть, и ищет её в описании. Цикл идёт по таблицам схемы. Появится пятая
таблица — тест сразу спросит с описания и её строку.

Возьми `VeloContractTest` из «Примера целиком», положи его в `velo`
и запусти `mvn verify`. Сборка зелёная, в ней 161 тест. Теперь поставь
в `SOURCE.md` число из начала статьи, `1203` вместо `1209`, и запусти ещё
раз:

```
[ERROR]   VeloContractTest.sizesInTheDescriptionAreReal:73
Expecting actual:
  "# velo — данные велопроката Ольховска
…
| `ride` | 1203 | 11875 | 111632 |
…
to contain:
  "| `ride` | 1209 | 11875 | 111632 |"
```

Описание тест печатает целиком, поэтому смотри в самый низ: там строка,
которой не хватает. Сказано то же, что в письме из начала статьи, только
до выпуска. Верни `1209`.

### Паспорт

Паспорт набора, файл `dataset.properties`, читают программы: по нему
узнают версию, лицензию и входы
([статья 11](https://hammerhall.io/ledger/data/11-passport-and-inputs)).
Сверить его проще всего, в коде всё это уже есть:

```java
assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
assertThat(passport.list("profiles"))
        .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
```

Убери из строки `profiles` средний размер, и тест скажет, чего не хватает:

```
[ERROR]   VeloContractTest.passportSaysWhatTheCodeDoes:45
Expecting actual:
  ["small", "full"]
to contain exactly (and in same order):
  ["small", "medium", "full"]
but could not find the following elements:
  ["medium"]
```

### Файлы и автор

В `SOURCE.md` перечислены файлы выпуска. Тест находит в тексте все имена
вида `ride.tsv.gz` и сравнивает со списком таблиц. Проверка идёт в обе
стороны: краснеет и забытая таблица, и выдуманная. Допиши в список
`helmet.tsv.gz` со шлемами:

```
[ERROR]   VeloContractTest.descriptionNamesEveryTable:55
Expecting actual:
  ["bike", "helmet", "ride", "rider", "station"]
to contain exactly in any order:
  ["station", "bike", "rider", "ride"]
but the following elements were unexpected:
  ["helmet"]
```

Четвёртый тест ищет в описании строку об авторе станций, слово в слово.
Станции пришли под лицензией CC BY 4.0, и назвать автора она требует
([статья 1](https://hammerhall.io/ledger/data/1-why-own-data)). Потеряй
эту строку при правке — и ты нарушил чужую лицензию, хотя все данные
на месте.

### Полный прогон

Числа для `full` в описании сошлись с ожиданиями. А сами ожидания с кодом?
`ExpectedTest` собирает только маленький набор. Посмотри, что из этого
выходит. В `Rides` поездки одного дня встают по времени начала, а при равном
времени решает номер велосипеда. Переверни второе правило:

```java
// фрагмент: Rides.java, порядок при равном времени — наоборот
drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId, Comparator.reverseOrder()));
```

`ExpectedTest` зелёный. В `small` ни разу не взяли два велосипеда в одну
секунду, и второе правило там не понадобилось. Краснеет пятый тест договора:
он собирает `full` и сравнивает с ожиданиями.

```
[ERROR]   VeloContractTest.fullIsWhatTheRepositoryExpects:86
expected:
…
  ride	111632	607f3196f051e2c5aa1d924d299777cb2b3108dcf09b59aa29637cc61c8185ac
…
 but was:
…
  ride	111632	f50f496a9aa9e1fde2fbc92a4fbc67c2b420e0c131d2658f02e859abf279bab2
```

Строк столько же, сумма содержимого другая. Без полного прогона такая
правка уехала бы в выпуск, и у скачавшего не сошлась бы проверка. Верни
сортировку на место и собери: `mvn -q compile`.

Полный прогон в тестах мы себе позволили, потому что `velo` мал: весь
`VeloContractTest` занимает несколько секунд. Набор на сотни миллионов строк
так не соберёшь на каждую правку. Его полный прогон запускают отдельно,
перед выпуском.

### Как это в `hammerhall-data`

На 8 декабря 2026 года наборов там десять, а договор один. Общие тесты
лежат в классе
[`DatasetContract`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/test/java/io/hammerhall/data/core/gen/DatasetContract.java#L31-L47).
Набору остаётся сказать, кто он:

```java
// фрагмент: hammerhall-data, StoContractTest.java
class StoContractTest extends DatasetContract {
    @Override
    protected Dataset dataset() {
        return new StoDataset();
    }
}
```

Забыть этот класс нельзя: без него сборка набора считается проваленной.

Есть там и приём для того, что тест повторить не может. Схему базы рисует
отдельная программа, Graphviz, и на машине с тестами её может не быть.
Поэтому в готовую картинку пишут сумму sha256 текста, по которому она
нарисована. Тест считает сумму заново. Текст поменяли, а картинку
не перерисовали — суммы разошлись, и сборка об этом скажет.

---

## Часть 3. Чего сверка не видит

### Слова

Под таблицей размеров стоит фраза: клиентов и поездок в `small` — примерно
сотая часть от `full`. Напиши вместо «сотая» «тысячная» и запусти
`mvn verify`. Все тесты зелёные, 161 из 161.

Тест знает только то, чему его научили. Он ищет строки таблицы, имена файлов
и ссылку на автора, а фразу под таблицей не читает. Выбор тут простой:

* важно и меняется — запиши числом и сверяй;
* важно, но словами — перечитай глазами перед выпуском;
* не важно — вычеркни: чего нет, то не соврёт.

### Согласие — ещё не правда

⚠️ Тест сверяет описание с ожиданиями, а ожидания записал сам генератор.
Ошибись генератор, и ошибутся все трое, дружно и зелено. Договор доказывает,
что бумаги не спорят друг с другом. Верны ли данные, решают другие проверки:
[ссылки](https://hammerhall.io/ledger/data/8-references-at-scale),
[правила дела](https://hammerhall.io/ledger/data/10-planted-dirt),
[доли и сезоны](https://hammerhall.io/ledger/data/7-plausible-data).

⚠️ Средний размер при `mvn verify` не собирается вовсе. Число в описании
сверено с ожиданиями, а ожидания с кодом — нет. Перед выпуском сделай это
отдельно:

```bash
rm -rf out && java -cp target/classes example.velo.Main out medium
python3 -I tools/check_release.py out expected/velo-data-v1-medium.tsv | tail -1
```

```
…
ВЫПУСК В ПОРЯДКЕ
```

### В каком порядке править

Набор меняют нарочно, и тесты при этом краснеют один за другим. Порядок
такой:

1. Поправь генератор. Покраснеют `ExpectedTest` и полный прогон.
2. Прочти, какие таблицы изменились. Ждал одну, а изменились две — ищи
   ошибку, а не переписывай ожидания.
3. Перепиши ожидания всех трёх размеров словом `freeze`.
4. Если строк стало больше или меньше, покраснеет тест размеров. Поправь
   числа в `SOURCE.md`.
5. Отдай код, ожидания и описание одним коммитом. В нём видно, что
   изменилось и как автор это объяснил.

⚠️ Начни с третьего шага, и второй легко пропустить: всё уже зелёное,
а ожидания согласились с ошибкой.

Если выпуск успели скачать, номер версии тоже меняется, `velo-data-v2`.
Старые файлы под старым именем остаются как были.

---

## Часть 4. База, которую можно отдать

### От исходников до базы

Соберём полный набор и загрузим его в новую базу. Все команды знакомы
по прошлым статьям:

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v1-full.tsv
createdb velo_full
psql -q -d velo_full -v out=out -v profile=full -f schema/load.psql
```

```
…
ВЫПУСК В ПОРЯДКЕ
  name   | expected | loaded
---------+----------+--------
 station |       16 |     16
 bike    |      200 |    200
 rider   |     6875 |   6875
 ride    |   111632 | 111632
(4 rows)

 rides  |   revenue   | first_day  |  last_day
--------+-------------+------------+------------
 111632 | 26407455.85 | 2025-10-01 | 2026-11-30
(1 row)

База готова.
```

Перед тобой база проката за год и два месяца. В ней нет ни одной строки,
взятой без спроса, и любую из них можно получить заново.

### Файл вместо папки

Тому, кто умеет обращаться с `psql`, хватит папки выпуска. Остальным удобнее
готовая база одним файлом. **Дамп** — файл, в который программа `pg_dump`
записывает базу целиком: таблицы, строки, ключи и комментарии. Обратно его
разворачивает `pg_restore`. Обе программы ставятся вместе с Postgres.

```bash
pg_dump -Fc -d velo_full -f target/velo-data-v1-full.dump
createdb velo_copy
pg_restore --no-owner --exit-on-error -d velo_copy target/velo-data-v1-full.dump
psql -d velo_copy -c "SELECT count(*) AS rides, sum(price) AS revenue FROM ride"
```

```
 rides  |   revenue
--------+-------------
 111632 | 26407455.85
(1 row)
```

`-Fc` — сжатый формат для `pg_restore`. В дамп попадает и имя того, кому
принадлежали таблицы, а у другого человека такого пользователя может
не быть. `--no-owner` велит `pg_restore` это имя пропустить.
`--exit-on-error` останавливает развёртывание на первой ошибке, иначе
`pg_restore` пошёл бы дальше.

⚠️ Дамп от старшей версии Postgres младшая может не прочесть. Наш снят
на 16-й. Назови версию рядом с файлом.

⚠️ Дамп прикладывают к выпуску, а не отдают вместо него. Сними его дважды
с одной базы, и суммы файлов разойдутся: внутри записано время. Сказать,
тот ли это набор, по-прежнему могут только ожидания. В `hammerhall-data`
дампы лежат
[рядом с таблицами](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#готовая-база-postgres),
и проверка разворачивает каждый в чистую базу и сравнивает с загруженной.

### Что приложить

В дампе есть таблицы, но нет ни `LICENSE`, ни `SOURCE.md`. Отдашь один файл,
и получатель не узнает ни автора станций, ни условий. Поэтому отдавай
четыре вещи:

* папку выпуска: таблицы, манифест, `SOURCE.md`, `LICENSE`;
* дамп, если получателю так удобнее, и версию Postgres, на которой он снят;
* ссылку на репозиторий и имя коммита: там ожидания и сам генератор;
* одну команду, которой он проверит, что получил то же самое.

### Что получилось

Цикл начался с чужого набора и слова NonCommercial в конце страницы.
Теперь на вопросы, которые задают чужому набору, отвечает твой:

| вопрос | чем отвечает `velo` | статьи |
|---|---|---|
| можно ли его брать | `LICENSE`, ссылка на автора, снимок источника | 1, 2 |
| что внутри | схема, она же таблицы и заголовки файлов | 3 |
| соберу ли я такой же | случайность по адресу, суммы содержимого, номера | 4, 5, 6 |
| похож ли он на жизнь | сезон, тёзки, нарочные ошибки | 7, 10, 14 |
| целы ли ссылки | проверка до записи на диск | 8 |
| поместится ли он ко мне | три размера, файлы частями | 9, 12 |
| тот ли это набор | паспорт, манифест, ожидания | 11, 13 |
| не врёт ли описание | тест договора | 15 |

### Свой мир вместо проката

Прокат был нужен для примера. Замени его тем, что знаешь сам: библиотекой,
автобусным парком, теплицей. Придётся написать заново записи в `model`,
описание `VeloSchema`, генераторы в `gen`, правила в `Invariants` и список
таблиц в `load.psql`. Снимки, случайность, запись файлов, выпуск и проверка
ссылок о велосипедах не знают. Их можно забрать почти как есть.

Начни с двух таблиц и одной ссылки между ними. Доведи их до базы целиком,
вместе с ожиданиями и описанием, и только потом добавляй третью.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Описание разошлось с набором, а все тесты зелёные. Почему этого никто
   не заметил?
2. Почему `velo.sql` пишет программа, а `SOURCE.md` — человек? Что ты выберешь
   для списка изменений между версиями?
3. В набор добавили таблицу `helmet`. Какие тесты покраснеют, если забыть
   о `SOURCE.md`?
4. Порядок поездок в одну секунду перевернули. Почему маленький набор этого
   не заметил и что выдало ошибку на полном?
5. Генератор считает цену неверно, ожидания переписаны, описание сверено.
   Покраснеет ли тест договора? Кто должен это поймать?
6. Почему нельзя первым делом запустить `freeze`, когда `ExpectedTest`
   покраснел?
7. Коллеге отправили один файл дампа. Чего он не узнает?
8. Два дампа одной базы разной суммы. Что тогда доказывает, что база
   та самая?

---

## Что дальше

Цикл закончен, база собрана. Чем её спрашивать, как писать запросы и искать
в ней нарочные ошибки — отдельная тема, и твоей базы для неё хватит.

## Первоисточники

* [Datasheets for Datasets](https://arxiv.org/abs/1803.09010v7) — какие
  вопросы задают набору данных и что стоит записать в его описание;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html) —
  форматы, `--no-owner` и в какую версию дамп развернётся;
* [JUnit: Test Instance Lifecycle](https://docs.junit.org/6.1.3/writing-tests/test-instance-lifecycle.html) —
  почему `VeloContractTest` читает файлы заново на каждый тест;
* [hammerhall-data: DatasetContract](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/test/java/io/hammerhall/data/core/gen/DatasetContract.java) —
  договор настоящих наборов целиком;
* [hammerhall-data: README, «Готовая база Postgres»](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#готовая-база-postgres) —
  как отдают базу одним файлом и чем её проверяют.

---

## Пример целиком

Это песочница `velo` после статьи 15, последняя. Нужны JDK 25 и Maven,
а для части 4 — Python 3, `gzip` и Postgres. Остальные файлы —
из [статей 1–14](https://hammerhall.io/ledger/data/1-why-own-data), они
не меняются. Раздел «Размеры» для `release/SOURCE.md` — в части 2. Новый
файл один, тест договора. Кода генератора статья не добавляет: она связывает
то, что уже есть.

```java
// src/test/java/example/velo/VeloContractTest.java
package example.velo;

import example.velo.gen.Profile;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.snapshot.Snapshot;
import example.velo.source.InputCheck;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Договор набора: паспорт, описание, ожидания и код говорят одно и то же. Каждое число и имя, записанное
 * словами, сверяется здесь с кодом — иначе после первой же правки описание начнёт врать.
 */
class VeloContractTest {
    private final Passport passport = Passport.read(Path.of(Passport.FILE));
    private final String source = Files.readString(Path.of("release", "SOURCE.md"));

    VeloContractTest() throws IOException {
        // файлы читаются один раз на тест: полям нужен конструктор, который пропускает IOException
    }

    @Test
    void passportSaysWhatTheCodeDoes() {
        assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
        assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
        assertThat(passport.list("profiles"))
                .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
    }

    /** Файлы, названные в описании, — ровно таблицы схемы: ни забытой, ни выдуманной. */
    @Test
    void descriptionNamesEveryTable() {
        TreeSet<String> named = new TreeSet<>();
        Pattern.compile("`([a-z]+)\\.tsv\\.gz`").matcher(source).results()
                .forEach(m -> named.add(m.group(1)));

        assertThat(named).containsExactlyInAnyOrderElementsOf(
                VeloSchema.tables().stream().map(Table::name).toList());
    }

    /** Автор станций назван слово в слово так, как этого требует проверка входа. */
    @Test
    void descriptionNamesTheAuthor() {
        assertThat(source).contains(InputCheck.attribution(Snapshot.load(StationSource.SNAPSHOT).input()));
    }

    /** Размеры в описании — те же, что в ожиданиях: их сверяет человек, а не только программа. */
    @Test
    void sizesInTheDescriptionAreReal() throws IOException {
        Map<String, List<String>> small = expected(Profile.SMALL);
        Map<String, List<String>> medium = expected(Profile.MEDIUM);
        Map<String, List<String>> full = expected(Profile.FULL);
        for (Table<?> t : VeloSchema.tables()) {
            String name = t.name();
            assertThat(source).contains("| `%s` | %s | %s | %s |".formatted(name, small.get(name).get(1),
                    medium.get(name).get(1), full.get(name).get(1)));
        }
        for (String same : List.of("station", "bike")) {
            assertThat(small.get(same)).isEqualTo(full.get(same)).isEqualTo(medium.get(same));
        }
    }

    /** Полный прогон: редкие случаи живут только здесь. */
    @Test
    void fullIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.FULL);

        assertThat(Expected.text(m)).isEqualTo(Files.readString(Expected.file(m)));
    }

    /** Ожидания профиля: таблица → её строка, разбитая на поля. */
    private Map<String, List<String>> expected(Profile profile) throws IOException {
        Path file = Path.of("expected", passport.get("version") + "-" + profile.code() + ".tsv");
        Map<String, List<String>> out = new HashMap<>();
        for (String line : Files.readAllLines(file)) out.put(line.split("\t")[0], List.of(line.split("\t")));
        return out;
    }
}
```
