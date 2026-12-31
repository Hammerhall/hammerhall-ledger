# Passport, inputs, and a dataset graph: how sha256 tells you someone else's data has changed

> "Make Your Own Database" · Article 11 · 25 min read
>
> **Who it's for.** Your database is built from other people's files, and one
> day the same code gave different numbers. To follow along, you'll need
> JDK 25, Maven, bash, and the `velo` sandbox after
> [Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt).
>
> **What's inside.** The dataset's passport, a file that bash, Python, and Java
> all read the same way. A check that won't start the build on the wrong
> input. And a dataset graph: what to rebuild when a neighbor has a new
> release.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why a dataset needs a passport

In the fall, weather was added to the bike share report. It came from the neighbors:
the dataset `weather-data-v1`, one file, a day and a temperature. In December the
report was built again, from the same code and the same `weather-data-v1`, and the
numbers came out different. June 1 used to be 18 degrees, and now it's 19.

The neighbors had found a mistake in their data, corrected it, and put the file back
in the same place. They made the data better. But the release name said nothing about
it, and the report was built from different data without anyone noticing.

There's no bike share in the `hammerhall-data` factory: it's an example for the
article. The weather is invented too. But the factory does have datasets built from
one another, and we'll get to them in Part 3.

`velo` is already protected from someone swapping the stations. In
[Article 2](https://hammerhall.io/en/ledger/data/2-source-snapshot) we put a sha256
checksum next to the snapshot, a string of 64 characters computed from all the bytes
of the file. Change one byte, and the checksum is different.

But it's tucked away deep inside, in the description of a single snapshot. And the
question "what was this dataset built from" comes from outside: from a person, from a
build script, from a neighbor who takes our data. The answer has to be in one place,
for all the inputs at once.

If you came for one answer, here it is. Put a small file in the root of the project,
the dataset's passport, and list in it every file you build from that came from
someone else. Write the checksum next to the name. And have the build start by
comparing the checksums.

🔑 A release name proves nothing, and a checksum does. That's why an input is written
down as a pair: where it came from, and what its checksum is.

---

## Part 1. The passport

### What's written in it

A **passport** is a small file in the root of the project that answers questions about
the dataset before a single program is run. In `velo` it's `dataset.properties`:

```properties
code=velo
title=Olkhovsk bike share
version=velo-data-v1
license=CC0-1.0
profiles=small medium full

# Inputs are someone else's data. The checksum covers the content: compress the file differently and it's
# the same input, change even one row and the build won't start.
inputs=stations
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
```

| key | which question it answers |
|---|---|
| `code`, `title` | what this dataset is |
| `version` | under what name it's released |
| `license` | what you may do with it |
| `profiles` | which sizes there are |
| `inputs` | what it's built from |

An input is someone else's file that the dataset takes ready-made (Article 1). There
can be many inputs, so `inputs` holds their names separated by spaces, and each one is
described in lines of its own, `input.<name>.…`.

Why aren't these constants in Java? To learn the version from a constant, you have to
build the project. A script that packs an archive has no use for that: one line is
enough for it. Take the six files from "The full example," put them into `velo` on top
of the old ones, build the project, and ask:

```bash
mvn verify
sed -n 's/^version=//p' dataset.properties
```

```
velo-data-v1
```

The `sed` command found the line that starts with `version=` and printed the rest of
it.

### One file, different answers

Everyone who writes Java knows the "key=value" format, and there's a ready-made class
for it, `Properties`. The trouble is that it's more forgiving than the others. Write a
few lines into a file, ask `Properties` and that same `sed`, and the answers will
disagree:

| line in the file | `Properties` | `sed` |
|---|---|---|
| `code=velo` | `velo` | `velo` |
| `code = velo` | `velo` | nothing |
| `code:velo` | `velo` | nothing |
| `code= velo` | `velo` | a space and `velo` |
| `path=C:\velo` | `C:velo` | `C:\velo` |
| `code=velo`, and `code=bike` below it | `bike` | both lines |

No program made a mistake. The documentation of `Properties` says just that: spaces
around the key don't count, a colon can be the separator too, and a backslash starts a
special character. But a build in Java and a script in bash would have called the same
dataset by different names, and neither would have complained.

The snapshot description from Article 2 is read by `Properties`, and it's in the right
place there: only Java opens that file. Everyone opens the passport.

⚠️ Don't read a file like this with the `source` command: it will execute it. On the
line `title=Olkhovsk bike share`, bash will decide that `bike` is a program it has to
run. Here's the first of its complaints:

```
dataset.properties: line 5: bike: command not found
```

Luckily, there's no such program.

### Strict parsing

The contract is simple: the passport may hold only what everyone will read the same
way. The new class `Passport` enforces it. Here's the middle of the parsing, for line
number `n`. The complete files are in "The full example" at the end. The `import`
lines are there too: the short snippets leave them out.

```java
int eq = line.indexOf('=');
String key = eq < 0 ? line : line.substring(0, eq);
String value = eq < 0 ? "" : line.substring(eq + 1);
…
boolean bad = eq < 0 || !KEY.matcher(key).matches()
        || !value.equals(value.strip()) || value.contains("\\");
if (bad) throw new IllegalArgumentException(FILE + ":" + n + ": not 'key=value': " + line);
if (values.putIfAbsent(key, value) != null) {
    throw new IllegalArgumentException(FILE + ":" + n + ": key " + key + " appears twice");
}
```

A key is lowercase Latin letters, digits, a dot, and an underscore. A value has no
spaces at the ends and no `\`. From the table above, the parser will accept only the
first line; for the others it will name the file and the line number. Put spaces
around the `=` of the version in the passport and start the build of the dataset:

```bash
java -cp target/classes example.velo.Main out small
```

```
Exception in thread "main" java.lang.IllegalArgumentException: dataset.properties:6: not 'key=value': version = velo-data-v1
```

Being strict is cheaper here than being lenient: you see the typo right away,
not after an archive has gone out with an empty name. Remove the spaces, and
let's go on.

The factory's passport works the same way. One and the same file is read there by
[a bash script](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/ci/passport.sh),
[a Python program](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/tools/graph.py),
and a Java test. There are more keys, but the rules are the same: no spaces around
`=`, no escaping, comments on their own line.

---

## Part 2. An input and its checksum

### Compare before the first row

The new class `InputFiles` goes through the inputs in the passport and checks each
file:

```java
for (Passport.Input in : passport.inputs()) {
    Path file = root.resolve(in.file());
    …
    boolean content = in.sha256Tsv() != null; // the content checksum or the file checksum
    String expected = content ? in.sha256Tsv() : in.sha256();
    …
    // for an uncompressed file, the content is the file itself
    boolean unzip = content && in.file().endsWith(".gz");
    String actual = unzip ? Hashes.sha256Tsv(file) : Hashes.sha256(file);
    if (!actual.equals(expected)) {
        throw new IllegalStateException("wrong input %s: passport %.16s…, file %.16s…"
                .formatted(in.name(), expected, actual));
    }
}
```

Where the ellipses are, there are two more refusals: the file is missing, or the
passport has no checksum written down. An input without a checksum is a refusal too,
not "we'll take your word for it."

In `Main`, this check comes first of all, before the generator:

```java
Passport passport = Passport.read(Path.of(Passport.FILE)); // we run from the project root
int inputs = InputFiles.check(Path.of(""), passport);      // the wrong input: the build won't start
System.out.println(passport.get("version") + ": inputs checked " + inputs);
```

```bash
java -cp target/classes example.velo.Main out small
```

```
velo-data-v1: inputs checked 1
planted: end before start — 10 (0.83 %), recorded twice — 6 (0.50 %)
…
```

Now change the first character of the checksum in the passport, `b147…` to `1147…`,
and run `Main` again:

```
Exception in thread "main" java.lang.IllegalStateException: wrong input stations: passport 1147854e0feeb390…, file b147854e0feeb390…
```

It never got as far as the generator: there's no "planted" line in the output. Put the
character back.

⚠️ Run `Main` from the root of the project: both the passport and the paths inside it
are looked up from the current folder.

### The weather is released again

Play the neighbor for a while and release the weather. The generator doesn't read it;
all we need is the check itself:

```bash
printf 'day\tt\n2026-06-01\t18\n' | gzip > target/weather.tsv.gz
gzip -dc target/weather.tsv.gz | sha256sum
```

```
33ae1212da0b9dfecc84bd4d8da086e61473db07958c878057f70e9e79feae26  -
```

Git Bash puts an asterisk before the dash; the checksum is the same.

Write the weather into the passport. Add a second name to `inputs`, and add three
lines about it to the end of the file:

```properties
inputs=stations weather
…
input.weather.release=weather-data-v1
input.weather.file=target/weather.tsv.gz
input.weather.sha256_tsv=33ae1212da0b9dfecc84bd4d8da086e61473db07958c878057f70e9e79feae26
```

Run `Main`. It will answer "inputs checked 2." Then the neighbor corrected the degrees
and put the file in the same place:

```bash
printf 'day\tt\n2026-06-01\t19\n' | gzip > target/weather.tsv.gz
java -cp target/classes example.velo.Main out small
```

```
Exception in thread "main" java.lang.IllegalStateException: wrong input weather: passport 33ae1212da0b9dfe…, file ec2e492f83fd58cc…
```

The release name, the file name, and even its length are the same, and the build has
stopped. Our code doesn't read the `release` line. It's there for people: it shows
that the name didn't change and was no help at all.

### The neighbor only recompressed the file

There's a harmless case too: the data is the same, but the file was compressed by a
different program. Bring back 18 degrees, but compress less, with `gzip -1`:

```bash
printf 'day\tt\n2026-06-01\t18\n' | gzip -1 > target/weather.tsv.gz
java -cp target/classes example.velo.Main out small
```

It's "inputs checked 2" again, though the file's bytes are different. Remember the two
checksums from [Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)?
The file checksum answers whether the file arrived whole, and the content checksum
answers whether it's the same data. The passport cares about the second one, which is
why the key is called `sha256_tsv`:

| key | what is counted | when it fits |
|---|---|---|
| `sha256_tsv` | the rows of the table after decompression | the input is a table, and it may be recompressed |
| `sha256` | the bytes of the file as they are | the input is an archive or a picture: there's no separate "content" |

The factory has the same rule. A neighbor dataset's release is compared by content,
and a snapshot of a source, usually a single archive, by the bytes of the file.

Put the passport back as it was: one name in `inputs` and not a line about the
weather.

### One checksum in two places

The stations' checksum is now written down twice: in the snapshot's description and in
the passport. Two copies of the same thing will drift apart one day unless something
holds them together. Here, a test does:

```java
Passport velo = Passport.read(Path.of(Passport.FILE));

assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(1);
assertThat(velo.inputs().getFirst().sha256Tsv())
        .isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
```

We could have left the checksum in the passport alone. But the snapshot is also read
without it, in the unit test for the stations, for example, and it needs protection
there too. We paid for that with a repeat and a test. When a new snapshot of the
source is taken, the checksum will change in two files, and the test won't let you
forget the second one.

---

## Part 3. Neighbors

### When the input is someone else's release

`velo` has one input, and even that is a file from its own project. It gets more
interesting when a dataset takes another dataset's release. Here's the input of `sto`,
the store from the factory:

```properties
inputs=airports
input.airports.file=airports.tsv.gz
input.airports.release=air-data-v1
input.airports.sha256_tsv=97cc510bc0c24e7eb14abf0c44b9f0cae875e4bcec66cf8cf46e2d0eca89aa10
```

These are three familiar keys from
[its passport](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/sto/dataset.properties).
The store takes a list of airports from the airline. Before the build, a script
downloads the file from the release, computes the checksum, and compares. If it
doesn't match, that's a refusal, and it means the same as ours (the factory's messages
are in Russian; here and below they're translated):

```bash
# fragment: tools/ci/inputs.sh
[ "$HAVE" = "$WANT" ] || fail "input $NAME ($FILE): $SUM $HAVE, passport $WANT — wrong file"
```

### The dataset graph

The airline has inputs of its own: countries and cities from the World dataset. And
the auction house takes its cities from the store. The passports add up to a
**graph**: dots, and arrows between them. Here a dot is a dataset, and an arrow leads
from an input to whatever is built from it:

```
wld ───▶ air ───▶ sto ───▶ auc
 │        │        │
 └────────┴────────┴─────▶ mov
```

These are the World, the airline, the store, the auction house, and the movie theater:
five of the ten datasets that were in the factory on December 8, 2026. The complete
picture is in the
[README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md)
at the same commit. A program draws it, and it draws from the passports. There's no
point in keeping a picture like that by hand: it will be out of date with the very
first new input.

The picture shows who waits for whom: you can't build the store before the airline, or
the movie theater before the store.

⚠️ There must be no cycle in the graph. If the auction house needs the store's cities,
and the store needs something from the auction house, each of them waits for the
other's checksum, and neither can be released first. The factory looks for a cycle
before it starts a build, and refuses.

### A neighbor has a new release

The airline has released its dataset again. What needs rebuilding? In the drawing,
that's the store, the auction house, and the movie theater. The complete picture has
twenty-five arrows, and you can't follow them by eye anymore. So the factory has a
program that answers with a list. Here's how it begins, taken at the same commit:

```bash
python3 -X utf8 -I tools/graph.py --after air
```

```
after the new release air-data-v1, in order; rebuild a dataset if its input's checksum changed (otherwise it and everything after it through it stay as they were):
  1. sto — input airports (airports.tsv.gz from air-data-v1)
  2. auc — input cities (cities.tsv.gz from sto-data-v1)
```

There are eight datasets out of ten on the whole list, and building them all again
takes hours. But the condition in the first line matters more than the list: "if its
input's checksum changed."

Suppose the airline corrected only its flights. The store takes the airports, and
their file is the same, with the same checksum. We leave the store alone, and the
auction house along with it: nothing will reach it through the store. The movie
theater does take flights from the airline, so it will have to be rebuilt.

You couldn't decide that without checksums. All you'd know is that the neighbor has a
new release, so you'd rebuild everyone. The checksum stops the wave where the data
hasn't really changed.

---

## Part 4. What the checksum won't tell you

### What exactly changed

A checksum says "different," and that's all. You can't tell from 64 characters whether
it was one degree or the whole table. To compare, you need the old file. That's why a
downloaded input is kept, not left to be downloaded again someday.

And you really can't count on someone else's storage. On GitHub, a file in a release
is replaced with a single command: `gh release upload` has the `--clobber` flag, which
deletes the old file and puts a new one under the same name. The author can forbid
this and make the releases immutable. But that's for the author to decide, not for
you.

### Whether the data is any good

You wrote down the first checksum yourself when you downloaded the file. If it already
had a mistake in it, the checksum faithfully guards the mistake. It proves that the
file hasn't changed since that day, and nothing more. Whether it was good on that day
is checked by rules: by parsing the snapshot (Article 2) and by invariants
([Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt)).

### Whether to take the new one

The build has stopped. The quickest thing is to compute the new file's checksum and
write it into the passport, and everything is green. In the end that's what people do,
but there are three questions first:

1. What changed? Unpack the old file and the new one and compare them with `diff`.
2. Do we need it? If not, stay with the old file: you have it.
3. What will happen to our dataset? A different input means different data. Leave it
   under the old name, and you become the neighbor this article began with.

After that, change the checksum. In the commit it's one line, and a year from now it
will show when you moved on and to what.

Giving new data a new name isn't free, and the factory itself hasn't stuck to
this advice. It has re-released its own `…-data-v1` datasets in place; you can
see that from its tags. The price is new checksums in the passports of
everyone who took the previous release.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The report's code and the name `weather-data-v1` are the same, but the numbers are
   different. How did that happen, and what should have been written down in the fall?
2. Why does the dataset's version live in a file and not in a constant?
3. What will `Properties` and `sed` answer to the line `code = velo`? Why is it
   dangerous that neither will complain?
4. A neighbor recompressed the file, and the rows are the same. What will the build
   say with `sha256_tsv`, and what with `sha256`?
5. Why do you need a test that compares the passport with the snapshot's description?
6. Why can't a dataset graph have a cycle?
7. The airline has a new release, but the airports file is the same. Do you rebuild
   the store and the auction house?
8. The checksum matched. Does that mean the data is right?

---

## What's next

[Article 12, "Releases"](https://hammerhall.io/en/ledger/data/12-release): the
dataset has been checked, and the inputs are written down. What's left is to
publish it so that nothing gets lost on the way and the biggest file fits
within the site's limit.

## Sources

* [Java 25: Properties](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Properties.html):
  how spaces, a colon, and a backslash are read, in the section on `load(Reader)`;
* [GitHub CLI: gh release upload](https://cli.github.com/manual/gh_release_upload):
  the `--clobber` flag;
* [GitHub: Immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases):
  what can't be changed in an immutable release.

---

## The full example, with imports

This is the `velo` sandbox after Article 11. There are five new files: the passport,
`Passport`, `InputFiles`, and a test for each class. Replace `Main` completely;
everything else stays as it was after Article 10.

The passport is in the root of the project, next to `pom.xml`.
`dataset.properties`:

```properties
# The dataset's passport: what it is, under which license, which sizes there are, and what it needs as input.
# The format is key=value: no spaces around "=", comments on their own line.
# Then bash, Python, and Java all read the file the same way.
code=velo
title=Olkhovsk bike share
version=velo-data-v1
license=CC0-1.0
profiles=small medium full

# Inputs are someone else's data. The checksum covers the content: compress the file differently and it's
# the same input, change even one row and the build won't start.
inputs=stations
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
```

Parsing the passport, and the list of inputs:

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
 * The dataset's passport, the file {@code dataset.properties}: which dataset, version, license, profiles, and
 * inputs. The lines are key=value, with no spaces around "=" and no escaping; "#" starts a comment. That way
 * bash, Python, and Java read the passport the same way.
 */
public record Passport(Map<String, String> values) {
    /** The name of the passport file in the project root. */
    public static final String FILE = "dataset.properties";

    // a key is lowercase Latin letters, digits, "_" and ".": "code = velo" with a space won't get through
    private static final Pattern KEY = Pattern.compile("[a-z][a-z0-9_.]*");

    /** An input: name, file, reference checksum: {@code sha256_tsv} (content) or {@code sha256} (file). */
    public record Input(String name, String file, String sha256Tsv, String sha256) {
    }

    public Passport {
        // the keys are in file order: messages and printouts are easier to read that way
        values = Collections.unmodifiableMap(new LinkedHashMap<>(values));
    }

    /** Reads a passport from a file (UTF-8). */
    public static Passport read(Path file) throws IOException {
        return parse(Files.readAllLines(file, StandardCharsets.UTF_8));
    }

    /** Parses the passport's lines; a malformed line or a repeated key is an exception with a line number. */
    public static Passport parse(List<String> lines) {
        Map<String, String> values = new LinkedHashMap<>();
        for (int n = 1; n <= lines.size(); n++) {
            String line = lines.get(n - 1);
            if (line.isBlank() || line.strip().startsWith("#")) continue; // empty or a comment
            int eq = line.indexOf('=');
            String key = eq < 0 ? line : line.substring(0, eq);
            String value = eq < 0 ? "" : line.substring(eq + 1);
            // bash keeps a space before the value, Properties eats it: they would disagree; "\" is escaping
            boolean bad = eq < 0 || !KEY.matcher(key).matches()
                    || !value.equals(value.strip()) || value.contains("\\");
            if (bad) throw new IllegalArgumentException(FILE + ":" + n + ": not 'key=value': " + line);
            if (values.putIfAbsent(key, value) != null) {
                throw new IllegalArgumentException(FILE + ":" + n + ": key " + key + " appears twice");
            }
        }
        return new Passport(values);
    }

    /** The value of a key; no key is an exception: the passport is incomplete. */
    public String get(String key) {
        String v = values.get(key);
        if (v == null) throw new IllegalArgumentException(FILE + ": no key " + key);
        return v;
    }

    /** A space-separated value as a list: {@code profiles=small medium full}; no key gives an empty list. */
    public List<String> list(String key) {
        String v = values.getOrDefault(key, "");
        return v.isEmpty() ? List.of() : List.of(v.split(" +"));
    }

    /** The inputs from {@code inputs=…}, each with its own {@code input.<name>.*}. */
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

Checking the inputs against the passport:

```java
// src/main/java/example/velo/passport/InputFiles.java
package example.velo.passport;

import example.velo.io.Hashes;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * Checks the inputs before the build: is the file there, and is it the one in the passport. Someone else's
 * dataset may have been released again under the same name: the name won't tell you, the checksum will.
 */
public final class InputFiles {
    private InputFiles() {
    }

    /** Checks all inputs of the passport; paths start from {@code root}. Returns how many were checked. */
    public static int check(Path root, Passport passport) throws IOException {
        for (Passport.Input in : passport.inputs()) {
            Path file = root.resolve(in.file());
            if (!Files.isRegularFile(file)) {
                throw new IllegalStateException("input " + in.name() + ": no file " + in.file());
            }
            boolean content = in.sha256Tsv() != null; // the content checksum or the file checksum
            String expected = content ? in.sha256Tsv() : in.sha256();
            if (expected == null) {
                throw new IllegalStateException("input " + in.name() + ": the passport has no checksum");
            }
            // for an uncompressed file, the content is the file itself
            boolean unzip = content && in.file().endsWith(".gz");
            String actual = unzip ? Hashes.sha256Tsv(file) : Hashes.sha256(file);
            if (!actual.equals(expected)) {
                throw new IllegalStateException("wrong input %s: passport %.16s…, file %.16s…"
                        .formatted(in.name(), expected, actual));
            }
        }
        return passport.inputs().size();
    }
}
```

`Main` has three new lines, about the passport and the inputs:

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

/** Builds the dataset: {@code java -cp target/classes example.velo.Main FOLDER [small|medium|full]}. */
public final class Main {
    /** The starting number of the randomness. Change it, and a different dataset comes out. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("usage: java -cp target/classes example.velo.Main FOLDER [small|medium|full]");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        Passport passport = Passport.read(Path.of(Passport.FILE)); // we run from the project root
        int inputs = InputFiles.check(Path.of(""), passport);      // the wrong input: the build won't start
        System.out.println(passport.get("version") + ": inputs checked " + inputs);
        // no profile named: we take the small one, it builds in a second
        Profile profile = args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL;
        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("planted: " + invariants.report());
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("references checked %d, ids took %d bytes%n", refs.checked(), refs.bytes());
    }

    /** Check the table first, then write it: a dataset with a broken reference never gets to disk. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d rows  content %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

The passport test goes through the lines where the readers would disagree:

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
                "# passport",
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
        assertThatThrownBy(() -> Passport.parse(List.of("# heading", line)))
                .hasMessageContaining("dataset.properties:2");
    }

    @Test
    void rejectsKeyTwice() {
        assertThatThrownBy(() -> Passport.parse(List.of("code=velo", "code=bike")))
                .hasMessageContaining("appears twice");
    }

    @Test
    void missingKeyIsAnError() {
        assertThatThrownBy(() -> Passport.parse(List.of("code=velo")).get("version"))
                .hasMessageContaining("no key version");
    }
}
```

The inputs test releases the weather itself, releases it again, and recompresses it:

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

/** The input is a neighbor dataset: the Olkhovsk weather, release {@code weather-data-v1}. */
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

    /** The neighbor was released again under the same name: it was 18 degrees, now it's 19. */
    @Test
    void releaseReplacedInPlaceIsNoticed() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        write(WEATHER.replace("18", "19"), Deflater.DEFAULT_COMPRESSION);

        assertThatThrownBy(() -> InputFiles.check(dir, p))
                .hasMessageStartingWith("wrong input weather: passport");
    }

    /** The same data, compressed differently: the content checksum won't notice, the file checksum will. */
    @Test
    void contentSumSurvivesRecompression() throws IOException {
        Passport byContent = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        Passport byFile = passport("input.weather.sha256=" + Hashes.sha256(file));
        write(WEATHER, Deflater.NO_COMPRESSION);

        assertThat(InputFiles.check(dir, byContent)).isEqualTo(1);
        assertThatThrownBy(() -> InputFiles.check(dir, byFile)).hasMessageStartingWith("wrong input weather");
    }

    @Test
    void inputWithoutSumOrFileIsRefused() throws IOException {
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("input weather: the passport has no checksum");
        Files.delete(file);
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("input weather: no file weather.tsv.gz");
    }

    /** The passport of velo itself: the input is in place, its checksum as in the snapshot description. */
    @Test
    void ownPassportMatchesTheSnapshot() throws IOException {
        Passport velo = Passport.read(Path.of(Passport.FILE));

        assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(1);
        assertThat(velo.inputs().getFirst().sha256Tsv())
                .isEqualTo(Snapshot.load(StationSource.SNAPSHOT).sha256());
    }
}
```
