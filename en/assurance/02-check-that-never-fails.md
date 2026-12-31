# A check that never fails: continue-on-error, tee, and three more causes

> "A Check You Can Trust" · Article 2 · 30 min read
>
> **Who it's for.** Your checks on GitHub are green, and something bad got
> through anyway. Part 1 needs no preparation. To repeat the examples,
> you'll need the `vorota` sandbox from
> [Article 1](https://hammerhall.io/en/ledger/assurance/1-check-before-merge);
> it also explains the exit code, the workflow step, and the required check.
>
> **What's inside.** Five ways a check quietly stays green: `|| true`,
> `continue-on-error`, `| tee`, a glob that misses the files, and
> a canceled run. You'll run three of them yourself right away. A test that
> demands a bad sample from every rule. And a short trial of the gate itself
> on GitHub.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your
> own computer.

---

## Why check the check

The city posted guards at the gate. Every morning for a month they reported,
"All clear." Then the captain of the guard came to look in person and saw
that the lookout window had been boarded up ever since the repairs. Nobody
had lied: they really hadn't seen anything suspicious.

Article 1 ended with a report just like that. Here it is in an even simpler
form, in the sandbox as Article 1 left it:

```bash
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp target/classes example.vorota.Gate target/lavka main main
```

```
green · no .env file
green · no WIP mark
Result: green
```

The gate compared `main` with itself. There was nothing to look at, and the
answer was "green." In real life, this happens when the same step is also
set to run on pushes to `main`: the branch is compared with itself, and the
check is green every day.

The rule itself is fine: it did go red on the `.env` from the shop. The
problem was what it was given to look at.

A bug in the product usually breaks something, and people notice. A bug in
a check doesn't break anything; the check just stops finding things. From
the outside, it looks as if everything is in order.

If you already have a green check like this and need to find out quickly
where it's keeping quiet, start with the table in "The five ways side by
side" at the end of Part 1.

🔑 You trust green only if you've seen the same check go red.

Tests suffer from the same illness, and there's an article about that:
["A test that checks nothing"](https://hammerhall.io/en/ledger/testing/5-test-that-checks-nothing)
in the "From Red to Green" series. This one is about a check in CI: the
step, its exit code, and a canceled run.

---

## Part 1. Five ways to stay green quietly

Take the new `lavka.sh` from "The full example": the `work` branch now also
has the file `config/kassa.yml` with a conflict marker in it. Leave the rest
as it was in Article 1 for now, and create the shop again.

On Linux, GitHub runs a `run` step with the command `bash -e` by default.
That's easy to reproduce: save the text of the step to a file named
`shag.sh` and call it the same way.

```bash
bash -e shag.sh; echo $?
```

The number on the last line of each output below was printed by `echo $?`.
It's the exit code of the step.

### Someone added `|| true`

```bash
java -cp target/classes example.vorota.Gate target/lavka main work || true
```

```
red · no .env file — file with passwords: .env
green · no WIP mark
Result: red
0
```

In bash, `||` means "if that didn't work, do this," and `true` always exits
with zero. The gate said "red," and the step answered "green." People add
this when a check gets in the way: there are lots of old violations, we'll
deal with them later. But nobody opens the log of a green step, and "later"
never comes.

### The step was allowed to fail

```yaml
# fragment: this way, a red step stops nobody
- name: Ask the rules
  continue-on-error: true
  run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

This is `|| true`, only in GitHub's own words. According to the
documentation, the step still counts as failed, but the job goes on and ends
up green. A required check is a job, which means it has passed too.

If the team isn't ready for a new rule yet, put the rule in a separate job
and don't make that job required. It will honestly go red and won't stop
anyone.

### The tool didn't start

Say you decided to save the gate's report to a file. That's what `tee` is
for: it prints whatever it's given and writes it to a file at the same time.

```bash
java -cp target/clases example.vorota.Gate target/lavka main work | tee report.txt
```

```
Error: Could not find or load main class example.vorota.Gate
Caused by: java.lang.ClassNotFoundException: example.vorota.Gate
0
```

There's a typo in the path, and not a single rule ran. Without `| tee`, the
step would have failed: Java exited with code 1. But a pipeline has one exit
code, that of its last command, and `tee` did its job just fine: it wrote
down an empty report. For the same reason, the pipeline would have hidden
a real red, too.

What helps is the line `shell: bash` in the step. With it, GitHub runs bash
with the `pipefail` setting, and the pipeline fails if any part of it fails.
⚠️ Without that line, you get the same bash, but without `pipefail`.

### The glob found nothing

A **conflict marker** is the `<<<<<<<` line that git leaves in a file when it
can't combine two changes by itself. A person is supposed to pick one and
remove the marker, and sometimes they forget. Let's look for it in the
settings:

```bash
if grep -rq '^<<<<<<< ' --include='*.yaml' target/lavka/config; then
    echo "leftover conflict marker"
    exit 1
fi
```

The marker is in `kassa.yml`, and the glob looks for `.yaml`. The step
prints nothing and exits with zero. `grep` answers "not found" both when the
files are clean and when not a single file matched the glob.

Now suppose someone renamed the folder: put `target/lavka/settings` in the
same step.

```
grep: target/lavka/settings: No such file or directory
0
```

`grep` itself answered honestly, with code 2. It has three answers, like the
rules in the sandbox: 0 means "found," 1 means "not found," 2 means "couldn't
do it." But `if` can tell only zero from nonzero, and "couldn't do it" ended
up in the same place as "not found."

### The run was canceled

**`gh`** (GitHub CLI) is GitHub in the terminal. A script uses it to do what
a person does with buttons: open a pull request, look at the checks, merge.
On your own machine you install it separately; GitHub's runners already have
it.

Say pull requests are merged by a script, and it asks about the checks
first:

```bash
if gh pr checks 7 --required; then
    echo "checks passed, merging"
fi
```

Meanwhile, the required check was canceled. Here's what the script answered:

```
gates	fail	41s	https://github.example/gorod/lavka/actions/runs/1
checks passed, merging
```

It printed `fail`, but the exit code is 0. `gh` returns 1 when a check has
failed and 8 when it's still running. A canceled check hasn't failed, and
it's no longer running. This is how `gh` 2.108.0 behaves, the latest version
as of December 24, 2026. The output was captured without GitHub: the command
got its answers from a **stand-in**, a small program on the same computer,
and that's where the `github.example` address comes from. GitHub itself
doesn't count a canceled check as passed, but a script that trusts the exit
code does.

💡 The `gh pr checks` page describes code 8 and says nothing about the code
for a canceled check. Before you decide something based on the exit code of
someone else's command, find out which codes it promises.

Ask not for the code but for the outcome of each check:

```bash
answer=$(gh pr checks 7 --required --json bucket --jq 'length > 0 and all(.[]; .bucket == "pass")')
if [ "$answer" = true ]; then
    echo "checks passed, merging"
fi
```

The `bucket` field spells out the outcome as a word, and for a canceled run
that word is `cancel`. As for `length > 0`, it's there because "all checks
passed" is true of an empty list as well.

The opposite mistake happens too. The author edited the title, the check
started over, and the previous run was canceled. If you count every canceled
run as red, you'll get a false alarm: the next run of the same check is
green. Look at the latest one.

### The five ways side by side

| how it keeps quiet | what the log shows | how to fix it |
|---|---|---|
| `true` was added | "red," but the step is green | remove it; if the rule isn't ready, use a separate job that isn't required |
| allowed to fail | a failed step in a green job | the same |
| the tool didn't start | a Java error | `shell: bash` |
| the glob found nothing | nothing | say how many files were checked: Part 2 |
| the run was canceled | `fail`, but code 0 | ask for the outcome, not the code |

In four cases out of five, the truth was right there in the log. But "read
the logs" won't help as advice: nobody opens them when the step is green.

---

## Part 2. "Not checked" instead of silence

### An empty delivery

In all five cases, the check either found something bad or never took place,
and what came out was "all good." Let's start the repairs with our own rule.
Nobody opens a pull request without a single file. If the list is empty,
we're looking in the wrong place:

```java
public List<String> changedFiles() {
    if (diff().isEmpty()) {                                          // nothing delivered: wrong place to look
        throw new IllegalStateException("no files found in the pull request");
    }
    return diff("--diff-filter=d");                                  // the rest is as in Article 1
}
```

`diff` is the same git call as before, only now it gets its options from
outside. First we count all the files, deleted ones included. Otherwise,
a pull request that does nothing but remove `.env` would get stuck at the
gate as "not checked."

`Gate.ask` from Article 1 will catch the exception. Replace `Request` with
the file from "The full example" and leave everything else alone for now.
Build it, and compare `main` with `main` again:

```
not checked · no .env file — no files found in the pull request
green · no WIP mark
Result: not checked
```

### Green says what it looked at

The rule about markers needs only settings files. A pull request with
a picture doesn't have any, and that's no reason to close the gate. But let
the rule say so out loud:

```java
return Verdict.green("settings files checked: " + files.size());
```

You changed `kassa.yml`, and the report says "settings files checked: 0"?
Then the rule was looking somewhere else. A bare "green" wouldn't have shown
you that.

Why not answer "not checked" here as well? Because there are different kinds
of empty:

| what's empty | answer | why |
|---|---|---|
| the whole pull request | not checked | nobody opens one like that: we're looking in the wrong place |
| there are no settings files in it | green, "checked: 0" | there really is nothing for the rule to look at |
| git didn't answer | not checked | we know nothing about the files |

Make zero settings files red, and a pull request with a single picture will
never get through. Before long, someone will turn a rule like that off
altogether.

---

## Part 3. Every rule has a bad sample

### A rule without a sample

The third rule, `NoConflictMarkers`, looks for the marker in settings. Code
with a marker won't build; the compiler will tell you about it. But nobody
reads settings until startup.

```java
public Verdict check(Request request) {
    List<String> files = request.changedFiles().stream().filter(NoConflictMarkers::isSettings).toList();
    List<String> found = files.stream().filter(file -> hasMarker(request.text(file))).toList();
    if (found.isEmpty()) {
        return Verdict.green("settings files checked: " + files.size());
    }
    return Verdict.red("leftover conflict marker: " + String.join(", ", found));
}
```

Take the remaining files from "The full example". To see the rule without
its samples, delete the last two in `ControlTest`, the ones about conflict
markers. In the one that's now last, replace the `)),` at the end with
`)));`. Run `mvn verify`:

```
[ERROR]   ControlTest.everyRuleHasGoodAndBadSample:78 [samples for rule 'no conflict markers']
Expecting ListN:
  []
