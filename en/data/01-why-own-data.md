# Why make your own data: dataset licenses and the word NonCommercial

> "Make Your Own Database" · Article 1 · 30 min read
>
> **Who it's for.** You need data: for a project, for an article, or to try
> out your queries. You know Java and Maven, and you've seen JUnit tests. You
> don't have to know anything about licenses or how datasets are built. To
> follow along, you'll need JDK 25 and Maven.
>
> **What's inside.** Three questions to ask a license before you press
> "download." A program that turns someone else's data away and says why.
> And two files without which nobody will be able to use your own dataset
> either.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why you'd want your own data

A client asked to see some reports for a bike share. The program had no rides
of its own yet, and you found a ready-made dataset online: stations, bikes,
half a million rides. You loaded it, wrote the queries, showed the reports, and
got paid. A month later you needed to cite the source. You opened the dataset's
page, read it down to the last line, and saw a word you hadn't noticed before:
NonCommercial.

The reports have to be redone: every number in them comes from that dataset.
With them go the screenshots, the examples in the docs, and the tests that
expect a certain number of rides in July. The code stays, but there's nothing
left to show it on.

If you came for one answer, here it is. Read the license before you download,
and ask it three questions. May the data go into paid work? Do you have to
credit the author? Do you have to share your own work on the same terms? And if
the page has no license at all, leave the data alone until the author answers.

A **dataset** is a set of tables that someone put together, described, and
gave to other people. Take someone else's dataset, and you live with its
author's decisions: which columns it has, how many rows, when something gets
corrected. Your own dataset is made for your own task. And you build it with
the same habits as a program:

| code has | a dataset has |
|---|---|
| a license in the repository | a license for the dataset and for everything borrowed that went into it |
| a version that isn't edited once it's out | the same: new data means a new version |
| a build with one command | a program that writes the tables, the same ones every time |
| tests | checks: references between tables are intact, the numbers add up |

🔑 A dataset is code too: it has a license, a version, a build, and tests.

The whole series stands on this idea. By Article 13 you'll have a finished
database in Postgres, built by your own program, and a check for whoever
downloads it. We start with the license, because it decides before the first
line of code does.

This article shows how a programmer reads a license. It isn't legal advice:
take an unclear case to a lawyer.

### The sandbox

The data in this series is a bike share in the city of Olkhovsk: stations,
bikes, riders, and rides. The city, the bike share, and the people are invented.
There's no bike share in `hammerhall-data`: it's an example for the article.

The program that will make this data is called `velo`. It's a small Maven project
on Java 25, and it grows from article to article. Create a folder named `velo`
and put in the files from "The full example" at the end of the article. The
`import` lines are there too: the short snippets leave them out. Build it:

```bash
mvn verify
```

```
[INFO] Tests run: 26, Failures: 0, Errors: 0, Skipped: 0
…
[INFO] BUILD SUCCESS
```

---

## Part 1. Three questions for a license

### Out in the open doesn't mean "take it"

A **license** is the terms on which an author lets others use their work. The
"download" button isn't permission. It only hands you the file.

