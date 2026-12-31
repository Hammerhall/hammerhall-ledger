# Content, not bytes: why the same data gives a different sha256

> "Make Your Own Database" · Article 5 · 25 min read
>
> **Who it's for.** You built the same file twice, the sha256 checksums are
> different, and you can't tell whether the data changed. For the
> experiments with compression, a terminal is enough. For the code, you'll
> need JDK 25, Maven, and the `velo` sandbox after
> [Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness).
>
> **What's inside.** What a `.gz` file holds besides your data. A second
> checksum that shows whether it's the same data. And how one program built
> two different datasets, though nobody had touched it.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why a dataset needs two checksums

The bike share's list of stations was compressed at 9:00 and once more at 9:01. Not a
letter in it changed in that minute. But the checksums of the two files differ from
the very first character:

```
23724cdf22d844fb43c969fda763a70dd349fc9c3e5a9afad7da71aff1a79f66  first.tsv.gz
d491a2a1fc89bde93fd29d8522405f1dcb9f9a38503bd658fbbd664f37d8179f  second.tsv.gz
```

A line like this is a sha256 checksum. It's computed over all the bytes of
a file, and if even one of them changes, the checksum comes out different
(Article 2). Its answer here is that the files are different. But that wasn't
the question. The question was: is it the same data?

And here's a case where the difference is real. In the open repository
`hammerhall-data`, a table of bookings was built on two builds of Java. One program,
one input, and the second time it came out nine rows longer. A file checksum would
have said the same single word here: "different."

The first alarm is false and the second is real, and they sound exactly alike. A
second checksum tells them apart. If you came for one answer, here it is: compute the
sha256 not of the compressed file but of what's inside it.

```bash
gunzip -c first.tsv.gz | sha256sum
```

🔑 The file checksum tells you whether the file arrived whole. The content checksum
tells you whether it holds the same data.

The stations come from a dataset about a bike share in an invented city, Olkhovsk.
There's no bike share in `hammerhall-data`: it's an example for the article.

---

## Part 1. The same data, different bytes

### What gzip is

A table of a million rows is the same words and digits repeated many times.
**gzip** finds the repeats and writes them down more briefly. It's the name of
the file format, and also of the program that makes it. No data is lost:
decompress it, and you get the same text back, down to the last character.
That's why large tables are distributed as `.gz` files: there's less to
download, and any system can decompress them.

Linux and macOS already have the program, and on Windows it comes with Git Bash.
`gzip -c` prints the compressed data, `gunzip -c` prints the decompressed data, and
neither touches the original file.

### Compress it twice

Take the list of stations from the sandbox. If you don't have the sandbox, any text
file will do; name it `station.tsv`:

```bash
mkdir -p target
cp src/main/resources/source/stations-2026-12-01.tsv target/station.tsv
cd target
TZ=UTC touch -t 202612010900 station.tsv
gzip -c station.tsv > first.tsv.gz
TZ=UTC touch -t 202612010901 station.tsv
gzip -c station.tsv > second.tsv.gz
sha256sum first.tsv.gz second.tsv.gz
```

`touch -t` sets a file's modification time, so you don't have to wait a minute. The
last command prints the two lines this article began with. Your checksums may be
different, because there's more than one gzip program out there. What to look at is
that they aren't equal. On macOS, type `shasum -a 256` instead of `sha256sum`.

Now the content:

```bash
gunzip -c first.tsv.gz | sha256sum
gunzip -c second.tsv.gz | sha256sum
```

```
b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2  -
b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2  -
```

The dash stands where the name would be: the text came not from a file but from
another command. In Git Bash there's an asterisk in front of it too (Article 2). The
checksums are equal, and these will match yours, as long as the file is the same.

### Ten bytes before the data

So how do the files differ? Print their first ten bytes. `od` shows bytes as numbers,
two hex digits for each:

```bash
od -An -tx1 -N 10 first.tsv.gz
od -An -tx1 -N 10 second.tsv.gz
```

```
 1f 8b 08 08 90 8c 0e 6b 00 03
 1f 8b 08 08 cc 8c 0e 6b 00 03
```

This is the gzip **header**. It's described in a document called RFC 1952, and it
stands at the beginning of every such file:

