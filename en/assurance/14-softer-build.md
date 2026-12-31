# The build is green, but the tests never ran: `skipTests`, a threshold, and a line in `pom.xml`

> "When the Build Lies" · Article 14 · 30 min read
>
> **Who it's for.** The log says `BUILD SUCCESS`, but it turns out the tests
> never ran. Or a change to `pom.xml` has come to you for review. For Parts 1
> and 2, JDK 25, Maven, and any project with tests are enough; for the rule in
> Part 3, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** One line that turns the build green over broken code, and
> where to look for it; why making a check softer is sometimes honest; a rule
> that compares "was" with "now" and asks for a reason.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why compare "was" with "now"

Two letters switched places, and the gate stopped noticing a file with
a password. The tests caught the typo right away. Then a line was added to
`pom.xml`, and the build turned green again, though the typo was still there.

See it for yourself. In the sandbox, open `NoEnvFile.java`, and in the last
method, change `name.equals(".env")` to `name.equals(".evn")`. If you don't
have the sandbox, break any line in your own project that a test covers; only
the numbers in the output will be different. Run the build:

```bash
mvn verify
```

```
…
[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0
…
[ERROR] BUILD FAILURE
…
```

Before version 3.10, Maven puts `[INFO]` in front of `BUILD FAILURE`; the
words are the same.

Now add one property to the `<properties>` section of `pom.xml`:

```xml
<!-- fragment: pom.xml, inside <properties> -->
<skipTests>true</skipTests>
```

Leave the code alone and run the same command:

```bash
mvn verify
```

```
…
[INFO] Tests are skipped.
…
[INFO] BUILD SUCCESS
…
```

The typo hasn't gone anywhere. Ask the gate about the **shop**, a small git
repository for experiments. It's built by the `lavka.sh` script from Article
2, and on its `work` branch there's a `.env` with a password. Look at the line
about that file; if you don't have the sandbox, just look at the output:

```bash
bash lavka.sh
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
Done: target/lavka, branches main and work
green · no .env file — files checked: 3
…
```

The file with the password rode right past a gate that had been built
"successfully."

🔑 Green after a softened check is a different green. The word at the end of
the log hasn't changed, but it used to mean "it builds and it works," and now
it only means "it builds."

If all you need is an answer, here it is. `BUILD SUCCESS` says that no Maven
step failed. Whether the tests ran is higher up in the log: look for
`Tests run:`. If it says `Tests are skipped`, somebody turned them off. Look
for the switch in `pom.xml`, in `.mvn/maven.config`, in the command your CI
starts the build with, and in the parent POM. And if neither line is there,
Maven didn't find any tests: say, the class was named `MenuCheck` instead of
`MenuTest`.

The sandbox is still broken; we'll fix it at the end of Part 1. The short
snippets leave out the `import` lines; the complete files are at the end of
the article. On Windows, run the commands in Git Bash.

---

## Part 1. One line

### What Maven printed

The log of this build has fewer than forty lines, and just one of them says
that the tests didn't run: `Tests are skipped.` It's an ordinary message, not
a warning. In CI, a step like that is as green as it was yesterday, and nobody
has a reason to open its log.

In Maven, the tests are run by the **Surefire** plugin. Before it starts them,
it looks at the `skipTests` property, and `true` tells it "compile the tests,
but don't run them." On their own machines, people sometimes do this in
a hurry: `mvn verify -DskipTests`. The flag lives for one command and affects
one person. A line in `pom.xml` affects everyone, and it lives until somebody
removes it.

### The same line in another file

Remove `skipTests` from `pom.xml` and write it somewhere else:

```bash
mkdir -p .mvn
echo "-DskipTests" >.mvn/maven.config
mvn verify
```

```
…
[INFO] Tests are skipped.
…
[INFO] BUILD SUCCESS
…
```

`.mvn/maven.config` holds flags that Maven adds to every command. What's in
there is usually harmless: `-T3` or `--fail-at-end`. The folder starts with
a dot, so `ls` doesn't show it, and in a pull request like this one, `pom.xml`
hasn't changed at all. So search everywhere at once:

```bash
grep -rnE 'skipTests|skipITs|maven\.test\.' pom.xml .mvn .github
```

```
.mvn/maven.config:1:-DskipTests
```

