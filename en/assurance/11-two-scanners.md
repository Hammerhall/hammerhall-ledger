# Two secret scanners: how to compare them on your own samples and not fool yourself

> "Cargo and Keys" · Article 11 · 30 min read
>
> **Who it's for.** You're choosing a secret scanner, or switching from one to
> another, and you want to know whether things have gotten worse. For the
> count, JDK 25 is enough. To run the tests, you'll need the `vorota` sandbox
> from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** How to put together a box of lines with answers; how to
> count the keys a scanner missed and the false alarms it raised; where the
> pretty percentages you can't trust come from; how to switch scanners without
> losses.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why count the misses

Two guards at the gate were arguing: one had raised the alarm eight times that
day, the other six. "The second one is calmer, so that's the one we'll keep,"
the clerk decided. The captain of the guard asked about something else: how
many keys got past each of them?

With programs, it's the same argument. Someone switched secret scanners, and
now there are fewer findings. Are things cleaner, or is the new scanner
blinder? The number of findings won't tell you: from the outside, a quiet
scanner and a scanner that doesn't see anything look the same.

Let's take a closer look at these two. Take seven files from "The full
example": `yashchik.txt`, `Box`, `ScannerTable`, `CityKey`, `KeyScanner`,
`ByName`, and `ByShape`. Put them at the paths in their first lines in the
`vorota` folder, or, if you don't have the sandbox, in an empty one:

```bash
java src/main/java/example/vorota/ScannerTable.java
```

```
            warehouse  password   false  recall    precision
by name     1 of 6     2 of 4     5      30%       38%
by shape    6 of 6     0 of 4     0      60%       100%
together    6 of 6     2 of 4     5      80%       62%
replacing 'by name' with 'by shape' loses lines [7, 8]
nobody found: [9, 10]
```

The first scanner went off eight times, and five of those were false. The
second went off six times, and all six were right. The clerk is almost right:
the second one does know warehouse keys better. But two passwords that used to
be stopped at the gate will now ride through.

If you came here for a single answer, this is it. There's no best scanner in
general; there's one that suits your keys. Collect twenty lines of your own,
write down the answer for each, run both scanners, and look at three things:
how many keys each one missed, how many false alarms it raised, and what
you'll lose by switching.

🔑 Quieter doesn't mean better. Count both the misses and the false alarms.

Both scanners are our own, and both are very short. "By name" looks for a word
like `key` or `password` and the value after it. "By shape" looks for a key
that starts with `gorod_` and ends with a checksum. Why the key has that shape
is covered elsewhere in the series. The keys in these experiments aren't real;
the code puts them together. The short snippets leave out the `import` lines;
the complete files are in "The full example".

---

## Part 1. A box with answers

### A line and its answer

The box is a file where you know in advance, for every line, whether there's
a key in it. On the left is the answer; on the right is the text the scanner
will be given:

```text
warehouse | Authorization: Bearer {key}
…
password  | baza.password={password}
…
none      | sort.key=ostatok-na-sklade
…
none      | cache.key={sha}
```

There are three answers. `warehouse` and `password` are two kinds of keys, and
`none` is a line that only looks as if it had one. You may have more kinds
than that: add a word for each.

Where the values should be, there are braces, and the code fills them in.
That's done for two reasons. The file is in git, and your own scanner would go
red on a valid-looking key in it. Besides, you can't fit a random value to the
answer: whatever comes up goes into the check. The seed for the random numbers
is fixed, so your box is the same as the one in the article.

🔴 Don't put a real key in the box, not even a revoked one. Everyone who reads
the repository reads the box, and nobody is going to use it to check which
keys exactly have been revoked.

### What to put in it

| what | why |
|---|---|
| every kind of key you have | a scanner knows one kind and says nothing about another |
| the same kind in different places: settings, a URL, a log, a README | in settings, a key is recognized by name; in a log, there's no name |
| lookalikes: SHAs, UUIDs, checksums, placeholders | without lookalikes, you won't see any false alarms |
| lines the scanner has already gotten wrong | the same mistake comes back with every update |

