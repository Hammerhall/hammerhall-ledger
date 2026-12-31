# How much access a check needs: `permissions`, `GITHUB_TOKEN`, and a 403

> "A Check You Can Trust" · Article 4 · 35 min read
>
> **Who it's for.** Your check works on your machine, but on GitHub it gets
> turned away. For the first experiment, two scripts are enough. For the rule
> in Part 3, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** Why a check is green on your machine and gets
> `Resource not accessible by integration` on GitHub; how to give its token
> exactly the permissions it needs, and catch the extra ones; and what happens
> when a nested workflow asks for more than it was given.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why count permissions

The captain of the guard gave an order: for every set of travel papers, check
with the warehouse that the load is still expected there. During the day,
a guard walked over to the warehouse with their own key, and everything
matched. At night, a relief guard came on duty with a pass that had a single
word on it: "gate." The warehouse didn't let them in, and a new entry appeared
in the logbook: "order closed." In the morning, a merchant spent half the day
proving that the load was expected after all.

The same thing happened at the shop. A check was added to the gate: if the
description of a pull request mentions an issue number, that issue has to be
open. The script worked for its author, but on GitHub, in a private
repository, it was refused with a 403.

Let's repeat both attempts. You don't need the sandbox for this: put
`zayavka.sh` and `dvojnik.sh` from "The full example" in any folder. The first
one asks GitHub about the issue with the `gh` command. The second one replaces
`gh` with a stand-in that answers according to the permissions in the `PRAVA`
variable. Open a separate terminal: the real `gh` won't work in it. On
Windows, use Git Bash:

```bash
bash dvojnik.sh
export PATH="$PWD/target/dvojnik:$PATH"
export PR_DESCRIPTION="Beans cost more now, issue #12"
PRAVA="issues: read" bash zayavka.sh
PRAVA="contents: read" bash zayavka.sh
```

```
Done: target/dvojnik/gh
green · issue is open — #12
not checked · issue is open — #12, gh: Resource not accessible by integration (HTTP 403)
```

It's the same script and the same issue. The only difference is the
permissions of whoever is asking: first yours, then the ones `check.yml` from
Article 1 gave the check, `contents: read`.

`Resource not accessible by integration` is GitHub's own wording. Its
[documentation](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api)
explains it briefly: the token doesn't have enough permissions. If that's the
one answer you came for, here it is: add the missing permission to
`permissions` on the job, and don't lose the ones that were already there.

```yaml
# fragment: the short answer, on the job
permissions:
  contents: read                 # already there: checkout can't download anything without it
  issues: read                   # added: what was missing
```

Why permissions are so easy to lose, where to put them, and how to find the
extra ones, which GitHub will never mention: that's what this article is
about.

The rule that checks permissions is called `RightsByTable`, and it goes into
the sandbox as Article 2 left it. The short snippets leave out the `import`
lines; you'll find them in "The full example".

---

## Part 1. Git doesn't know this

### Is the issue open?

An **issue** is a record on GitHub of something that needs to be done. It has
a number and a state, `open` or `closed`. A closed issue in the description of
a pull request usually means a typo in the number, or work that someone else
has already done.

The rules in Articles 1 and 2 got by with git: everything they needed was in
the repository they'd downloaded. Issues aren't there; GitHub keeps them.
Let's ask about them with `gh`, the command that showed the checks of a pull
request in Article 2:

```bash
if ! state=$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state 2>target/gh.txt); then
    echo "not checked · issue is open — #$number, $(head -n 1 target/gh.txt)"
    exit 2
fi
```

* `gh api` sends a request to an address and prints the response. The response
  comes as JSON, and `--jq .state` keeps a single field of it;
* the command fills in `{owner}` and `{repo}` by itself, from the repository
  in the current folder;
* `2>target/gh.txt` puts a refusal in a file. Its first line becomes the
  reason.

After that, the script looks at `state`: `open` is green, anything else is
red. The exit codes are the same as the gate's. The script takes the first
number in the description. If there isn't one, it answers green and adds "no
issues in the description."