⚠️ The format of this file has changed. Since Maven 3.9.0, every argument goes
on its own line, and since 3.9.3, lines that start with `#` are comments.
Write `-B -DskipTests` on one line, and Maven 3.9 will stop with
`Unrecognized maven.config file entries`.

### What beats what

The setting can be in several places, and the values compete. Maven's page
about this file doesn't say which one wins, so this order comes from actual
runs, on Maven 3.9.11:

| what's competing | what won |
|---|---|
| a property in `pom.xml` and a flag in the command | the flag |
| a property in `pom.xml` and a line in `maven.config` | the line |
| a line in `maven.config` and a flag in the command | the flag |
| a value inside the plugin's `<configuration>` and a flag | the value in the plugin |

That gives you a one-minute check. Ask for the tests explicitly:

```bash
mvn verify -DskipTests=false
```

```
…
[ERROR] Tests run: 15, Failures: 3, Errors: 0, Skipped: 0
…
[ERROR] BUILD FAILURE
…
```

The flag beat the file, and the typo is visible again.

⚠️ This trick doesn't work for the last row of the table. A flag can't replace
a value written right in the plugin's settings: Maven will answer
`Tests are skipped.` once again.

### Integration tests have their own switch

Tests with a real database are usually run by another plugin, **Failsafe**.
`skipTests` used to turn it off, too. Since version 3.6.0, that property
applies only to Surefire, and Failsafe is left with its own, `skipITs`.
`maven.test.skip` stops both at once: with it, the tests aren't even compiled.

⚠️ You may not have chosen the plugin's version yourself. Boot 4.1.4 gives you
Failsafe 3.5.6, and Boot 4.2.1 gives you 3.6.1. After an update like that, the
old line in `pom.xml` no longer turns off what it used to.

### Put it back

Write `.env` in `NoEnvFile` again. The property in `pom.xml` is already gone,
so all that's left is to remove the file:

```bash
rm .mvn/maven.config
mvn verify
```

```
…
[INFO] Tests run: 15, Failures: 0, Errors: 0, Skipped: 0
…
[INFO] BUILD SUCCESS
…
```

Don't go by the last line; go by `Tests run`. The broken sandbox had the same
last line.

---

## Part 2. When softer is honest

### Five changes

Turning off the tests is the most visible way to make a build softer. Here it
is next to the others:

| what changed | what the log shows | when it makes sense |
|---|---|---|
| tests turned off: `skipTests`, `maven.test.skip` | `Tests are skipped.` | the tests moved to a separate CI job |
| a failed test doesn't fail the build: `maven.test.failure.ignore` | `There are test failures.`, and below it `BUILD SUCCESS` | the build collects reports, and the next step judges by them |
| the coverage threshold was lowered | nothing new | old code that had the best coverage was deleted |
| an exclusion was added | nothing new | the project now has generated code |
| a test was disabled: `@Disabled` | `Skipped: 1` | waiting for a fix in a third-party library, and the date is known |

Two rows out of five don't show up in the log at all. And every one has
a reason in the last column that any reviewer would agree with.

### A threshold that sank on its own

**Coverage** is the share of the code that runs during the tests. A plugin
like JaCoCo measures it and fails the build if it's below the **threshold**.
It's convenient to keep the number as a property; then the plugin's settings
only have a reference to it:

```xml
<!-- fragment: the JaCoCo setting; <coverage.min>60</coverage.min> is in <properties> -->
<minimum>${coverage.min}%</minimum>
```

The name `coverage.min` and the number 60 were picked for the example. Now
imagine a project with two parts:

| part | lines | covered by tests |
|---|--:|--:|
| old warehouse | 1,000 | 850 |
| till | 1,000 | 350 |
| together | 2,000 | 1,200 |

Out of 2,000 lines, 1,200 are covered; that's 60 percent, and the build just
barely passes. Then the warehouse was deleted along with its tests. What's
left is the till, at 35 percent. Nobody wrote anything bad, but the build is
red. Here the threshold has to come down to 35, or old code will be kept alive
for the sake of a number.

Another change looks exactly the same, `60` to `35`: new code was written
without tests, with an hour to go before the release. You can't tell the two
apart in a diff.

### Why not forbid it altogether

A ban will stop both changes. There's no reason to stop the first one, and the
team will soon turn the whole rule off.

A program can see that the build got softer, but it doesn't know why. So the
work is divided. The rule notices the change and asks for the reason in
writing; whether the reason is any good is for a person to decide. One line in
the pull request description is enough:

```text
Softer: the old warehouse was removed along with its tests
```

It'll be read by the reviewer today, and by whoever asks a year from now where
the number 35 came from.

---

## Part 3. The `SameStrictness` rule

### What to compare with

The rule reads the build settings twice: what they were and what they'll
become. "Now" is the head of the branch or, on GitHub, the test merge (Article
1). For "was," you have to go to the commit where the branch left `main`:

```java
String start = Git.run(request.repo(), "merge-base", request.base(), request.head()).strip();
List<String> poms = poms(request);
Set<String> softer = new LinkedHashSet<>();
for (String pom : poms) {
    Strictness was = read(request.repo(), start, pom);               // when the branch left main
    Strictness now = read(request.repo(), request.head(), pom);      // what will be merged
    softer.addAll(now.softerThan(was));
}
```

* `git merge-base` finds the last commit the two branches have in common;
* `poms` is every `pom.xml` on the branch: a project made of modules has many
  of them;
* `Strictness` is the build settings at one commit.

Why not take the tip of `main` for "was"? While you were writing, somebody
could have raised the threshold there to 70. Your branch still has 60, and the
rule would decide that you were the one who lowered it.

There's a second consequence, too. A switch that's been on `main` for a long
time gets into both "was" and "now." Someone else's pull request won't go red
because of it, and that's right: whoever changes the price of a latte
shouldn't have to answer for old decisions.

### How to read the settings

`pom.xml` is read by an XML parser, not by `grep`: it won't mistake
a commented-out switch for a real one. `.mvn/maven.config` is plain lines;
they go into the `flags` map, name and value. After that, you need to know
what beats what:

```java
/** Where Maven will take the value from: a plugin setting beats a flag, a flag beats a property. */
private List<Setting> find(String name) {
    List<Setting> found = new ArrayList<>();
    for (Element element : elements(name)) {
        boolean inPlugin = element.getParentNode().getNodeName().equals("configuration");
        if (inPlugin || !flags.containsKey(name)) {                      // a flag would beat the property
            found.add(new Setting(value(element.getTextContent().strip()), file));
        }
    }
    if (flags.containsKey(name)) {
        found.add(new Setting(flags.get(name), CONFIG));
    }
    return found;
}
```

This is the table from "What beats what" in Part 1, written as code. Without
it, the rule would miss a case like this: `pom.xml` says `true`, the line
`-DskipTests=false` in `maven.config` cancels it, and that's the line somebody
deleted. `pom.xml` is the same to the letter, but the tests don't run anymore.

The `value` method is there for references: instead of `true`, the file may
have `${bystro}`, and the value itself is in the property with that name.

### What counts as softer

```java
for (String name : SWITCHES.keySet()) {
    if (off(name).isPresent() && before.off(name).isEmpty()) {       // it wasn't off before
        found.add(SWITCHES.get(name) + " — " + name + " in " + off(name).get().file());
    }
}
BigDecimal was = before.minimum();
BigDecimal now = minimum();
if (was != null && (now == null || now.compareTo(was) < 0)) {        // compare numbers, not strings
    found.add("threshold: " + was + " → " + (now == null ? "none" : now)
            + " — " + MINIMUM + " in " + (flags.containsKey(MINIMUM) ? CONFIG : file));
}
```

* `SWITCHES` is the list of switches. There are three: `skipTests`,
  `maven.test.skip`, and `maven.test.failure.ignore`. The list is short, just
  for the example; you'll add your own;
* if there's no threshold at all anymore (`now == null`), that counts as
  "lower," too;
* the third check, for new exclusions, works the same way: if there's an
  `<exclude>` that wasn't there before, it gets written down.

If the rule finds anything at all, it looks for a "Softer: …" line in the
description. If there is one, the answer is green; if not, it's red. Either
way, it lists what changed: the reviewer needs that even when it's green.

### Samples

The main ones, out of sixteen:

| what was delivered | answer |
|---|---|
| the threshold went up | green |
| threshold lowered, reason given | green, and it says "60 → 35" |
| tests turned off long ago, back on `main` | green |
| threshold raised on `main` in the meantime | green |
| the switch is in a comment | green |
| the `skipTests` property | red |
| a line in `.mvn/maven.config` | red |
| threshold lowered, and nobody mentions it | red |
| a new exclusion | red |
| `pom.xml` cut off halfway | not checked |

