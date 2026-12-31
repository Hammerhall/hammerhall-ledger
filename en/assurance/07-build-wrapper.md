# Where your Maven came from: `mvnw`, a checksum, and a mirror

> "A Check You Can Trust" · Article 7 · 40 min read
>
> **Who it's for.** Your project is built with `./mvnw`, and nobody reads the
> wrapper file in review. Any Maven project will do for Parts 1 and 2; for the
> rule in Part 4, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
>
> **What's inside.** What `./mvnw` does before the first line of your code;
> why a swapped archive leaves the build green, and what stops it; where to
> get a checksum you can trust, and a rule that won't let it get lost. If the
> error `Failed to validate Maven distribution SHA-256` brought you here, go
> to "The refusal" in Part 2.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why look at the wrapper

A building crew is putting up a house in the city. Every morning it sends
a courier for tools, and where to go is written on a note by the door. One
day, someone changed the address on the note. The house went up just as
before, only now the tools were coming from strangers, and it took a week for
anyone to notice.

In a Java project, that note is the file
`.mvn/wrapper/maven-wrapper.properties`. A pull request comes in, "Update
Maven," and a single line has changed in it:

```diff
-distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.9.16/apache-maven-3.9.16-bin.zip
+distributionUrl=https://repo.maven.example/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
```

The reviewer sees the new version and clicks "Approve." It's easy to miss that
the server changed along with the version: the real line is twice as long, and
the middle is cut out here. And the very next build will download a program
from there and run it. Here's what `./mvnw verify; echo $?` will print if
what's behind the name Maven is a one-line script:

```
This is not Maven. I was asked to: verify
0
```

The zero is the exit code. The project hasn't been built, not a single test
has run, and the step on GitHub is green.

This script is harmless, and it says what it is. In its place, there could
have been a real Maven with something extra inside. It would have built the
project properly, and while it was at it, it would have read the code and
every password the build was given. It could also have added something of its
own to the `.jar` that later goes to the server. There'd be nothing in the
log.