to contain:
  [GREEN, RED]
```

The new test, `ControlTest`, went red. A check that checks another check is
called a **control**. This one goes through the rules of the gate and looks
for two **samples** for each of them: a good one, where the rule is green,
and a bad one, where it's red. No bad sample means nobody has seen the rule
go red, and it isn't let into the gate:

```java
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
```

Why not write an ordinary test for each rule, like `GateTest` in Article 1?
An ordinary test is easy to forget, and the build won't say a word: it runs
the tests that are there. `ControlTest` starts from the list of rules. As
soon as a line shows up in `Gate.RULES`, that rule is asked for its samples.

For the same technique applied to rules that read the project's own files,
see [Article 11](https://hammerhall.io/en/ledger/articles/11-guard-tests) of
the "From Spring to a System" cycle.

### A sample is a small pull request

Put both samples back. A sample says which rule to ask, what was delivered,
and what the rule has to answer:

```java
new Sample("no conflict markers", "ordinary settings",
        lavka -> lavka.commit("config/kassa.yml", "nds: 20\n").request("Till", ""),
        Verdict.green("settings files checked: 1")),
new Sample("no conflict markers", "marker in the till settings",
        lavka -> lavka.commit("config/kassa.yml", "<<<<<<< HEAD\nnds: 20\n").request("Till", ""),
        Verdict.red("leftover conflict marker: config/kassa.yml")));
