# The scan looked at yesterday's image: Docker cache and outdated packages

> "A Check You Can Trust" · Article 8 · 35 min read
>
> **Who it's for.** Your image scan is red even though you've updated the
> packages. For Parts 1–3, Docker and JDK 25 are enough. You'll need the
> `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge)
> at the end of Part 3 and for the rule in Part 4.
>
> **What's inside.** Why Docker puts an old package in a new image; three
> places where old things hide, and what fixes each one; a rule that won't let
> you pin a base image and forget about it.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why rebuild what hasn't changed

Every morning, the shop sends off a crate packed from a list: bread,
a lantern, oil from the warehouse. One day, the oil in the warehouse turned
out to have water in it, and the barrel was replaced. In the morning, the
helper opened the list, saw that not a letter in it had changed, and sent the
crate that had been packed the day before. At the gate, the guards opened it
and found water in the oil. The list was right, and the barrel in the
warehouse was good.

The list here is the `Dockerfile`, and the crate is the image. What opens it
is an **image scan**: a program reads which packages and libraries are inside
and compares their versions with a database of known vulnerabilities. If it
finds an old package that already has a fix, the answer is red.

With an image, it goes like this. The scan named a package and a version. The
developer opens the `Dockerfile`, and there, from day one, is a line that
updates all the system packages:

```dockerfile
# fragment: update the system packages
RUN apk upgrade --no-cache
```

`apk` installs and updates packages on Alpine, a small Linux that images are
often built on. The fix came out long ago. The developer builds the image
again, and the scan is red again, with the same version. It's easy to decide
at this point that the scan got it wrong, and to add the package to the
exceptions. But the scan read the image itself, and the package in there
really is old.

If all you need is an answer: build the image with `--no-cache`. If the
package was updated, the culprit is an old layer; that's Parts 1 and 2. If it
wasn't, it's the base image or a library; that's Part 3.

This article is about where the old package comes from. You won't have to look
for a real vulnerability: we'll set up a warehouse on your own computer, and
the package will be a file with a version number in it. Then we'll add the
`BaseByDigest` rule to the gate. For what an image, a container, a layer, and
a registry are, see
["Build your own staging environment"](https://hammerhall.io/en/ledger/articles/6-stand).
All the code is in "The full example", along with the `import` lines: the
short snippets leave them out.

---

## Part 1. Yesterday's layer

### A warehouse on your own computer

Take `sklad.sh`, `Dockerfile`, and `menu.txt` from "The full example". Put
them in the `vorota` folder, or, if you don't have the sandbox, in any other
one. The script puts two files in the warehouse:

```bash
echo "package $1" >target/sklad/paket.txt               # always the same name
echo "library $1" >"target/sklad/biblioteka-$1.txt"     # the version number is in the name
```

The names are different on purpose. You usually ask for system packages
without a number: "update everything to the latest." You ask for a Java
library by number, and the number is written in `pom.xml`. That decides what
a rebuild will fix and what it won't.

The files will be handed out by **`jwebserver`**, a small web server that
comes with the JDK. It's been there since version 18, so there's nothing to
install. It serves a single folder and prints every request, so you can see
whether Docker went to the warehouse. Open a second console window in the same
folder:

```bash
bash sklad.sh 1.0
jwebserver -b 0.0.0.0 -p 8765 -d "$PWD/target/sklad"
```

`-d` is the folder to serve, as a full path, and `-p` is the port. By default,
the server answers only its own computer, and on Linux the build can't reach
it; that's what `-b 0.0.0.0` is for. The price is that the folder is visible
to your network as well. When you're done, stop the server with Ctrl+C.

### The shop's Dockerfile

```dockerfile
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS sborka
RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt

FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS zapusk
RUN wget -qO /paket.txt http://sklad:8765/paket.txt
COPY --from=sborka /biblioteka.txt /biblioteka.txt
COPY menu.txt /menu.txt
CMD ["cat", "/etc/alpine-release", "/paket.txt", "/biblioteka.txt"]
```

This is an ordinary Dockerfile for Java, only small:

* the `sborka` stage, in real life, builds the jar and downloads libraries for
  it by the numbers in `pom.xml`;
* the `zapusk` stage will become the finished image. Its `wget` stands in for
  `apk upgrade`: it asks for whatever is in the warehouse now;
* `CMD` prints three versions: of Alpine itself, of the package, and of the
  library.

`FROM` names the **base image**, the image yours is built on top of. After the
`@` is its **digest**, a checksum of the image's contents. It works like
a seal on a crate: change the contents, and the seal changes, too. The tag
`3.25.0` travels: the publisher is free to hang it on a new image. You can't
move a digest like that. As long as it's written in `FROM`, every build has
the same base image. That's why people pin it.

### Build it twice

The output in this article was captured on Docker 29.9.3, on an x86_64
processor. The digest in the `Dockerfile` belongs to the official image. For
the output, the same base image was built from the same Alpine archives.

```bash
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
package 1.0
library 1.0
```

`--add-host` tells the build that the name `sklad` stands for your computer.
Two lines have appeared in the second window: Docker came for the package and
for the library.

Now the barrel in the warehouse has been replaced: version 1.1 is out.
Meanwhile, the shop has raised the price of a latte, and the image is being
built again because of that:

```bash
bash sklad.sh 1.1
echo "latte 270" >menu.txt
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
 => CACHED [zapusk 2/4] RUN wget -qO /paket.txt http://sklad:8765/paket.txt
 => CACHED [sborka 2/2] RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt
 => CACHED [zapusk 3/4] COPY --from=sborka /biblioteka.txt /biblioteka.txt
 => [zapusk 4/4] COPY menu.txt /menu.txt
