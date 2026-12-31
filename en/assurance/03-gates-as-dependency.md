# A check is a dependency too: pin a reusable workflow to a SHA, not a tag

> "A Check You Can Trust" · Article 3 · 40 min read
>
> **Who it's for.** Several of your repositories need the same checks, and
> you're deciding how to call them: by branch, by tag, or by SHA. To repeat
> the experiments, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** How to put one gate in front of many projects; why
> a project calls it by full SHA and not by tag; how to find out before
> a release which projects the new version will stop, and who has to fix what.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why keep an eye on the gate itself

In the evening, the guards wouldn't let a cart through to the coffee shop:
there was a ring of keys among the sacks. In the morning, the same cart with
the same sacks drove right in. Nothing had changed at the coffee shop
overnight. What had changed was the gate.

In code, the **gate** is a program that looks at a pull request and answers
"green" or "red," and a **shop** is a project's repository. The `work` branch
in the coffee shop's repository changes the price of a latte and carries
a forgotten `.env` file. In the evening, the gate answered:

```
red · no .env file — file with passwords: .env
green · no WIP mark
green · no conflict markers — settings files checked: 0
Result: red
```

In the morning, someone asked it again, about the same commit:

```
green · no WIP mark
green · no conflict markers — settings files checked: 0
Result: green
```

The `.env` rule is gone from the answer. The coffee shop doesn't keep a gate
of its own: it calls the city's shared one, and its settings say "the gate,
version `v1`." During the night, someone took a rule out of the city's gate.
It was getting in the way of the shop next door, so it was removed "just for
a day, we'll put it back." Then the `v1` tag was moved to the new commit.
Nobody warned the coffee shop, and it won't notice by itself: people rarely
count the lines in a green answer.

That's not how you change a library in `pom.xml`. The library is someone
else's, it has a version, and the project moves to a new version when the
project is ready. A set of checks is someone else's program, too, and it
decides whether your change gets merged. So treat it the way you treat
a dependency: know which version you're on, and decide for yourself when to
change it.

If all you need is an answer, tag or SHA, then call it by full SHA; the table
in Part 2 shows what that costs. The article itself goes the whole way. First
we'll put one gate in front of three shops. Then we'll move the tag and see
what the coffee shop saw. Then we'll look from the other side: you're the
gate's owner, you have a new rule, and you need to find out which shops it
will stop before they find out for themselves.

The gate will be the `vorota` sandbox, which now lives in a repository of its
own. A script creates three shops next to it, so you don't need GitHub for the
experiments. The complete files are in "The full example", along with the
`import` lines: the short snippets leave them out.

---

## Part 1. One gate for many shops

### A copy in every shop

The simplest thing to do is copy `vorota` into every repository. On day one,
that works. But think back to Article 2: the gate answered "green" when it
compared `main` with itself, and that had to be fixed. Now the fix has to be
carried over to every copy. In one shop, they'll forget. In another, someone
has already reworked the rule to suit themselves, and you can't simply replace
the file anymore. Six months later, everybody has a "gate," and no two are the
same.

That's why the rules are kept in one repository and the shops call them. This
has a price, too: a single bad change hits everyone at once. What to do about
that is in Parts 2–4.

### A workflow that gets called

A **reusable workflow** is a workflow that another workflow runs. It's a lot
like a method: written once, called from anywhere. An ordinary workflow starts
with an event, and this one has `workflow_call` where the event would be. It
lives in the gate's repository:

```yaml
on:
  workflow_call:                                         # whoever calls it starts it

jobs:
  gates:
    …
    steps:
      - name: Shop code
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: lavka                                    # into the lavka folder
          fetch-depth: 0
      - name: The gate — the commit that was called
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: vorota                                   # into the vorota folder, next to it
          repository: ${{ job.workflow_repository }}     # where this workflow comes from
          ref: ${{ job.workflow_sha }}                   # and which commit it is
```

After that come the steps from Article 1: install the JDK, build the gate, ask
the rules.

* the first `checkout` isn't told what to download, so it takes the shop's
  code. Inside a called workflow, the whole `github` context belongs to the
  shop that made the call. The branch, the title, and the description are the
  shop's as well;
* the rules, though, live in the gate's repository, and getting them takes
  a second `checkout`. GitHub fills in `job.workflow_repository` and
  `job.workflow_sha`: which repository the running workflow came from, and at
  which commit.