### Whose eyes gh sees through

GitHub doesn't answer everyone the same way. On your computer, `gh` remembers
your login, and in your own repository you can see everything. On the runner,
there is no you. There, `gh` expects a **token**, a string that takes the
place of a login, in the `GH_TOKEN` variable:

```yaml
- name: Ask about the issue
  if: ${{ !cancelled() }}                                # after a red step, too: all the reasons at once
  env:
    GH_TOKEN: ${{ github.token }}                        # on whose behalf to ask
    PR_DESCRIPTION: ${{ github.event.pull_request.body }}
  run: bash zayavka.sh
```

There's no need to install `gh`: GitHub's runners already have it. As for
`github.token`, it's a token GitHub issued to this job. Part 2 is about it.

That's where "it works on my machine" comes from. At home, the script was
tried out with your permissions, but it has to do its job with someone else's.

### A stand-in for GitHub

It's hard to get a refusal like this on your own machine: your login is
welcome everywhere. So a stand-in answers instead of GitHub, a small script
that's also named `gh`. `dvojnik.sh` puts it in `target/dvojnik`, and the line
with `PATH` puts that folder first, so `zayavka.sh` finds the stand-in before
it finds the real command. The stand-in reads the permissions from the `PRAVA`
variable:

```bash
if [[ ${PRAVA:-} != *"issues: read"* && ${PRAVA:-} != *"issues: write"* ]]; then
    echo "gh: Resource not accessible by integration (HTTP 403)" >&2
    exit 1
fi
```

⚠️ A common mistake is a stand-in without this check. It answers `open` to
anyone, and the script is green everywhere except on GitHub.

The stand-in's refusal isn't made up. The real `gh` 2.108.0 was sent a 403
response with the text from the documentation, and it printed the same line.
GitHub itself took no part in this experiment: a local server did the
answering.

When you're done experimenting, open a new terminal, and `gh` will be the real
one again.

### Why not red

The script could have been shorter, with no branch for a refusal:

```bash
# fragment: a refusal passed off as an answer
if [ "$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state)" != open ]; then
    echo "red · issue is open — #$number is closed"
    exit 1
fi
```

On a 403, it will say "#12 is closed." That's the night guard's logbook entry
all over again. The author will open the issue, see that it's open, and go
looking for a mistake in their own work, while the mistake is in `check.yml`.

| what GitHub answered | what the script answers | who fixes it |
|---|---|---|
| `open` | green | nobody |
| `closed` | red | the author: correct the number or reopen the issue |
| 403, 404, no connection | not checked | whoever maintains `check.yml` |

A refusal says nothing about the issue, good or bad. "Not checked" blocks the
merge just as red does (Article 1), but it sends someone to fix the check, not
the author's change.

404 is in the same row on purpose. That's what GitHub answers when there's no
such issue, and it answers the same when it doesn't want to confirm that
something you can't see exists at all.

💡 You can also get a 403 with no permissions missing: that's how GitHub
answers when requests come too often. That's why the reason includes GitHub's
message and not just the number.

---

## Part 2. A one-day pass

### The job's token

**`GITHUB_TOKEN`** is a token that GitHub itself issues to a job before the
job starts. It works only for its own repository, and it stops working once
the job is over. You don't have to create it or hide it. You can refer to it
by two names, `secrets.GITHUB_TOKEN` and `github.token`: they're the same
thing.

What the token can do is up to the `permissions` block. On the left is
a **permission**, meaning where you're let in: `contents` is the repository's
code, `issues` is its issues. There are more than fifteen of them in all. On
the right is the level: `none`, `read`, or `write`. Whoever can write can read
as well.

You can leave the block out altogether. Then the permissions come from the
settings of the repository or the organization, and there are two
possibilities: read the code and packages, or read and change everything. The
file itself won't tell you which one you got.

### Name one, and the rest drop to zero