The first row of the table is the most important one. List what opens your
databases, queues, mail, and the services next door. If something isn't on the
list, there won't be an answer about it, either.

Put in at least as many lookalikes as keys. In real life, there are hundreds
of times more of them, and a scanner spends almost all its time among them.
You don't have to invent any; they're already in your repository:

```bash
git grep -hiE '(key|token|secret|password)[a-z_.-]* *[=:]' | sort | uniq -c | sort -rn | head -20
```

The command will show the twenty most frequent lines where something is
assigned next to a dangerous word. Almost all of them will turn out not to be
keys: a sort order, the name of a column, a label on a field. Take the ones
that look most like the real thing. Don't paste the output anywhere: there
might be a real key among those lines, too. If there is, the box can wait; the
key gets revoked first.

### Who writes the answers

⚠️ The answers are written by someone who isn't choosing the scanner. A person
who has already made up their mind in favor of one will put its favorite lines
in the box without meaning to. That doesn't take lying; it's enough to
remember the times it did well.

A second person reads the answers in review. A mistake in an answer is worse
than a mistake by a scanner: it praises the one that got it wrong.

---

## Part 2. The table

### Four outcomes

Every line in the box has one of four outcomes:

| | the scanner went off | the scanner said nothing |
|---|---|---|
| **there's a key in the line** | found it | a miss |
| **there's no key** | a false alarm | right to say nothing |

Misses and false alarms are what Article 1 talks about: the first are more
dangerous, because nobody finds out about them. Here they'll get numbers.

### Two ratios

**Recall** is the share of the keys that the scanner found. **Precision** is
the share of its alarms that were right. For the "by name" scanner:

```text
recall    = found / all keys   = 3 / 10 = 30%
precision = found / all alarms = 3 / 8  = 38%
```

Recall tells you how many keys will get past. Precision tells you how often
the guards will be woken up for nothing. The two pull in different directions.
Give the "by name" scanner more words, and it will find more, but there will
be more alarms over nothing, too.

That's why the numbers come as a pair. The second scanner's one hundred
percent precision means only one thing: it never woke anyone up for nothing.
Precision doesn't say a word about the six keys out of ten that it recognized,
or the four that it slept through.

### Which mistake costs more

It depends on where the scanner stands and who looks into the alarm:

| where it stands | who looks into it | what matters more |
|---|---|---|
| a pre-push hook | the author, right now | precision: after the third false alarm, the hook will be turned off |
| a pull request | the author and the reviewer | both: a miss will get through, and a false alarm gets fixed in the rule |
| a search of the whole history | one person, once | recall: that person will weed out the extras by eye |

So "which scanner is better" is a question without an answer until you say
where it's going to stand. One that's fine for a one-time search through old
commits won't last a week in a hook.

### How the code counts it

For the table, you need to know which lines the scanner went off on. After
that, all that's left is to compare the numbers with the answers:

```java
static Alarms of(KeyScanner scanner, Box box) {
    return new Alarms(scanner.name(), box.lines().stream()
            .filter(line -> !scanner.find(line.text()).isEmpty())
            .map(Box.Line::number)
            .collect(Collectors.toCollection(TreeSet::new)));
}
```

The scanner gets only the text. It doesn't see the answer, and an honest count
depends on that: a program that has been shown the answers will stop making
mistakes.

### Look at each kind

The overall recall hides what matters most. Sixty percent for the "by shape"
scanner doesn't mean "recognizes a little more than half." It recognizes every
warehouse key and not a single password. If you have no passwords, it's
perfect; if you have no keys with a prefix, it's useless.

That's why the table has a column for each kind. Read it from left to right:
first the zeros in those columns, then the false alarms, and only then the
ratios. A zero on the left matters more than any percentage on the right.