⚠️ It's tempting to write `ref: main` in that last line. Then the shop pins
only the workflow file, while the rules themselves arrive fresh every time.
Everything this article says about SHAs stops working, and you can't see that
from the shop.

### The shop calls it with one line

Not much is left of the shop's old `check.yml`:

```yaml
jobs:
  gates:
    uses: gorod/vorota/.github/workflows/gates.yml@v1    # whose, which file, which version
```

Here `uses` belongs to the job, not to a step. A job like this has no
`runs-on` and no steps: all of that is written in the gate. Before the `@`
come the owner, the repository, and the path to the file. After the `@` comes
the **ref**: a branch, a tag, or a commit SHA. The rest of the article is
about it.

On GitHub itself, people trip in two places. Both come from the documentation:
you won't run into them on your own computer.

* the check gets a new name. It was `gates`, and now it's `gates / gates`: the
  shop's job, a slash, the gate's job. Update the name in the branch ruleset,
  or GitHub will keep waiting for the old check, and that one is never coming
  back;
* if the gate's repository is private, you have to open it up to callers:
  Settings → Actions → General → Access. And the second `checkout` will need
  a token of its own: the one GitHub issues for the run can read only the
  shop's repository. In this example, the gate is public. Which permissions
  a check needs is covered in
  [Article 4](https://hammerhall.io/en/ledger/assurance/4-token-rights).

### GitHub on your own computer

Two scripts are enough for the experiments. `gorod.sh` creates three shops in
`target/gorod`: the coffee shop, the bakery, and the bookstore. Each one is
a repository of its own, and in each one `check.yml` calls the gate. The
script's argument decides what goes after the `@`.

`pozovi.sh` does GitHub's part of the work:

```bash
call=$(git -C "$1" show "$3:.github/workflows/check.yml" | grep 'uses: gorod/vorota/' || true)
ref=${call##*@}                                          # what comes after the @
…
git clone -q . "$tmp/vorota"                             # the gate, fresh for every run
git -C "$tmp/vorota" switch -q --detach "$ref"           # the commit the ref points to
…
(cd "$tmp/vorota" && mvn -q compile)
java -cp "$tmp/vorota/target/classes:$tmp/vorota/target/lib/*" example.vorota.Gate "$1" "$2" "$3"
```

It reads the `uses` line on the branch being merged, gets the gate commit
named there, builds it, and asks the rules. On Windows, `java -cp` needs
a semicolon instead of the colon.

---

## Part 2. What goes after the `@`

### The tag was moved

Take the sandbox as Article 2 left it, and add `gates.yml` and both scripts.
Leave the rest alone for now. Commit it, create the tag, open the shops, and
ask the gate about the coffee shop:

```bash
git init -q -b main
git add .
git commit -q -m "City gate"
git tag v1
bash gorod.sh v1
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
bash pozovi.sh target/gorod/kofejnya main work
```

You'll get the red answer from the start of the article, and above it, the
commit of the gate that answered. Your SHAs will be different:

```
Gate @v1, commit baaff77
```

Now you're a gate owner in a hurry. Remove `new NoEnvFile()` from
`Gate.RULES`, commit, and move the tag:

```bash
git commit -q -am "Remove the .env rule for a day"
git tag -f v1
bash pozovi.sh target/gorod/kofejnya main work
```

```
Updated tag 'v1' (was baaff77)
Gate @v1, commit 9855a0b
green · no WIP mark
green · no conflict markers — settings files checked: 0
Result: green
```

The coffee shop's repository still has two commits, both of them old. The
password gets through. There's no point in looking for the cause at the coffee
shop: its history doesn't hold a trace of it.

⚠️ Your own copy of the gate, downloaded earlier, will mislead you as well.
The runner takes the gate fresh for every run and sees the tag in its new
place. But a plain `git fetch` doesn't touch a tag you already have, so
`git log v1` will show you the old commit, with the rule still in it.

Nobody has to mean any harm for this to happen. A **tag** is a name that
points to a commit, and `git tag -f` moves it with one command. GitHub's own
documentation advises the authors of actions to move `v1` to every new `1.x`
version: users get the fixes without lifting a finger. Here they got a hole,
in exactly the same way.

💡 In the settings of a GitHub repository, you can turn on immutable releases:
as long as the release exists, its tag can't be moved or deleted. But that's
up to the gate's owner, and the `uses` line doesn't tell the shop whether it's
on.

### By full SHA

A **SHA** is a commit's number, 40 characters long. Git computes it from the
contents: the files, the author, the date, the previous commit. Change
a single letter, and you get another commit with another number. That's why
you can't move a SHA to different contents.

Open the shops again, this time with the SHA of the earlier gate. The `v1` tag
still points to the new one:

```bash
bash gorod.sh "$(git rev-parse HEAD~1)"
bash pozovi.sh target/gorod/kofejnya main work
```

```
Gate @baaff77c606fbee93584731f2c67027c404478fa, commit baaff77
red · no .env file — file with passwords: .env
green · no WIP mark
green · no conflict markers — settings files checked: 0
Result: red
```

Nobody has fixed anything in the gate since then, and the coffee shop is as
well protected as it was in the evening. Put the rule back in the gate, and
the tag back in its place:

```bash
git revert --no-edit HEAD
git tag -f v1
```

Write the SHA out in full. Your local git will understand seven characters,
too, but GitHub insists on all forty.

### Who decides when to update

| after the `@` | when the shop's checks change | what it costs |
|---|---|---|
| the `main` branch | with every commit to the gate | unfinished work reaches everyone at once |
| the `v1` tag | when someone moves it | fixes arrive by themselves, and so do weakened rules |
| a full SHA | when the shop changes the line | you have to update it yourself |

🔑 With a tag, the gate's owner decides, for everyone at once. With a SHA, each
shop decides for itself.

The price of a SHA is real. Someone finds a bug in the gate and fixes it, but
the shop stays on the old gate until the line is changed. An update bot can
remind you: Dependabot, for one, also updates calls to reusable workflows. But
somebody has to merge the bot's pull request, too. A shop nobody has touched
in years will stay on the old gate. So the gate's owner needs a list: which
shop has what after the `@`. If one person runs the gate and all the projects,
and is ready to fix everything on the spot, a tag will do.

Change the line in a pull request, not in a commit to `main`, and here's why.
According to GitHub's documentation, for the `pull_request` event the workflow
is taken from the test merge, which means the new line is already in it.
`pozovi.sh` does the same. So the first thing a new gate checks is the very
pull request that delivered it. If the gate doesn't fit, that's the only pull
request to go red. The shop's other branches stay on the old gate and won't
notice a thing.

🔴 The author of a pull request can change that line, too. Changes in
`.github/workflows` always have to be read by a human (Article 1).

### More about the ref

⚠️ With a tag, a rerun depends on the button you press. According to GitHub's
documentation, "Re-run all jobs" takes the gate from wherever the tag points
now, and "Re-run failed jobs" takes the commit that was there the first time.
One and the same run can give two different answers. With a SHA, there's no
difference.

💡 For the actions you call in steps, there's also GitHub's lockfile, which
records the commit of each one. It doesn't pin a call to a reusable workflow,
and the documentation tells you to write a full SHA here.

---

## Part 3. A rehearsal before the release

### A new rule: calls by SHA

The gate's owner has drawn a conclusion: shops should call other people's
workflows only by full SHA, and a rule should see to it. The `GatesByCommit`
class collects all the calls and looks for the ones where the `@` isn't
followed by a 40-character SHA:

```java
public Verdict check(Request request) {
    List<String> calls = new ArrayList<>();
    for (String file : workflows(request)) {                         // every workflow in the shop
        calls.addAll(calls(request.text(file)));                     // what this one calls
    }
    List<String> found = calls.stream().filter(call -> !call.matches(FULL_SHA)).toList();
    if (found.isEmpty()) {
        return Verdict.green("calls checked: " + calls.size());
    }
    return Verdict.red("no full SHA after @: " + String.join(", ", found));
}
```

The rule looks at the whole branch, not at the change. A call by tag may have
been there for a year, and today's pull request never touched it. It's
dangerous today all the same. So the list of files comes not from `git diff`
but from `git ls-tree`, which prints what's in a folder at a given commit.

Looking at it this way has a price. On day one, pull requests will go red for
people who never wrote those lines and never touched them. So you fix the old
violations first, in a separate pull request, and only then turn the rule on.

```java
// fragment: the first version of two methods
private static List<String> workflows(Request request) {
    String output = Git.run(request.repo(),
            "ls-tree", "-r", "-z", "--name-only", request.head(), ".github/workflows/");
    return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
}

private static List<String> calls(String text) {
    Map<String, Map<String, Map<String, Object>>> workflow = new Yaml().load(text);
    Map<String, Map<String, Object>> jobs = workflow.get("jobs");    // job name → its fields
    return jobs.values().stream()
            .filter(job -> job.containsKey("uses"))                  // the job calls another workflow
            .map(job -> job.get("uses").toString())
            .toList();
}
```

SnakeYAML reads the YAML (Article 2). Searching for `uses:` with a regular
expression would be shorter, but steps can have `uses`, too: that's where
actions are called, and the rule needs only jobs. A parsed file tells you
outright which field belongs to what. The long type on the left is simply the
structure of the file: the `jobs` section, job names inside it, and fields
inside each job.

Take the remaining files from "The full example". The rule there has already
been fixed. To get the first version, put the `"-r"` flag back after
`"ls-tree"` and remove the line with `startsWith`. In `ControlTest`, delete
the last two samples, and in the one that's now last, replace the `)),` at the
end with `)));`. That leaves three: a full SHA is green, a tag and a short SHA
are red.

Run `mvn verify`. It's all green: the rule answered the good sample and both
bad ones just as it promised.

### Why green tests aren't enough

The rule's author made up the samples, and they contain only what the author
thought of. The shops contain other things as well.

You could release the rule and see what happens. Since the shops call by SHA,
other people's pull requests won't get stuck; the only one to go red is the
one that delivers the new gate. But in every shop, that will happen on
a different day, and every shop will come to you with the same question: is
this ours to fix, or yours? And if it was the gate that got it wrong, you'll
need yet another version, and everyone who has already switched will have to
switch again.

A **rehearsal** answers sooner. You ask the old gate and the new one the same
question about a copy of the project and see where the answers differ. The
project itself doesn't change.

### A rehearsal on copies

What should you ask about? The most harmless change there is: a new file in
the shop with a single word in it, "hello." The old gate will let it through.
If the new one stops it, the problem isn't the change but something that has
been in the shop for a long time.

The `repeticiya.sh` script builds both versions of the gate and goes around
the shops. The heart of it is this:

```bash
git clone -q --branch main "$shop" "$tmp/lavka"          # a copy of the shop
…
echo "hello" >"$tmp/lavka/privet.txt"                    # the most harmless change there is
…
ask starye >"$tmp/bylo"
ask novye >"$tmp/stalo"
grep -Fxv -f "$tmp/bylo" "$tmp/stalo" >"$tmp/raznica" || true
```

* `ask` runs one version of the gate and prints its answer;
* `grep -Fxv -f` keeps the lines of the second file that weren't in the first.
  The old rules give the same answers, so they don't make it into the report;
* `|| true` is honest here: code 1 from `grep` means "no difference," and the
  script judges by what ended up in the file, not by the code.

Commit the gate, open the shops again, and run the script. The shops already
call the gate by the SHA of the old version, the one under the `v1` tag:

```bash
git add .
git commit -q -m "Rule: calls by SHA"
bash gorod.sh "$(git rev-parse v1)"
bash repeticiya.sh v1 main target/gorod/*
```

```
Old gate: 52c1520, new: 7dcb5f9

knigi
not checked · calls by SHA — Cannot invoke "java.util.Map.values()" because "jobs" is null

kofejnya
red · calls by SHA — no full SHA after @: ./.github/workflows/build.yml

pekarnya
red · calls by SHA — no full SHA after @: gorod/dostavka/.github/workflows/deploy.yml@main

Shops the new gate will stop: 3 of 3
```

The gate's own tests are green, and yet "hello" wouldn't have made it into
a single shop. The script's exit code is 1: it's too early to release a gate
like this.

---

## Part 4. A true finding or a false alarm

### One rule, three different answers

The easiest thing to do now is to write to all three, "Fix it on your side."
But first read each reason and ask yourself: is it true?

**The bakery.** It deploys its delivery service with someone else's workflow,
`gorod/dostavka`, and calls it by branch, `main`. Open `deploy.yml`, and the
line is there. This is a **true finding**: the rule told the truth, and it's
the bakery that has to correct the line.

**The coffee shop.** It stands accused because of
`./.github/workflows/build.yml`. That file is in the coffee shop itself. You
call your own workflow by its path, without an `@`, and according to GitHub's
documentation it's taken from the same commit as the workflow that called it.
There's nowhere to put a SHA here. The reason isn't true, so this is a **false
alarm** (Article 1).

**The bookstore.** `jobs is null` isn't about the bookstore; it's about the
insides of the rule itself. The rule crashed, and `Gate.ask` answered "not
checked" (Article 1). Let's see what it crashed on. In
`.github/workflows/nightly`, the bookstore keeps a list of shelves, ordinary
YAML without any jobs. GitHub looks for workflows only in the folder itself,
not in subfolders, but the rule, with its `-r` flag, looked in there as well.
Another false alarm.

| | true finding | false alarm |
|---|---|---|
| what the reason says | the truth: the shop does have that line | something untrue, or the rule itself crashed |
| who fixes it | the shop, along with changing its ref to the gate | the gate's owner, before the release |
| what stays behind | a corrected line | a sample in `ControlTest` |

⚠️ "Red for a lot of shops at once" doesn't yet mean the gate is to blame.
Shops often start from the same template and all carry the same mistake. The
only way to settle it is to compare the reason with the project.

### Fix the gate, not the shops

Both false alarms are fixed in `GatesByCommit`. The `-r` comes out of
`ls-tree`: without it, git shows only the folder itself, just as GitHub does.
And a new line filters out calls to the shop's own files:

```java
return jobs.values().stream()
        .filter(job -> job.containsKey("uses"))
        .map(job -> job.get("uses").toString())
        .filter(call -> !call.startsWith("./") && !call.startsWith("$/"))   // own file, same commit
        .toList();
```

`$/` is another way to call your own workflow; on GitHub, it means the same as
`./`.

Correcting the rule isn't enough. The next author will "simplify" it, and
it'll all be back. So every false alarm is written down as a sample in
`ControlTest`, and from then on `mvn verify` remembers it:

```java
new Sample("calls by SHA", "own workflow next door",
        lavka -> lavka.commit(".github/workflows/check.yml",
                        call("./.github/workflows/build.yml"))
                .request("Build", ""),
        Verdict.green("calls checked: 0")),
new Sample("calls by SHA", "not a workflow but a list in a subfolder",
        lavka -> lavka.commit(".github/workflows/nightly/shelves.yml", "shelves: [prose]\n")
                .request("Shelves", ""),
        Verdict.green("calls checked: 0")));
```

Put `GatesByCommit` and `ControlTest` from "The full example" back, build,
commit, and repeat the rehearsal:

```bash
mvn verify
git commit -q -am "Own workflows and subfolders are not a violation"
bash repeticiya.sh v1 main target/gorod/*
```

```
…
knigi
green · calls by SHA — calls checked: 1

kofejnya
green · calls by SHA — calls checked: 1

pekarnya
red · calls by SHA — no full SHA after @: gorod/dostavka/.github/workflows/deploy.yml@main

Shops the new gate will stop: 1 of 3
```

One finding is left, and it's a true one.

### The release and the switch

There's no need to wait for the bakery. A release is a new tag, `v2`, on the
commit you rehearsed, so that people have something to refer to. And `v1`
stays where it was, so the release changes nothing for the shops. After that,
each shop opens its own pull request when it's convenient. For the coffee shop
and the bookstore, it's one line. For the bakery, it's two: the ref to the
gate, and a SHA instead of `main` for the delivery workflow.

A rehearsal has its limits. It asks the rules and doesn't see what surrounds
them: the token's permissions, the name of the required check, the runner
itself. If `gates.yml` has changed, only a real run on GitHub will show you
that.

You pay for it in time: for every release, you go around all the projects and
work through every line. With two projects, you can open both and look with
your own eyes. A rehearsal pays off once the gate's owner no longer remembers
what's in each repository.

---

## Break it yourself

Start with the finished sandbox: the rule is fixed, and everything is
committed. After each break, put everything back the way it was.

**1. Put `main` in place of the SHA.** Then delete the semicolon after
`return "no .env file"` in `NoEnvFile` and commit: the gate now has an
unfinished change in it.

```bash
bash gorod.sh main
git commit -q -am "Will finish tomorrow"
bash pozovi.sh target/gorod/kofejnya main work
```

```
Gate @main, commit d12857f
[ERROR] COMPILATION ERROR : 
[ERROR] …/src/main/java/example/vorota/NoEnvFile.java:[11,30] ';' expected
…
```

The exit code is 1, and for GitHub that's red. But there isn't a single rule
in the output, and no "Result" line either: the gate didn't build. With the
`main` branch after the `@`, all the shops would have stopped at once; with
a SHA, none of them. Remove the commit: `git reset --hard HEAD~1`.

**2. Compare the gate with itself.** In `repeticiya.sh`, delete the check
`if [ "$old" = "$new" ]`, from `if` to `fi`, and mix up the versions:

```bash
bash repeticiya.sh v1 v1 target/gorod/*
```

```
Old gate: 52c1520, new: 52c1520

knigi

kofejnya

pekarnya

Shops the new gate will stop: 0 of 3
```

The exit code is 0. Zero here means "no difference," but it reads as "go ahead
and release." It's the same trap as `main` against `main` in Article 2. With
the check in place, the script answers "not checked" and exits with code 2.

**3. Weaken the rule itself.** In `FULL_SHA`, change `{40}` to `+`, "any
number of characters," and run `mvn verify`:

```
expected: Verdict[color=RED, reason=no full SHA after @: gorod/vorota/.github/workflows/gates.yml@9999999]
 but was: Verdict[color=GREEN, reason=calls checked: 1]
```

One sample went red, the short SHA. The one with the `v1` tag kept quiet:
a SHA never has a `v` in it, so even the weakened rule still catches the tag.
A single bad sample wouldn't have been enough here.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The coffee shop didn't change a single line, but the gate's answer changed.
   What happened, and why won't you find it in the coffee shop's history?
2. Why can you move a tag but not a SHA?
3. A shop calls the gate by full SHA, but the second `checkout` in `gates.yml`
   says `ref: main`. What goes wrong?
4. What's the price for a shop that calls the gate by SHA? Who can get by with
   a tag?
5. Why do you change the ref to the gate in a pull request? Which gate will
   check that pull request, the old one or the new one?
6. The gate's tests are green. Why rehearse as well?
7. Why does a rehearsal ask about the most harmless change and not about
   a real one?
8. The new gate stopped two shops. How do you tell a true finding from a false
   alarm? Why can't you judge by the number of reds?

---

## What's next

[Article 4, "How much access a check needs"](https://hammerhall.io/en/ledger/assurance/4-token-rights):
the gate runs in someone else's repository, with that repository's token. What
it may do there, what it may not, and what a check looks like when it's short
of permissions.

## Sources

* [GitHub: Reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows):
  `workflow_call`, how to write the call, and what can go after the `@`;
* [GitHub: Reusing workflow configurations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations):
  access to private repositories, whose `github` context you see inside
  a call, and what a rerun takes;
* [GitHub: Contexts, `job`](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts#job-context):
  `job.workflow_sha`, and an example of a workflow checking out its own
  repository;
* [GitHub: Workflow dependency lockfiles](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles):
  what the lockfile pins, and why a workflow call isn't in it;
* [GitHub: Using immutable releases and tags](https://docs.github.com/en/actions/how-tos/create-and-publish-actions/using-immutable-releases-and-tags-to-manage-your-actions-releases):
  when a tag is moved on purpose, and how to forbid it;
* [Git: git-tag](https://git-scm.com/docs/git-tag): `-f` and the "On
  Re-tagging" section: why other people keep the old tag.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`. You need JDK 25, Maven, and git.

`pom.xml`, `check.yml`, `Rule`, `Request`, `Verdict`, `Git`, `NoEnvFile`,
`NoWipMark`, `NoConflictMarkers`, `TestRepo`, `GateTest`, `lavka.sh`, and
`.gitignore` stay as they are. The new files are `gates.yml`, `gorod.sh`,
`pozovi.sh`, `repeticiya.sh`, and `GatesByCommit`.

The gate for other people's repositories:

```yaml
# .github/workflows/gates.yml
name: gates

on:
  workflow_call:

permissions:
  contents: read

jobs:
  gates:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    steps:
      - name: Shop code
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: lavka
          fetch-depth: 0
      - name: The gate — the commit that was called
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
        with:
          path: vorota
          repository: ${{ job.workflow_repository }}
          ref: ${{ job.workflow_sha }}
      - uses: actions/setup-java@d1374f8ac74474200d16ef8ecee22c7ae7a51880   # v6.3.0
        with:
          distribution: temurin
          java-version: "25"
      - name: Build the gate
        working-directory: vorota
        run: mvn -B -ntp compile
      - name: Ask the rules
        env:
          BASE: origin/${{ github.base_ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
        run: java -cp "vorota/target/classes:vorota/target/lib/*" example.vorota.Gate lavka "$BASE" HEAD
```

```java
// src/main/java/example/vorota/GatesByCommit.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

import org.yaml.snakeyaml.Yaml;

/** Someone else's workflow is called by its full SHA, which always leads to the same code. */
public class GatesByCommit implements Rule {

    private static final String FULL_SHA = ".+@[0-9a-f]{40}";

    @Override
    public String name() {
        return "calls by SHA";
    }

    @Override
    public Verdict check(Request request) {
        List<String> calls = new ArrayList<>();
        for (String file : workflows(request)) {
            calls.addAll(calls(request.text(file)));
        }
        List<String> found = calls.stream().filter(call -> !call.matches(FULL_SHA)).toList();
        if (found.isEmpty()) {
            return Verdict.green("calls checked: " + calls.size());
        }
        return Verdict.red("no full SHA after @: " + String.join(", ", found));
    }

    /** The workflows GitHub will see: YAML files right in .github/workflows, no subfolders. */
    private static List<String> workflows(Request request) {
        String output = Git.run(request.repo(),
                "ls-tree", "-z", "--name-only", request.head(), ".github/workflows/");
        return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
    }

    /** What this workflow's jobs call. GitHub takes the shop's own file, ./ or $/, from the same commit. */
    private static List<String> calls(String text) {
        Map<String, Map<String, Map<String, Object>>> workflow = new Yaml().load(text);
        Map<String, Map<String, Object>> jobs = workflow.get("jobs");
        return jobs.values().stream()
                .filter(job -> job.containsKey("uses"))
                .map(job -> job.get("uses").toString())
                .filter(call -> !call.startsWith("./") && !call.startsWith("$/"))
                .toList();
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

    static final List<Rule> RULES = List.of(new NoEnvFile(), new NoWipMark(), new NoConflictMarkers(),
            new GatesByCommit());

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

`ControlTest` gains five samples and a `call` method:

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

    private static final String GATES = "gorod/vorota/.github/workflows/gates.yml@";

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

            new Sample("calls by SHA", "full SHA",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "9".repeat(40)))
                            .request("Gate", ""),
                    Verdict.green("calls checked: 1")),
            new Sample("calls by SHA", "tag",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "v1"))
                            .request("Gate", ""),
                    Verdict.red("no full SHA after @: " + GATES + "v1")),
            new Sample("calls by SHA", "short SHA",
                    lavka -> lavka.commit(".github/workflows/check.yml", call(GATES + "9999999"))
                            .request("Gate", ""),
                    Verdict.red("no full SHA after @: " + GATES + "9999999")),
            new Sample("calls by SHA", "own workflow next door",
                    lavka -> lavka.commit(".github/workflows/check.yml",
                                    call("./.github/workflows/build.yml"))
                            .request("Build", ""),
                    Verdict.green("calls checked: 0")),
            new Sample("calls by SHA", "not a workflow but a list in a subfolder",
                    lavka -> lavka.commit(".github/workflows/nightly/shelves.yml", "shelves: [prose]\n")
                            .request("Shelves", ""),
                    Verdict.green("calls checked: 0")));

    /** A workflow with a single job that calls another workflow. */
    private static String call(String uses) {
        return "jobs:\n  gates:\n    uses: " + uses + "\n";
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

A city of three shops:

```bash
#!/usr/bin/env bash
# gorod.sh — builds target/gorod, three shops. The first argument goes after the @; the default is v1
set -euo pipefail

ref=${1:-v1}
city=$PWD/target/gorod
rm -rf "$city"

# A new shop: a repository whose check.yml calls the gate. The commands after it run in its folder
lavka() {
    mkdir -p "$city/$1/.github/workflows"
    cd "$city/$1"
    git init -q -b main
    git config user.name "Courier"
    git config user.email "kurer@example.invalid"
    git config commit.gpgsign false
    cat >.github/workflows/check.yml <<YML
name: check

on:
  pull_request:
    types: [opened, synchronize, reopened, edited]

permissions:
  contents: read

jobs:
  gates:
    uses: gorod/vorota/.github/workflows/gates.yml@$ref
YML
}

commit() {
    git add -f .
    git commit -q -m "$1"
}

# The coffee shop: the build is its own workflow, next door. On work, a new price and a forgotten .env
lavka kofejnya
cat >>.github/workflows/check.yml <<'YML'
  build:
    uses: ./.github/workflows/build.yml
YML
cat >.github/workflows/build.yml <<'YML'
name: build

on:
  workflow_call:

jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
      - run: mvn -B -ntp verify
YML
echo "latte 250" >menu.txt
commit "Coffee shop opened"
git switch -q -c work
echo "latte 270" >menu.txt
echo "DB_PASSWORD=primer" >.env
commit "Latte 270"

# The bakery: delivery is deployed by one more shared city workflow, called by branch, main
lavka pekarnya
cat >.github/workflows/deploy.yml <<'YML'
name: deploy

on:
  push:
    branches: [main]

jobs:
  deploy:
    uses: gorod/dostavka/.github/workflows/deploy.yml@main
YML
commit "Bakery opened"

# The bookstore: a subfolder holds a list of shelves for the nightly stock check, not a workflow
lavka knigi
mkdir .github/workflows/nightly
echo "shelves: [prose, poetry]" >.github/workflows/nightly/shelves.yml
commit "Bookstore opened"

echo "Done: target/gorod, the gate is called at $ref"
```

```bash
#!/usr/bin/env bash
# pozovi.sh — plays GitHub: reads which gate the shop calls, takes that commit, builds it, and asks
# Run it from the gate's folder: bash pozovi.sh <shop> <merged into> <what's merged>
set -euo pipefail

call=$(git -C "$1" show "$3:.github/workflows/check.yml" | grep 'uses: gorod/vorota/' || true)
ref=${call##*@}
ref=${ref%% *}
if [ -z "$ref" ]; then
    echo "not checked — the shop doesn't call the gate" >&2
    exit 2
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone -q . "$tmp/vorota"
git -C "$tmp/vorota" switch -q --detach "$ref"
echo "Gate @$ref, commit $(git -C "$tmp/vorota" rev-parse --short HEAD)"

(cd "$tmp/vorota" && mvn -q compile)
java -cp "$tmp/vorota/target/classes:$tmp/vorota/target/lib/*" example.vorota.Gate "$1" "$2" "$3"
```

The rehearsal, which shows what the new gate answers differently:

```bash
#!/usr/bin/env bash
# repeticiya.sh — what the new gate answers differently: bash repeticiya.sh <old> <new> <shop>…
# It doesn't change the shops: it asks about copies.
# Code 0: nobody gets stopped; 1: somebody does; 2: there's nothing to compare
set -euo pipefail

old=$(git rev-parse --short "$1^{commit}")
new=$(git rev-parse --short "$2^{commit}")
shift 2
if [ "$old" = "$new" ]; then
    echo "not checked — both gate versions are $old"
    exit 2
fi
echo "Old gate: $old, new: $new"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Build one version of the gate in its own folder
build() {
    git clone -q . "$tmp/$1"
    git -C "$tmp/$1" switch -q --detach "$2"
    (cd "$tmp/$1" && mvn -q compile)
}
build starye "$old"
build novye "$new"

# One version's answers about the copy of the shop, without the "Result" line
ask() {
    java -cp "$tmp/$1/target/classes:$tmp/$1/target/lib/*" example.vorota.Gate "$tmp/lavka" main repeticiya \
        | grep -v '^Result' || true
}

export PR_TITLE="Rehearsal" PR_DESCRIPTION=""
stopped=0
for shop in "$@"; do
    echo
    basename "$shop"
    rm -rf "$tmp/lavka"
    git clone -q --branch main "$shop" "$tmp/lavka"
    git -C "$tmp/lavka" switch -q -c repeticiya
    echo "hello" >"$tmp/lavka/privet.txt"
    git -C "$tmp/lavka" add privet.txt
    git -C "$tmp/lavka" -c user.name="Rehearsal" -c user.email="repeticiya@example.invalid" \
        commit -q -m "Hello"
    ask starye >"$tmp/bylo"
    ask novye >"$tmp/stalo"
    grep -Fxv -f "$tmp/bylo" "$tmp/stalo" >"$tmp/raznica" || true
    cat "$tmp/raznica"
    if grep -qE '^(red|not checked)' "$tmp/raznica"; then
        stopped=$((stopped + 1))
    fi
done

echo
echo "Shops the new gate will stop: $stopped of $#"
[ "$stopped" -eq 0 ]
```
