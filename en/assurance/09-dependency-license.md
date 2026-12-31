# The license nobody read: third-party code in a Maven build

> "Cargo and Keys" · Article 9 · 35 min read
>
> **Who it's for.** Someone has asked you for a list of licenses. There are
> three entries in your `pom.xml`, and nobody has ever read their terms. For
> Parts 1 and 2, JDK 25 and Maven are enough; for the rule in Part 3, you'll
> need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** Where a library states its license, and why you often
> can't see it there; a script that puts together a list for the whole build;
> a rule that won't let a library without permission through the gate.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why read someone else's terms

A customer sent an email: "Before we accept delivery, please send us a list of
the third-party libraries, with the license of each one." The developer opened
`pom.xml`, saw three dependencies, and promised an answer in five minutes.
Then the developer asked Maven what the build really takes:

```bash
mvn dependency:list
```

```
[INFO] The following files have been resolved:
[INFO]    org.yaml:snakeyaml:jar:2.7:compile…
[INFO]    org.junit.jupiter:junit-jupiter:jar:6.1.3:test…
[INFO]    org.junit.jupiter:junit-jupiter-api:jar:6.1.3:test…
…
[INFO]    net.bytebuddy:byte-buddy:jar:1.18.17:test…
```

That's twelve lines. This is the `vorota` sandbox, a small project that asks
only for SnakeYAML, JUnit, and AssertJ. Those three brought the other nine
libraries along; dependencies like that are called **transitive**. A service
with a web server and a database has dozens of them.

Each of the twelve has an author, and each author has their own terms. The
guards at the city gate look at what's being delivered. But there's also
a **waybill** on the cart: whose goods these are, how many, and on what terms
they were handed over. Without it, the cart may be let through, and a year
later the owner of the goods will turn up.

🔑 Downloaded doesn't mean allowed. Maven Central hands a file to anyone;
whether you may use it is up to the author. If the author wrote nothing,
there's no permission.

Here's the short answer to that email. The license is written in the library's
POM, and if there's nothing there, in its parent's. A ready-made plugin can
put together a list for the whole build:

```bash
mvn org.codehaus.mojo:license-maven-plugin:2.10.1:add-third-party
```

It will put the list in `target/generated-sources/license/THIRD-PARTY.txt`,
and for a single email, that's enough. But tomorrow someone will add
a library, the list will be out of date, and once again nobody will read the
new terms. So from here on, we'll put together a list like that ourselves,
keep it in git, and teach the gate to look at it.

Which licenses suit your project is up to whoever handles contracts. This
article is no substitute for them; it's about making sure the question gets
asked at all. The short snippets leave out the `import` lines; the complete
files are at the end. On Windows, run the commands in Git Bash.

---

## Part 1. Where the permission is written

### The licenses section of a POM

Along with every jar, Maven downloads its **POM**, a `pom.xml` just like
yours, only someone else's. Both are on your disk, in `~/.m2/repository`.
That's where the author says on what terms the code is released. If you don't
have the sandbox, put any library from your own list in the path:

```bash
m2=~/.m2/repository
grep -A 3 '<license>' $m2/org/yaml/snakeyaml/2.7/snakeyaml-2.7.pom
```

```
        <license>
            <name>Apache License, Version 2.0</name>
            <url>http://www.apache.org/licenses/LICENSE-2.0.txt</url>
            <distribution>repo</distribution>
```

`name` names the license, and `url` leads to the full text. The word `repo`
says that the file may be taken from a Maven repository; it has nothing to do
with the terms.

### If it's empty, look at the parent

For ByteBuddy, which AssertJ brought along, the same command won't find
anything. Count the lines in its POM, and then look in its parent's POM:

```bash
grep -c '<license>' $m2/net/bytebuddy/byte-buddy/1.18.17/byte-buddy-1.18.17.pom
grep -A 1 '<license>' $m2/net/bytebuddy/byte-buddy-parent/1.18.17/byte-buddy-parent-1.18.17.pom
```