How `mvnw` downloads the right Maven by itself is covered in
["What to know before Spring"](https://hammerhall.io/en/ledger/articles/0-before-spring),
and in
["Build your own staging environment"](https://hammerhall.io/en/ledger/articles/6-stand)
it already builds an image. The question here is a different one: is that the
right file, and who handed it over?

The sandbox gets the wrapper itself, a `zerkalo.sh` script with a harmless
fake, and the `MavenWithSum` rule. The short snippets leave out the `import`
lines; the complete files are in "The full example" at the end of the article.
On Windows, run the commands in Git Bash.

---

## Part 1. What `./mvnw` does before your code

### Three files

A **wrapper** (Maven Wrapper) is a script that fetches the right version of
Maven and hands your command to it. Add it to the sandbox:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3
```

`-N` means this project only, without nested modules. People usually write the
shorter `mvn wrapper:wrapper`, and then Maven takes the latest version of the
wrapper. Here the version is spelled out so that you get the same files: all
the output in this article was captured with 3.3.4. In December 2026, 3.4.0
came out; Part 3 covers how it differs. As for 3.10.3, it's the latest Maven
release as of December 27, 2026.

Three files will appear: `mvnw` for Linux, macOS, and Git Bash, `mvnw.cmd` for
Windows, and a settings file. It has three lines in it:

```
wrapperVersion=3.3.4
distributionType=only-script
distributionUrl=https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
```

The first one says which version the wrapper itself is, the second what type
it is; types are discussed in Part 3. The third is the address of the archive
with Maven. It points to **Maven Central**, the shared warehouse of libraries
where Maven gets everything else, too.

### The first run

`mvnw` is an ordinary script of about three hundred lines; you can open it and
read it. Here's what it does:

1. reads the address from the settings file;
2. works out from the address which folder this Maven belongs in, by default
   inside `~/.m2/wrapper/dists`;
3. if the folder is already there, runs Maven from it right away, and that's
   all;
4. if it isn't, downloads the archive to a temporary place, unpacks it, and
   moves it to that folder. If the file has a checksum in it, `mvnw` compares
   it first; that's Part 2;
5. runs `bin/mvn` from there and passes on whatever you typed: `verify`, `-B`,
   `test`.

`mvnw` doesn't say a word about the download: it calls both `wget` and `curl`
with the "quiet" flag. On GitHub's runner (Article 1), the machine is new
every time, and if the folder with Maven isn't cached, every run there is
a first run.

To see this with your own eyes, you need a server that will hand over
something else instead of Maven.

### A mirror with a fake

A **mirror** is a server that keeps copies of files from Central. Companies
set one up so that builds don't go outside every time. The wrapper knows about
mirrors: put a mirror's address in the `MVNW_REPOURL` variable, and `mvnw`
will use it in place of the beginning of the address in the file.

The `zerkalo.sh` script from "The full example" builds a mirror like that in
the `target/zerkalo` folder. The archive is there under the same path and the
same name as on Central, only inside, in place of Maven, there's a `bin/mvn`
script with a single `echo` command. The folder will be served by
`jwebserver`, a small web server that comes with the JDK. In a separate
window:

```bash
bash zerkalo.sh
jwebserver -p 8099 -d "$PWD/target/zerkalo"
```

And in the first one, the build:

```bash
export MAVEN_USER_HOME="$PWD/target/m2"                      # where to put Maven; the default is ~/.m2
MVNW_REPOURL=http://localhost:8099 ./mvnw verify; echo $?    # download from the mirror, not from Central
```

```
This is not Maven. I was asked to: verify
0
```

Without the first line, the fake would have stayed in your `~/.m2`. It's
harmless, but there's no reason to have to hunt for it there later.

Nobody touched the settings file; it still says Central. All it took was
a different server answering. Ask `mvnw` to tell you what it was doing:

```bash
rm -rf target/m2
MVNW_VERBOSE=true MVNW_REPOURL=http://localhost:8099 ./mvnw verify
```

```
Couldn't find MAVEN_HOME, downloading and installing it ...
Downloading from: http://localhost:8099/org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
…
Found extracted Maven distribution directory: apache-maven-3.10.3
This is not Maven. I was asked to: verify
```

It downloaded the archive, unpacked it, found `bin/mvn` inside, and ran it. It
checked exactly one thing: that there is a file with that name.

### Three questions for a download

There are three questions to ask about any program a build takes from the
network:

| question | what answers it in the wrapper | what happens without an answer |
|---|---|---|
| which version | the address in `distributionUrl` | everyone has a different Maven |
| is it the right file | the checksum in `distributionSha256Sum` | nobody will notice a swap |
| who handed it over | the server in that same address | the archive can come from anywhere |

The command that added the wrapper answered the first one. It didn't write
a line with a checksum, and it didn't warn you about that. The third answer is
in the file, but nobody checks it, and `MVNW_REPOURL` can even change it.

---

## Part 2. The checksum

### What a checksum is

A **checksum** is a number computed from all the bytes of a file. The wrapper
uses SHA-256, which is 64 hexadecimal characters no matter how long the file
is. Change one byte, and the checksum is different:

```bash
printf 'Maven' | sha256sum
printf 'Mavem' | sha256sum
```

```
966cc52a273f3003b8e5137b6894f8e1ed8930c7c2ea764600dfc0806e1c3269  -
187b24c6f18288392a5c347e3fc4de4699e13f8ceab3fee2bcfb2a33ed9e50ac  -
```

Nobody knows how to come up with another file that has the same SHA-256
checksum. So 64 characters in the repository are enough to recognize the
archive, whoever hands it over.

### Not from the same server

The shortest way to a checksum is to take it from right next to the archive:
on many servers, `x.zip` has an `x.zip.sha512` beside it. Let's check our
mirror that way:

```bash
zip=apache-maven-3.10.3-bin.zip
place=http://localhost:8099/org/apache/maven/apache-maven/3.10.3
curl -fsS "$place/$zip" -o "target/$zip"
echo "$(curl -fsS "$place/$zip.sha512")  target/$zip" | sha512sum -c
```

```
target/apache-maven-3.10.3-bin.zip: OK
```

The archive is a fake, and the answer is `OK`. The mirror computed the
checksum from its own fake. Whoever can swap the archive can also swap the
file next to it. A checksum like that catches an interrupted download, and
nothing more.

🔑 A checksum is worth something only if it came by a different road than the
file.

### Where to get it

Maven does have a second road. We take the archive from Central and the
checksum from Apache's site: the developers publish it there along with the
release, and there's a link on Maven's download page.

```bash
central=https://repo.maven.apache.org/maven2/org/apache/maven/apache-maven
apache=https://archive.apache.org/dist/maven/maven-3
curl -fsSL $central/3.10.3/apache-maven-3.10.3-bin.zip -o target/maven.zip
curl -fsSL $apache/3.10.3/binaries/apache-maven-3.10.3-bin.zip.sha512; echo
sha512sum target/maven.zip                      # compare with the line above: they must match
sha256sum target/maven.zip                      # they match? this is the checksum the wrapper needs
```

We compute it twice because the site has a SHA-512 checksum, and wrapper 3.3.4
understands only SHA-256. If the first two lines don't match, stop: it's the
wrong archive, so don't record its checksum. If you do, the wrapper will
faithfully guard a fake. There's no output under these commands: you have to
compare the lines yourself, and this isn't a place to rely on someone else's
output.

On macOS, write `shasum -a 256` and `shasum -a 512` instead of `sha256sum` and
`sha512sum`, in `zerkalo.sh` as well.

To fool both roads, someone would have to swap the archive on Central and the
checksum on Apache's site, and do both at the same time.

💡 A checksum still won't tell you who built the release, and Apache says so
outright. A signature answers that question, but that's a separate
conversation.

Now record the checksum. The command is the same as in Part 1, with one more
flag:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3 \
    -DdistributionSha256Sum=…                   # 64 characters from the last line
```

A fourth line will appear in the settings file, `distributionSha256Sum`. From
this minute on, the checksum lives in the repository: it has an author,
a commit, and a review. It can't be changed quietly from the server's side.

### The refusal

The mirror is still running, and the fake is in `target/m2`. Empty the folder
and run the same build:

```bash
rm -rf target/m2
MVNW_REPOURL=http://localhost:8099 ./mvnw verify; echo $?
```

```
Error: Failed to validate Maven distribution SHA-256, your Maven distribution might be compromised.
If you updated your Maven version, you need to update the specified distributionSha256Sum property.
1
```

The archive was downloaded, the checksum didn't match, and it never got as far
as unpacking. The strangers' program didn't run at all.

⚠️ The checksum is compared only on download. If the folder with Maven is
already in place, `mvnw` runs it right away; that's step 3 from Part 1. So
a line with a checksum won't cure a machine the fake reached earlier. That's
also where a common puzzle comes from: the build is red on the runner and
green for the author. The runner is right, because it downloaded everything
from scratch. Once you've added a checksum, delete `~/.m2/wrapper/dists` on
your own machine, and Maven will be downloaded once more.

It's worth seeing the refusal in a real project, too, and you don't need
a mirror for that. Change one digit in the checksum and run the wrapper with
an empty folder: `MAVEN_USER_HOME=$(mktemp -d) ./mvnw -v`. If there's no
refusal, nobody is comparing the checksum, no matter how many characters there
are in the file. Then put the digit back.

⚠️ This also exposes a trap you can't see by looking. `mvnw` 3.3.4 reads the
settings file line by line and skips the last line if there's no newline after
it. And the checksum happens to be the last one. The file looks right, nothing
is compared, and the fake runs. In a diff, a file like that is given away by
the note `\ No newline at end of file`.

It also happens the other way around: the checksum is right, and you get
a refusal anyway. If a machine has no `unzip`, as in a slimmed-down Docker
image, `mvnw` 3.3.4 downloads a `.tar.gz` archive instead of the `.zip`.
That's a different file, and it has a different checksum. Install `unzip`, and
don't remove the checksum.

### What it costs

From now on, the address and the checksum go together. Whoever changes the
version in the address and leaves the old checksum will get the same refusal,
and so will the whole team. The second line of the error is about exactly
that. Nothing is broken: the archive is new, and nobody has vouched for it
yet.

Every update now means more work: download the archive and compare two lines.
For an experiment you'll delete tomorrow, that's too much. For a project whose
`.jar` goes to a server, it's a small price.

---

## Part 3. What else travels the same road

### The jar inside the wrapper

Wrapper 3.3.4 comes in four types, and the type is written in the
`distributionType` line:

| type | what downloads Maven | which checksums it compares |
|---|---|---|
| `only-script` | the `mvnw` script itself | `distributionSha256Sum` |
| `bin` | `maven-wrapper.jar`, which is in the repository | also `wrapperSha256Sum`, for the jar |
| `script`, `source` | the same jar, but it's downloaded on the first run | both, like `bin` |

A new project gets `only-script`. But if the file already names a type, the
update command will keep it, and a `bin` from long ago will stay `bin`. That
type has two programs you need to trust: first the jar runs, and then it
fetches Maven. A jar is a binary file. In a pull request, GitHub will show
that it changed, but not what's inside.

That's what the second checksum is for. In an experiment, a wrapper of type
`script` was given a planted jar from the same local mirror. Without
`wrapperSha256Sum`, the jar ran just as silently as the fake in Part 1. With
it, there's a refusal:

```
Error: Failed to validate Maven wrapper SHA-256, your Maven wrapper might be compromised.
```

⚠️ `only-script` doesn't read the `wrapperSha256Sum` line: it has no jar, so
there's nothing to compare. Fill it with zeros if you like, and the build will
pass; the line will only look like protection. What you need here is
`distributionSha256Sum`.

If you have a `.mvn/wrapper/maven-wrapper.jar`, the simplest thing is to get
rid of it: add the wrapper again with the command from Part 2 and the flag
`-Dtype=only-script`, and delete the jar.

### If your wrapper is already 3.4.0

The command without a version number, `mvn wrapper:wrapper`, will install the
new wrapper. The main things haven't changed: with no checksum, a swap goes
through silently, and `mvnw` doesn't read a line with no newline at the end of
the file. Here's what has changed:

* there are two types left, `only-script` and `bin`;
* the archive is downloaded and unpacked by a Java program, and with
  `only-script` its source is right inside `mvnw`. The script is four times as
  long, but `wget` and `unzip` are no longer needed. A JDK is;
* next to `distributionSha256Sum`, you can also put `distributionSha512Sum`,
  the very checksum that's on Apache's site;
* there's an `mvn wrapper:lockdown` command: it downloads the archive and
  writes both checksums to the file by itself.

⚠️ The archive for `lockdown` arrives by the same road as the one for `mvnw`.
With a local mirror, it recorded the checksum of the fake, and `mvnw` let the
fake through as its own. So after running the command, compare the SHA-512
line with Apache's site.

The rule in Part 4 asks for SHA-256. If only SHA-512 is recorded, the rule
will go red.

### If you're on Gradle

It works the same way, under different names. The address and the checksum are
in `gradle/wrapper/gradle-wrapper.properties`, in the lines `distributionUrl`
and `distributionSha256Sum`. The checksum is written by the
`--gradle-distribution-sha256-sum` flag of `./gradlew wrapper`, and it's also
compared only on download.

Where Gradle differs is that `gradle-wrapper.jar` is always in the repository.
Gradle's documentation describes this very pull request, "update Gradle," in
which the jar was swapped along with the version. Gradle publishes the
checksums of the genuine jars, and the `gradle/actions/wrapper-validation`
action compares them. The `setup-gradle` action has been doing it on its own
since version 4.

### What about libraries?

Maven compares their checksums itself, but when they don't match, it only
grumbles: Maven 3.9.11 printed a warning and finished with the words
`BUILD SUCCESS`. To make the build fail, add a `.mvn/maven.config` file to the
project with a single line, `-C`. The checksum is in the same warehouse as the
library, so it catches a broken download, not a swap.

---

## Part 4. A rule at the gate

### Two questions for the file

A checksum is easy to lose, an address is easy to change, and in review both
changes look like "update Maven." Let the gate ask about it. The
`MavenWithSum` rule has two questions for the file:

```java
for (String file : files) {
    String text = request.text(file);                                    // the file as it'll be once merged
    String address = value(text, "distributionUrl");
    if (!fromStore(address)) {                                           // is the address on the list?
        found.add(file + ": address not on the warehouse list: '" + address + "'");
    }
    if (!SUM.matcher(value(text, "distributionSha256Sum")).matches()) {  // is the checksum 64 characters?
        found.add(file + ": archive checksum not recorded");
    }
}
```

`SUM` is the pattern `[0-9a-f]{64}`, exactly 64 characters. An empty value
after the `=` doesn't match it, and that's on purpose. The line
`distributionSha256Sum=` without a value looks as if someone took care of the
checksum, while `mvnw` quietly skips the comparison when it sees one.

`value` extracts the value:

```java
private static String value(String text, String key) {
    String whole = text.substring(0, text.lastIndexOf('\n') + 1);  // mvnw doesn't read a tail with no newline
    return whole.lines()
            .filter(line -> line.startsWith(key + "="))                 // the line starts with the name
            .map(line -> line.substring(key.length() + 1).strip())
            .collect(Collectors.joining(", "));                         // two lines? return both
}
```

The first line is about the trap from Part 2: the rule won't see a checksum on
an unfinished line, and neither does `mvnw`.

An address that's written twice will come out of here with a comma in it, and
it won't match any warehouse.

Why check the address if there's a checksum? Because both get changed in the
same pull request. Whoever puts in their own server will compute the checksum
of their own archive, too, and for the wrapper everything will add up. The
checksum protects you from a swap on the server, and the warehouse list from
a swap in the file itself.

Which files to look at is decided by `wrappers`:

```java
private static List<String> wrappers(Request request) {
    String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
    return Arrays.stream(files.split("\0"))
            .filter(file -> file.endsWith("maven-wrapper.properties"))      // nested modules' folders, too
            .toList();
}
```

The rule looks at the whole branch, not just at what was delivered (Article
3): a wrapper without a checksum is dangerous on every build, even if it was
added a year ago.

### One server isn't enough

It's tempting to check only the beginning of the address:
`repo.maven.apache.org`, and that'll do. But anyone can publish libraries to
Central; it's a shared warehouse. The archive `…/maven2/org/example/x-bin.zip`
is on the same server, but it wasn't Apache that built it. That's why
`fromStore` also looks at the path inside the warehouse:

```java
private static final List<String> STORES = List.of(
        "https://repo.maven.apache.org/maven2/", "https://sklad.example/maven2/");
private static final Pattern ARCHIVE = Pattern.compile(
        "org/apache/maven/apache-maven/[0-9][0-9a-z.-]*/apache-maven-[0-9][0-9a-z.-]*-bin\\.zip");
```

```java
private static boolean fromStore(String address) {
    return STORES.stream().anyMatch(store -> address.startsWith(store)
            && ARCHIVE.matcher(address.substring(store.length())).matches());
}
```

There are two warehouses on the list: the one the wrapper itself writes, and
an invented one, `sklad.example`. Everyone's list is their own. If your
company has a mirror, it's better to leave Central in the file and set the
mirror with the `MVNW_REPOURL` variable. Then the project will build both at
home and at work, with the same checksum.

⚠️ When you add or update the wrapper, unset that variable. The command from
Part 1 reads it, too, and writes the mirror's address straight into the file.
The rule will stop a change like that.

### The samples and the first run

Take the remaining files from "The full example". The gate won't accept a rule
without samples (Article 2), so there are eight in `ControlTest`. Here are two
bad ones:

```java
new Sample("Maven with a checksum", "another project in the same warehouse",
        wrapper(STORE + "org/example/x-bin.zip", SUM),
        notListed(STORE + "org/example/x-bin.zip")),
…
new Sample("Maven with a checksum", "empty checksum",
        wrapper(MAVEN, "distributionSha256Sum=\n"),
        Verdict.red(WRAPPER + ": archive checksum not recorded")),
```

`wrapper` puts together a pull request with a settings file like that, and
`notListed` is the expected refusal, with the address in it.

Now ask the gate about a real wrapper. Put it in the shop from Article 2 just
as the command from Part 1 writes it, without a checksum:

```bash
mvn verify                                      # this mvn is your own, not the wrapper
bash lavka.sh
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.10.3
cp -r mvnw mvnw.cmd .mvn target/lavka/
git -C target/lavka add -f mvnw mvnw.cmd .mvn
git -C target/lavka commit -q -m "Wrapper"
export PR_TITLE="Wrapper" PR_DESCRIPTION="One Maven for everyone"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
red · no .env file — file with passwords: .env
green · no WIP mark
red · no conflict markers — leftover conflict marker: config/kassa.yml
red · Maven with a checksum — .mvn/wrapper/maven-wrapper.properties: archive checksum not recorded
Result: red
```

The shop delivered the first two findings back in Article 2. The last one is
about the wrapper.

### What the rule doesn't see

The rule reads the settings file, and that gives it three limits.

**Is the checksum right?** The rule sees 64 characters, but it doesn't know
whose they are. Only the wrapper itself will tell you, when it downloads.

**Has `mvnw` been changed?** It's a program, too, and a line in it beats any
setting. A person reads changes to `mvnw`, but there's no need to compare
three hundred lines by eye. Add the same wrapper again, with a command that
has the same version and the same checksum, and ask `git diff`. If it's empty,
the script is just as it was released.

**Was the question asked in time?** Red blocks the merge, but the build runs
before that, on the pull request itself. If the job with `./mvnw` sits next to
the gate's job and starts at the same time, the strangers' program will have
had time to do its work on the runner while the rule is going red. So the
question about the wrapper is asked in the same job, one step before the first
`./mvnw`. In `check.yml` from Article 1, the gate is built by the runner's own
`mvn`, so it doesn't depend on the wrapper.

---

## Break it yourself

Start with the finished sandbox: `mvn verify` is green. Put the checksum back
in the wrapper with the command from Part 2.

**1. Change the version in a hurry.** Commit the sandbox together with the
wrapper. If it isn't a repository yet, run `git init -b main` first. Install
another Maven with the command from Part 1, the one that says nothing about
a checksum, and look at `git diff`:

```bash
mvn -N org.apache.maven.plugins:maven-wrapper-plugin:3.3.4:wrapper -Dmaven=3.9.16
git diff .mvn
```

```
-distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
-distributionSha256Sum=…
+distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.9.16/apache-maven-3.9.16-bin.zip
```

The version is different, and the line with the checksum is gone: the command
writes the file from scratch and doesn't carry the old checksum over. Commit
this to a branch and ask the gate: `archive checksum not recorded`. Nobody
meant any harm here, and the protection is gone. This is how the rule will
catch things most often.

**2. Check only the server.** In `fromStore`, leave
`address.startsWith("https://repo.maven.apache.org/")`, and run `mvn verify`.
Two samples will go red. Here's the first one:

```
expected: Verdict[color=RED, reason=…: address not on the warehouse list: '…/maven2/org/example/x-bin.zip']
 but was: Verdict[color=GREEN, reason=wrappers checked: 1]
```

Another project from the shared warehouse passed for Maven. The sample with
another server stayed green, though: it doesn't tell a good rule from
a weakened one. That's why the rule has more than one bad sample.

**3. Read the file the Java way.** The file is called `.properties`, and it's
tempting to reach for the `java.util.Properties` class. Replace the body of
`value`:

```java
// fragment: the rule won't read the same thing mvnw does
Properties settings = new Properties();
try {
    settings.load(new StringReader(text));
} catch (IOException e) {
    throw new UncheckedIOException(e);
}
return settings.getProperty(key, "");
```

Two samples will go red. One is "checksum on the last line, no newline after
it": `Properties` will read a checksum like that, and `mvnw` won't. The other
is "second address hidden behind a line break." The file in it looks like
this:

```
distributionUrl=https://repo.maven.apache.org/…/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip
distributionSha256Sum=0a0a…0a0a
note=\
distributionUrl=https://maven.example/x-bin.zip
```

To `Properties`, a backslash at the end of a line means "continued below," so
the second address is part of the note. `mvnw` knows nothing about that rule:
it reads line by line and takes the last address, the strangers' one. The rule
looked at one address, and the build will go to another. A check has to read
a file the same way as whatever it's checking.

After each break, put everything back the way it was. And when you're done,
stop the mirror and forget its folder: `unset MAVEN_USER_HOME`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. The build printed one line and exited with zero. Why did GitHub call it
   green?
2. Which of the three questions does a wrapper answer if it was added without
   extra flags? Who answers the other two?
3. There's a file with a checksum next to the archive, and the checksum
   matched. What does that protect you from, and what does it miss?
4. Someone added the right checksum to the file. On the runner, the build is
   red; for the author, it's green. Who's right, and what should the author
   do?
5. Why does the rule need the address if there's already a checksum? And why
   the checksum if the address is Central?
6. What does the line `wrapperSha256Sum` change in an `only-script` wrapper?
   And in a `bin` one?
7. Why does the rule look at the whole branch and not just at the delivered
   files? Who will that make work for on day one?
8. Why do you ask about the wrapper one step before the first `./mvnw` if red
   will block the merge anyway?

---

## What's next

[Article 8, "The scan looked at yesterday's image"](https://hammerhall.io/en/ledger/assurance/8-stale-layer):
a checksum keeps a file unchanged, but what's pinned gets old. The image was
built today, and the packages in it are yesterday's.

## Sources

* [Apache Maven Wrapper](https://maven.apache.org/tools/wrapper/): the wrapper
  types, the checksums, and the variables `MVNW_REPOURL`, `MVNW_VERBOSE`, and
  `MAVEN_USER_HOME`; the page already describes version 3.4.0;
* [wrapper:wrapper](https://maven.apache.org/tools/wrapper/maven-wrapper-plugin/wrapper-mojo.html):
  every flag of the command that adds the wrapper;
* [Maven: Download](https://maven.apache.org/download.cgi): the latest
  release, its SHA-512 checksum, and its signature;
* [Apache: Verifying releases](https://www.apache.org/info/verification.html):
  how a checksum differs from a signature, and how to verify both;
* [Gradle Wrapper](https://docs.gradle.org/current/userguide/gradle_wrapper.html):
  the archive's checksum, and how `gradle-wrapper.jar` is verified.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

The new files are `MavenWithSum` and `zerkalo.sh`. The wrapper, that is,
`mvnw`, `mvnw.cmd`, and `.mvn`, is added by the command from Part 1.
Everything else, except `Gate` and `ControlTest`, is as it was after
Article 2.

```java
// src/main/java/example/vorota/MavenWithSum.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/** Where the build gets Maven: an address from the warehouse list, with the archive checksum recorded. */
public class MavenWithSum implements Rule {

    private static final List<String> STORES = List.of(
            "https://repo.maven.apache.org/maven2/", "https://sklad.example/maven2/");
    private static final Pattern ARCHIVE = Pattern.compile(
            "org/apache/maven/apache-maven/[0-9][0-9a-z.-]*/apache-maven-[0-9][0-9a-z.-]*-bin\\.zip");
    private static final Pattern SUM = Pattern.compile("[0-9a-f]{64}");

    @Override
    public String name() {
        return "Maven with a checksum";
    }

    @Override
    public Verdict check(Request request) {
        List<String> files = wrappers(request);
        List<String> found = new ArrayList<>();
        for (String file : files) {
            String text = request.text(file);
            String address = value(text, "distributionUrl");
            if (!fromStore(address)) {
                found.add(file + ": address not on the warehouse list: '" + address + "'");
            }
            if (!SUM.matcher(value(text, "distributionSha256Sum")).matches()) {
                found.add(file + ": archive checksum not recorded");
            }
        }
        if (found.isEmpty()) {
            return Verdict.green("wrappers checked: " + files.size());
        }
        return Verdict.red(String.join("; ", found));
    }

    /** Every wrapper file in what will be merged, including the ones the pull request didn't touch. */
    private static List<String> wrappers(Request request) {
        String files = Git.run(request.repo(), "ls-tree", "-r", "-z", "--name-only", request.head());
        return Arrays.stream(files.split("\0"))
                .filter(file -> file.endsWith("maven-wrapper.properties"))
                .toList();
    }

    /** Read the way mvnw does: from the name to the newline. If there are two lines, return both values. */
    private static String value(String text, String key) {
        String whole = text.substring(0, text.lastIndexOf('\n') + 1);
        return whole.lines()
                .filter(line -> line.startsWith(key + "="))
                .map(line -> line.substring(key.length() + 1).strip())
                .collect(Collectors.joining(", "));
    }

    private static boolean fromStore(String address) {
        return STORES.stream().anyMatch(store -> address.startsWith(store)
                && ARCHIVE.matcher(address.substring(store.length())).matches());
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
            new MavenWithSum());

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

The mirror with the fake:

```bash
#!/usr/bin/env bash
# zerkalo.sh — builds target/zerkalo: a "mirror" of Central with a one-line script instead of Maven
set -euo pipefail

version=3.10.3
place="target/zerkalo/org/apache/maven/apache-maven/$version"

cd "$(dirname "$0")"
rm -rf target/zerkalo
mkdir -p "$place/apache-maven-$version/bin"
cat >"$place/apache-maven-$version/bin/mvn" <<'SH'
#!/bin/sh
echo "This is not Maven. I was asked to: $*"
SH
chmod +x "$place/apache-maven-$version/bin/mvn"

cd "$place"
if command -v zip >/dev/null; then
    zip -qr "apache-maven-$version-bin.zip" "apache-maven-$version"
else
    jar -cfM "apache-maven-$version-bin.zip" "apache-maven-$version"        # Git Bash has no zip
fi
sha512sum "apache-maven-$version-bin.zip" | cut -d' ' -f1 >"apache-maven-$version-bin.zip.sha512"

echo "Done: target/zerkalo, a one-line script instead of Maven $version"
```

`ControlTest` gains eight new samples and the pieces they're made of:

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

    private static final String WRAPPER = ".mvn/wrapper/maven-wrapper.properties";
    private static final String STORE = "https://repo.maven.apache.org/maven2/";
    private static final String MAVEN = STORE
            + "org/apache/maven/apache-maven/3.10.3/apache-maven-3.10.3-bin.zip";
    private static final String SUM = "distributionSha256Sum=" + "0a".repeat(32) + "\n";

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

            new Sample("Maven with a checksum", "address on the list, checksum present",
                    wrapper(MAVEN, SUM),
                    Verdict.green("wrappers checked: 1")),
            new Sample("Maven with a checksum", "no wrapper in the repository",
                    lavka -> lavka.commit("menu.txt", "latte 270\n").request("Latte 270", ""),
                    Verdict.green("wrappers checked: 0")),
            new Sample("Maven with a checksum", "another server",
                    wrapper("https://maven.example/x-bin.zip", SUM),
                    notListed("https://maven.example/x-bin.zip")),
            new Sample("Maven with a checksum", "another project in the same warehouse",
                    wrapper(STORE + "org/example/x-bin.zip", SUM),
                    notListed(STORE + "org/example/x-bin.zip")),
            new Sample("Maven with a checksum", "second address hidden behind a line break",
                    wrapper(MAVEN, SUM + "note=\\\ndistributionUrl=https://maven.example/x-bin.zip\n"),
                    notListed(MAVEN + ", https://maven.example/x-bin.zip")),
            new Sample("Maven with a checksum", "empty checksum",
                    wrapper(MAVEN, "distributionSha256Sum=\n"),
                    Verdict.red(WRAPPER + ": archive checksum not recorded")),
            new Sample("Maven with a checksum", "checksum on the last line, no newline after it",
                    wrapper(MAVEN, SUM.strip()),
                    Verdict.red(WRAPPER + ": archive checksum not recorded")),
            new Sample("Maven with a checksum", "checksum was missing before, the delivery is a menu",
                    lavka -> {
                        Request both = lavka.commit(WRAPPER, "distributionUrl=" + MAVEN + "\n")
                                .commit("menu.txt", "latte 270\n").request("Latte 270", "");
                        return new Request(both.repo(), "work~1", "work", both.title(), both.description());
                    },
                    Verdict.red(WRAPPER + ": archive checksum not recorded")));

    /** A pull request with a wrapper file: the address and whatever is written after it. */
    private static Function<TestRepo, Request> wrapper(String address, String rest) {
        return lavka -> lavka.commit(WRAPPER, "distributionUrl=" + address + "\n" + rest)
                .request("Update Maven", "");
    }

    private static Verdict notListed(String address) {
        return Verdict.red(WRAPPER + ": address not on the warehouse list: '" + address + "'");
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
