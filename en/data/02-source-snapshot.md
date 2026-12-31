# Source snapshots: why an old report stopped matching, and what sha256 has to do with it

> "Make Your Own Database" · Article 2 · 25 min read
>
> **Who it's for.** Your program takes data from someone else's site, and
> today's answer isn't yesterday's. To follow along, you'll need JDK 25,
> Maven, and the `velo` sandbox after
> [Article 1](https://hammerhall.io/en/ledger/data/1-why-own-data).
>
> **What's inside.** Why a build shouldn't go online for its data. How to
> take a snapshot: a file, a description of it, and a sha256 checksum that
> gives away any edit. And what to do when the source has been corrected but
> the old report is already out.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why pin someone else's data

On December 1, someone counted the docks at the bike share's stations for
a report: 294. On December 8, the same report for the same date was built again
with the same program, and it came out as 295. The person who asked for the report
wants to know which number is right. Nobody touched the code that week.

The data changed. The program took the stations straight from the city's portal,
and one row there had been corrected: Railway Square used to have 30 docks, and
now it has 31. The portal is right: it's supposed to have fresh information. But
the report for December 1 is already out, and it has to match tomorrow and a year
from now.

If you came for one answer, here it is. Download the data once and put the file
next to the code, with the date in its name. Write down its sha256, a short
checksum that changes with any edit. Have the build read only that file and stop
if the checksum is different.

🔑 A live address changes, a release doesn't. That's why the build reads
a snapshot, not the site.

A release is the folder you give to other people (Article 1). And a **snapshot**
is a copy of someone else's data as of one day: the file itself, and a record of
when, where, and on what terms it was taken.

The example is the same: the bike share of an invented city, Olkhovsk. There's no
bike share in `hammerhall-data`: it's an example for the article. The city
publishes the stations itself; the program will make up the rest in later
articles. Take the new files from "The full example" and put them into `velo` on
top of the old ones. The `import` lines are there too: the short snippets leave
them out. On Windows, run the commands from this article in Git Bash.

---

## Part 1. A build that goes to the site

### How people write it at first

The first thing that comes to mind is to open the address and read the response:

```java
// fragment: the stations change, and you don't know about it
var address = URI.create("https://opendata.example.org/olkhovsk/bike-stations").toURL();
try (var in = address.openStream()) {
    String text = new String(in.readAllBytes(), StandardCharsets.UTF_8);
    …
}
```

Five lines, and the data is always fresh. That freshness is the reason people write
it this way. Look at what it turns into:

| what happened at the source | what you'll see |
|---|---|
| a number was corrected | a green build, a different report |
| a station was added | a green build, a different report |
| two columns were swapped | latitude silently became longitude |
| the site isn't responding today | the build failed, though the code is right |
| the page was removed for good | the old report can't be built anymore |

The bottom two rows are unpleasant, but you see them right away. The top three are
more dangerous: everything is green, and the result is no longer the same.

### The source has to change

There's no point in asking the portal to leave everything as it is. Showing how
many docks a station has right now is what it's for. The two requirements are
direct opposites: the source must change, and a report that's already out must not.

A copy in the middle makes peace between them. The source lives on, the copy stays
put, and you choose the day to update it. Code changes only after a commit. With
a snapshot, the same rule covers data.

---

## Part 2. A file, a description, a checksum

### The file, exactly as it came

The station snapshot is in `src/main/resources/source`. Maven puts files from that
folder next to the classes, and the program finds them wherever you run it from.
Here's the beginning of `stations-2026-12-01.tsv`:

```
id	name	lat	lon	docks
1	Railway Square	58.41262	36.23518	30
2	River Port	58.40517	36.24941	20
…
```

An id, a name, a latitude, a longitude, and how many docks the rack has. The fields
are separated by tabs. This format is called TSV, and
[Article 3](https://hammerhall.io/en/ledger/data/3-one-schema) covers it. The date
is right there in the file name.

Nothing in it gets edited by hand, not even an obvious typo. Once you fix it, it's
no longer what the source gave you but what you thought of it. Corrections belong
in the code, where they can be seen.

The Olkhovsk portal is invented, so take the file from "The full example." You
download a real source once, with a command:

```bash
curl -fsS -o stations-2026-12-01.tsv https://opendata.example.org/olkhovsk/bike-stations
```

⚠️ The `-f` flag is the important one here. Without it, when the answer is "404, no
such page," `curl` calmly saves the error page itself into the file and exits with
code 0. Your snapshot will hold HTML instead of stations. With `-f`, the command
fails:

```
curl: (22) The requested URL returned error: 404
```

### The description: everything you know about the file

Next to it is a second file, `stations.snapshot`:

```properties
name=Vélo Stations, Olkhovsk Open Data Portal
date=2026-12-01
origin=https://opendata.example.org/olkhovsk/bike-stations
license=CC-BY-4.0
file=stations-2026-12-01.tsv
sha256=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
```

Six months from now, these lines will tell you what this is, when and where it was
taken, and whether you may use it. The license is written as an SPDX code, as in
Article 1: the program will look it up on its own.

Java reads `name=value` lines with the `Properties` class. In the program, the
description becomes a `Snapshot` record with the same fields.

⚠️ `Properties` has two `load` methods. According to the documentation, the one
that takes an `InputStream` reads the file as ISO 8859-1, where every byte is
a character. The description is in UTF-8, where `é` takes two bytes. So we use the
second method, with a `Reader`, and name the encoding ourselves:

```java
try (var reader = new InputStreamReader(open(resource), StandardCharsets.UTF_8)) {   // encoding: out loud
    p.load(reader);
}
```

In `Snapshot.load`, replace everything in the parentheses after `try` with
`var reader = open(resource)` and build with `mvn verify`. The description will be
read, but the name will break:

```
[ERROR]   SnapshotTest.descriptionSaysWhatWhenAndFromWhere:19
Expecting actual:
  "VÃ©lo Stations, Olkhovsk Open Data Portal"
to start with:
  "Vélo Stations"
```

One letter turned into two characters: each byte became a character of its own.
A name like that would have traveled on, into the attribution.

Put `InputStreamReader` back.

### sha256: a number that depends on every byte

**sha256** is a way to compute a short **checksum** from any file: 64 characters,
digits and the letters `a` to `f`. The same bytes always give the same one. Change
a single byte, and the checksum comes out completely different.

Picture a numbered seal on a shipping container. The number won't tell you what's
inside. But if someone opened it and moved things around, the number will be
different. A checksum works the same way, except that nobody attaches the seal:
it's computed from the cargo itself. And comparing 64 characters is just as quick
for sixteen stations as for a hundred million rows.

There's a ready-made command for it: `sha256sum` on Linux and in Git Bash,
`shasum -a 256` on macOS.

```bash
cd src/main/resources/source
sha256sum stations-2026-12-01.tsv
```

```
b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2  stations-2026-12-01.tsv
```

Git Bash will put an asterisk before the name, `*stations-2026-12-01.tsv`. It means
the file was read as binary, byte for byte. The checksum is the same.

Now the same for a copy where 30 docks were replaced with 31. The `sed` command
changes the end of the second line, and `sha256sum -` works on whatever is passed
to it:

```bash
sed '2s/30$/31/' stations-2026-12-01.tsv | sha256sum -
```

```
492868a0a302c631e5fa3eff70a88058422b424b8afd7efaea8fdcf20203d2c4  -
```

One digit changed in a file of a little over six hundred characters, and the two
checksums have nothing in common. Go back to the project root: `cd ../../../..`.

In Java, the same checksum is computed by `MessageDigest`. The documentation
promises that every Java has SHA-256, so there's nothing to install:

```java
public static String sha256(byte[] data) {
    return HexFormat.of().formatHex(sha256().digest(data));      // the checksum bytes as hex digits
}
```

### No bytes without a match

The description says what the checksum must be. All that's left is to compare:

```java
public byte[] verify(byte[] data) {
    String actual = Hashes.sha256(data);
    if (!actual.equals(sha256)) throw new SnapshotMismatchException(file, sha256, actual);
    return data;
}
```

The `read()` method, which opens the file, returns the bytes only through `verify`.
There's no way to get them around the check, and no way to forget it.

The checksum says nothing about whether the data is right. If the portal made
a mistake, the mistake goes into the snapshot with everything else. The checksum
promises something else: these are the same bytes as on December 1.

---

## Part 3. The build reads only the snapshot

### First the license, then the checksum, then the rows

The program has exactly one place to go for its stations:

```java
public static List<Station> read(Snapshot snapshot) {
    new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());         // may we use it: Article 1
    // read() returns bytes only if the checksum matched: there is no way to parse something unverified
    return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
}
```

The order goes from the general question to the specific one. If you may not use
the file, there's no reason to open it. If it's the wrong file, there's no reason
to parse it: any error in the rows would send you looking in the wrong place.

This class has no network at all. The source's address stayed as a line in the
description, for people.

Let's check. Build the sandbox and save the file `CountDocks.java` next to
`pom.xml`:

```java
// CountDocks.java
import example.velo.model.Station;
import example.velo.source.StationSource;

void main() {
    List<Station> stations = StationSource.stations();
    int docks = stations.stream().mapToInt(Station::docks).sum();      // docks on all racks
    IO.println("stations " + stations.size() + ", docks " + docks);
}
```

```bash
mvn verify
java -cp target/classes CountDocks.java
```

```
stations 16, docks 294
```

There they are, the 294 from the first report. Run it a year from now and you'll
get the same number.

### Change one digit

Do what the portal did. Open `stations-2026-12-01.tsv` in an editor, change 30 to
31 in the first station, save, and build:

```
[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:21 » SnapshotMismatch
snapshot stations-2026-12-01.tsv is not the one described:
expected sha256 b147854e…, but the file has 492868a0…
```

The message is broken into lines here, and the checksums are shortened. Two more
tests failed with the same refusal: everyone who needs this file.

The program didn't go on to count 295. It named the file and showed both checksums:
the one it expected and the one it got. Put 30 back. If the tests are still red,
the editor changed something else, most often the line endings or the last empty
line. You can't see an edit like that, but the checksum found it.

### Git edits bytes too

⚠️ Editors aren't the only ones that change line endings. On Linux a line ends with
one byte, `\n`, and on Windows the custom is two, `\r\n`. Git has a setting,
`core.autocrlf`, and the Pro Git book advises turning it on for Windows. With it,
git puts `\r\n` into text files when it downloads a repository. That's convenient
for code, but after this a snapshot is a different file. Here's its checksum in an
ordinary clone and in a clone with this setting:

```
b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2  stations-2026-12-01.tsv
9e016631cae93b9e8bee4cf37b821b185b28b028db357ae3a5f5a0be373ef0ac  stations-2026-12-01.tsv
```

Everything is green on your machine, while a colleague's build on Windows
won't start, and they haven't changed a thing. The fix is a `.gitattributes`
file in the root of the repository:

```
src/main/resources/source/* -text
```

`-text` means "this isn't text, leave the line endings alone." The rule travels with
the repository, so your colleague's personal settings don't get in its way. With it,
both clones have the same checksum, `b147854e…`.

### What the checksum doesn't see

The checksum guards the bytes, not the meaning. One day the source will reorder its
columns, you'll honestly take a new snapshot and write down the new checksum, and it
will match. That's why the parser checks the header too:

```java
if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
    throw new IllegalArgumentException(file + ": wrong header, expected " + HEADER);
}
```

It's trickier when the header is the same but a number doesn't mean what it seems to.
The GeoNames country gazetteer has an area column, and sometimes it holds a zero. The
zero means "no data." Read it as a number, and the country loses its land. In the
`hammerhall-data` factory this rule is written
[right where the file is read](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/src/main/java/io/hammerhall/data/wld/build/World.java#L206)
(the comments there are in Russian; here they're translated):

```java
// fragment: ga is the area from the GeoNames gazetteer, area is the area in our dataset
if (ga.signum() > 0) area = ga; // same as for population: 0 in the gazetteer means "no data"
```

You learn rules like this by reading the source's description and the data itself.
A snapshot helps here too: what you verified yesterday won't change tomorrow.

---

## Part 4. The source was corrected

### A new snapshot is a new file

When you need fresh data, you take the snapshot again:

1. download the data into a new file, with the new date in its name:
   `stations-2026-12-08.tsv`;
2. see what changed: run `diff` against the old file;
3. compute the checksum;
4. update `date`, `file`, and `sha256` in the description.

The old file is neither edited nor deleted. It can rebuild the old report on any day.

Build, and three tests will go red. Here's the last one:

```
[ERROR]   StationSourceTest.stationsComeFromTheSnapshot:25
expected: Station[id=1, name=Railway Square, lat=58.41262, lon=36.23518, docks=30]
 but was: Station[id=1, name=Railway Square, lat=58.41262, lon=36.23518, docks=31]
```

This time the checksum matched; now it's the data that disagrees. The tests hold the
old date, the old checksum, and the old 30 docks. Update them in the same commit:
that's how you confirm that you've seen the new numbers.

The commit shows everything: the new file, three lines of the description, and the
figures that changed because of it. On December 1 it was 294, on December 8 it became
295, and the repository's history answers the question "why."

### When the snapshot is big

Sixteen stations are easy to keep in git. A snapshot of several gigabytes doesn't go
into a repository: every copy of the repository would carry it around forever.

In `hammerhall-data`, a snapshot like that is kept as a separate release on GitHub.
You can attach files to a release, each up to 2 GiB. The name is made of the dataset
and the date, and the checksum is written
[in the dataset's passport](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/wld/dataset.properties#L23-L26),
the file that describes it
(more on the passport in [Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs)):

```
input.source.file=wld-source-20261123.zip
input.source.release=wld-source-20261123
…
input.source.sha256=c1dbea75bb4d06b11724ddb7e27135d3cf4667867a74e78fc99e635342babac9
```

A separate program downloads the sources, and it's run separately. The dataset's build
doesn't go to them: it takes the archive and checks the checksum. The [factory's
README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md#L30)
says it in one phrase in parentheses: "the sources change, the release doesn't."

⚠️ But there's a warning
[in the download settings](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/source.yml#L21-L22):
run it again under the same name, and the archive's checksum will be different. A name
with a date helps a person find the file. Only the checksum proves it's the right one.

### What it costs

* **A snapshot gets old.** The snapshot from December 1 doesn't know about a station
  that opened on December 5. That's why reports state the date: "stations as of
  December 1."
* **You have to update it yourself.** Nobody will remind you that the source has moved
  on. Then again, it won't catch you off guard.
* **A snapshot is already distribution.** Once a repository with someone else's file is
  public, you've given that data to other people. That's why the license is checked
  before the snapshot, and the author is credited next to it.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The report for December 1 first showed 294 docks, then 295. Did the portal make
   a mistake? Who should have kept the report from changing?
2. Why is a build that failed because of the network better than one that passed on
   corrected data?
3. What will be in the file if you download it without `-f` and the page doesn't exist?
4. The snapshot's checksum matched. What do you now know about the data, and what don't
   you know?
5. Why do we ask about the license before the checksum, and check the checksum before
   parsing the rows?
6. Your tests are green, but a colleague on Windows is told the snapshot isn't the one
   described. Where do you look, and what do you add to the repository?
7. The source sent new data. Which files change, and which one must not be touched?
8. The area column holds a zero. Which two meanings can it have, and where do you write
   down which one is right?

---

## What's next

The stations have been read and verified. Now they need a table in the database, a line
in the file, and an explanation for people, and the columns have to be the same
everywhere.
[Article 3, "One schema definition"](https://hammerhall.io/en/ledger/data/3-one-schema):
what happens when a column is added in one place out of three.

## Sources

* [Java 25: MessageDigest](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/MessageDigest.html):
  which checksums every Java can compute;
* [Java 25: Properties](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Properties.html):
  the file format and the encodings of the two `load` methods;
* [Git: gitattributes](https://git-scm.com/docs/gitattributes): what `text` and
  `-text` do;
* [Pro Git: configuring Git](https://git-scm.com/book/en/v2/Customizing-Git-Git-Configuration):
  the section on `core.autocrlf` and line endings;
* [GitHub: About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases):
  what a release is and how much fits into it.

---

## The full example, with imports

This is the `velo` sandbox after Article 2: only the new files. Put them at the paths in
their first lines. The files from Article 1 stay as they are.

A command creates the station snapshot; run it from the project root. The fields here are
separated by a vertical bar, and `tr` changes it to a tab: when you copy from a web page,
tabs often turn into spaces, and the checksum wouldn't match.

```bash
mkdir -p src/main/resources/source
tr '|' '\t' > src/main/resources/source/stations-2026-12-01.tsv <<'EOF'
id|name|lat|lon|docks
1|Railway Square|58.41262|36.23518|30
2|River Port|58.40517|36.24941|20
3|Alder Boulevard|58.41733|36.24102|16
4|Makers Square|58.41095|36.24476|24
5|Four Winds Park|58.42318|36.22655|18
6|Potters Street|58.40854|36.22907|12
7|University|58.42006|36.25313|26
8|North Market|58.42874|36.23842|14
9|Sosnovka Embankment|58.40236|36.23671|20
10|City Theater|58.41471|36.25089|12
11|Sunrise Stadium|58.42559|36.25977|22
12|Linden Avenue|58.41812|36.21934|10
13|Mill Bridge|58.40069|36.25536|12
14|Hospital Campus|58.43217|36.22281|16
15|Tech Park|58.43562|36.26214|28
16|South Quarter|58.39418|36.24203|14
EOF
```

The snapshot's description and the rule for git:

```properties
# src/main/resources/source/stations.snapshot
# A snapshot of an external input: the Olkhovsk bike share stations (the city and the portal are invented).
# The build reads the stations only from this file, and only if its sha256 matches the checksum below.
# A new snapshot is a new file with the date in its name and a new checksum here; the old file is not edited.
# The format is java.util.Properties, read as UTF-8.
name=Vélo Stations, Olkhovsk Open Data Portal
date=2026-12-01
origin=https://opendata.example.org/olkhovsk/bike-stations
license=CC-BY-4.0
file=stations-2026-12-01.tsv
sha256=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
```

`.gitattributes`:

```
# The input snapshot is bytes under a sha256 checksum: git must not change its line endings (core.autocrlf on Windows).
src/main/resources/source/* -text
```

The code:

```java
// src/main/java/example/velo/io/Hashes.java
package example.velo.io;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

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

    /** A fresh sha256 calculation: {@code MessageDigest} keeps state, so each calculation gets its own. */
    static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            // every JDK must have SHA-256 (javadoc of MessageDigest), so we never get here
            throw new IllegalStateException(e);
        }
    }
}
```

```java
// src/main/java/example/velo/snapshot/Snapshot.java
package example.velo.snapshot;

import example.velo.io.Hashes;
import example.velo.source.Input;
import example.velo.source.License;

import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.Properties;

/**
 * The description of an external input's snapshot: what it is, when and where taken, license, file, sha256.
 * It sits next to the file in resources ({@code source/stations.snapshot}, {@code source/stations-….tsv}).
 * The live address {@code origin} changes, the snapshot doesn't: the build reads only the intact snapshot.
 *
 * @param resource the path of the description in resources: the file is looked up from it
 * @param name     what it is and whose
 * @param date     when the snapshot was taken
 * @param origin   where it was taken from
 * @param license  the source's license
 * @param file     the name of the snapshot file next to the description
 * @param sha256   the checksum of the snapshot file
 */
public record Snapshot(String resource, String name, LocalDate date, String origin, License license,
                       String file, String sha256) {

    /** Reads a snapshot description from a resource, for example {@code "source/stations.snapshot"}. */
    public static Snapshot load(String resource) {
        Properties p = new Properties();
        // load(Reader) in UTF-8: load(InputStream) would read ISO-8859-1 and garble the é in name
        try (var reader = new InputStreamReader(open(resource), StandardCharsets.UTF_8)) {
            p.load(reader);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        return new Snapshot(resource, need(p, "name"), LocalDate.parse(need(p, "date")), need(p, "origin"),
                License.bySpdx(need(p, "license")), need(p, "file"), need(p, "sha256"));
    }

    /** The input for the license check (Article 1): what, where from, under which license. */
    public Input input() {
        return new Input(name, origin, license);
    }

    /** The bytes of the snapshot file, only if their sha256 matches the description. */
    public byte[] read() {
        // the file is in the same resource folder as the description
        String path = resource.substring(0, resource.lastIndexOf('/') + 1) + file;
        try (InputStream in = open(path)) {
            return verify(in.readAllBytes());
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** Returns the bytes if their sha256 matches the description; else {@link SnapshotMismatchException}. */
    public byte[] verify(byte[] data) {
        String actual = Hashes.sha256(data);
        if (!actual.equals(sha256)) throw new SnapshotMismatchException(file, sha256, actual);
        return data;
    }

    private static InputStream open(String resource) {
        InputStream in = Snapshot.class.getClassLoader().getResourceAsStream(resource);
        if (in == null) throw new IllegalArgumentException("no resource " + resource);
        return in;
    }

    private static String need(Properties p, String key) {
        String v = p.getProperty(key);
        if (v == null || v.isBlank()) throw new IllegalArgumentException("the snapshot has no " + key);
        return v.strip();
    }
}
```

```java
// src/main/java/example/velo/snapshot/SnapshotMismatchException.java
package example.velo.snapshot;

/** The snapshot file is not the one described: its sha256 differs from the one in the description. */
public final class SnapshotMismatchException extends RuntimeException {
    private final String expected;
    private final String actual;

    public SnapshotMismatchException(String file, String expected, String actual) {
        super("snapshot %s is not the one described: expected sha256 %s, but the file has %s"
                .formatted(file, expected, actual));
        this.expected = expected;
        this.actual = actual;
    }

    /** The checksum from the snapshot description. */
    public String expected() {
        return expected;
    }

    /** The checksum of the bytes that actually arrived. */
    public String actual() {
        return actual;
    }
}
```

```java
// src/main/java/example/velo/source/StationSource.java
package example.velo.source;

import example.velo.model.Station;
import example.velo.snapshot.Snapshot;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/**
 * The bike share stations, from the snapshot of the city's open data. There is no other way in: no address,
 * no network, only the verified snapshot. First the license (Article 1), then the checksum, then the rows.
 */
public final class StationSource {
    /** The description of the station snapshot, in resources. */
    public static final String SNAPSHOT = "source/stations.snapshot";
    /** The header of the snapshot file: the source's columns and their order. */
    static final String HEADER = "id\tname\tlat\tlon\tdocks";

    private StationSource() {
    }

    /** The stations from the snapshot {@link #SNAPSHOT}. */
    public static List<Station> stations() {
        return read(Snapshot.load(SNAPSHOT));
    }

    /** The stations from a snapshot: the input's license is checked, the file's sha256 matched. */
    public static List<Station> read(Snapshot snapshot) {
        new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());
        // read() returns bytes only if the checksum matched: there is no way to parse something unverified
        return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
    }

    /** Parses the snapshot text: the header is the source's, and every row has five fields. */
    static List<Station> parse(String file, String text) {
        List<String> lines = text.lines().toList();
        if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
            throw new IllegalArgumentException(file + ": wrong header, expected " + HEADER);
        }
        List<Station> out = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            // -1: keep empty fields at the end of a row, or we'd miss a lost field
            String[] f = lines.get(i).split("\t", -1);
            if (f.length != 5) {
                String where = file + ":" + (i + 1); // lines are counted from 1, as in an editor
                throw new IllegalArgumentException(where + ": fields " + f.length + ", expected 5");
            }
            out.add(new Station(Integer.parseInt(f[0]), f[1], Double.parseDouble(f[2]),
                    Double.parseDouble(f[3]), Integer.parseInt(f[4])));
        }
        return List.copyOf(out);
    }
}
```

Tests:

```java
// src/test/java/example/velo/snapshot/SnapshotTest.java
package example.velo.snapshot;

import example.velo.source.License;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class SnapshotTest {

    @Test
    void descriptionSaysWhatWhenAndFromWhere() {
        Snapshot s = Snapshot.load("source/stations.snapshot");

        assertThat(s.name()).startsWith("Vélo Stations"); // the é was read as UTF-8
        assertThat(s.date()).isEqualTo(LocalDate.of(2026, 12, 1));
        assertThat(s.license()).isEqualTo(License.CC_BY_4_0);
        assertThat(s.file()).contains(s.date().toString()); // the date is in the file name too
    }

    @Test
    void wholeFileIsReturned() {
        assertThat(Snapshot.load("source/stations.snapshot").read()).isNotEmpty();
    }

    /** The source corrected one rack: 30 docks became 31. One byte changed, and the build won't go on. */
    @Test
    void oneChangedByteIsRefused() {
        Snapshot s = Snapshot.load("source/stations.snapshot");
        byte[] data = s.read();
        // ISO-8859-1: one character is one byte, so the character's index is the byte's index
        int at = new String(data, StandardCharsets.ISO_8859_1).indexOf("\t30\n") + 2;
        data[at] = '1';

        assertThatThrownBy(() -> s.verify(data))
                .isInstanceOf(SnapshotMismatchException.class)
                .hasMessageStartingWith("snapshot stations-2026-12-01.tsv is not the one described")
                .hasMessageContaining("expected sha256 b147854e");
    }

    @Test
    void missingDescriptionIsAnError() {
        assertThatThrownBy(() -> Snapshot.load("source/tariffs.snapshot"))
                .hasMessage("no resource source/tariffs.snapshot");
    }
}
```

```java
// src/test/java/example/velo/source/StationSourceTest.java
package example.velo.source;

import example.velo.io.Hashes;
import example.velo.model.Station;
import example.velo.snapshot.Snapshot;
import example.velo.snapshot.SnapshotMismatchException;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class StationSourceTest {

    @Test
    void stationsComeFromTheSnapshot() {
        List<Station> stations = StationSource.stations();

        assertThat(stations).hasSize(16);
        assertThat(stations.getFirst())
                .isEqualTo(new Station(1, "Railway Square", 58.41262, 36.23518, 30));
        assertThat(stations).extracting(Station::id).doesNotHaveDuplicates();
    }

    /** The license is checked first: we never get to the file and its checksum. */
    @Test
    void licenseIsAskedBeforeTheFile() {
        Snapshot closed = with(License.CC_BY_NC_4_0, "0000");

        assertThatThrownBy(() -> StationSource.read(closed))
                .hasMessageContaining("forbids commercial use");
    }

    @Test
    void wrongSumStopsTheBuild() {
        assertThatThrownBy(() -> StationSource.read(with(License.CC_BY_4_0, "0000")))
                .isInstanceOf(SnapshotMismatchException.class);
    }

    /** The checksum matched, but the columns differ: a new snapshot was taken, the parser stayed the same. */
    @Test
    void otherColumnsAreRefused() {
        String swapped = "id\tname\tlon\tlat\tdocks\n1\tSunrise\t36.2\t58.4\t5\n";
        assertThatThrownBy(() -> StationSource.parse("new.tsv", swapped))
                .hasMessageStartingWith("new.tsv: wrong header");

        String shortLine = StationSource.HEADER + "\n1\tSunrise\t58.4\t36.2\n";
        assertThatThrownBy(() -> StationSource.parse("new.tsv", shortLine))
                .hasMessage("new.tsv:2: fields 4, expected 5");
    }

    @Test
    void sumIsPrintedLikeSha256sum() {
        // printf velo | sha256sum
        String sum = Hashes.sha256("velo".getBytes(StandardCharsets.UTF_8));

        assertThat(sum).startsWith("cd1e45e8b94d27b2").hasSize(64);
    }

    private static Snapshot with(License license, String sha256) {
        return new Snapshot("source/stations.snapshot", "Stations", LocalDate.of(2026, 12, 1),
                "https://opendata.example.org/x", license, "stations-2026-12-01.tsv", sha256);
    }
}
```