In Article 1, the file had `contents: read`. There isn't a word about issues
in it, and hence the 403. Your first thought is to add what's missing to the
job:

```yaml
# fragment: the issues are visible, the code is gone
permissions:
  contents: read
jobs:
  gates:
    permissions:
      issues: read
```

It looks like addition: we had the code, and now we've added issues. But the
job's block doesn't extend the file's block; it replaces it. And one rule
holds in every block: name a single permission, and every permission you
didn't name becomes `none`. This job names only issues. So it can no longer
see the code, and in a private repository `checkout` won't download anything.

🔑 The token gets exactly what's named. So on a job, list everything it needs,
not just whatever was missing last time.

### A public repository forgives, a fork takes away

⚠️ In a public repository, you won't see this mistake. GitHub shows its issues
to anyone, and according to the documentation, a request like this goes
through there without the `issues` permission. The check stays green for
a year, then the repository goes private, and the check gets a 403 on a day
when nobody touched its file. Write your permissions as if the repository were
already private.

With a fork, it's the other way around: you end up with less than the file
says. For a pull request from someone else's copy of the repository, GitHub by
default issues a token where every `write` has been replaced with `read`.
A check that has to write something will trip on the very first pull request
like that.

### On the job, not on the file

As long as there's one job, it doesn't matter where the block is. Let's add
a second one, `sborka`. It downloads the code and runs `mvn verify`:

```yaml
# fragment: permissions on the file, the same for every job
permissions:
  contents: read
  issues: read
jobs:
  gates:
    …
  sborka:
    …
```

Now `sborka` can read issues, too, though it has no reason to. Suppose that
tomorrow `gates` has to put a label on the pull request, and the file gets
`pull-requests: write` at the top. Then `sborka` can write as well. And what
runs in it is Maven plugins, test libraries, and the code of whoever opened
the pull request.

So the file gets nothing, and each job gets its own:

```yaml
permissions: {}                                          # nothing for the file as a whole

jobs:
  gates:
    …
    permissions:
      contents: read                                     # checkout: download the code
      issues: read                                       # zayavka.sh: see if the issue is open
```

Forget the block on a new job, and the job is left with no permissions; in
a private repository, it'll trip on its very first request. You see a mistake
like that right away.

Permissions don't get any finer than a job: a step has no `permissions` of its
own. If one step out of ten has to write, move it to a separate job that
doesn't run anyone else's code.

---

## Part 3. The table: step, permission, reason

### An extra permission doesn't go red

In a private repository, a missing permission turns up by itself: the very
first run gets a 403. But write `contents: write` instead of `read`, and
nothing changes: every step is green, today and a year from now.

🔴 Your code isn't the only thing that uses that permission. A ready-made
action can take the job's token on its own, through `github.token`, even if
you never passed it one. That's straight from the documentation. An action is
someone else's program. If it makes a mistake, or someone swaps it out, the
only limit will be what you wrote in `permissions`.

Since a run won't tell you about the extra, you'll have to write down how much
is enough.

### The table in code

Let's write it down in rows of "step, permissions, reason":

```java
static final List<Need> TABLE = List.of(
        new Need("actions/checkout", Map.of("contents", "read"), "download the code"),
        new Need("actions/setup-java", Map.of(), "installs the JDK, doesn't read the repository"),
        new Need("Build the gate", Map.of(), "Maven doesn't ask GitHub"),
        new Need("Ask the rules", Map.of(), "git is enough for the rules"),
        new Need("Ask about the issue", Map.of("issues", "read"), "see if it's open"),
        // … one more row, in Part 4
```

* `Need` is a record with three fields: the step, its permissions, the reason.
  It's declared in the same class;
* `Map.of()` with no arguments means the step needs no permissions. The row is
  there anyway: somebody looked at the step and made a decision, instead of
  forgetting it;
* a ready-made action is listed without the number after the `@`, so updating
  it doesn't touch the table. Whether the new version asks for new permissions
  is something to look up in its description;