```
0
        <license>
            <name>Apache License, Version 2.0</name>
```

There's nothing strange about this. A project made of several modules writes
what they share once, in the parent POM, and along with the versions, Maven
passes the license down to the children, too. There can be more than one
parent: for `slf4j-api` 2.0.20, you'll find the license only two steps up.

It happens a lot. The Maven cache used to capture the output in this article
held 3,408 POMs, and 1,360 of them had no license of their own.

### Nowhere at all

Sometimes it's empty all the way to the top. It's tempting to decide that no
terms means anything goes. It's the other way around. The rights to the code
belong to its author from the very start, and choosealicense.com explains: no
license generally means no permission to use the code, change it, or pass it
on. The fact that it's out in the open on GitHub changes nothing. GitHub's
terms let you view it and fork it, but not take it into your own project.

The same site names three ways out:

* ask the author to add a license: most often, they simply forgot;
* take a different library;
* make a separate agreement with the author, and for that you need a lawyer.

⚠️ "There's no license" and "the license wasn't read" are different answers.
If a file didn't download, or the program couldn't parse the XML, you don't
know anything about the terms yet. Write that down as "not stated," and you'll
start trading a good library for a worse one. In that case, the script in Part
2 stops.

### What you'll find written there

| in the POM | in short | where people trip up |
|---|---|---|
| MIT, Apache-2.0 | use it and sell it, but keep the license text and the authors' names | handed over the jar without the texts |
| GPL-3.0 | you can sell it, too, but you hand over the source along with the program, under the same license | put it in closed code that goes to a customer |
| BUSL-1.1 | the source is open, but production use may need separate permission | took "it's on GitHub" for "it's allowed" |

So the question "can we use GPL in a commercial project?" has no one-word
answer. The license doesn't forbid charging money. The question is whether
you're ready to hand over the source along with the program, and it's better
to ask it before the library gets into the build.

---

## Part 2. A waybill for the whole build

### One license, eighteen names

Reading `name` isn't enough; you still have to understand it. In that same
Maven cache, Apache 2.0 alone was written in eighteen different ways. Here are
five of them:

```
Apache-2.0
Apache License, Version 2.0
The Apache Software License, Version 2.0
AL 2.0
ASLv2
```

A person will recognize them all, but to a program, they're five different
strings. That's why there's **SPDX**, a shared list of licenses where each one
has a single short name: `Apache-2.0`, `EPL-2.0`, `MIT`. Maven's reference
advises putting exactly that in `name`, but nobody is going to rewrite the old
POMs. You'll have to map other people's names to the short ones yourself, with
a table.

⚠️ Don't guess. The Business Source License is often called BSL, but on the
SPDX list, the name `BSL-1.0` belongs to the Boost Software License,
a completely different one. The one you mean is listed there as `BUSL-1.1`.
And the name `Apache License` with no number doesn't say which version it is;
you have to look for the answer in `url`.

### Several licenses

`logback-parent` 1.6.8, the parent of the well-known Logback, has two lines in
that section: `EPL-2.0` and `LGPL-2.1-only`. You don't have to comply with
both at once. According to Maven's reference, when there are several licenses,
whoever takes the library chooses any one of them. So a single suitable one is
enough.

That's a convention about how to read a POM, and the author may not have known
about it. If you're in doubt, open the `LICENSE` file in the author's
repository: it usually says whether the licenses are a choice or each one
covers its own part of the code.

### The `nakladnaya.sh` script

Maven knows the list of libraries, and their POMs are already on your disk.
All that's left is to put the two together. Take `nakladnaya.sh` and
`Pom.java` from "The full example" and put them at the paths in their first
lines. The heart of the script is this:

```bash
mvn -q dependency:list -DoutputFile=target/spisok.txt     # including the ones other libraries brought in
java -Dstdout.encoding=UTF-8 "$here/src/main/java/example/vorota/Pom.java" "$store" target/spisok.txt |
    LC_ALL=C sort >target/postavki.txt
mv target/postavki.txt postavki.txt                       # we got here, so every POM was read
```

