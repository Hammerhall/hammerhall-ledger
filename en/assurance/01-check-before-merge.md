# Check first, then merge: required status checks on GitHub

> "A Check You Can Trust" · Article 1 · 30 min read
>
> **Who it's for.** You write Java and open pull requests on GitHub.
> You've seen the green check mark and the red X under them, but you may
> never have written a workflow of your own.
>
> **What's inside.** Why a red X on its own doesn't stop anyone from
> merging a pull request, and which setting changes that. How to write
> a gate: a program that looks at a pull request, says "red," and gives
> the reason. And when GitHub counts a check as passed even though it
> never ran.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your
> own computer.

---

## Why check before the merge

The city where The Anvil coffee shop stands lives on what the carts bring
in: beans, dishes, shop signs. One evening a ring of keys to someone
else's warehouse rode in among the sacks. Nobody noticed until morning. By
then everyone who had helped unload the cart had seen the keys, and the
locks had to be changed.

It's the same with code. A developer at the coffee shop raised the price
of a latte and committed `.env`, the file with the database password,
along with it. The reviewer was looking at the price. The pull request was
merged, and in the morning someone noticed the file and deleted it in the
next commit. It's no longer in the folder, but git remembers the previous
commit too:

```bash
git show HEAD~1:.env
```

```
DB_PASSWORD=primer
```

Deleting the file added one more commit to the history, and the old one
stayed where it was. Everyone who ran `git pull` already has it. That's
why you change the password: GitHub's documentation advises starting with
that, not with cleaning up the history.

If the gate had stopped the pull request, the author would have removed
the file from their own branch, and it would never have been in `main`.

🔑 It's cheaper to keep something bad out than to hunt for it inside.
That's why the check comes before the merge.

If you're here because a red X didn't stop a merge, the cause is usually
the same: the check wasn't required. You turn that on in the branch
settings, and Part 3 goes through it step by step.

🔴 With passwords, the gate does only half the job. The pull request's
branch is already on GitHub, so a password in it has to be changed too.
But it didn't get into `main`: the rest of the team won't download it, and
it won't end up in a build.

The example that runs through the series is the `vorota` sandbox, a small
Maven project on Java 25. Its rules are ordinary classes, with no Spring in
the code. The practice shop is a small git repository with two branches,
`main` and `work`; the `lavka.sh` script creates it. The names are Russian
words: `vorota` is a gate, `lavka` is a shop. All of this is in "The full
example" at the end of the article, along with the `import` lines: the short
snippets leave them out.

---

## Part 1. A rule is a class

### Why not a one-liner

The first idea is to get by with a couple of lines of bash. Ask git which
files changed, and look for `.env` among them:

```bash
if git diff --name-only main...work | grep -q '\.env$'; then
    echo "red: a .env file"
    exit 1
fi
```

`main...work`, with three dots, means what the `work` branch has done since
it split off from `main`. `grep` looks for names that end in `.env`.

`exit 1` ends the script with an **exit code** of 1. An exit code is the
number a program hands to the system when it finishes: zero means "all
good," anything else means "no." GitHub goes by it too: a build step that
exits with anything but zero is red.

Let's give these lines six pull requests:

| what was delivered | answer | what we need |
|---|---|---|
| `.env` | red | red |
| `prod.env` | red | red |
| `.env.example`: variable names without values | green | green |
| `.env.local`: the same passwords, but for your own machine | green | **red** |
| `.env` in the `café` folder | green | **red** |
| `.env`, but there's no `main` branch around | green | **"couldn't look"** |

`.env.local` is easy to explain: nobody thought of that name. The `café`
folder is trickier. Because of the `é`, git prints the name in quotes:
`"caf\303\251/.env"`. It no longer ends in `.env` but in `.env"`, and
`grep` walks right past it.

The last row is the worst of all. Git didn't find the branch and exited
with an error. `grep` got an empty list, found nothing in it, and the check
answered "go ahead." It did print the error, but who reads the log of
a green check?

You could fix this in bash, too. But more rules will come after the first
one, and each of them needs a table of cases like this and a clear refusal.
So here a rule is a Java class: you write it and test it like any other
code. The price is a build: before you can ask the gate, you have to build
it.

### What's being delivered

A pull request is a branch someone asks to merge into another one, plus the
author's words about it. That's exactly how we'll write it down:

```java
public record Request(Path repo, String base, String head,          // where, merged into what, what's merged
                      String title, String description) {           // the author's words
    …
```

The title and the description are the travel papers: they tell you what's
being delivered and why. The files come from the same `git diff`:

```java
public List<String> changedFiles() {
    String output = Git.run(repo, "diff", "-z", "--name-only", "--diff-filter=d", base + "..." + head);
    return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
}
```

* `-z` puts a null character between the names and returns them as is,
  without quotes. The `café` folder is now in plain sight;
* `--diff-filter=d` means everything except deleted files. Removing `.env`
  from the repository isn't forbidden;
* `Git.run` runs git and returns what it printed. If git exits with an
  error, `Git.run` throws an exception. An error can no longer pass itself
  off as an empty list.

### What a rule can answer

A rule has three possible answers:

```java
public record Verdict(Color color, String reason) {                 // a color and a reason in words

    public enum Color {
        GREEN("green", 0),                                           // checked, good
        RED("red", 1),                                               // checked, bad
        NOT_CHECKED("not checked", 2);                               // there was no check
        …
```

The number next to the word is the exit code the gate will finish with.

Why aren't two answers enough? Think back to the last row of the table: git
didn't find the branch. Saying "red" would be dishonest: nobody saw a file
with a password. Saying "green" would be dangerous: nobody looked for one.
"Not checked" closes the gate just as red does, but it shows the author
that what needs fixing is the check, not their change.

### The first rule

A rule has a name for the report and a single question:

```java
public interface Rule {

    String name();

    Verdict check(Request request);                                  // what do you say about this request?
}
```

The `NoEnvFile` class keeps out files with passwords:

```java
public Verdict check(Request request) {
    List<String> found = request.changedFiles().stream().filter(NoEnvFile::isEnv).toList();
    if (found.isEmpty()) {
        return Verdict.green();
    }
    return Verdict.red("file with passwords: " + String.join(", ", found));   // everything found, by name
}

private static boolean isEnv(String file) {
    String name = file.substring(file.lastIndexOf('/') + 1);                  // the name without folders
    return name.equals(".env") || name.startsWith(".env.") && !name.equals(".env.example");
}
```

The reason names the file, but not what's in it. Everyone who can see the
pull request will read the report.

The second rule, `NoWipMark`, reads the author's words. WIP is short for
"work in progress." People put it in a title to show their colleagues
something unfinished, and then a pull request with that mark gets merged by
mistake. If "WIP" turns up in the title or the description, the rule
answers red.

### Where the rules get it wrong

Both rules are short, and both get things wrong:

| pull request | answer | what's wrong |
|---|---|---|
| `prod.env` was delivered | green | a miss: `isEnv` doesn't know that name |
| the title "SWIPE menu" | red | a false alarm: "WIP" was found inside a word |

Four lines of bash would have caught `prod.env`, and the rule lost it.

These mistakes aren't equal. A false alarm comes to light right away: the
author runs into the gate and comes to sort it out. Nobody learns about
a miss until the password surfaces somewhere. If you're not sure which way
a rule should err, let it stop someone for nothing now and then.

💡 Don't rush to teach `isEnv` the name `prod.env`. Article 2 shows how to
do it without breaking what already works.

### What's for the gate, and what's for a person

The reviewer at the start of the article was looking at the price, and that
was the right job for a reviewer: a program doesn't know whether the price
is correct. The gate gets questions with an exact answer. Is there a `.env`
file in the pull request? Does the title say "WIP"? Whoever asks, the
answer is the same, and by the fortieth file a person will forget to ask.

"Is the name clear?" isn't a question for the gate: two reviewers will
answer it differently. A rule like that would start an argument in every
pull request, and before long people would ask you to remove it.

---

## Part 2. The gate is either closed or open

### All the reasons at once

A city gate can have any number of guards, but there's no opening it
halfway. The program gives one answer too, no matter how many rules there
are:

```java
static Color run(List<Rule> rules, Request request, PrintStream out) {
    List<Color> answers = new ArrayList<>();
    for (Rule rule : rules) {                                        // ask them all, even after a red one
        Verdict verdict = ask(rule, request);
        out.println(verdict.color().word + " · " + rule.name() + verdict.tail());   // tail is the reason
        answers.add(verdict.color());
    }
    …
```