```

`TestRepo` from Article 1 creates the shop, and the rule is asked the same
way as in the real gate, through `Gate.ask`:

```java
Verdict verdict = Gate.ask(rule, sample.request().apply(new TestRepo(dir)));

assertThat(verdict).isEqualTo(sample.expected());
```

Repeat the mistake from Part 1: in the rule's list of file endings, leave
`.yaml` and `.properties` and remove `.yml`. Both samples will go red:

```
expected: Verdict[color=GREEN, reason=settings files checked: 1]
 but was: Verdict[color=GREEN, reason=settings files checked: 0]
…
expected: Verdict[color=RED, reason=leftover conflict marker: config/kassa.yml]
 but was: Verdict[color=GREEN, reason=settings files checked: 0]
```

The good sample did get its green, but with zero files, and that was enough
to give the mistake away.

### Going red for the right reason

`isEqualTo` compares both the color and the reason. The color alone isn't
enough. Picture a simpler control: we gave the gate a bad sample and got
a nonzero code, so the rule works. Now think back to the `target/clases`
typo. Java didn't find the class and exited with code 1, the same code as
a red answer. The control is satisfied, even though the rule never ran.

That's why a sample spells out the words the rule has to refuse with. The
price: change the text of the reason, and you have to change the sample too.

### How many samples you need

Two are enough for a rule to be let into the gate, but not enough to trust
it. `NoEnvFile` has five:

| sample | which mistake in the rule it catches |
|---|---|
| a new price and `.env.example` | red on any name with `.env` in it |
| `.env` | the rule doesn't find anything |
| `.env` in the `café` folder | the name came in quotes |
| deletion only | a deleted file was counted as delivered |
| nothing delivered | an empty list was taken for a clean one |

And `prod.env` from Article 1 isn't among them. Start with a sample:

```java
// fragment: add this to SAMPLES, next to the other "no .env file" samples
new Sample("no .env file", "prod.env",
        lavka -> lavka.commit("prod.env", "DB_PASSWORD=primer\n").request("Settings", ""),
        Verdict.red("file with passwords: prod.env")),