```
1f 8b   08   08   90 8c 0e 6b   00   03
│       │    │    │             │    └─ where it was compressed: 3 is Unix
│       │    │    │             └─ how hard it tried to compress
│       │    │    └─ modification time: seconds since the start of 1970, lowest byte first
│       │    └─ what else is recorded: 8 is the file name
│       └─ compression method
└─ the "this is gzip" mark
```

One byte is different, `90` and `cc`. In the numbers we're used to, that's 144 and
204, and the difference is 60 seconds. A single minute in the header was enough to
change the whole checksum.

The program has a flag, `-n`: record neither the time nor the name. Zeros then stand
where the time would be, and according to the RFC that means "time unknown." With this
flag, the two files come out identical.

### Why `-n` alone isn't enough

The time and the name aren't all that changes from one compression to the next. Here's
the same table compressed in three ways, with no time in any of them:

| who compressed it | bytes | file checksum | content checksum |
|---|--:|---|---|
| `gzip -n` | 396 | `6c280217…` | `b147854e…` |
| `gzip -1 -n` | 400 | `af76ee4f…` | `b147854e…` |
| Java, `GZIPOutputStream` | 395 | `c6bf0824…` | `b147854e…` |

This was taken on Linux, with gzip 1.12 and Java 25. The same text can be compressed
in different ways, and every version will decompress correctly. The `-1` flag asks for
speed rather than for a tighter fit. Java calls a library named **zlib** to do the
compression, and which one it gets is decided by whoever built your Java.

⚠️ That's why you don't write the checksum of a `.gz` into a test. Java gets updated
or the machine changes, and the test goes red although everything in the data is in
place. After the third false alarm, people stop looking at it.

---

## Part 2. The content checksum

### Compute it along the way

You don't have to decompress a table to disk just for a checksum. You can compute it
while the text flows by:

```java
public static String sha256Tsv(Path file) throws IOException {
    try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {     // returns uncompressed text
        return sha256(in);
    }
}

private static String sha256(InputStream in) throws IOException {
    MessageDigest sum = sha256();
    in.transferTo(new DigestOutputStream(OutputStream.nullOutputStream(), sum));
    return HexFormat.of().formatHex(sum.digest());
}
```

`DigestOutputStream` adds every byte that passes through it to the checksum and hands
the byte on. What comes next is `nullOutputStream()`, which throws everything away.
Only a small piece is held in memory, so the size of the file doesn't matter.

The checksum of the file itself, `Hashes.sha256(file)`, differs in one thing: it reads
the file as is, without `GZIPInputStream`.

All the code is in "The full example" at the end of the article. The `import` lines
are there too: the short snippets leave them out.

### Write it so that it repeats

For the content to match, it has to be written the same way too. The table is written
by `TsvGzWriter`:

```java
try (var out = new BufferedWriter(new OutputStreamWriter(
        new GZIPOutputStream(Files.newOutputStream(file)), StandardCharsets.UTF_8))) {
    out.write(table.header() + "\n"); // "\n", not newLine(): on Windows that one gives "\r\n"
    for (T row : rows) {
        out.write(table.line(row) + "\n");
        count++;
    }
}
```

* `table.header()` and `table.line(row)` give text in the TSV format: one row of the
  table is one line of the file, with a tab between columns (Article 3);
* the encoding is named explicitly, UTF-8;
* so is the line ending: `\n` on any system;
* `GZIPOutputStream` puts zeros where the time would be. The class's documentation
  doesn't mention it, so a test watches over the zeros, `headerHasNoTime`.

⚠️ The order of the rows is content too. To a database, a table with two rows swapped
is the same table. To a checksum, it's a different one. So the rows are always written
in the same order, for example by id.

### Ask for both checksums

Take the files from "The full example" and put them into `velo` on top of the old
ones. Next to `pom.xml`, save a program:

```java
// TwoSums.java — write the stations to a folder and show both checksums
import example.velo.io.TsvGzWriter;
import example.velo.schema.VeloSchema;
import example.velo.source.StationSource;

void main(String[] args) throws IOException {
    var info = TsvGzWriter.write(Path.of(args[0]), VeloSchema.STATION, StationSource.stations());
    IO.println("rows " + info.rows() + ", bytes in the file " + info.bytes());
    IO.println("file     " + info.sha256());
    IO.println("content  " + info.sha256Tsv());
}
```

If you're still in the `target` folder, go back: `cd ..`.