After that, the method combines the answers into one. A single red makes
the whole result red. If nothing is red but something wasn't checked, the
result is "not checked." Green is left for the case when everything is
green.

There's no point in stopping at the first red. For the author, every
attempt is a commit, a push, and a wait. Three reasons one at a time mean
three such rounds; all three in one list mean just one.

### A rule crashed

```java
static Verdict ask(Rule rule, Request request) {
    try {
        return rule.check(request);
    } catch (RuntimeException e) {                                   // it crashed, so it checked nothing
        return Verdict.notChecked(e.getMessage());
    }
}
```

⚠️ A common mistake is to log the exception and move on. Then you can't
tell a crashed rule from a satisfied one: neither of them found anything.
Here a crashed rule doesn't keep the others from being asked, but the gate
stays closed.

This comes at a price. If a rule itself breaks, every pull request gets
stuck, even the ones where everything is fine, until someone fixes the
rule. We pay it knowingly: a stoppage is visible right away, and
a password that slipped through isn't.

### Try it yourself

Put the files from "The full example" in a folder named `vorota`; there are
thirteen of them. Build the sandbox, create the shop, and ask the gate. On
Windows, run the commands in Git Bash. If you see gibberish instead of `·`
and `—`, add the `-Dstdout.encoding=UTF-8` flag right after `java`.

```bash
mvn verify
bash lavka.sh
export PR_TITLE="WIP: latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp target/classes example.vorota.Gate target/lavka main work
echo $?
```

```
red · no .env file — file with passwords: .env
red · no WIP mark — WIP in the title: WIP: latte 270
Result: red
1
```

The script repeated the coffee shop developer's mistake: the `work` branch
has a new price and a forgotten `.env`. The gate takes the author's words
from the `PR_TITLE` and `PR_DESCRIPTION` variables, because that's how
GitHub will pass them. `echo $?` prints the exit code.

---

## Part 3. The gate on GitHub

### Why not on your own machine, before the commit

You can ask the rules earlier than that. Git can run a script before every
commit or push: that's called a **hook**. It answers right away, and the
password never even gets to GitHub.

But a hook lives in the `.git/hooks` folder, and `git clone` doesn't bring
other people's hooks with it: your colleague has none until they install
their own. And once they have it, a single flag gets around it:
`git commit --no-verify`. A hook saves time for whoever set it up. It's the
gate on GitHub that holds everyone to a rule. It's good to have both.

### When to run it

**GitHub Actions** is a GitHub service that runs your commands in response
to events in the repository: a pull request was opened, a branch was
merged. There's nothing to install. In public repositories, the standard
machines are free; in private ones, run time counts against your plan.

What to run, and when, is written in a **workflow**: a file in the
`.github/workflows` folder. It's carried out by a **runner**, a clean
machine GitHub provides for the duration of the run.

```yaml
on:
  pull_request:
    types: [opened, synchronize, reopened, edited]       # opened, new commit, reopened, new wording

permissions:
  contents: read                                         # reading the code is enough for the gate

jobs:
  gates:                                                 # a job; its name shows up under the pull request
    runs-on: ubuntu-24.04
    timeout-minutes: 10                                  # a hung job gets stopped; the default is six hours
```