```

```
expected: Verdict[color=RED, reason=file with passwords: prod.env]
 but was: Verdict[color=GREEN, reason=files checked: 1]
```

Now fix `isEnv`: replace `name.equals(".env")` with `name.endsWith(".env")`.
The new sample will turn green, and the five earlier ones will make sure you
didn't break what already worked. If you'd started with the fix, you'd be
left guessing whether the sample catches anything at all.

This change isn't in "The full example": it's yours to make.

### Where to keep a bad sample

The simplest way is to put the bad file in `src/test/resources` and commit
it. That won't work with `.env`: your own gate won't let the pull request in.

```
red · no .env file — file with passwords: src/test/resources/obrazec/.env
```

A third-party password scanner may do the same: it doesn't know that this is
a sample. Making an exception for the folder means setting up a place where
a real password won't be noticed either.

That's why the test writes the bad file itself, to a temp folder, and after
the test the folder is gone. The value in it is one you'd never take for
a real password: `DB_PASSWORD=primer`.

### A library for the rules to come

The rules in this article get by with git and ordinary strings. But a lot of
what's worth asking about is written in YAML: the workflows themselves, the
settings of bots. A rule about workflows has to know what's a job, what's
a step, and what's a comment, and `grep` can't tell them apart. That's why
the sandbox now has **SnakeYAML**, a library that reads YAML and returns
ordinary `Map`s and `List`s. Spring Boot itself uses it to parse
`application.yml`, and the parent in `pom.xml` knows its version.

The gate also needs the library when it runs, and `java -cp target/classes`
knows nothing about it. So on every build, a plugin in `pom.xml` puts it in
the `target/lib` folder, and the command to run the gate is now this:

```bash
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

The quotes are there so that the asterisk is read by Java and not by bash.
On Windows, put `;` between the paths instead of `:`. The same thing changed
in the last line of `check.yml`. The earlier rules work as they did before,
and new ones won't need any more changes to `pom.xml`.

