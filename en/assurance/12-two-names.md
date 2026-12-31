# The scanner missed a vulnerable jar: the name inside and the Maven coordinates

> "Cargo and Keys" · Article 12 · 30 min read
>
> **Who it's for.** Your library's version is right there on the list of
> vulnerable ones, and the scan is green. For the first experiments, JDK 25
> and bash are enough; for a real list and the tests, you'll need Maven and
> the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** Where a library's name is written, and why the one inside
> the jar may be an old one; a program that puts the two names side by side
> and checks the advisories for both; what you miss when you look in only one
> place.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why ask for the name twice

Someone posted a link in the chat: there's a new vulnerability in Hibernate.
The developer opened `pom.xml` and saw one of the affected versions. But the
library scan is green today, and it was green yesterday.

At the city gate, it looks like this. A crate of scales has an old maker's
mark on it, "Artel." The Artel became a factory long ago, and the factory is
the one on the wanted list. The guard read the mark, read the list, and let
the crate through.

Try this yourself. Take four files from "The full example": `zerno.sh`,
`izvestiya.txt`, `TwoNames`, and `Verdict`. Put them at the paths in their
first lines in the `vorota` folder, or, if you don't have the sandbox, in an
empty one. The script will build two small jars, and the program will look for
them in the vulnerability advisories:

```bash
bash zerno.sh
java src/main/java/example/vorota/TwoNames.java target/jars izvestiya.txt
```

```
Done: target/jars, files: 2
green · chek-3.0.jar
  inside:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  Maven:   not asked
green · vesy-1.9.jar
  inside:  example.artel:vesy:1.9
  Maven:   not asked
Result: green
```

Now look in `izvestiya.txt`. There's a line about the scales in it:

```text
example.zavod:vesy = 1.10
```

The problem in the `vesy` library was fixed in version 1.10, and the folder
has 1.9. The program read both the file and the advisory, and it said nothing.
The name `vesy` is the same in both, but the groups are different:
`example.artel` in the file, `example.zavod` in the advisory.

If you came here for a single answer, this is it. When the scan says nothing
but the version is vulnerable, compare the name inside the jar with the Maven
coordinates:

```bash
# fragment: put in your own library and the path to its jar
mvn dependency:list | grep hibernate-core
unzip -p hibernate-core-7.4.18.Final.jar META-INF/MANIFEST.MF | grep '^Implementation'
```

If the groups are different, search for the vulnerability under the one Maven
gave you. That's the one the library is published under now.

🔑 A scanner doesn't look for a library, it looks for a name. If it doesn't
recognize the name, it says nothing.

The libraries in this experiment are invented; the warehouse doesn't have
them. The short snippets leave out the `import` lines; the complete files are
in "The full example". On Windows, run the commands in Git Bash.

---

## Part 1. What a library is called

### An address in the warehouse

In the warehouse (Article 7), a library has an address made of three parts:
group, name, version. Together they're called Maven **coordinates**:

```text
org.yaml:snakeyaml:2.7
```

The group says who publishes the library, and the name says what it is. Maven
finds a library by those two parts, and databases record vulnerabilities under
them, too. The affected versions are listed next to them.

The downloaded file is called `snakeyaml-2.7.jar`. It has the name and the
version in it, but the group is gone: it stayed behind in the warehouse, in
the name of the folder.

### The note inside

To help a jar remember its address, Maven puts a note in it during the build,
a file named `pom.properties`. Build the sandbox and look inside its own jar:

```bash
mvn verify
unzip -p target/vorota-0.0.1-SNAPSHOT.jar META-INF/maven/example/vorota/pom.properties
```

```
…
artifactId=vorota
groupId=example
version=0.0.1-SNAPSHOT
```

The whole address is here, and there's nothing to guess. But Maven isn't the
only build tool, and the others don't have to leave a note.

### No note

Then what's left is the **manifest**, the file `META-INF/MANIFEST.MF` with
a list of fields. See what it says in the manifest of JUnit, from the same
sandbox:

```bash
m2=~/.m2/repository
unzip -p $m2/org/junit/jupiter/junit-jupiter-api/6.1.3/junit-jupiter-api-6.1.3.jar META-INF/MANIFEST.MF |
    grep '^Implementation'
```

```
Implementation-Title: junit-jupiter-api
Implementation-Vendor: junit.org
Implementation-Version: 6.1.3
```

