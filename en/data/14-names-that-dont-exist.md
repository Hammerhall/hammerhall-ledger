# Names that don't exist: made-up people in test data and internal names in a release

> "Make Your Own Database" · Article 14 · 30 min read
>
> **Who it's for.** There are people in your data, and they have to be called
> something. Or there's a description next to your tables, and it has words in
> it that nobody outside should know. To follow along, you'll need JDK 25,
> Maven, and the `velo` sandbox after
> [Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download).
>
> **What's inside.** How to put together a surname with no real person behind
> it. A check that finds an internal name in a finished release and doesn't
> give it away itself. And where that check stops: why a word's fingerprint
> isn't encryption.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why names need checking

Someone downloaded the bike share's data, opened `SOURCE.md`, and read the last line:
"Built by Pedalnik." Nobody outside had ever heard that word. It's what the bike share
calls its own program, the one that keeps track of bike repairs. Now everyone who
downloaded the release has its name.

A program's name isn't a password, and it won't open any doors. But it's something to
search for: in job ads, on forums, in website addresses. And you can't take it back,
because the file is already out there.

The bike share in the city of Olkhovsk is invented, and so is its program. There's no
bike share in `hammerhall-data`: it's an example for the article. But the `velo`
generator is real, and it has a second problem with names. Here's its rider table after
Article 13:

```bash
rm -rf out && java -cp target/classes example.velo.Main out small
gzip -dc out/rider.tsv.gz | head -4
```

```
…
id	name	joined
1	Rider 1	2025-10-01
2	Rider 2	2025-10-01
3	Rider 3	2025-10-01
```

In place of `…`, the generator prints what it built. "Rider 1" won't offend anyone, but
it doesn't look like a person either. With a table like this you can't test a search by
surname, or an email that greets people by name. It's tempting to borrow names from the
production database, the one the program works with every day. But those are real
people.

So there are two jobs. The people in the dataset have to be made up. And the internal
words have to stay out of it.

If you came for one answer, here it is. Build surnames from pieces that never go
together in real life, and pick the pieces by the rider's id. Before you publish the
finished folder, have a program read all of it, compressed tables included. Keep that
program's list of forbidden words as fingerprints. But don't trust fingerprints with
secrets: a short word can be guessed from one.

The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. Making up a person

### Where names come from

There are three ways, and each has its price:

| where the name comes from | who it points at | what it costs |
|---|---|---|
| the production database, rows shuffled | your own customers | the people in the dataset are real |
| a common first name and a common surname, at random | nobody, but a namesake will turn up | nothing else in the row may be real |
| a surname made of two invented pieces | nobody | it sounds like a fairy tale |

Shuffling the production database is the worst way. A rare surname gives a person away
even without the first name, and right next to it are a date, an address, and an amount.

The second way is the usual one. That's how customers of the auction house are named in
`hammerhall-data`. The comment on the list of names there says (translated here from
Russian): "the combination is random and doesn't point at anyone." An invented Anna
Kuznetsova surely has a namesake somewhere in the world. That's no trouble as long as
everything else is invented too: the purchases, the address, the birthday.

For `velo`, we'll take the third way. One look at a surname like Spokoplay, and you know
it's an example. Nobody will mistake a screenshot with it for a leak.

### A surname in two pieces

Names are the job of a new class, `NameGen`. It has three lists: 13 first names, 12
roots from the world of bikes, and 6 endings:

```java
static final List<String> ROOT = List.of("Spok", "Hub", "Rim", "Chain", "Fram", "Bar", "Cabl", "Pedal",
        "Tir", "Bell", "Saddl", "Fork");
/** Endings no real surname has: they make it obvious that this is an example. */
static final List<String> END = List.of("oflight", "ochase", "obreeze", "oglow", "oplay", "ograsp");
```

The `pick` method takes a random word from each list:

```java
public NameGen(Streams streams) {
    stream = streams.stream("rider.name");             // its own stream: it won't shift anyone's numbers
}
…
public String name(long riderId) {
    SplitMix64 r = stream.at(riderId);                 // the numbers go by the rider's id
    return pick(FIRST, r) + " " + pick(ROOT, r) + pick(END, r);
}
```

`Streams` and `SplitMix64` come from
[Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness). Random
numbers there are looked up by address, not taken from a shared queue. Here the address
is the name of the stream, `rider.name`, and the rider's id. So rider 7 gets the same
name in every build, no matter how many riders are added later.