---

## Part 4. Seeing red on GitHub

`ControlTest` runs on every pull request: in `check.yml`, the `mvn verify`
step comes before the one that asks the rules. The whole control is eleven
small repositories and a couple of seconds.

But the test knows nothing about GitHub. Add `|| true` to the last step of
`check.yml`, and `mvn verify` will stay green. Nor will it see that the
branch ruleset is set to `Disabled`.

You could write one more test that looks for the strings `|| true` and
`continue-on-error` in `check.yml`. It will catch the words you listed, and
the branch settings aren't in that file at all. So this calls for a bigger
bad sample, a real pull request:

1. In a new branch, commit a `.env` with the line `DB_PASSWORD=primer`. If
   git won't take the file, add it with `git add -f`. Open a pull request
   named "Bad pull request, on purpose". Make it a regular one, not a draft:
   GitHub won't let you merge a draft anyway.
2. Wait for a red `gates` and read the reason in the log. It should be about
   `.env`.
3. Check that you can't merge.
4. Close the pull request and delete the branch.

Repeat the trial whenever you change `check.yml`, the name of the job, or the
branch settings. The rules stay the same in that case, so `ControlTest` won't
say a thing about it.

There's one thing neither the control nor the trial will show you: a mistake
you didn't think of. A sample checks only what's in it. So when something bad
does get through, you first turn it into a sample, and only then fix the
rule.

---

## Break it yourself

Start with the finished sandbox: it's all green. After each break, put
everything back the way it was.

**1. Take a rule out of the gate.** Delete `new NoWipMark()` from
`Gate.RULES`. The rule itself is intact; it's just that nobody calls it
anymore. The samples are still there, but there's no one left to ask:

```
[ERROR]   ControlTest.sampleGetsItsAnswer:70 [gate rules]
Expecting ArrayList:
  ["no .env file", "no conflict markers"]
to contain:
  ["no WIP mark"]
```

**2. Simplify the git call.** In `Request.diff`, remove `"-z"` and split the
output by `"\n"` instead of `"\0"`. For names in plain ASCII, it makes no
difference. One sample goes red, the `.env` in a folder with an accented name:

```
expected: Verdict[color=RED, reason=file with passwords: café/.env]
 but was: Verdict[color=GREEN, reason=files checked: 1]
```

Git put the name in quotes, and the file came to be called `.env"`. The rule
didn't recognize it.

**3. Trust the color without the reason.** In `sampleGetsItsAnswer`, compare
only the color: `assertThat(verdict.color()).isEqualTo(sample.expected().color())`.
Then remove `.yml` from the list again. The bad sample will go red, and the
good one will stay green: the test no longer finds out that zero files were
checked. A single line weakened the control, and only the second sample
noticed the mistake.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The `.env` rule had already gone red before. Why did it still answer
   "green" where there was nothing to look at?
2. How is `continue-on-error: true` like `|| true`? How do you try out a rule
   without lying about the result?
3. Why is the step with `| tee report.txt` green, even though Java didn't
   start? What will `shell: bash` change?
4. `grep` has three exit codes. Which two of them can't `if` tell apart, and
   what did that lead to?
5. Why isn't the exit code of `gh pr checks` enough for a script? What is
   `length > 0` doing in the new condition?
6. An empty pull request is "not checked," but a pull request without
   settings is green. Why are the answers different?
7. What's the difference between "it went red" and "it went red for the right
   reason"?
8. A rule let a bad file through. Why do you write a sample first and fix the
   rule after that?
9. Which break in the gate won't `ControlTest` see, and what will catch it?

---

## What's next

