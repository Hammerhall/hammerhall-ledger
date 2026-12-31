# Your own API key format: a prefix, a checksum, and a rule for a secret scanner

> "Cargo and Keys" · Article 10 · 30 min read
>
> **Who it's for.** Your service issues keys, one of them ended up in
> a README, and the secret scanner said nothing. For Parts 1 and 2, JDK 25 is
> enough. For the rule in Part 3, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** Why a scanner recognizes a key in one place and doesn't
> see it in another; how to design a key that gets recognized everywhere;
> a rule for the gate, and the same rule for a ready-made scanner.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why a key needs a maker's mark

A key to the city warehouse sat in a README for half a year: someone had
pasted a real one into the example request. All that time, the secret scanner
ran on every pull request and never once went red.

It wasn't broken. Here's one and the same key in ten places, and two ways to
look for it. Take five files from "The full example": `CityKey`, `KeyScanner`,
`ByName`, `ByShape`, and `TenPlaces`. Put them at the paths in their first
lines in the `vorota` folder, or, if you don't have the sandbox, in an empty
one. There's nothing to build; Java can handle it by itself:

```bash
java src/main/java/example/vorota/TenPlaces.java
```

```
                    by name   by shape
settings            found     found
YAML                found     found
Java code           found     found
JSON                found     found
README              —         found
request header      —         found
URL                 —         found
SQL                 —         found
command argument    —         found
log                 —         found
found (of 10)       4         10
```

The "by name" scanner is like the one that said nothing. It expects a word
like `token` or `key` next to the key, and in a README, there's no such word.
The "by shape" scanner looks at the key itself and doesn't need any neighbors.

But the only things you can recognize by shape are the ones that have a shape.
Twenty random letters are no different from an order number.

If you came here for a single answer, this is it. Start every key with
a prefix of your own, end it with a checksum, and write the scanner one rule
for that shape. Reissue the keys you handed out earlier: nobody will find
those by shape.

In the city, the blacksmith does the same thing and stamps a maker's mark on
the head of every warehouse key. A guard who picks up a key like that on the
road knows right away whose it is and where to run to have the lock changed.
With an unmarked key, all you can do is guess.

🔑 A scanner recognizes whatever makes a key different from a random string.
Give it a difference.

The key in these experiments isn't real, and it doesn't open anything. It's
not in the article or in the example's files: the code puts it together at run
time. The short snippets leave out the `import` lines; the complete files are
in "The full example".

---

## Part 1. How a key gets recognized

### Three signs

There are many scanners, but only three signs they go by. Here's how they're
listed in the documentation of detect-secrets, an open-source scanner from
Yelp:

* **by name**: next to the key, there's the word `password`, `secret`, or
  something like it;
* **by randomness**: the string is too disorderly to be a word. The measure of
  disorder is called **entropy**;
* **by shape**: the key has a structure, and a regular expression describes
  it.

Each sign is blind in its own way:

| sign | what it finds | where it gets things wrong |
|---|---|---|
| name | `sklad.token=…` | says nothing in a README or a URL, makes noise on `sort.key=…` |
| randomness | a long random string | makes noise on commit SHAs, numbers, and file checksums |
| shape | a key of a familiar kind, wherever it is | says nothing about a kind nobody has described to it |

Ready-made scanners use all three at once. Some come with more than two
hundred shapes, but those are the shapes of well-known services. There's
nothing in there about your service's keys. That leaves the name and the
randomness.

### What a scanner by name sees

The whole scanner is one expression:

```java
private static final Pattern NAMED = Pattern.compile(
        "(?i)(?:key|token|password|secret)[\"']?\\s*[=:]\\s*[\"']?([\\w.-]{10,})");
```

First a word from the list, then `=` or `:`, then at least ten characters in
a row. The header `Authorization: Bearer …` has no word from the list in it,
and the key slips by.

It's tempting to add to the list: `bearer` today, `vhod` tomorrow, and the day
after, the `k` from the URL. There'll be no end to it. In a log, the key has
no name at all, and every new word brings false alarms (Article 1).

### What randomness doesn't solve