Take three files from "The full example": `NameGen`, `Riders`, and `VeloData`. Leave the
rest as it was after Article 13 for now. Build the code and the release:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
gzip -dc out/rider.tsv.gz | head -6
```

```
…
id	name	joined
1	Oleg Spokoplay	2025-10-01
2	Yegor Forkochase	2025-10-01
3	Dina Belloplay	2025-10-01
4	Anna Framoglow	2025-10-01
5	Anna Huboflight	2025-10-01
```

⚠️ You can hit a real surname by accident too. The first ending that comes to mind is
"er," and "Hub" plus "er" is Huber, an ordinary surname. That's why the endings here are
unusual ones, and why a person has read every combination. There are only 72 of them, a
single page.

You can't prove that nobody anywhere has a surname like this. Real ones get built the
same way, out of two words: Shakespeare, Drinkwater. The dataset promises something
smaller: the name wasn't copied from anyone.

### Namesakes and ids

There are 13 × 12 × 6 = 936 combinations. The profile, that is, the size of the dataset
([Article 9](https://hammerhall.io/en/ledger/data/9-three-sizes)), decides how many
riders share them:

| profile | riders | different names | riders who have a namesake |
|---|--:|--:|--:|
| `small` | 69 | 64 | 10 |
| `medium` | 688 | 475 | 378 |
| `full` | 6875 | 936 | 6871 |

Look at the first row. There are 936 names and only 69 riders, and there are namesakes
already. That's because any two riders can match, and there are a lot of pairs:

```
pairs among 69 riders:    69 × 68 / 2 = 2346
matches on average:       2346 / 936 ≈ 2.5
```

We got five pairs. That happens.

There's nothing to fix here. A production database has namesakes too, and a query that
looks a rider up by name will go wrong on this dataset right away. What identifies a
rider is the id, not the name.

### The dataset changed, and a test noticed

Run `mvn verify`. The build is red: `ExpectedTest` from Article 13 failed.

```
expected:
…
  rider	69	1c64dd1178bf692c4f8536f6e304cde5ae86ac97f41910b46094fee4b3054cf5
…
 but was:
…
  rider	69	73fa4d310ed70837f5e3f332cc10e99471429843ee316d1bec2963ba68467f61
```

That's how it should be. The expectations are the checksums written down in the
repository, and they tell you whether this is the same dataset
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)). The names
are different now, so the dataset is different. This time we changed it on purpose, so
rewrite the expectations for all three sizes. The word `freeze` at the end of the
command does that:

```bash
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
```

If you keep the sandbox in git, see what changed: `git diff --stat expected`.

```
 expected/velo-data-v1-full.tsv   | 2 +-
 expected/velo-data-v1-medium.tsv | 2 +-
 expected/velo-data-v1-small.tsv  | 2 +-
 3 files changed, 3 insertions(+), 3 deletions(-)