The name is there, and so is the version. But the group in the warehouse is
`org.junit.jupiter`, and it's not here: `junit.org` is the vendor.

That's typical. The sandbox uses twelve libraries, and nine of them have
neither a note nor a group inside. In Part 4, you'll count them yourself.

⚠️ The fields of a manifest are filled in by whoever set up the build. They
don't have to match the address in the warehouse.

---

## Part 2. How the name is guessed

### The order

A scanner is handed a finished jar. There's no `pom.xml` next to it, and
there's nobody to ask. Trivy's code is open, and this is the order in it:

1. If there's a note about this very file, take it.
2. If there's no note, read the manifest. The group comes from the
   `Implementation-Vendor-Id` field, and the name from `Implementation-Title`.
3. Ask the database whether a library with this group and this name exists at
   all. If it does, the answer is ready.

Trivy has fallback methods, too, but it gets to them only if no such pair was
found. Syft, which puts together lists of libraries, does something similar:
first the note, then a `pom.xml` inside the jar, then the manifest. This is
what the code of both said on December 31, 2026.

It's a sensible order: nine libraries out of twelve have no note, but they do
have a manifest. The catch is that the name in it is whatever the author
wrote, and what the author wrote can be out of date.

### Hibernate

`hibernate-core` used to be published in the group `org.hibernate`, and now
it's in `org.hibernate.orm`. Here's the manifest of version 7.4.18:

```bash
mvn dependency:get -Dartifact=org.hibernate.orm:hibernate-core:7.4.18.Final -Dtransitive=false
unzip -p $m2/org/hibernate/orm/hibernate-core/7.4.18.Final/hibernate-core-7.4.18.Final.jar \
    META-INF/MANIFEST.MF | grep '^Implementation'
```

```
Implementation-Title: hibernate-core
Implementation-Url: https://hibernate.org/orm
Implementation-Vendor: Hibernate.org
Implementation-Vendor-Id: org.hibernate
Implementation-Version: 7.4.18.Final
```

You don't have to repeat this: the jar is fifteen megabytes. There's no
`pom.properties` note inside, and `Implementation-Vendor-Id` holds the old
group. It's the same in 7.4.1 and 7.4.5.

The third step won't notice the mistake. The pair
`org.hibernate:hibernate-core` is real, and GitLab's database has three
vulnerabilities recorded under it.

Now for the advisory. CVE-2026-133442 is an SQL injection in Hibernate, fixed
in 7.2.26, 7.4.17, and 8.0.0.CR2. Mend's database recorded it under
`org.hibernate.orm:hibernate-core`. GitLab's page for the old name didn't have
this entry; the copy of the page is from December 25, 2026.

Put it all together. Version 7.4.5 is vulnerable, and in its jar, a scanner
will read `org.hibernate`. It will ask the database about that name and hear
that the library has no such problem.

⚠️ That's what follows from Trivy's code and the manifest. The scanner itself
wasn't run for this article. The old name may have been added to the database
since then, so check your own case with the two commands from the start of the
article.

### Why nobody noticed

| | the old name | the current name |
|---|---|---|
| where it's written | in the jar's manifest | in `pom.xml`, in the warehouse, in the advisory |
| is it real | yes, the library used to be published under it | yes, the library is published under it now |
| what the database knows about it | the earlier vulnerabilities | the new one |

If the name had been made up, the scanner would have moved on to its fallback
methods. Here, every step worked as it should, and there's no error in the log
to look for. The mistake shows only when you put the two names side by side.

---

## Part 3. Ask whoever built it

### Why not a table of moves

An easier way comes to mind: keep a table of old groups and current ones, and
swap one for the other. It'll work for Hibernate. But the table will hold only
the moves you already know about, and the trouble comes from the one you
don't. It won't help with libraries like JUnit, either: there's no group
inside, so there's nothing to swap.

Whoever brought the jar here knows its coordinates for certain. There's no
need to remember any moves: the file was downloaded from its current address.

### The list from Maven

Article 9 already asked Maven for a list of libraries, and the command is the
same:

```bash
mvn -q dependency:list -DincludeScope=runtime -DoutputFile=target/lib.txt
cat target/lib.txt
```

```
The following files have been resolved:
   org.yaml:snakeyaml:jar:2.7:compile -- module org.yaml.snakeyaml
```