Entropy is measured in bits per character: the more varied the characters in
a string, the higher it is. You'd think a key would stand out. Let's work it
out for four strings:

| string | bits per character |
|---|--:|
| a city warehouse key, 36 characters | 4.4 |
| `AbstractAnnotationConfigDispatcherServletInitializer`, a class from Spring | 4.1 |
| `25b5ae142ed8dd068295ed16bbb93f0562ed9a8a`, a commit SHA | 3.7 |
| `ostatok-na-sklade-zerna-i-moloka`, the name of a setting | 3.6 |

The key is ahead, but not by much. Set the threshold to 3.5, and the scanner
will raise the alarm on all four. Set it to 4.2, and the extras go away, but
so do short secrets: a password of ten characters never gets above 3.3. That's
why ready-made scanners ask for one more condition: a name next to it, or
quotes around it.

### What the ready-made scanners answered

Spread the same ten places across files and run any scanner on them; it's
a minute's work. On December 25, 2026, two open-source scanners, Gitleaks
8.30.1 and detect-secrets 1.5.0, were tested this way with their default
settings. One recognized the key in four places out of ten, the other in none.

There's nothing wrong with either of them. Nobody had told them what a key to
the city warehouse looks like.

⚠️ The trap here is the color green. The scanner is installed, the run is
green, and it looks as if your own keys are being watched. Check that with
a bad sample (Article 2): put together a key of your own kind that isn't real,
and send it in a trial pull request. A README is a better place for it than
a settings file, where the name would help.

---

## Part 2. A key that gets recognized

A key to the city warehouse is put together from three parts. Here's
a placeholder, cut into them:

```text
gorod_      primerprimerprimerprimer   000000
prefix      24 random characters       checksum, 6 characters
```

### The prefix says whose it is

A **prefix** is a few fixed characters at the start of a key. For the city
warehouse, that's `gorod_`. A random string won't start with it, so you can
search without looking at the neighbors.

The technique isn't new. GitHub switched to tokens like this in April 2021:
they start with three letters and an underscore, and the letters tell you what
kind of token it is. In September of the same year, npm did the same. The
underscore is a smart choice, and GitHub explained why:

* standard Base64 doesn't have that character, so the prefix won't come up by
  itself in a random string in that encoding;
* a double-click selects the whole token, and nothing gets lost when it's
  copied.

The prefix isn't only for the scanner. The on-call engineer sees `gorod_…` in
a log and knows which warehouse has to revoke the key. If you have several
kinds of keys, give each one its own prefix.

⚠️ Don't put the client's name, the expiration date, or the permissions in the
prefix. Anyone who comes across the key will see it.

💡 There's a ready-made standard, too, RFC 8959. A key that follows it starts
with `secret-token:`, and any program can tell that what it's looking at is
a secret. A prefix like that doesn't show whose it is.

### The middle holds the line

After the prefix come 24 random characters. They're the only thing that
protects the key from being guessed:

```java
static String issue(RandomGenerator random) {
    StringBuilder key = new StringBuilder(PREFIX);
    for (int i = 0; i < RANDOM; i++) {
        key.append(ABC.charAt(random.nextInt(ABC.length())));
    }
    return key + sum(key.toString());
}
```

`ABC` is a string of 31 characters. It doesn't have `i`, `l`, `o`, `0`, or
`1`: people mix those up when they read a key aloud or copy it off a screen.
That leaves fewer characters, but there are still enough: 24 positions with 31
characters each make 118 bits, and that's too many to try.

🔴 In the experiment, the random numbers come from `Random` with a fixed seed,
so that your output matches the article. That's not how you issue a real key:
whoever knows the seed knows the key. Pass a `SecureRandom` object to `issue`;
you won't have to change the code.

### The checksum catches a typo

The last six characters aren't random. They're computed from everything in
front of them:

```java
CRC32 crc = new CRC32();
crc.update(text.getBytes(StandardCharsets.UTF_8));
long rest = crc.getValue();
StringBuilder sum = new StringBuilder();
for (int i = 0; i < SUM; i++) {
    sum.append(ABC.charAt((int) (rest % ABC.length())));
    rest /= ABC.length();
}
```