* `on`: which events to run on;
* `permissions`: what the run may do with the repository. The gate needs to
  read the code, and nothing more. Permissions get an article of their own,
  [Article 4](https://hammerhall.io/en/ledger/assurance/4-token-rights);
* `jobs`: the **jobs** of the run, each with its own runner and its own
  steps. Here there's just one, `gates`.

`edited` is there on purpose: by default, only the first three events start
a workflow. Without it, the author would take "WIP" out of the title, and
the check would stay red because nobody called it a second time.

### What to run

A job's steps run in order, and a red step stops the rest:

```yaml
steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
    with:
      fetch-depth: 0                                     # the whole history, not a single commit
  …
  - name: Build the gate
    run: mvn -B -ntp verify
  - name: Ask the rules
    env:
      BASE: origin/${{ github.base_ref }}                # the branch we're merging into
      PR_TITLE: ${{ github.event.pull_request.title }}
      PR_DESCRIPTION: ${{ github.event.pull_request.body }}
    run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

* `uses` calls a ready-made **action**: `checkout` puts the code on the
  runner, and `setup-java`, hidden behind the ellipsis, installs JDK 25.
  The number after `@` is a commit of that action. Why not the short tag
  `v7`? That's in
  [Article 3](https://hammerhall.io/en/ledger/assurance/3-gates-as-dependency);
* by default, `checkout` downloads a single commit, so there's nothing to
  compare the branch with. Hence `fetch-depth: 0`;
* `HEAD` here is a test merge. GitHub merges the branch with `main` on its
  own and checks what comes out of it.

🔴 The title is written by the author of the pull request, and in a public
repository that's anyone at all. Put `${{ … }}` right in the `run` line, and
GitHub will paste the title into the command before bash gets to read it.
A title like `a"; ls; echo "` will be executed. Passed through `env`, it
stays text.

Look for the answer in the pull request, on the **Checks** tab: you'll find
the `gates` job there, its steps, and a log for each one. The log of the
"Ask the rules" step has the same lines the gate printed in your console.

⚠️ For the `pull_request` event, GitHub takes the workflow from the pull
request itself, from that same test merge. That's how GitHub Actions works
in any repository: a change to `check.yml` is already in effect in the pull
request that delivered it. The same goes for the rule classes if they live
next to the code, as they do in the sandbox. That's why changes to the check
itself are read by a human, line by line.

### The X is red, but you can still merge

Put `check.yml` in `main` and open a pull request with a `.env` file. A red
X will appear under it, next to the name `gates`. And the merge button works
just as it did before: according to GitHub's documentation, as long as
a check isn't required, you can merge at any time. The answer was shown, but
nobody was stopped.

What does stop a merge is a **required status check**: until it passes, you
can't merge. You turn it on in the repository settings, in a branch ruleset
(Settings → Rulesets → New branch ruleset):

1. Enforcement status: `Active`. ⚠️ A new ruleset starts out as `Disabled`:
   the rules are written down but not in effect;
2. Target branches: the default branch;
3. Require status checks to pass: add `gates`.

GitHub expects this check to have passed at least once in the last seven
days. So merge `check.yml` first and wait for green, and only then turn the
rule on. In a public repository, everyone has rulesets; in a private one,
they come only with a paid plan.

### Green on yesterday's `main`

Two pull requests are green, each on its own. The first one renamed
`menu.txt` to `price.txt`; the second one added a script that reads
`menu.txt`. Git will combine them without a conflict, since the changes are
in different files. And in `main` the script will fail:

```
cat: menu.txt: No such file or directory
```

The second pull request was checked before the first one was merged.

For this case, there's a checkbox next to the required check: "Require
branches to be up to date before merging". With it, a branch that has fallen
behind `main` has to be updated first, and the check runs again. The price
is an extra run after every merge by someone else. The more often people
merge in a project, the more it costs.

### Skipped doesn't mean passed

A single line that looks harmless can weaken a required check. Say you
decided to save minutes and not run the gate when only the docs change. What
happens next depends on where you wrote the condition. Here's what GitHub's
documentation says:

| what happened | what GitHub sees | can you merge |
|---|---|---|
| the job passed | `success` | yes |
| the job failed | `failure` | no |
| the job was skipped by its own `if:` condition | `success` | **yes** |
| the job was waiting for another one through `needs`, and that one failed | the job is skipped | **sometimes, yes** |
| the workflow didn't start: a `paths` or `branches` filter, or `[skip ci]` in the commit | "Waiting for status to be reported" | no, and waiting won't help |

A skipped job checked nothing, and yet for GitHub it's a success. With
a skipped workflow, it's the other way around: there's no answer, and the
pull request hangs until someone figures out why.

Hence the rule for `gates`: the job has no `if:` and no `needs`, and its
workflow has no `paths` and no `branches`. If something has to be skipped,
decide that inside: the job always runs, and it says for itself what it
looked at.

---

## Break it yourself

Start with the finished sandbox: it's all green. After each break, put
everything back the way it was.

**1. Ask the gate after the merge.** Merge the branch and ask the question
again:

```bash
bash lavka.sh
git -C target/lavka switch -q main
git -C target/lavka merge -q work
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp target/classes example.vorota.Gate target/lavka main work
```

```
green · no .env file
green · no WIP mark
Result: green
```

The password is in `main`, and the gate is happy. The branch has been
merged, `main...work` is empty, and the `.env` rule has nothing to look at.
Is it right to call that "green"? That's where Article 2 begins.

**2. Stop at the first red.** In `Gate.run`, after `answers.add(…)`, add
`if (verdict.color() == Color.RED) { break; }` and run `mvn verify`:

```
[ERROR]   GateTest.allReasonsAtOnce:38
Expecting actual:
  "red · no .env file — file with passwords: .env
Result: red
"
to contain:
  ["file with passwords: .env", "WIP in the title: WIP: latte"]
```

The author would have learned about WIP only on the second attempt. What
`GateTest` guards isn't a single rule but the gate's promise: all the
reasons at once.

**3. Forget `fetch-depth: 0`.** Download the shop the way `checkout` does it
without that setting, as a single commit:

```bash
bash lavka.sh
git clone -q --depth 1 --branch work "file://$PWD/target/lavka" target/melko
java -cp target/classes example.vorota.Gate target/melko origin/main HEAD
```

```
fatal: ambiguous argument 'origin/main...HEAD': unknown revision or path not in the working tree.
…
not checked · no .env file — git diff failed, code 128
green · no WIP mark
Result: not checked
```

The exit code is 2, even though there is a `.env` in the shop. In `ask`,
change the answer from `notChecked` to `green()`, and the same gate will
open: you'll get the last row of the table from Part 1. This time, though,
`mvn verify` won't let it through: `brokenRuleIsNotGreen` will go red.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The file with the password was deleted in the next commit. Why do you
   change the password anyway? And what if it only got as far as the pull
   request?
2. The four-line bash check answered "green," even though git exited with an
   error. How did that happen?
3. How does "not checked" differ from red for the author, and how does it
   differ for GitHub?
4. What's worse for a rule, a miss or a false alarm? Give an example of each
   from the article.
5. Why does the gate ask all the rules, even when the first one is already
   red?
6. You have a hook, and it has never let a `.env` through. Why have a gate
   on GitHub, then?
7. The check is red, and the pull request was merged anyway. What did
   someone forget to turn on?
8. How does a skipped job differ from a skipped workflow? What will the
   author see in each case?

---

## What's next

[Article 2, "A check that never fails"](https://hammerhall.io/en/ledger/assurance/2-check-that-never-fails):
in "Break it yourself," the gate called green something it had never looked
at. Where that kind of green comes from, and how to make every rule prove
that it can go red.

## Sources

* [GitHub: Troubleshooting required status checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks):
  a skipped job, a skipped workflow, and the seven-day rule;
* [GitHub: Creating rulesets for a repository](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository):
  a ruleset step by step, with pictures;
* [GitHub: Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#pull_request):
  what triggers `pull_request` and which commit it checks;
* [Git: githooks](https://git-scm.com/docs/githooks):
  which hooks there are and when git calls them;
* [GitHub: Script injections](https://docs.github.com/en/actions/concepts/security/script-injections):
  how the title of a pull request becomes a command;
* [GitHub: Removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository):
  what to do about a password that's already in the history.

---

## The full example, with imports

This is the `vorota` sandbox after Article 1. You need JDK 25, Maven, and
git. Create a `vorota` folder and put the files in it, each at the path from
its first line, along with `pom.xml`:

```xml
<!-- pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- only for versions of JUnit, AssertJ, and plugins -->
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
// src/main/java/example/vorota/Request.java
package example.vorota;

import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;

/** A pull request: the repository, what it merges into, what it merges, the title, the description. */
public record Request(Path repo, String base, String head,
                      String title, String description) {

    /** The files the pull request added or changed. */
    public List<String> changedFiles() {
        String output = Git.run(repo, "diff", "-z", "--name-only", "--diff-filter=d", base + "..." + head);
        return Arrays.stream(output.split("\0")).filter(file -> !file.isEmpty()).toList();
    }
}
```

```java
// src/main/java/example/vorota/Git.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

/** Runs git in the repository folder and returns what it printed. */
final class Git {

    private Git() {
    }

    static String run(Path repo, String... args) {
        List<String> command = new ArrayList<>(List.of("git", "-C", repo.toString()));
        command.addAll(List.of(args));
        try {
            Process process = new ProcessBuilder(command)
                    .redirectError(ProcessBuilder.Redirect.INHERIT)
                    .start();
            String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
            int code = process.waitFor();
            if (code != 0) {
                throw new IllegalStateException("git " + args[0] + " failed, code " + code);
            }
            return output;
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("git " + args[0] + " was interrupted", e);
        }
    }
}
```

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
        return new Verdict(Color.GREEN, "");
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
// src/main/java/example/vorota/Rule.java
package example.vorota;

/** One rule of the gate: its name and what it says about a pull request. */
public interface Rule {

    String name();

    Verdict check(Request request);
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
        List<String> found = request.changedFiles().stream().filter(NoEnvFile::isEnv).toList();
        if (found.isEmpty()) {
            return Verdict.green();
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
// src/main/java/example/vorota/NoWipMark.java
package example.vorota;

/** WIP (work in progress): the author marked it as unfinished. That doesn't get merged. */
public class NoWipMark implements Rule {

    @Override
    public String name() {
        return "no WIP mark";
    }

    @Override
    public Verdict check(Request request) {
        if (request.title() == null || request.description() == null) {
            return Verdict.notChecked("title or description not passed");
        }
        if (request.title().contains("WIP")) {
            return Verdict.red("WIP in the title: " + request.title());
        }
        if (request.description().contains("WIP")) {
            return Verdict.red("WIP in the description");
        }
        return Verdict.green();
    }
}
```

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

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark());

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