The "together" line shows what happens if you keep both. Recall went up to
80%, but the five false alarms are still there: the first scanner brought
them. That's the price, and it's something to decide out loud.

The last line of the output names lines nine and ten. In those, the password
is inside a database URL and right after a `-p` flag. Nobody recognized them,
and without the answers in the box, you wouldn't have found out, either. Every
line like that is a ready-made task: write a rule, or get the passwords out of
places like that.

---

## Part 3. How to fool yourself

### A box made for one of them

There are six warehouse keys and four passwords in the box. Why not the other
way around? That's what the author of the article decided, and the "by shape"
scanner got lucky with its author. In `yashchik.txt`, replace two lines, the
one with SQL and the one with the log, with two passwords:

```text
password  | SKLAD_PASSWORD={password}
password  | kassa.secret: {password}
```

Run the table again:

```
            warehouse  password   false  recall    precision
by name     1 of 4     4 of 6     5      50%       50%
by shape    4 of 4     0 of 6     0      40%       100%
together    4 of 4     4 of 6     5      80%       62%
replacing 'by name' with 'by shape' loses lines [5, 6, 7, 8]
nobody found: [9, 10]
```

The scanners are the same, but a different one is now ahead on recall. The
columns for each kind, meanwhile, say what they said before: one knows the
warehouse, the other knows passwords. The overall percentage depends on what
you put in the box, and you can trust it exactly as much as the box resembles
your repository. Put the lines back.

### Other people's percentages

For the same reason, the numbers in other people's comparisons aren't worth
much. They were counted on someone else's box: different services, different
places, different lookalikes. Take the samples from an article like that, not
the percentages.

This article is no exception. The twenty lines in the box were invented to
show the technique; you can't judge a real program by them.

### One number instead of two

It's tempting to combine the two ratios into one. The simplest one is how many
of all the answers are correct. Let's try it on a scanner that never says
anything.

Ten of the twenty lines in the box aren't keys. The silent scanner is right
half the time. Now take a repository with five keys in 10,000 lines:

```text
correct answers = (10,000 − 5) / 10,000 = 99.95%
recall          = 0 / 5 = 0%
```

Almost one hundred percent for a program that does nothing. Everyone who looks
for something rare runs into this. When Google explains these ratios, it gives
a similar example: the silent one scores 99% and is good for nothing.

There are cleverer formulas that turn recall and precision into a single
average. They have the same trouble. The average hasn't moved, and you can no
longer see which of the two mistakes has grown.

### Fixes made to fit the box

The scanner got a line wrong, someone added a rule, and the line came out
right. That's as it should be. But from that minute on, the percentage lies:
whoever wrote the rule was looking at the answers. Fix five lines in a row
like that, and you'll have one hundred percent on the box, while almost
nothing has changed in the repository.

The way out is simple. Put together a second box, a smaller one, and don't
look inside while you're writing rules. Fix things with the first one, and
measure with the second.

### A small box

There are ten keys in the box, so one line is worth ten percent of recall. The
difference between 60 and 70 is a single sample, and that's not enough to
argue about. If you want something more exact, put in more lines, but make
them different. "Break it yourself" shows how repeats inflate the percentage.

---

## Part 4. Switching without losses

### Plugging in a ready-made scanner

A real scanner can work with the same file. `ScannerTable` writes the box,
with the values filled in, to `target/yashchik.txt`, one line per sample.
Almost any scanner names the number of the line it went off on. Put the
numbers in a file and hand it to the table:

```bash
# fragment: needs gitleaks, detect-secrets, and jq
gitleaks dir target/yashchik.txt --report-format json --report-path target/otchet.json
jq '.[].StartLine' target/otchet.json | sort -nu >target/pervyj.txt
detect-secrets scan --no-verify target/yashchik.txt >target/otchet-2.json
jq '.results[][].line_number' target/otchet-2.json | sort -nu >target/vtoroj.txt
java src/main/java/example/vorota/ScannerTable.java \
    pervyj=target/pervyj.txt vtoroj=target/vtoroj.txt
```

