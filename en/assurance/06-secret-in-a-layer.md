# A secret "deleted" in the next layer: what stays in a Docker image

> "A Check You Can Trust" · Article 6 · 35 min read
>
> **Who it's for.** You build Docker images, and a secret once got into
> a build. For the experiments with the image, Docker is enough. For the rule
> in Part 4, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
> For what an image is, see
> ["Build your own staging environment"](https://hammerhall.io/en/ledger/articles/6-stand).
>
> **What's inside.** How to get a file out of an image after the build deleted
> it; how to give a build a key without leaving the key in the image; a rule
> for the Dockerfile, and a search for the secret in the finished image.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why look inside an image

A workshop was sending a crate of dishes to the next city. Just before it
left, the packer noticed a warehouse key lying among the cups. There was no
time to unpack everything, so the packer laid a sheet of paper on top that
said "no key in here" and nailed the lid shut. The crate left with the key
inside.

In the shop's code, the same thing took two lines. The program that prints the
menu will travel to customers as an image, and a Dockerfile appeared on the
`work` branch:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY . .
RUN rm .env
CMD ["cat", "menu.txt"]
```

`busybox` is a tiny base image: a shell and a set of simple commands, all this
experiment needs. The long string after the `@` is a digest, a checksum of the
image's contents: with it, every build gets the same base image. `COPY . .`
takes the whole folder, and in the folder is `.env`, the file with the
database password. The author remembers it and deletes it on the very next
line.

Take `lavka-obraz.sh`, `sloi.sh`, `poisk.sh`, and the `obraz` folder from "The
full example", and for now leave the rest as it was in Article 2. Create the
shop and ask the gate. If you don't have the sandbox, skip the `java` line:
these files and Docker are enough for the experiments with the image.

```bash
bash lavka-obraz.sh
export PR_TITLE="Menu in an image" PR_DESCRIPTION="The shop prints its menu"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
Done: target/lavka, branches main and work
green · no .env file — files checked: 1
green · no WIP mark
green · no conflict markers — settings files checked: 0
Result: green
```

The rules answered correctly. They look at what was delivered in git, and
`.env` is listed in `.gitignore`, so it never got into the pull request. Build
the image and look inside the container:

```bash
docker build -q -t lavka:1 target/lavka
docker run --rm lavka:1 ls -A
```

```
…
.git
.gitignore
Dockerfile
menu.txt
```

Where the `…` is, you'll see the image's ID: with the `-q` flag, that's all
the build prints. There's no `.env` file in the container. The gate is green,
`ls` is clean, and the database password is in the image all the same. Anyone
who has downloaded the image can get it out. In a minute, you'll do it
yourself.

Is the image with the secret already in a registry? Start with "The image has
already left".

All the output in this article was captured on Docker 29.9.3, on an x86_64
processor. The rules and scripts are in "The full example", along with the
`import` lines: the short snippets leave them out.

---

## Part 1. What's in a layer

### An image is an archive

An image is a stack of **layers**: every instruction that changes files puts
its own layer on top. You don't see the layers in a container; Docker shows
them stacked together, as one ordinary folder.

What helps you take the stack apart is **`docker save`**, a command that
writes an image to a tar archive. It's normally used to move an image to
a machine that can't reach the **registry**, the shared warehouse of images.
Here it will show us what's inside: the image's metadata, plus a separate
archive for each layer.

The `sloi.sh` script unpacks them into folders. The heart of it is this:

```bash
docker save "$1" | tar -xf - -C target/arhiv                # an image is an archive
…
for layer in $layers; do
    number=$((number + 1))
    mkdir "target/sloi/$number"
    tar -xf "target/arhiv/$layer" -C "target/sloi/$number"  # and so is every layer
done
```

The order of the layers is written in the same archive, in the file
`manifest.json`. That's where the script gets `$layers`. Unpack the image and
open the last two layers:

```bash
bash sloi.sh lavka:1
ls -A target/sloi/3/app target/sloi/4/app
cat target/sloi/3/app/.env
```

```
layers: 4
target/sloi/3/app:
.env
.git
.gitignore
Dockerfile
menu.txt

target/sloi/4/app:
.wh..env
DB_PASSWORD=primer
```

The first layer is `busybox` itself, the second is `WORKDIR`. The third was
put there by the `COPY . .` line, and the fourth by `RUN rm .env`. The
password is in the third one, in one piece.

### A note that says "this file doesn't exist"

The `.wh..env` file in the fourth layer is what deleting looks like. The image
standard calls a file like this a **whiteout**, after correction fluid. It's
empty inside; the name says it all: the `.wh.` prefix means "there was
a `.env` in the layers below, don't show it." Docker reads the note and hides
the file in the container. Nobody touched the third layer, though, and in the
archive it's just as it was.

🔑 A layer is never rewritten; the next one goes on top. Whatever got into
a layer has gone out to everyone who downloaded the image.

Git behaved the same way in Article 1: a commit deleted the file, and the file
stayed in the history. With an image, it's worse in one way. Git history is
read by the people who were given access to the code, while an image is also
downloaded by staging, a customer, a contractor. From a public registry,
anyone at all can take it.

💡 Look at the third layer again: `COPY . .` picked up `.git` as well. The
project's entire history left along with the menu, and in it, everything that
was ever "deleted" with a commit.

### Why not join it all in one line

It's tempting to delete the file on the same line that brought it in. With
`RUN`, that works: what goes into the layer is whatever is left when the
command ends. Download an archive, unpack it, and delete it on one line with
`&&`, and the archive isn't in the layer.

With `COPY`, you can't do that. A shell doesn't run it, so there's nowhere to
add `&& rm`, and the layer is closed before the next instruction starts. That
leaves one option: don't let the extra file into the build. That's what Part 4
is about.

### The image has already left

🔴 Change the secret first, then deal with the image. Issue a new password and
revoke the old one: from that minute on, the copy in someone else's hands
doesn't open anything. GitHub gives the same advice for when a password gets
into a repository (Article 1). After that, in order:

1. Look in the database log to see who logged in with the old password while
   it was valid.
2. Fix the Dockerfile and build the image again.
3. Delete the earlier images from the registry. Not just the latest one: the
   password is in every image built with that same `COPY` line.

It's tempting to start with step three, but it doesn't help much. The image
will be gone from the registry, and it will stay on every machine that has
already downloaded it.

---

## Part 2. A secret you can't see among the files

### A key passed through `ARG`

The build doesn't need the database password; that came along by accident.
There's another case: the build goes to a private warehouse for a library, and
without a key it won't be let in. There's no real warehouse in this example,
so the command only checks that the key has reached it, and writes `zerno.txt`
in place of a library. The key isn't real either; `lavka-obraz.sh` put it in
`target/sklad.key`.

The first thing people reach for is **`ARG`**, a build variable. You declare
it in the Dockerfile and pass the value with the `--build-arg` flag:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
ARG SKLAD_KEY
WORKDIR /app
RUN test -n "$SKLAD_KEY" && echo "beans from the warehouse" >zerno.txt
CMD ["cat", "zerno.txt"]
```

```bash
docker build -q -t lavka:arg -f obraz/arg.Dockerfile \
    --build-arg SKLAD_KEY="$(cat target/sklad.key)" target/lavka
docker history --no-trunc --format '{{.CreatedBy}}' lavka:arg
```

```
…
CMD ["cat" "zerno.txt"]
RUN |1 SKLAD_KEY=primer-ne-klyuch /bin/sh -c test -n "$SKLAD_KEY" && echo "beans from the warehouse" >zerno.txt # buildkit
WORKDIR /app
ARG SKLAD_KEY=primer-ne-klyuch
BusyBox 1.38.0 (glibc), Debian 13
```

The `-f` flag says which Dockerfile to use, and the last argument is the
folder to build from. **`docker history`** prints the instruction that created
each layer, the latest one on top. With `--no-trunc`, long lines aren't cut
short.

There's no file with the key in any of the layers. But the history is part of
the image itself, of its metadata, and Docker recorded the instruction there
together with the value. Whoever has downloaded the image can read the key
with a single command, without even starting a container.

The second trace is in the build log. The value is substituted right into the
line of the step: `RUN test -n "primer-ne-klyuch" && …`.

With `ENV`, it's even simpler: that variable ends up both in the metadata and
in every container, where the `env` command prints it.

Docker notices this kind of thing and prints a warning at the end of the
build:

```
SecretsUsedInArgOrEnv: Do not use ARG or ENV instructions for sensitive data (ARG "SKLAD_KEY") (line 3)
```

⚠️ The warning doesn't stop anyone: the exit code of a build like this is 0.
What turns it red is the line `# check=error=true` at the very top of the
Dockerfile. Docker judges by the name: call the same argument `SKLAD_PROPUSK`,
and there won't be a warning.

### The discarded stage

A multi-stage build looks like a way out. The first stage takes the whole
folder and builds; the second one takes only the result from it:

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5 AS build
WORKDIR /src
COPY . .
RUN sed 's/^/Today: /' menu.txt >vitrina.txt

FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY --from=build /src/vitrina.txt .
CMD ["cat", "vitrina.txt"]
```

Build it, and look for the password in all the layers:

```bash
docker build -q -t lavka:2 -f obraz/stupeni.Dockerfile target/lavka
bash sloi.sh lavka:2
grep -r DB_PASSWORD target/sloi || echo "nothing found"
```

```
…
layers: 3
nothing found
```

Only the second stage went into the final image, and `.env` stayed in the
first. But nobody erased the first stage itself: it's in the build cache, so
that it doesn't have to be built from scratch next time. Ask for it by name:

```bash
docker build -q --target build -t lavka:build -f obraz/stupeni.Dockerfile target/lavka
docker run --rm lavka:build cat .env
```

```
…
DB_PASSWORD=primer
```

`--target` stops the build at the stage you name. Docker didn't build
anything: it took every step from the cache, and the password along with them.

On your own machine, that's no trouble: `.env` is right there anyway. The
trouble starts when the stage itself leaves, or its cache does. GitHub's
runner is new every time (Article 1), and to avoid building everything from
scratch, people export the cache to a registry with the `--cache-to` flag. By
default, in `mode=min`, only the layers of the final image go there. In
`mode=max`, the layers of every stage go, and `.env` goes with them. Anyone
with access to the cache can read it.

⚠️ An `ARG` from the first stage doesn't show in the final image's history,
but it may remain in the **build provenance**, a detailed record of what the
image was built with and from. According to the documentation, Docker's
ready-made actions for GitHub attach it on their own if the repository is
public.

---

## Part 3. A secret for a single command

### `RUN --mount=type=secret`

The build needs the key for a few seconds, while a single command is running.
For this, Docker has a **build secret**: a file that's attached to one `RUN`
instruction. It doesn't go into a layer: when the command ends, the file is
detached.

```dockerfile
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
RUN --mount=type=secret,id=sklad,required=true \
    test -s /run/secrets/sklad && echo "beans from the warehouse" >zerno.txt
CMD ["cat", "zerno.txt"]
```

* `id` is the secret's name. The command will see it as the file
  `/run/secrets/sklad`;
* `required=true` means the step won't run without the secret. By default, the
  file just won't be there, and you'll learn that it's missing from an error
  in the command itself, if the command notices at all;
* `test -s` checks that the file exists and isn't empty. In a real build, this
  is where the command that goes to the warehouse would be.

For Maven and a private warehouse of libraries, the line would look like this.
The whole `settings.xml` becomes the secret, and `target` puts it where Maven
looks for it:

```text
RUN --mount=type=secret,id=maven,required=true,target=/root/.m2/settings.xml mvn -B package
```

The key itself is supplied by whoever runs the build, with the `--secret`
flag:

```bash
docker build -q -t lavka:3 -f obraz/sekret.Dockerfile --secret id=sklad,src=target/sklad.key target/lavka
docker history --no-trunc --format '{{.CreatedBy}}' lavka:3
```

```
…
CMD ["cat" "zerno.txt"]
RUN /bin/sh -c test -s /run/secrets/sklad && echo "beans from the warehouse" >zerno.txt # buildkit
WORKDIR /app
BusyBox 1.38.0 (glibc), Debian 13
```

All that's left in the history is the path to the file. You can also take the
key from an environment variable: `--secret id=sklad,env=SKLAD_KEY`. That's
handier on a runner, where a secret arrives as a variable.

### What it costs

You can't just download the project and build it anymore: everyone needs a key
of their own and a long flag. Whoever forgets the flag will see this:

```
ERROR: failed to build: failed to solve: secret sklad: not found
```

⚠️ Docker doesn't consider a new key a change. You changed the key and ran the
build, and the step came from the cache. The build is green, but nobody has
checked whether the new key works. After you change a key, build once with
`--no-cache`.

Pass as a build secret only what the build can't do without. The image doesn't
need the database password at all; you pass that to the container when it
starts.

### What stays where

| how the secret got into the build | in the final image | where else |
|---|---|---|
| `COPY`, then `RUN rm` | in a layer | in the cache |
| `ENV` | in the metadata | in every container |
| `ARG` | in the metadata | in the build log |
| a file in the first stage | no | in the stage itself and its cache |
| an `ARG` in the first stage | in detailed build provenance, if there is any | in the build log |
| `RUN --mount=type=secret` | no | no |

The last row holds as long as the command doesn't copy the key itself. You'll
see that in "Break it yourself".

---

## Part 4. Two checks

### The first door: `.dockerignore`

The files that `COPY` and `ADD` can take are what Docker calls the **build
context**. By default, it's the whole folder, and `.dockerignore` says what to
leave out of it. What isn't in the context can't be copied by any line in any
stage. Three lines are enough for the shop:

```
.git
**/.env*
**/*.key
```

⚠️ It looks like `.gitignore`, but it's read differently. In `.gitignore`, the
line `.env` blocks the file in any folder; in `.dockerignore`, only in the
root. There, you write "in any folder" with two asterisks. Put `.env.prod` and
`config/.env` next to `.env`, and here's what will end up in the image:

| line in `.dockerignore` | what got into the image |
|---|---|
| `.env` | `.env.prod`, `config/.env` |
| `.env*` | `config/.env` |
| `**/.env` | `.env.prod` |
| `**/.env*` | nothing |

Once you've closed the door, remove the `RUN rm .env` line from the
Dockerfile. There's nothing left to delete, and the build would fail on it.

### A rule for the Dockerfile

It's easy to forget about `.dockerignore`: the build is green without it, and
a reviewer sees only what the pull request changed. So the gate checks the
door. The `NoPasswordInLayer` rule reads both files from the branch that's
about to be merged:

```java
public Verdict check(Request request) {
    String tree = Git.run(request.repo(), "ls-tree", "--name-only", request.head());
    List<String> root = tree.lines().toList();                                // names in the branch root
    if (!root.contains("Dockerfile")) {
        return Verdict.green("no Dockerfile in the root");
    }
    List<String> instructions = instructions(request.text("Dockerfile"));     // no comments, "\" joined
    List<String> found = new ArrayList<>(secretNames(instructions));          // names in ARG and ENV
    if (instructions.stream().anyMatch(NoPasswordInLayer::takesFolder)) {     // any COPY or ADD of files
        found.addAll(openDoors(ignoreFile(request, root)));                   // what .dockerignore is missing
    }
    …
```

* `git ls-tree` prints the names of the files in the root of the branch, not
  just what was delivered. An old Dockerfile will go red even on a change to
  the price of a latte: the image will be built from it after that change, too
  (Article 3);
* the rule doesn't work out which folder `COPY` takes. If there's even one
  instruction like that, `.dockerignore` must have both lines, the one about
  `.env` and the one about keys. An extra line does no harm, while the paths
  would have to be guessed;
* a line with `!` brings a blocked file back. The rule can't work out
  exceptions like that, so it doesn't let any of them through.

Here's how it checks the names of variables:

```java
private static final Pattern SECRET = Pattern.compile("(^|_)(KEY|TOKEN|PASSWORD|SECRET)(_|$)");
```

`SKLAD_KEY` matches, `KEYBOARD` doesn't. Like Docker, the rule judges by the
name: `SKLAD_PROPUSK` will get through here, too.

Take the remaining files from "The full example", rebuild the sandbox, and ask
the gate once more:

```
green · no .env file — files checked: 1
green · no WIP mark
green · no conflict markers — settings files checked: 0
red · no passwords in layers — .dockerignore has no line **/.env*; .dockerignore has no line **/*.key
Result: red
```

Commit the `.dockerignore` from the beginning of this part, remove
`RUN rm .env` from the Dockerfile, and the rule will answer green: "Dockerfile
instructions checked: 4."

The rule has seven samples in `ControlTest`: two good ones and five bad ones.
Here's a bad one, that very `.env*` without the two asterisks:

```java
new Sample("no passwords in layers", "only the root .env is blocked",
        lavka -> lavka.commit(".dockerignore", ".env*\n**/*.key\n")
                .commit("Dockerfile", DOCKERFILE).request("Image", ""),
        Verdict.red(".dockerignore has no line **/.env*")),
```

`DOCKERFILE` is a ready-made text with `COPY . .` and a build secret, one for
all the samples. `mvn verify` doesn't need Docker itself: the rule only reads
text.

### A search of the finished image

The rule reads the recipe and never sees the finished image. So the second
check looks at the image itself, before it's pushed to the registry.

Ready-made scanners look for secrets by shape: the keys of well-known services
have a recognizable form of their own. `DB_PASSWORD=primer` doesn't look like
any of them, and a scanner may miss it. But you do know your own secret, and
at build time it's sitting in a file on your machine. So look for that, letter
for letter. You give the `poisk.sh` script an image and a file with the
secret, and the heart of it is this:

```bash
secret=$(tr -d '\r' <"$2" | grep -v '^$') || not_checked "nothing to search for: $2 is empty or missing"
layers=$(bash sloi.sh "$image") || not_checked "couldn't be split into layers"

found=$(grep -rlaF -f <(printf '%s\n' "$secret") target/sloi)
```

* the first line reads the secret and throws away empty lines. If there's
  nothing to search for, the answer is "not checked." A bare `grep` with an
  empty file wouldn't find anything, and that would pass for "clean";
* next to the layers, `sloi.sh` puts `opisanie.txt`, the image's metadata
  together with its history and build provenance. The search looks there, too;
  otherwise it would miss an `ARG`;
* `-r` searches every folder, `-a` looks into binary files as well, and with
  `-F` a dot or an asterisk in the secret is an ordinary character;
* `-l` prints only the names of files, so that the secret doesn't end up in
  the log;
* `-f` takes what to look for from a file. If the secret were right in the
  command, everyone looking at the machine's process list would see it.

```bash
bash poisk.sh lavka:1 target/lavka/.env
bash poisk.sh lavka:arg target/sklad.key
bash poisk.sh lavka:3 target/sklad.key
```

```
red · image lavka:1 — the secret is here:
target/sloi/3/app/.env
red · image lavka:arg — the secret is here:
target/sloi/opisanie.txt
green · image lavka:3 — no secret, layers: 3
```

The first two images are bad samples. You can trust the third one's green
because you've just seen red (Article 2). The exit codes are the same as the
gate's: 0, 1, and 2. On a runner, put the search step between `docker build`
and `docker push`: after the push, all it can tell you is that the key has
already left.

### The limits, honestly

* The rule knows one Dockerfile, the one in the root. If yours is in another
  folder, the answer will be green, but with the words "no Dockerfile in the
  root."
* The search knows only the secrets you gave it. It won't notice someone
  else's key forgotten in the folder. That's what a scanner that goes by shape
  is for.
* The search looks for each line of the file separately. Give it a whole
  `.env`, and a harmless `TZ=UTC` will turn out to be a finding, too. Leave
  only secrets in the file.
* It doesn't look into archives inside the image: a password from
  `application.properties` in `app.jar` is compressed along with everything
  else, and `grep` won't recognize it. The same goes for a secret written in
  base64.

That's why there are two checks. The rule answers in seconds, and before the
merge, but it trusts the recipe. The search costs more and comes later, but it
looks at what's actually going to leave.

---

## Break it yourself

Start with the finished sandbox and the images you've built.

**1. Let the command keep the key.** In `obraz/sekret.Dockerfile`, replace
`test -s /run/secrets/sklad` with `cp /run/secrets/sklad .`, build the image
with the same command and the tag `lavka:5`, and look for the key in it:

```bash
bash poisk.sh lavka:5 target/sklad.key
```

```
red · image lavka:5 — the secret is here:
target/sloi/3/app/sklad
```

The secret is attached correctly, and the rule will let a Dockerfile like this
through. But the file was copied, and the copy went into the layer like any
other file. A command that writes the key to its own settings will do the
same. The recipe didn't show it; the image did.

**2. Search without unpacking the layers.** In the `grep` line of `poisk.sh`,
replace the folder `target/sloi` with `target/arhiv`, and ask about the very
first image:

```bash
bash poisk.sh lavka:1 target/lavka/.env
```

```
green · image lavka:1 — no secret, layers: 4
```

The password is in the archive, but the layers in it are compressed, and
`grep` doesn't recognize the letters. There are also Docker setups that keep
layers uncompressed: there, the same line will answer "red," and you won't
notice the break. What gave it away was a bad sample. On a clean image,
a broken search looks just like a working one.

**3. Read the Dockerfile line by line.** In `NoPasswordInLayer.instructions`,
remove `.replaceAll("\\\\[ \\t]*\\n", " ")`, which joins continued lines, and
run `mvn verify`:

```
expected: Verdict[color=GREEN, reason=Dockerfile instructions checked: 5]
 but was: Verdict[color=GREEN, reason=Dockerfile instructions checked: 6]
…
expected: Verdict[color=RED, reason=secret in ENV: DB_PASSWORD]
 but was: Verdict[color=GREEN, reason=Dockerfile instructions checked: 3]
```

The password was on the second line of the `ENV`, and the rule took it for
a separate instruction with an unknown name. The other five samples kept
quiet: either they have no continued lines, or the continuation doesn't decide
anything.

After each break, put everything back the way it was.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. `docker run … ls -A` doesn't show `.env`, but it's in the image. Where is
   it, and what's in the layer above it?
2. Why can you download, unpack, and delete an archive in one `RUN` line, but
   not join a `COPY` and a deletion the same way?
3. The image with the password is already in a registry. What do you do first,
   and why doesn't deleting the image replace that?
4. How does the trace left by `ARG` differ from the trace left by `COPY`? What
   will show you each of them?
5. The secret stayed in the first stage, and the final image is clean. When
   will the secret leave after all?
6. Why can a build be green after you change the key, even though the new key
   doesn't open anything?
7. How does the line `.env` in `.dockerignore` differ from the same line in
   `.gitignore`?
8. Why search the finished image if the rule has already read the Dockerfile?
   And why have the rule if there's a search?

---

## What's next

[Article 7, "Where your Maven came from"](https://hammerhall.io/en/ledger/assurance/7-build-wrapper):
a build starts before your code does, by downloading Maven. Whether it's the
right file is something people rarely check.

## Sources

* [Docker: Build secrets](https://docs.docker.com/build/building/secrets/):
  how to attach a secret as a file or a variable, and where to take it from;
* [Dockerfile reference](https://docs.docker.com/reference/dockerfile/):
  `RUN --mount=type=secret`, `check=error=true`, and the warning about secrets
  in the `ARG` section;
* [Docker: Build context](https://docs.docker.com/build/concepts/context/):
  how the lines of `.dockerignore` are read;
* [Docker: Cache storage backends](https://docs.docker.com/build/cache/backends/):
  what goes into a shared cache in `min` and `max` modes;
* [OCI: Image Layer Filesystem Changeset](https://github.com/opencontainers/image-spec/blob/main/layer.md):
  the layer standard, the Whiteouts section;
* [GitHub: Removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository):
  why you start by changing the secret.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

You need JDK 25, Maven, git, and Docker. The `busybox` base image downloads by
itself on the first build. On Windows, run the commands in Git Bash.

```java
// src/main/java/example/vorota/NoPasswordInLayer.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.stream.Stream;

/** The Dockerfile puts no secret in a layer: no file from the folder, no value in ARG or ENV. */
public class NoPasswordInLayer implements Rule {

    private static final List<String> CLOSED = List.of("**/.env*", "**/*.key");
    private static final Pattern SECRET = Pattern.compile("(^|_)(KEY|TOKEN|PASSWORD|SECRET)(_|$)");

    @Override
    public String name() {
        return "no passwords in layers";
    }

    @Override
    public Verdict check(Request request) {
        String tree = Git.run(request.repo(), "ls-tree", "--name-only", request.head());
        List<String> root = tree.lines().toList();
        if (!root.contains("Dockerfile")) {
            return Verdict.green("no Dockerfile in the root");
        }
        List<String> instructions = instructions(request.text("Dockerfile"));
        List<String> found = new ArrayList<>(secretNames(instructions));
        if (instructions.stream().anyMatch(NoPasswordInLayer::takesFolder)) {
            found.addAll(openDoors(ignoreFile(request, root)));
        }
        if (found.isEmpty()) {
            return Verdict.green("Dockerfile instructions checked: " + instructions.size());
        }
        return Verdict.red(String.join("; ", found));
    }

    /** The instructions without comments; lines continued with "\" are joined. */
    private static List<String> instructions(String dockerfile) {
        String text = dockerfile.lines()
                .filter(line -> !line.strip().startsWith("#"))
                .collect(Collectors.joining("\n"));
        return text.replaceAll("\\\\[ \\t]*\\n", " ").lines()
                .map(String::strip)
                .filter(line -> !line.isEmpty())
                .toList();
    }

    /** ARG and ENV with the word key, token, password, or secret in the name. */
    private static List<String> secretNames(List<String> instructions) {
        List<String> found = new ArrayList<>();
        for (String instruction : instructions) {
            String[] words = instruction.split("\\s+");
            String kind = words[0].toUpperCase(Locale.ROOT);
            if (!kind.equals("ARG") && !kind.equals("ENV")) {
                continue;
            }
            Stream.of(words).skip(1)
                    .map(word -> word.replaceFirst("=.*", ""))
                    .filter(name -> SECRET.matcher(name.toUpperCase(Locale.ROOT)).find())
                    .forEach(name -> found.add("secret in " + kind + ": " + name));
        }
        return found;
    }

    /** COPY and ADD take files from the folder; COPY --from takes them from another stage or image. */
    private static boolean takesFolder(String instruction) {
        String text = instruction.toUpperCase(Locale.ROOT);
        return (text.startsWith("COPY ") || text.startsWith("ADD ")) && !text.contains(" --FROM=");
    }

    /** If there's a Dockerfile.dockerignore, Docker uses it instead of .dockerignore. */
    private static List<String> ignoreFile(Request request, List<String> root) {
        return Stream.of("Dockerfile.dockerignore", ".dockerignore").filter(root::contains).findFirst()
                .map(file -> request.text(file).lines().map(String::strip).toList())
                .orElse(List.of());
    }

    private static List<String> openDoors(List<String> ignore) {
        List<String> found = new ArrayList<>();
        CLOSED.stream().filter(line -> !ignore.contains(line))
                .forEach(line -> found.add(".dockerignore has no line " + line));
        if (ignore.stream().anyMatch(line -> line.startsWith("!"))) {
            found.add(".dockerignore has an exception with '!'");
        }
        return found;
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
            new NoPasswordInLayer());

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

`ControlTest` gains `DOCKERFILE` and seven samples at the end of the list:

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

    /** The shop's Dockerfile: takes the folder and gives the warehouse key to a single command. */
    static final String DOCKERFILE = """
            FROM busybox:1.38
            WORKDIR /app
            COPY . .
            RUN --mount=type=secret,id=sklad,required=true \\
                test -s /run/secrets/sklad && echo "beans from the warehouse" >zerno.txt
            CMD ["cat", "zerno.txt"]
            """;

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

            new Sample("no passwords in layers", "folder blocked, key given to one command",
                    lavka -> lavka.commit(".dockerignore", ".git\n**/.env*\n**/*.key\n")
                            .commit("Dockerfile", DOCKERFILE).request("Image", ""),
                    Verdict.green("Dockerfile instructions checked: 5")),
            new Sample("no passwords in layers", "no Dockerfile",
                    lavka -> lavka.commit("menu.txt", "latte 270\n").request("Latte 270", ""),
                    Verdict.green("no Dockerfile in the root")),
            new Sample("no passwords in layers", "COPY without .dockerignore",
                    lavka -> lavka.commit("Dockerfile", DOCKERFILE).request("Image", ""),
                    Verdict.red(".dockerignore has no line **/.env*; .dockerignore has no line **/*.key")),
            new Sample("no passwords in layers", "only the root .env is blocked",
                    lavka -> lavka.commit(".dockerignore", ".env*\n**/*.key\n")
                            .commit("Dockerfile", DOCKERFILE).request("Image", ""),
                    Verdict.red(".dockerignore has no line **/.env*")),
            new Sample("no passwords in layers", "an exception brings .env back",
                    lavka -> lavka.commit(".dockerignore", "**/.env*\n**/*.key\n!config/.env\n")
                            .commit("Dockerfile", DOCKERFILE).request("Image", ""),
                    Verdict.red(".dockerignore has an exception with '!'")),
            new Sample("no passwords in layers", "key passed through ARG",
                    lavka -> lavka.commit("Dockerfile", "FROM busybox:1.38\nARG SKLAD_KEY\n")
                            .request("Image", ""),
                    Verdict.red("secret in ARG: SKLAD_KEY")),
            new Sample("no passwords in layers", "password on the second line of ENV",
                    lavka -> lavka
                            .commit("Dockerfile",
                                    "FROM busybox:1.38\nENV TZ=UTC \\\n    DB_PASSWORD=primer\n")
                            .request("Image", ""),
                    Verdict.red("secret in ENV: DB_PASSWORD")));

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

The shop is a new one. It has no password in git; the password sits next to
the code, in the folder:

```bash
#!/usr/bin/env bash
# lavka-obraz.sh — builds target/lavka: a Dockerfile on work, and a .env in the folder but not in git
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
printf 'primer-ne-klyuch\n' >target/sklad.key
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

echo "latte 250" >menu.txt
echo ".env" >.gitignore
git add menu.txt .gitignore
git commit -q -m "Menu"

git switch -q -c work
cat >Dockerfile <<'DOCKER'
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY . .
RUN rm .env
CMD ["cat", "menu.txt"]
DOCKER
git add Dockerfile
git commit -q -m "Menu in an image"

echo "DB_PASSWORD=primer" >.env

echo "Done: target/lavka, branches main and work"
```

Three Dockerfiles for the experiments. They all build from the same folder,
`target/lavka`:

```dockerfile
# obraz/arg.Dockerfile — the warehouse key passed as an argument
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
ARG SKLAD_KEY
WORKDIR /app
RUN test -n "$SKLAD_KEY" && echo "beans from the warehouse" >zerno.txt
CMD ["cat", "zerno.txt"]
```

```dockerfile
# obraz/stupeni.Dockerfile — the first stage takes the whole folder, the second only the result
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5 AS build
WORKDIR /src
COPY . .
RUN sed 's/^/Today: /' menu.txt >vitrina.txt

FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
COPY --from=build /src/vitrina.txt .
CMD ["cat", "vitrina.txt"]
```

```dockerfile
# obraz/sekret.Dockerfile — the warehouse key given to a single command
FROM busybox:1.38@sha256:850f8d5ddea5167d5818f023fbbf809d9dcffc9d3c844e597e26b27b401ab7d5
WORKDIR /app
RUN --mount=type=secret,id=sklad,required=true \
    test -s /run/secrets/sklad && echo "beans from the warehouse" >zerno.txt
CMD ["cat", "zerno.txt"]
```

And two scripts that look at the finished image:

```bash
#!/usr/bin/env bash
# sloi.sh — takes an image apart: the layers in target/sloi/1, 2, 3…, the metadata in opisanie.txt
set -euo pipefail

rm -rf target/arhiv target/sloi
mkdir -p target/arhiv target/sloi
docker save "$1" | tar -xf - -C target/arhiv                # an image is an archive

# The order of the layers is in manifest.json: "Layers":["blobs/sha256/…","blobs/sha256/…"]
layers=$(sed 's/.*"Layers":\[\([^]]*\)\].*/\1/; s/[",]/ /g' target/arhiv/manifest.json)
number=0
for layer in $layers; do
    number=$((number + 1))
    mkdir "target/sloi/$number"
    tar -xf "target/arhiv/$layer" -C "target/sloi/$number"  # and so is every layer
done

for blob in target/arhiv/blobs/sha256/*; do                 # whatever isn't a layer is metadata
    case "$layers" in
        *"${blob##*/}"*) ;;
        *) cat "$blob"; echo ;;
    esac
done >target/sloi/opisanie.txt

chmod -R u+rwX target/sloi                                  # the note file has no permissions at all
echo "layers: $number"
```

```bash
#!/usr/bin/env bash
# poisk.sh — looks for a secret in everything inside an image: bash poisk.sh <image> <secret file>
# The exit codes are the gate's: 0 is green, 1 is red, 2 is not checked.
set -uo pipefail

image=$1
not_checked() { echo "not checked · image $image — $1"; exit 2; }

secret=$(tr -d '\r' <"$2" | grep -v '^$') || not_checked "nothing to search for: $2 is empty or missing"
layers=$(bash sloi.sh "$image") || not_checked "couldn't be split into layers"

found=$(grep -rlaF -f <(printf '%s\n' "$secret") target/sloi)
code=$?
if [ -n "$found" ]; then
    echo "red · image $image — the secret is here:"
    sort <<<"$found"
    exit 1
fi
[ "$code" -eq 1 ] || not_checked "grep failed, code $code"
echo "green · image $image — no secret, $layers"
```

When you're done experimenting, clean up after yourself:

```bash
docker image rm lavka:1 lavka:2 lavka:3 lavka:5 lavka:arg lavka:build
```