```

One line changed in each file, `rider`. The stations, the bikes, and the rides are the
same down to the last digit: the new names never touched their streams.

The version is still `velo-data-v1`, because nobody has downloaded this release yet.
Once it's published, the same edit will mean `velo-data-v2`.

---

## Part 2. A word that leaves with the data

### Where it hides

Most of the time, an internal name is brought in by a person, not by the generator.
There are several places to look:

* a description written by hand: that's what happened with `Pedalnik`;
* a file name: it's given to a program, and it's the last thing anyone looks at;
* a value in a column like "recorded by";
* a comment on a table or a column.

You won't reread all of that before every release. An ordinary search through the folder
will let you down too. Build `small` once more and look for a surname that's definitely
in the table:

```bash
rm -rf out && java -cp target/classes example.velo.Main out small
grep -r Spokoplay out; echo $?
gzip -dc out/rider.tsv.gz | grep -c Spokoplay
```

```
…
1
2
```

The `1` is the exit code of `grep`: it found nothing. The `2` is how many riders with
that surname the table really has. `grep` read every file, but what's in them is
compressed bytes. A large table is harder still: it's split into parts, and you can't
unpack a single part on its own
([Article 12](https://hammerhall.io/en/ledger/data/12-release)).

### Read what the downloader will read

🔑 Check the finished folder, not the code that built it. The folder is what people will
download.

In `velo`, the `PublicNames` class does this. Its `scan` method goes through the files
of the release and puts the words into a `Set`:

```java
try (InputStream raw = Parts.open(dir.resolve(name));                              // parts come joined
     InputStream in = name.endsWith(".gz") ? new GZIPInputStream(raw) : raw;       // gzip comes unpacked
     BufferedReader r = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
    r.lines().forEach(line -> words(line, words));
}
count(name, words, latin, cyrillic, hits);             // how many of them are internal
```

A word here is a run of letters. The set drops repeats, so each word of a file is
checked once. That saves a lot: the four tables of `full` have 118,727 lines, headers
included, and only 137 different words. The rest is ids, dates, and prices.

When should the check run? The folder has to be built already, and the manifest, the
release's packing list, not written yet. Article 12 made a rule: if the folder has a
`manifest.json`, the release is complete. A bad release doesn't get one. So in
`Release`, the check comes right before the last write:

```java
last.orThrow(dir, m.toJson()); // if it refuses, there is no manifest: the release is unfinished
m.write(dir);
```

`last` is the last check, and `Main` passes it in:

```java
Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
```

The manifest file doesn't exist yet, but an internal name could have got into it too.
That's why the check receives its text, `m.toJson()`, separately.

### A list that gives everything away

The check needs a list of forbidden words. The obvious thing is to put it right there:
as a line in the code, or as a file, `forbidden.txt`. But the generator's code is open,
and a list like that is a worse leak than the description. The description let out one
name. Here they're all in one place, with a note that says they're being hidden.

So instead of the words, the code holds their fingerprints. A word's **fingerprint** is
a short string that a program computes from it. In `velo`, it's the first 16 characters
of sha256, the same checksum we used to pin the snapshot in
[Article 2](https://hammerhall.io/en/ledger/data/2-source-snapshot). The same word
always gives the same fingerprint, so the check can compare fingerprints without knowing
the words:

```java
static final Set<String> LATIN = Set.of("1d61cc1eedad292a", "d658c2a45c42e12a");
```

It takes three lines to compute one:

```java
byte[] bytes = word.toLowerCase(Locale.ROOT).getBytes(StandardCharsets.UTF_8);
byte[] d = MessageDigest.getInstance("SHA-256").digest(bytes);
return HexFormat.of().formatHex(d, 0, 8); // 8 bytes are 16 characters
```

`HexFormat` from the JDK writes each byte as two characters. The word is converted to
lowercase first, or `Pedalnik` and `pedalnik` would come out different. You can compute
a fingerprint of your own in the terminal:

```bash
printf velo | sha256sum | cut -c1-16
```

```
cd1e45e8b94d27b2
```

⚠️ Use `printf`, not `echo`. `echo` adds a line break to the word, and you get a
different fingerprint, `0ef5ac59b62d797b`. With that one, the check will find nothing
and won't tell you so.

⚠️ Make sure the word itself isn't left next to its fingerprint: in a comment, in the
name of a test, in a commit message. The sandbox's tests try the search on two words,
`zebra` and `ёжик`, and never mention the real names. `ёжик` is Russian for "hedgehog":
it's there because an internal name isn't always written in Latin letters.

### Catching `Pedalnik`

Take the other files from "The full example" and run `mvn verify`. Now the build is
green, with 156 tests in it. Repeat the mistake from the beginning of the article:

```bash
cp release/SOURCE.md target/SOURCE.md                         # a spare copy
echo "Built by Pedalnik." >> release/SOURCE.md
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
references checked 5036
Exception in thread "main" java.lang.IllegalStateException: internal names in the release, by file: {SOURCE.md=1}
```

The build stopped with exit code 1. The message has a file and a number but not the
word, and that's deliberate. Anyone can read the build log of an open project. If the
check printed what it found, it would give the name away itself. The file is enough for
you: you'll recognize your own word when you see it.

⚠️ The `out` folder is still there after the refusal, with all the tables and texts in
it. Only `manifest.json` is missing, and that's how you can tell a bad release even
without the log. The order of the two lines in `Release` is guarded by a test,
`refusedReleaseHasNoManifest`: swap them, and it will go red.

Delete the folder and put the description back:

```bash
rm -rf out && cp target/SOURCE.md release/SOURCE.md
```

---

## Part 3. What counts as a match

### Part of a word, or the whole word

In code, names rarely stand alone. They get glued together: `zebra_log`, `SuperZebra`.
Russian names have a different habit: a Russian word changes its ending depending on its
place in the sentence. So `PublicNames` looks for Latin and Cyrillic names in different
ways. Here's the table from the test, where the internal names are `zebra` and `ёжик`:

| text | found | why |
|---|---|---|
| `Zebra` | yes | upper or lower case doesn't matter |
| `superzebras` | yes | Latin is searched for inside a word too |
| `СуперZebraПро` | yes | Russian letters on both sides don't get in the way |
| `zeb ra` | no | that's two words |
| `Ёжик в тумане` | yes | "hedgehog in the fog": Cyrillic, the whole word |
| `ёжики` | no | "hedgehogs": a different word |
| `Ёжиков` | no | different again: it looks like a surname |

If we looked for Russian names inside words as well, the release would stop at
the first rider with the surname `Ёжиков`. That quiet has a price. Write
"built by the hedgehog" in Russian, and the hedgehog gets a different ending,
so the check will let it through. If a Russian name matters, add a fingerprint
for each of its forms.

Latin names have a problem of their own. You can't ask a fingerprint whether `zebra` is
somewhere inside: one extra letter changes all of it. You have to go through the pieces
of the word and compute the fingerprint of each:

```java
for (int a = 0; a < s.length(); a++) { // Latin: from every position inside the word
    for (int b = a + 1; b <= s.length() && isLatin(s.charAt(b - 1)); b++) {
        if (b - a >= MIN_LATIN && latin.contains(fingerprint(s.substring(a, b)))) return true;
    }
}
```

`MIN_LATIN` is the length of the shortest piece, five letters in `velo`. The word
`superzebras` has 28 pieces that long or longer, and each one needs a sha256 of its own.
This is where the set pays off: there are 137 words, not hundreds of thousands.

### A word that spelled itself

In `hammerhall-data`, names were at first checked only on the small profile. Then the
check was turned on for the full one as well: across hundreds of millions of rows, codes
spell words by accident, and on `small` you don't see it.

`velo` has no random codes, so let's run a separate experiment. Suppose every ride has a
code of six Latin letters. How many times will `zebra` turn up in it? Save this next to
`pom.xml`:

```java
// RandomCodes.java — how many times a random code will spell a word
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