```yaml
# .github/workflows/check.yml
name: check

on:
  pull_request:
    types: [opened, synchronize, reopened, edited]

permissions:
  contents: read

jobs:
  gates:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          fetch-depth: 0
      - uses: actions/setup-java@d1374f8ac74474200d16ef8ecee22c7ae7a51880   # v6.3.0
        with:
          distribution: temurin
          java-version: "25"
      - name: Build the gate
        run: mvn -B -ntp verify
      - name: Ask the rules
        env:
          BASE: origin/${{ github.base_ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
        run: java -cp target/classes example.vorota.Gate . "$BASE" HEAD
```

```bash
#!/usr/bin/env bash
# lavka.sh — builds target/lavka: a menu on main, a new price and a forgotten .env on the work branch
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
git add -f menu.txt .env
git commit -q -m "Latte 270"

echo "Done: target/lavka, branches main and work"
```

The tests need a shop of their own: `TestRepo` creates it in a temp folder,
and JUnit deletes it afterward.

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

    /** A pull request from work into main. */
    Request request(String title, String description) {
        return new Request(dir, "main", "work", title, description);
    }
}
```

```java
// src/test/java/example/vorota/GateTest.java
package example.vorota;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import example.vorota.Verdict.Color;

import static org.assertj.core.api.Assertions.assertThat;