[Article 3, "A check is a dependency too"](https://hammerhall.io/en/ledger/assurance/3-gates-as-dependency):
the gate stands in one shop, and the city has many shops. How to give them
all the same gate without breaking every shop with each new version of it.

## Sources

* [GitHub: Workflow syntax, `shell`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idstepsshell):
  which command a step is run with and when `pipefail` is on;
* [GitHub: Contexts, `steps`](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#steps-context):
  how a step's `outcome` differs from its `conclusion` with
  `continue-on-error`;
* [GitHub CLI: gh pr checks](https://cli.github.com/manual/gh_pr_checks):
  the `bucket` field and the exit codes;
* [GNU grep: Exit Status](https://www.gnu.org/software/grep/manual/grep.html#Exit-Status):
  the three codes of `grep`;
* [Bash: Pipelines](https://www.gnu.org/software/bash/manual/bash.html#Pipelines):
  whose exit code a pipeline has and what `pipefail` changes.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2. `.gitignore`, `Rule`, `Git`,
`NoWipMark`, and the `GateTest` test stay as they were in Article 1. The new
files are `NoConflictMarkers` and `ControlTest`. Replace the others below in
full.

`pom.xml` gains SnakeYAML and a plugin that puts it in `target/lib`:

```xml
<!-- pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- only for versions of libraries and plugins -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>vorota</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <properties>
        <java.version>25</java.version>
    </properties>
    <dependencies>
        <dependency>                              <!-- reads YAML; the parent sets the version -->
            <groupId>org.yaml</groupId>
            <artifactId>snakeyaml</artifactId>
        </dependency>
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
    <build>
        <plugins>
            <plugin>                              <!-- puts the libraries in target/lib -->
                <groupId>org.apache.maven.plugins</groupId>
                <artifactId>maven-dependency-plugin</artifactId>
                <executions>
                    <execution>
                        <goals>
                            <goal>copy-dependencies</goal>
                        </goals>
                        <configuration>
                            <includeScope>runtime</includeScope>
                            <outputDirectory>${project.build.directory}/lib</outputDirectory>
                        </configuration>
                    </execution>
                </executions>
            </plugin>
        </plugins>
    </build>
</project>
```

In `check.yml`, change one line, the last one:

```yaml
# .github/workflows/check.yml: the last line
        run: java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD
```

What's new in `Request` is the check for an empty pull request and the `text`
method:

```java
// src/main/java/example/vorota/Request.java
package example.vorota;

import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/** A pull request: the repository, what it merges into, what it merges, the title, the description. */
public record Request(Path repo, String base, String head,
                      String title, String description) {

    /** The files the pull request added or changed. Not a single file in it means "not checked". */
    public List<String> changedFiles() {
        if (diff().isEmpty()) {
            throw new IllegalStateException("no files found in the pull request");
        }
        return diff("--diff-filter=d");
    }

    /** The contents of a file, as the pull request delivered it. */
    public String text(String file) {
        return Git.run(repo, "show", head + ":" + file);
    }

    private List<String> diff(String... options) {
        List<String> args = new ArrayList<>(List.of("diff", "-z", "--name-only"));
        args.addAll(List.of(options));
        args.add(base + "..." + head);
        String output = Git.run(repo, args.toArray(String[]::new));
        return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
    }
}
```

In `Verdict`, green has learned to say what it looked at:

```java
// src/main/java/example/vorota/Verdict.java
package example.vorota;

/** The answer of one rule: a color and a reason in words. */
public record Verdict(Color color, String reason) {

    /** Three answers. Each has a word for the report and an exit code for GitHub. */
    public enum Color {
        GREEN("green", 0),
        RED("red", 1),
        NOT_CHECKED("not checked", 2);

        final String word;
        final int code;

        Color(String word, int code) {
            this.word = word;
            this.code = code;
        }
    }

    static Verdict green() {
        return green("");
    }

    /** A green that says what it looked at. */
    static Verdict green(String seen) {
        return new Verdict(Color.GREEN, seen);
    }

    static Verdict red(String reason) {
        return new Verdict(Color.RED, reason);
    }

    static Verdict notChecked(String reason) {
        return new Verdict(Color.NOT_CHECKED, reason);
    }

    /** The tail of a report line: the reason, if there is one. */
    String tail() {
        return reason.isEmpty() ? "" : " — " + reason;
    }
}
```

```java
// src/main/java/example/vorota/NoEnvFile.java
package example.vorota;

import java.util.List;

/** A .env file with passwords stays out of the repository; a .env.example template is fine. */
public class NoEnvFile implements Rule {

    @Override
    public String name() {
        return "no .env file";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = request.changedFiles();
        List<String> found = files.stream().filter(NoEnvFile::isEnv).toList();
        if (found.isEmpty()) {
            return Verdict.green("files checked: " + files.size());
        }
        return Verdict.red("file with passwords: " + String.join(", ", found));
    }

    private static boolean isEnv(String file) {
        String name = file.substring(file.lastIndexOf('/') + 1);
        return name.equals(".env") || name.startsWith(".env.") && !name.equals(".env.example");
    }
}
```

```java
// src/main/java/example/vorota/NoConflictMarkers.java
package example.vorota;

import java.util.List;

/** A conflict marker in a settings file: code won't build with one; settings go unread until startup. */
public class NoConflictMarkers implements Rule {

    private static final List<String> SETTINGS = List.of(".yml", ".yaml", ".properties");

    @Override
    public String name() {
        return "no conflict markers";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = request.changedFiles().stream().filter(NoConflictMarkers::isSettings).toList();
        List<String> found = files.stream().filter(file -> hasMarker(request.text(file))).toList();
        if (found.isEmpty()) {
            return Verdict.green("settings files checked: " + files.size());
        }
        return Verdict.red("leftover conflict marker: " + String.join(", ", found));
    }

    private static boolean isSettings(String file) {
        return SETTINGS.stream().anyMatch(file::endsWith);
    }

    private static boolean hasMarker(String text) {
        return text.lines().anyMatch(line -> line.startsWith("<<<<<<< "));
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

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers());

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

`TestRepo` gains a `delete` method:

```java
// src/test/java/example/vorota/TestRepo.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;

/** A shop for a test: a repository in a temp folder, one commit on main, and the work branch on top. */
final class TestRepo {

    private final Path dir;

    TestRepo(Path dir) {
        this.dir = dir;
        Git.run(dir, "init", "-q", "-b", "main");
        Git.run(dir, "config", "user.name", "Courier");
        Git.run(dir, "config", "user.email", "kurer@example.invalid");
        Git.run(dir, "config", "commit.gpgsign", "false");
        commit("menu.txt", "latte 250\n");
        Git.run(dir, "switch", "-q", "-c", "work");
    }

    /** Write a file and commit it; with -f, even one listed in .gitignore goes in. */
    TestRepo commit(String file, String text) {
        Path path = dir.resolve(file);
        try {
            Files.createDirectories(path.getParent());
            Files.writeString(path, text);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        Git.run(dir, "add", "-f", file);
        Git.run(dir, "commit", "-q", "-m", "Delivered " + file);
        return this;
    }

    /** Delete a file and commit. */
    TestRepo delete(String file) {
        Git.run(dir, "rm", "-q", file);
        Git.run(dir, "commit", "-q", "-m", "Removed " + file);
        return this;
    }

    /** A pull request from work into main. */
    Request request(String title, String description) {
        return new Request(dir, "main", "work", title, description);
    }
}
```

In `ControlTest`, `@FieldSource` takes the samples from the `SAMPLES` field
and runs the test on each of them:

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
                    Verdict.red("leftover conflict marker: config/kassa.yml")));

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

```bash
#!/usr/bin/env bash
# lavka.sh — builds target/lavka: on work, a new price, a forgotten .env, and settings with a conflict marker
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "latte 250" >menu.txt
git add menu.txt
git commit -q -m "Menu"

git switch -q -c work
echo "latte 270" >menu.txt
echo "DB_PASSWORD=primer" >.env
mkdir config
cat >config/kassa.yml <<'YML'
<<<<<<< HEAD
nds: 20
=======
nds: 22
>>>>>>> main
YML
git add -f menu.txt .env config
git commit -q -m "Latte 270"

echo "Done: target/lavka, branches main and work"
```