And what if the page says nothing about a license? For code, the answer is in
[GitHub's documentation](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository).
A repository without a license falls under ordinary copyright law: you may look
at it, but you may not use it in your project, pass it on, or modify it. With
someone else's tables, it's safer to act the same way. Write to the author, or
look for another dataset.

### Ready-made terms

You don't have to invent terms yourself: there are ready-made ones. For texts,
photos, and data they were written by an organization called **Creative Commons**.
The names of its licenses are put together from letters: BY means "credit the
author," NC means "not for commercial use," SA means "share alike." CC0 stands
apart: it asks for almost nothing. For databases there's also ODbL, and for
programs there's MIT, which you already know.

Here's how they answer the three questions:

| license | paid work | credit the author | share alike |
|---|---|---|---|
| [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt) | yes | no | no |
| [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en) | yes | yes | no |
| [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en) | yes | yes | yes |
| [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) | yes | yes | yes |
| [MIT](https://opensource.org/license/mit) | yes | yes | no |
| [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/legalcode.en) | **no** | yes | no |
| [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.en) | **no** | yes | yes |

**Paid work.** The text of CC BY-NC 4.0 calls a use noncommercial when it's "not
primarily intended for or directed towards commercial advantage or monetary
compensation": profit or payment isn't the main goal. Creative Commons
[explains](https://wiki.creativecommons.org/NonCommercial_interpretation) that
what counts is the use, not who is doing it. A company isn't always shut out of
such a dataset. A freelancer with a paid job is.

**The author.** Here's the main part of what CC BY asks for: credit the
author, link to the license, and say whether you changed the data. The form is
up to you, as long as it's reasonable. MIT is simpler, but stricter about the
form: its text, together with the copyright line, goes into every copy.

**Share alike.** You reworked someone else's dataset and you're giving away the
result. Then you have to give it away under the same license, or under one that
the license considers compatible.

⚠️ On a dataset's page, CC BY and CC BY-NC differ by two letters, and their
answers to the first question are opposite. Read the name to the end.

### A code instead of a name

The same license gets written in different ways: "CC BY 4.0," "Attribution 4.0
International," and the [GeoNames](https://www.geonames.org/export/) gazetteer
has "cc-by licence." A person will figure it out. A program won't.

That's why there is **SPDX**, a list of common licenses where each has a short
code: `CC-BY-4.0`, `ODbL-1.0`, `MIT`. The version number is part of the code,
because different versions have different texts. In the sandbox, this code is how
you find the enum value:

```java
CC_BY_4_0("CC-BY-4.0", "CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/",
        true, true, false),                              // paid work: yes, attribution: yes, share-alike: no
…
public static License bySpdx(String spdx) {
    for (License l : values()) {
        if (l.spdx.equals(spdx)) return l;
    }
    throw new IllegalArgumentException("unknown license: " + spdx);
}
```

For `CC-BY-3.0` the method throws an exception, even though the similar
`CC-BY-4.0` is right there. Returning the similar one would mean answering for
a text nobody has opened. Need a new license? Open it, answer the three
questions, and add a line to the enum and to the table in the test.

### Why the answers are written down twice

The same seven lines are in `LicenseTest`, in the `@CsvSource` table: that's how
JUnit gets one test run per line. The repetition is deliberate. Three `true` and
`false` values in a row are easy to mix up, and you won't spot the mistake by
eye. Try it: in `License.java`, in `CC_BY_NC_4_0`, change the first `false` to
`true` and build.

```
[ERROR]   InputCheckTest.acceptsOrRefuses:36
Expecting code to raise a throwable.
[ERROR]   LicenseTest.flagsFromLicenseText:28 [commercial use]
expected: false
 but was: true
```

The second test names the question that got the wrong answer: commercial use. The
first one, which we'll meet in Part 2, expected a refusal and never got it.

One word in the code, and the program would have let in the dataset from the
beginning of the article. Put `false` back and build: `mvn -q compile`.

---

## Part 2. A refusal that comes before the code

### Inputs and the release

A **release** is the folder you give to other people: the tables, a description,
and a license. Everything borrowed that goes into it we'll call an **input**:

```java
public record Input(String name, String origin, License license) {   // what, whose, from where, on what terms
```

A record (`record`) is a class that holds data: you list the fields in the
parentheses, and Java writes the rest.

The bike share has one input. The city publishes the stations itself, on its open
data portal, under CC BY 4.0. The portal is invented too, but the license is
real. There's nowhere to get bikes, riders, and rides from, so the program will
make them up. The tables will appear in the `release` folder in later articles.
For now it holds two texts: `LICENSE` and `SOURCE.md`.

### Which license to put on your own work

Without a license, your dataset ends up in the same place as the one whose page
said nothing about terms: people can download it but can't use it. For `velo` we
chose CC0 1.0. Whoever applies it gives up their rights to the work as far as the
law allows, and database rights are named there separately. You can put a table
like that into paid work and credit nobody.

Why not MIT, which you're used to from code? Its text was written for programs
and says "the Software" everywhere. And the copyright notice has to travel with
every copy, even if the copy is a table in someone's tests. But nothing stops you
from choosing MIT. In `hammerhall-data`, a factory of open datasets, much of what
was made entirely by a program comes out under it. The terms there are written in
the dataset's passport, the file that describes it (more in
[Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs)).
For the store dataset, it's the line
[`license=MIT`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/sto/dataset.properties#L10).

### Two refusals

Now the check itself. It knows the license of the release and asks about every
input:

```java
public Input accept(Input in) {
    License l = in.license();
    if (!l.commercial()) {                               // we promise "use it anywhere", and this one says no
        throw new IllegalArgumentException("input '%s' refused: %s forbids commercial use"
                .formatted(in.name(), l.title()));
    }
    // share-alike is no obstacle only when the release is under the same license
    if (l.shareAlike() && l != release) {
        throw new IllegalArgumentException("input '%s' refused: %s requires share-alike, "
                .formatted(in.name(), l.title()) + "but the release is under " + release.title());
    }
    return in;
}
```

Let's ask about three inputs. The rides and the map are made up for this trial;
the stations are ours. Save the file `CheckInputs.java` next to `pom.xml`:

```java
// CheckInputs.java
import example.velo.source.*;

void main() {
    var check = new InputCheck(InputCheck.VELO_RELEASE);                    // the release is under CC0 1.0
    var inputs = List.of(
            new Input("Koleso Rental rides", "https://koleso.example.org/rides", License.CC_BY_NC_4_0),
            new Input("Street map", "https://map.example.org/streets", License.ODBL_1_0),
            new Input("Vélo Stations, Olkhovsk Open Data Portal",
                    "https://opendata.example.org/olkhovsk/bike-stations", License.CC_BY_4_0));
    for (Input in : inputs) {
        try {
            IO.println("accepted: " + check.accept(in).name());
        } catch (IllegalArgumentException e) {
            IO.println(e.getMessage());
        }
    }
}
```

That's the whole file. In Java 25 you can run a small program straight from its
source, without writing a class around `main`. `-cp target/classes` shows it the
sandbox's classes:

```bash
java -cp target/classes CheckInputs.java
```

```
input 'Koleso Rental rides' refused: CC BY-NC 4.0 forbids commercial use
input 'Street map' refused: ODbL 1.0 requires share-alike, but the release is under CC0 1.0
accepted: Vélo Stations, Olkhovsk Open Data Portal
```

If you see gibberish instead of `é`, add the flag `-Dstdout.encoding=UTF-8` right
after `java`.

At the beginning of the article this took a month; here the answer comes on
the first run. Why an exception and not a line in the log? A warning gets read
when the reports are already done. After an exception, nothing gets built.
That's why in Article 2 the program will call `accept` first and only then
open the stations file.

### Why share-alike won't do either

The refusal of the street map is surprising. ODbL allows commercial use, and
crediting the author costs nothing. But whatever we made from the map would have
to come out under ODbL as well. And we promised CC0: take it and owe nothing. You
can't keep both promises at once.

So the answer depends on both licenses, the input's and the release's:

| release | input | answer |
|---|---|---|
| CC0 1.0 | CC0, CC BY, MIT | accepted |
| CC0 1.0 | CC BY-SA, ODbL | no: they require share-alike |
| CC0 1.0 | CC BY-NC, CC BY-NC-SA | no: not for commercial use |
| ODbL 1.0 | ODbL | accepted |
| ODbL 1.0 | CC BY-SA | no: "alike" means under CC BY-SA |

This table sits line by line in `InputCheckTest`. Delete the second `if` from
`accept` along with the comment above it, and three of its lines will go red: two
for CC0, and the last one.

```
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[4] …
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[5] …
[ERROR] example.velo.source.InputCheckTest.acceptsOrRefuses(String, String, String)[9] …
[ERROR] Tests run: 26, Failures: 3, Errors: 0, Skipped: 0
```

The output is shortened, and the number in square brackets is the line number in
the test's table. All three expected a refusal, and the input went through.

Put the `if` back. Without the test, the one to notice it was missing would have
been the map's author, not you.

To be honest about the limits: for ODbL, the check is stricter than the license
itself. The license tells a database made from someone else's apart from a
collection where someone else's database sits next to yours, untouched. The whole
collection doesn't have to go under ODbL; only the borrowed part stays under it.
`InputCheck` doesn't see this difference: it knows the input's license, but not
what the program is going to do with the rows. It stops you, and from there
a person decides.

---

## Part 3. Someone else's work in your release

### LICENSE: what's yours and what isn't

We took the stations. Did that make them ours? No, and the license file says so
right away:

```
The bike, rider, and ride tables were made by the velo generator. To the extent possible under law,
their authors waive all copyright and related rights to them under CC0 1.0 Universal; the text is below.

The station table is not ours: it is Vélo Stations, Olkhovsk Open Data Portal,
https://opendata.example.org/olkhovsk/bike-stations, license CC BY 4.0
```

After that comes the full text of CC0. It has a caveat too: the author doesn't
answer for other people's rights in the same work. In other words, your license
can give away only what's yours.

⚠️ The easiest mistake to miss is to build a release from borrowed tables and
put one `LICENSE` file next to them that covers everything. The program won't
crash, and the tests are green. But everyone who downloads the release will
believe that the stations belong to nobody either, and won't credit the
author. They'll be the one breaking the terms, and you'll be the one who set
them up.

### SOURCE.md: where from, and what was changed

The second file answers the question "where did this come from?" It says what was
generated, what was borrowed, and whether the borrowed part was changed. Ours
says: "The stations are taken from the city's open data, unchanged."

The attribution is put together by the program. The method takes everything
CC BY asks for from the input:

```java
public static String attribution(Input in) {
    License l = in.license();
    return "%s — %s; license %s (%s)".formatted(in.name(), in.origin(), l.title(), l.url());
}
```

```
Vélo Stations, Olkhovsk Open Data Portal — https://opendata.example.org/olkhovsk/bike-stations; license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)
```

This is the line in `SOURCE.md`, in the "Attribution" section. For several inputs
there's `attributions`: it skips those whose license doesn't ask for credit. The
program won't add "unchanged." Only you know that.

### A test that reads the documents

The license of the release is named three times: in the code, in `LICENSE`,
and in `SOURCE.md`. Sooner or later someone will edit one of them, and the
three will no longer agree. So `ReleaseFilesTest` opens both files and checks
them against the code. In `InputCheck`, change the license of the release to
`License.MIT` and build:

```
[ERROR]   ReleaseFilesTest.licenseFileIsTheReleaseLicense:20
expected: CC0_1_0
 but was: MIT
[ERROR]   ReleaseFilesTest.sourceFileNamesTheReleaseLicense:28
…
but could not find:
  ["MIT"]
```

Where the ellipsis is, Maven prints the whole of `SOURCE.md`: the test looked for
"MIT" there and didn't find it.

Put `License.CC0_1_0` back. The test doesn't understand the meaning; it looks for
the license's name in the files. It will miss a mistake in the terms themselves,
but not a forgotten file.

### How `hammerhall-data` does it

The reference dataset of countries and cities in the same factory was first put
together from four sources. Its license back then is one line
[in the dataset's passport](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/dataset.properties#L7),
translated here from Russian:

```
license=GeoNames and World Bank — CC BY 4.0, Unicode CLDR — Unicode License v3, Wikidata — CC0
```

Four sources, three licenses, and you have to comply with each one. A single
"CC BY" won't do here. Now there are seven sources, and the line has grown longer.
Every release of the factory has the same two files next to the tables, `LICENSE`
and `SOURCE.md`.

### What it costs

Your own dataset takes the question of other people's licenses off the table
almost entirely: only the stations are left. But it has a price:

* **it says nothing about the real world.** Invented rides show whether a query
  counts correctly. They can't tell you how people actually ride. For that you
  need a real dataset, and you'll have to read its license;
* **somebody has to make it.** The numbers have to look real, the references
  between tables have to be intact, and a second run must give the same result as
  the first. The other fourteen articles are about this price.

To test queries, to demo a program, to write an article, your own data is the
better deal. You can hand it over together with the code and ask nobody.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. A dataset's page has a "download" button and not a word about a license. What
   does that mean, and what do you do?
2. What's the difference between CC BY and CC BY-NC for you if you're paid for the
   work? And if you aren't?
3. Why does `bySpdx` throw an exception for `CC-BY-3.0` instead of returning
   `CC-BY-4.0`?
4. A release is under ODbL. Will `InputCheck` accept an input under CC BY-SA? And
   under CC BY-NC?
5. Why can't you put a single CC0 file on a release that includes the stations and
   have it cover everything?
6. What does CC BY ask for besides the author's name? Which part of it can't the
   program write on its own?
7. When won't invented data help, no matter how well it's made?

---

## What's next

We said "accepted" to the stations, but where are they? On a live site, and
tomorrow someone may edit a row there.
[Article 2, "Source snapshots"](https://hammerhall.io/en/ledger/data/2-source-snapshot):
why an old report stops matching, and how to pin someone else's data so that this
doesn't happen.

## Sources

* [CC BY 4.0: full text](https://creativecommons.org/licenses/by/4.0/legalcode.en):
  Section 3, what exactly you're asked to state;
* [CC BY-NC 4.0: full text](https://creativecommons.org/licenses/by-nc/4.0/legalcode.en):
  Section 1, the definition of NonCommercial;
* [CC0 1.0: full text](https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt):
  which rights are given up and what the author doesn't answer for;
* [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/): Sections 4.4 and
  4.5, what has to be released under the same license and what doesn't;
* [SPDX License List](https://spdx.org/licenses/): license codes and links to
  their texts.

---

## The full example, with imports

This is the `velo` sandbox after Article 1. You need JDK 25 and Maven. Check that
`mvn -version` answers with Java 25, or the build will fail with `release version
25 not supported`. Create a folder named `velo` and put the files at the paths in
their first lines. Start with `pom.xml`:

```xml
<!-- pom.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<!-- The velo sandbox: a data generator for an invented bike share, in plain Java.
     Test dependencies only: the generator itself runs without them (java -cp target/classes). -->
<project xmlns="http://maven.apache.org/POM/4.0.0" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>example</groupId>
    <artifactId>velo</artifactId>
    <version>0.1.0-SNAPSHOT</version>

    <properties>
        <!-- We compile for Java 25: records, switch with arrows, text blocks. -->
        <maven.compiler.release>25</maven.compiler.release>
        <!-- Sources, resources, and the release are UTF-8 on any OS: names go beyond ASCII. -->
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
    </properties>

    <dependencyManagement>
        <dependencies>
            <!-- BOM: one version for all JUnit modules, so they can't drift apart. -->
            <dependency>
                <groupId>org.junit</groupId>
                <artifactId>junit-bom</artifactId>
                <version>6.1.3</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>
        </dependencies>
    </dependencyManagement>

    <dependencies>
        <!-- JUnit 6: tests, including table-driven ones (@CsvSource). The version comes from the BOM. -->
        <dependency>
            <groupId>org.junit.jupiter</groupId>
            <artifactId>junit-jupiter</artifactId>
            <scope>test</scope>
        </dependency>
        <!-- AssertJ: checks like assertThat(x).isEqualTo(y). -->
        <dependency>
            <groupId>org.assertj</groupId>
            <artifactId>assertj-core</artifactId>
            <version>3.27.7</version>
            <scope>test</scope>
        </dependency>
    </dependencies>

    <build>
        <!-- Plugin versions are pinned: the build doesn't depend on which Maven the reader has. -->
        <pluginManagement>
            <plugins>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-resources-plugin</artifactId>
                    <version>3.5.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-compiler-plugin</artifactId>
                    <version>3.16.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-surefire-plugin</artifactId>
                    <version>3.7.0</version>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-jar-plugin</artifactId>
                    <version>3.5.1</version>
                </plugin>
            </plugins>
        </pluginManagement>
    </build>
</project>
```

If you keep the sandbox in git, don't commit the build output:

`.gitignore`:

```
target/
```

The licenses and the input check:

```java
// src/main/java/example/velo/source/License.java
package example.velo.source;

/**
 * The licenses open data is published under, and three questions for each. The answers come from the license
 * texts (address: {@link #url()}). The code is an SPDX identifier: snapshot descriptions use it (Article 2).
 *
 * <ul>
 *   <li>{@code commercial}: may it go into paid work. With "NC" (NonCommercial) it may not.</li>
 *   <li>{@code attribution}: must the author be credited. For MIT, keep the copyright notice.</li>
 *   <li>{@code shareAlike}: share-alike, a derivative is released only under the same license.</li>
 * </ul>
 */
public enum License {
    CC0_1_0("CC0-1.0", "CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/",
            true, false, false),
    CC_BY_4_0("CC-BY-4.0", "CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/",
            true, true, false),
    CC_BY_SA_4_0("CC-BY-SA-4.0", "CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/",
            true, true, true),
    ODBL_1_0("ODbL-1.0", "ODbL 1.0", "https://opendatacommons.org/licenses/odbl/1-0/",
            true, true, true),
    MIT("MIT", "MIT", "https://opensource.org/license/mit",
            true, true, false),
    CC_BY_NC_4_0("CC-BY-NC-4.0", "CC BY-NC 4.0", "https://creativecommons.org/licenses/by-nc/4.0/",
            false, true, false),
    CC_BY_NC_SA_4_0("CC-BY-NC-SA-4.0", "CC BY-NC-SA 4.0",
            "https://creativecommons.org/licenses/by-nc-sa/4.0/", false, true, true);

    private final String spdx;
    private final String title;
    private final String url;
    private final boolean commercial;
    private final boolean attribution;
    private final boolean shareAlike;

    License(String spdx, String title, String url, boolean commercial, boolean attribution,
            boolean shareAlike) {
        this.spdx = spdx;
        this.title = title;
        this.url = url;
        this.commercial = commercial;
        this.attribution = attribution;
        this.shareAlike = shareAlike;
    }

    /** The license by its SPDX code ({@code CC-BY-4.0}); an unknown code is an exception, not a guess. */
    public static License bySpdx(String spdx) {
        for (License l : values()) {
            if (l.spdx.equals(spdx)) return l;
        }
        throw new IllegalArgumentException("unknown license: " + spdx);
    }

    public String spdx() {
        return spdx;
    }

    /** The name for people: {@code CC BY 4.0}. */
    public String title() {
        return title;
    }

    /** Where the license text lives. */
    public String url() {
        return url;
    }

    /** Is commercial use allowed. */
    public boolean commercial() {
        return commercial;
    }

    /** Is attribution required. */
    public boolean attribution() {
        return attribution;
    }

    /** Share-alike: a derivative only under this same license. */
    public boolean shareAlike() {
        return shareAlike;
    }
}
```

```java
// src/main/java/example/velo/source/Input.java
package example.velo.source;

import java.util.Objects;

/**
 * A dataset input: someone else's data that we take into the release.
 *
 * @param name    what it is and whose: this is how it gets into the attribution in {@code SOURCE.md}
 * @param origin  where it came from: the address
 * @param license the license its author published it under
 */
public record Input(String name, String origin, License license) {
    public Input {
        Objects.requireNonNull(name, "name");
        Objects.requireNonNull(origin, "origin");
        Objects.requireNonNull(license, "license");
        if (name.isBlank()) throw new IllegalArgumentException("input without a name");
        if (origin.isBlank()) throw new IllegalArgumentException("input '" + name + "': origin is missing");
    }
}
```

```java
// src/main/java/example/velo/source/InputCheck.java
package example.velo.source;

import java.util.List;
import java.util.Objects;

/**
 * May this input go into our release. The check runs before the code that reads the input: the license
 * decides before the first row.
 *
 * <p>Our release is open for any use, paid work included. An input is refused if its license:
 * <ul>
 *   <li>forbids commercial use: then we couldn't promise "use it anywhere";</li>
 *   <li>requires share-alike under another license: the whole release would have to change its license.</li>
 * </ul>
 * All other inputs are accepted; if the input's license asks for attribution, it goes into {@code SOURCE.md}.
 */
public final class InputCheck {
    /** The license of the velo release: generated data is public domain, see {@code release/LICENSE}. */
    public static final License VELO_RELEASE = License.CC0_1_0;

    private final License release;

    /** @param release the license of our release (for velo, {@link #VELO_RELEASE}) */
    public InputCheck(License release) {
        this.release = Objects.requireNonNull(release, "release");
    }

    /** Returns the input if it may be used; otherwise throws an exception with the reason in words. */
    public Input accept(Input in) {
        License l = in.license();
        if (!l.commercial()) {
            throw new IllegalArgumentException("input '%s' refused: %s forbids commercial use"
                    .formatted(in.name(), l.title()));
        }
        // share-alike is no obstacle only when the release is under the same license
        if (l.shareAlike() && l != release) {
            throw new IllegalArgumentException("input '%s' refused: %s requires share-alike, "
                    .formatted(in.name(), l.title()) + "but the release is under " + release.title());
        }
        return in;
    }

    /** Attributions for {@code SOURCE.md}: for inputs whose license requires one, in input order. */
    public static List<String> attributions(List<Input> inputs) {
        return inputs.stream()
                .filter(in -> in.license().attribution())
                .map(InputCheck::attribution)
                .toList();
    }

    /** One attribution: what and whose, where from, under which license, and where its text is. */
    public static String attribution(Input in) {
        License l = in.license();
        return "%s — %s; license %s (%s)".formatted(in.name(), in.origin(), l.title(), l.url());
    }
}
```

Records for the four future tables. The station checks itself strictly, because
it comes from someone else's data. The ride deliberately lets through even an end
before the start; Article 10 explains why.

```java
// src/main/java/example/velo/model/Station.java
package example.velo.model;

import java.util.Objects;

/**
 * A bike share station: where the bikes are docked. Stations are not generated: they come from a snapshot of
 * the city's open data (Article 2), so the constructor checks its input more strictly than other records do.
 *
 * @param id    the station's id at the source, greater than zero
 * @param name  name
 * @param lat   latitude, degrees
 * @param lon   longitude, degrees
 * @param docks how many bikes the rack holds
 */
public record Station(int id, String name, double lat, double lon, int docks) {
    public Station {
        if (id <= 0) throw new IllegalArgumentException("station id must be > 0: " + id);
        Objects.requireNonNull(name, "name");
        // isBlank: an empty string or only spaces; a station without a name means the source lost something
        if (name.isBlank()) throw new IllegalArgumentException("station without a name");
        // latitude is −90 to 90, longitude is −180 to 180: otherwise the snapshot has its columns mixed up
        if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
            String where = lat + ", " + lon;
            throw new IllegalArgumentException("station " + id + ": coordinates are off the Earth: " + where);
        }
        if (docks <= 0) {
            throw new IllegalArgumentException("station %d: docks must be > 0: %d".formatted(id, docks));
        }
    }
}
```

```java
// src/main/java/example/velo/model/BikeKind.java
package example.velo.model;

import java.util.Locale;

/** The kind of bike. */
public enum BikeKind {
    CLASSIC, ELECTRIC;

    /** How the kind is written in the release: lowercase, {@code classic} or {@code electric}. */
    public String code() {
        // Locale.ROOT: no language rules apply; in a Turkish locale "I" would become "ı"
        return name().toLowerCase(Locale.ROOT);
    }
}
```

```java
// src/main/java/example/velo/model/Bike.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * A bike.
 *
 * @param id          the bike's id, greater than zero
 * @param kind        classic or electric
 * @param homeStation the station the bike belongs to
 * @param since       the day the bike joined the bike share
 */
public record Bike(long id, BikeKind kind, int homeStation, LocalDate since) {
    public Bike {
        if (id <= 0) throw new IllegalArgumentException("bike id must be > 0: " + id);
        Objects.requireNonNull(kind, "kind");
        Objects.requireNonNull(since, "since");
    }
}
```

```java
// src/main/java/example/velo/model/Rider.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * A rider. The name is invented (Article 14 covers how to make names up without touching real people).
 *
 * @param id     the rider's id, greater than zero
 * @param name   name
 * @param joined the day they signed up
 */
public record Rider(long id, String name, LocalDate joined) {
    public Rider {
        if (id <= 0) throw new IllegalArgumentException("rider id must be > 0: " + id);
        Objects.requireNonNull(name, "name");
        if (name.isBlank()) throw new IllegalArgumentException("rider without a name");
        Objects.requireNonNull(joined, "joined");
    }
}
```

```java
// src/main/java/example/velo/model/Ride.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * A ride: a bike taken at one station and returned at another.
 *
 * <p>The constructor catches only what can't even be written down: a missing value, an id ≤ 0. It leaves the
 * business rules (the end is after the start, the price is not negative) alone on purpose: Article 10 plants
 * dirt in the dataset, such as rides that end before they start, and the model has to hold it. Business rules
 * belong to a separate check of the dataset.
 *
 * @param id          the ride's id, greater than zero
 * @param bikeId      bike
 * @param riderId     rider
 * @param fromStation the station where the bike was taken
 * @param toStation   the station where it was returned
 * @param startedAt   the moment of the start (UTC)
 * @param endedAt     the moment of the end (UTC); its order with the start is not checked
 * @param priceKop    price in kopecks
 */
public record Ride(long id, long bikeId, long riderId, int fromStation, int toStation,
                   Instant startedAt, Instant endedAt, long priceKop) {
    public Ride {
        if (id <= 0) throw new IllegalArgumentException("ride id must be > 0: " + id);
        Objects.requireNonNull(startedAt, "startedAt");
        Objects.requireNonNull(endedAt, "endedAt");
        // no endedAt.isAfter(startedAt) check: see the record's javadoc
    }
}
```

The release files. Two commands create `LICENSE`, run from the project root: the
first writes the beginning, the second appends the full text of CC0 from the
Creative Commons site. Forget the second one, and `licenseFileIsTheReleaseLicense`
will go red. On Windows, run them in Git Bash.

```bash
mkdir -p release
cat > release/LICENSE <<'EOF'
License of the velo release

The bike, rider, and ride tables were made by the velo generator. To the extent possible under law,
their authors waive all copyright and related rights to them under CC0 1.0 Universal; the text is below.

The station table is not ours: it is Vélo Stations, Olkhovsk Open Data Portal,
https://opendata.example.org/olkhovsk/bike-stations, license CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/). If you use it, credit the author: see SOURCE.md.

----------------------------------------------------------------------------------------------------

EOF
curl -fsS https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt >> release/LICENSE
```

```markdown
<!-- release/SOURCE.md -->
# velo — Olkhovsk bike share data

A sample dataset: the stations, bikes, riders, and rides of a city bike share. The city, the bike share,
the people, and the names are invented; any resemblance is a coincidence.

## What's inside

| file | what | where from |
|---|---|---|
| `station.tsv.gz` | bike share stations | input: the city's open data, a snapshot |
| `bike.tsv.gz` | bikes | the `velo` generator |
| `rider.tsv.gz` | riders | the `velo` generator |
| `ride.tsv.gz` | rides | the `velo` generator |

## Where the data comes from

Everything except the stations was made by the `velo` generator: a program, not someone else's database or
living people. The stations are taken from the city's open data, unchanged. The build reads them only from
the snapshot in the repository and never goes online.

## Attribution

- Vélo Stations, Olkhovsk Open Data Portal — https://opendata.example.org/olkhovsk/bike-stations; license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)

## License

Generated data (`bike`, `rider`, `ride`) is CC0 1.0: use it anywhere, paid work included, with no need
to credit us. The stations (`station`) are CC BY 4.0 and belong to their author: if you use them, credit
the author as above. The text is in `LICENSE`.
```

Tests:

```java
// src/test/java/example/velo/source/LicenseTest.java
package example.velo.source;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class LicenseTest {

    /** Three questions for each license; the answers come from its text. */
    @ParameterizedTest(name = "{0}: commercial use {1}, attribution {2}, share-alike {3}")
    @CsvSource(textBlock = """
            # SPDX,         commercial use, attribution, share-alike
            CC0-1.0,          true,      false,            false
            CC-BY-4.0,        true,      true,             false
            CC-BY-SA-4.0,     true,      true,             true
            ODbL-1.0,         true,      true,             true
            MIT,              true,      true,             false
            CC-BY-NC-4.0,     false,     true,             false
            CC-BY-NC-SA-4.0,  false,     true,             true
            """)
    void flagsFromLicenseText(String spdx, boolean commercial, boolean attribution, boolean shareAlike) {
        License l = License.bySpdx(spdx);

        assertThat(l.commercial()).as("commercial use").isEqualTo(commercial);
        assertThat(l.attribution()).as("attribution").isEqualTo(attribution);
        assertThat(l.shareAlike()).as("share-alike").isEqualTo(shareAlike);
    }

    @Test
    void unknownLicenseIsRefusedNotGuessed() {
        assertThatThrownBy(() -> License.bySpdx("CC-BY-3.0"))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessage("unknown license: CC-BY-3.0");
    }
}
```

```java
// src/test/java/example/velo/source/InputCheckTest.java
package example.velo.source;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class InputCheckTest {

    /** Release license × input license → accepted, or why not. */
    @ParameterizedTest(name = "release {0}, input {1} → {2}")
    @CsvSource(textBlock = """
            # release, input,            verdict
            CC0-1.0,   CC0-1.0,          accepted
            CC0-1.0,   CC-BY-4.0,        accepted
            CC0-1.0,   MIT,              accepted
            CC0-1.0,   CC-BY-SA-4.0,     requires share-alike, but the release is under CC0 1.0
            CC0-1.0,   ODbL-1.0,         requires share-alike, but the release is under CC0 1.0
            CC0-1.0,   CC-BY-NC-4.0,     forbids commercial use
            CC0-1.0,   CC-BY-NC-SA-4.0,  forbids commercial use
            ODbL-1.0,  ODbL-1.0,         accepted
            ODbL-1.0,  CC-BY-SA-4.0,     requires share-alike, but the release is under ODbL 1.0
            """)
    void acceptsOrRefuses(String release, String input, String verdict) {
        InputCheck check = new InputCheck(License.bySpdx(release));
        Input in = new Input("Trial input", "https://data.example.org/try", License.bySpdx(input));

        if (verdict.equals("accepted")) {
            assertThat(check.accept(in)).isSameAs(in);
        } else {
            assertThatThrownBy(() -> check.accept(in))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageStartingWith("input 'Trial input' refused: ")
                    .hasMessageContaining(verdict);
        }
    }

    @Test
    void attributionsOnlyWhereLicenseAsks() {
        List<Input> inputs = List.of(
                new Input("Streets", "https://a.example.org/streets", License.CC0_1_0),
                new Input("Stations, Olkhovsk Portal", "https://b.example.org/st", License.CC_BY_4_0),
                new Input("Fares", "https://c.example.org/fares", License.MIT));

        assertThat(InputCheck.attributions(inputs)).containsExactly(
                "Stations, Olkhovsk Portal — https://b.example.org/st; "
                        + "license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)",
                "Fares — https://c.example.org/fares; license MIT (https://opensource.org/license/mit)");
    }
}
```

```java
// src/test/java/example/velo/source/ReleaseFilesTest.java
package example.velo.source;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

/** The release files in {@code release/} say the same thing about the license as the code does. */
class ReleaseFilesTest {

    @Test
    void licenseFileIsTheReleaseLicense() throws IOException {
        // Maven runs tests from the project root, so the path starts there
        String license = Files.readString(Path.of("release/LICENSE"));

        assertThat(InputCheck.VELO_RELEASE).isEqualTo(License.CC0_1_0);
        assertThat(license).contains("CC0 1.0 Universal", "Statement of Purpose");
    }

    @Test
    void sourceFileNamesTheReleaseLicense() throws IOException {
        String source = Files.readString(Path.of("release/SOURCE.md"));

        assertThat(source).contains("## Attribution", InputCheck.VELO_RELEASE.title());
    }
}
```

```java
// src/test/java/example/velo/model/ModelTest.java
package example.velo.model;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ModelTest {

    /** A station is someone else's data: the constructor won't let a broken snapshot row through. */
    @ParameterizedTest(name = "{0}, {1}, {2}, {3}, {4} → {5}")
    @CsvSource(textBlock = """
            # id, name,       lat,    lon,   docks, error
            0,    Railway,    58.0,   35.0,  10,    station id must be > 0
            1,    ' ',        58.0,   35.0,  10,    station without a name
            1,    Railway,    135.0,  58.0,  10,    coordinates are off the Earth
            1,    Railway,    58.0,   35.0,  0,     docks must be > 0
            """)
    void brokenStationIsRefused(int id, String name, double lat, double lon, int docks, String error) {
        assertThatThrownBy(() -> new Station(id, name, lat, lon, docks))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining(error);
    }

    @Test
    void rideMayEndBeforeItStarts() {
        // on purpose: Article 10 plants dirt like this, and the model has to hold it
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 1, 2, start, start.minusSeconds(60), 9900);

        assertThat(ride.endedAt()).isBefore(ride.startedAt());
    }

    @Test
    void bikeKindCodeIsLowercase() {
        assertThat(BikeKind.ELECTRIC.code()).isEqualTo("electric");
    }
}
```
