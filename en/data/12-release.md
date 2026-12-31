# Releases: how to split a file over 2 GiB for GitHub Releases and put it back together

> "Make Your Own Database" · Article 12 · 30 min read
>
> **Who it's for.** Your dataset is ready, but the site you publish on won't
> take the file with the big table. Or you have the folder and aren't sure what
> to put next to the tables. To follow along, you'll need JDK 25, Maven, and the
> `velo` sandbox after
> [Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs).
>
> **What's inside.** Where to publish large files, and how much fits there.
> Why you split the file and not the table, and how to join the parts again.
> And the manifest: a packing list that tells whoever downloads the release
> whether everything arrived.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why split a file

The banks dataset in `hammerhall-data` has a table of ledger entries with 144 million
rows. Compressed, it weighs 2.85 GB. And GitHub, where people download the dataset,
takes files under 2 GiB, which is about 2.15 GB. The program that writes the dataset has
finished, the checks are green, and the table still can't be handed over.

Throwing out some of the rows won't work. The balance of an account is the sum of its
entries, and without any one of them it no longer adds up. That leaves splitting.

If you came for one answer, here it is. You need three commands: the person handing the
file over runs the first, and the person who downloaded it runs the other two.

```bash
split -b 1900M -a 3 --numeric-suffixes=1 big.tsv.gz big.tsv.gz.    # parts .001, .002, …
cat big.tsv.gz.??? > big.tsv.gz                                    # put them back together
sha256sum big.tsv.gz                                               # compare with the whole file's checksum
```