void main() {
    SplitMix64 random = new Streams(42).stream("kody").at(1);
    int found = 0;
    for (int row = 1; row <= 100_000_000; row++) {
        char[] code = new char[6];                            // a code of six random Latin letters
        for (int i = 0; i < code.length; i++) code[i] = (char) random.between('a', 'z');
        if (new String(code).contains("zebra")) found++;
        if (row == 1_200 || row == 1_000_000 || row == 100_000_000) IO.println(row + " rows: " + found);
    }
}
```

```bash
java -cp target/classes RandomCodes.java
```

```
1200 rows: 0
1000000 rows: 0
100000000 rows: 22
```

It works out the same on paper. A five-letter word fits into a six-letter code in two
places, and the number of five-letter combinations is 26 to the fifth power:

```
26 × 26 × 26 × 26 × 26 = 11,881,376
11,881,376 / 2         ≈ one word in 6 million codes
```

`small` has 1209 rides, and you won't see a match like that there. In a hundred million
rows, expect about seventeen; we got 22. That's why a check that's green on the small
dataset is run again on the full one.

Nothing has leaked here, but the release will still stop. There are three ways out:

* **Change the letters of the code.** Without vowels, it won't spell a word.
* **Skip the column, but say so out loud.** In `hammerhall-data`, a field taken from an
  outside source as is gets a mark in the schema description. The check skips its values
  and prints which ones it skipped. It always reads the headers and the texts.
* **Remove the name from the list.** This is the worst way out: the false alarm goes
  away, and the real one goes with it.

### Breaking the check itself

A check that never finds anything looks exactly like a clean release. So it gets broken
too. In `scan`, replace the line that opens a compressed file:

```java
// fragment: the broken line
InputStream in = raw;                                         // forgot to unpack it
```

The release will build, and it will end with "no internal names." But `mvn verify` will
go red. The test puts `Superzebra` into a compressed table, splits the table into parts,
and expects the name to be found in two files:

```
[ERROR]   PublicNamesTest.scanReadsGzipAndPartsButDoesNotPrintWords:59
Actual and expected should have same size but actual size is:
  1
while expected size is:
  2
Actual was:
  {"SOURCE.md"=1}
Expected was:
  ["SOURCE.md"=1, "riders.tsv.gz"=1]