* `java` with the name of a `.java` file compiles it and runs it right away;
  you don't need a separate build;
* `$store` is the folder where Maven keeps what it has downloaded,
  `~/.m2/repository`;
* `sort` always puts the lines in the same order; otherwise, a reshuffle would
  end up in the diff;
* the list is written to `target` and moves into place on the last line. If
  something trips halfway, the previous `postavki.txt` is intact.

In `Pom.java`, going to the parent looks like this:

```java
if (!names.isEmpty()) {
    return names;                                          // stated in the POM itself
}
List<Element> parent = children(project, "parent");
if (parent.isEmpty()) {
    return List.of(NONE);                                  // reached the top, and nothing there either
}
return licenses(store, text(parent.getFirst(), "groupId"),
        text(parent.getFirst(), "artifactId"), text(parent.getFirst(), "version"));
```

The method calls itself with the parent's name until it finds the section or
runs out of parents. The XML is read by a parser from the JDK, not by
a regular expression: it won't take a commented-out `<license>` for a license.
Run it:

```bash
bash nakladnaya.sh
cat postavki.txt
```

```
Done: postavki.txt, lines: 12
net.bytebuddy:byte-buddy:1.18.17 = Apache License, Version 2.0
org.apiguardian:apiguardian-api:1.1.2 = The Apache License, Version 2.0
org.assertj:assertj-core:3.27.7 = Apache-2.0
…
org.junit.jupiter:junit-jupiter:6.1.3 = Eclipse Public License v2.0
…
org.yaml:snakeyaml:2.7 = Apache License, Version 2.0
```

ByteBuddy's license was found, even though its own POM has nothing there. If
a library has two licenses, it gets two lines. The names are written just as
their authors wrote them: the waybill repeats other people's words, and it's
the rule that will interpret them.

If you don't have the sandbox, give the script the folder of your own project:
`bash nakladnaya.sh ~/code/kassa`. The list will end up there, too.

In a project with several modules, the script reads only the root, so run it
for each module. And if all you need is the libraries that will go to the
customer, add the flag `-DincludeScope=runtime` to `dependency:list`: it takes
out the test ones.

---

## Part 3. A rule for the gate

### Why the waybill is in git

We could build the list on every pull request and check it right there,
without keeping a file. But a file in git has three advantages:

* the rule needs neither Maven nor the network: it reads text from the branch;
* you can see who delivered a library, when, and why: `git log postavki.txt`;
* a new license becomes a line in the diff, and the reviewer will read it.

So commit `postavki.txt` next to `pom.xml`.

### Two questions

The `KnownLicense` rule asks about two things. Are all the licenses on the
list? And is there a library in `pom.xml` that the waybill says nothing about?

```java
supplies.forEach((library, licenses) -> {
    if (licenses.stream().noneMatch(KnownLicense::allowed)) {       // out of several, one is enough
        found.add(library + " — " + String.join(", ", licenses));
    }
});
for (String dependency : Pom.of(request.text("pom.xml")).dependencies()) {
    if (supplies.keySet().stream().noneMatch(library -> library.startsWith(dependency + ":"))) {
        found.add(dependency + " — not on the waybill");
    }
}
```

`supplies` is a `Map`: each library and all of its licenses. `noneMatch` gives
the right answer when there are two licenses as well: only a library with not
one suitable license will go red.

The second question catches forgetfulness. Someone added a new dependency and
didn't rebuild the waybill, and the first question wouldn't even come up for
it.

### The names and the list

```java
/** A list for the example: just what the sandbox needs. Yours is up to whoever handles contracts. */
private static final Set<String> ALLOWED = Set.of("Apache-2.0", "EPL-2.0", "MIT");

/** What authors call the license → its short SPDX name. */
private static final Map<String, String> NAMES = Map.of(
        "Apache License, Version 2.0", "Apache-2.0",
        "The Apache License, Version 2.0", "Apache-2.0",
…
private static boolean allowed(String license) {
    return ALLOWED.contains(NAMES.getOrDefault(license, license));
}
```

