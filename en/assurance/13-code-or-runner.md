# The test database didn't start in time: is it your code or the runner?

> "When the Build Lies" · Article 13 · 35 min read
>
> **Who it's for.** Your tests with a database go red every now and then, and
> the log says `Could not initialize class …` or
> `Timed out waiting for log output`. You can't tell whether to fix the code
> or rerun the build. For the experiments, JDK 25 and Maven are enough; you'll
> need Docker only in Part 4, and the `vorota` sandbox only in "Break it
> yourself".
>
> **What's inside.** How to get one reason out of eight red tests and tell
> what's to blame: the code or the machine that ran the tests. When a rerun is
> honest, and when it hides a bug. Why a test database doesn't start in time,
> and which two settings change that.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why look for the first failure

There's one change in the pull request: new text on the shop's sign. The build
is red, and there's a list in the log:

```
[ERROR] Errors:
[ERROR]   KassaTest.emptyOrder » ExceptionInInitializer
[ERROR]   KassaTest.latteWithCroissant » NoClassDefFound Could not initialize class example.lavka.KassaTest
[ERROR]   KassaTest.oneLatte » NoClassDefFound Could not initialize class example.lavka.KassaTest
[ERROR]   MenuTest.lattePrice » NoClassDefFound Could not initialize class example.lavka.WithBase
[ERROR]   MenuTest.noTeaToday » NoClassDefFound Could not initialize class example.lavka.MenuTest
[ERROR]   MenuTest.threeItems » NoClassDefFound Could not initialize class example.lavka.MenuTest
[ERROR]   VyveskaTest.signFitsTheBoard » NoClassDefFound Could not initialize class example.lavka.WithBase
[ERROR]   VyveskaTest.signShowsThePrice » NoClassDefFound Could not initialize class example.lavka.VyveskaTest
[INFO]
[ERROR] Tests run: 8, Failures: 0, Errors: 8, Skipped: 0
```

Nobody touched the till or the menu, but they're red, too. It could be the
code, or it could be the **runner**, the machine the build ran on. Start
fixing code that's right, and you'll lose a day. Rerun it without looking, and
one day a real bug will slip through.

🔑 Red says that a test didn't pass. It doesn't say who's to blame.

If you came here for a single answer, this is it.
`Could not initialize class …` is a consequence: the class the tests share
failed earlier, in another test. Scroll up the log to the first failure with
different words, and read its `Caused by` lines. If it says that the wait for
the database timed out, the machine was most likely too slow, and you can
rerun the build once. If an assertion failed, fix the code.

From here on, a program will do the same thing: `FirstFailure`. It will read
the test reports, drop the consequences, and name the reason. The short
snippets leave out the `import` lines; the complete files are in "The full
example".

---

## Part 1. Eight red tests, one reason

### Try it yourself

Take the six files of the `opyt` folder and `FirstFailure` from "The full
example". Put them at the paths in their first lines in the `vorota` folder,
or, if you don't have the sandbox, in an empty one. `opyt` is a separate
little project: the shop's sign and its till, three test classes, eight tests
in all. Run it twice:

```bash
mvn -f opyt test
MASHINA=zanyata mvn -f opyt test
```

The first time, everything is green. The second time, that same list of eight
lines is at the end of the log, though not a line of the code has changed
between the runs.

All three test classes extend one shared class, and the prices are in its
static field:

```java
abstract class WithBase {

    static final Map<String, Integer> PRICES = startBase();       // once, the first time the class is used

    private static Map<String, Integer> startBase() {
        if ("zanyata".equals(System.getenv("MASHINA"))) {         // machine busy, database out of time
            throw new IllegalStateException("Container startup failed for image postgres:17-alpine",
                    new IllegalStateException("Timed out waiting for log output matching "
                            + "'.*database system is ready to accept connections.*\\s'"));
        }
        return Map.of("latte", 250, "espresso", 150, "croissant", 180);
    }
}
```