### Ask the gate

Take the remaining files from "The full example" and build the gate. The
`lavka-myagche.sh` script will create a shop with two branches. On the `work`
branch, somebody raised the price and turned off the tests while they were at
it:

```bash
mvn verify
bash lavka-myagche.sh
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
Done: target/lavka, branches main, work, and chistka
green · no .env file — files checked: 2
green · no WIP mark
green · no conflict markers — settings files checked: 0
red · build strictness — softer, and no 'Softer: …' line in the description
  tests: ran → skipped — skipTests in pom.xml
Result: red
```

The description talks about beans, but something else was delivered in
`pom.xml`. On the second branch, `chistka`, the threshold was lowered because
the warehouse was deleted, and the author says so:

```bash
export PR_TITLE="Removed the old warehouse"
export PR_DESCRIPTION="Softer: the old warehouse was removed along with its tests"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main chistka
```

```
…
green · build strictness — softer, reason given: the old warehouse was removed along with its tests
  threshold: 60 → 35 — coverage.min in pom.xml
Result: green
```

If you've added the license rule, the result will be "not checked": there's no
waybill in this shop.

The rule asks git, and it doesn't depend on whether the tests ran. So in the
`check.yml` from Article 1, the last step is all it needs: the pull request
turned off the tests, `mvn verify` turned green, and the gate will still
answer red.

---

## Part 4. What the rule won't see, and what it costs

### What will get past it