/** The whole gate: which lines it prints and which color it answers with. */
class GateTest {

    @TempDir
    Path dir;

    private final ByteArrayOutputStream bytes = new ByteArrayOutputStream();
    private final PrintStream out = new PrintStream(bytes, true, StandardCharsets.UTF_8);

    @Test
    void cleanRequestIsGreen() {
        Request request = new TestRepo(dir).commit("menu.txt", "latte 270\n")
                .request("Latte 270", "Beans cost more now");

        assertThat(Gate.run(Gate.RULES, request, out)).isEqualTo(Color.GREEN);
    }

    @Test
    void allReasonsAtOnce() {
        Request request = new TestRepo(dir).commit(".env", "DB_PASSWORD=primer\n").request("WIP: latte", "");

        assertThat(Gate.run(Gate.RULES, request, out)).isEqualTo(Color.RED);
        assertThat(report()).contains("file with passwords: .env", "WIP in the title: WIP: latte");
    }

    @Test
    void brokenRuleIsNotGreen() {
        Request good = new TestRepo(dir).commit("menu.txt", "latte 270\n").request("Latte 270", "");
        Request lost = new Request(good.repo(), "nowhere", "work", good.title(), good.description());

        assertThat(Gate.run(Gate.RULES, lost, out)).isEqualTo(Color.NOT_CHECKED);
        assertThat(report()).contains("not checked · no .env file");
    }

    private String report() {
        return bytes.toString(StandardCharsets.UTF_8);
    }
}
```

And one last file. The practice shop lives in `target`: there's no reason to
commit it, and `mvn clean` will wipe it out.

```text
# .gitignore
target/
```