The line has five fields: the group, the name, the kind of file, the version,
and the scope, that is, where the library is needed. The tail after `--` names
a Java module; the program won't need it. The name and the version make up the
file name, `snakeyaml-2.7.jar`. That's how a line on the list finds its jar in
the folder.

The flag `-DincludeScope=runtime` keeps what the program needs when it runs.
The other eleven libraries are needed only by the tests.

Maven doesn't have the invented `vesy` and `chek`, so `zerno.sh` writes the
list for them, in the same form. Give it to the program as the second
argument:

```bash
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt; echo $?
```

```
green · chek-3.0.jar
  inside:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  Maven:   example.chek:chek:3.0
red · vesy-1.9.jar — example.zavod:vesy:1.9, fixed in 1.10
  inside:  example.artel:vesy:1.9
  Maven:   example.zavod:vesy:1.9
Result: red
1
```

The jar is the same, and so are the advisories. Now there's a second name, and
`vesy` has gone red. The last line is the exit code, and it works like the
gate's: 0, 1, or 2.

### How the code does it

`insideJar` collects the names inside. It starts with the notes, every one it
can find:

```java
for (JarEntry entry : Collections.list(jar.entries())) {
    if (entry.getName().endsWith("/pom.properties")) {
        Properties pom = new Properties();
        pom.load(jar.getInputStream(entry));
        found.add(new Library(pom.getProperty("groupId") + ":" + pom.getProperty("artifactId"),
                pom.getProperty("version")));
    }
}
```

If there are none, it reads three fields of the manifest. If even one of those
is missing, the file is left without a name.

The advisories are in a `Map`: a name and the version with the fix. The `look`
method searches it, and it doesn't care where the names came from:

```java
if (names.isEmpty()) {
    return Verdict.notChecked("not identified");                 // no name, nothing to look for
}
List<String> bad = names.stream()
        .filter(library -> news.containsKey(library.name()))        // an advisory has this name
        .filter(library -> library.isBefore(news.get(library.name())))
```

A file without a name isn't green here. There was nothing to look for, so
there was no check. And the two sides come together in one method:

```java
static Verdict bothLooks(List<Library> inside, List<Library> maven, Map<String, String> news) {
    List<Library> names = new ArrayList<>(inside);
    names.addAll(maven);
    Verdict verdict = look(names, news);
    if (verdict.color() == Color.GREEN && maven.isEmpty()) {
        return Verdict.notChecked("this file isn't on Maven's list");
    }
    return verdict;
}
```

* the names from inside and from Maven go into one list, and a single match is
  enough for red;
* the method doesn't decide which of the two names is right. If it picked one,
  a problem recorded under the other would slip through silently again;
* a file Maven doesn't know won't turn green.

### Comparing versions

```java
boolean isBefore(String fixed) {
    return Version.parse(version).compareTo(Version.parse(fixed)) < 0;
}
```

`Version` comes with the JDK itself, in the package `java.lang.module`. It
splits a version into parts and compares numbers as numbers, so 1.9 comes
before 1.10. A plain string comparison would say the opposite. `Version` can't
read something like `v1`, and then the program will answer "not checked."

⚠️ In an advisory, write the fixed version in full, the way its author writes
it. To `Version`, the pre-release 8.0.0.CR1 comes before 8.0.0.Final but after
a plain 8.0.0. With the short number, a vulnerable version will come out green
again.

### Yesterday's list

A list describes the build that wrote it. Make it old: say the project had
`vesy` 1.8 yesterday.

```bash
sed -i.bak 's/vesy:jar:1.9/vesy:jar:1.8/' target/spisok.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt; echo $?
```

```
…
not checked · vesy-1.9.jar — this file isn't on Maven's list
  inside:  example.artel:vesy:1.9
  Maven:   not on the list
Result: not checked
2
```

The program looks for the file on the list by name and version. The list has
1.8, and the folder has 1.9, so the list is about something else. There's no
second name, and you've seen what one name is worth: the answer was green, and
it was wrong.

"Not checked" stops the merge just as red does (Article 1). Restore the list:
`bash zerno.sh`.

---

## Part 4. Why you look in both places

### Someone else's code inside a jar

Since Maven knows the exact address, it's tempting to ask only Maven. But look
at `chek-3.0.jar`: there are two names inside, and Maven gave one. The author
of `chek` put the `shtrih` library right into their own file, along with its
note. Now suppose there's an advisory about it:

```bash
echo "example.shtrih:shtrih = 2.0" >>izvestiya.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
grep -c shtrih target/spisok.txt
```

```
red · chek-3.0.jar — example.shtrih:shtrih:1.4, fixed in 2.0
  inside:  example.chek:chek:3.0, example.shtrih:shtrih:1.4
  Maven:   example.chek:chek:3.0
…
0
```

Maven's list doesn't have a single line about `shtrih`; that's what the zero
at the end means. To Maven, it isn't a dependency, it's a part of someone
else's file. It was the look inside that found it.

The fix for this is a new version of `chek`: you can't update a bundled
library from your own `pom.xml`. Now remove the line you added to
`izvestiya.txt`.

### Who sees what

| case | inside the jar | Maven's list |
|---|---|---|
| the note is there | recognized it | recognized it |
| the manifest has the old group | gave the old one | **recognized it** |
| no note and no group | didn't recognize it | **recognized it** |
| another library is bundled with its note | **recognized it** | didn't recognize it |
| another library is bundled without its note | didn't recognize it | didn't recognize it |

Neither look covers the last row. A green answer doesn't rule out code like
that, and it's up to you to remember it.

The second row doesn't mean that scanners lie. The library moved, the field in
the manifest stayed as it was, and you can't tell that from the jar alone.

### You found one. What next?

Update the library. If it isn't in `pom.xml`, find out first who brought it
along: `mvn dependency:tree` (Article 9). Then check both names for the whole
folder, not just this one library. It may not be the only one that moved.

And write to the people who maintain the database, or to the library's
authors. A line in the database or a field in the manifest will fix the miss
for everyone at once, while your program fixes it only for you.

### On your own build

Take the remaining files from "The full example" and build the sandbox. Then
ask about all of its libraries, including the ones for tests:

```bash
mvn verify
mvn -q dependency:copy-dependencies -DoutputDirectory=target/vse
mvn -q dependency:list -DoutputFile=target/vse.txt
java src/main/java/example/vorota/TwoNames.java target/vse target/vse.txt izvestiya.txt >target/otvet.txt
tail -n 4 target/otvet.txt
grep -c "no name" target/otvet.txt
```

```
…
green · snakeyaml-2.7.jar
  inside:  org.yaml:snakeyaml:2.7
  Maven:   org.yaml:snakeyaml:2.7
Result: green
9
```

There they are, the nine without a name. Without Maven's list, the program
would have said "not identified" about them.

For your own project, give the program your own folder with jars. If your
build packs everything into one big file, unpack it first: the program doesn't
go into nested jars.

### The samples

`TwoNamesTest` builds the jars itself, in a temp folder, and asks for the
answer:

| sample | answer |
|---|---|
| names match | green |
| version newer than the fix | green |
| platform in the file name, too | green |
| old name inside | red |
| vulnerable, no manifest | red |
| vulnerable, bundled in another jar | red |
| different version on Maven's list | not checked |
| nobody recognized it | not checked |

There's no new line in `Gate`. The gate's rules read git, and jars aren't kept
in git, so the program gets a step of its own:

```yaml
# fragment: a new step in check.yml, right after the gate is built
      - name: Ask about both names
        run: |
          mvn -q dependency:list -DincludeScope=runtime -DoutputFile=target/lib.txt
          java src/main/java/example/vorota/TwoNames.java target/lib target/lib.txt izvestiya.txt
```

If you've added the rule from Article 4, give it one more row:
`new Need("Ask about both names", Map.of(), "Maven doesn't ask GitHub")`.

### What it costs

* **The list.** It has to be written by the same build as the jar, on the same
  commit. The waybill from Article 9 won't do here: it's in git, and it can
  fall behind.
* **Time.** It's one more call to Maven. On the machine where this output was
  captured, it took about four seconds.
* **A false alarm.** `Version` thinks that 33.4.0-jre came out before 33.4.0,
  and Maven thinks it came out after. In cases like that, the program goes red
  for nothing.
* **The database.** `izvestiya.txt` is a model, two lines long. A real entry
  may have several fixed versions: Hibernate has three, one for each release
  line. Use a ready-made database, and take just the habit from here: ask
  about both names.

If your scanner reads `pom.xml`, it already has the coordinates. You need the
second name when all there is to look at is finished jars.

---

## Break it yourself