* the reason is for the reviewer. "Why does this step need to write?" is
  a question you'd rather hear before the merge.

Where does the row itself come from? For an action, from its description. For
a request, from its page in the documentation, which lists the permissions it
needs. There's a third way, too: `gh api -i` prints the response headers, and
sometimes `X-Accepted-GitHub-Permissions` is among them. In that header,
GitHub itself names the permission the address expects.

### The RightsByTable rule

The rule reads every workflow on the branch and compares each job with the
table. It also looks at files the pull request never touched: an old violation
is still dangerous today (Article 3).

SnakeYAML reads the YAML (Article 2). Looking for `issues: read` with `grep`
would be simpler, but `grep` would also find that line in the job next door,
and in a comment.

The rule makes two passes. The first goes through the job's steps, the second
through the permissions the job was given:

```java
for (String step : steps) {
    Need need = TABLE.stream().filter(n -> n.step().equals(step)).findFirst().orElse(null);
    if (need == null) {
        found.add("the table has no step '" + step + "'");
        continue;
    }
    need.permissions().forEach((right, level) -> {
        if (less(rights.get(right), level)) {                    // given less than the step asks for
            found.add("missing " + right + ": " + level + " — '" + step + "': " + need.reason());
        }
        total.merge(right, level, (a, b) -> less(a, b) ? b : a);     // keep the higher level
    });
}
rights.forEach((right, level) -> {
    if (less(total.get(right), level)) {                         // given more than all the steps need
        found.add("extra " + right + ": " + level);
    }
});
```

`rights` is what the job was given; `total` is what it needs according to the
table. `less` compares levels, and to it, a permission that isn't named is
`none`. A job takes its permissions from its own block or, if it has none,
from the file's block, the same way GitHub does it. If there's neither, the
rule answers "permissions not set," because you can't see the repository's
settings from the file.

### A 403 before the push

Take the remaining files from "The full example". In your own `check.yml`,
change just one thing for now: add the "Ask about the issue" step from Part 1
to the end, and leave the permissions alone. Run `mvn verify`:

```
expected: Verdict[color=GREEN, reason=jobs checked: 1]
 but was: Verdict[color=RED, reason=gates: missing issues: read — 'Ask about the issue': see if it's open]
```

This is the same mistake that got you the 403, only found on your own machine
and spelled out in words. Fix the permissions the way they are at the end of
Part 2, and the build will turn green.

The sample that went red is "our own check.yml": it hands the rule the
sandbox's real file. The other samples are tiny workflows, and each bad one
has a single mistake in it:

```java
new Sample("permissions by the table", "extra write permission",
        workflow(job("permissions: {contents: write, issues: read}")),
        Verdict.red("gates: extra contents: write")),
```

`job` puts the `permissions` line into a job with two steps, and `workflow`
turns the text into a pull request. The braces, `{…}`, are the same YAML
written on one line.

### What it costs

The table is maintained by hand. A new step without a row is red, even if it
needs no permissions. For a single workflow with two lines of permissions,
that's needless work; a reviewer's eyes are enough. The table pays off when
there are several jobs and different people edit them.

The rule checks the file against the table, not against GitHub. Get a new row
wrong and repeat the mistake in the file, and everything will be green. The
only thing to tell you will be the first run on GitHub.

---

## Part 4. A nested workflow asks for more

### The call