* **A check removed inside a test.** Somebody deleted an `assertThat` or put
  `@Disabled` on a test: `pom.xml` is the same, and the rule says nothing.
  You'll see the first one in the diff of the test, and the second one in the
  log as well, by the word `Skipped`. There's
  [a separate article](https://hammerhall.io/en/ledger/testing/5-test-that-checks-nothing)
  about tests that don't check anything.
* **The parent POM.** A switch can arrive with a new version of the parent,
  and all that changes in your file is the version number. The command
  `mvn help:effective-pom` will show `pom.xml` along with everything it got
  from the parent.
* **The command in CI.** A flag in the workflow beats a property, but the rule
  only looks at the two build files. Read the `mvn` command in `check.yml`
  yourself.
* **A number that goes around the property.** The rule watches `coverage.min`.
  If somebody writes a number right into `<minimum>`, the property will stay
  the same, though it doesn't decide anything anymore. The diff will show that
  the `${coverage.min}` reference is gone.
* **Another name.** Inside Surefire's settings, the same switch is called
  something else: `testFailureIgnore`, not `maven.test.failure.ignore`. The
  rule searches by name, so the list needs both.

### What it costs

**A list.** Somebody has to maintain it by hand. A new plugin has its own
switch, and until it's added, the rule doesn't know about it. Start with two
lines: `skipITs`, if you have Failsafe, and `testFailureIgnore`.

**Extra questions.** `<exclude>` isn't only for tests. Spring Boot, for
example, uses it to keep a library that's only needed during the build out of
the jar. The rule will ask about that, too. The answer takes one line, so an
extra question is cheaper here than a miss.

**Taking people at their word.** The rule will accept "Softer: just because."
And one line is enough for the whole pull request: if the threshold was
explained and the tests were turned off right next to it, the answer is green.
It will name both changes, so read the list under the green, not just the
color.

In a small project, your own eyes will do, if you show them the right thing:

```bash
git -C target/lavka diff main...work -- '*pom.xml' .mvn
```

```
…
+        <skipTests>true</skipTests>
…
```

The three dots compare the branch with the same common commit the rule uses.
The rule itself pays off when `pom.xml` is changed by different people and
bots, and there's nobody to look at every change.

---

## Break it yourself

Start with the finished sandbox: `mvn verify` is green, and the tests in it
run. After each break, put everything back the way it was.

**1. Read only `pom.xml`.** In `SameStrictness`, in the `read` method, replace
`text(repo, commit, Strictness.CONFIG)` with `""` and run `mvn verify`. Two
samples will go red, both about the second file:

```
expected:
  Verdict[color=RED, reason=softer, and no 'Softer: …' line in the description
    tests: ran → skipped — skipTests in .mvn/maven.config]
 but was:
  Verdict[color=GREEN, reason=not softer, pom.xml files checked: 1]
```

The tests are off, and the rule reports that it checked `pom.xml`. That's
true: there isn't a word about the second file in the answer.

**2. Compare the threshold as a string.** In `softerThan`, instead of
`now.compareTo(was) < 0`, write
`now.toString().compareTo(was.toString()) < 0`:

```
expected:
  Verdict[color=RED, reason=softer, and no 'Softer: …' line in the description
    threshold: 60 → 9 — coverage.min in pom.xml]
 but was:
  Verdict[color=GREEN, reason=not softer, pom.xml files checked: 1]
```

Strings are compared one character at a time, and nine is greater than six.
The sample with the threshold of 35 is still green, and with that one alone,
nobody would have found the mistake.

**3. Forget what was there.** In the same place, remove
`&& before.off(name).isEmpty()` from the condition:

```
expected:
  Verdict[color=GREEN, reason=not softer, pom.xml files checked: 1]
 but was:
  Verdict[color=RED, reason=softer, and no 'Softer: …' line in the description
    tests: ran → skipped — skipTests in pom.xml]
```

The tests in this shop were turned off long ago, but the person asked to
answer for it is the one who delivered a new price. After the second answer
like that, somebody will turn the rule off.

Put everything back the way it was and run `mvn verify` once more. Look at
`Tests run`: there should be as many tests as there were before the breaks.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. What does `BUILD SUCCESS` promise, and what doesn't it promise? Which line
   of the log shows that the tests ran?
2. How is `-DskipTests` in a command different from the same line in
   `.mvn/maven.config`?
3. The tests are skipped, and `mvn verify -DskipTests=false` didn't help.
   Where do you look for the switch?
4. Spring Boot was updated, and nobody touched the `skipTests` line. Why did
   the integration tests suddenly run?
5. The code didn't get any worse, but the coverage threshold had to be
   lowered. How did that happen?
6. Why does the rule ask for a reason instead of forbidding the change?
7. The tip of `main` was taken for "was." Who will go red for no reason?
8. The rule answered green. Why read what's written under it?

---

## What's next

Here, only the build was green. Next comes a case where everything is green,
the tests and the pull request, but staging didn't come up after the
deployment. Somebody had fixed a typo in an old migration.

## Sources

* [Maven: Configuring Apache Maven](https://maven.apache.org/configure.html):
  what `.mvn/maven.config` is and how its format has changed;
* [Surefire: Skipping Tests](https://maven.apache.org/surefire/maven-surefire-plugin/examples/skipping-tests.html):
  `skipTests`, `maven.test.skip`, and how to keep the tests off by default;
* [Failsafe: Skipping Tests](https://maven.apache.org/surefire/maven-failsafe-plugin/examples/skipping-tests.html):
  `skipITs` and what changed in 3.6.0;
* [JaCoCo: check](https://www.jacoco.org/jacoco/trunk/doc/check-mojo.html):
  how to set a threshold and exclusions;
* [Git: merge-base](https://git-scm.com/docs/git-merge-base): which commit
  counts as common.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

The new files are `Strictness`, `SameStrictness`, and `lavka-myagche.sh`.
Everything else, except `Gate` and `ControlTest`, stays as it was after
Article 2.

```java
// src/main/java/example/vorota/Strictness.java
package example.vorota;

import java.io.IOException;
import java.io.StringReader;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeMap;

import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;
import org.xml.sax.SAXException;

/** How strict the build is at one commit: switches, threshold, exclusions. */
final class Strictness {

    static final String CONFIG = ".mvn/maven.config";

    /** Switch → what it changes. The list is short, just for the example: add the ones you have. */
    private static final Map<String, String> SWITCHES = new TreeMap<>(Map.of(
            "skipTests", "tests: ran → skipped",
            "maven.test.skip", "tests: ran → skipped",
            "maven.test.failure.ignore", "failed test: stopped the build → doesn't stop it"));

    private static final String MINIMUM = "coverage.min";                    // threshold; an example name

    /** A setting's value and the file it's in. */
    private record Setting(String value, String file) {
    }

    private final String file;
    private final Document pom;
    private final Map<String, String> flags;

    Strictness(String file, String pom, String config) {
        this.file = file;
        this.pom = parse(file, pom.isEmpty() ? "<project/>" : pom);
        this.flags = flags(config);
    }

    /** How this build is softer than the earlier one, in "was → now" lines. */
    List<String> softerThan(Strictness before) {
        List<String> found = new ArrayList<>();
        for (String name : SWITCHES.keySet()) {
            if (off(name).isPresent() && before.off(name).isEmpty()) {       // it wasn't off before
                found.add(SWITCHES.get(name) + " — " + name + " in " + off(name).get().file());
            }
        }
        BigDecimal was = before.minimum();
        BigDecimal now = minimum();
        if (was != null && (now == null || now.compareTo(was) < 0)) {        // compare numbers, not strings
            found.add("threshold: " + was + " → " + (now == null ? "none" : now)
                    + " — " + MINIMUM + " in " + (flags.containsKey(MINIMUM) ? CONFIG : file));
        }
        for (String exclude : excludes()) {
            if (!before.excludes().contains(exclude)) {
                found.add("new exclusion: " + exclude + " in " + file);
            }
        }
        return found;
    }

    /** Where the check was turned off. A reference that can't be read is a reason to ask, too. */
    private Optional<Setting> off(String name) {
        return find(name).stream()
                .filter(place -> place.value().equalsIgnoreCase("true") || place.value().startsWith("${"))
                .findFirst();
    }

    private BigDecimal minimum() {
        return find(MINIMUM).stream().map(Strictness::number).min(Comparator.naturalOrder()).orElse(null);
    }

    /** Where Maven will take the value from: a plugin setting beats a flag, a flag beats a property. */
    private List<Setting> find(String name) {
        List<Setting> found = new ArrayList<>();
        for (Element element : elements(name)) {
            boolean inPlugin = element.getParentNode().getNodeName().equals("configuration");
            if (inPlugin || !flags.containsKey(name)) {                      // a flag would beat the property
                found.add(new Setting(value(element.getTextContent().strip()), file));
            }
        }
        if (flags.containsKey(name)) {
            found.add(new Setting(flags.get(name), CONFIG));
        }
        return found;
    }

    /** A value can be a reference: ${bystro}. The value itself is then in the property with that name. */
    private String value(String text) {
        if (!text.startsWith("${")) {
            return text;
        }
        String name = text.substring(2, text.length() - 1);
        String property = elements(name).stream()
                .filter(element -> element.getParentNode().getNodeName().equals("properties"))
                .map(element -> element.getTextContent().strip())
                .findFirst().orElse(text);
        return flags.getOrDefault(name, property);
    }

    private Set<String> excludes() {
        Set<String> found = new LinkedHashSet<>();
        for (Element element : elements("exclude")) {
            found.add(element.getTextContent().strip().replaceAll("\\s+", " "));
        }
        return found;
    }

    private List<Element> elements(String name) {
        NodeList nodes = pom.getElementsByTagName(name);
        List<Element> elements = new ArrayList<>();
        for (int i = 0; i < nodes.getLength(); i++) {
            elements.add((Element) nodes.item(i));
        }
        return elements;
    }

    /** Lines like -Dname and -Dname=value. The rule doesn't need other flags or comments. */
    private static Map<String, String> flags(String config) {
        Map<String, String> flags = new HashMap<>();
        for (String line : config.lines().map(String::strip).toList()) {
            String[] parts = line.replaceFirst("^(-D|--define)[= ]*", "").split("=", 2);
            flags.put(parts[0].strip(), parts.length == 1 ? "true" : parts[1].strip());
        }
        return flags;
    }

    private static BigDecimal number(Setting setting) {
        try {
            return new BigDecimal(setting.value());
        } catch (NumberFormatException e) {
            throw new IllegalStateException(MINIMUM + " is not a number: " + setting.value(), e);
        }
    }

    private static Document parse(String file, String pom) {
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);   // not our XML
            return factory.newDocumentBuilder().parse(new InputSource(new StringReader(pom)));
        } catch (ParserConfigurationException | SAXException | IOException e) {
            throw new IllegalStateException(file + " not read", e);
        }
    }
}
```

```java
// src/main/java/example/vorota/SameStrictness.java
package example.vorota;

import java.nio.file.Path;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;

/** The build is no softer than it was. Or if it is, the author said so in the description. */
public class SameStrictness implements Rule {

    private static final String REASON = "Softer:";

    @Override
    public String name() {
        return "build strictness";
    }

    @Override
    public Verdict check(Request request) {
        if (request.description() == null) {
            return Verdict.notChecked("description not passed");
        }
        String start = Git.run(request.repo(), "merge-base", request.base(), request.head()).strip();
        List<String> poms = poms(request);
        Set<String> softer = new LinkedHashSet<>();
        for (String pom : poms) {
            Strictness was = read(request.repo(), start, pom);               // when the branch left main
            Strictness now = read(request.repo(), request.head(), pom);      // what will be merged
            softer.addAll(now.softerThan(was));
        }
        if (softer.isEmpty()) {
            return Verdict.green("not softer, pom.xml files checked: " + poms.size());
        }
        String list = "\n  " + String.join("\n  ", softer);
        return reason(request.description())
                .map(reason -> Verdict.green("softer, reason given: " + reason + list))
                .orElse(Verdict.red("softer, and no '" + REASON + " …' line in the description" + list));
    }

    /** The reason is everything the author wrote after "Softer:" in the description. */
    private static Optional<String> reason(String description) {
        return description.lines().map(String::strip)
                .filter(line -> line.startsWith(REASON))
                .map(line -> line.substring(REASON.length()).strip())
                .filter(reason -> !reason.isEmpty())
                .findFirst();
    }

    private static List<String> poms(Request request) {
        String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(files.split("\0"))
                .filter(file -> file.equals("pom.xml") || file.endsWith("/pom.xml"))
                .toList();
    }

    private static Strictness read(Path repo, String commit, String pom) {
        return new Strictness(pom, text(repo, commit, pom), text(repo, commit, Strictness.CONFIG));
    }

    /** The file as it was at this commit. If it wasn't there, an empty string. */
    private static String text(Path repo, String commit, String file) {
        boolean absent = Git.run(repo, "ls-tree", "--name-only", commit, "--", file).isEmpty();
        return absent ? "" : Git.run(repo, "show", commit + ":" + file);
    }
}
```

In `Gate`, a single line has changed, the list of rules:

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
            new SameStrictness());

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

A shop where one branch turned off the tests and the other lowered the
threshold. Its `pom.xml` is a stub: the shop doesn't have to be built, the
rule only reads the file.

```bash
#!/usr/bin/env bash
# lavka-myagche.sh — builds target/lavka: work turned the tests off, chistka lowered the threshold
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

sborka() {                                                # write a pom.xml with these properties
    {
        echo "<project>"
        echo "    <properties>"
        printf '        %s\n' "$@"
        echo "    </properties>"
        echo "</project>"
    } >pom.xml
}

echo "latte 250" >menu.txt
sborka "<coverage.min>60</coverage.min>"
git add menu.txt pom.xml
git commit -q -m "Menu and build"

git switch -q -c work
echo "latte 270" >menu.txt
sborka "<coverage.min>60</coverage.min>" "<skipTests>true</skipTests>"
git commit -q -a -m "Latte 270"

git switch -q -c chistka main
sborka "<coverage.min>35</coverage.min>"
git commit -q -a -m "Removed the old warehouse"

echo "Done: target/lavka, branches main, work, and chistka"
```

In `ControlTest`, there are sixteen new samples and what they're put together
from:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.nio.file.Path;
import java.util.List;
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

    private static final String MIN_60 = pomWith("<coverage.min>60</coverage.min>");
    private static final String NO_TESTS = pomWith("<skipTests>true</skipTests>");
    private static final String IGNORE_FAILURES =
            pomWith("<maven.test.failure.ignore>true</maven.test.failure.ignore>");
    private static final String BY_LINK = pomWith("<bystro>false</bystro>").replace("</project>",
            "<configuration><skipTests>${bystro}</skipTests></configuration></project>");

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

            new Sample("build strictness", "threshold went up",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "70"), ""),
                    Verdict.green("not softer, pom.xml files checked: 1")),
            new Sample("build strictness", "threshold lowered, reason given",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "35"),
                            "Cleanup.\r\nSofter: the old warehouse was removed along with the tests\r\n"),
                    Verdict.green("softer, reason given: the old warehouse was removed along with the tests"
                            + "\n  threshold: 60 → 35 — coverage.min in pom.xml")),
            new Sample("build strictness", "tests turned off long ago, on main",
                    lavka -> mainHas(lavka, "pom.xml", NO_TESTS).commit("menu.txt", "latte 270\n")
                            .request("Latte 270", "Beans cost more now"),
                    Verdict.green("not softer, pom.xml files checked: 1")),
            new Sample("build strictness", "threshold raised on main in the meantime",
                    lavka -> mainMoves(mainHas(lavka, "pom.xml", MIN_60).commit("menu.txt", "latte 270\n"),
                            "pom.xml", MIN_60.replace("60", "70"))
                            .request("Latte 270", "Beans cost more now"),
                    Verdict.green("not softer, pom.xml files checked: 1")),
            new Sample("build strictness", "switch in a comment",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("</properties>",
                            "<!-- <skipTests>true</skipTests> --></properties>"), "Beans cost more now"),
                    Verdict.green("not softer, pom.xml files checked: 1")),
            new Sample("build strictness", "skipTests property",
                    lavka -> newPom(lavka, pomWith(""), NO_TESTS, "Beans cost more now"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  tests: ran → skipped — skipTests in pom.xml")),
            new Sample("build strictness", "failed test no longer in the way",
                    lavka -> newPom(lavka, pomWith(""), IGNORE_FAILURES, "Beans cost more now"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  failed test: stopped the build → doesn't stop it"
                            + " — maven.test.failure.ignore in pom.xml")),
            new Sample("build strictness", "threshold lowered without a word",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "35"), "Cleaning up the warehouse"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  threshold: 60 → 35 — coverage.min in pom.xml")),
            new Sample("build strictness", "one digit left of the threshold",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("60", "9"), "Cleaning up the warehouse"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  threshold: 60 → 9 — coverage.min in pom.xml")),
            new Sample("build strictness", "threshold removed",
                    lavka -> newPom(lavka, MIN_60, pomWith(""), "Cleaning up the warehouse"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  threshold: 60 → none — coverage.min in pom.xml")),
            new Sample("build strictness", "new exclusion",
                    lavka -> newPom(lavka, MIN_60, MIN_60.replace("</properties>",
                            "</properties><exclude>**/Kassa.class</exclude>"), "Cleaning up the warehouse"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  new exclusion: **/Kassa.class in pom.xml")),
            new Sample("build strictness", "line in .mvn/maven.config",
                    lavka -> mainHas(lavka, "pom.xml", MIN_60).commit(Strictness.CONFIG, "-B\n-DskipTests\n")
                            .request("Latte 270", "Beans cost more now"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  tests: ran → skipped — skipTests in .mvn/maven.config")),
            new Sample("build strictness", "false removed from maven.config",
                    lavka -> mainHas(mainHas(lavka, "pom.xml", NO_TESTS),
                            Strictness.CONFIG, "-DskipTests=false\n")
                            .delete(Strictness.CONFIG).request("Cleanup", "Cleaning up the warehouse"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  tests: ran → skipped — skipTests in pom.xml")),
            new Sample("build strictness", "switch that refers to a property",
                    lavka -> newPom(lavka, BY_LINK, BY_LINK.replace(">false<", ">true<"), "Beans went up"),
                    Verdict.red("softer, and no 'Softer: …' line in the description"
                            + "\n  tests: ran → skipped — skipTests in pom.xml")),
            new Sample("build strictness", "description not passed",
                    lavka -> newPom(lavka, MIN_60, NO_TESTS, null),
                    Verdict.notChecked("description not passed")),
            new Sample("build strictness", "pom.xml cut off halfway",
                    lavka -> newPom(lavka, MIN_60, "<project><properties>", "Beans cost more now"),
                    Verdict.notChecked("pom.xml not read")));

    private static String pomWith(String properties) {
        return "<project><properties>" + properties + "</properties></project>";
    }

    /** There was one pom.xml on main, and the branch delivered another. */
    private static Request newPom(TestRepo lavka, String was, String now, String description) {
        return mainHas(lavka, "pom.xml", was).commit("pom.xml", now).request("Build", description);
    }

    /** The file is already on main, and the work branch starts from it. */
    private static TestRepo mainHas(TestRepo lavka, String file, String text) {
        mainMoves(lavka, file, text);
        Git.run(lavka.request("", "").repo(), "merge", "-q", "--ff-only", "main");
        return lavka;
    }

    /** The file landed on main after the work branch had left it. */
    private static TestRepo mainMoves(TestRepo lavka, String file, String text) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(file, text);
        Git.run(repo, "switch", "-q", "work");
        return lavka;
    }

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
