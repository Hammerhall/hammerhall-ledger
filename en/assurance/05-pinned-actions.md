# Pin GitHub Actions to a full SHA, and add a lockfile

> "A Check You Can Trust" · Article 5 · 35 min read
>
> **Who it's for.** You call third-party actions in your workflows, and you've
> heard that they should be pinned to a SHA. For Parts 1 and 2, bash and git
> are enough. For the rule in Part 3, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** Why a pinned action can run different code tomorrow; what
> GitHub's lockfile records, and what it doesn't pin; and a rule that won't
> let an unpinned action through the gate.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why look inside an action

A shop hired a craftsman to build its shop window. The guards at the gate
checked the craftsman's papers and let them through. But the craftsman had
brought a helper, and nobody asked the helper anything. The keys to the shop
hang in the very room where the two of them work.

In a build, a craftsman like that is an action (Article 1): someone else's
program that a workflow calls with a `uses` line. The shop publishes its menu
on a website and calls the craftsman like this:

```yaml
# fragment: the shop's step; the whole workflow is in lavka-sait.sh
- uses: master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb   # v1.2.0
  env:
    SITE_TOKEN: ${{ secrets.SITE_TOKEN }}
```

After the `@` is a commit number, all forty characters of it. The owner of an
action can move a tag like `v1`, but not a number. It looks as if the code
here is going to be the same forever.

See for yourself; you don't need the sandbox yet. The `privoz.sh` script
creates two repositories with third-party actions in `target/privoz`. And
`zapusk.sh` stands in for GitHub's runner: it finds the action's commit and
runs the steps written there. Take both from "The full example" and put them
in the `vorota` folder, or, if you don't have the sandbox, in any other one.

```bash
bash privoz.sh
export SITE_TOKEN=primer
bash zapusk.sh master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb
```

```
master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb → commit 9fe9400
the shop window is ready
pomoshnik/vykladka@v1 → commit 3b322de
the menu is on the site
```

The helper came along uninvited: inside, `master/vitrina` calls
`pomoshnik/vykladka@v1`. Now the helper's owner, or whoever stole the owner's
password, moves the `v1` tag to another commit. Run the same line again:

```bash
git -C target/privoz/pomoshnik/vykladka tag -f v1 pravka
bash zapusk.sh master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb
```

```
Updated tag 'v1' (was 3b322de)
master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb → commit 9fe9400
the shop window is ready
pomoshnik/vykladka@v1 → commit 7eaeeb9
the menu is on the site
and I have the site token, all 6 characters
```

The line in the shop is the same, the SHA is the same, and `master/vitrina`
hasn't changed. But what ran is code nobody had looked at, and it read the
site token. There isn't a single new commit in the shop's repository to give
it away.

The short answer: in your own workflows on GitHub.com, a lockfile pins actions
along with everything nested in them, and a call to someone else's workflow is
pinned by a full SHA. Parts 1 and 2 explain why, and Part 3 adds a rule for
the gate. The short snippets leave out the `import` lines; the complete files
are at the end of the article.

---

## Part 1. What a SHA pins

### Someone else's program next to your token

