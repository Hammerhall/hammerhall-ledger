# Spec, code, and a contract test: why a dataset's description lies and how to catch it

> "Make Your Own Database" · Article 15 · 30 min read
>
> **Who it's for.** Your dataset has a description, and a person wrote it. The
> dataset has changed since then, and nobody knows whether the description has.
> To follow along, you'll need JDK 25, Maven, and the `velo` sandbox after
> [Article 14](https://hammerhall.io/en/ledger/data/14-names-that-dont-exist),
> plus Python 3 and Postgres for the last part.
>
> **What's inside.** A test that checks the words and numbers of a description
> against the code. Where it stops: what it won't notice. And the end of the
> series: a database of your own in Postgres, one finished file with it for
> someone else, and a list of what to send along.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why check a description

The author of a dataset gets an email: "I downloaded your bike share and counted the
rides. I got 1209, but the description says 1203. You have six extra rows. Is the file
broken?"

The file is fine. The number 1203 was right when the description was written:
that's how many rides `velo` gave after Article 9. Then errors were planted in
the dataset on purpose, and six rides were recorded twice
([Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt)). The
generator was updated, the tests went green, and nobody remembered one line in
`SOURCE.md`. It didn't break anything, so nothing reminded anyone about it.

Everything a dataset promises in words is its **specification**, or spec: which tables
there are, how many rows, whose data it is and under what license. The person who
downloads it reads the spec before the data. If it lies about one number, they'll stop
believing the rest.

If you came for one answer, here it is. For every number and name in the description,
find the place in the code where the same thing is written, and compare the two with a
test. If there's nothing to compare with, have the program write that piece. If that
doesn't work either, think about whether you need the number at all.

We'll try this on `velo`, a data generator for an invented bike share in the city of
Olkhovsk. There's no bike share in `hammerhall-data`: it's an example for the article.
The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. One promise in two places

### A census of promises

Start with a list: what the dataset promises, and where it's written. Over fourteen
articles, `velo` has collected this:

| what is promised | where it's written | who checks it |
|---|---|---|
| tables and columns | `schema/velo.sql` | `DdlTest`, Article 3 |
| which tables to load, and in what order | `schema/load.psql` | `LoadFileTest`, Article 13 |
| the checksum of the input | `dataset.properties` | `InputFilesTest`, Article 11 |
| the content of `small` | `expected/…-small.tsv` | `ExpectedTest`, Article 13 |
| the license of the release | `LICENSE` and `SOURCE.md` | `ReleaseFilesTest`, Article 1 |
| version, license, list of sizes | `dataset.properties` | nobody |
| list of files, author of the stations | `SOURCE.md` | nobody |

Five rows have someone looking after them. The last two were written by a person, and
they depend on that person's memory. A third is about to join them. Until now,
`SOURCE.md` had no row counts, and the email about six rows was only a threat. But those
are the numbers people look for first when they download a dataset.

### Write it with a program, or check it with a test

There are two ways, and you choose by what's left for a person to do in the file:

| | a program writes it | a test checks it |
|---|---|---|
| example | `velo.sql` | `SOURCE.md` |
| what a person adds | nothing | explains, warns, refers to sources |
| what you edit when something changes | the description in the code | both the code and the text |
| how you learn that they disagree | the file in the repository isn't the one the program writes | the text doesn't have the line it needs |

The program writes the database schema, and there's no reason to edit it by hand.
`SOURCE.md` is different: its numbers stand in the middle of ordinary text. Print it
with a program, and all the explanations move into Java strings. `hammerhall-data` chose
to do just that: a dataset there can have as many as forty tables, and the generator
prints the whole description. `velo` has four tables. The text is left to a person, and
the test keeps an eye only on the numbers and the names.

🔑 A number in a description is code too. Either a test checks it, or one day it will
lie.

---

## Part 2. A contract test

### Sizes

A **contract test** compares a promise written in words with what the code does. With
web services, the name belongs to a different check, one about requests between two
programs. Here the contract is between the author of the dataset and whoever downloaded
it.

First, let's give it something to check. Open `release/SOURCE.md` and add a new section,
`## Sizes`, before the "Careful" section:

```
| table | small | medium | full |
|---|--:|--:|--:|
| `station` | 16 | 16 | 16 |
| `bike` | 200 | 200 | 200 |
| `rider` | 69 | 688 | 6875 |
| `ride` | 1209 | 11875 | 111632 |

Stations and bikes are the same in every size; riders and rides in `small` are about a hundredth of `full`,
in `medium` a tenth.
```

`small`, `medium`, and `full` are profiles, three sizes of one dataset
([Article 9](https://hammerhall.io/en/ledger/data/9-three-sizes)). The right numbers for
each of them are already in the expectations, the `expected/*.tsv` files
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)). What's
left is to compare them. A new class does that, `VeloContractTest`:

```java
for (Table<?> t : VeloSchema.tables()) {
    String name = t.name();
    assertThat(source).contains("| `%s` | %s | %s | %s |".formatted(name, small.get(name).get(1),
            medium.get(name).get(1), full.get(name).get(1)));
}
```

`source` is the text of `SOURCE.md`, and `small`, `medium`, and `full` are the parsed
expectations: the name of a table and its line. The test puts together the line as it
has to be and looks for it in the description. The loop goes over the tables of the
schema. If a fifth table appears, the test will ask the description for its line right
away.

Take `VeloContractTest` from "The full example," put it into `velo`, and run
`mvn verify`. The build is green, with 161 tests in it. Now put the number from the
beginning of the article into `SOURCE.md`, `1203` instead of `1209`, and run it again:

```
[ERROR]   VeloContractTest.sizesInTheDescriptionAreReal:73
Expecting actual:
  "# velo — Olkhovsk bike share data
…
| `ride` | 1203 | 11875 | 111632 |
…
to contain:
  "| `ride` | 1209 | 11875 | 111632 |"
```

The test prints the whole description, so look at the very bottom: that's where the
missing line is. It says the same thing as the email from the beginning of the article,
only before the release. Put `1209` back.

### The passport

The dataset's passport, the `dataset.properties` file, is read by programs: it tells
them the version, the license, and the inputs
([Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs)). It's the
easiest thing to check, because the code already has all of this:

```java
assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
assertThat(passport.list("profiles"))
        .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
```

Remove the middle size from the `profiles` line, and the test will say what's missing:

```
[ERROR]   VeloContractTest.passportSaysWhatTheCodeDoes:45
Expecting actual:
  ["small", "full"]
to contain exactly (and in same order):
  ["small", "medium", "full"]
but could not find the following elements:
  ["medium"]
```

### Files and the author

`SOURCE.md` lists the files of the release. The test finds every name in the text that
looks like `ride.tsv.gz` and compares them with the list of tables. The check works both
ways: a forgotten table turns it red, and so does an invented one. Add `helmet.tsv.gz`
to the list, a table of helmets:

```
[ERROR]   VeloContractTest.descriptionNamesEveryTable:55
Expecting actual:
  ["bike", "helmet", "ride", "rider", "station"]
to contain exactly in any order:
  ["station", "bike", "rider", "ride"]
but the following elements were unexpected:
  ["helmet"]
```

The fourth test looks in the description for the line about the author of the stations,
word for word. The stations came under CC BY 4.0, and that license requires credit to
the author ([Article 1](https://hammerhall.io/en/ledger/data/1-why-own-data)). Lose this
line in an edit, and you've broken someone else's license, though all the data is in
place.

### The full run

The numbers for `full` in the description matched the expectations. But do the
expectations match the code? `ExpectedTest` builds only the small dataset.
Here's what that leads to. In `Rides`, the rides of one day are put in order
by their start time, and when the times are equal, the bike's id decides.
Reverse that second rule:

```java
// fragment: Rides.java, the order for equal times is reversed
drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId, Comparator.reverseOrder()));
```

`ExpectedTest` is green. In `small`, no two bikes were ever taken in the same second,
and the second rule was never needed there. What goes red is the fifth contract test: it
builds `full` and compares it with the expectations.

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

There are just as many rows, and the content checksum is different. Without the full
run, an edit like this would have gone into the release, and the check would have failed
for whoever downloaded it. Put the sorting back and build: `mvn -q compile`.

We can afford a full run in the tests because `velo` is small: all of `VeloContractTest`
takes a few seconds. You can't build a dataset of hundreds of millions of rows like that
on every edit. Its full run is started separately, before a release.

### How `hammerhall-data` does it

As of December 8, 2026, there are ten datasets there and one contract. The shared tests
are in the
[`DatasetContract`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/test/java/io/hammerhall/data/core/gen/DatasetContract.java#L31-L47)
class. All that's left for a dataset is to say who it is:

```java
// fragment: hammerhall-data, StoContractTest.java
class StoContractTest extends DatasetContract {
    @Override
    protected Dataset dataset() {
        return new StoDataset();
    }
}
```

You can't forget this class: without it, the dataset's build counts as failed.

There's also a technique there for something a test can't repeat. The diagram of the
database schema is drawn by a separate program, Graphviz, and the machine that runs the
tests may not have it. So the finished picture carries the sha256 of the text it was
drawn from. The test computes the checksum again. If someone changed the text and didn't
redraw the picture, the checksums won't match, and the build will say so.

---

## Part 3. What the check doesn't see

### Words

Under the table of sizes there's a sentence: riders and rides in `small` are
about a hundredth of `full`. Write "thousandth" instead of "hundredth" and run
`mvn verify`. All the tests are green, 161 out of 161.

A test knows only what it was taught. It looks for the lines of the table, the names of
the files, and the credit to the author, and it doesn't read the sentence under the
table. The choice here is simple:

* it matters and it changes: write it as a number and check it;
* it matters, but it's in words: reread it yourself before a release;
* it doesn't matter: cross it out. What isn't there can't lie.

### Agreement isn't truth yet

⚠️ The test checks the description against the expectations, and the
expectations were written by the generator itself. If the generator is wrong,
all three will be wrong together, and every test will be green. A contract
proves that the documents agree with each other. Whether the data is right is
up to other checks:
[references](https://hammerhall.io/en/ledger/data/8-references-at-scale),
[business rules](https://hammerhall.io/en/ledger/data/10-planted-dirt),
[shares and seasons](https://hammerhall.io/en/ledger/data/7-plausible-data).

⚠️ The medium size isn't built at all during `mvn verify`. The number in the description
has been checked against the expectations, but the expectations haven't been checked
against the code. Do that separately before a release:

```bash
rm -rf out && java -cp target/classes example.velo.Main out medium
python3 -I tools/check_release.py out expected/velo-data-v1-medium.tsv | tail -1
```

```
…
RELEASE IS OK
```

### The order of edits

Sometimes you change a dataset on purpose, and the tests go red one after another. The
order is this:

1. Change the generator. `ExpectedTest` and the full run will go red.
2. Read which tables changed. If you expected one and two of them changed, look for a
   mistake instead of rewriting the expectations.
3. Rewrite the expectations of all three sizes with the word `freeze`.
4. If there are more rows now, or fewer, the test of sizes will go red. Correct the
   numbers in `SOURCE.md`.
5. Put the code, the expectations, and the description into one commit. It shows what
   changed and how the author explained it.

⚠️ Start with step three, and step two is easy to skip: everything is green already, and
the expectations have agreed with the mistake.

If anyone has managed to download the release, the version number changes too:
`velo-data-v2`. The old files stay as they were, under the old name.

---

## Part 4. A database you can hand over

### From source code to a database

Let's build the full dataset and load it into a new database. You know all the commands
from earlier articles:

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v1-full.tsv
createdb velo_full
psql -q -d velo_full -v out=out -v profile=full -f schema/load.psql
```

```
…
RELEASE IS OK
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

The database is ready.
```

In front of you is a bike share's database covering a year and two months. There isn't a
single row in it that was taken without asking, and you can make any of them again.

### A file instead of a folder

Someone who knows their way around `psql` will be fine with the release folder. For
everyone else, a finished database in one file is more convenient. A **dump** is a file
into which the `pg_dump` program writes the whole database: tables, rows, keys, and
comments. `pg_restore` turns it back into a database. Both programs are installed along
with Postgres.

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

`-Fc` is a compressed format for `pg_restore`. The dump also includes the name of
whoever owned the tables, and the other person may not have a user like that.
`--no-owner` tells `pg_restore` to skip that name. `--exit-on-error` stops the restore
at the first error; otherwise `pg_restore` would go on.

⚠️ An older version of Postgres may not be able to read a dump from a newer one. Ours
was made on version 16. State the version next to the file.

⚠️ A dump goes along with the release, not in place of it. Make two dumps of the same
database, and the checksums of the files will differ: the time is recorded inside. Only
the expectations can still tell you whether this is the right dataset. In
`hammerhall-data`, the dumps are
[next to the tables](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#готовая-база-postgres),
and a check restores each one into a clean database and compares it with the loaded one.

### What to send along

The dump has the tables, but it has neither `LICENSE` nor `SOURCE.md`. Hand over that
one file, and the person who gets it won't learn who the author of the stations is, or
the terms. So hand over four things:

* the release folder: the tables, the manifest, `SOURCE.md`, `LICENSE`;
* the dump, if that's easier for them, and the version of Postgres it was made on;
* a link to the repository and the name of the commit: that's where the expectations and
  the generator are;
* one command they can run to check that they got the same thing.

### What we ended up with

The series began with someone else's dataset and the word NonCommercial at the end of
its page. Now your own dataset answers the questions people ask of someone else's:

| question | what `velo` answers with | articles |
|---|---|---|
| may I use it | `LICENSE`, credit to the author, a snapshot of the source | 1, 2 |
| what's inside | the schema, which is also the tables and the file headers | 3 |
| can I build the same one | randomness by address, content checksums, ids | 4, 5, 6 |
| does it look like real life | seasons, namesakes, deliberate errors | 7, 10, 14 |
| are the references intact | a check before anything is written to disk | 8 |
| will it fit on my machine | three sizes, files in parts | 9, 12 |
| is it the right dataset | the passport, the manifest, the expectations | 11, 13 |
| does the description lie | the contract test | 15 |

### A world of your own instead of the bike share

The bike share was there as an example. Replace it with something you know yourself: a
library, a bus depot, a greenhouse. You'll have to write some things anew: the records
in `model`, the `VeloSchema` description, the generators in `gen`, the rules in
`Invariants`, and the list of tables in `load.psql`. The snapshots, the randomness, the
writing of files, the release, and the reference check know nothing about bikes. You can
take them almost as they are.

Start with two tables and one reference between them. Take them all the way to a
database, expectations and description included, and only then add a third.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The description no longer agrees with the dataset, and all the tests are green. Why
   didn't anyone notice?
2. Why does a program write `velo.sql`, and a person `SOURCE.md`? Which would you choose
   for a list of changes between versions?
3. A `helmet` table was added to the dataset. Which tests will go red if you forget
   about `SOURCE.md`?
4. The order of rides in the same second was reversed. Why didn't the small dataset
   notice, and what gave the mistake away on the full one?
5. The generator computes the price wrong, the expectations have been rewritten, the
   description has been checked. Will the contract test go red? Who should catch this?
6. Why shouldn't `freeze` be the first thing you run when `ExpectedTest` goes red?
7. You sent a colleague just the dump file. What won't they know?
8. Two dumps of one database have different checksums. Then what proves that it's the
   same database?

---

## What's next

The series is finished, and the database is built. How to ask it questions, how to write
queries, and how to look for the deliberate errors in it is a subject of its own, and
your database is all you'll need for it.

## Sources

* [Datasheets for Datasets](https://arxiv.org/abs/1803.09010v7): which questions people
  ask of a dataset, and what's worth writing in its description;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html): the
  formats, `--no-owner`, and which version a dump can be restored into;
* [JUnit: Test Instance Lifecycle](https://docs.junit.org/6.1.3/writing-tests/test-instance-lifecycle.html):
  why `VeloContractTest` reads the files again for every test;
* [hammerhall-data: DatasetContract](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/test/java/io/hammerhall/data/core/gen/DatasetContract.java):
  the whole contract of the real datasets;
* [hammerhall-data: README, the section on the ready-made Postgres database](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#готовая-база-postgres):
  how a database is handed over in one file, and how it's checked.

---

## The full example, with imports

This is the `velo` sandbox after Article 15, the last one. You need JDK 25 and Maven,
and for Part 4, Python 3, `gzip`, and Postgres. The other files come from
[Articles 1–14](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they
are. The "Sizes" section for `release/SOURCE.md` is in Part 2. There's one new file, the
contract test. The article adds no generator code: it ties together what's already
there.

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
 * The dataset's contract: passport, description, expectations, and code all say the same thing. Every
 * number and name written in words is checked against the code here: otherwise one edit makes it a lie.
 */
class VeloContractTest {
    private final Passport passport = Passport.read(Path.of(Passport.FILE));
    private final String source = Files.readString(Path.of("release", "SOURCE.md"));

    VeloContractTest() throws IOException {
        // the files are read once per test: the fields need a constructor that lets IOException through
    }

    @Test
    void passportSaysWhatTheCodeDoes() {
        assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
        assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
        assertThat(passport.list("profiles"))
                .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
    }

    /** The files named in the description are exactly the schema's tables: none forgotten, none made up. */
    @Test
    void descriptionNamesEveryTable() {
        TreeSet<String> named = new TreeSet<>();
        Pattern.compile("`([a-z]+)\\.tsv\\.gz`").matcher(source).results()
                .forEach(m -> named.add(m.group(1)));

        assertThat(named).containsExactlyInAnyOrderElementsOf(
                VeloSchema.tables().stream().map(Table::name).toList());
    }

    /** The author of the stations is named word for word the way the input check requires. */
    @Test
    void descriptionNamesTheAuthor() {
        assertThat(source).contains(InputCheck.attribution(Snapshot.load(StationSource.SNAPSHOT).input()));
    }

    /** The sizes in the description are the ones in the expectations: people check them, not just code. */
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

    /** The full run: rare cases live only here. */
    @Test
    void fullIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.FULL);

        assertThat(Expected.text(m)).isEqualTo(Files.readString(Expected.file(m)));
    }

    /** A profile's expectations: table → its line, split into fields. */
    private Map<String, List<String>> expected(Profile profile) throws IOException {
        Path file = Path.of("expected", passport.get("version") + "-" + profile.code() + ".tsv");
        Map<String, List<String>> out = new HashMap<>();
        for (String line : Files.readAllLines(file)) out.put(line.split("\t")[0], List.of(line.split("\t")));
        return out;
    }
}
```