```

Put the line back.

---

## Part 4. A fingerprint isn't encryption

### A guess is easy to check

You can't compute the word from its fingerprint: sha256 works one way. But nobody needs
to. Take the first fingerprint from the `velo` code, `1d61cc1eedad292a`, and check a
guess:

```bash
printf pedalnik | sha256sum | cut -c1-16
```

```
1d61cc1eedad292a
```

It matched. Whoever guessed the word also got a confirmation: yes, this is a name
someone is hiding.

There can be a lot of guesses. Our machine computes a million fingerprints in a second
or two, and people make up program names from ordinary words. Anyone can take a list of
such words and go through all of it. The
[US Federal Trade Commission](https://ftc.gov/policy/advocacy-research/tech-at-ftc/2024/07/no-hashing-still-doesnt-make-your-data-anonymous)
says the same about emails and phone numbers: there aren't that many possible values,
and anyone can try them all.

🔴 A fingerprint takes a word out of sight, but it doesn't hide it. It's good enough for
the unwanted, and not for the secret.

### What goes where

| what mustn't get out | what happens if people find out | where to keep the list |
|---|---|---|
| the name of your own program | it's embarrassing | fingerprints in the code |
| the name of a deal that hasn't been announced | it's costly | outside the repository; check on your own machine before you publish |
| the names of real customers | it's legal trouble and lost trust | nowhere: they shouldn't be in the input either |
| a password or a key | it's dangerous | this isn't a name: change it right away |

There's a middle ground between the first row and the second: a fingerprint with a key.
A secret string is mixed into the word before the checksum is computed, and without it
there's no way to check a guess. But then the check works only where the key is. Someone
from outside can build your code, but they can't check the names.

### What the check won't find

It looks for what it's been told about. A new name that isn't on the list yet
will get past it, and so will a word with a typo, a Russian word with another
ending, and text inside a picture. It doesn't read commit messages either.

`velo` looks only at the release folder. In `hammerhall-data`, a similar test goes
through the repository itself as well: the code, the comments, the texts. Its message is
built the same way, a file and a number (translated here from Russian):

```java
// fragment: hammerhall-data, DatasetContract.java, line 277
assertEquals(Map.of(), scan.hits(), "internal names in the repository (file → number of words)");
```

💡 Make a rule for new names: if you come up with an internal name, add its fingerprint
the same day. Nobody will remember it later.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. Why is a random combination of a common first name and a common surname better than a
   shuffled production database? On what condition is it safe?
2. There are 936 combinations of first name and surname, and 69 riders in `small`. Why
   did namesakes turn up anyway?
3. Only the riders' names changed. Which expectation files changed, how many lines in
   each, and why did the rides stay the same?
4. Why didn't `grep -r` over the release folder find a surname that's in the table?
5. The check found a name but told you only the file. Why doesn't it print the word
   itself?
6. Latin names are searched for inside a word, and Cyrillic ones as a whole word. What
   would break if it were the other way around?
7. The name check is green on `small`. Why is it run again on the full dataset?
8. You can't turn a fingerprint back into a word. So why can't you use one to hide the
   name of a future deal?

---

## What's next

[Article 15, "Spec, code, and a contract test"](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile):
`SOURCE.md` still has words and numbers that a person wrote. The dataset has changed
since then. Who will notice that the description lies?

## Sources

* [FTC: No, hashing still doesn't make your data anonymous](https://ftc.gov/policy/advocacy-research/tech-at-ftc/2024/07/no-hashing-still-doesnt-make-your-data-anonymous):
  why a hash of an email or a phone number doesn't hide the person;
* [Article 29 Working Party: Opinion 05/2014 on Anonymisation Techniques](https://ec.europa.eu/justice/article-29/documentation/opinion-recommendation/files/2014/wp216_en.pdf):
  how a hash differs from a hash with a key, page 20;
* [Java 25: MessageDigest](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/security/MessageDigest.html):
  which checksums every Java has, and why these functions are called one-way.

---

## The full example, with imports

This is the `velo` sandbox after Article 14. You need JDK 25 and Maven, and for the
commands, `gzip`, `grep`, and `sha256sum`: Linux and Git Bash already have them. The
other files come from
[Articles 1–13](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they
are. There are four new files. Replace `Riders`, `VeloData`, `Release`, `Main`, and
`ReleaseTest` completely. The `expected/*.tsv` files aren't here: the `freeze` command
from Part 1 rewrites them.

The riders' names:

```java
// src/main/java/example/velo/names/NameGen.java
package example.velo.names;

import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.util.List;

/**
 * Rider names. The first name is ordinary, the surname is made of two pieces: "Spok" + "oflight". It isn't
 * copied from anyone alive. You can't prove that no such surname exists, but it's clearly an example.
 */
public final class NameGen {
    static final List<String> FIRST = List.of("Anna", "Boris", "Vera", "Gleb", "Dina", "Yegor", "Zhanna",
            "Zoya", "Kira", "Lev", "Mila", "Oleg", "Polina");
    static final List<String> ROOT = List.of("Spok", "Hub", "Rim", "Chain", "Fram", "Bar", "Cabl", "Pedal",
            "Tir", "Bell", "Saddl", "Fork");
    /** Endings no real surname has: they make it obvious that this is an example. */
    static final List<String> END = List.of("oflight", "ochase", "obreeze", "oglow", "oplay", "ograsp");

    private final Streams.Stream stream;

    public NameGen(Streams streams) {
        stream = streams.stream("rider.name");
    }