```bash
mvn verify
java -cp target/classes TwoSums.java target/out
```

```
rows 16, bytes in the file 395
file     c6bf08249bd31a62af1bab65a7927c183ca3217d9e4a3ee9e47a6ec5741506f1
content  b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
```

You've already seen the second checksum: `gunzip` gave it too. It's also written in
the file `stations.snapshot`. That's the description of the snapshot, the copy of
someone else's file that the dataset is built from (Article 2). The program read the
snapshot, parsed it into Java records, and put the table together again, and not a
single character of the text moved. Your file checksum may turn out different. The
content checksum won't.

### When the file checksum is enough

For downloads, the first checksum is exactly the one you need. Cut a file short
yourself: take its beginning, 300 bytes out of 408.

```bash
head -c 300 target/first.tsv.gz > target/broken.tsv.gz
sha256sum target/broken.tsv.gz
gunzip -c target/broken.tsv.gz | sha256sum
```

```
968e3c8b69a14bde0ff1e67a0d6acff580c7735086ad615c08fffa9b90eac9e6  target/broken.tsv.gz

gzip: target/broken.tsv.gz: unexpected end of file
f1b4e48ed7a50383f27481a89617eea0d22efe16c0ebbd6d9e7ea9e5e4873ece  -
```

The file checksum is different, and that's all you need to know: download it again.
Nothing had to be decompressed.

⚠️ Look at the last line. `gunzip` complained that the file was cut off, but it had
already handed over the beginning of the table, and `sha256sum` honestly computed the
checksum of that fragment. When you compute the content checksum with a pipeline like
this, first make sure the file is whole.

### Which checksum answers which question

| question | which checksum answers |
|---|---|
| did the whole file download? | the file's: compare it with the one published next to the file |
| did another machine build the same data? | the content's |
| is the data the same after an edit to the program? | the content's |
| is the data the same after a Java update? | the content's |