A real test database is often set up like this, too: a container in a static
field, one for the whole run. It's started by **Testcontainers**, a library
that runs Docker containers from test code. How to write tests with it is
covered in
["A test with a real database"](https://hammerhall.io/en/ledger/testing/7-real-database).

There's no real database in this experiment. A map with prices takes its
place, the `MASHINA` variable plays the busy machine, and the error messages
are taken from Testcontainers 2.0.5.

### Why the other seven are red, too

Java gets a class ready for use once: it fills in the static fields and never
comes back to them. If an exception is thrown at that step, Java marks the
class as unusable and doesn't try a second time. That's what the language
specification says to do.

So only the test that used the class first sees the real error. It gets an
`ExceptionInInitializerError` with the reason inside. All the others get
a `NoClassDefFoundError` with the words `Could not initialize class`. Eight
red tests come down to a single attempt to start the database.

⚠️ The name `NoClassDefFoundError` is misleading. It sends you off to look for
a missing library, but the class is right where it should be. Look at the
words after the name.

Other tools answer in the same way when the first attempt has already failed:

* Spring says `ApplicationContext failure threshold (1) exceeded`: the context
  failed to start in one of the earlier tests;
* Testcontainers says `Previous attempts to find a Docker environment failed`:
  it has already looked for Docker and hasn't found it.

If you see one of these three lines, the first failure is higher up.

### Where to find it

In the list at the bottom of the log, the first failure has no words, just
`ExceptionInInitializer`. The words are higher up, under the name of the test.
The log is shortened here, and the stack is taken out:

```
[ERROR] example.lavka.KassaTest.emptyOrder -- Time elapsed: … s <<< ERROR!
java.lang.ExceptionInInitializerError
…
Caused by: java.lang.IllegalStateException: Container startup failed for image postgres:17-alpine
…
Caused by: java.lang.IllegalStateException: Timed out waiting for log output matching '.*database system is ready to accept connections.*\s'
```

Each `Caused by` answers the question "and why is that?" The container didn't
start because time ran out before the database wrote "ready" in the log. With
the real Testcontainers, there are two more lines between these two,
`Retry limit hit with exception` and `Could not create/start container`. They
don't tell you anything new.

Which test fails first depends on the order of the classes. In `opyt/pom.xml`,
it's set to alphabetical, so that everyone gets the same output. Without that
setting, Surefire, Maven's plugin for tests, takes the order of the files on
disk, and that can be different on different machines. Then the same problem
turns `KassaTest` red today and `MenuTest` tomorrow, and it looks as if tests
are failing at random.

### Let a program find it

After every run, Surefire puts reports in `target/surefire-reports`, one
`TEST-*.xml` file for each class. They hold the same things, but in fields:
the name of the test, the exception, the stack. Give that folder to the
program:

```bash
java src/main/java/example/vorota/FirstFailure.java opyt/target/surefire-reports
```

```
reports: 3, red tests: 8, consequences: 7
machine · KassaTest.emptyOrder
    Timed out waiting for log output matching '.*database system is ready to accept connections.*\s'
Result: machine
```

Seven consequences are gone, and one line is left. The sign has nothing to do
with it.

Tests with a database are often run by another plugin, Failsafe. Its reports
are in `target/failsafe-reports`, in the same form.

---

## Part 2. Whose fault is it?

### Telltale signs

You've found the first failure, and now you have to decide whose fault it is.
One question is enough: did the test get as far as asking the code?

| what's in the first failure | whose | why |
|---|---|---|
| an assertion failed, `expected: … but was: …` | code | the database started, the code answered, and the answer is wrong |
| `Timed out waiting for …` | machine | the database wasn't ready in time, so the code never got its turn |
| `Could not find a valid Docker environment` | machine | Docker isn't running |
| `No space left on device` | machine | the disk is full |
| `Wait strategy failed. Container exited with code 1` | unclear | the container started and crashed on its own |
| everything else | unclear | a person decides |

### When the code is to blame

Now make a real mistake. In `Lavka.total`, replace `total +=` with `total =`,
and the till will remember only the last item. Run the tests without
`MASHINA`, and then the program:

```bash
mvn -f opyt test
java src/main/java/example/vorota/FirstFailure.java opyt/target/surefire-reports
```

```
reports: 3, red tests: 1, consequences: 0
code · KassaTest.latteWithCroissant
    expected: 430 but was: 180
Result: code
```

The database started, and the till added up a latte and a croissant and got it
wrong by 250 rubles. There's no point in rerunning that. Put `total +=` back.

### How the program decides

```java
static Reason explain(Failure failure) {
    if (failure.assertion()) {
        return new Reason(Answer.CODE, failure.test(), words(failure.deepest()));
    }
    for (Sign sign : SIGNS) {
        for (String exception : failure.chain()) {
            if (exception.contains(sign.words())) {
                return new Reason(sign.answer(), failure.test(), words(exception));
            }
        }
    }
    return new Reason(Answer.UNCLEAR, failure.test(), words(failure.deepest()));
}
```

* `assertion` tells you whether it was an assertion that failed. The report
  shows that without any guessing: Surefire writes a failure like that as
  `<failure>`, and any other exception as `<error>`. The program asks about
  this first. A test may be comparing texts that have `Timed out` in them, and
  the machine has nothing to do with that.
* `chain` is the test's exception and every `Caused by` under it.
* `SIGNS` are the signs from the table, in order. Once one matches, the
  program doesn't look at the rest.

### A container that crashed on its own

Here's why the signs have an order. Someone made a typo in the database
command, `max_conections` instead of `max_connections`. This is what the real
Testcontainers 2.0.5 answered (the stack is taken out; the image is a local
Postgres 16):

```text
Caused by: org.testcontainers.containers.ContainerLaunchException: Container startup failed …
Caused by: org.rnorth.ducttape.RetryCountExceededException: Retry limit hit with exception
Caused by: org.testcontainers.containers.ContainerLaunchException: Could not create/start container
Caused by: java.lang.IllegalStateException: Wait strategy failed. Container exited with code 1
Caused by: org.testcontainers.containers.ContainerLaunchException: Timed out waiting for log output …
```

⚠️ At the bottom is the same timeout as on a busy machine. But the line above
it says that the container exited with code 1, so there was nothing left to
wait for. A rerun will fail in exactly the same way, because the typo isn't
going anywhere. That's why the program looks for a crashed container before it
looks for a timeout. Its answer is "unclear": only the container's own log
knows why it crashed.

### "Unclear" is an answer, too

"Unclear" is related to "not checked" from
[Article 2](https://hammerhall.io/en/ledger/assurance/2-check-that-never-fails).
The program doesn't guess, it leaves the question to a person. When there are
several reasons, the result is "machine" only if there are no other answers:
a bug of your own matters more than the machine trouble next to it.

The program doesn't change the color: if anything is red, it exits with code
1, even when the machine is to blame. In a workflow, it goes in a separate
step, right after the tests:

```yaml
# fragment: the step after mvn verify
- name: Whose red is it
  if: failure()                                   # only if something failed before it
  run: java src/main/java/example/vorota/FirstFailure.java target/surefire-reports
```

According to GitHub's documentation, `failure()` is true when any of the
previous steps has failed. The job stays red all the same, and the gate stays
closed. The program only adds a note that says why. If you've added the rule
from Article 4, give it one more row:
`new Need("Whose red is it", Map.of(), "the program reads reports from disk")`.

It can get things wrong. An assertion like "the answer came within two
seconds" will fail on a slow machine, too, and the program will say "code."
But that mistake is on the safe side: someone will read the code one extra
time, and nobody will rerun it blindly.

---

## Part 3. One rerun

### What a rerun proves

The page of a run has a "Re-run jobs" button; in the terminal, `gh run rerun`
with the `--failed` flag does the same. According to GitHub's documentation,
a rerun takes the same commit as the first run. The code is the same, so green
after a rerun does say something about it: on this commit, every check got to
the end and passed.

That's true only if the first run never got as far as an assertion, and you
had no answer about the code yet. If you did have one, a rerun doesn't undo
it.

### When you can, and when you can't

| what happened | rerun | why |
|---|---|---|
| the first failure is "machine" | once | there's no answer about the code yet |
| an assertion failed | no | there is an answer, and it's red |
| "unclear" | not until you've read it | it could be anything |
| "machine," but the change is in the database itself: the image, the command, a migration | no | the change may be what caused the timeout |
| the rerun failed with the same words | no | it's not a fluke anymore, so look for the cause: Part 4 |

The second row is the most important one. When a test is red one time and
green the next on the same commit, it has usually found a bug, just one that
doesn't show every time. For example, two threads write to the same field, and
sometimes one gets there first, sometimes the other.

🔴 Don't keep rerunning until it turns green. One day, a rare bug will keep
quiet, and green will mean only that you tried enough times. If red has found
a bug, the way to turn it green is to fix the bug.

### Write it down

Before you rerun, copy three things: the date, the link to the run, and the
first line of the reason.

```text
2026-12-30 | https://github.example/gorod/lavka/actions/runs/1 | Timed out waiting for log output
```

Do it before, because after a rerun, the red is out of sight. GitHub shows the
last attempt and tucks the earlier one away in the "Latest" list. A file will
do, or a single shared issue that everyone adds lines to.

One line doesn't mean anything. Three identical ones in a month aren't a fluke
anymore, they're a task: something is wrong with the machine, and it's time to
fix it. The numbers are just an example; choose your own.

### What not to do

* **Raise the timeout.** Instead of one minute, the run will hang for three,
  and only then go red. The cause will still be there, and when the database
  really is broken, you'll wait three times as long to find out, too.
* **Add `@Disabled`.** The test will stop getting in the way because it will
  stop checking. The build is green, and nobody is watching the till.
* **Rerun a failed test inside the build.** The build will turn green by
  itself, and nobody will hear about the rare bug.

All three have the same problem: the red goes away, but the cause doesn't.

---

## Part 4. Why the database wasn't ready

### It waits for the disk

Writing to disk means handing the data to the operating system. The system
keeps it in memory and writes it out when it's convenient. If the power goes
out, whatever hasn't been written yet is gone. That's why Postgres calls
**`fsync`** after every transaction: it asks the system to make sure the data
is on the disk, and stands there waiting until it is. It does the same with
new files when it creates a database.

A real database can't do without this. A test one lives only as long as the
tests are running. Nobody is ever going to recover it, but it waits for the
disk just as faithfully.

### How many times

Testcontainers gives the database 60 seconds to get ready, and it waits for
the line "ready to accept connections" to appear in the log twice. The reason
it's twice: the official image first creates an empty database with the
`initdb` program. Then it starts the server for itself, creates a user, stops
the server, and starts it again, this time for everyone.

You can count how many times the database waits for the disk while it does
that, if you replace `fsync` with a call of your own that has a counter in it.
For the last column, that call was also slowed down by 10 ms. This was
measured on Postgres 16 with the startup script from the official image; the
time is the median of three runs on the same machine:

| how it was started | waits for the disk | startup on a slow disk |
|---|--:|--:|
| `postgres` | about 1,330 | 18 s |
| `postgres -c fsync=off` | 995 | 14 s |
| the same, plus `--no-sync` for `initdb` | 0 | 2 s |

Divide 60 seconds by 1,330 requests, and you get 45 ms for each one. As long
as the disk answers faster than that, the database is ready in time. If the
disk gets slower, time runs out, and not a line of the code has changed.

The second row shows one more thing. `fsync=off` works on the server, but
`initdb` is a separate program, and its 995 requests are still there. It needs
a flag of its own, `--no-sync`. The Postgres documentation says that this flag
is useful for testing and isn't meant for a production database.

### The setting that silently disappeared

Testcontainers knows all this and starts the database with the command
`postgres -c fsync=off`. But then the tests needed more connections, and the
code got a command of its own:

```java
// fragment: this is how fsync=off gets lost
new PostgreSQLContainer("postgres:17-alpine")
        .withCommand("postgres -c max_connections=200")
```

`withCommand` doesn't add to the earlier command, it replaces the whole thing.
There's no error and no warning, and the tests are green. The database is just
waiting for the disk again.

See what that costs. You need Docker and `dve-bazy.sh` from "The full
example". It starts the database twice, asks it `SHOW fsync`, and makes 2,000
writes, each one in a transaction of its own:

```bash
bash dve-bazy.sh
```

```
postgres -c max_connections=200
on
Time: 243.711 ms
postgres -c fsync=off -c max_connections=200
off
Time: 34.929 ms
```

The time is the median of three runs on that same machine, on Postgres 16. Its
disk is fast, and your numbers will be different. Look at two things: `on`
versus `off`, and how many times longer the first one takes.

On a slow disk, this line decides whether the database is ready in time at
all. The disk was slowed down by 50 ms, and the real Testcontainers started
the database, three times again. With the default command, it was up in 56
seconds, just in time. With the `max_connections` command, time ran out, and
that same `Timed out waiting for log output` showed up in the log. And with
this, 5 seconds was enough:

```java
// fragment: your own command plus what used to be set for you
new PostgreSQLContainer("postgres:17-alpine")
        .withCommand("postgres", "-c", "fsync=off", "-c", "max_connections=200")
        .withEnv("POSTGRES_INITDB_ARGS", "--no-sync")
```

To keep the setting from disappearing again, ask about it in a test. This line
is for a project that has `JdbcTemplate`:

```java
// fragment: an assertion in any test with a database
assertThat(jdbc.queryForObject("SHOW fsync", String.class)).isEqualTo("off");
```

### What it costs

According to the Postgres documentation, if the database itself crashes
without `fsync`, the data will stay intact. But after a sudden failure of the
operating system, it may be damaged beyond repair. That's why the
documentation advises turning `fsync` off only if you can easily create the
whole database again.

🔴 Both settings are for a database that lives for a single test run. On
staging and in production, leave `fsync` on, even if it's slow.

This fixes only the wait for the disk. The image still has to be downloaded,
and the container still has to start. If time runs out again and `SHOW fsync`
says `off`, the cause is something else, and you'll have to look for it on the
machine itself.

---

## Break it yourself

You'll need the `vorota` sandbox from
[Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
Take the remaining files from "The full example" and build it with
`mvn verify`: it's all green, and `opyt` isn't run along with it. All three
breaks are in `FirstFailure`, and the first one is in the experiment, too.
After each break, put everything back the way it was.

**1. Treat "unclear" as "machine."** In the last line of `explain`, replace
`Answer.UNCLEAR` with `Answer.MACHINE`. Now suppose someone renamed an item in
the database and didn't tell the till: in `WithBase`, write `"croisant"` with
a single "s," and run `mvn -f opyt test`, and then the program:

```
reports: 3, red tests: 1, consequences: 0
machine · KassaTest.latteWithCroissant
    Cannot invoke "java.lang.Integer.intValue()" because the return value of "java.util.Map.get(Object)" is null
Result: machine
```

The till is broken, and it's being sent off for a rerun. `mvn verify` will
notice the break: two samples will go red, the fifth and the sixth, "only
consequences left" and "unfamiliar exception."

**2. Take the last failure instead of the first.** Replace the first line of
the `reasons` method with `List<Failure> first = List.of(red.getLast());`. Run
`opyt` with `MASHINA=zanyata` again, and the program will answer like this:

```
reports: 3, red tests: 8, consequences: 7
unclear · VyveskaTest.signShowsThePrice
    Exception java.lang.NoClassDefFoundError: Could not initialize class example.lavka.WithBase [in thread "main"]
Result: unclear
```

It names the sign, the very one that was changed in the pull request, and
there isn't a word about the database. With an answer like that, people will
go and fix something that was never broken.

**3. Forget about the crashed container.** Delete the
`Wait strategy failed. Container` line from `SIGNS`. In `mvn verify`, one
sample goes red:

```
expected:
  "unclear · KassaTest.t0
      Wait strategy failed. Container exited with code 1
  Result: unclear
  "
 but was:
  "machine · KassaTest.t0
      Timed out waiting for log output
  Result: machine
  "
```

A typo in the database command passed itself off as a slow machine, and you
could go on rerunning it forever.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. Eight tests are red, but the database was started once. Where did the other
   seven failures come from?
2. Why does `NoClassDefFoundError` send you looking in the wrong place?
3. Yesterday `KassaTest` was the first to fail, today it's `MenuTest`, and the
   reason is the same. What has changed?
4. How is `<failure>` in a report different from `<error>`, and why is it
   asked about first?
5. At the very bottom of the chain is `Timed out waiting for log output`. When
   is the machine not to blame after all?
6. Why does green after a rerun say something about the code? When does it say
   nothing?
7. The disk answers in 50 ms, and the database asks it 1,330 times. Will it be
   ready in 60 seconds? And if there are 995 requests?
8. Someone wrote their own command for the container, and the tests are green.
   What could have disappeared, and how can you check?

---

## What's next

Here, the tests went red even though the code was right. It happens the other
way around, too: the build is green, and the tests in it never ran. The next
article is about the lines in `pom.xml` that can do that.

## Sources

* [Java Language Specification, 12.4.2](https://docs.oracle.com/javase/specs/jls/se25/html/jls-12.html#jls-12.4.2):
  step by step, how a class is initialized, and why there's no second attempt;
* [PostgreSQL: Non-Durable Settings](https://www.postgresql.org/docs/current/non-durability.html):
  what else people turn off for speed, and what the risks are;
* [PostgreSQL: initdb](https://www.postgresql.org/docs/current/app-initdb.html):
  the `--no-sync` flag, and what it's for;
* [The startup script of the Postgres image](https://github.com/docker-library/postgres/blob/master/docker-entrypoint.sh):
  where the database is started twice, and where `POSTGRES_INITDB_ARGS` goes;
* [GitHub: Re-running workflows and jobs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs):
  how long a rerun stays available, and where to find the earlier attempt.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with a program next to it. `Gate`
and `ControlTest` don't change: the program reads test reports, not a pull
request. The `opyt` folder is a separate project, and the sandbox's
`mvn verify` doesn't see it.

The program, which needs neither the sandbox nor any libraries:

```java
// src/main/java/example/vorota/FirstFailure.java
package example.vorota;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.stream.Stream;

import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NodeList;

/** Reads test reports, drops the consequences, and says whose the first failure is: code or machine. */
public class FirstFailure {

    /** Whose red it is. The order matters: "machine" is the answer only if there are no other reasons. */
    enum Answer {
        CODE("code"), UNCLEAR("unclear"), MACHINE("machine");

        final String word;

        Answer(String word) {
            this.word = word;
        }
    }

    /** A red test: its name, whether an assertion failed, and the exceptions, from the top to the deepest. */
    record Failure(String test, boolean assertion, List<String> chain) {

        String deepest() {
            return chain.getLast();
        }

        boolean isConsequence() {
            return chain.stream().anyMatch(FirstFailure::isConsequence);
        }
    }

    /** A reason: whose it is, in which test, and in what words. */
    record Reason(Answer answer, String test, String words) {
    }

    /** A sign and its answer. */
    record Sign(String words, Answer answer) {
    }

    private static final List<String> CONSEQUENCES = List.of(
            "Could not initialize class ",                            // Java: the class already failed
            "Previous attempts to find a Docker environment failed",  // Testcontainers: already looked
            "ApplicationContext failure threshold ");                 // Spring: the context already failed

    private static final List<Sign> SIGNS = List.of(                  // in order; the first match answers
            new Sign("Wait strategy failed. Container", Answer.UNCLEAR),   // the container crashed on its own
            new Sign("Timed out waiting for", Answer.MACHINE),
            new Sign("Could not find a valid Docker environment", Answer.MACHINE),
            new Sign("No space left on device", Answer.MACHINE));

    static Reason explain(Failure failure) {
        if (failure.assertion()) {
            return new Reason(Answer.CODE, failure.test(), words(failure.deepest()));
        }
        for (Sign sign : SIGNS) {
            for (String exception : failure.chain()) {
                if (exception.contains(sign.words())) {
                    return new Reason(sign.answer(), failure.test(), words(exception));
                }
            }
        }
        return new Reason(Answer.UNCLEAR, failure.test(), words(failure.deepest()));
    }

    static List<Reason> reasons(List<Failure> red) {
        List<Failure> first = red.stream().filter(failure -> !failure.isConsequence()).toList();
        if (first.isEmpty()) {                                        // no first failure, but it left a trace
            first = red.stream().filter(failure -> !isConsequence(failure.deepest())).limit(1).toList();
        }
        List<Reason> reasons = new ArrayList<>();
        for (Reason reason : first.stream().map(FirstFailure::explain).toList()) {
            if (reasons.stream().noneMatch(known -> known.words().equals(reason.words()))) {
                reasons.add(reason);                                  // same words, same reason
            }
        }
        reasons.sort(Comparator.comparing(Reason::answer));
        return reasons;
    }

    /** Prints the reasons, keeps the color. Exit code: 0, no red tests; 1, there are some; 2, no reports. */
    static int run(Path reports, PrintStream out) throws Exception {
        List<Path> files = files(reports);
        if (files.isEmpty()) {
            out.println("not checked: no TEST-*.xml reports in " + reports);
            return 2;
        }
        List<Failure> red = new ArrayList<>();
        for (Path file : files) {
            red.addAll(read(file));
        }
        long consequences = red.stream().filter(Failure::isConsequence).count();
        out.println("reports: " + files.size() + ", red tests: " + red.size()
                + ", consequences: " + consequences);
        if (red.isEmpty()) {
            return 0;
        }
        List<Reason> reasons = reasons(red);
        for (Reason reason : reasons) {
            out.println(reason.answer().word + " · " + reason.test());
            out.println("    " + reason.words());
        }
        out.println("Result: " + (reasons.isEmpty() ? Answer.UNCLEAR : reasons.getFirst().answer()).word);
        return 1;
    }

    private static List<Path> files(Path reports) throws IOException {
        if (!Files.isDirectory(reports)) {
            return List.of();
        }
        try (Stream<Path> files = Files.list(reports)) {
            return files.filter(file -> file.getFileName().toString().matches("TEST-.+\\.xml"))
                    .sorted().toList();
        }
    }

    /** The red tests of one report: failure is a failed assertion, error is any other exception. */
    private static List<Failure> read(Path file) throws Exception {
        DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
        factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        Document report = factory.newDocumentBuilder().parse(file.toFile());
        List<Failure> red = new ArrayList<>();
        for (String tag : List.of("failure", "error")) {
            NodeList found = report.getElementsByTagName(tag);
            for (int i = 0; i < found.getLength(); i++) {
                Element test = (Element) found.item(i).getParentNode();
                String type = test.getAttribute("classname").replaceFirst(".*\\.", "");
                String name = test.getAttribute("name");
                red.add(new Failure(name.isEmpty() ? type : type + "." + name, tag.equals("failure"),
                        chain(found.item(i).getTextContent())));
            }
        }
        return red;
    }

    /** Only the exceptions from the report's text, no stack: the first one and every "Caused by". */
    private static List<String> chain(String text) {
        return Arrays.stream(text.strip().split("\\RCaused by: "))
                .map(part -> part.split("\\R\\s+(at |\\.\\.\\. \\d)", 2)[0])
                .map(part -> part.replaceAll("\\s+", " ").strip())
                .toList();
    }

    private static boolean isConsequence(String exception) {
        return CONSEQUENCES.stream().anyMatch(exception::contains);
    }

    /** The words of an exception without its class name. */
    private static String words(String exception) {
        return exception.replaceFirst("^[\\w.$]+: ", "");
    }

    public static void main(String[] args) throws Exception {
        System.exit(run(Path.of(args[0]), System.out));
    }
}
```

Its samples:

```java
// src/test/java/example/vorota/FirstFailureTest.java
package example.vorota;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.FieldSource;

import static org.assertj.core.api.Assertions.assertThat;

/** Samples: the test writes the report, and the program must name the reason in exactly these words. */
class FirstFailureTest {

    private static final String ASSERTION = """
            <failure><![CDATA[org.opentest4j.AssertionFailedError:

            expected: 430
             but was: 180
            \tat example.lavka.KassaTest.latteWithCroissant(KassaTest.java:17)
            ]]></failure>""";

    private static final String DEADLINE = """
            <error><![CDATA[java.lang.ExceptionInInitializerError
            \tat java.base/java.lang.reflect.Constructor.newInstance(Constructor.java:483)
            Caused by: java.lang.IllegalStateException: Container startup failed
            \tat example.lavka.WithBase.startBase(WithBase.java:12)
            \t... 8 more
            Caused by: java.lang.IllegalStateException: Timed out waiting for log output
            \t... 10 more
            ]]></error>""";

    private static final String CRASHED = """
            <error><![CDATA[java.lang.IllegalStateException: Container startup failed
            \tat example.lavka.WithBase.startBase(WithBase.java:12)
            Caused by: java.lang.IllegalStateException: Wait strategy failed. Container exited with code 1
            \t... 10 more
            Caused by: java.lang.IllegalStateException: Timed out waiting for log output
            \t... 10 more
            ]]></error>""";

    private static final String CONSEQUENCE = """
            <error><![CDATA[java.lang.NoClassDefFoundError: Could not initialize class WithBase
            \tat java.base/java.lang.reflect.Constructor.newInstance(Constructor.java:483)
            Caused by: java.lang.ExceptionInInitializerError: Exception Container startup failed
            \t... 8 more
            ]]></error>""";

    private static final String NO_DOCKER = error("Could not find a valid Docker environment. See logs");

    /** A sample: the failures in the report, and what the program must print under the first line. */
    record Sample(String name, List<String> failures, String answer) {

        @Override
        public String toString() {
            return name;
        }
    }

    static final List<Sample> SAMPLES = List.of(
            new Sample("failed assertion", List.of(ASSERTION), """
                    code · KassaTest.t0
                        expected: 430 but was: 180
                    Result: code
                    """),
            new Sample("timeout, the rest are consequences", List.of(CONSEQUENCE, DEADLINE, CONSEQUENCE), """
                    machine · KassaTest.t1
                        Timed out waiting for log output
                    Result: machine
                    """),
            new Sample("Docker not running", List.of(NO_DOCKER, NO_DOCKER), """
                    machine · KassaTest.t0
                        Could not find a valid Docker environment. See logs
                    Result: machine
                    """),
            new Sample("container crashed on its own", List.of(CRASHED), """
                    unclear · KassaTest.t0
                        Wait strategy failed. Container exited with code 1
                    Result: unclear
                    """),
            new Sample("only consequences left", List.of(CONSEQUENCE, CONSEQUENCE), """
                    unclear · KassaTest.t0
                        Exception Container startup failed
                    Result: unclear
                    """),
            new Sample("unfamiliar exception", List.of(error("Column 'price' not found")), """
                    unclear · KassaTest.t0
                        Column 'price' not found
                    Result: unclear
                    """),
            new Sample("machine trouble plus a real bug", List.of(DEADLINE, CONSEQUENCE, ASSERTION), """
                    code · KassaTest.t2
                        expected: 430 but was: 180
                    machine · KassaTest.t0
                        Timed out waiting for log output
                    Result: code
                    """));

    @TempDir
    Path reports;

    @ParameterizedTest(name = "{0}")
    @FieldSource("SAMPLES")
    void sampleGetsItsAnswer(Sample sample) throws Exception {
        write(sample.failures());

        Printed printed = ask();

        assertThat(printed.text().split("\n", 2)[1]).isEqualTo(sample.answer());
        assertThat(printed.code()).as("red stays red").isEqualTo(1);
    }

    @Test
    void allGreen() throws Exception {
        write(List.of("", ""));                                       // two tests, no failures in either

        assertThat(ask()).isEqualTo(new Printed("reports: 1, red tests: 0, consequences: 0\n", 0));
    }

    @Test
    void noReportsMeansNotChecked() throws Exception {
        assertThat(ask().code()).isEqualTo(2);
    }

    /** What the program printed and which code it exited with. */
    record Printed(String text, int code) {
    }

    private Printed ask() throws Exception {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        int code = FirstFailure.run(reports, new PrintStream(out, true, StandardCharsets.UTF_8));
        return new Printed(out.toString(StandardCharsets.UTF_8).replace("\r\n", "\n"), code);
    }

    private static String error(String words) {
        return "<error><![CDATA[IllegalStateException: " + words + "\n\tat A.b(A.java:1)]]></error>";
    }

    /** A report in the same form as Surefire's: tests t0, t1, …, and each one's failure under it. */
    private void write(List<String> failures) throws IOException {
        StringBuilder xml = new StringBuilder("<testsuite>\n");
        for (int i = 0; i < failures.size(); i++) {
            xml.append("<testcase name=\"t").append(i).append("\" classname=\"example.lavka.KassaTest\">")
                    .append(failures.get(i)).append("</testcase>\n");
        }
        Files.writeString(reports.resolve("TEST-kassa.xml"), xml.append("</testsuite>\n"));
    }
}
```

The experiment, the `opyt` project:

```xml
<!-- opyt/pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- only for versions of libraries and plugins -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>opyt</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <properties>
        <java.version>25</java.version>
        <surefire.runOrder>alphabetical</surefire.runOrder>   <!-- the same class order for everyone -->
    </properties>
    <dependencies>
        <dependency>
            <groupId>org.junit.jupiter</groupId>
            <artifactId>junit-jupiter</artifactId>
            <scope>test</scope>
        </dependency>
        <dependency>
            <groupId>org.assertj</groupId>
            <artifactId>assertj-core</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>
</project>
```

```java
// opyt/src/main/java/example/lavka/Lavka.java
package example.lavka;

import java.util.Map;

/** The shop: the sign and the till. Prices come from the database. */
final class Lavka {

    private Lavka() {
    }

    static String sign(Map<String, Integer> prices) {
        return "Coffee at the city gate, latte " + prices.get("latte") + " ₽";
    }

    static int total(Map<String, Integer> prices, String... items) {
        int total = 0;
        for (String item : items) {
            total += prices.get(item);
        }
        return total;
    }
}
```

```java
// opyt/src/test/java/example/lavka/WithBase.java
package example.lavka;

import java.util.Map;

/** The tests' shared class: one "database" per run. It isn't real; the refusal quotes Testcontainers. */
abstract class WithBase {

    static final Map<String, Integer> PRICES = startBase();       // once, the first time the class is used

    private static Map<String, Integer> startBase() {
        if ("zanyata".equals(System.getenv("MASHINA"))) {         // machine busy, database out of time
            throw new IllegalStateException("Container startup failed for image postgres:17-alpine",
                    new IllegalStateException("Timed out waiting for log output matching "
                            + "'.*database system is ready to accept connections.*\\s'"));
        }
        return Map.of("latte", 250, "espresso", 150, "croissant", 180);
    }
}
```

```java
// opyt/src/test/java/example/lavka/KassaTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class KassaTest extends WithBase {

    @Test
    void oneLatte() {
        assertThat(Lavka.total(PRICES, "latte")).isEqualTo(250);
    }

    @Test
    void latteWithCroissant() {
        assertThat(Lavka.total(PRICES, "latte", "croissant")).isEqualTo(430);
    }

    @Test
    void emptyOrder() {
        assertThat(Lavka.total(PRICES)).isZero();
    }
}
```

```java
// opyt/src/test/java/example/lavka/MenuTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class MenuTest extends WithBase {

    @Test
    void lattePrice() {
        assertThat(PRICES).containsEntry("latte", 250);
    }

    @Test
    void threeItems() {
        assertThat(PRICES).hasSize(3);
    }

    @Test
    void noTeaToday() {
        assertThat(PRICES).doesNotContainKey("tea");
    }
}
```

```java
// opyt/src/test/java/example/lavka/VyveskaTest.java
package example.lavka;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class VyveskaTest extends WithBase {

    @Test
    void signShowsThePrice() {
        assertThat(Lavka.sign(PRICES)).contains("250 ₽");
    }

    @Test
    void signFitsTheBoard() {
        assertThat(Lavka.sign(PRICES)).hasSizeLessThan(40);
    }
}
```

The database started in two ways; this needs Docker:

```bash
#!/usr/bin/env bash
# dve-bazy.sh — the same database twice: waiting for the disk after every write, and not. Needs Docker
set -euo pipefail
IMAGE=${IMAGE:-postgres:17-alpine}
trap 'docker rm -fv vorota-opyt >/dev/null 2>&1 || true' EXIT

baza() {                                                     # the arguments are the container's command
    docker rm -fv vorota-opyt >/dev/null 2>&1 || true
    docker run -d --name vorota-opyt -e POSTGRES_PASSWORD=vorota-local "$IMAGE" "$@" >/dev/null
    for _ in $(seq 120); do                                  # wait up to a minute
        docker exec vorota-opyt pg_isready -q -h 127.0.0.1 && break
        sleep 0.5
    done
    echo "$*"
    docker exec -i vorota-opyt psql -U postgres -qAt <<'SQL'
SHOW fsync;
CREATE TABLE zapis (n int);
\timing on
DO $$ BEGIN FOR i IN 1..2000 LOOP INSERT INTO zapis VALUES (i); COMMIT; END LOOP; END $$;
SQL
}

baza postgres -c max_connections=200                         # our own command, fsync forgotten
baza postgres -c fsync=off -c max_connections=200            # our own command, fsync in place
```