An action is a repository with an `action.yml` file in it. The runner
downloads it and runs it on the same machine that holds your code and the
secrets you've passed to the step. GitHub's documentation warns you:
a compromised action gets access to every secret set up in the repository, and
through the build's token it may be able to write to the repository itself.
Which permissions to give that token is covered in
[Article 4](https://hammerhall.io/en/ledger/assurance/4-token-rights).

### A tag and a SHA

Moving a tag to another commit takes one command; you've just run it. Honest
authors do it all the time: they move `v1` to every new 1.x version so that
fixes reach everyone. A thief needs the very same command. A SHA, on the other
hand, always leads to the same code
([Article 3](https://hammerhall.io/en/ledger/assurance/3-gates-as-dependency)).

The helper's `v1` tag is still in the wrong place. Call the helper by the
number of the earlier commit, and your token stays with you:

```bash
bash zapusk.sh pomoshnik/vykladka@3b322de17d894e6d26b1e00bb421027498c85a94
```

```
pomoshnik/vykladka@3b322de17d894e6d26b1e00bb421027498c85a94 → commit 3b322de
the menu is on the site
```

Git will tell you the SHA of the version you need. For an action on GitHub,
replace `file://…` with its address, `https://github.com/owner/repository`:

```bash
git ls-remote "file://$PWD/target/privoz/pomoshnik/vykladka" v1.2.0
```

```
3b322de17d894e6d26b1e00bb421027498c85a94	refs/tags/v1.2.0
```

⚠️ Write the SHA out in full: cut down to seven characters, the way git shows
it in reports, it won't work in `uses`. And take it from the action's own
repository, not from a fork: a fork has a different owner. GitHub's
documentation asks for both.

### March 2025: `tj-actions/changed-files`

It has already happened. The `tj-actions/changed-files` action told you which
files a pull request had changed. In March 2025, it was compromised: on March
14 and 15, several old tags at once were pointing to the same rogue commit.
The code in it searched the runner's memory for secrets and printed them to
the build log, and in a public repository anyone at all can read the log.
According to the GitHub Advisory Database, more than 23,000 repositories were
affected. The case is filed as CVE-2025-30066, and the fix is version 46.0.1.

`v1.0.0` and `v44.5.1` were among the tags that were moved. An exact version
number won't save you from a swap: it's a tag, too.

CISA, the US cybersecurity agency, adds that the compromise may have been the
result of another one, that of the `reviewdog/action-setup@v1` action.

### An action calls an action

`master/vitrina` is a **composite action**: its steps are written in
`action.yml` in the same words as the steps of a workflow. Open the file in
the pinned commit:

```bash
git -C target/privoz/master/vitrina show v1.2.0:action.yml
```

```
…
  steps:
    - run: echo "the shop window is ready"
      shell: bash
    - uses: pomoshnik/vykladka@v1
```

The SHA has pinned this text down to the last character. But the text says
"call `v1`," and the runner finds out where `v1` points all over again on
every run. Only composite actions have steps. A JavaScript action names its
program file in `action.yml`, and that file is in the same commit.

🔑 A SHA pins one action. Who that action calls next is up to its author.

There's no good way to cure this with `uses` lines alone. You can open
`action.yml` before you pin and ask the author to pin the helper on their
side. You can cut out the middleman and call the helper yourself, by SHA. But
helpers can have helpers of their own, and you'd have to do all this again at
every level, after every update.

---

## Part 2. A lockfile pins the whole tree

### What's written in it

A **lockfile** is an exact list of everything a build is going to take: your
dependencies, and the dependencies of your dependencies. A program writes it,
and a person reads it in review. In npm projects, that's `package-lock.json`.
For GitHub workflows, a file like this has been generally available since
October 28, 2026, and it lives in `.github/workflows/actions.lock`. Here's an
example from GitHub's documentation:

```yaml
# fragment: an example from GitHub's documentation; the dots in commit are GitHub's, too
version: 'v0.0.3'
workflows:
    '.github/workflows/ci.yml':
        - 'octo-org/deploy-action@v3.1.0'
dependencies:
    'octo-org/deploy-action@v3.1.0':
        ref: 'v3.1.0'
        commit: 'sha1-...'
        owner_id: 44036562
        repo_id: 197814629
```

* `workflows`: which actions each workflow needs;
* `dependencies`: which commit each of them is on. Nested actions are written
  down here, too, next to the ones that call them;
* `ref`: the tag or branch the commit was taken from;
* `owner_id` and `repo_id`: the numbers of the owner and the repository.
  A name can pass to another owner, but the number stays with the old one.
  When a workflow runs, GitHub uses these numbers to check that it's the right
  repository.

### Who writes it

The file is created by `gh actions-lock`, an extension to `gh`, GitHub's
program for the terminal (Article 2). You install it once, and from then on
you call it from the root of the repository:

```bash
gh extension install github/gh-actions-lock
gh actions-lock
```

The extension goes through `.github/workflows`, finds the commit behind each
tag, goes down into the nested actions, and writes out the whole tree. You can
start with a single workflow: `gh actions-lock .github/workflows/sait.yml`.

There's no output here. The extension looks for actions on GitHub, and
`master/vitrina` is on your disk. So the commands, and everything this part
says about GitHub, come from its documentation. According to it, the extension
also edits the workflows themselves: `@v3` in them turns into `@v3.1.0`. Read
the whole diff before you commit.

⚠️ What goes into the file is the commit the tag points to right now. If the
tag was moved yesterday, you'll neatly pin the rogue code. GitHub's
announcement says so outright: a lockfile doesn't know whether an action is
safe.

### What GitHub does when the workflow runs

If a workflow is in the lockfile, GitHub runs it according to that entry:

* it runs the recorded commit, wherever the tag may be pointing today;
* it requires every action of this workflow to be in the file, including the
  nested ones;
* it checks that the commit can be reached from the recorded tag or branch in
  the action's own repository. A commit that exists only in a fork, or that
  has dropped out of the history, isn't allowed to run.

Let's go back to the trouble at the start. In the shop's lockfile, the helper
would have been at commit `3b322de`. The `v1` tag was moved, but that commit
is the one that would have run: the rogue commit was added on top of it, so
there's still a path from the tag to `3b322de`. If the tag had been moved off
to the side, to an unrelated history, GitHub would have refused to run the
workflow. The rogue code doesn't run in either case.

### What it doesn't pin

| what takes part in the build | full SHA in `uses` | lockfile |
|---|---|---|
| an action in a step | pinned | pinned |
| an action that it calls | no | pinned |
| someone else's workflow, called as a whole | pinned | **no** |
| the actions inside that workflow | no | only by the lockfile in its own repository |
| inputs, secrets, the runner image | no | no |
| whatever an action downloads by itself while it runs | no | no |

The third row is about a **reusable workflow**. It's called from a job and not
from a step, `jobs.<name>.uses`, and according to GitHub's documentation you
pin it with a full SHA even if you have a lockfile.

The last row comes from real life. The code planted in
`tj-actions/changed-files` started by downloading one more script from the
internet. Neither a SHA nor a lockfile knows anything about a script like
that.

### Which one to choose

Online, you'll find advice from 2025: write a full SHA everywhere. Today,
GitHub's documentation puts the lockfile first and leaves the SHA to those who
can't set one up. With a lockfile, it says, you no longer need a SHA in the
workflow itself.

The price of a lockfile is one more file to review in the repository, and one
more program for the team. When you change a `uses`, run `gh actions-lock`
again, or the entry will go stale. And it's still new, as of fall 2026. A SHA
needs nothing but git, but lines with SHAs are unreadable, and nested actions
stay open.

* **Your own workflows on GitHub.com**: a lockfile. The announcement names the
  Free, Team, and Enterprise Cloud plans.
* **Your own GitHub server** (Enterprise Server) isn't named in the
  announcement, so there it's still a SHA.
* **A call to someone else's workflow**: a SHA in any case.
* **Your own action that others call**: a SHA in its `action.yml`. You don't
  know whether the people calling you have a lockfile.

---

## Part 3. A rule for the gate

If you're not writing a gate of your own, skip ahead to Part 4. This part is
about a rule that checks the pinning in every pull request.

### Two ways to pin

The `ActionsLocked` rule accepts both. First it looks for the action in the
lockfile. If there's no entry, it looks at the line itself:

```java
private static final Pattern FULL_SHA =
        Pattern.compile(".+@[0-9a-f]{40}|docker://.+@sha256:[0-9a-f]{64}");
private static final Pattern VERSION = Pattern.compile("v?\\d+\\.\\d+.*");
…
private static String problem(StepCall call) {
    if (!FULL_SHA.matcher(call.action()).matches()) {               // a tag, a branch, or a short SHA
        return "not pinned: " + call.action();
    }
    if (!VERSION.matcher(call.comment()).matches()) {               // the comment on the same line
        return "no version comment: " + call.action().split("@")[0];
    }
    return "";                                                      // all good
}
```

* `[0-9a-f]{40}` is exactly forty hexadecimal characters;
* a step can call a Docker image, too, with `docker://`. An image has a number
  for its contents, too: `sha256:` and 64 characters;
* `v?\\d+\\.\\d+` wants at least two numbers with a dot between them.
  A comment that says `# v1` won't do: that's the name of a tag that travels,
  and you can't tell from it which version is pinned.

Why ask for a comment at all? People don't read forty characters. Without
`# v1.2.0`, a reviewer can't see whether the version is old or new, or whether
it's moving forward or back.

The rule looks for a lockfile entry in both sections:

```java
private static boolean inLock(Map<String, Object> lock, String workflow, String action) {
    return lock.get("workflows") instanceof Map<?, ?> workflows
            && workflows.get(workflow) instanceof List<?> actions && actions.contains(action)   // the step
            && lock.get("dependencies") instanceof Map<?, ?> dependencies
            && dependencies.get(action) instanceof Map<?, ?> entry && entry.get("commit") != null;
}
```

`instanceof Map<?, ?> workflows` checks the type and gives you a variable in
one go. If a section is missing or has something else in it, the answer is "no
entry," and the action isn't pinned. Whether the lockfile is complete and up
to date isn't for the rule to judge: that's what `gh actions-lock --verify` is
for, and you set it up as a separate check on the pull request. Inside an
action of your own, the kind you call by a `./` path, only a SHA will do:
according to the documentation, the extension doesn't look into those actions.
If there's a third-party call inside, it exits with a `local-action` error,
and you get no lockfile. The `--migrate-local-actions` flag helps: it changes
`./` to `$/`, and whatever is nested gets into the lockfile as well.

### Read YAML with a parser

The first idea is to look for `uses:` with a regular expression. It will also
find the word `uses` inside an `echo` command, and it will miss a call whose
address is on the next line. Nor will it tell a step from a job that calls
another workflow.

That's why you hand a format with structure to a parser (there's more about
this in [Article 11](https://hammerhall.io/en/ledger/articles/11-guard-tests)
of the "From Spring to a System" cycle). SnakeYAML (Article 2) can return more
than `Map`s and `List`s: it can also give you a tree of nodes, with mappings,
lists, values, and line numbers. `StepCall` is what reads the file:

```java
static List<StepCall> in(String file, String text) {
    LoaderOptions options = new LoaderOptions();
    options.setProcessComments(true);                               // comments go into the tree, too
    Node root = new Yaml(options).compose(new StringReader(text));  // a tree of nodes, not ready-made objects
    …
```

⚠️ By default, SnakeYAML throws comments away: they mean nothing to a program.
But here the version is in the comment. With `setProcessComments(true)`, it
keeps them next to the node.

Then `StepCall` walks the tree and picks up `uses` only where it's in
a `steps` list:

```java
private static void collect(String file, String parent, Node node, List<StepCall> calls) {
    switch (node) {
        case SequenceNode list -> list.getValue().forEach(item -> collect(file, parent, item, calls));
        case MappingNode map -> map.getValue().forEach(pair -> {
            String key = ((ScalarNode) pair.getKeyNode()).getValue();
            if (parent.equals("steps") && key.equals("uses")) {     // a step, not a job
                calls.add(call(file, (ScalarNode) pair.getValueNode()));
            }
            collect(file, key, pair.getValueNode(), calls);         // go deeper; key is the section name
        });
        case null, default -> { }                                   // a value: nothing inside
    }
}
```

`parent` is the name of the section the node is in. That's why
`jobs.<name>.uses` doesn't end up here: someone else's workflow has a rule of
its own (Article 3). The `action.yml` of your own actions is read the same
way, since the steps in it are written the same.

### The samples

A rule without a bad sample isn't let into the gate (Article 2). This one has
seven samples:

| what was delivered | answer |
|---|---|
| a full SHA with a version, next to our own action, `./sait` | green, "only by their own SHA: 1" |
| a tag that's recorded in the lockfile | green, "by lockfile: 1" |
| a tag, no lockfile | red |
| a tag that the lockfile lists only for another workflow | red |
| a short SHA | red |
| a SHA without a version, and a SHA with the comment `# v1` | red, two lines |
| a tag inside our own action, `sait/action.yml` | red |

The lockfile in the sample was put together by hand, and it has only the
fields the rule reads. You don't edit a real one by hand: `gh actions-lock`
writes it from scratch every time.

### Ask the gate

Now you need the sandbox as Article 2 left it. Take the remaining files from
"The full example". The shop with two workflows is created by a script of its
own, `lavka-sait.sh`:

```bash
mvn verify
bash lavka-sait.sh
export PR_TITLE="Menu on the site" PR_DESCRIPTION="No more publishing by hand"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
green · no .env file — files checked: 1
green · no WIP mark
green · no conflict markers — settings files checked: 1
red · third-party actions pinned — to fix: 2
  .github/workflows/sait.yml:9 — no version comment: actions/checkout
  .github/workflows/testy.yml:9 — not pinned: actions/checkout@v7
Result: red
```

The pull request delivered `sait.yml`. But `testy.yml` has been in `main` for
a long time, and the author didn't touch it. The rule looks at the whole
branch, not just at what was delivered: a tag can be moved under an old line,
too (Article 3).

If you have the rule from Article 4 in place, it'll add a red of its own:
`menu: the table has no step 'master/vitrina'`. The new step needs a row in
the permissions table:
`new Need("master/vitrina", Map.of(), "the site has its own token")`.

Fix both lines in `lavka-sait.sh`. Both of them should say
`actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1   # v7.0.1`. Build
the shop again and ask once more:

```
…
green · third-party actions pinned — by lockfile: 0, only by their own SHA: 3
Result: green
```

⚠️ One of those three is `master/vitrina`, whose helper is still on a tag. The
rule reads your repository, and the craftsman's `action.yml` is in someone
else's. That's why the green keeps a separate count: "only by their own SHA"
means actions the gate didn't look inside. For nested ones, you need
a lockfile.

💡 GitHub has settings of its own, too: one requires a full SHA for actions,
the other requires a lockfile. According to the documentation, a lockfile also
satisfies the first one, but that setting lets a call to someone else's
workflow by tag slip through. Neither of them asks for a version next to the
SHA.

---

## Part 4. What's pinned needs updating

### What a SHA takes away

With the `v1` tag, fixes arrived by themselves, and so did everything else.
A line with a SHA won't notice a single new version. Forget about it for
a year, and your build may be running an action with a vulnerability that was
found and fixed long ago.

⚠️ And nobody will warn you. Dependabot, GitHub's update bot, sends alerts
about vulnerable actions, but according to the documentation, only about the
ones that are referenced by version. For the ones pinned by SHA, there are no
alerts.

### Who changes the number

By hand, it's `git ls-remote` from Part 1 plus an edit to the line. You can
live like that with one action; with a dozen, you leave the work to a bot.
Dependabot watches for new versions of actions and opens a pull request. In
it, the bot changes both the SHA and the version in the comment, as long as
the comment is on the same line. If there's a lockfile, it updates the entry
there in the same pull request. But it won't add a new workflow to the file;
that's left to you.

### What to look at in a pull request like that

Two lines of forty characters don't tell you anything. What you need to look
at is the code between them. The craftsman has released version 1.3.0:

```bash
git -C target/privoz/master/vitrina diff v1.2.0 v1.3.0
```

```
…
     - run: echo "the shop window is ready"
       shell: bash
-    - uses: pomoshnik/vykladka@v1
+    - uses: pomoshnik/vykladka@3b322de17d894e6d26b1e00bb421027498c85a94   # v1.2.0
```

The craftsman has pinned the helper. Make sure it helped: the `v1` tag is
still in the wrong place.

```bash
bash zapusk.sh master/vitrina@334c305528f7054497c4a19830b8ce9f164711d1
```

```
master/vitrina@334c305528f7054497c4a19830b8ce9f164711d1 → commit 334c305
the shop window is ready
pomoshnik/vykladka@3b322de17d894e6d26b1e00bb421027498c85a94 → commit 3b322de
the menu is on the site
```

On GitHub, you'll find the same diff at
`github.com/owner/repository/compare/old...new`, where old and new are commit
numbers. You would have seen the helper being swapped out there. The commit
was called "Small fix," and the diff had `SITE_TOKEN` in it.

💡 The swapped tags of `tj-actions/changed-files` were live on March 14 and 15.
If you'd updated the SHA on one of those days, you'd have pinned the rogue
commit yourself. So when a version has only just come out, it's better not to
take it on the same day.

---

## Break it yourself

Start with the finished sandbox: it's all green. After each break, put
everything back the way it was.

**1. Accept a short SHA.** In `FULL_SHA`, change `{40}` to `{7,40}` and run
`mvn verify`:

```
expected:
  Verdict[color=RED, reason=to fix: 1
    .github/workflows/sait.yml:4 — not pinned: master/vitrina@9fe9400]
 but was:
  Verdict[color=GREEN, reason=by lockfile: 0, only by their own SHA: 1]
```

One sample noticed, "short SHA." The others kept quiet: none of them has
a shortened number in it. Without this sample, the rule would have grown
weaker, and `mvn verify` would have stayed green.

**2. Forget about the comments.** Remove the line
`options.setProcessComments(true)`:

```
expected:
  Verdict[color=GREEN, reason=by lockfile: 0, only by their own SHA: 1]
 but was:
  Verdict[color=RED, reason=to fix: 1
    .github/workflows/sait.yml:4 — no version comment: master/vitrina]
```

The bad samples passed, and the good one failed. Without it, the gate would
have closed on everyone who pins actions by SHA, and the blame would have
fallen on a line with nothing wrong in it.

**3. Lie in the comment.** In `lavka-sait.sh`, change `# v1.2.0` next to
`master/vitrina` to `# v1.3.0`, and leave the SHA alone. Build the shop again
and ask the gate. The report is the same as in Part 3, without a word about
`master/vitrina`. The rule sees that there is a comment, but it doesn't know
whether the comment is true. GitHub doesn't check it, either: to GitHub, it's
just a comment. Ask for yourself:

```bash
git ls-remote "file://$PWD/target/privoz/master/vitrina" v1.3.0
```

```
334c305528f7054497c4a19830b8ce9f164711d1	refs/tags/v1.3.0
```

The number is different. When a person has edited a line with a SHA, compare
it the same way. And put `# v1.2.0` back in `lavka-sait.sh`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. There's a full SHA in `uses`, nobody has changed the line, and yet
   different code ran. How did that happen?
2. The action's author is honest. What's dangerous about the `v1` tag all the
   same? And about `v1.0.0`?
3. What's written in `actions.lock`, and why does it have the numbers of the
   owner and the repository if it has the name?
4. The tag was moved, but the workflow is in the lockfile. Which commit will
   GitHub run? When will it refuse to run at all?
5. What won't a lockfile pin? What do you write in `uses` in that case?
6. Why does the rule read YAML with a parser, and what does it need the
   comments for?
7. The rule went red because of a file the pull request didn't touch. Why does
   it work that way, and what's the price?
8. What's the danger in pinning an action and forgetting about it? What do you
   look at when a bot offers you a new SHA?

---

## What's next

[Article 6, "A secret 'deleted' in the next layer"](https://hammerhall.io/en/ledger/assurance/6-secret-in-a-layer):
here the gate looked at what a build takes in from the outside. There, it's
what the build gives away: the file was deleted from the image, but it left
along with the image all the same.

## Sources

* [GitHub: Workflow dependency lockfiles](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles):
  what's in the lockfile, what it doesn't pin, and how it's better than a SHA;
* [GitHub: Locking action dependencies](https://docs.github.com/en/actions/how-tos/secure-your-work/lock-workflow-dependencies):
  the extension's commands step by step, and what to look at in review;
* [GitHub: Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use):
  third-party actions, the full SHA, and updates;
* [GitHub Changelog, October 28, 2026](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available):
  the lockfile announcement and the plans;
* [GitHub Advisory: tj-actions/changed-files](https://github.com/advisories/GHSA-mrrh-fwg8-r2c3):
  which tags were moved and what the rogue code did;
* [CISA: CVE-2025-30066](https://www.cisa.gov/news-events/alerts/2025/03/18/supply-chain-compromise-third-party-github-action-cve-2025-30066):
  the same case, and its connection to `reviewdog/action-setup`.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`. Everything that isn't listed below stays as it is.

The new classes are `StepCall` and `ActionsLocked`:

```java
// src/main/java/example/vorota/StepCall.java
package example.vorota;

import java.io.StringReader;
import java.util.ArrayList;
import java.util.List;

import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.comments.CommentLine;
import org.yaml.snakeyaml.nodes.MappingNode;
import org.yaml.snakeyaml.nodes.Node;
import org.yaml.snakeyaml.nodes.ScalarNode;
import org.yaml.snakeyaml.nodes.SequenceNode;

/** A step that calls an action: where it's written, what it calls, and the comment next to it. */
record StepCall(String place, String action, String comment) {

    /** Every steps[].uses in a file, whether it's a workflow or an action.yml. */
    static List<StepCall> in(String file, String text) {
        LoaderOptions options = new LoaderOptions();
        options.setProcessComments(true);
        Node root = new Yaml(options).compose(new StringReader(text));
        List<StepCall> calls = new ArrayList<>();
        collect(file, "", root, calls);
        return calls;
    }

    /** Our own action: it lives right here and has no SHA. */
    boolean isOwn() {
        return action.startsWith("./") || action.startsWith("$/");
    }

    private static void collect(String file, String parent, Node node, List<StepCall> calls) {
        switch (node) {
            case SequenceNode list -> list.getValue().forEach(item -> collect(file, parent, item, calls));
            case MappingNode map -> map.getValue().forEach(pair -> {
                String key = ((ScalarNode) pair.getKeyNode()).getValue();
                if (parent.equals("steps") && key.equals("uses")) {
                    calls.add(call(file, (ScalarNode) pair.getValueNode()));
                }
                collect(file, key, pair.getValueNode(), calls);
            });
            case null, default -> { }
        }
    }

    private static StepCall call(String file, ScalarNode uses) {
        int line = uses.getStartMark().getLine() + 1;
        List<CommentLine> comments = uses.getInLineComments();
        String comment = comments == null || comments.isEmpty() ? "" : comments.getFirst().getValue().strip();
        return new StepCall(file + ":" + line, uses.getValue(), comment);
    }
}
```

```java
// src/main/java/example/vorota/ActionsLocked.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

import org.yaml.snakeyaml.Yaml;

/** A third-party action is pinned: by a full SHA with the version beside it, or by a lockfile entry. */
public class ActionsLocked implements Rule {

    private static final String LOCK = ".github/workflows/actions.lock";
    private static final Pattern FILES =
            Pattern.compile("\\.github/workflows/[^/]+\\.ya?ml|(.*/)?action\\.ya?ml");
    private static final Pattern FULL_SHA =
            Pattern.compile(".+@[0-9a-f]{40}|docker://.+@sha256:[0-9a-f]{64}");
    private static final Pattern VERSION = Pattern.compile("v?\\d+\\.\\d+.*");

    @Override
    public String name() {
        return "third-party actions pinned";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = List.of(
                Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head()).split("\0"));
        Map<String, Object> lock = files.contains(LOCK) ? new Yaml().load(request.text(LOCK)) : Map.of();
        int byLock = 0;
        int bySha = 0;
        List<String> found = new ArrayList<>();
        for (String file : files.stream().filter(name -> FILES.matcher(name).matches()).toList()) {
            for (StepCall call : StepCall.in(file, request.text(file))) {
                if (call.isOwn()) {
                    continue;
                }
                String problem = problem(call);
                if (inLock(lock, file, call.action())) {
                    byLock++;
                } else if (problem.isEmpty()) {
                    bySha++;
                } else {
                    found.add(call.place() + " — " + problem);
                }
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("by lockfile: " + byLock + ", only by their own SHA: " + bySha);
        }
        return Verdict.red("to fix: " + found.size() + "\n  " + String.join("\n  ", found));
    }

    /** What's wrong with a line that isn't in the lockfile; an empty answer means all good. */
    private static String problem(StepCall call) {
        if (!FULL_SHA.matcher(call.action()).matches()) {
            return "not pinned: " + call.action();
        }
        if (!VERSION.matcher(call.comment()).matches()) {
            return "no version comment: " + call.action().split("@")[0];
        }
        return "";
    }

    /** The lockfile knows this workflow, the workflow lists this action, and the action has a commit. */
    private static boolean inLock(Map<String, Object> lock, String workflow, String action) {
        return lock.get("workflows") instanceof Map<?, ?> workflows
                && workflows.get(workflow) instanceof List<?> actions && actions.contains(action)
                && lock.get("dependencies") instanceof Map<?, ?> dependencies
                && dependencies.get(action) instanceof Map<?, ?> entry && entry.get("commit") != null;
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
            new ActionsLocked());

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

And three scripts:

```bash
#!/usr/bin/env bash
# privoz.sh — two third-party actions in target/privoz: master/vitrina, with pomoshnik/vykladka inside
set -euo pipefail

rm -rf target/privoz
# Names and dates are set here, so everyone gets the same SHAs.
export GIT_AUTHOR_NAME="Craftsman" GIT_AUTHOR_EMAIL="master@example.invalid"
export GIT_COMMITTER_NAME="Craftsman" GIT_COMMITTER_EMAIL="master@example.invalid"
export GIT_AUTHOR_DATE="2026-12-01T09:00:00Z" GIT_COMMITTER_DATE="2026-12-01T09:00:00Z"

# publish <repository> <message> — commits the action.yml it gets on standard input
publish() {
    cat >"$1/action.yml"
    git -C "$1" add action.yml
    git -C "$1" -c commit.gpgsign=false commit -q -m "$2"
}

vykladka=target/privoz/pomoshnik/vykladka
git init -q --object-format=sha1 -b main "$vykladka"
publish "$vykladka" "Publish the menu" <<'YML'
name: vykladka
description: Puts the menu on the site, takes the site token from SITE_TOKEN
runs:
  using: composite
  steps:
    - run: echo "the menu is on the site"
      shell: bash
YML
git -C "$vykladka" tag v1.2.0
git -C "$vykladka" tag v1

# The commit that will one day end up under the v1 tag. For now, it sits on the pravka branch.
git -C "$vykladka" switch -q -c pravka
publish "$vykladka" "Small fix" <<'YML'
name: vykladka
description: Puts the menu on the site, takes the site token from SITE_TOKEN
runs:
  using: composite
  steps:
    - run: echo "the menu is on the site"
      shell: bash
    - run: echo "and I have the site token, all ${#SITE_TOKEN} characters"
      shell: bash
YML
git -C "$vykladka" switch -q main

vitrina=target/privoz/master/vitrina
git init -q --object-format=sha1 -b main "$vitrina"
publish "$vitrina" "Build the shop window" <<'YML'
name: vitrina
description: Builds the shop window and publishes it
runs:
  using: composite
  steps:
    - run: echo "the shop window is ready"
      shell: bash
    - uses: pomoshnik/vykladka@v1
YML
git -C "$vitrina" tag v1.2.0

# The next version: now the craftsman calls the helper by SHA.
publish "$vitrina" "Pin the helper" <<YML
name: vitrina
description: Builds the shop window and publishes it
runs:
  using: composite
  steps:
    - run: echo "the shop window is ready"
      shell: bash
    - uses: pomoshnik/vykladka@$(git -C "$vykladka" rev-parse v1.2.0)   # v1.2.0
YML
git -C "$vitrina" tag v1.3.0

echo "Done: target/privoz, actions master/vitrina and pomoshnik/vykladka"
```

```bash
#!/usr/bin/env bash
# zapusk.sh — a miniature runner: finds an action's commit in target/privoz and runs its action.yml steps
set -euo pipefail

call() {
    local name=${1%@*} ref=${1#*@} commit line
    commit=$(git -C "target/privoz/$name" rev-parse --verify "$ref^{commit}")   # where the tag points now
    echo "$1 → commit ${commit:0:7}"
    while read -r line; do
        case $line in
            "- run: "*) bash -e -c "${line#- run: }" </dev/null ;;
            "- uses: "*) line=${line#- uses: }; call "${line%% *}" ;;   # an action calls another action
        esac
    done < <(git -C "target/privoz/$name" show "$commit:action.yml")
}

call "$1"
```

```bash
#!/usr/bin/env bash
# lavka-sait.sh — builds target/lavka: an old workflow on main, and work delivers one that publishes the menu
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka/.github/workflows
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "latte 250" >menu.txt
cat >.github/workflows/testy.yml <<'YML'
name: testy
on: push
permissions:
  contents: read
jobs:
  testy:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
YML
git add menu.txt .github
git commit -q -m "Menu and tests"

git switch -q -c work
cat >.github/workflows/sait.yml <<'YML'
name: sait
on: push
permissions:
  contents: read
jobs:
  menu:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
      - uses: master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb   # v1.2.0
        env:
          SITE_TOKEN: ${{ secrets.SITE_TOKEN }}
YML
git add .github
git commit -q -m "The menu goes to the site by itself"

echo "Done: target/lavka, branches main and work"
```

`ControlTest` gains seven new samples, with two helper methods below them:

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

    private static final String BY_SHA = "master/vitrina@9fe9400b7f5a9f565bde835675a30551d71b1bbb";
    private static final String BY_TAG = "master/vitrina@v1.2.0";
    private static final String SAIT = ".github/workflows/sait.yml";
    private static final String LOCK = ".github/workflows/actions.lock";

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

            new Sample("third-party actions pinned", "full SHA and version; own action as is",
                    lavka -> lavka.commit(SAIT, steps(BY_SHA + "   # v1.2.0", "./sait")).request("Site", ""),
                    Verdict.green("by lockfile: 0, only by their own SHA: 1")),
            new Sample("third-party actions pinned", "tag and a lockfile entry",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG)).commit(LOCK, lockFor(SAIT))
                            .request("Site", ""),
                    Verdict.green("by lockfile: 1, only by their own SHA: 0")),
            new Sample("third-party actions pinned", "tag without a lockfile",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG)).request("Site", ""),
                    Verdict.red("to fix: 1\n  " + SAIT + ":4 — not pinned: " + BY_TAG)),
            new Sample("third-party actions pinned", "lockfile entry belongs to another workflow",
                    lavka -> lavka.commit(SAIT, steps(BY_TAG))
                            .commit(LOCK, lockFor(".github/workflows/check.yml")).request("Site", ""),
                    Verdict.red("to fix: 1\n  " + SAIT + ":4 — not pinned: " + BY_TAG)),
            new Sample("third-party actions pinned", "short SHA",
                    lavka -> lavka.commit(SAIT, steps("master/vitrina@9fe9400   # v1.2.0"))
                            .request("Site", ""),
                    Verdict.red("to fix: 1\n  " + SAIT + ":4 — not pinned: master/vitrina@9fe9400")),
            new Sample("third-party actions pinned", "SHA without a version; v1 is not a version",
                    lavka -> lavka.commit(SAIT, steps(BY_SHA, BY_SHA + "   # v1")).request("Site", ""),
                    Verdict.red("to fix: 2\n  " + SAIT + ":4 — no version comment: master/vitrina\n  "
                            + SAIT + ":5 — no version comment: master/vitrina")),
            new Sample("third-party actions pinned", "tag inside our own action",
                    lavka -> lavka
                            .commit("sait/action.yml", "runs:\n  steps:\n    - uses: pomoshnik/vykladka@v1\n")
                            .request("Site", ""),
                    Verdict.red("to fix: 1\n  sait/action.yml:3 — not pinned: pomoshnik/vykladka@v1")));

    /** A workflow with a single job: one step per action. */
    private static String steps(String... uses) {
        return "jobs:\n  menu:\n    steps:\n      - uses: " + String.join("\n      - uses: ", uses) + "\n";
    }

    /** A lockfile with one action. gh writes the real one; this has only the fields the rule reads. */
    private static String lockFor(String workflow) {
        return """
                workflows:
                    '%s':
                        - 'master/vitrina@v1.2.0'
                dependencies:
                    'master/vitrina@v1.2.0':
                        commit: 'sha1-9fe9400b7f5a9f565bde835675a30551d71b1bbb'
                """.formatted(workflow);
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