    /** A rider's name: the same id always gets the same one. Namesakes happen, as in life. */
    public String name(long riderId) {
        SplitMix64 r = stream.at(riderId);
        return pick(FIRST, r) + " " + pick(ROOT, r) + pick(END, r);
    }

    private static String pick(List<String> words, SplitMix64 r) {
        return words.get(r.between(0, words.size() - 1));
    }
}
```

```java
// src/main/java/example/velo/gen/Riders.java
package example.velo.gen;

import example.velo.model.Rider;
import example.velo.names.NameGen;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Riders: they sign up day by day, and the id follows the order of signing up. */
public final class Riders {
    /** How many people signed up on opening day. */
    static final int FIRST_DAY = 500;
    /** How many come on each following day. */
    static final int PER_DAY = 15;

    private Riders() {
    }

    /** The riders of all past days. */
    public static List<Rider> generate(Streams streams, Ids ids, Period period, Profile profile) {
        NameGen names = new NameGen(streams);
        List<Rider> out = new ArrayList<>();
        long full = FIRST_DAY - PER_DAY; // how many riders the full profile has by this day
        for (LocalDate day : period.pastDays()) {
            full += PER_DAY;
            // the share is taken of the total, not of the day: 1% of fifteen people a day would round to zero
            long total = Math.round(full * profile.scale());
            while (ids.issued("rider") < total) {
                long id = ids.next("rider");
                out.add(new Rider(id, names.name(id), day));
            }
        }
        return out;
    }
}
```

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;

import java.util.List;
import java.util.Map;
import java.util.Set;

/** The whole dataset in memory. Depends only on the arguments of {@link #generate}: no clock, no network. */
public record VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides,
                       Map<Planted.Kind, Set<Long>> planted) {

    /** The full dataset. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(streams, ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        return new VeloData(stations, bikes, riders, rides, planted.ids());
    }
}
```

The search for internal names, and the place it's called from:

```java
// src/main/java/example/velo/check/PublicNames.java
package example.velo.check;

import example.velo.release.Manifest;
import example.velo.release.Parts;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.stream.Stream;
import java.util.zip.GZIPInputStream;

/**
 * The release has no internal names of the bike share: names of its in-house programs. The names themselves
 * are not in this code either, only fingerprints: the first 16 characters of the lowercase word's sha256.
 * A fingerprint is not encryption: a short word can be guessed. It hides the unwanted, not the secret.
 *
 * <p>Latin names are found inside a word too ("Superzebra" is caught), Cyrillic ones only as a whole word:
 * otherwise we would catch ordinary words that start the same way.
 */
public final class PublicNames {
    /** Fingerprints of internal names in Latin letters. */
    static final Set<String> LATIN = Set.of("1d61cc1eedad292a", "d658c2a45c42e12a");
    /** Fingerprints of internal names in Cyrillic letters. */
    static final Set<String> CYRILLIC = Set.of("d958a5128e6255b3", "8c13aee493da5c62");
    /** We skip shorter Latin pieces: we have no shorter names, and every extra sha256 takes time. */
    static final int MIN_LATIN = 5;

    private PublicNames() {
    }

    /** A word's fingerprint: the first 16 hex digits of the sha256 of the lowercase word (UTF-8). */
    public static String fingerprint(String word) {
        try {
            byte[] bytes = word.toLowerCase(Locale.ROOT).getBytes(StandardCharsets.UTF_8);
            byte[] d = MessageDigest.getInstance("SHA-256").digest(bytes);
            return HexFormat.of().formatHex(d, 0, 8); // 8 bytes are 16 characters
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e); // every JDK has SHA-256
        }
    }

    /**
     * Stops the build if an internal name was found. The folder has no manifest yet: its text comes apart.
     * We don't print the word itself: many people read the build log.
     */
    public static void orThrow(Path dir, String manifest) throws IOException {
        Map<String, Integer> hits = scan(dir, manifest, LATIN, CYRILLIC);
        if (!hits.isEmpty()) {
            throw new IllegalStateException("internal names in the release, by file: " + hits);
        }
    }

    /** Does the text contain an internal name. */
    public static boolean isInternal(String text) {
        return contains(text, LATIN, CYRILLIC);
    }

    /** The same with other sets of fingerprints: for tests on made-up words. */
    static boolean contains(String text, Set<String> latin, Set<String> cyrillic) {
        Set<String> words = new HashSet<>();
        words(text, words);
        for (String w : words) {
            String s = w.toLowerCase(Locale.ROOT);
            if (cyrillic.contains(fingerprint(s))) return true; // Cyrillic: the whole word
            for (int a = 0; a < s.length(); a++) { // Latin: from every position inside the word
                for (int b = a + 1; b <= s.length() && isLatin(s.charAt(b - 1)); b++) {
                    if (b - a >= MIN_LATIN && latin.contains(fingerprint(s.substring(a, b)))) return true;
                }
            }
        }
        return false;
    }

    private static boolean isLatin(char c) {
        return c >= 'a' && c <= 'z';
    }

    /** The words of a text are runs of letters: "station_id" is two words, "Chariot7" is one. */
    static void words(String text, Set<String> out) {
        int i = 0;
        while (i < text.length()) {
            if (!Character.isLetter(text.charAt(i))) {
                i++;
                continue;
            }
            int j = i;
            while (j < text.length() && Character.isLetter(text.charAt(j))) j++;
            out.add(text.substring(i, j));
            i = j;
        }
    }

    /**
     * Checks a release folder: file → how many distinct internal names it has. The words are not in the
     * answer: the build log is open. A {@code .gz} is read unpacked, parts are read joined.
     */
    public static Map<String, Integer> scan(Path dir) throws IOException {
        return scan(dir, LATIN, CYRILLIC);
    }

    /** The folder and the text of the manifest that isn't in it yet. */
    static Map<String, Integer> scan(Path dir, String manifest, Set<String> latin, Set<String> cyrillic)
            throws IOException {
        Map<String, Integer> hits = scan(dir, latin, cyrillic);
        Set<String> words = new HashSet<>();
        words(manifest, words);
        count(Manifest.FILE, words, latin, cyrillic, hits);
        return hits;
    }

    static Map<String, Integer> scan(Path dir, Set<String> latin, Set<String> cyrillic) throws IOException {
        Set<String> names = new TreeSet<>();
        try (Stream<Path> s = Files.list(dir)) {
            // "ride.tsv.gz.001" and ".002" are one file, "ride.tsv.gz": gzip can't be unpacked part by part
            s.forEach(p -> names.add(p.getFileName().toString().replaceFirst("\\.[0-9]{3}$", "")));
        }
        Map<String, Integer> hits = new TreeMap<>();
        for (String name : names) {
            Set<String> words = new HashSet<>();
            words(name, words); // the file name is part of the release too
            try (InputStream raw = Parts.open(dir.resolve(name));
                 InputStream in = name.endsWith(".gz") ? new GZIPInputStream(raw) : raw;
                 BufferedReader r = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
                r.lines().forEach(line -> words(line, words));
            }
            count(name, words, latin, cyrillic, hits);
        }
        return hits;
    }

    /** Records how many of the file's words are internal names; if none, the file is not in the answer. */
    private static void count(String file, Set<String> words, Set<String> latin, Set<String> cyrillic,
                              Map<String, Integer> hits) {
        long n = words.stream().filter(w -> contains(w, latin, cyrillic)).count();
        if (n > 0) hits.put(file, (int) n);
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

    /** The check before the manifest: the folder has everything else, and the text is the second argument. */
    public interface LastCheck {
        void orThrow(Path dir, String manifest) throws IOException;
    }

    /**
     * Puts in the texts, asks the last check, writes the manifest. The manifest goes last: if it is there,
     * the release is complete and checked.
     */
    public Manifest finish(Passport passport, Profile profile, long seed, LastCheck last) throws IOException {
        for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));
        Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
                List.copyOf(files));
        last.orThrow(dir, m.toJson()); // if it refuses, there is no manifest: the release is unfinished
        m.write(dir);
        return m;
    }

    /** How many references were checked. */
    public long checkedRefs() {
        return refs.checked();
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.check.PublicNames;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

/**
 * Builds a release: {@code java -cp target/classes example.velo.Main FOLDER [small|medium|full] [freeze]}.
 * With {@code freeze} it also writes the expectations into the repository: this records an intended change.
 */
public final class Main {
    /** The starting number of the randomness. Change it, and a different dataset comes out. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        boolean freeze = args.length == 3 && args[2].equals("freeze");
        if (args.length < 1 || args.length > 2 && !freeze) {
            System.err.println("usage: … example.velo.Main FOLDER [small|medium|full] [freeze]");
            System.exit(2);
        }
        // no profile named: we take the small one, it builds in a second
        Manifest m = build(Path.of(args[0]), args.length > 1 ? Profile.parse(args[1]) : Profile.SMALL);
        if (freeze) System.out.println("expectations: " + Expected.write(m));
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
        // names go last: we check everything that the person downloading will see
        Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
        System.out.println("no internal names");
        return manifest;
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d rows, parts %d, content %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Tests:

```java
// src/test/java/example/velo/names/NameGenTest.java
package example.velo.names;