If a name isn't in the table, the rule leaves it as it is and doesn't find it
on the list. So an unfamiliar spelling goes red even if the license is the
very same one. That's on purpose: a person will open the `url` once, read the
terms, and add a line to `NAMES`. The opposite mistake is a quiet one: the
wrong license passes for the right one, and you hear about it from the owner
of the code.

The list says what's allowed. A list of what's forbidden looks shorter, but it
will let through everything you forgot to put on it. And people are still
coming up with new licenses.

### The samples

The gate won't accept a rule without bad samples (Article 2). This one has
seven samples:

| what was delivered | answer |
|---|---|
| a license on the list, but under its full name | green |
| two licenses, only the second one on the list | green |
| a repository without `pom.xml` | green, and it says so |
| a license that's not on the list | red |
| a license that's not stated | red |
| a new library forgotten on the waybill | red |
| no waybill at all | not checked |

In the last row, the rule doesn't go red: it found out nothing about the
licenses. That stops the merge just the same, but the reason will be an honest
one.

Take the remaining files from "The full example" and build the gate:

```bash
mvn verify
```

---

## Part 4. A new version, different terms

### Akka: one version number

Someone read the license once, when choosing the library. But the terms belong
to a version, not to a name. On September 7, 2022, the authors of Akka,
a well-known library for concurrent programs, announced that they were
switching from Apache 2.0 to the Business Source License. Production use now
needs a commercial license. Companies with less than $25 million in annual
revenue were promised one for free. Three years after it comes out, each
version goes back to Apache 2.0.

In the POMs on Maven Central, it looks like nothing special. `akka-actor`
2.6.21 says `Apache-2.0`, and 2.7.0 says `BUSL-1.1`. The project builds with
either one, the tests won't see any difference, and in the pull request,
a single line of `pom.xml` will change.

### What the reviewer will see

With a waybill, there will be two lines. The `lavka-postavki.sh` script
creates a shop, that is, a small git repository, where a new version of an
invented library, `pochta`, has arrived on the `work` branch. Take a look for
yourself first:

```bash
bash lavka-postavki.sh
git -C target/lavka diff main work -- postavki.txt
```

```
…
 org.example:pismo:1.1 = MIT
-org.example:pochta:2.6 = Apache-2.0
+org.example:pochta:2.7 = BUSL-1.1
```

And now ask the gate:

```bash
export PR_TITLE="pochta 2.7" PR_DESCRIPTION="Emails go out faster"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
green · no .env file — files checked: 2
green · no WIP mark
green · no conflict markers — settings files checked: 0
red · licenses on the list — to fix: 1
  org.example:pochta:2.7 — BUSL-1.1
Result: red
```

This red doesn't say "you can't." It says "read it and decide": stay on the
old version, buy a license, look for a replacement. If you decide to take it,
add the license to `ALLOWED`, and the decision will have an author and a date.

⚠️ The author of the pull request can add it, too, and the gate will turn
green on the spot. So a change to the list must be reviewed by whoever is
responsible for contracts.

### Who brought it along

Most often, the library that goes red won't be in `pom.xml` at all: another
one brought it along. The dependency tree will tell you which one. Ask about
ByteBuddy, and read from the bottom up:

```bash
mvn dependency:tree -Dincludes=net.bytebuddy
```

```
…
[INFO] example:vorota:jar:0.0.1-SNAPSHOT
[INFO] \- org.assertj:assertj-core:jar:3.27.7:test
[INFO]    \- net.bytebuddy:byte-buddy:jar:1.18.17:test
```

After that, you choose. You can take a version of AssertJ that gets by without
it, or a different library instead of AssertJ. Or you can cross out ByteBuddy
alone, with an `<exclusions>` section in the dependency that brought it along.

⚠️ The project will build even without the library you crossed out; it will
fail only where that library is needed, and by then the program will be
running. So `<exclusions>` go in together with a test that takes that path.

### Is the waybill fresh?