Two more lines will appear in the table, and "nobody found" will be counted
across all four. If your scanner names only the file, split the box into
files, one line in each, and the name becomes the number.

On December 25, 2026, with default settings, Gitleaks 8.30.1 and
detect-secrets 1.5.0 recognized different things in this box. They had only
one key in common, the one on line eight. Line nine, the one with the database
URL, was recognized by only one scanner. And still nobody recognized line ten.
None of this tells you which one is better: the box wasn't made for either of
them, and nobody had told them about keys with `gorod_`.

### A month side by side

A reason to switch can also come from outside. The author of Gitleaks wrote in
the project's description that it won't get new features, only security fixes,
and that Betterleaks is what the author is working on now. That's a reason to
compare, not to switch without looking. The order is this:

1. Put the new scanner next to the old one. The old one still stops a merge;
   the new one only writes down what it found.
2. Every time they disagree, someone looks into it, and it goes into the box
   as a line with an answer. After a month, the box will hold what you come
   across, not what articles come across.
3. If the list of losses is empty, take the old one away. If it isn't, add
   a rule to the new one and count again.

The code works out the list of losses:

```java
static Set<Integer> lost(Box box, Alarms old, Alarms fresh) {
    return box.lines().stream()
            .filter(line -> line.isKey() && old.lines().contains(line.number()))
            .map(Box.Line::number)
            .filter(number -> !fresh.lines().contains(number))
            .collect(Collectors.toCollection(TreeSet::new));
}
```

The new scanner's recall may even be higher, but you read the list anyway. In
the experiment, it rose from 30% to 60%, and two passwords got lost.

### A scanner that calls the warehouse

⚠️ Some scanners can verify a finding: they take the key they found and ask
the service itself whether it works. TruffleHog does this, and for keys of
your own, you can give it the address to send a finding to. Betterleaks and
detect-secrets can do it, too; in the latter, the `--no-verify` flag turns
verification off.

It's easy to see the benefit: an active key gets revoked right away, and
a revoked one can wait. But to get that answer, the key leaves the build,
sometimes before a person has even heard about the finding. Decide in advance
which keys may do that, and write the decision down next to the scanner's
settings.

### The box outlives the scanner

Scanners get updated, their rules change, and yesterday's percentages go out
of date without warning. That's why the count is written down as a test, and
`mvn verify` checks it on every build. Now you need the sandbox: take
`ScannerTableTest` from "The full example" and build it.

```java
assertThat(ScannerTable.lost(box, byName, byShape)).containsExactly(7, 8);
assertThat(ScannerTable.unseen(box, List.of(byName, byShape))).containsExactly(9, 10);
```

If the scanner or the box changes, the test will go red, and someone will have
to put in the new number by hand. That's exactly the minute when someone looks
at it. If there are fewer losses, put it in and be glad. If there are more,
first find out which line is no longer recognized, and then decide whether to
update the scanner.

In a pull request, a change like that is easy to spot: `(7, 8)` has become
`(8)`, and one row of the table has gained a password. The reviewer doesn't
have to run the scanner to see what has changed.

### What it costs

* **Time.** A month side by side means twice the noise, and looking into every
  disagreement.
* **Looking after the box.** When a service gets a new kind of key, a line
  goes into the box the same day. Otherwise, the table will faithfully count
  what's no longer there.
* **Certainty.** One hundred percent on the box doesn't promise one hundred
  percent in the repository. The box speaks only for what was put in it.

If you have one kind of key, and the scanner has been there for a long time
and doesn't wake anyone up for nothing, a month side by side won't pay off.
Make a box of ten lines and see for yourself that the scanner recognizes your
key.

---

## Break it yourself

Start with the finished sandbox: it's all green. In all three breaks, only
`yashchik.txt` changes. After each one, put it back the way it was.

**1. Take out the lookalikes.** Delete all the lines that start with `none`
and run the table:

```
            warehouse  password   false  recall    precision
by name     1 of 6     2 of 4     0      30%       100%
by shape    6 of 6     0 of 4     0      60%       100%
```

Both have one hundred percent precision. The "by name" scanner hasn't gotten
any better; there's just nothing left for it to get wrong. `mvn verify` will
notice: `ScannerTableTest` requires at least as many lookalikes as keys.

**2. Repeat the easy one.** Copy the first line, the one with `sklad.token`,
until there are ten of them:

```
            warehouse  password   false  recall    precision
by name     10 of 15   2 of 4     5      63%       71%
by shape    15 of 15   0 of 4     0      79%       100%
```

The recall of "by name" has doubled, but it hasn't recognized anything new.
The test catches repeats, too: every line has to be in the box only once.

**3. Get an answer wrong.** On the line `sort.key=ostatok-na-sklade`, change
`none` to `password`:

```
            warehouse  password   false  recall    precision
by name     1 of 6     3 of 5     4      36%       50%
by shape    6 of 6     0 of 5     0      55%       100%
```

A false alarm has turned into a finding. The "by name" scanner looks better,
and "by shape" looks worse, though not a letter has changed in the scanners
themselves. The test will go red, because the count doesn't match the one that
was written down. But it won't say who's right, the box or the scanner. That's
why two people read the answers.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The new scanner raises the alarm less often than the old one. Why doesn't
   that mean anything yet?
2. A scanner went off eight times, three of them were right, and there are ten
   keys in the box. Work out the recall and the precision.
3. Precision is one hundred percent. Can a scanner like that miss half the
   keys?
4. Why does a scanner that never says anything get 99.95% correct answers?
5. What's the danger of a box put together by someone who has already chosen
   a scanner?
6. Two lines in the box were changed, and a different scanner came out ahead.
   Which columns told the truth all along?
7. The new scanner's recall is higher. Why look at the list of losses anyway?
8. What leaves the build when a scanner verifies a finding with the service?

---

## What's next

The scanner has been chosen, and it's in place. That leaves the question of
who can turn it off: a required check gets switched off in GitHub's settings
"for an hour," and there isn't a single line about it in git. The series will
get to the settings, too.

## Sources