`hammerhall-data` separates the questions the same way. A release, the folder with the
finished dataset (Article 1), is checked there by a class of its own. The comment on
it
([`Expected.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java#L31-L42))
says, translated here from Russian: "The identity of a release is its content; it
doesn't depend on the zlib build." Put simply, two releases count as one and the same
if the content matches. And the checksum of the compressed file is called a check "of
the download, not of the identity."

Two builds, say one from Linux and one from Windows, are compared by a script,
[`compare_manifests.py`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/compare_manifests.py#L5-L8).
If the content differs, it exits with an error. If only the compressed bytes differ,
it prints that for information, and the build stays green.

### Break the line endings

On Windows, the `newLine()` method writes `\r\n` instead of `\n`. See what would
happen to the dataset: in `TsvGzWriter`, replace both `"\n"` with `"\r\n"` and run
`mvn verify`. The output is shortened:

```
[ERROR]   TsvGzWriterTest.contentSumIsTheSnapshotSum:49 
expected: "b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2"
 but was: "9e016631cae93b9e8bee4cf37b821b185b28b028db357ae3a5f5a0be373ef0ac"
[ERROR]   TsvGzWriterTest.textIsUtf8WithUnixLineEnds:96 
…
[ERROR] Tests run: 64, Failures: 2, Errors: 0, Skipped: 0
```

Under the second test, AssertJ prints both texts, and to the eye they're the same. But
the file has seventeen extra bytes, one per line. The eye doesn't see them; the
checksum does. Put `"\n"` back.

---

## Part 3. The same program, different data

### Nine rows

Now for the second case from the beginning of the article. It was recorded in
[a commit message](https://github.com/Hammerhall/hammerhall-data/commit/429b81ac47b0641e44690e64adfb41cac2b0ddf2),
also translated from Russian:

> The selection of bookings depends on the JDK's time zone database: on TZDB 2025b the model
> keeps 22,095,475 bookings instead of 22,095,484

The **time zone database** (tz database, or tzdata) is a table that records, for every
city, how many hours it is from UTC, the common reference time, and when that changed.
The rules are written by governments: one abolishes daylight saving time, another
switches to a different zone. Then a new database comes out. Java has its own copy
inside, and a fresh one arrives with a new build of the JDK. `2025b` is the version of
one such database.

What do bookings have to do with it? Not all of them make it into the dataset. On
holidays the program keeps every booking, on other days only some, and the share
depends on the month and the day of the week. It takes the day from the local time of
departure
([`Selection.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/src/main/java/io/hammerhall/data/air/select/Selection.java#L200)):

```java
// hammerhall-data: air/src/main/java/io/hammerhall/data/air/select/Selection.java
LocalDate local = Instant.ofEpochSecond(dep).atZone(zone[a]).toLocalDate();
```

`dep` is the moment of departure, and `zone[a]` is the airport's time zone. Picture a
city where the rule moved by an hour. A departure at 11:30 p.m. on June 30 becomes a
departure on July 1, and July has a share of its own:

```
departure moment → time zone database → local date → share for that day → the booking stays or goes
```

Nobody changed anything in the code. Java was updated, and around midnight some of the
bookings were decided differently.

Here the content checksum will differ for a good reason: the data really is different.

💡 A two-line program will show which database your Java has:

```java
// Zones.java — the version of Java and of its time zone database
void main() {
    IO.println(System.getProperty("java.version"));
    IO.println(java.time.zone.ZoneRulesProvider.getVersions("UTC").lastEntry().getKey());
}
```

```bash
java Zones.java
```

```
25.0.5.1
2026f
```

This is the build from Ubuntu. Another build with the same number may have a different
database: Oracle ships `2026e` with 25.0.5.1.

### What else leaks in from the machine

Time zones aren't the only thing a program takes from somewhere other than its own
code and its input:

| what leaked in | what changes in the dataset | how to close the leak |
|---|---|---|
| the machine's time zone | the date of events close to midnight | name the zone yourself instead of taking `ZoneId.systemDefault()` |
| the system language | a comma instead of a point in fractions | `Locale.ROOT` (Article 3) |
| the line ending | an extra `\r` in every line | write `"\n"` |
| the order in `Set.of` and `Map.of` | the rows come in a different order | sort before writing |
| the clock | every build has its own "today" | make the date a parameter of the dataset |

The order in `Set.of` is easy to check: print
`Set.of("station", "bike", "rider", "ride")` several times in a row. It's the same
program, but the order changes from run to run, and the documentation makes no
promises about it.

### Pin the build

You can't throw the time zone database out of the program: without it there are no
local dates. So what gets pinned is Java itself. Here's how `hammerhall-data` writes
it down
([`data.yml`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L46-L49)):

```yaml
# hammerhall-data: .github/workflows/data.yml, shortened
# The exact JDK build: tzdata (city time zones) and the built-in zlib (gzip bytes) depend on it. Change it
# deliberately, together with a new generator version or a repeated freeze of the expectations. …
JAVA_VERSION: '25.0.4+7.0.LTS'
```

It doesn't say "Java 25"; it names a build down to the last digit. Expectations are
the content checksums and row counts recorded in the repository (more on them in
Article 13), and to freeze them is to record them anew. When you want to update Java,
rebuild the dataset and compare the content. If it matches, go ahead and switch. If it
doesn't, decide whether you need a new dataset, and give it a new version.

### What it costs

* **Time.** To compute the content checksum, the file has to be decompressed. `velo`
  reads it twice, once for each checksum. For large tables, both are computed on the
  fly, while the file is being written.
* **A checksum says "different" and doesn't say what.** Keep the number of rows next
  to it: nine extra bookings are visible right away.
* **A checksum is stricter than a database needs.** To a checksum, `5.0` and `5.00`
  are different data. So the form of every value is decided once, in the schema
  description.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. Two `.gz` files hold the same table, and their checksums are different. What could
   differ in them besides the data?
2. Why doesn't the `-n` flag help if the second build was made on another machine?
3. A test compares the checksum of a `.gz` with a recorded one. When will it go red
   for nothing, and why is that bad?
4. You downloaded a table and want to know whether the download was cut short. Which
   checksum will answer, and why not the other one?
5. Two rows in a table traded places. What will the content checksum say, and what
   would the database say?
6. How did a Java update change the number of bookings if nobody touched the program?
7. What else, besides the time zone database, can a program quietly take from the
   machine?

---

## What's next

[Article 6, "IDs that don't shift"](https://hammerhall.io/en/ledger/data/6-stable-ids):
the dataset was extended by a month, and the content checksum changed, as it should.
But along with the new rides, the old ones got new ids too.

## Sources

* [RFC 1952](https://www.rfc-editor.org/rfc/rfc1952): the gzip format; Section 2.3 has
  all the fields of the header;
* [GNU gzip](https://www.gnu.org/software/gzip/manual/gzip.html): the program's flags,
  `-n` and `-1` among them;
* [Java 25: DigestOutputStream](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/DigestOutputStream.html):
  how to compute a checksum on the fly;
* [IANA: Time Zone Database](https://www.iana.org/time-zones): where the time zone
  database comes from, and which one is the latest;
* [tzdata versions in the JDK](https://ops.java/tzdata): which database is in which of
  Oracle's builds of Java.

---

## The full example, with imports

This is the `velo` sandbox after Article 5: `Hashes.java` from Article 2 can now
compute both checksums, and `TsvGzWriter`, its test, and a JUnit setting are new. The
other files from Articles 1–4 and `pom.xml` don't change. The programs `TwoSums.java`
and `Zones.java` are printed in full in the text; they aren't part of the build.

Both checksums:

```java
// src/main/java/example/velo/io/Hashes.java
package example.velo.io;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.DigestOutputStream;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.zip.GZIPInputStream;

/**
 * sha256 checksums. Change even one byte and the checksum is different; the bytes can't be restored from it.
 * A checksum is written as 64 hex digits, lowercase: the same way {@code sha256sum} prints it.
 */
public final class Hashes {
    private Hashes() {
    }

    /** The sha256 of the bytes. */
    public static String sha256(byte[] data) {
        return HexFormat.of().formatHex(sha256().digest(data));
    }

    /** The sha256 of the file as is. For a {@code .gz}, of the compressed bytes: did the file arrive. */
    public static String sha256(Path file) throws IOException {
        try (InputStream in = Files.newInputStream(file)) {
            return sha256(in);
        }
    }

    /** The sha256 of the content of a {@code .tsv.gz}, the uncompressed text: is it the same data. */
    public static String sha256Tsv(Path file) throws IOException {
        try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            return sha256(in);
        }
    }

    private static String sha256(InputStream in) throws IOException {
        MessageDigest sum = sha256();
        // the text itself goes nowhere (nullOutputStream): DigestOutputStream sums it on the way
        in.transferTo(new DigestOutputStream(OutputStream.nullOutputStream(), sum));
        return HexFormat.of().formatHex(sum.digest());
    }

    /** A fresh sha256 calculation: {@code MessageDigest} keeps state, so each calculation gets its own. */
    private static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            // every JDK must have SHA-256 (javadoc of MessageDigest), so we never get here
            throw new IllegalStateException(e);
        }
    }
}
```

Writing a table:

```java
// src/main/java/example/velo/io/TsvGzWriter.java
package example.velo.io;

import example.velo.schema.Table;

import java.io.BufferedWriter;
import java.io.IOException;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.zip.GZIPOutputStream;

/**
 * Writes a table to {@code <table>.tsv.gz}: UTF-8 text, columns separated by tabs, lines by {@code \n},
 * all of it gzipped. The file holds no build time: {@code GZIPOutputStream} leaves zeros in its place.
 */
public final class TsvGzWriter {
    private TsvGzWriter() {
    }

    /**
     * What came out.
     *
     * @param file      file name
     * @param table     table
     * @param rows      data rows, without the header
     * @param bytes     size of the compressed file
     * @param sha256    file checksum: did it arrive whole
     * @param sha256Tsv content checksum: is it the same data
     */
    public record Info(String file, String table, long rows, long bytes, String sha256, String sha256Tsv) {
    }

    /** Writes the table to the folder {@code dir}. The same rows in the same order give the same content. */
    public static <T> Info write(Path dir, Table<T> table, Iterable<T> rows) throws IOException {
        Files.createDirectories(dir);
        Path file = dir.resolve(table.name() + ".tsv.gz");
        long count = 0;
        try (var out = new BufferedWriter(new OutputStreamWriter(
                new GZIPOutputStream(Files.newOutputStream(file)), StandardCharsets.UTF_8))) {
            out.write(table.header() + "\n"); // "\n", not newLine(): on Windows that one gives "\r\n"
            for (T row : rows) {
                out.write(table.line(row) + "\n");
                count++;
            }
        }
        // the file is closed: now it can be read again for both checksums
        return new Info(file.getFileName().toString(), table.name(), count, Files.size(file),
                Hashes.sha256(file), Hashes.sha256Tsv(file));
    }
}
```

The tests:

```java
// src/test/java/example/velo/io/TsvGzWriterTest.java
package example.velo.io;

import example.velo.schema.VeloSchema;
import example.velo.snapshot.Snapshot;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HexFormat;
import java.util.zip.Deflater;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;

class TsvGzWriterTest {
    @TempDir
    Path dir;

    private TsvGzWriter.Info stations(String folder) throws IOException {
        return TsvGzWriter.write(dir.resolve(folder), VeloSchema.STATION, StationSource.stations());
    }

    private static byte[] unzip(Path file) throws IOException {
        try (InputStream in = new GZIPInputStream(Files.newInputStream(file))) {
            return in.readAllBytes();
        }
    }

    /** Two builds in a row give two identical files: they hold neither the time nor the machine's name. */
    @Test
    void twoRunsGiveTheSameFile() throws IOException {
        assertThat(stations("first")).isEqualTo(stations("second"));
    }

    /** We didn't change the stations, so the content checksum is the same as the source snapshot's. */
    @Test
    void contentSumIsTheSnapshotSum() throws IOException {
        TsvGzWriter.Info info = stations("out");

        assertThat(info.rows()).isEqualTo(16);
        assertThat(info.sha256Tsv()).isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
        assertThat(info.sha256()).isNotEqualTo(info.sha256Tsv());
    }

    /** The gzip header, 10 bytes: 1f 8b is "this is gzip", 08 the method, bytes 5–8 the time, zeros here. */
    @Test
    void headerHasNoTime() throws IOException {
        stations("out");
        byte[] file = Files.readAllBytes(dir.resolve("out/station.tsv.gz"));

        assertThat(HexFormat.ofDelimiter(" ").formatHex(file, 0, 8)).isEqualTo("1f 8b 08 00 00 00 00 00");
    }

    /** Another compression level: a different file, the same content. */
    @Test
    void otherCompressionKeepsTheContentSum() throws IOException {
        TsvGzWriter.Info info = stations("out");
        Path fast = dir.resolve("fast.tsv.gz");
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(fast)) {
            {
                def.setLevel(Deflater.BEST_SPEED); // the compression level is available only to a subclass
            }
        }) {
            out.write(unzip(dir.resolve("out/station.tsv.gz")));
        }

        assertThat(Hashes.sha256(fast)).isNotEqualTo(info.sha256());
        assertThat(Hashes.sha256Tsv(fast)).isEqualTo(info.sha256Tsv());
    }

    /** A program that writes the time into the header gives a different file with the same data each time. */
    @Test
    void timeInTheHeaderChangesOnlyTheFileSum() throws IOException {
        TsvGzWriter.Info info = stations("out");
        byte[] file = Files.readAllBytes(dir.resolve("out/station.tsv.gz"));
        file[4] = 1; // "built on January 1, 1970, 00:00:01"
        Path dated = Files.write(dir.resolve("dated.tsv.gz"), file);

        assertThat(Hashes.sha256(dated)).isNotEqualTo(info.sha256());
        assertThat(Hashes.sha256Tsv(dated)).isEqualTo(info.sha256Tsv());
    }

    @Test
    void textIsUtf8WithUnixLineEnds() throws IOException {
        stations("out");
        String text = new String(unzip(dir.resolve("out/station.tsv.gz")), StandardCharsets.UTF_8);

        assertThat(text).startsWith("id\tname\tlat\tlon\tdocks\n1\tRailway Square\t").endsWith("\t14\n");
        assertThat(text).doesNotContain("\r");
    }
}
```

The test's files live in a temporary folder, `@TempDir`, and JUnit deletes it
afterward. On Windows that doesn't always work: a deleted file disappears only when
the last program closes it, and until then the folder isn't empty. The data has
nothing to do with it, so we tell JUnit to warn us rather than fail the test.
`src/test/resources/junit-platform.properties`:

```properties
junit.jupiter.tempdir.deletion.strategy.default=org.junit.jupiter.api.io.TempDirDeletionStrategy$IgnoreFailures
```

From now on, a file that you yourself left open in a test will also give you only a
warning, `Failed to delete all temporary files`. If you see it and you're not on
Windows, look for what you forgot to close.