More than one shop needs the gate. Instead of copying it, a shop calls
a reusable workflow from another repository
([Article 3](https://hammerhall.io/en/ledger/assurance/3-gates-as-dependency)).
Where the steps would be, the job names its address:

```yaml
# fragment: a shop calls the city gate
jobs:
  gates:
    permissions:
      contents: read
    uses: gorod/vorota/.github/workflows/gates.yml@…     # the commit goes here
```

Inside `gates.yml` are jobs of its own, with `permissions` of their own. Along
the way, permissions can only shrink: a nested workflow may take less than the
call gave it, but not more. A night guard whose pass says "gate" can't write
a helper a pass to the warehouse.

### Not red but silence: "The nested job is requesting…"

Say the city's gate asks about issues as well, and its job requests
`issues: read`. The shop gave it only `contents: read`. Expecting a 403? It
won't get that far. GitHub compares the permissions before anything runs, and
refuses the whole thing. Someone quoted a refusal like this in 2023 on
[an Eclipse developer mailing list](https://www.eclipse.org/lists/platform-dev/msg03867.html):

```
The nested job 'message-check' is requesting 'pull-requests: read', but is only allowed 'pull-requests: none'.
```

In plain words: the nested job asks to read pull requests, and it isn't
allowed to do anything with them. For the shop in our example, the gate's job
and `issues` would be in those places.

Not a single job has started, so there are no steps and no log. A failed run
is left on the Actions tab, but nothing new appears among the pull request's
checks. If the check is required, GitHub waits for it, just as it waited for
the one from a skipped workflow (Article 1), and the merge stays blocked.

⚠️ A check that isn't required is simply missing from the list, and there's
nobody to notice.

You can't run this case on your own computer, because only GitHub runs nested
workflows. So this section is based on the documentation and on public posts.

### Who fixes it

It's the city's gate that failed, but it's the shop's file that has to change:
add `issues: read` to the call. The easiest time to run into this is during an
update. The new version of the gate has learned to ask about issues, the shop
has changed the commit in `uses`, and nobody mentioned the permission. So
a new permission belongs in the gate's release notes, and you add it in the
same pull request as the new commit.

For the table, one row is enough. To the rule, a call like this is a job with
a single step:

```java
new Need("gorod/vorota/.github/workflows/gates.yml", Map.of("contents", "read", "issues", "read"),
        "that's what its jobs ask for"));
```

The sample "gate called without the issues permission" goes red with the words
"missing issues: read." Compare what you see without the rule and with it:

| mistake | what you see on GitHub | what the rule says |
|---|---|---|
| a step was short of a permission | a 403 in the step's log | missing `issues: read` |
| one was named, another was lost | `checkout` didn't download the code | missing `contents: read` |
| the call gave less than the nested job asks for | not a single job, no log | missing `issues: read` |
| more was given than needed | all green | extra `contents: write` |

---

## Break it yourself

Start with the finished sandbox, where `mvn verify` is green. After each
break, put everything back the way it was.

**1. Move the permissions up to the file.** In `check.yml`, remove the
`permissions` block from `gates`, and give the whole file `contents: read` and
`issues: read` instead of `permissions: {}`. `mvn verify` is green: there's
one job, and it has exactly the permissions it needs. Now add a second job at
the end:

```yaml
  # fragment: a second job that names no permissions of its own
  sborka:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
      - name: Build the gate
        run: mvn -B -ntp verify
```

```
expected: Verdict[color=GREEN, reason=jobs checked: 1]
 but was: Verdict[color=RED, reason=sborka: extra issues: read]
```

The file with permissions at the top was right until a neighbor moved in.
Nobody changed the line with the permissions itself.

**2. Make the same mistake twice.** Remove `issues: read` both from
`check.yml` and from the "Ask about the issue" row in the table; leave
`Map.of()` there. The "our own check.yml" sample is green: the file and the
table agree. But six of its neighbors go red. Here's what "issues permission
forgotten" answered:

```
expected: Verdict[color=RED, reason=gates: missing issues: read — 'Ask about the issue': see if it's open]
 but was: Verdict[color=GREEN, reason=jobs checked: 1]
```

Your own file doesn't check the table: the same person put the mistake in
both. A sample does, because its answer is written down separately.

**3. Break the rule itself.** In `problems`, delete the second pass, from
`rights.forEach` to where it ends. Two of the eleven samples go red, "extra
write permission" and "permissions on the file, but two jobs." The first one:

```
expected: Verdict[color=RED, reason=gates: extra contents: write]
 but was: Verdict[color=GREEN, reason=jobs checked: 1]
```

The others will keep quiet. So will GitHub: nobody ever gets a 403 for an
extra permission.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. A script is green on your machine and gets a 403 on GitHub. The code is the
   same, so how do the two runs differ?
2. Why is a 403 "not checked" and not red? Who goes to fix things in each of
   the two cases?
3. What's wrong with a stand-in that always answers `open`?
4. The file has `contents: read`, and the job has `issues: read`. What will
   the job be able to do, and what won't it?
5. Why can a forgotten permission go unnoticed for years in a public
   repository?
6. Why put permissions on the job if the file has only one job?
7. Which mistake in permissions will never show up in any run on GitHub? How
   does `RightsByTable` find it?
8. A nested workflow didn't start. Where do you look for the cause when
   there's no log, and whose file do you change?

---

## What's next

[Article 5, "Pin GitHub Actions to a full SHA"](https://hammerhall.io/en/ledger/assurance/5-pinned-actions):
permissions limit what a third-party action can get its hands on. But what in
the action itself does a SHA pin, and what does it leave open?

## Sources

* [GitHub: Workflow syntax, `permissions`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions):
  all the permissions, their levels, and the order in which GitHub works them
  out;
* [GitHub: GITHUB_TOKEN](https://docs.github.com/en/actions/concepts/security/github_token):
  where a job's token comes from and how long it lives;
* [GitHub: Troubleshooting the REST API](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api):
  `Resource not accessible by integration`, the header with the permissions
  a request needs, and why you sometimes get a 404 instead of a 403;
* [GitHub: Get an issue](https://docs.github.com/en/rest/issues/issues#get-an-issue):
  which permission the request needs, and that public issues are visible
  without it;
* [GitHub: Reusing workflow configurations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations):
  permissions of nested workflows;
* [GitHub: Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use):
  why a token is given as little as possible, and what ready-made actions can
  get at.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

`pom.xml`, `Request`, `Git`, `Verdict`, `Rule`, `NoEnvFile`, `NoWipMark`,
`NoConflictMarkers`, `TestRepo`, `GateTest`, `lavka.sh`, and `.gitignore` stay
as they were in Article 2. The new files are `RightsByTable`, `zayavka.sh`,
and `dvojnik.sh`.

```java
// src/main/java/example/vorota/RightsByTable.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import org.yaml.snakeyaml.Yaml;

/** A job's token gets exactly the permissions its steps need by the table. */
public class RightsByTable implements Rule {

    /** A table row: a step, its permissions, and why. Actions and called workflows go by name, as in uses. */
    record Need(String step, Map<String, String> permissions, String reason) {
    }

    static final List<Need> TABLE = List.of(
            new Need("actions/checkout", Map.of("contents", "read"), "download the code"),
            new Need("actions/setup-java", Map.of(), "installs the JDK, doesn't read the repository"),
            new Need("Build the gate", Map.of(), "Maven doesn't ask GitHub"),
            new Need("Ask the rules", Map.of(), "git is enough for the rules"),
            new Need("Ask about the issue", Map.of("issues", "read"), "see if it's open"),
            new Need("gorod/vorota/.github/workflows/gates.yml", Map.of("contents", "read", "issues", "read"),
                    "that's what its jobs ask for"));

    private static final List<String> ORDER = List.of("none", "read", "write");

    @Override
    public String name() {
        return "permissions by the table";
    }

    @Override
    public Verdict check(Request request) {
        List<String> found = new ArrayList<>();
        int seen = 0;
        for (String file : workflows(request)) {
            Map<String, Object> workflow = new Yaml().load(request.text(file));
            for (Map.Entry<String, Object> entry : map(workflow.get("jobs")).entrySet()) {
                Map<String, Object> job = map(entry.getValue());
                Object given = job.getOrDefault("permissions", workflow.get("permissions"));
                problems(steps(job), given).forEach(problem -> found.add(entry.getKey() + ": " + problem));
                seen++;
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("jobs checked: " + seen);
        }
        return Verdict.red(String.join("; ", found));
    }

    private static List<String> problems(List<String> steps, Object given) {
        if (!(given instanceof Map<?, ?> rights)) {
            return List.of(given == null ? "permissions not set" : "permissions not listed: " + given);
        }
        List<String> found = new ArrayList<>();
        Map<String, String> total = new TreeMap<>();
        for (String step : steps) {
            Need need = TABLE.stream().filter(n -> n.step().equals(step)).findFirst().orElse(null);
            if (need == null) {
                found.add("the table has no step '" + step + "'");
                continue;
            }
            need.permissions().forEach((right, level) -> {
                if (less(rights.get(right), level)) {
                    found.add("missing " + right + ": " + level + " — '" + step + "': " + need.reason());
                }
                total.merge(right, level, (a, b) -> less(a, b) ? b : a);
            });
        }
        rights.forEach((right, level) -> {
            if (less(total.get(right), level)) {
                found.add("extra " + right + ": " + level);
            }
        });
        return found;
    }

    /** Is level a lower than b? A permission that isn't named is the same as none. */
    private static boolean less(Object a, Object b) {
        return ORDER.indexOf(a == null ? "none" : a) < ORDER.indexOf(b);
    }

    /** A job's steps by name. A call to another workflow is a job with a single step. */
    private static List<String> steps(Map<String, Object> job) {
        if (job.containsKey("uses")) {
            return List.of(nameOf(job));
        }
        return ((List<?>) job.get("steps")).stream().map(step -> nameOf(map(step))).toList();
    }

    private static String nameOf(Map<String, Object> step) {
        if (step.containsKey("uses")) {
            return step.get("uses").toString().split("@")[0];
        }
        return step.getOrDefault("name", step.get("run")).toString();
    }

    private static List<String> workflows(Request request) {
        String output = Git.run(request.repo(),
                "ls-tree", "-z", "--name-only", request.head(), ".github/workflows/");
        return Arrays.stream(output.split("\0")).filter(file -> file.matches(".+\\.ya?ml")).toList();
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> map(Object yaml) {
        return (Map<String, Object>) yaml;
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
            new RightsByTable());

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

`ControlTest` gains eleven samples and three small methods to go with them:

```java
// src/test/java/example/vorota/ControlTest.java
package example.vorota;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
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

    private static final String CHECK = ".github/workflows/check.yml";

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

            new Sample("permissions by the table", "no workflow delivered",
                    lavka -> lavka.commit("menu.txt", "latte 270\n").request("Latte 270", ""),
                    Verdict.green("jobs checked: 0")),
            new Sample("permissions by the table", "our own check.yml",
                    workflow(ownCheck()),
                    Verdict.green("jobs checked: 1")),
            new Sample("permissions by the table", "exactly enough permissions",
                    workflow(job("permissions: {contents: read, issues: read}")),
                    Verdict.green("jobs checked: 1")),
            new Sample("permissions by the table", "issues permission forgotten",
                    workflow(job("permissions: {contents: read}")),
                    Verdict.red("gates: missing issues: read "
                            + "— 'Ask about the issue': see if it's open")),
            new Sample("permissions by the table", "issues named, code lost",
                    workflow(job("permissions: {issues: read}")),
                    Verdict.red("gates: missing contents: read — 'actions/checkout': download the code")),
            new Sample("permissions by the table", "extra write permission",
                    workflow(job("permissions: {contents: write, issues: read}")),
                    Verdict.red("gates: extra contents: write")),
            new Sample("permissions by the table", "all permissions in one word",
                    workflow(job("permissions: write-all")),
                    Verdict.red("gates: permissions not listed: write-all")),
            new Sample("permissions by the table", "permissions not set",
                    workflow(job("")),
                    Verdict.red("gates: permissions not set")),
            new Sample("permissions by the table", "a step that isn't in the table",
                    workflow(job("permissions: {contents: read, issues: read}")
                            + "      - name: Send the report\n"),
                    Verdict.red("gates: the table has no step 'Send the report'")),
            new Sample("permissions by the table", "permissions on the file, but two jobs",
                    workflow("permissions: {contents: read, issues: read}\n" + job("") + """
                              sborka:
                                steps:
                                  - uses: actions/checkout@v7
                                  - name: Build the gate
                            """),
                    Verdict.red("sborka: extra issues: read")),
            new Sample("permissions by the table", "gate called without the issues permission",
                    workflow("""
                            jobs:
                              gates:
                                permissions: {contents: read}
                                uses: gorod/vorota/.github/workflows/gates.yml@v1
                            """),
                    Verdict.red("gates: missing issues: read "
                            + "— 'gorod/vorota/.github/workflows/gates.yml': that's what its jobs ask for")));

    /** A pull request that delivered this check.yml. */
    private static Function<TestRepo, Request> workflow(String text) {
        return lavka -> lavka.commit(CHECK, text).request("Gate", "");
    }

    /** A job with two steps and this permissions line. */
    private static String job(String permissions) {
        return """
                jobs:
                  gates:
                    %s
                    steps:
                      - uses: actions/checkout@v7
                      - name: Ask about the issue
                """.formatted(permissions);
    }

    /** The sandbox's real check.yml: the rule looks at it, too. */
    private static String ownCheck() {
        try {
            return Files.readString(Path.of(CHECK));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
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

In `check.yml`, remove the lines with a minus and add the lines with a plus.
The permissions moved from the file to the job, and there's a new step at the
end:

```diff
# .github/workflows/check.yml: what to change
     types: [opened, synchronize, reopened, edited]
 
-permissions:
-  contents: read
+permissions: {}
 
 jobs:
…
     runs-on: ubuntu-24.04
     timeout-minutes: 10
+    permissions:
+      contents: read
+      issues: read
     steps:
       - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1
…
           PR_DESCRIPTION: ${{ github.event.pull_request.body }}
         run: java -cp "target/classes:target/lib/*" example.vorota.Gate . "$BASE" HEAD
+      - name: Ask about the issue
+        if: ${{ !cancelled() }}
+        env:
+          GH_TOKEN: ${{ github.token }}
+          PR_DESCRIPTION: ${{ github.event.pull_request.body }}
+        run: bash zayavka.sh
```

```bash
#!/usr/bin/env bash
# zayavka.sh — is the first issue in the description open? 0 is green, 1 is red, 2 is not checked
set -euo pipefail

if [[ ! $PR_DESCRIPTION =~ \#([0-9]+) ]]; then
    echo "green · issue is open — no issues in the description"
    exit 0
fi
number=${BASH_REMATCH[1]}

mkdir -p target
if ! state=$(gh api "repos/{owner}/{repo}/issues/$number" --jq .state 2>target/gh.txt); then
    echo "not checked · issue is open — #$number, $(head -n 1 target/gh.txt)"
    exit 2
fi
if [ "$state" != open ]; then
    echo "red · issue is open — #$number is closed"
    exit 1
fi
echo "green · issue is open — #$number"
```

```bash
#!/usr/bin/env bash
# dvojnik.sh — puts a gh stand-in in target/dvojnik: it answers by the permissions in PRAVA
set -euo pipefail

mkdir -p target/dvojnik
cat >target/dvojnik/gh <<'GH'
#!/usr/bin/env bash
# Issue 12 is open, 13 is closed. Without the issues permission, it refuses in the real gh's words.
if [[ ${PRAVA:-} != *"issues: read"* && ${PRAVA:-} != *"issues: write"* ]]; then
    echo "gh: Resource not accessible by integration (HTTP 403)" >&2
    exit 1
fi
case "$*" in
    *"/issues/12 "*) echo open ;;
    *"/issues/13 "*) echo closed ;;
    *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
esac
GH
chmod +x target/dvojnik/gh
echo "Done: target/dvojnik/gh"
```