* [Google: Accuracy, recall, precision](https://developers.google.com/machine-learning/crash-course/classification/accuracy-precision-recall):
  the formulas, and an example where 99% correct answers are worth nothing;
* [detect-secrets](https://github.com/Yelp/detect-secrets): three ways to look
  for a secret, and the `--no-verify` flag;
* [Gitleaks](https://github.com/gitleaks/gitleaks): what's next for the
  project;
* [Betterleaks](https://github.com/betterleaks/betterleaks): the successor
  from the same author, with verification of findings;
* [TruffleHog: Custom detectors](https://trufflesecurity.com/docs/custom-detectors):
  where the key that was found goes when verification is on.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with the table next to it. `Gate`
and `ControlTest` don't change: the table compares scanners, not a pull
request. If you already have `CityKey`, `KeyScanner`, `ByName`, and `ByShape`
from this series, they're the same.

The box:

```text
# yashchik.txt — lines with answers: warehouse and password are keys, none is a lookalike; code fills {braces}
warehouse | sklad.token={key}
warehouse | {"vhod": "{key}"}
warehouse | Authorization: Bearer {key}
warehouse | https://sklad.example/zerno?k={key}
warehouse | INSERT INTO sklad VALUES ('{key}');
warehouse | 10:05 warehouse answered 200 to {key}
password  | baza.password={password}
password  | {"secret": "{password}"}
password  | postgres://lavka:{password}@baza.example/menu
password  | mysql -u lavka -p{password} menu
none      | sort.key=ostatok-na-sklade
none      | login.password=vvedite-parol
none      | idempotency.key={uuid}
none      | cache.key={sha}
none      | sklad.token=gorod_primerprimerprimerprimer000000
none      | Merge commit {sha}
none      | order {uuid} is packed
none      | menu image, checksum sha256:{sha}{sha}
none      | the old key used to look like {typo}
none      | We change the warehouse key once a year.
```

How it's read and filled in:

```java
// src/main/java/example/vorota/Box.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Random;
import java.util.UUID;
import java.util.function.Supplier;
import java.util.stream.IntStream;

/** The box with answers: for every line, it's known in advance whether there's a key in it. */
record Box(List<Line> lines) {

    static final String NOT_A_KEY = "none";

    /** A line in the box: its number, its kind, and the text to search. */
    record Line(int number, String kind, String text) {

        boolean isKey() {
            return !kind.equals(NOT_A_KEY);
        }
    }

    static Box read(Path file) {
        try {
            return of(Files.readAllLines(file));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** Values are filled in here, so there are no keys in git. The seed is fixed: the same box for all. */
    static Box of(List<String> rows) {
        Random random = new Random(15);
        List<String> samples = rows.stream().filter(row -> !row.isBlank() && !row.startsWith("#")).toList();
        return new Box(IntStream.range(0, samples.size()).mapToObj(i -> {
            String[] part = samples.get(i).split("\\s*\\|\\s*", 2);
            return new Line(i + 1, part[0], fill(part[1], random));
        }).toList());
    }

    List<String> kinds() {
        return lines.stream().filter(Line::isKey).map(Line::kind).distinct().toList();
    }

    private static String fill(String text, Random random) {
        String filled = replace(text, "{key}", () -> CityKey.issue(random));
        filled = replace(filled, "{typo}", () -> typo(CityKey.issue(random)));
        filled = replace(filled, "{password}", () -> CityKey.issue(random).substring(6, 22));
        filled = replace(filled, "{uuid}", () -> new UUID(random.nextLong(), random.nextLong()).toString());
        return replace(filled, "{sha}",
                () -> "%016x%016x%08x".formatted(random.nextLong(), random.nextLong(), random.nextInt()));
    }

    private static String replace(String text, String what, Supplier<String> value) {
        String result = text;
        while (result.contains(what)) {
            int at = result.indexOf(what);
            result = result.substring(0, at) + value.get() + result.substring(at + what.length());
        }
        return result;
    }

    private static String typo(String key) {
        return key.substring(0, key.length() - 1) + (key.endsWith("a") ? "b" : "a");
    }
}
```

The table:

```java
// src/main/java/example/vorota/ScannerTable.java
package example.vorota;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import java.util.stream.Collectors;

/** Scanners on one box: how many keys each one found and how many false alarms it raised. */
public class ScannerTable {

    /** One scanner's result: which lines of the box set it off. */
    record Alarms(String name, Set<Integer> lines) {

        static Alarms of(KeyScanner scanner, Box box) {
            return new Alarms(scanner.name(), box.lines().stream()
                    .filter(line -> !scanner.find(line.text()).isEmpty())
                    .map(Box.Line::number)
                    .collect(Collectors.toCollection(TreeSet::new)));
        }

        Alarms with(Alarms other) {
            Set<Integer> both = new TreeSet<>(lines);
            both.addAll(other.lines);
            return new Alarms("together", both);
        }

        long found(Box box) {
            return box.lines().stream().filter(line -> line.isKey() && lines.contains(line.number())).count();
        }

        long found(Box box, String kind) {
            return box.lines().stream()
                    .filter(line -> line.kind().equals(kind) && lines.contains(line.number()))
                    .count();
        }

        long inVain(Box box) {
            return lines.size() - found(box);
        }
    }

    static String table(Box box, List<Alarms> scanners) {
        StringBuilder out = new StringBuilder("%-12s".formatted(""));
        box.kinds().forEach(kind -> out.append("%-11s".formatted(kind)));
        out.append("%-7s%-10s%s%n".formatted("false", "recall", "precision"));
        for (Alarms alarms : scanners) {
            out.append("%-12s".formatted(alarms.name()));
            for (String kind : box.kinds()) {
                long all = box.lines().stream().filter(line -> line.kind().equals(kind)).count();
                out.append("%-11s".formatted(alarms.found(box, kind) + " of " + all));
            }
            long keys = box.lines().stream().filter(Box.Line::isKey).count();
            out.append("%-7d%-10s%s%n".formatted(alarms.inVain(box),
                    percent(alarms.found(box), keys), percent(alarms.found(box), alarms.lines().size())));
        }
        return out.toString();
    }

    /** Keys the old scanner found and the new one didn't: switching loses them. */
    static Set<Integer> lost(Box box, Alarms old, Alarms fresh) {
        return box.lines().stream()
                .filter(line -> line.isKey() && old.lines().contains(line.number()))
                .map(Box.Line::number)
                .filter(number -> !fresh.lines().contains(number))
                .collect(Collectors.toCollection(TreeSet::new));
    }

    /** Keys nobody said a word about. Only the answers in the box can tell you they're there. */
    static Set<Integer> unseen(Box box, List<Alarms> scanners) {
        return box.lines().stream()
                .filter(Box.Line::isKey)
                .map(Box.Line::number)
                .filter(number -> scanners.stream().noneMatch(alarms -> alarms.lines().contains(number)))
                .collect(Collectors.toCollection(TreeSet::new));
    }

    private static String percent(long part, long all) {
        return all == 0 ? "—" : Math.round(100.0 * part / all) + "%";
    }

    /** With no arguments, our own two scanners. To add a ready-made one: name=file with its line numbers. */
    public static void main(String[] args) throws IOException {
        Box box = Box.read(Path.of("yashchik.txt"));
        Files.createDirectories(Path.of("target"));
        Files.write(Path.of("target/yashchik.txt"), box.lines().stream().map(Box.Line::text).toList());

        Alarms byName = Alarms.of(new ByName(), box);
        Alarms byShape = Alarms.of(new ByShape(), box);
        List<Alarms> scanners = new ArrayList<>(List.of(byName, byShape, byName.with(byShape)));
        for (String arg : args) {
            String[] part = arg.split("=", 2);
            scanners.add(new Alarms(part[0], Files.readAllLines(Path.of(part[1])).stream()
                    .map(Integer::valueOf).collect(Collectors.toCollection(TreeSet::new))));
        }
        System.out.print(table(box, scanners));
        System.out.println("replacing 'by name' with 'by shape' loses lines " + lost(box, byName, byShape));
        System.out.println("nobody found: " + unseen(box, scanners));
    }
}
```

The test that keeps the count:

```java
// src/test/java/example/vorota/ScannerTableTest.java
package example.vorota;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import org.junit.jupiter.api.Test;

import example.vorota.ScannerTable.Alarms;

import static org.assertj.core.api.Assertions.assertThat;

/** The box and the table: answers and lookalikes in place, no repeats, and the count as recorded. */
class ScannerTableTest {

    private static final Path FILE = Path.of("yashchik.txt");

    private final Box box = Box.read(FILE);
    private final Alarms byName = Alarms.of(new ByName(), box);
    private final Alarms byShape = Alarms.of(new ByShape(), box);

    @Test
    void lookalikesAreNoFewerThanKeys() {
        long keys = box.lines().stream().filter(Box.Line::isKey).count();

        assertThat(keys).isPositive();
        assertThat(box.lines().size() - keys).as("lines with the answer 'none'").isGreaterThanOrEqualTo(keys);
    }

    @Test
    void everySampleIsThereOnce() throws IOException {
        assertThat(Files.readAllLines(FILE)).doesNotHaveDuplicates();
    }

    @Test
    void countsAreTheRecordedOnes() {
        String table = ScannerTable.table(box, List.of(byName, byShape));

        assertThat(table.lines().map(line -> line.replaceAll(" {2,}", " | ")))
                .containsExactly(" | warehouse | password | false | recall | precision",
                        "by name | 1 of 6 | 2 of 4 | 5 | 30% | 38%",
                        "by shape | 6 of 6 | 0 of 4 | 0 | 60% | 100%");
    }

    @Test
    void switchingLosesPasswords() {
        assertThat(ScannerTable.lost(box, byName, byShape)).containsExactly(7, 8);
        assertThat(ScannerTable.unseen(box, List.of(byName, byShape))).containsExactly(9, 10);
    }
}
```

The warehouse key and the two scanners:

```java
// src/main/java/example/vorota/CityKey.java
package example.vorota;

import java.nio.charset.StandardCharsets;
import java.util.Random;
import java.util.random.RandomGenerator;
import java.util.zip.CRC32;

/** A city warehouse key: the gorod_ prefix, 24 random characters, and 6 checksum characters. */
final class CityKey {

    private static final String PREFIX = "gorod_";
    private static final String ABC = "abcdefghjkmnpqrstuvwxyz23456789";   // no lookalikes: i, l, o, 0, 1
    private static final int RANDOM = 24;
    private static final int SUM = 6;

    private CityKey() {
    }

    /** The warehouse issues a new key. */
    static String issue(RandomGenerator random) {
        StringBuilder key = new StringBuilder(PREFIX);
        for (int i = 0; i < RANDOM; i++) {
            key.append(ABC.charAt(random.nextInt(ABC.length())));
        }
        return key + sum(key.toString());
    }

    /** Does the checksum match? Whether the key still works, only the warehouse knows. */
    static boolean sumMatches(String key) {
        int start = key.length() - SUM;
        return key.substring(start).equals(sum(key.substring(0, start)));
    }

    /** CRC32 in the key's letters. Six characters hold a remainder, not the whole sum: enough for typos. */
    private static String sum(String text) {
        CRC32 crc = new CRC32();
        crc.update(text.getBytes(StandardCharsets.UTF_8));
        long rest = crc.getValue();
        StringBuilder sum = new StringBuilder();
        for (int i = 0; i < SUM; i++) {
            sum.append(ABC.charAt((int) (rest % ABC.length())));
            rest /= ABC.length();
        }
        return sum.toString();
    }

    /** Not a real key: the seed is fixed, so everyone gets the same one. A real key needs SecureRandom. */
    public static void main(String[] args) {
        System.out.println(issue(new Random(14)));
    }
}
```

```java
// src/main/java/example/vorota/KeyScanner.java
package example.vorota;

import java.util.List;

/** A secret scanner: which pieces of text it takes for keys. */
interface KeyScanner {

    String name();

    List<String> find(String text);
}
```

```java
// src/main/java/example/vorota/ByName.java
package example.vorota;

import java.util.List;
import java.util.regex.Pattern;

/** Knows a key by its neighbor: the word key, token, password, or secret, and a value after it. */
final class ByName implements KeyScanner {

    private static final Pattern NAMED = Pattern.compile(
            "(?i)(?:key|token|password|secret)[\"']?\\s*[=:]\\s*[\"']?([\\w.-]{10,})");

    @Override
    public String name() {
        return "by name";
    }

    @Override
    public List<String> find(String text) {
        return NAMED.matcher(text).results().map(found -> found.group(1)).toList();
    }
}
```

```java
// src/main/java/example/vorota/ByShape.java
package example.vorota;

import java.util.List;
import java.util.regex.MatchResult;
import java.util.regex.Pattern;

/** Knows a key by the key itself: prefix, length, letters, and checksum. The neighbors don't matter. */
final class ByShape implements KeyScanner {

    private static final Pattern SHAPE = Pattern.compile("\\bgorod_[a-hjkmnp-z2-9]{30}\\b");

    @Override
    public String name() {
        return "by shape";
    }

    @Override
    public List<String> find(String text) {
        return SHAPE.matcher(text).results()
                .map(MatchResult::group)
                .filter(CityKey::sumMatches)                     // right shape, wrong checksum: not a key
                .toList();
    }
}
```
