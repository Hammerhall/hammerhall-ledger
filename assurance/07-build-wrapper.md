# Откуда взялся Maven: `mvnw`, контрольная сумма и зеркало

> «Проверка, которой можно верить» · статья 7 · читать минут 30
>
> **Для кого.** Проект собирают через `./mvnw`, а файл обёртки на ревью
> никто не читает. Для частей 1 и 2 подойдёт любой проект Maven, для
> правила в части 4 нужна песочница `vorota` после
> [статей 1 и 2](https://hammerhall.io/ledger/assurance/1-check-before-merge).
>
> **Что будет.** Что `./mvnw` делает до первой строки твоего кода;
> почему подменённый архив собирает проект зелёным и что его
> останавливает; откуда взять сумму, которой можно верить, и правило,
> которое не даст её потерять. Если тебя привела ошибка
> `Failed to validate Maven distribution SHA-256`, открой раздел «Отказ»
> в части 2.
>
> **Откуда серия.** Её пишет команда Hammerhall. Приёмы здесь известные,
> а код правил и примеров написан для этих статей. Каждый пример
> собирается и краснеет на твоём компьютере.

---

## Зачем смотреть на обёртку

Артель ставит в городе дом. Каждое утро она посылает курьера
за инструментом, а куда идти, написано на бумажке у двери. Однажды адрес
на бумажке поправили. Дом рос как прежде, только инструмент приносили уже
от чужих людей, и заметили это через неделю.

В проекте на Java такая бумажка — файл
`.mvn/wrapper/maven-wrapper.properties`. Приходит пул-реквест «Обновить
Maven», и в нём поменялась одна строка:

```diff
-distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.9.16/apache-maven-3.9.16-bin.zip
+distributionUrl=https://repo.maven.example/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
```

Ревьюер видит новую версию и нажимает «Одобрить». Что вместе с версией
сменился сервер, легко не заметить: настоящая строка вдвое длиннее, здесь
середина вырезана. А следующая же сборка скачает оттуда программу
и запустит её. Вот что напечатает
`./mvnw verify; echo $?`, если под именем Maven лежит скрипт с одной
строкой:

```
Это не Maven. Меня попросили: verify
0
```

Ноль — это код выхода. Проект не собран, ни один тест не запускался,
а шаг на GitHub зелёный.

Скрипт безобидный и сам в этом признаётся. На его месте мог стоять
настоящий Maven с довеском. Он собрал бы проект как надо, а заодно
прочитал бы код и все пароли, которые дали сборке. Он же мог бы дописать
своё в `.jar`, который потом поедет на сервер. В логе не осталось бы
ничего.

О том, что `mvnw` сам скачивает нужный Maven, рассказала статья
[«Что нужно знать до Spring»](https://hammerhall.io/ledger/articles/0-before-spring),
а в статье [«Стенд своими руками»](https://hammerhall.io/ledger/articles/6-stand)
он уже собирает образ. Здесь вопрос другой: тот ли файл он скачал
и кто этот файл отдал.

К песочнице добавятся сама обёртка, скрипт `zerkalo.sh` с безобидной
подделкой и правило `MavenWithSum`. Строк `import` в коротких примерах
нет, полные файлы — в «Примере целиком» в конце статьи. На Windows
команды запускай в Git Bash.

---

## Часть 1. Что делает `./mvnw` до твоего кода

### Три файла

**Обёртка** (Maven Wrapper) — это скрипт, который приносит Maven нужной
версии и передаёт ему твою команду. Поставь её в песочницу:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3
```

`-N` — только этот проект, без вложенных модулей. Обычно пишут короче,
`mvn wrapper:wrapper`, и тогда Maven берёт последнюю версию обёртки.
Здесь версия названа, чтобы файлы у тебя вышли те же: весь вывод статьи
снят с 3.3.4. В декабре 2026 года вышла 3.4.0, и чем она отличается, сказано
в части 3. А 3.10.3 — последний выпуск Maven на 27 декабря 2026 года.

Появятся три файла: `mvnw` для Linux, macOS и Git Bash, `mvnw.cmd` для
Windows и файл настроек. В нём три строки:

```
wrapperVersion=3.3.4
distributionType=only-script
distributionUrl=https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
```

Первая говорит, какой версии сама обёртка, вторая — какого она вида, о видах
речь в части 3. Третья — адрес архива с Maven. Он ведёт на **Maven
Central**, общий склад библиотек, откуда Maven берёт и всё остальное.

### Первый запуск

`mvnw` — обычный скрипт на три сотни строк, его можно открыть
и прочитать. Делает он вот что:

1. читает адрес из файла настроек;
2. по адресу вычисляет папку для этого Maven, по умолчанию внутри
   `~/.m2/wrapper/dists`;
3. папка уже есть — сразу запускает Maven из неё, и на этом всё;
4. папки нет — скачивает архив во временное место, распаковывает
   и переносит в эту папку. Записана в файле сумма — сначала сверяет её,
   об этом часть 2;
5. запускает `bin/mvn` из неё и отдаёт ему твои слова: `verify`, `-B`,
   `test`.

О загрузке `mvnw` не говорит ни слова: и `wget`, и `curl` он зовёт
с флагом «молчать». На раннере GitHub (статья 1) машина каждый раз новая,
и если папку с Maven не кешируют, каждый прогон там — первый.

Чтобы увидеть это глазами, нужен сервер, который отдаст вместо Maven
что-то другое.

### Зеркало с подделкой

**Зеркало** (mirror) — сервер, который держит у себя копии файлов
с Central. Его ставят в компаниях, чтобы сборки не ходили наружу каждый
раз. Обёртка про них знает: положи адрес зеркала в переменную
`MVNW_REPOURL`, и `mvnw` подставит его вместо начала адреса из файла.

Скрипт `zerkalo.sh` из «Примера целиком» собирает такое зеркало в папке
`target/zerkalo`. Архив лежит там по тому же пути и под тем же именем,
что на Central, только внутри вместо Maven скрипт `bin/mvn` с одной
командой `echo`. Раздаст папку `jwebserver` — маленький веб-сервер из JDK.
В отдельном окне:

```bash
bash zerkalo.sh
jwebserver -p 8099 -d "$PWD/target/zerkalo"
```

А в прежнем — сборка:

```bash
export MAVEN_USER_HOME="$PWD/target/m2"                      # куда класть Maven; по умолчанию это ~/.m2
MVNW_REPOURL=http://localhost:8099 ./mvnw verify; echo $?    # качать с зеркала, а не с Central
```

```
Это не Maven. Меня попросили: verify
0
```

Без первой строки подделка осталась бы у тебя в `~/.m2`. Она безобидна,
но искать её там потом ни к чему.

Файл настроек никто не трогал, в нём по-прежнему Central. Хватило того, что
ответил другой сервер. Попроси `mvnw` рассказать, что он делал:

```bash
rm -rf target/m2
MVNW_VERBOSE=true MVNW_REPOURL=http://localhost:8099 ./mvnw verify
```

```
Couldn't find MAVEN_HOME, downloading and installing it ...
Downloading from: http://localhost:8099/org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
…
Found extracted Maven distribution directory: apache-maven-3.10.3
Это не Maven. Меня попросили: verify
```

Скачал, распаковал, нашёл внутри `bin/mvn` и запустил. Проверил он ровно
одно: что файл с таким именем есть.

### Три вопроса к загрузке

К любой программе, которую сборка берёт из сети, вопросов три:

| вопрос | кто отвечает в обёртке | что бывает без ответа |
|---|---|---|
| какая версия | адрес в `distributionUrl` | у каждого свой Maven |
| тот ли это файл | сумма в `distributionSha256Sum` | подмену никто не заметит |
| кто его отдал | сервер в том же адресе | архив приедет откуда угодно |

Команда, которая ставила обёртку, ответила на первый. Строки с суммой
она не написала и не предупредила об этом. Третий ответ в файле есть, но
его никто не сверяет, а `MVNW_REPOURL` может его ещё и поменять.

---

## Часть 2. Сумма

### Что такое контрольная сумма

**Контрольная сумма** — число, посчитанное по всем байтам файла.
Обёртка берёт сумму SHA-256: в ней 64 шестнадцатеричных знака, какой бы
длины ни был файл. Поменяй один байт, и сумма станет другой:

```bash
printf 'Maven' | sha256sum
printf 'Mavem' | sha256sum
```

```
966cc52a273f3003b8e5137b6894f8e1ed8930c7c2ea764600dfc0806e1c3269  -
187b24c6f18288392a5c347e3fc4de4699e13f8ceab3fee2bcfb2a33ed9e50ac  -
```

Подобрать другой файл с той же суммой SHA-256 никто не умеет. Поэтому
64 знаков в репозитории хватает, чтобы узнать архив, кто бы его ни отдал.

### Не с того же сервера

Самый короткий путь к сумме — взять её рядом с архивом: на многих
серверах возле `x.zip` лежит `x.zip.sha512`. Проверим так это зеркало:

```bash
zip=apache-maven-3.10.3-bin.zip
place=http://localhost:8099/org/apache/maven/apache-maven/3.10.3
curl -fsS "$place/$zip" -o "target/$zip"
echo "$(curl -fsS "$place/$zip.sha512")  target/$zip" | sha512sum -c
```

```
target/apache-maven-3.10.3-bin.zip: OK
```

Архив поддельный, а ответ — `OK`. Зеркало посчитало сумму по своей же
подделке. Кто может подменить архив, тот подменит и файл рядом с ним.
Такая сумма ловит оборванную загрузку, и только.

🔑 Сумма чего-то стоит, когда она пришла другой дорогой, чем файл.

### Откуда взять

У Maven вторая дорога есть. Архив берём с Central, а сумму — с сайта
Apache: разработчики публикуют её там вместе с выпуском, ссылка стоит
на странице загрузки Maven.

```bash
central=https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven
apache=https://archive.apache.org/dist/maven/maven-3
curl -fsSL $central/3.10.3/apache-maven-3.10.3-bin.zip -o target/maven.zip
curl -fsSL $apache/3.10.3/binaries/apache-maven-3.10.3-bin.zip.sha512; echo
sha512sum target/maven.zip                      # сверь со строкой выше: должны совпасть
sha256sum target/maven.zip                      # совпали — эта сумма и нужна обёртке
```

Считаем дважды, потому что на сайте лежит сумма SHA-512, а обёртка 3.3.4
понимает только SHA-256. Если первые две строки разошлись, остановись: архив
не тот, и его сумму записывать нельзя. Иначе обёртка будет исправно
охранять подделку. Вывода под командами нет: строки надо сверить самому,
на чужой вывод тут полагаться нельзя.

На macOS вместо `sha256sum` и `sha512sum` пиши `shasum -a 256`
и `shasum -a 512`, в `zerkalo.sh` тоже.

Чтобы обмануть обе дороги, надо подменить архив на Central и сумму
на сайте Apache, причём одновременно.

💡 Кто именно собрал выпуск, сумма всё равно не скажет, и Apache пишет
об этом прямо. На такой вопрос отвечает подпись, но это отдельный
разговор.

Теперь запиши сумму. Команда та же, что в части 1, с одним флагом сверху:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3 \
    -DdistributionSha256Sum=…                   # 64 знака из последней строки
```

В файле настроек появится четвёртая строка, `distributionSha256Sum`.
С этой минуты сумма живёт в репозитории: у неё есть автор, коммит
и ревью. Поменять её тихо, со стороны сервера, нельзя.

### Отказ

Зеркало ещё работает, а подделка лежит в `target/m2`. Очисти папку
и запусти ту же сборку:

```bash
rm -rf target/m2
MVNW_REPOURL=http://localhost:8099 ./mvnw verify; echo $?
```

```
Error: Failed to validate Maven distribution SHA-256, your Maven distribution might be compromised.
If you updated your Maven version, you need to update the specified distributionSha256Sum property.
1
```

Архив скачался, сумма не сошлась, и до распаковки дело не дошло. Чужая
программа не запускалась вовсе.

⚠️ Сумму сверяют только при загрузке. Если папка с Maven уже лежит
на месте, `mvnw` запускает её сразу, шаг 3 из части 1. Поэтому строка
с суммой не вылечит машину, на которую подделка приехала раньше. Отсюда
и частая путаница: на раннере сборка красная, а у автора зелёная. Прав
раннер, он качал заново. Добавил сумму — удали у себя
`~/.m2/wrapper/dists`, Maven скачается ещё раз.

В настоящем проекте отказ тоже стоит увидеть, и зеркало для этого
не нужно. Поменяй в сумме одну цифру и запусти обёртку с пустой папкой:
`MAVEN_USER_HOME=$(mktemp -d) ./mvnw -v`. Нет отказа — значит, сумму никто
не сверяет, сколько бы знаков ни стояло в файле. Потом верни цифру.

⚠️ Так вскрывается и ловушка, которую глазами не видно. `mvnw` 3.3.4 читает
файл настроек по строкам и последнюю строку пропускает, если за ней нет
перевода строки. А сумма стоит как раз последней. Файл выглядит верным,
сверки нет, и подделка запускается. В diff такой файл выдаёт приписка
`\ No newline at end of file`.

Бывает и наоборот: сумма верная, а отказ всё равно есть. Если на машине
нет `unzip`, например в урезанном образе Docker, `mvnw` 3.3.4 скачивает
вместо `.zip` архив `.tar.gz`. Это другой файл, и сумма у него другая. Поставь
`unzip`, а сумму не убирай.

### Чем платим

Теперь адрес и сумма ходят парой. Кто поправит версию в адресе,
а сумму оставит прежней, получит тот же отказ, и вместе с ним его получит
вся команда. Вторая строка ошибки как раз об этом. Ничего не сломалось:
архив новый, и за него ещё никто не поручился.

Работы на каждое обновление прибавилось: скачать архив и сверить две
строки. Для пробы, которую завтра удалят, это лишнее. Для проекта, чей
`.jar` поедет на сервер, цена невелика.

---

## Часть 3. Что ещё приезжает той же дорогой

### Jar внутри обёртки

Обёртка 3.3.4 бывает четырёх видов, и вид записан в строке
`distributionType`:

| вид | кто качает Maven | какие суммы сверяет |
|---|---|---|
| `only-script` | сам скрипт `mvnw` | `distributionSha256Sum` |
| `bin` | `maven-wrapper.jar`, он лежит в репозитории | ещё и `wrapperSha256Sum` — для jar |
| `script`, `source` | тот же jar, но его скачивают при первом запуске | обе, как у `bin` |

Новому проекту достаётся `only-script`. Но если вид уже записан в файле,
команда обновления его сохранит, и заведённый когда-то `bin` так
и останется `bin`. Программ, которым надо верить, у него две: сначала
запускается jar, а он приносит Maven. Jar — двоичный файл. В пул-реквесте
GitHub покажет, что он поменялся, а что внутри — нет.

Для него и придумана вторая сумма. В опыте обёртка вида `script` получила
подложный jar с того же местного зеркала. Без `wrapperSha256Sum` он
запустился так же молча, как подделка из части 1. С ней — отказ:

```
Error: Failed to validate Maven wrapper SHA-256, your Maven wrapper might be compromised.
```

⚠️ `only-script` строку `wrapperSha256Sum` не читает: jar у него нет,
сверять нечего. Запиши в неё хоть нули — сборка пройдёт, и строка будет
только выглядеть защитой. Здесь нужна `distributionSha256Sum`.

Если у тебя лежит `.mvn/wrapper/maven-wrapper.jar`, проще от него
избавиться: поставь обёртку заново командой из части 2 с флагом
`-Dtype=only-script` и удали jar.

### Если обёртка уже 3.4.0

Команда без номера, `mvn wrapper:wrapper`, поставит новую обёртку. Главное
в ней прежнее: нет суммы — подмена проходит молча, а строку без перевода
в конце файла `mvnw` не читает. Поменялось вот что:

* видов осталось два, `only-script` и `bin`;
* архив качает и распаковывает программа на Java, и у `only-script` её текст
  лежит прямо в `mvnw`. Скрипт вырос вчетверо, зато `wget` и `unzip`
  больше не нужны. Нужен JDK;
* рядом с `distributionSha256Sum` встанет и `distributionSha512Sum` — та
  самая сумма, что лежит на сайте Apache;
* есть команда `mvn wrapper:lockdown`: она скачает архив и сама запишет
  в файл обе суммы.

⚠️ Архив для `lockdown` приезжает той же дорогой, что и для `mvnw`. С местным
зеркалом она записала сумму подделки, и `mvnw` пропустил её как свою.
Поэтому строку с SHA-512 после команды сверь с сайтом Apache.

Правило из части 4 спрашивает SHA-256. Записана одна SHA-512 — оно
покраснеет.

### Если у тебя Gradle

Устройство то же, имена другие. Адрес и сумма лежат
в `gradle/wrapper/gradle-wrapper.properties`, строки `distributionUrl`
и `distributionSha256Sum`. Сумму пишет флаг
`--gradle-distribution-sha256-sum` у `./gradlew wrapper`, и сверяют её
тоже только при загрузке.

Отличается Gradle тем, что `gradle-wrapper.jar` в репозитории есть
всегда. Документация Gradle прямо описывает пул-реквест «обновить
Gradle», в котором вместе с версией подменили и jar. Суммы настоящих jar
Gradle публикует, а сверяет их действие
`gradle/actions/wrapper-validation`. Действие `setup-gradle`, начиная
с версии 4, делает это само.

### А библиотеки?

Их суммы Maven сверяет сам, но на расхождение только ругается: Maven 3.9.11
напечатал предупреждение и закончил словами `BUILD SUCCESS`. Чтобы сборка
падала, положи в проект файл `.mvn/maven.config` с одной строкой `-C`.
Сумма лежит на том же складе, что и библиотека, поэтому ловит битую
загрузку, а не подмену.

---

## Часть 4. Правило в воротах

### Два вопроса к файлу

Сумму легко потерять, а адрес легко поменять, и на ревью обе правки
выглядят как «обновить Maven». Пусть об этом спрашивают ворота. Правило
`MavenWithSum` задаёт файлу два вопроса:

```java
for (String file : files) {
    String text = request.text(file);                                    // каким файл станет после слияния
    String address = value(text, "distributionUrl");
    if (!fromStore(address)) {                                           // адрес — со склада из списка?
        found.add(file + ": адреса нет в списке складов: «" + address + "»");
    }
    if (!SUM.matcher(value(text, "distributionSha256Sum")).matches()) {  // сумма — 64 знака?
        found.add(file + ": сумма архива не записана");
    }
}
```

`SUM` — это образец `[0-9a-f]{64}`, ровно 64 знака. Пустота после `=` под
него не подходит, и это нарочно. Строка `distributionSha256Sum=` без
значения выглядит так, будто о сумме позаботились, а `mvnw` с ней молча
обходится без сверки.

Значение достаёт `value`:

```java
private static String value(String text, String key) {
    String whole = text.substring(0, text.lastIndexOf('\n') + 1);  // хвост без перевода строки mvnw не читает
    return whole.lines()
            .filter(line -> line.startsWith(key + "="))                 // строка начинается с имени
            .map(line -> line.substring(key.length() + 1).strip())
            .collect(Collectors.joining(", "));                         // строк две — вернём обе
}
```

Первая строка — про ловушку из части 2: сумму в недописанной строке правило
не увидит, как не видит её и `mvnw`.

Адрес, записанный дважды, придёт отсюда через запятую и ни с каким
складом не совпадёт.

Зачем адрес, если есть сумма? Их меняют одним пул-реквестом. Кто
подставил свой сервер, посчитает и сумму своего архива, и у обёртки всё
сойдётся. Сумма защищает от подмены на сервере, список складов —
от подмены в самом файле.

Какие файлы смотреть, решает `wrappers`:

```java
private static List<String> wrappers(Request request) {
    String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
    return Arrays.stream(files.split("\0"))
            .filter(file -> file.endsWith("maven-wrapper.properties"))      // и в папках вложенных модулей
            .toList();
}
```

Правило смотрит всю ветку, а не только привезённое (статья 3): обёртка без
суммы опасна на каждой сборке, даже если её записали год назад.

### Одного сервера мало

Хочется сверить только начало адреса: `repo.maven.apache.org` — и ладно.
Но на Central выкладывает свои библиотеки кто угодно, это общий склад.
Архив `…/maven2/org/example/x-bin.zip` лежит на том же сервере, а собрал
его не Apache. Поэтому `fromStore` смотрит и путь внутри склада:

```java
private static final List<String> STORES = List.of(
        "https://repo.maven.apache.org/maven2/", "https://sklad.example/maven2/");
private static final Pattern ARCHIVE = Pattern.compile(
        "org/apache/maven/apache-maven/[0-9][0-9a-z.-]*/apache-maven-[0-9][0-9a-z.-]*-bin\\.zip");
```

```java
private static boolean fromStore(String address) {
    return STORES.stream().anyMatch(store -> address.startsWith(store)
            && ARCHIVE.matcher(address.substring(store.length())).matches());
}
```

В списке два склада: тот, что пишет сама обёртка, и выдуманный
`sklad.example`. Список у каждого свой. Если у компании есть зеркало,
лучше оставить в файле Central, а зеркало задать переменной
`MVNW_REPOURL`. Тогда проект соберётся и дома, и на работе, а сумма у него
одна.

⚠️ Когда ставишь или обновляешь обёртку, эту переменную убери. Команда
из части 1 тоже её читает и пишет адрес зеркала прямо в файл. Правило
такую правку остановит.

### Образцы и первый запуск

Возьми остальные файлы из «Примера целиком». Без образцов ворота правило
не примут (статья 2), поэтому в `ControlTest` их восемь. Вот два плохих:

```java
new Sample("Maven с суммой", "чужой проект на том же складе",
        wrapper(STORE + "org/example/x-bin.zip", SUM),
        notListed(STORE + "org/example/x-bin.zip")),
…
new Sample("Maven с суммой", "сумма пустая",
        wrapper(MAVEN, "distributionSha256Sum=\n"),
        Verdict.red(WRAPPER + ": сумма архива не записана")),
```

`wrapper` собирает пул-реквест с таким файлом настроек, а `notListed` —
ожидаемый отказ с адресом.

Теперь спроси ворота о настоящей обёртке. Положи её в лавку из статьи 2
такой, какой её пишет команда из части 1, — без суммы:

```bash
mvn verify                                      # этот mvn — свой, не обёртка
bash lavka.sh
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3
cp -r mvnw mvnw.cmd .mvn target/lavka/
git -C target/lavka add -f mvnw mvnw.cmd .mvn
git -C target/lavka commit -q -m "Обёртка"
export PR_TITLE="Обёртка" PR_DESCRIPTION="Один Maven у всех"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
красное · без файла .env — файл с паролями: .env
зелёное · без пометки WIP
красное · без маркеров конфликта — остался маркер конфликта: config/kassa.yml
красное · Maven с суммой — .mvn/wrapper/maven-wrapper.properties: сумма архива не записана
Итог: красное
```

Первые две находки лавка привезла ещё в статье 2. Последняя — об обёртке.

### Чего правило не видит

Правило читает файл настроек, и у этого есть три границы.

**Верна ли сумма.** Правило видит 64 знака, а чьи они, не знает. Это
скажет только сама обёртка при загрузке.

**Не поменяли ли `mvnw`.** Он тоже программа, и строка в нём сильнее
любой настройки. Правку в `mvnw` читает человек, но сравнивать триста
строк глазами не нужно. Поставь ту же обёртку заново, командой с той же
версией и той же суммой, и спроси `git diff`. Пусто — скрипт такой, каким
его выпустили.

**Успели ли спросить вовремя.** Красное закрывает слияние, но сборка идёт
ещё до него, на самом пул-реквесте. Если задача с `./mvnw` стоит рядом
и начинает одновременно с воротами, чужая программа успеет поработать
на раннере, пока правило краснеет. Поэтому вопрос об обёртке задают в той
же задаче, шагом раньше первого `./mvnw`. В `check.yml` из статьи 1 ворота
собирает `mvn` самого раннера, и от обёртки они не зависят.

---

## Сломай сам

Начни с готовой песочницы: `mvn verify` зелёный. Верни в обёртку сумму
командой из части 2.

**1. Смени версию по-быстрому.** Закоммить песочницу вместе с обёрткой. Если
она ещё не репозиторий, сначала `git init -b main`. Поставь другой Maven
командой из части 1, где о сумме ни слова, и посмотри `git diff`:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.9.16
git diff .mvn
```

```
-distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
-distributionSha256Sum=…
+distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.9.16/apache-maven-3.9.16-bin.zip
```

Версия другая, а строки с суммой больше нет: команда пишет файл заново
и прежнюю сумму не переносит. Закоммить это в ветку и спроси ворота:
`сумма архива не записана`. Злого умысла здесь не было, а защита пропала.
Чаще всего правило сработает именно так.

**2. Сверь только сервер.** В `fromStore` оставь
`address.startsWith("https://repo.maven.apache.org/")` и запусти
`mvn verify`. Покраснеют два образца. Вот первый:

```
expected: Verdict[color=RED, reason=…: адреса нет в списке складов: «…/maven2/org/example/x-bin.zip»]
 but was: Verdict[color=GREEN, reason=просмотрено обёрток: 1]
```

Чужой проект на общем складе прошёл за Maven. А образец с чужим сервером
зелёный: он не отличает хорошее правило от ослабленного. Поэтому плохих
образцов у правила несколько.

**3. Прочти файл средствами Java.** Файл называется `.properties`, и рука
тянется к классу `java.util.Properties`. Замени тело `value`:

```java
// фрагмент: так правило прочтёт не то, что прочтёт mvnw
Properties settings = new Properties();
try {
    settings.load(new StringReader(text));
} catch (IOException e) {
    throw new UncheckedIOException(e);
}
return settings.getProperty(key, "");
```

Покраснеют два образца. Один — «сумма последней строкой, а перевода строки
нет»: `Properties` такую сумму прочтёт, а `mvnw` — нет. Второй — «второй
адрес спрятан за переносом строки». В нём такой файл:

```
distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
distributionSha256Sum=0a0a…0a0a
note=\
distributionUrl=https://maven.example/x-bin.zip
```

Для `Properties` черта в конце строки значит «продолжение ниже», и второй
адрес — часть заметки. `mvnw` о таком правиле не знает: он читает строку
за строкой и берёт последний адрес, чужой. Правило посмотрело на один
адрес, а сборка пойдёт по другому. Проверка обязана читать файл так же,
как тот, кого она проверяет.

После каждой поломки верни всё как было. А в конце останови зеркало
и забудь о его папке: `unset MAVEN_USER_HOME`.

---

## Проверь себя

Ответь своими словами — вслух или на бумаге. Не получается — перечитай
раздел.

1. Сборка напечатала одну строку и вышла с нулём. Почему GitHub назвал её
   зелёной?
2. На какой из трёх вопросов отвечает обёртка, поставленная без лишних
   флагов? Кто отвечает на остальные два?
3. Рядом с архивом лежит файл с суммой, и она сошлась. От чего это
   защищает, а от чего нет?
4. В файл добавили верную сумму. На раннере сборка красная, у автора
   зелёная. Кто прав и что сделать автору?
5. Зачем правилу адрес, если сумма уже есть? А зачем сумма, если адрес —
   Central?
6. Что изменит строка `wrapperSha256Sum` у обёртки `only-script`?
   А у `bin`?
7. Почему правило смотрит всю ветку, а не только привезённые файлы? Кому
   это доставит хлопот в первый день?
8. Почему вопрос об обёртке задают шагом раньше первого `./mvnw`, если
   красное и так закроет слияние?

---

## Что дальше

[Статья 8 «Скан смотрел на вчерашний образ»](https://hammerhall.io/ledger/assurance/8-stale-layer): сумма
держит файл неизменным, но закреплённое стареет. Образ собрали сегодня,
а пакеты в нём вчерашние.

## Первоисточники

* [Apache Maven Wrapper](https://maven.apache.org/tools/wrapper/) — виды
  обёртки, суммы и переменные `MVNW_REPOURL`, `MVNW_VERBOSE`,
  `MAVEN_USER_HOME`; страница описывает уже версию 3.4.0;
* [wrapper:wrapper](https://maven.apache.org/tools/wrapper/maven-wrapper-plugin/wrapper-mojo.html) —
  все флаги команды, которая ставит обёртку;
* [Maven: Download](https://maven.apache.org/download.cgi) — последний
  выпуск, его сумма SHA-512 и подпись;
* [Apache: Verifying releases](https://www.apache.org/info/verification.html) —
  чем сумма отличается от подписи и как проверить обе;
* [Gradle Wrapper](https://docs.gradle.org/current/userguide/gradle_wrapper.html) —
  сумма архива и проверка `gradle-wrapper.jar`.

---

## Пример целиком

Это песочница `vorota` после статьи 2 с одним новым правилом. Правила
из других статей серии, если ты их уже поставил, оставь: в `Gate.RULES`
допиши строку, а не заменяй файл. То же с образцами в `ControlTest`.

Новые файлы — `MavenWithSum` и `zerkalo.sh`. Обёртку, то есть `mvnw`,
`mvnw.cmd` и `.mvn`, поставит команда из части 1. Остальное, кроме `Gate`
и `ControlTest`, — как после статьи 2.

```java
// src/main/java/example/vorota/MavenWithSum.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/** Откуда сборка возьмёт Maven: адрес — со склада из списка, сумма архива записана. */
public class MavenWithSum implements Rule {

    private static final List<String> STORES = List.of(
            "https://repo.maven.apache.org/maven2/", "https://sklad.example/maven2/");
    private static final Pattern ARCHIVE = Pattern.compile(
            "org/apache/maven/apache-maven/[0-9][0-9a-z.-]*/apache-maven-[0-9][0-9a-z.-]*-bin\\.zip");
    private static final Pattern SUM = Pattern.compile("[0-9a-f]{64}");

    @Override
    public String name() {
        return "Maven с суммой";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = wrappers(request);
        List<String> found = new ArrayList<>();
        for (String file : files) {
            String text = request.text(file);
            String address = value(text, "distributionUrl");
            if (!fromStore(address)) {
                found.add(file + ": адреса нет в списке складов: «" + address + "»");
            }
            if (!SUM.matcher(value(text, "distributionSha256Sum")).matches()) {
                found.add(file + ": сумма архива не записана");
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("просмотрено обёрток: " + files.size());
        }
        return Verdict.red(String.join("; ", found));
    }

    /** Все файлы обёртки в том, что сольют, — и те, которых пул-реквест не трогал. */
    private static List<String> wrappers(Request request) {
        String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(files.split("\0"))
                .filter(file -> file.endsWith("maven-wrapper.properties"))
                .toList();
    }

    /** Читаем, как mvnw: от имени до перевода строки. Строк две — вернём оба значения. */
    private static String value(String text, String key) {
        String whole = text.substring(0, text.lastIndexOf('\n') + 1);
        return whole.lines()
                .filter(line -> line.startsWith(key + "="))
                .map(line -> line.substring(key.length() + 1).strip())
                .collect(Collectors.joining(", "));
    }

    private static boolean fromStore(String address) {
        return STORES.stream().anyMatch(store -> address.startsWith(store)
                && ARCHIVE.matcher(address.substring(store.length())).matches());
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
            new MavenWithSum());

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

Зеркало с подделкой:

```bash
#!/usr/bin/env bash
# zerkalo.sh — собирает target/zerkalo: «зеркало» Central, где вместо Maven лежит скрипт с одной строкой
set -euo pipefail

version=3.10.3
place="target/zerkalo/org/apache/maven/apache-maven/$version"

cd "$(dirname "$0")"
rm -rf target/zerkalo
mkdir -p "$place/apache-maven-$version/bin"
cat >"$place/apache-maven-$version/bin/mvn" <<'SH'
#!/bin/sh
echo "Это не Maven. Меня попросили: $*"
SH
chmod +x "$place/apache-maven-$version/bin/mvn"

cd "$place"
if command -v zip >/dev/null; then
    zip -qr "apache-maven-$version-bin.zip" "apache-maven-$version"
else
    jar -cfM "apache-maven-$version-bin.zip" "apache-maven-$version"        # в Git Bash команды zip нет
fi
sha512sum "apache-maven-$version-bin.zip" | cut -d' ' -f1 >"apache-maven-$version-bin.zip.sha512"

echo "Готово: target/zerkalo, вместо Maven $version — скрипт с одной строкой"
```

В `ControlTest` — восемь новых образцов и то, из чего они собраны:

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

    private static final String WRAPPER = ".mvn/wrapper/maven-wrapper.properties";
    private static final String STORE = "https://repo.maven.apache.org/maven2/";
    private static final String MAVEN = STORE
            + "org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip";
    private static final String SUM = "distributionSha256Sum=" + "0a".repeat(32) + "\n";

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

            new Sample("Maven с суммой", "адрес из списка, сумма есть",
                    wrapper(MAVEN, SUM),
                    Verdict.green("просмотрено обёрток: 1")),
            new Sample("Maven с суммой", "обёртки в репозитории нет",
                    lavka -> lavka.commit("menu.txt", "латте 270\n").request("Латте 270", ""),
                    Verdict.green("просмотрено обёрток: 0")),
            new Sample("Maven с суммой", "чужой сервер",
                    wrapper("https://maven.example/x-bin.zip", SUM),
                    notListed("https://maven.example/x-bin.zip")),
            new Sample("Maven с суммой", "чужой проект на том же складе",
                    wrapper(STORE + "org/example/x-bin.zip", SUM),
                    notListed(STORE + "org/example/x-bin.zip")),
            new Sample("Maven с суммой", "второй адрес спрятан за переносом строки",
                    wrapper(MAVEN, SUM + "note=\\\ndistributionUrl=https://maven.example/x-bin.zip\n"),
                    notListed(MAVEN + ", https://maven.example/x-bin.zip")),
            new Sample("Maven с суммой", "сумма пустая",
                    wrapper(MAVEN, "distributionSha256Sum=\n"),
                    Verdict.red(WRAPPER + ": сумма архива не записана")),
            new Sample("Maven с суммой", "сумма последней строкой, а перевода строки нет",
                    wrapper(MAVEN, SUM.strip()),
                    Verdict.red(WRAPPER + ": сумма архива не записана")),
            new Sample("Maven с суммой", "суммы не было и раньше, а везут меню",
                    lavka -> {
                        Request both = lavka.commit(WRAPPER, "distributionUrl=" + MAVEN + "\n")
                                .commit("menu.txt", "латте 270\n").request("Латте 270", "");
                        return new Request(both.repo(), "work~1", "work", both.title(), both.description());
                    },
                    Verdict.red(WRAPPER + ": сумма архива не записана")));

    /** Пул-реквест с файлом обёртки: адрес и то, что записано после него. */
    private static Function<TestRepo, Request> wrapper(String address, String rest) {
        return lavka -> lavka.commit(WRAPPER, "distributionUrl=" + address + "\n" + rest)
                .request("Обновить Maven", "");
    }

    private static Verdict notListed(String address) {
        return Verdict.red(WRAPPER + ": адреса нет в списке складов: «" + address + "»");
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