Start with the finished sandbox: it's all green. In all three breaks, only
`TwoNames` changes. Run `bash zerno.sh` before each one, and put the file back
the way it was after each one.

**1. Don't ask about the second name.** In `bothLooks`, delete the line
`names.addAll(maven);` and repeat the command with three arguments:

```bash
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
```

```
…
green · vesy-1.9.jar
  inside:  example.artel:vesy:1.9
  Maven:   example.zavod:vesy:1.9
Result: green
```

Both names are printed, but the answer is the old one, green. Showing the
second name isn't enough; you have to ask about it. `mvn verify` will notice,
on the sample "old name inside":

```
expected: Verdict[color=RED, reason=example.zavod:vesy:1.9, fixed in 1.10]
 but was: Verdict[color=GREEN, reason=]
```

**2. Forgive an unfamiliar file.** In `bothLooks`, delete the whole condition
that asks about `maven.isEmpty()`; it's three lines. Make the list old and
repeat the command:

```bash
sed -i.bak 's/vesy:jar:1.9/vesy:jar:1.8/' target/spisok.txt
java src/main/java/example/vorota/TwoNames.java target/jars target/spisok.txt izvestiya.txt
```

```
…
green · vesy-1.9.jar
  inside:  example.artel:vesy:1.9
  Maven:   not on the list
Result: green
```

Yesterday's list has approved everything again. The sample "different version
on Maven's list" goes red:

```
expected: Verdict[color=NOT_CHECKED, reason=this file isn't on Maven's list]
 but was: Verdict[color=GREEN, reason=]
```

**3. Compare versions as strings.** In `isBefore`, leave only
`return version.compareTo(fixed) < 0;` and repeat the command from the first
break. `vesy` is green again. Strings are compared character by character:
after `1.`, one version has a `9` and the other has a `1`, so 1.9 looks newer.
In `mvn verify`, three tests will go red: two samples with version 1.9 and
`versionsAreNumbers`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. What three parts make up a library's address, and which one is missing from
   the file name?
2. What makes the `pom.properties` note more reliable than the manifest?
3. Why didn't the question "does a library like this exist?" help with
   Hibernate?
4. The scan is green, and the version is vulnerable. Which two names do you
   compare, and where do you get each one?
5. A file in the folder isn't on Maven's list. Why isn't the answer green?
6. Which library will Maven leave out, even though a look inside the jar shows
   it?
7. Why can't the waybill in git replace a list from the same build?
8. What will the program answer if it compares 1.9 and 1.10 as strings?

---

## What's next

The library has been recognized, and its vulnerability is out in the open.
Next, the series turns to the build itself: eight tests are red, and the only
change is new text on a sign. Is the code to blame, or the machine that ran
the tests?

## Sources