import example.velo.check.PublicNames;
import example.velo.random.Streams;
import org.junit.jupiter.api.Test;

import java.util.HashSet;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;

class NameGenTest {
    private final NameGen names = new NameGen(new Streams(42));

    @Test
    void sameNumberSameName() {
        assertThat(names.name(7)).isEqualTo(new NameGen(new Streams(42)).name(7));
    }

    /** Every single combination: none is an internal name. If one matches, we print a number, not a name. */
    @Test
    void noCombinationIsAnInternalName() {
        int found = 0;
        for (String first : NameGen.FIRST) if (PublicNames.isInternal(first)) found++;
        for (String root : NameGen.ROOT) {
            for (String end : NameGen.END) if (PublicNames.isInternal(root + end)) found++;
        }

        assertThat(found).as("combinations that matched an internal name").isZero();
    }

    /** 13 × 12 × 6 = 936 combinations: thousands of riders must have namesakes, so the key is the id. */
    @Test
    void namesakesHappen() {
        Set<String> seen = new HashSet<>();
        for (long id = 1; id <= 5_000; id++) seen.add(names.name(id));

        assertThat(seen).hasSizeBetween(900, 936);
    }
}
```

```java
// src/test/java/example/velo/check/PublicNamesTest.java
package example.velo.check;

import example.velo.release.Parts;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.Set;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;

class PublicNamesTest {
    // the test's own made-up words are not internal names: the code has no real ones, only fingerprints
    static final Set<String> LATIN = Set.of(PublicNames.fingerprint("zebra"));
    static final Set<String> CYRILLIC = Set.of(PublicNames.fingerprint("ёжик"));

    @Test
    void fingerprintIsSha256PrefixOfLowercaseWord() {
        // the same as printf velo | sha256sum | cut -c1-16
        assertThat(PublicNames.fingerprint("velo")).isEqualTo("cd1e45e8b94d27b2")
                .isEqualTo(PublicNames.fingerprint("VELO"));
    }

    @ParameterizedTest
    @CsvSource({
            "Zebra,             true",   // the whole word
            "superzebras,       true",   // Latin: inside a word too
            "СуперZebraПро,     true",
            "zeb ra,            false",
            "Ёжик в тумане,     true",   // Cyrillic: the whole word
            "ёжики,             false",  // but not inside a word: "ёжики" is an ordinary word
            "Ёжиков,            false"
    })
    void latinInsideWordCyrillicWholeWord(String text, boolean found) {
        assertThat(PublicNames.contains(text, LATIN, CYRILLIC)).isEqualTo(found);
    }

    @Test
    void scanReadsGzipAndPartsButDoesNotPrintWords(@TempDir Path dir) throws IOException {
        Path gz = dir.resolve("riders.tsv.gz");
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(gz))) {
            out.write("rider_id\tname\n1\tIvan\n2\tSuperzebra\n".getBytes(StandardCharsets.UTF_8));
        }
        Parts.split(gz, 20); // now the folder has only parts: the scanner must join them
        Files.writeString(dir.resolve("SOURCE.md"), "Bikes and ёжик");
        Files.writeString(dir.resolve("LICENSE"), "MIT");

        Map<String, Integer> hits = PublicNames.scan(dir, LATIN, CYRILLIC);

        assertThat(hits).containsExactly(Map.entry("SOURCE.md", 1), Map.entry("riders.tsv.gz", 1));
    }

    /** The manifest is written after the check, so its text is read apart: the version could hold a name. */
    @Test
    void manifestIsReadBeforeItIsWritten(@TempDir Path dir) throws IOException {
        Files.writeString(dir.resolve("LICENSE"), "MIT");

        assertThat(PublicNames.scan(dir, "{\"version\": \"zebra-data-v1\"}", LATIN, CYRILLIC))
                .containsExactly(Map.entry("manifest.json", 1));
    }
}
```

```java
// src/test/java/example/velo/release/ReleaseTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.passport.Passport;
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

    /** The last check refused: no manifest, and nobody will take an unfinished release for a finished one. */
    @Test
    void refusedReleaseHasNoManifest() throws IOException {
        Release release = new Release(dir, Parts.DEFAULT_LIMIT);
        Passport passport = Passport.read(Path.of(Passport.FILE));

        assertThatThrownBy(() -> release.finish(passport, Profile.SMALL, Main.SEED, (folder, manifest) -> {
            assertThat(folder.resolve("SOURCE.md")).exists(); // the check already sees the texts
            throw new IllegalStateException("a name was found");
        })).hasMessage("a name was found");

        assertThat(dir.resolve("manifest.json")).doesNotExist();
    }
}
```