`CRC32` is a fast **checksum**; it's in the standard library of almost any
language. The loop turns the number into the same 31 characters. GitHub and
npm do the same: the last six characters of their tokens are a CRC32. The
description of GitLab's new tokens has the same checksum.

What's it for if there's already a prefix? People write the prefix in places
where there's no key, too: in documentation, in tests, in the scanner's own
rule. The checksum tells you whether it's a key or a string that looks like
one. Checking it takes no network and no database; the key itself is enough.

The checksum notices a typo, too. The `CityKeyTest` test takes a key and
changes one character in it at a time, in every possible way. That makes 900
keys with a typo, and the checksum didn't match in any of them.

### The checksum doesn't guard the warehouse

⚠️ It's no protection against a thief. Anyone who has read this code can
compute a CRC32 and put together a string where everything matches. It won't
open anything: the warehouse never issued a key like that.

Each question about a key goes to someone different:

| question | who answers |
|---|---|
| whose is it, and where do I go to have it revoked | the prefix |
| is it a key or a string that looks like one | the checksum |
| does it work right now | only the warehouse: it has the list of the keys it issued |

So a scanner with a checksum can say "this is a key" with confidence, but it
can't say "active" or "revoked."

---

## Part 3. A rule for the shape

### A scanner by shape

```java
private static final Pattern SHAPE = Pattern.compile("\\bgorod_[a-hjkmnp-z2-9]{30}\\b");
…
return SHAPE.matcher(text).results()
        .map(MatchResult::group)
        .filter(CityKey::sumMatches)                     // right shape, wrong checksum: not a key
        .toList();
```

* `\\b` on both sides is a word boundary. A piece of a longer string won't
  pass for a key;
* `[a-hjkmnp-z2-9]` is the same characters as in `ABC`, with holes where `i`,
  `l`, and `o` would be;
* `{30}` is 24 random characters and six checksum characters.

This is the second place where the shape is written down, even though
`CityKey` knows it. That's on purpose. In real life, one program issues the
key, another one looks for it, and they share no code. If they drift apart,
nobody will say so, and that's why the scanner's sample is put together by the
same code that issues the keys.

### The KeyByShape rule

The rule goes through the files the pull request delivered, line by line:

```java
List<String> lines = request.text(file).lines().toList();
for (int i = 0; i < lines.size(); i++) {
    for (String key : SCANNER.find(lines.get(i))) {
        found.add(file + ", line " + (i + 1) + ": gorod_…");     // but not the key itself
    }
}
```

Now you need the sandbox. Take the remaining files from "The full example",
build the gate, and ask it about a shop with a key in its README:

```bash
mvn verify
bash lavka-klejmo.sh
export PR_TITLE="How to order beans" PR_DESCRIPTION="An example request for new shops"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
Done: target/lavka, branches main and work
green · no .env file — files checked: 1
green · no WIP mark
green · no conflict markers — settings files checked: 0
red · no warehouse key — keys to revoke: 1
  README.md, line 5: gorod_…
Result: red
```

The README has an example request, a `curl` with an `Authorization` header.
There's no word from the list nearby, but the rule found the key: the file and
the line are named, and the key itself isn't printed. Why the reason says
"revoke" and not "remove," and what stays behind in old commits, is covered
elsewhere in the series.

### The samples

| what was delivered | answer |
|---|---|
| a placeholder in a README | green |
| a key whose checksum doesn't match | green |
| a key in a README | red, line 3 |
| the same key in JSON, under the name `vhod` | red, line 1 |
| nothing | not checked |

The first two samples matter more than the others here. A rule that goes red
on every line with `gorod_` in it will be turned off within a week: the
warehouse's documentation has a line like that on every page.

The placeholder is the string `gorod_primerprimerprimerprimer000000`. It has
an `i` and a zero in it, and keys never do. So neither the rule nor a person
will take it for a key. It's worth inventing a placeholder like this right
away, along with the format, and using it in every example.

⚠️ There must be no valid-looking key in the test file, even one that isn't
real: any scanner that knows the shape will go red on it. The sample is put
together at run time:

```java
private static final String ISSUED = CityKey.issue(new Random(14));       // built here, not written in
```

### The same rule for a ready-made scanner

Your own rule in the sandbox shows how it works. In a real repository, it's
easier to add the shape to the scanner you already have. Here's what it looks
like in Gitleaks:

```toml
# fragment: .gitleaks.toml
[extend]
useDefault = true                                   # the default rules stay

[[rules]]
id = "gorod-sklad"
description = "City warehouse key: gorod_, 24 characters, and 6 checksum characters"
regex = '''\bgorod_[a-hjkmnp-z2-9]{30}\b'''
keywords = ["gorod_"]                               # without this word, the text isn't scanned
```

Others have a place for a shape of your own, too:

| what you search with | where to put the shape |
|---|---|
| Gitleaks and its successor, Betterleaks | `[[rules]]` in the settings file |
| detect-secrets | a Python class that extends `RegexBasedDetector`; you plug it in with the `-p` flag |
| TruffleHog | the `detectors` section in `config.yaml` |
| GitHub itself | a custom pattern: for organizations on a paid plan with Secret Protection |

With a rule like this, each of those two scanners recognized the key in all
ten places.

⚠️ There are two ways to get this file wrong, and either way, the scanner says
nothing. Forget `[extend]`, and your rule will replace all the others, so the
scanner will stop seeing other services' keys. Make a typo in `keywords`, and
your rule will never get its turn. That's why a change to the settings is
always followed by a bad sample.

A regular expression can't compute a checksum. A ready-made scanner will go
red even on a key with a typo in it; your own rule won't. That's the sensible
side to err on: someone will look into an extra alarm, but nobody will notice
a miss (Article 1).

---

## Part 4. What it costs

### Old keys stay unmarked

The shape goes to the keys issued tomorrow. The scanner still says nothing
about yesterday's keys. When npm introduced its new format, it asked everyone
to delete their old tokens and issue new ones. The order is this:

1. The service issues keys of the new kind and accepts both.
2. The login log shows who's still coming with an old one. The prefix helps
   here, too: an old key is one without it.
3. The owners of the old keys are given a deadline.
4. On that day, the old ones stop working.

Until step four is done, don't take away the rule that goes by name. Without
it, nobody will see yesterday's keys.

### Strangers see the prefix, too

Whoever finds the key will know right away what it's for. That's the price,
and it's a small one: a stranger can find the lock for a key without a hint,
and without the prefix, your own people won't recognize anything.

The prefix can work for you, too. GitHub has a program for services that issue
keys: the service tells GitHub the shape, and GitHub looks for it in public
repositories and warns the service's owner. Its advice includes the same three
parts: a prefix of your own, a random middle, and a 32-bit checksum.

### A shape is for the long run

The key has grown to 36 characters. Check that it fits in the database column
and in the form field. After that, the scanner, the documentation, and your
clients' programs will learn the shape, and you won't be able to change it
quietly anymore. If you need a different length, start a new prefix and let
the old one live out its days.

### Who this won't help

You can't give a prefix to a password a person made up: there, all you have is
the name and the randomness. You can't give one to other services' keys,
either: they have a shape of their own, and ready-made scanners know many of
them. And if your service issues keys to ten programs next door and none of
them ever goes outside, reissuing them may cost more than it's worth. In that
case, introduce the shape for new ones only.

---

## Break it yourself

Start with the finished sandbox: it's all green. After each break, put
everything back the way it was.

**1. Stop comparing the checksum.** In `ByShape`, delete the line with
`.filter(CityKey::sumMatches)` and run `mvn verify`. One sample goes red,
"right shape, wrong checksum":

```
expected: 
  Verdict[color=GREEN, reason=files checked: 1]
 but was: 
  Verdict[color=RED, reason=keys to revoke: 1
    README.md, line 1: gorod_…]
```

That's a false alarm. The bad samples didn't notice it: they're supposed to be
red.

**2. Make a typo in the prefix.** In `ByShape`, write `gorid_` instead of
`gorod_`. Both bad samples go red, and so does `CityKeyTest`:

```
expected: 
  Verdict[color=RED, reason=keys to revoke: 1
    README.md, line 3: gorod_…]
 but was: 
  Verdict[color=GREEN, reason=files checked: 1]
```

The scanner still works and is still green; it's just looking for something
that doesn't exist. The samples noticed because their key is put together by
`CityKey`, not by the author of the rule.

**3. Print the finding.** In `KeyByShape`, replace `": gorod_…"` with
`": " + key`. It's handier for the author: you can see which key to look for.
Run `mvn verify` and look at the refusal:

```
expected: 
  Verdict[color=RED, reason=keys to revoke: 1
    README.md, line 3: gorod_…]
 but was: 
  Verdict[color=RED, reason=keys to revoke: 1
    README.md, line 3: gorod_3…]
```

Where the last ellipsis is, you'll see the whole key. The rule that was
looking for a leak has become a leak: everyone who can see the run can read
the log.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. Why did the scanner by name recognize the key in YAML but not in the
   README?
2. A ready-made scanner knows hundreds of shapes. Why does it say nothing
   about your service's key?
3. Which question does the prefix answer, and which one does the checksum
   answer?
4. The checksum matches. Why doesn't that mean the key works?
5. Why does the placeholder have a letter in it that keys never have?
6. Why is the shape written down twice, in `CityKey` and in `ByShape`, and
   what catches a difference between them?
7. A rule of your own has appeared in the scanner's settings, and the run is
   green. Name two reasons not to believe it right away.
8. Why keep the rule that goes by name even when new keys already come with
   a prefix?

---

## What's next

Now there are two scanners, and they find different things. Next in the
series: how to compare them on your own samples, how many keys each one
missed, and how many times it raised a false alarm.

## Sources