* [Trivy: the jar parser](https://github.com/aquasecurity/trivy/blob/main/pkg/dependency/parser/java/jar/parse.go):
  the functions `resolveArtifact` and `determineGroupID`, with the order and
  the fields of the manifest;
* [Syft: the jar parser](https://github.com/anchore/syft/blob/main/syft/pkg/cataloger/java/archive_parser.go):
  the same question in another tool; the order is in the comment on
  `discoverNameVersionLicense`;
* [Mend: CVE-2026-133442](https://www.mend.io/vulnerability-database/CVE-2026-133442/):
  which coordinates the entry is under, and which versions have the fix;
* [GitLab: org.hibernate/hibernate-core](https://advisories.gitlab.com/pkg/maven/org.hibernate/hibernate-core/):
  what's recorded under the old name.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with a program next to it. `Gate`
and `ControlTest` don't change. `Verdict` is the same as in Article 2: it's
here for those who started with an empty folder.

Two jars and the list for them:

```bash
#!/usr/bin/env bash
# zerno.sh — builds two invented libraries in target/jars and a Maven-style list of them in target/spisok.txt
set -euo pipefail

rm -rf target/jars target/zerno target/spisok.txt
mkdir -p target/jars target/zerno/vesy target/zerno/chek

pom() {                                          # folder, group, name, version: the note Maven puts in
    mkdir -p "$1/META-INF/maven/$2/$3"
    printf '%s\n' "groupId=$2" "artifactId=$3" "version=$4" >"$1/META-INF/maven/$2/$3/pom.properties"
}

cat >target/zerno/vesy.mf <<'MF'
Implementation-Title: vesy
Implementation-Version: 1.9
Implementation-Vendor-Id: example.artel
MF
echo "scales" >target/zerno/vesy/vesy.txt
jar --create --file target/jars/vesy-1.9.jar --manifest target/zerno/vesy.mf -C target/zerno/vesy .

pom target/zerno/chek example.chek chek 3.0
pom target/zerno/chek example.shtrih shtrih 1.4           # a third-party library, bundled inside
jar --create --file target/jars/chek-3.0.jar -C target/zerno/chek .

cat >target/spisok.txt <<'LIST'

The following files have been resolved:
   example.zavod:vesy:jar:1.9:compile
   example.chek:chek:jar:3.0:compile

LIST
echo "Done: target/jars, files: $(find target/jars -name '*.jar' | grep -c .)"
```

The advisories:

```text
# izvestiya.txt — vulnerability advisories: group:name = the version with the fix
example.zavod:vesy = 1.10
example.chek:chek = 2.1
```

The program:

```java
// src/main/java/example/vorota/TwoNames.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.lang.module.ModuleDescriptor.Version;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Properties;
import java.util.jar.Attributes;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import example.vorota.Verdict.Color;

/** Two names for every library: from the jar itself and from Maven's list. We look for advisories on both. */
public class TwoNames {

    /** A library: its name is the group and the artifact name, separated by a colon. */
    record Library(String name, String version) {

        /** Numbers are compared as numbers: 1.9 comes before 1.10. */
        boolean isBefore(String fixed) {
            return Version.parse(version).compareTo(Version.parse(fixed)) < 0;
        }

        @Override
        public String toString() {
            return name + ":" + version;
        }
    }

    /** One look: is there an advisory for any of these names? */
    static Verdict look(List<Library> names, Map<String, String> news) {
        if (names.isEmpty()) {
            return Verdict.notChecked("not identified");                 // no name, nothing to look for
        }
        List<String> bad = names.stream()
                .filter(library -> news.containsKey(library.name()))        // an advisory has this name
                .filter(library -> library.isBefore(news.get(library.name())))
                .map(library -> library + ", fixed in " + news.get(library.name()))
                .distinct()
                .toList();
        return bad.isEmpty() ? Verdict.green() : Verdict.red(String.join("; ", bad));
    }

    /** Both looks: the names inside and the names from Maven. Green only if Maven knows this file. */
    static Verdict bothLooks(List<Library> inside, List<Library> maven, Map<String, String> news) {
        List<Library> names = new ArrayList<>(inside);
        names.addAll(maven);
        Verdict verdict = look(names, news);
        if (verdict.color() == Color.GREEN && maven.isEmpty()) {
            return Verdict.notChecked("this file isn't on Maven's list");
        }
        return verdict;
    }

    /** The names inside a jar: every pom.properties, or, if there are none, the manifest's fields. */
    static List<Library> insideJar(Path file) throws IOException {
        List<Library> found = new ArrayList<>();
        try (JarFile jar = new JarFile(file.toFile())) {
            for (JarEntry entry : Collections.list(jar.entries())) {
                if (entry.getName().endsWith("/pom.properties")) {
                    Properties pom = new Properties();
                    pom.load(jar.getInputStream(entry));
                    found.add(new Library(pom.getProperty("groupId") + ":" + pom.getProperty("artifactId"),
                            pom.getProperty("version")));
                }
            }
            if (found.isEmpty() && jar.getManifest() != null) {
                Attributes fields = jar.getManifest().getMainAttributes();
                String group = fields.getValue("Implementation-Vendor-Id");
                String name = fields.getValue("Implementation-Title");
                String version = fields.getValue("Implementation-Version");
                if (group != null && name != null && version != null) {
                    found.add(new Library(group + ":" + name, version));
                }
            }
        }
        return found;
    }

    /** The list from dependency:list: file name → the libraries with that file. */
    static Map<String, List<Library>> mavenList(List<String> lines) {
        return lines.stream()
                .map(line -> line.strip().split(" ")[0].split(":"))      // group:name:jar:version:scope
                .filter(part -> part.length >= 5)                        // skip the header and blank lines
                .collect(Collectors.groupingBy(TwoNames::fileName,
                        Collectors.mapping(TwoNames::library, Collectors.toList())));
    }

    private static Library library(String[] part) {
        return new Library(part[0] + ":" + part[1], part[part.length - 2]);
    }

    /** There can be six fields: group:name:jar:linux:version:scope; the file is name-version-linux.jar. */
    private static String fileName(String[] part) {
        String platform = part.length > 5 ? "-" + part[3] : "";
        return part[1] + "-" + part[part.length - 2] + platform + ".jar";
    }

    /** The advisories: group:name → the version with the fix. */
    static Map<String, String> news(List<String> lines) {
        Map<String, String> news = lines.stream()
                .filter(line -> !line.isBlank() && !line.startsWith("#"))
                .map(line -> line.split("\\s*=\\s*", 2))
                .collect(Collectors.toMap(part -> part[0].strip(), part -> part[1].strip()));
        if (news.isEmpty()) {
            throw new IllegalStateException("no advisories, nothing to look for");
        }
        return news;
    }

    /** Arguments: a folder with jars, Maven's list, advisories. With no list, one look: inside the jar. */
    static Color run(String[] args, PrintStream out) throws IOException {
        boolean both = args.length == 3;
        Map<String, List<Library>> list = both ? mavenList(Files.readAllLines(Path.of(args[1]))) : Map.of();
        Map<String, String> news = news(Files.readAllLines(Path.of(args[args.length - 1])));
        List<Path> jars;
        try (Stream<Path> files = Files.list(Path.of(args[0]))) {
            jars = files.filter(file -> file.toString().endsWith(".jar")).sorted().toList();
        }
        List<Color> answers = new ArrayList<>();
        for (Path jar : jars) {
            List<Library> inside = insideJar(jar);
            List<Library> maven = list.getOrDefault(jar.getFileName().toString(), List.of());
            Verdict verdict = both ? bothLooks(inside, maven, news) : look(inside, news);
            answers.add(verdict.color());
            out.println(verdict.color().word + " · " + jar.getFileName() + verdict.tail());
            out.println("  inside:  " + words(inside, "no name"));
            out.println("  Maven:   " + (both ? words(maven, "not on the list") : "not asked"));
        }
        if (answers.contains(Color.RED)) {
            return Color.RED;
        }
        return answers.isEmpty() || answers.contains(Color.NOT_CHECKED) ? Color.NOT_CHECKED : Color.GREEN;
    }

    private static String words(List<Library> names, String none) {
        List<String> words = names.stream().map(Library::toString).toList();
        return words.isEmpty() ? none : String.join(", ", words);
    }

    public static void main(String[] args) {
        Color total = Color.NOT_CHECKED;
        try {
            total = run(args, System.out);
        } catch (IOException | RuntimeException e) {                 // not read means not checked
            System.out.println("not checked · " + e);
        }
        System.out.println("Result: " + total.word);
        System.exit(total.code);
    }
}
```

```java
// src/main/java/example/vorota/Verdict.java
package example.vorota;

/** The answer of one rule: a color and a reason in words. */
public record Verdict(Color color, String reason) {

    /** Three answers. Each has a word for the report and an exit code for GitHub. */
    public enum Color {
        GREEN("green", 0),
        RED("red", 1),
        NOT_CHECKED("not checked", 2);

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

    /** A green that says what it looked at. */
    static Verdict green(String seen) {
        return new Verdict(Color.GREEN, seen);
    }

    static Verdict red(String reason) {
        return new Verdict(Color.RED, reason);
    }

    static Verdict notChecked(String reason) {
        return new Verdict(Color.NOT_CHECKED, reason);
    }

    /** The tail of a report line: the reason, if there is one. */
    String tail() {
        return reason.isEmpty() ? "" : " — " + reason;
    }
}
```

Its samples:

```java
// src/test/java/example/vorota/TwoNamesTest.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.jar.JarOutputStream;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import example.vorota.TwoNames.Library;
import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** Samples for the two names. The test builds every jar itself, in a temp folder. */
class TwoNamesTest {

    /** A sample: what's inside the jar, its file name, what Maven said, and which answer we must get. */
    record Sample(String cargo, Map<String, String> inside, String file, String maven, Verdict expected) {

        @Override
        public String toString() {
            return cargo;
        }
    }

    private static final PrintStream SILENT = new PrintStream(PrintStream.nullOutputStream());
    private static final Map<String, String> NEWS = TwoNames.news(List.of(
            "# advisories for the samples", "example.zavod:vesy = 1.10", "example.shtrih:shtrih = 2.0"));

    static final List<Sample> SAMPLES = List.of(
            new Sample("names match", pom("example.chek", "chek", "3.0"),
                    "chek-3.0.jar", "   example.chek:chek:jar:3.0:compile",
                    Verdict.green()),
            new Sample("version newer than the fix", manifest("example.artel", "vesy", "1.11"),
                    "vesy-1.11.jar", "   example.zavod:vesy:jar:1.11:compile",
                    Verdict.green()),
            new Sample("platform in the file name, too", Map.of(),
                    "vesy-1.10-linux.jar", "   example.zavod:vesy:jar:linux:1.10:runtime -- module vesy",
                    Verdict.green()),
            new Sample("old name inside", manifest("example.artel", "vesy", "1.9"),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.9:compile",
                    Verdict.red("example.zavod:vesy:1.9, fixed in 1.10")),
            new Sample("vulnerable, no manifest", Map.of(),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.9:compile",
                    Verdict.red("example.zavod:vesy:1.9, fixed in 1.10")),
            new Sample("vulnerable, bundled in another jar", pom("example.shtrih", "shtrih", "1.4"),
                    "chek-3.0.jar", "   example.chek:chek:jar:3.0:compile",
                    Verdict.red("example.shtrih:shtrih:1.4, fixed in 2.0")),
            new Sample("different version on Maven's list", manifest("example.artel", "vesy", "1.9"),
                    "vesy-1.9.jar", "   example.zavod:vesy:jar:1.8:compile",
                    Verdict.notChecked("this file isn't on Maven's list")),
            new Sample("nobody recognized it", Map.of(),
                    "vesy-1.9.jar", "The following files have been resolved:",
                    Verdict.notChecked("not identified")));

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample, @TempDir Path dir) throws IOException {
        List<Library> inside = TwoNames.insideJar(jar(dir.resolve(sample.file()), sample.inside()));
        List<Library> maven = TwoNames.mavenList(List.of(sample.maven()))
                .getOrDefault(sample.file(), List.of());

        assertThat(TwoNames.bothLooks(inside, maven, NEWS)).isEqualTo(sample.expected());
    }

    @Test
    void oneLookMissesTheOldName(@TempDir Path dir) throws IOException {
        Path jar = jar(dir.resolve("vesy-1.9.jar"), manifest("example.artel", "vesy", "1.9"));

        assertThat(TwoNames.look(TwoNames.insideJar(jar), NEWS)).isEqualTo(Verdict.green());
    }

    @Test
    void versionsAreNumbers() {
        assertThat(new Library("example.zavod:vesy", "1.9").isBefore("1.10")).isTrue();
        assertThat(new Library("example.zavod:vesy", "1.10").isBefore("1.9")).isFalse();
        assertThat(new Library("example.zavod:vesy", "8.0.0.CR1").isBefore("8.0.0.Final")).isTrue();
        assertThat(new Library("example.zavod:vesy", "8.0.0.CR1").isBefore("8.0.0")).isFalse();
    }

    @Test
    void emptyFolderIsNotChecked(@TempDir Path dir) throws IOException {
        Path news = Files.writeString(dir.resolve("izvestiya.txt"), "example.zavod:vesy = 1.10\n");
        Path jars = Files.createDirectory(dir.resolve("jars"));

        assertThat(TwoNames.run(new String[] {jars.toString(), news.toString()}, SILENT))
                .isEqualTo(Color.NOT_CHECKED);
    }

    private static Map<String, String> pom(String group, String name, String version) {
        return Map.of("META-INF/maven/" + group + "/" + name + "/pom.properties",
                "groupId=%s\nartifactId=%s\nversion=%s\n".formatted(group, name, version));
    }

    private static Map<String, String> manifest(String group, String name, String version) {
        return Map.of(JarFile.MANIFEST_NAME, """
                Manifest-Version: 1.0
                Implementation-Vendor-Id: %s
                Implementation-Title: %s
                Implementation-Version: %s
                """.formatted(group, name, version));
    }

    private static Path jar(Path file, Map<String, String> content) throws IOException {
        try (JarOutputStream out = new JarOutputStream(Files.newOutputStream(file))) {
            for (Map.Entry<String, String> entry : content.entrySet()) {
                out.putNextEntry(new JarEntry(entry.getKey()));
                out.write(entry.getValue().getBytes(StandardCharsets.UTF_8));
            }
        }
        return file;
    }
}
```