There's still a hole. An update bot changes a version in `pom.xml` and doesn't
touch the waybill: it doesn't know there is one. The library's name is on it,
the rule is satisfied, and the line describes the previous version. The same
thing happens with a library that another one brought along: it isn't in
`pom.xml`, so the rule won't notice it's missing.

One step fixes this. Build the waybill again and compare it with the one in
git:

```yaml
# fragment: a new step in check.yml, right after the gate is built
      - name: Compare the waybill
        run: bash nakladnaya.sh && git diff --exit-code postavki.txt
```

`--exit-code` asks `git diff` to exit with code 1 if there's a difference. Try
it on your own machine. Commit the sandbox; if it isn't a repository yet,
start with `git init -b main`. Then make the waybill old and run the same
thing the step will run:

```bash
sed -i.bak 's/snakeyaml:2.7/snakeyaml:2.6/' postavki.txt
git commit -q -m "Old waybill" postavki.txt
bash nakladnaya.sh && git diff --exit-code postavki.txt; echo $?
```

```
Done: postavki.txt, lines: 12
…
-org.yaml:snakeyaml:2.6 = Apache License, Version 2.0
+org.yaml:snakeyaml:2.7 = Apache License, Version 2.0
1
```

The step also catches changes made by hand: write in a permission for
yourself, and the rebuild will erase it.

⚠️ If a file isn't in git, `git diff` says nothing about it and exits with
zero. Forget to commit the waybill, and the step is green. That's why you need
both: the step makes sure the waybill is fresh, and the rule makes sure there
is one.

If you've added the rule from Article 4, the new step needs a row in the
permissions table:
`new Need("Compare the waybill", Map.of(), "Maven doesn't ask GitHub")`.

### What it costs

Every library update now drags the waybill along with it. The bot's pull
request will go red, and someone has to run the script on its branch and
commit the file. If pull requests like that arrive every day, people will get
tired of it, and it's better to build the file in a separate job.

What the rule won't see at all:

* **the author's mistake.** The POM says one thing, and the `LICENSE` file
  says another. The rule believes the POM;
* **what isn't on Maven's list.** Someone copied a third-party class straight
  into `src` and erased the line about the license at the top. To the waybill,
  that's your code;
* **whether the terms are being met.** MIT asks you to include its text, and
  the gate doesn't know whether you did.

💡 If you aren't writing a gate of your own, GitHub has an action,
`dependency-review-action`. Its `allow-licenses` setting lists the allowed
licenses, under the same SPDX names.

---

## Break it yourself

Start with the finished sandbox: `mvn verify` is green, and the waybill is
fresh.

**1. Compare the names letter for letter.** In `allowed`, leave only
`ALLOWED.contains(license)` and run `mvn verify`. The sample "license on the
list, but under its full name" will go red:

```
expected:
  Verdict[color=GREEN, reason=libraries on the waybill: 1]
 but was:
  Verdict[color=RED, reason=to fix: 1
    org.example:pochta:2.6 — Eclipse Public License v2.0]
```

The license is allowed, but the gate didn't recognize it. On the real waybill,
eleven lines out of twelve would go red, and within a week, someone would turn
a rule like that off.

**2. Don't go to the parent.** In `Pom.java`, replace `parent.isEmpty()` with
`true`, build the waybill, and see what has changed:

```bash
bash nakladnaya.sh
grep 'not stated' postavki.txt
```

```
Done: postavki.txt, lines: 12
net.bytebuddy:byte-buddy:1.18.17 = not stated
```

The library does have permission, and the waybill has lost it. `mvn verify`
stays green: the samples get a ready-made waybill and don't know how it was
built. It's the "Compare the waybill" step that will notice the mistake,
because the earlier line is still in git. But if the script was broken from
day one, there's nothing to compare with, and your only hope is whoever reads
`postavki.txt` with their own eyes.

**3. Put "not stated" on the list.** The temptation is understandable: you
need the library today, and the author isn't answering. Add a fourth string to
`ALLOWED`, `"not stated"`, and run `mvn verify`:

```
expected:
  Verdict[color=RED, reason=to fix: 1
    org.example:pismo:1.1 — not stated]
 but was:
  Verdict[color=GREEN, reason=libraries on the waybill: 2]
```

The sample "license not stated" wouldn't let you open the gate to everyone who
kept quiet. If you need one library, make a decision about that library, not
about silence in general.

After each break, put everything back the way it was and build the waybill
again.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. There are three dependencies in `pom.xml` and twelve lines on the waybill.
   Where did the rest come from?
2. A library is on Maven Central, but neither it nor its parent has a license.
   Can you take it? What are the ways out?
3. Why can't "not stated" and "wasn't read" be written down as the same thing?
4. A library has two licenses, and the second one suits you. What will the
   rule answer, and why?
5. What happens if the list names the forbidden licenses instead of the
   allowed ones?
6. A bot moved a library to a new version and didn't touch the waybill. What
   will the rule say, and what will the "Compare the waybill" step say?
7. Why isn't the `git diff` step enough on its own?
8. The previous version was under Apache 2.0. What's the danger in deciding
   that the new one is, too?

---

## What's next

The third-party cargo now has a waybill. Next come the keys to the warehouses:
why a secret scanner recognizes a key in settings and doesn't see it in
a README, and how to make a key of your own that gets recognized everywhere.

## Sources