* [GitHub: Behind GitHub's new authentication token formats](https://github.blog/engineering/platform-security/behind-githubs-new-authentication-token-formats/):
  what the prefix, the underscore, and the checksum are for;
* [GitHub: Announcing npm's new access token format](https://github.blog/security/announcing-npms-new-access-token-format/):
  the same at npm, and the request to reissue old tokens;
* [GitLab: Routable Tokens](https://handbook.gitlab.com/handbook/engineering/architecture/design-documents/cells/routable_tokens/):
  the structure of a token whose checksum covers the prefix, too;
* [GitHub: Secret scanning partner program](https://docs.github.com/en/code-security/tutorials/secret-scanning-partner-program):
  advice for those who issue keys;
* [RFC 8959](https://www.rfc-editor.org/rfc/rfc8959.html): the `secret-token:`
  prefix as a standard;
* [detect-secrets](https://github.com/Yelp/detect-secrets): the three signs
  used to look for a secret;
* [Gitleaks](https://github.com/gitleaks/gitleaks): all the fields of a custom
  rule.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

All the files from Article 2 stay as they were, except `Gate` and
`ControlTest`. The new ones are `CityKey`, `KeyScanner`, `ByName`, `ByShape`,
`TenPlaces`, `KeyByShape`, `CityKeyTest`, and `lavka-klejmo.sh`.

The key and the two scanners:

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

The experiment from the start of the article:

```java
// src/main/java/example/vorota/TenPlaces.java
package example.vorota;

import java.util.List;
import java.util.Random;

/** The same key in ten places: who will recognize it. */
public class TenPlaces {

    record Place(String name, String text) {
    }

    private static final List<Place> PLACES = List.of(
            new Place("settings", "sklad.token=%s"),
            new Place("YAML", "sklad:\n  key: %s\n"),
            new Place("Java code", "String token = \"%s\";"),
            new Place("JSON", "{\"token\": \"%s\"}"),
            new Place("README", "We open the warehouse with %s and change it once a year."),
            new Place("request header", "Authorization: Bearer %s"),
            new Place("URL", "https://sklad.example/zerno?k=%s"),
            new Place("SQL", "INSERT INTO sklad VALUES ('%s');"),
            new Place("command argument", "bash zavezti.sh %s"),
            new Place("log", "10:05 warehouse answered 200 to %s"));

    public static void main(String[] args) {
        String key = CityKey.issue(new Random(14));
        List<KeyScanner> scanners = List.of(new ByName(), new ByShape());
        System.out.printf("%-20s%-10s%s%n", "", scanners.get(0).name(), scanners.get(1).name());
        int[] found = new int[scanners.size()];
        for (Place place : PLACES) {
            StringBuilder row = new StringBuilder("%-20s".formatted(place.name()));
            for (int i = 0; i < scanners.size(); i++) {
                boolean yes = scanners.get(i).find(place.text().formatted(key)).contains(key);
                row.append("%-10s".formatted(yes ? "found" : "—"));
                found[i] += yes ? 1 : 0;
            }
            System.out.println(row.toString().stripTrailing());
        }
        System.out.printf("%-20s%-10d%d%n", "found (of " + PLACES.size() + ")", found[0], found[1]);
    }
}
```

The rule for the gate:

```java
// src/main/java/example/vorota/KeyByShape.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;

/** No warehouse key in the pull request, wherever it might be: in settings, in code, or in a README. */
public class KeyByShape implements Rule {

    private static final KeyScanner SCANNER = new ByShape();

    @Override
    public String name() {
        return "no warehouse key";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = request.changedFiles();
        List<String> found = new ArrayList<>();
        for (String file : files) {
            List<String> lines = request.text(file).lines().toList();
            for (int i = 0; i < lines.size(); i++) {
                for (String key : SCANNER.find(lines.get(i))) {
                    found.add(file + ", line " + (i + 1) + ": gorod_…");     // but not the key itself
                }
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("files checked: " + files.size());
        }
        return Verdict.red("keys to revoke: " + found.size() + "\n  " + String.join("\n  ", found));
    }
}
```

In `Gate`, only the list of rules has changed:

```java
// src/main/java/example/vorota/Gate.java
package example.vorota;

import java.io.PrintStream;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import example.vorota.Verdict.Color;

/** The gate: asks every rule, prints every answer, and replies with a single exit code. */
public class Gate {

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers(),
            new KeyByShape());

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
        out.println("Result: " + total.word);
        return total;
    }

    /** The rule crashed, so it checked nothing. */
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

`ControlTest` gains a key for the samples and five samples:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.nio.file.Path;
import java.util.List;
import java.util.Random;
import java.util.function.Function;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** The gate's control: every rule has samples and answers each one exactly as promised. */
class ControlTest {

    /** A sample: which rule we ask, what's being delivered, and which answer we must get. */
    record Sample(String rule, String cargo, Function<TestRepo, Request> request, Verdict expected) {

        @Override
        public String toString() {
            return rule + ": " + cargo;
        }
    }

    private static final String ISSUED = CityKey.issue(new Random(14));       // built here, not written in
    private static final String SPOILED = ISSUED.substring(0, ISSUED.length() - 1) + "b";

    static final List<Sample> SAMPLES = List.of(
            new Sample("no .env file", "new price and .env.example",
                    lavka -> lavka.commit("menu.txt", "latte 270\n").commit(".env.example", "DB_PASSWORD=\n")
                            .request("Latte 270", ""),
                    Verdict.green("files checked: 2")),
            new Sample("no .env file", ".env file",
                    lavka -> lavka.commit(".env", "DB_PASSWORD=primer\n").request("Settings", ""),
                    Verdict.red("file with passwords: .env")),
            new Sample("no .env file", ".env in a folder with an accented name",
                    lavka -> lavka.commit("café/.env", "DB_PASSWORD=primer\n").request("Settings", ""),
                    Verdict.red("file with passwords: café/.env")),
            new Sample("no .env file", "deletion only",
                    lavka -> lavka.delete("menu.txt").request("No more menu", ""),
                    Verdict.green("files checked: 0")),
            new Sample("no .env file", "nothing delivered",
                    lavka -> lavka.request("Empty", ""),
                    Verdict.notChecked("no files found in the pull request")),

            new Sample("no WIP mark", "finished change",
                    lavka -> lavka.request("Latte 270", "Beans cost more now"),
                    Verdict.green()),
            new Sample("no WIP mark", "WIP in the title",
                    lavka -> lavka.request("WIP: latte 270", ""),
                    Verdict.red("WIP in the title: WIP: latte 270")),
            new Sample("no WIP mark", "WIP in the description",
                    lavka -> lavka.request("Latte 270", "WIP, the price isn't settled yet"),
                    Verdict.red("WIP in the description")),
            new Sample("no WIP mark", "title not passed",
                    lavka -> lavka.request(null, null),
                    Verdict.notChecked("title or description not passed")),

            new Sample("no conflict markers", "ordinary settings",
                    lavka -> lavka.commit("config/kassa.yml", "nds: 20\n").request("Till", ""),
                    Verdict.green("settings files checked: 1")),
            new Sample("no conflict markers", "marker in the till settings",
                    lavka -> lavka.commit("config/kassa.yml", "<<<<<<< HEAD\nnds: 20\n").request("Till", ""),
                    Verdict.red("leftover conflict marker: config/kassa.yml")),

            new Sample("no warehouse key", "placeholder in README",
                    lavka -> lavka.commit("README.md", "Key: gorod_primerprimerprimerprimer000000\n")
                            .request("How to order", ""),
                    Verdict.green("files checked: 1")),
            new Sample("no warehouse key", "right shape, wrong checksum",
                    lavka -> lavka.commit("README.md", "Key: " + SPOILED + "\n").request("How to order", ""),
                    Verdict.green("files checked: 1")),
            new Sample("no warehouse key", "key in README",
                    lavka -> lavka.commit("README.md", "# Warehouse\n\nKey: " + ISSUED + "\n")
                            .request("How to order", ""),
                    Verdict.red("keys to revoke: 1\n  README.md, line 3: gorod_…")),
            new Sample("no warehouse key", "the same key in JSON",
                    lavka -> lavka.commit("config/sklad.json", "{\"vhod\": \"" + ISSUED + "\"}\n")
                            .request("Warehouse", ""),
                    Verdict.red("keys to revoke: 1\n  config/sklad.json, line 1: gorod_…")),
            new Sample("no warehouse key", "nothing delivered",
                    lavka -> lavka.request("Empty", ""),
                    Verdict.notChecked("no files found in the pull request")));

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample, @TempDir Path dir) {
        assertThat(Gate.RULES).as("gate rules").extracting(Rule::name).contains(sample.rule());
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
            assertThat(colors).as("samples for rule '%s'", rule.name()).contains(Color.GREEN, Color.RED);
        }
    }
}
```

```java
// src/test/java/example/vorota/CityKeyTest.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/** The checksum in a key: it matches in an issued key and doesn't in a key with a typo. */
class CityKeyTest {

    private final String key = CityKey.issue(new Random(14));

    @Test
    void issuedKeyIsRecognised() {
        assertThat(new ByShape().find("key: " + key + ".")).containsExactly(key);
    }

    @Test
    void oneTypoIsEnough() {
        List<String> typos = new ArrayList<>();
        for (int i = "gorod_".length(); i < key.length(); i++) {
            for (char letter : "abcdefghjkmnpqrstuvwxyz23456789".toCharArray()) {
                if (letter != key.charAt(i)) {
                    typos.add(key.substring(0, i) + letter + key.substring(i + 1));
                }
            }
        }

        assertThat(typos).hasSize(900).noneMatch(CityKey::sumMatches);
    }
}
```

The shop where a key got into the README:

```bash
#!/usr/bin/env bash
# lavka-klejmo.sh — builds target/lavka: on work, a warehouse key got into the README
set -euo pipefail

klyuch=$(java src/main/java/example/vorota/CityKey.java)     # no key in the script: the "warehouse" issues it

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "# Shop" >README.md
git add .
git commit -q -m "Shop"

git switch -q -c work
cat >>README.md <<TEKST

Order a bag of beans:

    curl -H "Authorization: Bearer $klyuch" https://sklad.example/zerno
TEKST
git commit -q -a -m "How to order beans"

echo "Done: target/lavka, branches main and work"
```