…
3.25.0
package 1.0
library 1.0
```

The build output is shortened here. The image is new, and the price in it is
new. But the package is the old one, even though the warehouse already has
1.1. Not a single line was added in the second window: Docker didn't go to the
warehouse.

### What Docker compares

`CACHED` means the layer was taken from the **cache**, a stock of layers left
over from earlier builds. Before every line, Docker decides whether the old
layer will do, and what it compares depends on the line:

| line | what has to match |
|---|---|
| `FROM` | the digest of the base image |
| `COPY` | the contents of the files |
| `RUN` | the text of the command |

There's one more condition for every line: the layer underneath it has to be
the same as before. If one line doesn't match, that line runs again, and so
does everything on top of it.

Docker noticed the new price because `COPY` compares files. But with `RUN`, it
compares only the text. It doesn't know that the command goes to a warehouse,
or what's in there today. Docker's documentation warns about the same thing:
a command that installs a package will still have yesterday's result a week
from now.

Put the two together. The text of the `RUN` hasn't changed. Neither has the
layer underneath: the base image is pinned. So Docker will keep handing out
this layer for as long as it remembers it. The digest isn't to blame; it did
exactly what it was put there for.

⚠️ The line `apk upgrade --no-cache` won't be helped by its own `--no-cache`.
That's a setting of `apk` itself: don't take packages from its own cache on
disk. To Docker, it's just another ten characters of a command that hasn't
changed.

### When the layer was built

The cache is wherever the build ran. According to the documentation, GitHub's
runner is new for every job: there's nowhere for an old layer to come from,
unless you brought it there yourself with a cache setting. But a laptop, or
any machine that remembers earlier builds, will hand out the layer even
a month later. That's how you get an argument where both sides are right: from
the same commit, you got an image with the old package, and your colleague got
one with the new package.

`docker history` will show you how old a layer is:

```bash
docker history --format "table {{.CreatedSince}}\t{{.CreatedBy}}" lavka
```

```
CREATED         CREATED BY
2 seconds ago   CMD ["cat" "/etc/alpine-release" "/paket.txt…
2 seconds ago   COPY menu.txt /menu.txt # buildkit
3 minutes ago   COPY /biblioteka.txt /biblioteka.txt # build…
3 minutes ago   RUN /bin/sh -c wget -qO /paket.txt http://sk…
2 weeks ago     CMD ["/bin/sh"]
2 weeks ago     ADD alpine-minirootfs-3.25.0-x86_64.tar.gz /…
```

Read it from the bottom up. The base image was built two weeks ago, and its
lines came along with it. Above it is the package layer, and on top is the
change to the price. Here, three minutes passed between the builds; in real
life, it can be months.

⚠️ The date of an image is the date of its top line. It's today's after any
change to the code, and it says nothing about the packages. Look at the line
with your `RUN` in it.

---

## Part 2. Building it again

Next come four builds. Their output is almost identical, so watch a single
line: the version of the package.

### Everything at once: `--no-cache`

```bash
docker build --no-cache --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
package 1.1
library 1.0
```

The package is fresh. Docker ran every command again, and there are two more
requests in the second window. The next ordinary build will take the new layer
from the cache.

The price is time. In a real project, the `sborka` stage downloads the Maven
plugins and all the libraries, and now it does that on every build. And the
library is still 1.0, just as it was. The trip for it was wasted, and Part 3
explains why.

### One stage: `--no-cache-filter`

A rebuild updates only what's asked for without a number. Here, only one stage
asks that way, `zapusk`. So build just that one again:

```bash
bash sklad.sh 1.2
docker build --no-cache-filter zapusk --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
package 1.2
library 1.0
```

There's one request in the second window:

```
… "GET /paket.txt HTTP/1.1" 200 -
```

Docker took the stage with the libraries from the cache and lost nothing by
it: the number in the request is the same, and the same file would have come.
This is the middle ground between "everything old" and "download everything
again."

⚠️ Docker doesn't check the name of the stage. Get one letter wrong:

```bash
bash sklad.sh 1.3
docker build --no-cache-filter zapusc --add-host sklad=host-gateway -t lavka .
echo $?
docker run --rm lavka
```

```
0
3.25.0
package 1.2
library 1.0
```

There's 1.3 in the warehouse and 1.2 in the image. No error, no warning, exit
code 0: that's how Docker 29.9.3 behaves. The typo in the path in Article 2 at
least left an error in the log; this one goes through silently. So trust the
image, not the setting: ask the image for the version.

### Only the base image: `--pull`

In other people's instructions, `--pull` often goes together with
`--no-cache`. It tells Docker to go to the registry and find out whether the
publisher has moved the base image's tag to a newer image. It has no effect on
`RUN`. And when there's a digest in `FROM`, there's nothing to find out, since
one seal has one set of contents:

```bash
docker build --pull --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

The output has the same three lines; nothing has changed. `--pull` will bring
a fresh base image to someone who wrote `FROM alpine:3.25` without a digest.
Whether you should write it that way is in Part 4.

---

## Part 3. Where else old things come from

### An old layer is only one of the causes

We built the image without the cache, and two of the three lines still haven't
budged. The base image is still 3.25.0, though Alpine has released 3.25.1. The
library is 1.0, though the warehouse has 1.3. Build without the cache ten more
times, and it'll be the same. Both are asked for by number, and Docker
honestly brings what it was asked for.

So if the scan is still red after a build without the cache, the old thing has
a different cause.

### An old base image

Nobody installed some of the packages in the `Dockerfile`: they came inside
the base image. `apk` itself is one of those. Ask two base images which
version they have:

```bash
OLD=alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
NEW=alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
docker run --rm "$OLD" apk list -I apk-tools
docker run --rm "$NEW" apk list -I apk-tools
```

```
apk-tools-3.0.11-r0 x86_64 {apk-tools} (GPL-2.0-only) [installed]
apk-tools-3.0.12-r0 x86_64 {apk-tools} (GPL-2.0-only) [installed]
```

`apk list -I` lists what's installed. If the `Dockerfile` has no line that
updates the packages, they'll stay the way they were on the day you wrote down
the digest. You can add `RUN apk upgrade`, and that will help you out until
the publisher releases a base image with the fix. But along with a line like
that comes the first cause, yesterday's layer. A new digest is more reliable.
You can look it up without downloading the image:

```bash
docker buildx imagetools inspect alpine:3.25.1
```

You need the `Digest:` line at the beginning of the answer. Change the base
image in both `FROM` lines and build as usual, with the cache:

```bash
sed -i.bak "s/$OLD/$NEW/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.1
package 1.3
library 1.0
```

The package was updated along with the base image. The layer underneath the
`RUN` is a different one now, so the old cache no longer fit. That's why you
don't need a build without the cache after changing the base image.

### An old library in a jar

The third cause arrives together with your code. The gate itself has one: to
read YAML, it needs SnakeYAML (Article 2). Build the sandbox and look at
what's been put next to it:

```bash
mvn verify
ls target/lib
```

```
snakeyaml-2.7.jar
```

The number 2.7 came from `pom.xml`, or rather, from its parent. Tomorrow 2.8
will come out, and Maven will download 2.7 even on a clean machine, because
that's what it was asked for. Jars like this go into the image with a `COPY`
line. A scan looks inside them, too: when Maven builds a jar, it usually puts
the library's name and version inside. Other build tools don't always do that.

What fixes this is a new version in `pom.xml`, an ordinary change to the code.
In our model, the number in the file name takes the place of `pom.xml`:

```bash
sed -i.bak "s/biblioteka-1.0/biblioteka-1.3/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

Now all three lines are fresh, and the last one is "library 1.3."

### What fixes what

Each action is applied to an image where everything is old, while the
warehouse already has the new versions:

| what you did | package | base image | library |
|---|---|---|---|
| built with the cache | old | old | old |
| `--pull`, base image by digest | old | old | old |
| `--no-cache` or `--no-cache-filter zapusk` | **new** | old | old |
| a new digest in `FROM` | **new** | **new** | old |
| a new library number | old | old | **new** |

There's no row in the table where everything is new. So first find out what
exactly the scan has found:

1. It named a library from a jar: change `pom.xml`.
2. It named a system package. Ask the base image with `apk list -I`: if it has
   the same version, and nobody updates the packages in the `Dockerfile`, you
   need a new digest.
3. The `Dockerfile` does update the packages, and the version is old anyway:
   look in `docker history` to see when that layer was built.

---

## Part 4. Pin it and update it

### Why not drop the digest

If what's pinned gets old, maybe you shouldn't pin it? Write
`FROM alpine:3.25`, build with `--pull`, and the base image is always fresh.
The difference is in who changes it:

| | base image by tag | base image by digest |
|---|---|---|
| who decides it's time | the image's publisher | you, with your own pull request |
| can you see it in the git history | no | yes, as a separate commit |
| will an earlier commit build | maybe, but by now on a different base image | on the same one |
| when the fix arrives | by itself, with a `--pull` build | when somebody brings it |

For a sandbox you'll delete tomorrow, a tag is enough. For an image that goes
out to people, the second column matters more: the build broke in the morning,
and the history shows whether anyone changed the base image. You pay for it
with the last row: the fix won't arrive by itself.

🔑 Pinning and updating are two different jobs, and you need both. A pinned
base image that nobody updates gets old in silence.

### Who will bring the new one

An **update bot** can deliver base images and libraries. It compares the
numbers in the repository with what's been released, and opens a pull request
with the new one. GitHub has a bot like that of its own, Dependabot. There's
nothing to install; the file `.github/dependabot.yml` is enough:

```yaml
version: 2
updates:
  - package-ecosystem: docker      # FROM: the base image's tag and digest
    directory: /
    schedule:
      interval: weekly             # just an example, decide for yourself
  - package-ecosystem: maven       # pom.xml: libraries
    directory: /
    schedule:
      interval: weekly
```

According to Docker's documentation, the bot changes both the tag and the
digest in `FROM`. Its pull request goes through the same gate as any other.
The price is a few more pull requests a week that somebody has to read and
merge.

The bot won't see an old layer: nothing has changed in the repository, so
there's nothing to deliver. For that, you set up a scheduled build. In
a workflow, that's the `schedule` event: the job builds the `zapusk` stage
without the cache and hands the image to the scan, even if there hasn't been
a single commit all week.

⚠️ In a public repository where nothing has happened for 60 days, GitHub,
according to its documentation, turns the schedule off by itself. It'll go
quiet in exactly the place where nobody has thought about the image for a long
time.

### The `BaseByDigest` rule

You add a digest once, and you think of the bot only when the scan is already
red. Let the gate ask about it:

```java
public Verdict check(Request request) {
    List<String> files = files(request);                            // the whole branch, not just the delivery
    List<String> loose = new ArrayList<>();
    int seen = 0;
    for (String file : files.stream().filter(BaseByDigest::isDockerfile).toList()) {
        for (String base : bases(request.text(file))) {             // what the FROM lines say
            seen++;
            if (!base.matches(".+@sha256:[0-9a-f]{64}")) {
                loose.add(base + " (" + file + ")");
            }
        }
    }
    if (!loose.isEmpty()) {
        return Verdict.red("not pinned: " + String.join(", ", loose));
    }
    if (seen > 0 && !(files.contains(BOT) && botWatchesDocker(request.text(BOT)))) {
        return Verdict.red("nobody updates the base image: " + BOT + " has no docker");
    }
    return Verdict.green("base images checked: " + seen);
}
```

* `files` asks git for every file on the branch, not just the delivered ones
  (Article 3): a base image gets old precisely where nobody has touched the
  `Dockerfile` for half a year;
* `bases` takes the images from the `FROM` lines. It skips the name of an
  earlier stage, and `scratch`, the empty base image: those aren't delivered
  from any warehouse;
* `botWatchesDocker` parses the YAML with a library and looks for
  `package-ecosystem: docker`. You can't look for those words in the text of
  the file: a line that's been commented out looks just the same.

Take the remaining files from "The full example", put the original
`Dockerfile` back, build the gate with `mvn verify`, and ask it about a shop
where the base image is pinned but there's no bot:

```bash
bash lavka.sh
cp Dockerfile target/lavka/
git -C target/lavka add Dockerfile
git -C target/lavka commit -q -m "Shop image"
export PR_TITLE="Latte 270" PR_DESCRIPTION="Beans cost more now"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
red · no .env file — file with passwords: .env
green · no WIP mark
red · no conflict markers — leftover conflict marker: config/kassa.yml
red · base image pinned and updated — nobody updates the base image: .github/dependabot.yml has no docker
Result: red
```

If you have the rule from Article 6 in place, it'll go red as well: there's no
`.dockerignore` next to the `Dockerfile`. Take that file from there; both the
shop and the sandbox itself need it.

### What the rule won't see

The rule looks at files, not at the image. The digest may be a year old, and
the bot's pull requests may hang unmerged for weeks, and the answer will still
be green. It doesn't check the `directory` folder, either, or an image called
by a `COPY --from=…` line.

Only the scan knows how old the packages are. The rule sees to it that there's
someone to do the updating; the scan sees to it that the updating got done.
Turn off a red scan, and there'll be nobody left to remind you of what's old.

---

## Break it yourself

Start with the finished sandbox and the `Dockerfile` from "The full example".

**1. Change the tag and forget the digest.** This is the mistake people make
when they update a base image by hand:

```bash
sed -i.bak "s/3.25.0@/3.25.1@/" Dockerfile
docker build --add-host sklad=host-gateway -t lavka .
docker run --rm lavka
```

```
3.25.0
…
```

The `Dockerfile` says 3.25.1, and inside it's 3.25.0. The build went through
without a word, and `BaseByDigest` is green, too: the seal is in place. Docker
believes the digest, and the tag in front of it is a label for people.

**2. Look only at what was delivered.** In `check`, replace `files(request)`
with `request.changedFiles()` and run `mvn verify`. One of the five samples
will go red, "Dockerfile untouched, menu changed":

```
expected: Verdict[color=RED, reason=not pinned: alpine:3.25.0 (Dockerfile)]
 but was: Verdict[color=GREEN, reason=base images checked: 0]
```

The other four deliver the `Dockerfile` themselves and won't notice any
difference. Without the fifth sample, the rule would keep quiet in exactly the
place where the base image gets old.

**3. Look for the bot by its words.** Let `botWatchesDocker` return
`yaml.contains("package-ecosystem: docker")` instead of parsing the file. Only
the sample "docker commented out" will go red:

```
expected: Verdict[color=RED, reason=nobody updates the base image: .github/dependabot.yml has no docker]
 but was: Verdict[color=GREEN, reason=base images checked: 1]
```

The bot was turned off with a hash sign, but the words are still in the file.
A check that goes by words would give a green to a base image nobody updates.
Put everything back the way it was.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The `Dockerfile` has had `apk upgrade --no-cache` from day one, the fix is
   out, and the package in the image is old. Why?
2. Docker noticed the price of a latte but not the new package. What does it
   compare for `COPY`, and what for `RUN`?
3. The image was built today. Why does that say nothing about the packages,
   and where do you look to see how old they are?
4. What makes `--no-cache-filter` cheaper than `--no-cache`? What happens if
   you get the stage name wrong, and how can you notice?
5. What will `--pull` update if the base image is written by digest? And if
   it's by tag?
6. The image was built without the cache, and the scan is still red. Which two
   causes are left, and what fixes each of them?
7. Someone changed the digest in `FROM`, and the package was updated along
   with the base image. Why was an ordinary build enough?
8. Why does the rule need a `Dockerfile` the pull request didn't touch? What
   will it still not find out about the base image?

---

## What's next

A bot updates what you've pinned, and every update is a new pull request at
the gate. The gate will ask it the same questions as any other. What exactly
the bot has delivered is still for a person to read.

## Sources

* [Docker: Build cache invalidation](https://docs.docker.com/build/cache/invalidation/):
  what's compared for `RUN`, `COPY`, and `ADD`, and how to make a `RUN`
  execute again;
* [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/):
  what `--pull` and `--no-cache` do, what a digest costs you, and who updates
  it on GitHub;
* [docker buildx build](https://docs.docker.com/reference/cli/docker/buildx/build/):
  `--no-cache-filter` with several stages, and `--add-host` with
  `host-gateway`;
* [GitHub: Dependabot options reference](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference):
  every setting in `dependabot.yml`.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`. You need JDK 25, Maven, git, and a running Docker.

`pom.xml`, `check.yml`, `.gitignore`, `lavka.sh`, `Rule`, `Request`,
`Verdict`, `Git`, the earlier rules, and the tests `TestRepo` and `GateTest`
stay as they were in Article 2. The new files are `BaseByDigest`,
`Dockerfile`, `menu.txt`, `sklad.sh`, and `dependabot.yml`. A few lines have
changed in `Gate` and `ControlTest`.

```java
// src/main/java/example/vorota/BaseByDigest.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.yaml.snakeyaml.Yaml;

/** The base image is pinned by digest, and the repository says who will bring a new one. */
public class BaseByDigest implements Rule {

    private static final String BOT = ".github/dependabot.yml";

    @Override
    public String name() {
        return "base image pinned and updated";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = files(request);
        List<String> loose = new ArrayList<>();
        int seen = 0;
        for (String file : files.stream().filter(BaseByDigest::isDockerfile).toList()) {
            for (String base : bases(request.text(file))) {
                seen++;
                if (!base.matches(".+@sha256:[0-9a-f]{64}")) {
                    loose.add(base + " (" + file + ")");
                }
            }
        }
        if (!loose.isEmpty()) {
            return Verdict.red("not pinned: " + String.join(", ", loose));
        }
        if (seen > 0 && !(files.contains(BOT) && botWatchesDocker(request.text(BOT)))) {
            return Verdict.red("nobody updates the base image: " + BOT + " has no docker");
        }
        return Verdict.green("base images checked: " + seen);
    }

    /** Every file on the branch, not just delivered ones: a base image ages in an untouched Dockerfile. */
    private static List<String> files(Request request) {
        String output = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(output.split("\0")).toList();
    }

    private static boolean isDockerfile(String file) {
        String name = file.substring(file.lastIndexOf('/') + 1);
        return name.equals("Dockerfile") || name.startsWith("Dockerfile.") || name.endsWith(".Dockerfile");
    }

    /** What the FROM lines say. An earlier stage and scratch aren't images from a warehouse. */
    private static List<String> bases(String dockerfile) {
        Set<String> stages = new HashSet<>(Set.of("scratch"));
        List<String> bases = new ArrayList<>();
        for (String line : dockerfile.lines().toList()) {
            String[] words = line.strip().split("\\s+");
            if (!words[0].equalsIgnoreCase("FROM")) {
                continue;
            }
            int image = words[1].startsWith("--") ? 2 : 1;
            if (!stages.contains(words[image])) {
                bases.add(words[image]);
            }
            if (words.length > image + 2) {
                stages.add(words[image + 2]);
            }
        }
        return bases;
    }

    private static boolean botWatchesDocker(String yaml) {
        Map<String, Object> settings = new Yaml().load(yaml);
        return settings.get("updates") instanceof List<?> updates
                && updates.stream().anyMatch(update ->
                        update instanceof Map<?, ?> bot && "docker".equals(bot.get("package-ecosystem")));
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
            new BaseByDigest());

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

What's new in `ControlTest` is the constants `PINNED` and `BOT`, the last five
samples, and the `lastCommit` method:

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

    private static final String PINNED = "FROM alpine:3.25.0@sha256:" + "0".repeat(64) + " AS zapusk\n";
    private static final String BOT = "updates:\n  - package-ecosystem: docker\n";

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

            new Sample("base image pinned and updated", "digest and a bot",
                    lavka -> lavka.commit("Dockerfile", PINNED + "FROM zapusk\nFROM scratch\n")
                            .commit(".github/dependabot.yml", BOT).request("Image", ""),
                    Verdict.green("base images checked: 1")),
            new Sample("base image pinned and updated", "base image by tag",
                    lavka -> lavka.commit("Dockerfile", "FROM alpine:3.25.0\n")
                            .commit(".github/dependabot.yml", BOT).request("Image", ""),
                    Verdict.red("not pinned: alpine:3.25.0 (Dockerfile)")),
            new Sample("base image pinned and updated", "digest but no bot",
                    lavka -> lavka.commit("Dockerfile", PINNED).request("Image", ""),
                    Verdict.red("nobody updates the base image: .github/dependabot.yml has no docker")),
            new Sample("base image pinned and updated", "docker commented out",
                    lavka -> lavka.commit("Dockerfile", PINNED)
                            .commit(".github/dependabot.yml", BOT.replace("- ", "# - ")).request("Image", ""),
                    Verdict.red("nobody updates the base image: .github/dependabot.yml has no docker")),
            new Sample("base image pinned and updated", "Dockerfile untouched, menu changed",
                    lavka -> lastCommit(lavka.commit("Dockerfile", "FROM alpine:3.25.0\n")
                            .commit("menu.txt", "latte 270\n").request("Latte 270", "")),
                    Verdict.red("not pinned: alpine:3.25.0 (Dockerfile)")));

    /** A pull request made of the last commit only: the rest is already in main. */
    private static Request lastCommit(Request request) {
        return new Request(request.repo(), "work~1", "work", request.title(), request.description());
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

```yaml
# .github/dependabot.yml
version: 2
updates:
  - package-ecosystem: docker      # FROM: the base image's tag and digest
    directory: /
    schedule:
      interval: weekly             # just an example, decide for yourself
  - package-ecosystem: maven       # pom.xml: libraries
    directory: /
    schedule:
      interval: weekly
```

```dockerfile
# Dockerfile
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS sborka
RUN wget -qO /biblioteka.txt http://sklad:8765/biblioteka-1.0.txt

FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc AS zapusk
RUN wget -qO /paket.txt http://sklad:8765/paket.txt
COPY --from=sborka /biblioteka.txt /biblioteka.txt
COPY menu.txt /menu.txt
CMD ["cat", "/etc/alpine-release", "/paket.txt", "/biblioteka.txt"]
```

`menu.txt`:

```
latte 250
```

```bash
#!/usr/bin/env bash
# sklad.sh — puts a package and a library of the same version in the warehouse: bash sklad.sh 1.0
set -euo pipefail

mkdir -p target/sklad
echo "package $1" >target/sklad/paket.txt               # always the same name
echo "library $1" >"target/sklad/biblioteka-$1.txt"     # the version number is in the name

echo "In the warehouse: package $1, library $1"
```