* [Maven: POM Reference](https://maven.apache.org/pom.html): the `licenses`
  section, and what a child gets from its parent;
* [Maven Model](https://maven.apache.org/ref/current/maven-model/maven.html):
  how to read several licenses at once;
* [SPDX License List](https://spdx.org/licenses/): the short names and the
  full texts;
* [Choose a License: No License](https://choosealicense.com/no-permission/):
  what having no license means, and what to do about it;
* [Choose a License: Licenses](https://choosealicense.com/licenses/): what
  MIT, Apache 2.0, and GPL allow and what they require;
* [Why We Are Changing the License for Akka](https://akka.io/blog/why-we-are-changing-the-license-for-akka):
  how the author explains the change of license.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

The new files are `Pom`, `KnownLicense`, `nakladnaya.sh`, and
`lavka-postavki.sh`. The script will build the waybill, `postavki.txt`.
Everything else, except `Gate` and `ControlTest`, stays as it was after
Article 2.

`Pom` reads POMs, other people's and your own, and prints the waybill when
it's run on its own:

```java
// src/main/java/example/vorota/Pom.java
package example.vorota;

import java.io.IOException;
import java.io.StringReader;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;

import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.xml.sax.InputSource;
import org.xml.sax.SAXException;

/** A POM file: licenses and dependencies. Run on its own, it prints the waybill. */
public class Pom {

    static final String NONE = "not stated";

    private final Element project;

    private Pom(InputSource source) {
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            project = factory.newDocumentBuilder().parse(source).getDocumentElement();
        } catch (ParserConfigurationException | SAXException | IOException e) {
            throw new IllegalStateException("POM not read: " + e.getMessage(), e);
        }
    }

    static Pom of(String text) {
        return new Pom(new InputSource(new StringReader(text)));
    }

    /** The dependencies the project named itself: group and name, separated by a colon. */
    List<String> dependencies() {
        return children(project, "dependencies").stream()
                .flatMap(list -> children(list, "dependency").stream())
                .map(dependency -> text(dependency, "groupId") + ":" + text(dependency, "artifactId"))
                .toList();
    }

    /** A library's licenses. With no section of its own, its parent answers, and so on to the very top. */
    static List<String> licenses(Path store, String group, String artifact, String version) {
        Path file = store.resolve(group.replace('.', '/')).resolve(artifact).resolve(version)
                .resolve(artifact + "-" + version + ".pom");
        if (!Files.exists(file)) {
            throw new IllegalStateException("no such file: " + file);
        }
        Element project = new Pom(new InputSource(file.toUri().toString())).project;
        List<String> names = children(project, "licenses").stream()
                .flatMap(list -> children(list, "license").stream())
                .map(license -> text(license, "name"))
                .toList();
        if (!names.isEmpty()) {
            return names;
        }
        List<Element> parent = children(project, "parent");
        if (parent.isEmpty()) {
            return List.of(NONE);
        }
        return licenses(store, text(parent.getFirst(), "groupId"),
                text(parent.getFirst(), "artifactId"), text(parent.getFirst(), "version"));
    }

    private static List<Element> children(Element parent, String name) {
        List<Element> found = new ArrayList<>();
        for (Node node = parent.getFirstChild(); node != null; node = node.getNextSibling()) {
            if (node instanceof Element element && element.getTagName().equals(name)) {
                found.add(element);
            }
        }
        return found;
    }

    private static String text(Element parent, String name) {
        List<Element> found = children(parent, name);
        return found.isEmpty() ? "" : found.getFirst().getTextContent().strip().replaceAll("\\s+", " ");
    }

    /** Arguments: Maven's warehouse on this machine and the list of libraries from dependency:list. */
    public static void main(String[] args) throws IOException {
        for (String line : Files.readAllLines(Path.of(args[1]))) {
            String[] part = line.strip().split(" ")[0].split(":");     // group:name:jar:version:scope
            if (part.length < 5) {
                continue;                                              // the list's header and blank lines
            }
            String version = part[part.length - 2];
            for (String license : licenses(Path.of(args[0]), part[0], part[1], version)) {
                System.out.println(part[0] + ":" + part[1] + ":" + version + " = " + license);
            }
        }
    }
}
```

```java
// src/main/java/example/vorota/KnownLicense.java
package example.vorota;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.stream.Collectors;

/** We take third-party code when we know the terms: licenses on the list, nobody left off the waybill. */
public class KnownLicense implements Rule {

    static final String LIST = "postavki.txt";

    /** A list for the example: just what the sandbox needs. Yours is up to whoever handles contracts. */
    private static final Set<String> ALLOWED = Set.of("Apache-2.0", "EPL-2.0", "MIT");

    /** What authors call the license → its short SPDX name. */
    private static final Map<String, String> NAMES = Map.of(
            "Apache License, Version 2.0", "Apache-2.0",
            "The Apache License, Version 2.0", "Apache-2.0",
            "The Apache Software License, Version 2.0", "Apache-2.0",
            "AL 2.0", "Apache-2.0",
            "Eclipse Public License v2.0", "EPL-2.0",
            "MIT License", "MIT");

    @Override
    public String name() {
        return "licenses on the list";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = List.of(
                Git.run(request.repo(), "ls-tree", "-z", "--name-only", request.head()).split("\0"));
        if (!files.contains("pom.xml")) {
            return Verdict.green("no pom.xml in the repository");
        }
        if (!files.contains(LIST)) {
            return Verdict.notChecked("no waybill " + LIST + ", nakladnaya.sh builds it");
        }
        Map<String, List<String>> supplies = supplies(request.text(LIST));
        List<String> found = new ArrayList<>();
        supplies.forEach((library, licenses) -> {
            if (licenses.stream().noneMatch(KnownLicense::allowed)) {       // out of several, one is enough
                found.add(library + " — " + String.join(", ", licenses));
            }
        });
        for (String dependency : Pom.of(request.text("pom.xml")).dependencies()) {
            if (supplies.keySet().stream().noneMatch(library -> library.startsWith(dependency + ":"))) {
                found.add(dependency + " — not on the waybill");
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("libraries on the waybill: " + supplies.size());
        }
        return Verdict.red("to fix: " + found.size() + "\n  " + String.join("\n  ", found));
    }

    private static boolean allowed(String license) {
        return ALLOWED.contains(NAMES.getOrDefault(license, license));
    }

    /** The waybill: library → its licenses. */
    private static Map<String, List<String>> supplies(String text) {
        return text.lines()
                .map(line -> line.split(" = ", 2))
                .collect(Collectors.groupingBy(part -> part[0], TreeMap::new,
                        Collectors.mapping(part -> part[1], Collectors.toList())));
    }
}
```

```bash
#!/usr/bin/env bash
# nakladnaya.sh — builds postavki.txt: which libraries the build takes, and the license of each
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
store=${M2_REPO:-$HOME/.m2/repository}                    # where Maven puts everything it downloads
cd "${1:-$here}"                                          # the project folder; with no argument, this one

mvn -q dependency:list -DoutputFile=target/spisok.txt     # including the ones other libraries brought in
java -Dstdout.encoding=UTF-8 "$here/src/main/java/example/vorota/Pom.java" "$store" target/spisok.txt |
    LC_ALL=C sort >target/postavki.txt
mv target/postavki.txt postavki.txt                       # we got here, so every POM was read

echo "Done: postavki.txt, lines: $(grep -c '' postavki.txt)"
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
            new KnownLicense());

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

The shop where a new version with a different license has arrived on the
`work` branch:

```bash
#!/usr/bin/env bash
# lavka-postavki.sh — builds target/lavka: a waybill on main, a new version of the pochta library on work
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

pochta() {                                                # version, license: pom.xml and its waybill
    cat >pom.xml <<XML
<project>
    <dependencies>
        <dependency>
            <groupId>org.example</groupId>
            <artifactId>pochta</artifactId>
            <version>$1</version>
        </dependency>
    </dependencies>
</project>
XML
    printf '%s\n' "org.example:pismo:1.1 = MIT" "org.example:pochta:$1 = $2" >postavki.txt
}

pochta 2.6 Apache-2.0
git add pom.xml postavki.txt
git commit -q -m "Emails to guests"

git switch -q -c work
pochta 2.7 BUSL-1.1
git commit -q -a -m "pochta 2.7"

echo "Done: target/lavka, branches main and work"
```

In `ControlTest`, there are seven new samples and what they're put together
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

    private static final String PROJECT = """
            <project>
                <dependencies>
                    <dependency><groupId>org.example</groupId><artifactId>pochta</artifactId></dependency>
                </dependencies>
            </project>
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

            new Sample("licenses on the list", "license on the list, but under its full name",
                    supplies("org.example:pochta:2.6 = Eclipse Public License v2.0\n"),
                    Verdict.green("libraries on the waybill: 1")),
            new Sample("licenses on the list", "two licenses, only the second one on the list",
                    supplies("org.example:pochta:2.6 = GPL-3.0-only\norg.example:pochta:2.6 = MIT\n"),
                    Verdict.green("libraries on the waybill: 1")),
            new Sample("licenses on the list", "repository without pom.xml",
                    lavka -> lavka.commit("menu.txt", "latte 270\n").request("Latte 270", ""),
                    Verdict.green("no pom.xml in the repository")),
            new Sample("licenses on the list", "license not on the list",
                    supplies("org.example:pochta:2.7 = BUSL-1.1\n"),
                    Verdict.red("to fix: 1\n  org.example:pochta:2.7 — BUSL-1.1")),
            new Sample("licenses on the list", "license not stated",
                    supplies("org.example:pismo:1.1 = not stated\norg.example:pochta:2.6 = MIT\n"),
                    Verdict.red("to fix: 1\n  org.example:pismo:1.1 — not stated")),
            new Sample("licenses on the list", "new library forgotten on the waybill",
                    supplies("org.example:pismo:1.1 = MIT\n"),
                    Verdict.red("to fix: 1\n  org.example:pochta — not on the waybill")),
            new Sample("licenses on the list", "no waybill at all",
                    lavka -> lavka.commit("pom.xml", PROJECT).request("Emails to guests", ""),
                    Verdict.notChecked("no waybill postavki.txt, nakladnaya.sh builds it")));

    /** A pull request with the pochta library and this waybill. */
    private static Function<TestRepo, Request> supplies(String list) {
        return lavka -> lavka.commit("pom.xml", PROJECT).commit(KnownLicense.LIST, list)
                .request("Emails to guests", "");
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