The last command prints the file checksum, a string that changes when any byte changes
([Article 2](https://hammerhall.io/en/ledger/data/2-source-snapshot)). The person who
downloaded the file also has to know what it should be. That's why a packing list goes
next to the files.

From here on we'll walk the whole way with `velo`, a data generator for an invented bike
share in the city of Olkhovsk. There's no bike share in `hammerhall-data`: it's an
example for the article. Right now `velo` puts four tables into a folder: stations,
bikes, riders, and rides. Each one is text with tabs between the columns, compressed
with `gzip`, which is where `.tsv.gz` comes from. A folder like that doesn't tell you
which version it is or whether everything is there. By the end of the article it will be
a release, a folder you can hand to other people without blushing (Article 1).

The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. Where to put a large file

### Why not next to the code

The first thing that comes to mind is to commit the folder to the repository. GitHub
will warn you about a file over 50 MiB, and it won't take one over 100 MiB at all.

A small file doesn't belong there either. Git keeps every version. Fix the generator ten
times, and the history holds ten datasets, all of which an ordinary `git clone`
downloads along with the code. And a person needs only one.

### GitHub Releases

**GitHub Releases** is the section of a repository where finished files are
attached to a version of the code. They're stored apart from the history, and
`git clone` doesn't download them. There's nothing to install: the section is
already on the repository's page. A release is attached to a **tag**, a name
for one commit. The tag shows which code built the files.

The limits are named on the documentation page "About releases":

* up to 1000 files in one release;
* each file under 2 GiB;
* no limit on the total size.

⚠️ The page next door, "About large files on GitHub," says something else. According to
it, a release file has to be smaller than the Git LFS limit on your plan. Git LFS is
GitHub's separate storage for large files. Its limit is 2 GB on the Free and Pro plans,
4 GB on Team, and 5 GB on Enterprise Cloud. GitHub doesn't say which of the two pages is
more accurate. Stick to the smaller number, 2 GB.

When you read numbers like these, look for the letter "i." A gibibyte is counted in
powers of 1024, and a gigabyte in powers of 1000:

```
2 GiB    = 2 × 1024 × 1024 × 1024 = 2,147,483,648 bytes
2 GB     = 2 × 1000 × 1000 × 1000 = 2,000,000,000 bytes
1900 MiB = 1900 × 1024 × 1024     = 1,992,294,400 bytes
```

In `hammerhall-data`, files are split at 1900 MiB. A part like that satisfies both
pages, however you read them.

---

## Part 2. Split the file, not the table

### Why not by rows

Another way suggests itself: put the first hundred million rows into one file and the
rest into a second one. Each piece is still a table, and you can open it on its own.
Let's compare:

| what happens | splitting the table by rows | splitting the file by bytes |
|---|---|---|
| a piece without the others | can be read | can't be read |
| the header with the column names | only in the first file | one, as before |
| content checksum | each piece has its own | one for the table |
| the site changed its limit | different pieces and different checksums | only the list of parts is different |

The trouble with the header is a quiet one. A program that expects it in the first line
will take a ride for the header in the second piece, and throw that ride away. You could
repeat the header in every file. Then it will turn up once more in the joined table,
right in the middle.

The last two rows matter more. The content checksum is computed from the uncompressed
text, and it answers the question of whether this is the same data
([Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)). It was the site
that changed its limit; nothing changed in the table. Yet the checksums of the pieces
will say that the data is different.

🔑 Split the file, not the table. The limit is the site's business, and the data
shouldn't know about it.

### A piece of bytes

In `velo`, this is the job of the `Parts` class. Its `split` method works out how many
parts it needs and copies the bytes in order:

```java
long count = (size + limit - 1) / limit; // division that rounds up
…
    for (int n = 1; n <= count; n++) {
        Path p = part(file, n);
        long left = Math.min(limit, size - (n - 1) * limit); // the last part is whatever remains
        …
```

The method doesn't look at what's inside the file: it cuts compressed bytes, not rows.
It leaves a file within the limit alone, and it deletes a large one after splitting it.
Otherwise the release would hold both the whole file and its parts, and someone would
download all of it.

The limit in `velo` is 16 KiB. It's small on purpose, so that even the small
dataset gets split into parts.

### Three digits in the name

```java
return file.resolveSibling(file.getFileName() + "." + String.format(Locale.ROOT, "%03d", n));
```

`ride.tsv.gz` turns into `ride.tsv.gz.001` and `ride.tsv.gz.002`. The leading zeros are
there to keep the order. In `cat ride.tsv.gz.*`, bash replaces the asterisk with file
names in alphabetical order. Here are twelve parts without the zeros:

```
ride.tsv.gz.1 ride.tsv.gz.10 ride.tsv.gz.11 ride.tsv.gz.12 ride.tsv.gz.2 ride.tsv.gz.3 …
```

The tenth part went right after the first, and what you get from joining them is a
different file. While there are nine parts, everything matches. The mistake waits for a
big dataset. With three digits, the order of the names and the order of the parts are
the same thing.

Three digits are enough for 999 parts; beyond that, `Parts.split` refuses to split.
GitHub itself won't take more than a thousand files in one release either. And
`Locale.ROOT` asks for ordinary digits on any machine: with an Egyptian locale, the same
line gives "٠٠١".

### Try it yourself

Take the files from "The full example," six new ones and two changed ones, and put them
into `velo` on top of the old ones. On Windows, run the commands in Git Bash. If you see
gibberish instead of `—` and `…`, add two flags right after `java`,
`-Dstdout.encoding=UTF-8 -Dstderr.encoding=UTF-8`: the second one is for exceptions.
Delete the old `out` folder: the build writes only into an empty one.

```bash
mvn verify
java -cp target/classes example.velo.Main out small
```

```
velo-data-v1: inputs checked 1
planted: end before start — 10 (0.83 %), recorded twice — 6 (0.50 %)
station.tsv.gz       16 rows, parts 0, content b147854e0feeb390…
bike.tsv.gz         200 rows, parts 0, content 593334be3915ef9c…
rider.tsv.gz         69 rows, parts 0, content 1c64dd1178bf692c…
ride.tsv.gz        1209 rows, parts 2, content 31be23ec3a39c546…
references checked 5036
```

The word `small` is the small size of the dataset
([Article 9](https://hammerhall.io/en/ledger/data/9-three-sizes)). The "planted" line is
about the deliberate errors in the rides
([Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt)).

Only the rides were split: the other three files are smaller than 16 KiB. Join the parts
and compare the checksum with the packing list, the `manifest.json` file in the same
folder:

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

The `cat` command prints files one after another. The `.???` in the name is a **glob**:
each `?` stands for any one character. Your checksum may be different from this one: the
compressed bytes depend on the library that compressed them. But the checksum of the
joined file has to match the one in your own packing list. If Git Bash prints an
asterisk, it isn't part of the checksum.

⚠️ The glob `ride.tsv.gz.0*` would work here too, and it would let you down on the full
dataset. There are more than a hundred parts there, only 99 of them start with a zero,
and the file will come out shorter. Write `.???`.

⚠️ In PowerShell on Windows, `cat` is a different command: it reads text, not bytes. In
the ordinary command prompt, `copy /b ride.tsv.gz.001 + ride.tsv.gz.002 ride.tsv.gz`
joins the parts. Without `/b`, the `copy` command treats the files as text and stops at
the first byte 26, and a compressed file is almost sure to have one.

### What's inside a single part

Try reading the parts one at a time:

```bash
gzip -dc < out/ride.tsv.gz.001 | tail -n 2
```

```
gzip: stdin: unexpected end of file
771	99	21	12	14	2026-07-30T04:14:52Z	2026-07-30T04:38:48Z	205.78
772	107	3
```

Out of 1209 rides, the first part gave back 771, and ride 772 broke off at the rider's
id. The second part is worse:

```bash
gzip -dc < out/ride.tsv.gz.002
```

```
gzip: stdin: not in gzip format
```

The mark that `gzip` recognizes its files by stands at the beginning, and it stayed in
the first part. So you can't read a single row from the second.

This is the price. Lose one part, and you've lost the table. You also need twice the
disk space, for the parts and for the whole file. Reading on the fly takes care of that
second problem: `cat out/ride.tsv.gz.??? | gzip -dc`. In Java, `Parts.open` does the
same: it returns one stream that reads the parts in turn.

### A different limit, the same dataset

Let's check the promise from the table. In `Parts`, change the limit from `16 * 1024` to
`8 * 1024`, build the release into another folder, and compare the packing lists:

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

Now there are four parts, and that's the only thing in the packing list that changed.
The number of rows, the size of the whole file, and both checksums are the same. Put the
limit back and build: `mvn -q compile`.

---

## Part 3. The manifest: a release's packing list

### What's in it

A **manifest** is a file that lists everything that was handed over: which dataset this
is, which files it has, and what their checksums are. Cargo travels with a list like
that. The person receiving it checks the boxes against the list and sees what's missing.

In `velo`, the build itself writes the manifest, into the file `manifest.json`. **JSON**
is a text format made of "name: value" pairs, and programs in any language can read it.
Here it is without the first three tables:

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

* The top lines say which dataset this is: the version, the size, and the `seed`, the
  starting number of the randomness
  ([Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness)).
* `sha256` is the file checksum, and `sha256_tsv` is the content checksum. Both belong
  to the whole file, not to the parts. Join them, compare once, and you know that every
  part is there and the order is right.
* That has a price too. The checksum won't say which of the parts is damaged, so you'll
  have to download both again.

There's no build date in the manifest, and that's deliberate. With one, two runs of the
same program would give different files, and the `twoBuildsGiveTheSameRelease` test
would go red. It builds the release twice and requires the same bytes in every file.
It's for tests like this that the build in `Main` was moved into a method of its own,
`build`.

The `Manifest` class puts the JSON text together itself: a dozen fields aren't worth a
library. ⚠️ There's only one hard spot here, a quotation mark inside a value. JSON wants
a backslash in front of it. Forget that, and the file stops being readable at the very
first title with quotation marks. That's what the `quote` method and the
`quotesWhatJsonNeeds` test are for.

### The manifest is written last

```java
for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));   // LICENSE, SOURCE.md
Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
        List.copyOf(files));
m.write(dir);                                                                        // the last write
```

Let's break the build right before the end. Hide `SOURCE.md`, the dataset's description,
and build the release into a new folder:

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

All the tables are in place, and the folder looks finished. But there's no
`manifest.json` in it. That's how anyone can recognize an unfinished release, even
without knowing what went wrong. Write the manifest first, and an unfinished folder
would look complete.

### The folder has to be empty

Run the build into `out` once more:

```bash
java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalStateException: folder not empty: out
```

Overwriting the files seems more convenient. But imagine that the last release was in
three parts and the new one is in two. The first two get overwritten, and the third one
is left over from last time. The `.???` glob will pick it up too.

We checked what happens next. `gzip` unpacks a file like that, gives back all the rows,
and only warns about garbage at the end. But the checksum won't match. The person who
downloaded it will blame the network and start the download over.

The program won't clean the folder on its own either. One day someone will pass it the
wrong path, and it will erase someone else's files. A refusal is cheaper.

### How `hammerhall-data` does it

There, the splitting is done not by Java but by
[a build step on GitHub](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L407-L424).
The most important thing in it is that it checks itself (the message there is in
Russian; here it's translated):

```bash
# fragment: hammerhall-data, .github/workflows/data.yml
split -n "$n" -a 3 --numeric-suffixes=1 "$f" "$f."
want=$(sha256sum < "$f" | cut -d' ' -f1)
have=$(cat "$f".[0-9][0-9][0-9] | sha256sum | cut -d' ' -f1)
[ "$want" = "$have" ] || { echo "::error::$f: the parts don't join into the same file"; exit 1; }
```

The parts are joined before anything is published. If the checksum doesn't match,
there's no release. The table of ledger entries from the beginning of the article is
stored there in two parts.

There's a difference too. In that factory, files are split after the manifest has been
written, so the parts aren't in it. The release notes tell you about them, along with
the command that joins them. In `velo`, the parts are named in the manifest, and a
program will find a missing one.

### Publish it

Build the full dataset and create a tag. Delete the `out-full` folder left
from Article 9 first. The release is created by `gh`, GitHub's program for the
terminal:

```bash
java -cp target/classes example.velo.Main out-full full
git tag velo-data-v1
git push origin velo-data-v1
gh release create velo-data-v1 out-full/* --verify-tag --draft \
    --title velo-data-v1 --notes-file release/SOURCE.md
```

We didn't run the last two commands for this article: they need a repository
of your own on GitHub. The flags come from the `gh` help. `--draft` creates
a draft: look through the list of files yourself, and then publish it.
`--verify-tag` stops the command if there's no such tag on GitHub. Without it,
`gh` will create the tag itself, on the latest commit of the main branch.

For us, the rides of the full `velo` came to 135 parts, and with a different build of
Java, to 136: it compresses differently. The limit here is small on purpose. In a
dataset of your own, set it to 1900 MiB, and there will hardly ever be any parts.

🔴 Once it's published, people will download it. You can take a release off the page, but
not off other people's disks. So before you publish, open `SOURCE.md` and `LICENSE` and
make sure there's nothing extra in the folder. `SOURCE.md` warns about the deliberate
errors in one line. The release texts name neither the kinds nor the numbers, and the
`plantedSharesStayOutOfTheRelease` test keeps it that way.

If you find a mistake after publishing, release `velo-data-v2` instead of changing files
under the old name.
[Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs) explained why,
and what doing the opposite costs.

💡 GitHub can forbid a swap like that. You turn on immutable releases in the repository's
settings, and after publication nobody can add, replace, or delete a file.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. Why doesn't a dataset file go into the repository next to the code, even if it's
   small?
2. A file weighs 2,100,000,000 bytes. Will it fit into a GitHub release according to the
   "About releases" page? And according to the "About large files" page, on the free
   plan?
3. A table was split by rows into three files, and the first one has the header. What
   will a program lose if it expects a header in every file?
4. The parts were named `.1`, `.2`… `.15`. Why did everything match on the small dataset
   and not on the big one?
5. The part limit was cut in half. What will change in the manifest, and what will stay?
6. The build crashed halfway. How will the person who gets the folder know?
7. An extra part from the last release was left in the folder. `gzip` unpacked the file.
   Why is it still trouble?

---

## What's next

[Article 13, "Checks after the download"](https://hammerhall.io/en/ledger/data/13-check-after-download):
the manifest is in the same folder as the tables. Whoever replaces the tables will
replace the manifest too, and everything will still match. How to tell that this is the
real release, and how to load it into your own database.

## Sources

* [GitHub: About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases):
  what a release is, and the limits per file;
* [GitHub: About large files on GitHub](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github):
  the limits for files in a repository, and the second version of the limit for
  releases;
* [GitHub CLI: gh release create](https://cli.github.com/manual/gh_release_create): all
  the flags of the command that publishes a release;
* [Microsoft: copy](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/copy):
  how to join files on Windows, and what `/b` is for;
* [hammerhall-data: README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md):
  what a real release consists of, and the commands for the person who downloaded it.

---

## The full example, with imports

This is the `velo` sandbox after Article 12. You need JDK 25 and Maven, and for the
commands, `cat`, `gzip`, and `sha256sum`: Linux and Git Bash already have them. The
other files come from
[Articles 1–11](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they
are. There are six new files; replace `Main.java` completely.

In `release/SOURCE.md`, add a section named `## Careful` before "Attribution." It tells
whoever downloads the dataset that the errors in the data are no accident:

```
The rides contain deliberate errors: real data is never clean. Which ones and how many, we don't say:
finding them is up to you.
```

The packing list, the splitting, and the build of the folder:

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
 * The release's {@code manifest.json}: which dataset it is and which files it has. We write JSON by hand:
 * a dozen fields don't need a library. Field order and indents are constant, and there is no build time: two
 * runs give the same file, down to the byte.
 */
public record Manifest(String dataset, String version, String profile, long seed, List<TableFile> files) {
    /** The name of the manifest file in the release folder. */
    public static final String FILE = "manifest.json";

    /**
     * A table file: data rows (without the header), bytes and sha256 of the {@code .tsv.gz}, sha256 of the
     * uncompressed TSV, and parts if it is split ({@link Parts}); checksums and bytes are the whole file's.
     */
    public record TableFile(String name, String table, long rows, long bytes, String sha256, String sha256Tsv,
                            List<String> parts) {
    }

    /** The manifest text: one field per line, with a line break at the end. */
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

    /** Writes {@code manifest.json} into the release folder (UTF-8). */
    public Path write(Path dir) throws IOException {
        return Files.writeString(dir.resolve(FILE), toJson(), StandardCharsets.UTF_8);
    }

    /** A JSON object: each field on its own line, indented two spaces deeper than the braces. */
    private static String object(String indent, List<String> fields) {
        String sep = ",\n" + indent + "  ";
        return indent + "{\n" + indent + "  " + String.join(sep, fields) + "\n" + indent + "}";
    }

    /** An array of JSON strings on one line: {@code ["a", "b"]}. */
    private static String array(List<String> items) {
        List<String> quoted = new ArrayList<>();
        for (String s : items) quoted.add(quote(s));
        return "[" + String.join(", ", quoted) + "]";
    }

    /** A JSON string: a backslash before '"' and '\', control characters as numeric codes. */
    static String quote(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            if (c == '"' || c == '\\') sb.append('\\').append(c);
            // line breaks, tabs, and other control characters
            else if (c < 0x20) sb.append(String.format(Locale.ROOT, "\\u%04x", (int) c));
            else sb.append(c); // letters beyond ASCII go as they are: JSON is UTF-8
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
 * A large release file in parts {@code <file>.001}, {@code <file>.002}, …: chunks of bytes, in order.
 * Joined, the parts give the same file (the same sha256); the table doesn't change, only the way the file is
 * stored in the release. The real limit is the platform's: GitHub, for example, takes files under 2 GiB.
 */
public final class Parts {
    /** The part limit is 16 KiB, small on purpose: so that parts show up in {@code small} already. */
    public static final long DEFAULT_LIMIT = 16 * 1024;

    private Parts() {
    }

    /** The name of part number {@code n}: {@code ride.tsv.gz} → {@code ride.tsv.gz.001}. */
    public static Path part(Path file, int n) {
        return file.resolveSibling(file.getFileName() + "." + String.format(Locale.ROOT, "%03d", n));
    }

    /**
     * Replaces a file larger than {@code limit} bytes with parts of at most {@code limit}, returned in order;
     * a file within the limit stays as it is, and the list is empty.
     */
    public static List<Path> split(Path file, long limit) throws IOException {
        long size = Files.size(file);
        if (size <= limit) return List.of();
        long count = (size + limit - 1) / limit; // division that rounds up
        if (count > 999) throw new IllegalArgumentException(file + ": parts " + count + " — more than 999");
        List<Path> parts = new ArrayList<>();
        byte[] buf = new byte[8192];
        try (InputStream in = Files.newInputStream(file)) {
            for (int n = 1; n <= count; n++) {
                Path p = part(file, n);
                long left = Math.min(limit, size - (n - 1) * limit); // the last part is whatever remains
                try (OutputStream out = Files.newOutputStream(p)) {
                    while (left > 0) {
                        int got = in.read(buf, 0, (int) Math.min(buf.length, left));
                        if (got < 0) throw new IOException(file + ": the file got shorter while being split");
                        out.write(buf, 0, got);
                        left -= got;
                    }
                }
                parts.add(p);
            }
        }
        Files.delete(file); // only the parts stay in the release
        return parts;
    }

    /** A file's parts in order: {@code .001}, {@code .002}, …; none: an empty list, a gap: an error. */
    public static List<Path> find(Path file) throws IOException {
        String prefix = file.getFileName() + ".";
        List<Path> parts = new ArrayList<>();
        try (Stream<Path> s = Files.list(file.toAbsolutePath().getParent())) {
            s.map(p -> p.getFileName().toString())
                    .filter(n -> n.startsWith(prefix) && n.substring(prefix.length()).matches("[0-9]{3}"))
                    .sorted() // three digits with leading zeros: string order is number order
                    .forEach(n -> parts.add(file.resolveSibling(n)));
        }
        for (int i = 0; i < parts.size(); i++) {
            // a gap (".001", ".003") means a broken release: we would join the wrong file
            if (!parts.get(i).equals(part(file, i + 1))) {
                throw new IOException(file + ": no part " + part(file, i + 1).getFileName());
            }
        }
        return parts;
    }

    /** Joins the parts in order into {@code file}, like {@code cat file.??? > file}. */
    public static Path join(Path file) throws IOException {
        List<Path> parts = find(file);
        if (parts.isEmpty()) throw new IOException(file + ": not a single part");
        try (OutputStream out = Files.newOutputStream(file)) {
            for (Path p : parts) Files.copy(p, out);
        }
        return file;
    }

    /** Reads the whole file, whether it is in one piece or in parts (parts are joined on the fly). */
    public static InputStream open(Path file) throws IOException {
        if (Files.isRegularFile(file)) return Files.newInputStream(file);
        List<InputStream> in = new ArrayList<>();
        for (Path p : find(file)) in.add(Files.newInputStream(p));
        if (in.isEmpty()) throw new IOException(file + ": no file and no parts");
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

/** The release folder: tables (large ones in parts), {@code manifest.json}, the license, and the sources. */
public final class Release {
    /** The texts of the release; they live in the repository, in the {@code release} folder. */
    static final List<String> TEXTS = List.of("LICENSE", "SOURCE.md");

    private final Path dir;
    private final long partLimit;
    private final RefCheck refs = new RefCheck();
    private final List<Manifest.TableFile> files = new ArrayList<>();

    /** Starts a release. The folder must be empty: a stray part could be left over from the last build. */
    public Release(Path dir, long partLimit) throws IOException {
        Files.createDirectories(dir);
        try (Stream<Path> old = Files.list(dir)) {
            if (old.findAny().isPresent()) throw new IllegalStateException("folder not empty: " + dir);
        }
        this.dir = dir;
        this.partLimit = partLimit;
    }

    /** Checks the references, writes the table and, if the file is large, splits it. */
    public <T> Manifest.TableFile table(Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow(); // a dataset with a broken reference never gets to disk
        TsvGzWriter.Info i = TsvGzWriter.write(dir, table, rows);
        List<String> parts = Parts.split(dir.resolve(i.file()), partLimit).stream()
                .map(p -> p.getFileName().toString()).toList();
        var file = new Manifest.TableFile(i.file(), i.table(), i.rows(), i.bytes(),
                i.sha256(), i.sha256Tsv(), parts);
        files.add(file);
        return file;
    }

    /** Puts in the texts and the manifest. The manifest goes last: if it is there, the release is done. */
    public Manifest finish(Passport passport, Profile profile, long seed) throws IOException {
        for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));
        Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
                List.copyOf(files));
        m.write(dir);
        return m;
    }

    /** How many references were checked. */
    public long checkedRefs() {
        return refs.checked();
    }
}
```

The build now goes through `Release`:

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

/** Builds a release: {@code java -cp target/classes example.velo.Main FOLDER [small|medium|full]}. */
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
        // no profile named: we take the small one, it builds in a second
        build(Path.of(args[0]), args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL);
    }

    /** The whole way: inputs → data → business rules → files → manifest. Run it from the project root. */
    public static Manifest build(Path out, Profile profile) throws IOException {
        Passport passport = Passport.read(Path.of(Passport.FILE));
        int inputs = InputFiles.check(Path.of(""), passport); // the wrong input: the build won't start
        System.out.println(passport.get("version") + ": inputs checked " + inputs);

        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("planted: " + invariants.report());

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        System.out.println("references checked " + release.checkedRefs());
        return release.finish(passport, profile, SEED);
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d rows, parts %d, content %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Tests:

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
        assertThat(Manifest.quote("Station \"North\"\\1\t"))
                .isEqualTo("\"Station \\\"North\\\"\\\\1\\u0009\"");
    }
}
```

The warning `Failed to delete all temporary files` on Windows isn't an error: Article 5
covers it.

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
        try (InputStream in = Parts.open(file)) { // it can be read without joining, too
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
        assertThatThrownBy(() -> Parts.join(file)).hasMessageContaining("no part ride.tsv.gz.002");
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

    /** The files of a folder: name → checksum. */
    private static Map<String, String> sums(Path folder) throws IOException {
        Map<String, String> out = new TreeMap<>();
        try (Stream<Path> files = Files.list(folder)) {
            for (Path p : files.toList()) out.put(p.getFileName().toString(), sha256(p));
        }
        return out;
    }

    /** Two builds in a row give the same release: every file, down to the byte. */
    @Test
    void twoBuildsGiveTheSameRelease() throws IOException {
        Main.build(dir.resolve("first"), Profile.SMALL);
        Main.build(dir.resolve("second"), Profile.SMALL);

        assertThat(sums(dir.resolve("first"))).isEqualTo(sums(dir.resolve("second")))
                .containsKeys("LICENSE", "SOURCE.md", "manifest.json", "station.tsv.gz", "ride.tsv.gz.001");
    }

    /** The rides are stored in parts; joined, they are the very file recorded in the manifest. */
    @Test
    void partsGiveBackTheFileFromTheManifest() throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);
        Manifest.TableFile rides = m.files().getLast();

        assertThat(rides.parts()).hasSizeGreaterThan(1);
        assertThat(dir.resolve("ride.tsv.gz")).doesNotExist();
        assertThat(sha256(Parts.join(dir.resolve("ride.tsv.gz")))).isEqualTo(rides.sha256());
    }

    /** Planted errors are the build log's business: the release texts name neither numbers nor kinds. */
    @Test
    void plantedSharesStayOutOfTheRelease() throws IOException {
        Main.build(dir, Profile.SMALL);

        for (String text : List.of("manifest.json", "SOURCE.md", "LICENSE")) {
            assertThat(Files.readString(dir.resolve(text)))
                    .doesNotContain("before start", "twice", "planted");
        }
    }

    @Test
    void oldFolderIsRefused() throws IOException {
        Files.writeString(dir.resolve("ride.tsv.gz.009"), "a part from the last build");

        assertThatThrownBy(() -> Main.build(dir, Profile.SMALL))
                .hasMessageStartingWith("folder not empty");
    }
}
```
