# A migration edited after the fact: Flyway, checksum mismatch, and a check before the merge

> "When the Build Lies" · Article 15 · 30 min read
>
> **Who it's for.** The tests are green, but staging didn't come up:
> `Migration checksum mismatch`. To see it for yourself, you'll need JDK 25,
> Maven, and Docker; for the rule, you'll need the `vorota` sandbox from
> [Articles 1 and 2](https://hammerhall.io/en/ledger/assurance/1-check-before-merge).
> Without Docker, skip the `dve-istorii.sh` runs.
>
> **What's inside.** One folder of migrations on two databases: an empty one
> accepts it, and one with a history doesn't. A rule that notices an edit like
> that before the merge. And what to do if it's already on `main`.
>
> **Where it comes from.** The Hammerhall team writes this series. The
> techniques in it are well known; the code of the rules and examples was
> written for these articles. Every example builds, and goes red, on your own
> computer.

---

## Why remember what has already run

Somebody found a typo in the city's book and corrected the old entry. New
copies made from the book are right. But the neighbors still have the earlier
ones, and when the two were compared, the pages didn't match.

In code, that book is the migrations folder. The price column was once named
`prise` instead of `price`. The typo was fixed right where it had been made,
in `V1__menu.sql`. The tests passed, the pull request was merged, and after
the deployment, staging didn't come up.

Try it yourself. Take three files from "The full example":
`lavka-migracii.sh`, `dve-istorii.sh`, and `flyway-pom.xml`. Put them in the
`vorota` folder, or, if you don't have the sandbox, in an empty one. The first
script creates a shop, a small git repository: there are three migrations on
`main`, and the fixed typo is on the `work` branch. The second one runs the
migrations from `work` on two databases. The first time, it will download the
Postgres image and the Flyway plugin; after that, half a minute is enough:

```bash
bash lavka-migracii.sh
bash dve-istorii.sh main work
```

```
Done: target/lavka, branches main and work
── empty database, migrations from work
Successfully applied 3 migrations to schema "public", now at version v2
menu columns: name, price
── database with a history, migrations from work
Migration checksum mismatch for migration version 1
-> Applied to database : -982236298
-> Resolved locally    : -1903144550
menu columns: name, prise
```

The files are the same, but the answers are different. The empty database is
your tests: they create it from scratch every time and run all the migrations
in a row. The second database is staging. `V1` ran there long ago, typo and
all, and Flyway remembered its checksum. What that checksum is, and why you
don't edit a migration that's been applied, is explained in
["Data, part 1: a table and a migration"](https://hammerhall.io/en/ledger/articles/3a-table-and-migration)
from the "From Java to Spring Boot" series. The question here is a different
one: why nobody noticed the edit before staging did.

🔑 A test starts the history from the beginning; staging continues its own.

If staging is already down, here's the short answer. Put the file back exactly
the way it was, letter for letter, and write the fix as a new migration. Part
4 shows how.

The output in this article was captured on Flyway 12.11.0 and PostgreSQL 16;
the script itself starts `postgres:17-alpine`. On Windows, run the commands in
Git Bash. The short snippets leave out the `import` lines; the complete files
are at the end.

---

## Part 1. What a test doesn't see

### How the two databases differ

Both are created by `dve-istorii.sh`, and the difference between them is two
lines:

```bash
migrate stend "$STOIT" >/dev/null                               # staging already has the earlier branch…
baza -d stend -c "INSERT INTO orders (item) VALUES ('latte')"   # …and an order
```

After that, both get the same set of files. `migrate` calls the Flyway plugin
for Maven and prints only the key lines from its log. The last line has the
columns of `menu`; it shows how it all ended. In the empty database, the
column is already `price`, and staging still has `prise`. Flyway checks the
past before it changes anything, so it failed without touching a thing.

### Five edits and one answer

Fixing a typo is only one way to disturb the past. Here's how the same two
databases respond to different edits of the folder:

| what was done | empty database | database with a history |
|---|---|---|
| added `V3` | accepted | accepted |
| edited `R__sales.sql` | accepted | accepted and ran it again |
| edited `V1`, even just a comment | accepted | `Migration checksum mismatch` |
| renamed `V1__menu.sql` to `V1__prices.sql` | accepted | `Migration description mismatch` |
| deleted `V1` | accepted | `Detected applied migration not resolved locally` |

The middle column has the same word five times. A test on an empty database
can't tell what was added from what was rewritten: to it, everything was
written just now.

`R__sales.sql` in the second row is a **repeatable migration**. It has no
number. According to the documentation, Flyway runs it again every time its
contents change, and always after the numbered migrations. People use it for
things that are easier to create all over again, such as views and functions.
You can edit it in place; that's what it was made for.

### Who remembers the past

The test isn't broken, though. It checks that you get the right database from
scratch, and a new staging environment needs that. It just has nobody to ask
whether a migration has already run somewhere.

You do, and that's git. If the file is on `main`, it could have been run: on
staging, in production, on a colleague's laptop. Git won't say exactly where,
but "could have been" is enough. Ask what the branch did to the files:

```bash
git -C target/lavka diff --name-status main...work
```

```
M	src/main/resources/db/migration/V1__menu.sql
```

The letter `M` means the file was changed. An added file has an `A`, and
a deleted one has a `D`. To see an edit to an old migration, you don't need
a database or Docker. All that's left is to teach the gate to do this.

---

## Part 2. The `PastUntouched` rule

### The folder only grows

The rule reads the same letters and sorts the files into delivered and
damaged:

```java
List<String> diff = git(request, "diff", "--name-status", "--no-renames", "-z",
        request.base() + "..." + request.head(), "--", FOLDER);
for (int i = 0; i < diff.size(); i += 2) {                  // pairs: a letter and a file
    String file = diff.get(i + 1);
    switch (diff.get(i)) {
        case "A" -> added.add(file);
        case "D" -> found.add("missing: " + file);
        default -> {
            if (!file.startsWith("R__")) {                  // a repeatable one is edited in place
                found.add("rewritten: " + file);
            }
        }
    }
}
```

* The three dots compare the branch not with `main` itself, but with the
  commit where the branch left it. If a neighbor has already merged
  a migration, it won't be among your changes.
* `-z` returns names without quotes (Article 1). The `git` method splits an
  answer like that into fields and turns the paths into plain file names.
* `default` gets everything that was neither added nor deleted. Usually,
  that's `M`.

Why not use the ready-made `request.changedFiles()`? Its list doesn't have
deleted files: in Article 1, they were left out on purpose, so that a pull
request could throw out a `.env`. Here, a deletion is exactly the kind of
trouble to look for.

### Git guesses at renames

Git's history has no record that says "this file was renamed." `git diff` sees
that one file disappeared and another one appeared, and compares them. If more
than half matches, it writes a single line:

```
R100	V1__menu.sql	V1__prices.sql
```

The folders are left out here, and the number after the `R` is the similarity.
Rename a file and rewrite most of it, and instead of that line, you'll get
two, `D` and `A`. The same thing happens if a computer has the setting
`diff.renames=false`. The same pull request would give different letters on
your machine and on the runner.

`--no-renames` turns the guessing off. A rename always looks like this: one
file went missing, another one appeared. That's enough for the rule, since
a missing migration is already red.

### Samples

| what was delivered | answer |
|---|---|
| a new migration, changed by a second commit before the merge | green |
| an edit to a repeatable `R__` | green |
| a new migration, while someone else's was merged into `main` | green |
| an edit to an old one | red |
| an old one deleted | red |
| an old one under a new name | red |
| a new one with a number that's taken | red |
| a new one whose number a neighbor has just taken | red |
| a branch, but `main` wasn't downloaded | not checked |

The first row protects you from a false alarm. Until your own migration is
merged, you can edit it ten times over: it hasn't been on `main` yet, and to
git it's simply new. Numbers that are taken are in Part 3.

### Ask the gate

Now you'll need the sandbox. Take the remaining files from "The full example,"
build the gate, and ask it about the branch that brought staging down. If you
started in an empty folder, move your three files to the sandbox and create
the shop again.

```bash
mvn verify
export PR_TITLE="Price column" PR_DESCRIPTION="The name had a typo"
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main work
```

```
…
green · no .env file — files checked: 1
green · no WIP mark
green · no conflict markers — settings files checked: 0
red · past untouched — rewritten: V1__menu.sql
Result: red
```

No database was needed for that. Now fix the same typo with a new migration,
on a branch from `main`, and ask the gate and both databases:

```bash
cd target/lavka
M=src/main/resources/db/migration
git switch -q -c pravka main
echo 'ALTER TABLE menu RENAME COLUMN prise TO price;' >$M/V3__price.sql
git add . && git commit -q -m "Rename prise to price"
cd ../..
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main pravka
bash dve-istorii.sh main pravka
```

```
…
green · past untouched — new migrations: 1, total: 4
Result: green
── empty database, migrations from pravka
Successfully applied 4 migrations to schema "public", now at version v3
menu columns: name, price
── database with a history, migrations from pravka
Successfully applied 1 migration to schema "public", now at version v3
menu columns: name, price
```

Look at the columns: now they match. The empty database went all the way,
through the typo and the fix, and staging took only the last step.

On GitHub, you don't have to change anything for the new rule. The `check.yml`
from Article 1 already asks the gate about every pull request and downloads
the whole history. Without `fetch-depth: 0`, git wouldn't find `main`, and the
rule would answer "not checked."

⚠️ The rule only sees what the pull request itself changes. If the past was
rewritten earlier, it won't say anything. So before you put it into a live
project, find the commits where old files were edited, deleted, or renamed.
The shop has one, on the `work` branch:

```bash
git -C target/lavka log --oneline --diff-filter=MDR work -- src/main/resources/db/migration
```

```
… Typo in the price column
```

In your own project, ask about `main` instead of `work`. Skip the commits that
only have `R__` files.

---

## Part 3. A new migration has a past, too

### The table already has rows

The shop now has cups in different sizes, and an order needs a new column. The
branch starts from `main` again; the price fix hasn't been merged there yet:

```bash
cd target/lavka
M=src/main/resources/db/migration
git switch -q -c stakan main
echo 'ALTER TABLE orders ADD COLUMN cup TEXT NOT NULL;' >$M/V3__cup.sql
git add . && git commit -q -m "Cup size"
cd ../..
bash dve-istorii.sh main stakan
```

```
── empty database, migrations from stakan
Successfully applied 4 migrations to schema "public", now at version v3
menu columns: name, prise
── database with a history, migrations from stakan
Message    : ERROR: column "cup" of relation "orders" contains null values
menu columns: name, prise
```

Nobody touched the old files, but once again, staging didn't come up. The
empty database has no orders, so no row is missing a size. Staging has one
latte, and it has no size. `NOT NULL` applies to the rows that are already
there, too, and the migration doesn't say what to put in them. Give the old
rows a default:

```bash
cd target/lavka
echo "ALTER TABLE orders ADD COLUMN cup TEXT NOT NULL DEFAULT 'M';" >$M/V3__cup.sql
git commit -q -a --amend --no-edit
cd ../..
bash dve-istorii.sh main stakan
```

Now both databases have made it to `v3`.

⚠️ The rule won't see a mistake like this. It looks at file names and doesn't
read the SQL inside. Run a new migration yourself on a database that already
has something in it.

### One number for two

The `pravka` and `stakan` branches started from the same place, and both took
the next free number, three. Merge the first one and ask the gate about the
second:

```bash
git -C target/lavka switch -q main
git -C target/lavka merge -q pravka
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main stakan
```

```
…
green · past untouched — new migrations: 1, total: 4
Result: green
```

The branch itself has only one `V3`; it doesn't know about the one next door.
But on GitHub, the gate looks at the **test merge** (Article 1), not at the
branch: what you'd get if you merged it right now. Make one like that:

```bash
git -C target/lavka switch -q -c proba main
git -C target/lavka merge -q -m "Test merge" stakan
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main proba
```

```
…
red · past untouched — number taken: V3__cup.sql, V3__price.sql
Result: red
```

Git joined the branches without a word: the file names are different, so
there's nothing to argue about. But Flyway stops at two `V3`s, even if the
database is empty. So the tests would have gone red here as well, but the rule
names both files right away:

```java
for (String file : added) {
    List<String> same = all.stream().filter(other -> sameNumber(file, other)).toList();
    if (same.size() > 1) {                                  // one is the file itself
        found.add("number taken: " + String.join(", ", same));
    }
}
```

`added` is what was delivered, and `all` is the whole folder after the merge.
Whoever merges second is the one to fix it. They rename their file to
`V4__cup.sql`: until a migration is merged, it's theirs alone.

⚠️ A test merge remembers `main` the way it was at the moment of the run. If
a neighbor merges their `V3` an hour after your check went green, your green
won't know about it. For a case like this, there's the "Require branches to be
up to date before merging" checkbox (Article 1).

### Zero instead of one

There's a reason green says how many migrations it saw. Name a file
`V3_price.sql`, with a single underscore, and Flyway won't run it, and won't
say so, either. The rule will answer "new migrations: 0."

It doesn't treat a file like that as red: this folder can have other files
without a number. For example, Flyway runs `afterMigrate.sql` when the
migrations are done. The price is your attention: if you delivered a migration
and the report says zero, look for a mistake in the name.

And if both the new ones and the total are zero, the rule is looking in the
wrong folder. It knows only one, `src/main/resources/db/migration`, which is
Flyway's default. If your migrations are somewhere else, change `FOLDER`.

---

## Part 4. The mistake is already on `main`

### Staging is down

The script didn't show everything Flyway said. Further on, its message has
some advice:

```
Either revert the changes to the migration, or run repair to update the schema history.
```

Choose the first one: put the file back. The `repair` command will rewrite the
checksum in the history and leave the table alone. Staging will come up, but
its column will still be `prise`.

The earlier file is in git's history:

```bash
# fragment: replace <commit> with the last commit before the change; git log will show it
git restore --source <commit> -- src/main/resources/db/migration/V1__menu.sql
```

The fix goes next, as a new migration, like `V3__price.sql` in Part 2.

⚠️ Putting the file back is an edit to an old file, too, and the rule will go
red on it. So the order is: first put the file back, then add the rule.

There's a downside as well. Databases created after the edit and before you
put the file back remember the corrected version, and now they're the ones
that won't come up. Most often, those are databases on laptops, and it's
easier to create them again.

### A migration was rolled back with `git revert`

Another case: `V3__price.sql` was merged, staging ran it, and then the team
decided to undo the change. `git revert` will delete the file along with the
rest:

```bash
git -C target/lavka switch -q -c otkat main
git -C target/lavka revert --no-edit HEAD
bash dve-istorii.sh main otkat
```

```
…
── empty database, migrations from otkat
Successfully applied 3 migrations to schema "public", now at version v2
menu columns: name, prise
── database with a history, migrations from otkat
Schema "public" has a version (3) that is newer than the latest available migration (2) !
Schema "public" is up to date. No migration necessary.
menu columns: name, price
```

Staging came up, and that's worse than if it had failed. After the rollback,
the code asks for `prise` again. The tests have a column like that, but
staging doesn't anymore. Flyway noticed that the database had moved ahead, but
all it did was write a warning to the log. By default, it treats something
else as an error: when a migration that isn't the last one goes missing, as in
the table in Part 1.

The gate is stricter; to it, missing is missing:

```bash
java -cp "target/classes:target/lib/*" example.vorota.Gate target/lavka main otkat
```

```
…
red · past untouched — missing: V3__price.sql
Result: red
```

Rolling back a migration takes one more migration. `V3__price.sql` stays where
it is, and `V4` gives the column its old name. Roll the code back the usual
way, in the same pull request.

### What it costs

* **The folder keeps both the mistake and the fix.** `prise` will stay in `V1`
  forever. Whoever reads the migrations in order will read the typo first, and
  find out two files later that it's gone.
* **Sometimes the new file isn't needed.** A migration was merged an hour ago,
  and no database has seen it yet. The rule will go red anyway, since it knows
  only one thing: the file is on `main`. Writing one more migration is cheaper
  than checking every database to make sure.
* **A new migration can bring work to a stop, too.** According to PostgreSQL's
  documentation, `ALTER TABLE` locks the table with the strictest lock unless
  stated otherwise, and even reads have to wait.

And remember what green tells you. The past wasn't rewritten, that much is
true. Whether staging will come up is something only its database knows.

---

## Break it yourself

Start with the finished sandbox: `mvn verify` is green.

**1. Don't look at deleted files.** In `PastUntouched`, add one more flag
after `"--no-renames"`, `"--diff-filter=d"`, and run `mvn verify`. The
`changedFiles` method asks git with this same flag. Two bad samples will go
quiet, the deletion and the rename:

```
expected: Verdict[color=RED, reason=missing: V2__orders.sql]
 but was: Verdict[color=GREEN, reason=new migrations: 0, total: 2]
…
expected: Verdict[color=RED, reason=missing: V1__menu.sql]
 but was: Verdict[color=GREEN, reason=new migrations: 1, total: 3]
```

A rule like this still catches an edit in place, so it looks as if it works.
And it reported the rename as a new migration.

**2. Use two dots.** Replace `"..."` with `".."`. A good sample will go red,
the one where someone else's migration was merged into `main`:

```
expected: Verdict[color=GREEN, reason=new migrations: 1, total: 4]
 but was: Verdict[color=RED, reason=missing: V3__price.sql]
```

With two dots, `git diff` compares the ends of the branches. Everything your
branch doesn't have looks deleted, and you'd have to answer for someone else's
migration.

**3. Forget about `R__`.** Replace the whole `default` with a single line:
`default -> found.add("rewritten: " + file);`. The edit to a repeatable
migration will go red:

```
expected: Verdict[color=GREEN, reason=new migrations: 0, total: 3]
 but was: Verdict[color=RED, reason=rewritten: R__sales.sql]
```

That's a false alarm on honest work. Reports are edited often, and after the
third red like that, somebody will ask to have the rule turned off.

After each break, put everything back the way it was.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the
section.

1. Why did the empty database accept the corrected `V1` when the one with
   a history didn't?
2. Which edits to the migrations folder can't a test on an empty database tell
   from an honest new migration?
3. The rule doesn't know whether a migration has run. What does it rely on
   instead, and what's the price of that?
4. Why is `--no-renames` more reliable than reading the letter `R`?
5. Your own migration is still on a branch, and you changed it with a second
   commit. Why doesn't the rule say anything?
6. Two branches took `V3`. Why is the gate green on the branch itself, and
   when will it go red?
7. What's wrong with `repair` if staging comes up after it?
8. The last migration was deleted with `git revert`, and staging started.
   What's wrong with it?

---

## What's next

Here, the rule is red from day one. But sometimes there are hundreds of old
findings, and you can't turn the check on today. Then a warning needs a date:
the day it becomes an error.

## Sources

* [Flyway: Versioned migrations](https://documentation.red-gate.com/fd/versioned-migrations-273973333.html):
  what the checksum is for, and why a number has a single owner;
* [Flyway: Repeatable migrations](https://documentation.red-gate.com/fd/repeatable-migrations-273973335.html):
  when `R__` migrations run and what goes in them;
* [Flyway: Validate](https://documentation.red-gate.com/fd/validate-277578898.html):
  what makes validation fail;
* [git diff](https://git-scm.com/docs/git-diff): the three dots, the status
  letters, and rename detection;
* [PostgreSQL 17: ALTER TABLE](https://www.postgresql.org/docs/17/sql-altertable.html):
  which lock each form of the command needs.

---

## The full example, with imports

This is the `vorota` sandbox after Article 2 with one new rule. If you've
already added rules from other articles in the series, keep them: add a line
to `Gate.RULES` instead of replacing the file. The same goes for the samples
in `ControlTest`.

The new files are `PastUntouched`, two scripts, and `flyway-pom.xml`.
Everything else, except `Gate` and `ControlTest`, stays as it was after
Article 2.

```java
// src/main/java/example/vorota/PastUntouched.java
package example.vorota;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Migrations on main have already run somewhere, so the folder only grows. R__ can be edited. */
public class PastUntouched implements Rule {

    private static final String FOLDER = "src/main/resources/db/migration";
    private static final Pattern NUMBERED = Pattern.compile("V0*(\\d+)__.+\\.sql");

    @Override
    public String name() {
        return "past untouched";
    }

    @Override
    public Verdict check(Request request) {
        Set<String> found = new LinkedHashSet<>();
        List<String> added = new ArrayList<>();
        List<String> diff = git(request, "diff", "--name-status", "--no-renames", "-z",
                request.base() + "..." + request.head(), "--", FOLDER);
        for (int i = 0; i < diff.size(); i += 2) {                  // pairs: a letter and a file
            String file = diff.get(i + 1);
            switch (diff.get(i)) {
                case "A" -> added.add(file);
                case "D" -> found.add("missing: " + file);
                default -> {
                    if (!file.startsWith("R__")) {                  // a repeatable one is edited in place
                        found.add("rewritten: " + file);
                    }
                }
            }
        }
        List<String> all = git(request, "ls-tree", "-r", "--name-only", "-z", request.head(), FOLDER);
        for (String file : added) {
            List<String> same = all.stream().filter(other -> sameNumber(file, other)).toList();
            if (same.size() > 1) {                                  // one is the file itself
                found.add("number taken: " + String.join(", ", same));
            }
        }
        if (!found.isEmpty()) {
            return Verdict.red(String.join("; ", found));
        }
        return Verdict.green("new migrations: " + count(added) + ", total: " + count(all));
    }

    /** What git says about the migrations folder; paths become file names, status letters stay. */
    private static List<String> git(Request request, String... args) {
        return Arrays.stream(Git.run(request.repo(), args).split("\0"))
                .filter(field -> !field.isEmpty())
                .map(field -> field.substring(field.lastIndexOf('/') + 1))
                .toList();
    }

    /** The number from a name like V3__price.sql; R__ and unrelated files don't have one. */
    private static String number(String file) {
        Matcher name = NUMBERED.matcher(file);
        return name.matches() ? name.group(1) : "";
    }

    private static boolean sameNumber(String file, String other) {
        return !number(file).isEmpty() && number(file).equals(number(other));
    }

    private static long count(List<String> files) {
        return files.stream().filter(file -> file.startsWith("R__") || !number(file).isEmpty()).count();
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
            new PastUntouched());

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

A shop with three migrations and an edit made after the fact:

```bash
#!/usr/bin/env bash
# lavka-migracii.sh — builds target/lavka: three migrations on main, a typo fixed in the first one on work
set -euo pipefail

rm -rf target/lavka
mkdir -p target/lavka/src/main/resources/db/migration
cd target/lavka

git init -q -b main
git config user.name "Courier"
git config user.email "kurer@example.invalid"
git config commit.gpgsign false

cd src/main/resources/db/migration
cat >V1__menu.sql <<'SQL'
CREATE TABLE menu (
    name  TEXT    PRIMARY KEY,
    prise INTEGER NOT NULL
);
SQL
cat >V2__orders.sql <<'SQL'
CREATE TABLE orders (
    id   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    item TEXT    NOT NULL
);
SQL
cat >R__sales.sql <<'SQL'
CREATE OR REPLACE VIEW sales AS
SELECT item, count(*) AS sold FROM orders GROUP BY item;
SQL
git add .
git commit -q -m "Menu and orders"

git switch -q -c work
sed -i.bak "s/prise/price/" V1__menu.sql && rm V1__menu.sql.bak
git commit -q -a -m "Typo in the price column"

echo "Done: target/lavka, branches main and work"
```

Two databases, an empty one and one with a history:

```bash
#!/usr/bin/env bash
# dve-istorii.sh — <deployed> <incoming>: a branch's migrations on two databases, empty and with a history
set -euo pipefail

STOIT=$1
VEZUT=$2
MIGRACII=src/main/resources/db/migration

baza() { docker exec dve-istorii psql -q -At -U postgres "$@"; }

# migrate <database> <branch> — run the branch's migrations; from Maven's log, show only Flyway's words
migrate() {
    local code=0 log=target/istorii/maven.log
    local slova='applied [0-9]|newer than|up to date|mismatch|\] -> [AR]|Detected|more than one|Message '
    mvn -B -ntp -f flyway-pom.xml flyway:migrate -Dbaza="$1" -Dvetka="$2" >"$log" 2>&1 || code=$?
    grep -E "$slova" "$log" | sed -E 's/^\[[A-Z]+\] //; s/ \(execution time.*//; s/.*FlywayException: //' ||
        { cat "$log"; return 99; }                              # not a word from Flyway: show the whole log
    echo "menu columns: $(baza -d "$1" -c "SELECT string_agg(column_name, ', ' ORDER BY ordinal_position)
        FROM information_schema.columns WHERE table_name = 'menu'")"
    return "$code"
}

rm -rf target/istorii
for vetka in "$STOIT" "$VEZUT"; do
    mkdir -p "target/istorii/$vetka"
    git -C target/lavka archive "$vetka" "$MIGRACII" | tar -x -C "target/istorii/$vetka"
done

trap 'docker rm -fv dve-istorii >/dev/null 2>&1 || true' EXIT   # the container lives as long as the script
docker run -d --name dve-istorii -e POSTGRES_PASSWORD=vorota-local -p 127.0.0.1:5433:5432 \
    postgres:17-alpine >/dev/null
until docker exec dve-istorii pg_isready -q -h 127.0.0.1; do sleep 0.5; done

baza -c "CREATE DATABASE pustaya"
baza -c "CREATE DATABASE stend"
migrate stend "$STOIT" >/dev/null                               # staging already has the earlier branch…
baza -d stend -c "INSERT INTO orders (item) VALUES ('latte')"   # …and an order

echo "── empty database, migrations from $VEZUT"
migrate pustaya "$VEZUT" || true
echo "── database with a history, migrations from $VEZUT"
migrate stend "$VEZUT"
```

A separate `pom.xml` just for the Flyway plugin: the gate doesn't need
a database.

```xml
<!-- flyway-pom.xml -->
<project xmlns="http://maven.apache.org/POM/4.0.0">
    <modelVersion>4.0.0</modelVersion>
    <parent>                                      <!-- only for the Flyway and driver versions -->
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>4.2.1</version>
        <relativePath/>
    </parent>
    <groupId>example</groupId>
    <artifactId>istorii</artifactId>
    <version>0.0.1-SNAPSHOT</version>
    <packaging>pom</packaging>
    <build>
        <plugins>
            <plugin>
                <groupId>org.flywaydb</groupId>
                <artifactId>flyway-maven-plugin</artifactId>
                <configuration>                   <!-- dve-istorii.sh sets the database and the branch -->
                    <url>jdbc:postgresql://127.0.0.1:5433/${baza}</url>
                    <user>postgres</user>
                    <password>vorota-local</password>
                    <locations>
                        <location>filesystem:target/istorii/${vetka}</location>
                    </locations>
                </configuration>
                <dependencies>
                    <dependency>
                        <groupId>org.flywaydb</groupId>
                        <artifactId>flyway-database-postgresql</artifactId>
                        <version>${flyway.version}</version>
                    </dependency>
                    <dependency>
                        <groupId>org.postgresql</groupId>
                        <artifactId>postgresql</artifactId>
                        <version>${postgresql.version}</version>
                    </dependency>
                </dependencies>
            </plugin>
        </plugins>
    </build>
</project>
```

In `ControlTest`, there are nine new samples and what they're put together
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

    private static final String MIGRATIONS = "src/main/resources/db/migration/";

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

            new Sample("past untouched", "new migration, changed before the merge",
                    lavka -> havingPast(lavka)
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cap TEXT;\n")
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Cups", ""),
                    Verdict.green("new migrations: 1, total: 4")),
            new Sample("past untouched", "change to a repeatable one",
                    lavka -> havingPast(lavka).commit(MIGRATIONS + "R__sales.sql", "-- another report\n")
                            .request("Report", ""),
                    Verdict.green("new migrations: 0, total: 3")),
            new Sample("past untouched", "someone else's migration merged into main meanwhile",
                    lavka -> neighbourBrings(havingPast(lavka), "V3__price.sql")
                            .commit(MIGRATIONS + "V4__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Cups", ""),
                    Verdict.green("new migrations: 1, total: 4")),
            new Sample("past untouched", "old one changed",
                    lavka -> havingPast(lavka).commit(MIGRATIONS + "V1__menu.sql", "-- no typo\n")
                            .request("Typo", ""),
                    Verdict.red("rewritten: V1__menu.sql")),
            new Sample("past untouched", "old one deleted",
                    lavka -> havingPast(lavka).delete(MIGRATIONS + "V2__orders.sql")
                            .request("No more orders", ""),
                    Verdict.red("missing: V2__orders.sql")),
            new Sample("past untouched", "old one renamed",
                    lavka -> havingPast(lavka).delete(MIGRATIONS + "V1__menu.sql")
                            .commit(MIGRATIONS + "V1__prices.sql", "-- menu\n").request("A better name", ""),
                    Verdict.red("missing: V1__menu.sql")),
            new Sample("past untouched", "number taken",
                    lavka -> havingPast(lavka)
                            .commit(MIGRATIONS + "V2__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Cups", ""),
                    Verdict.red("number taken: V2__cup.sql, V2__orders.sql")),
            new Sample("past untouched", "number taken by a neighbor, test merge",
                    lavka -> trialMerge(neighbourBrings(havingPast(lavka), "V3__price.sql")
                            .commit(MIGRATIONS + "V3__cup.sql", "ALTER TABLE orders ADD cup TEXT;\n")
                            .request("Cups", "")),
                    Verdict.red("number taken: V3__cup.sql, V3__price.sql")),
            new Sample("past untouched", "main not downloaded",
                    lavka -> new Request(lavka.request("", "").repo(), "origin/main", "work", "", ""),
                    Verdict.notChecked("git diff failed, code 128")));

    /** main already has migrations, and the work branch starts after them. */
    private static TestRepo havingPast(TestRepo lavka) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(MIGRATIONS + "V1__menu.sql", "-- menu\n")
                .commit(MIGRATIONS + "V2__orders.sql", "-- orders\n")
                .commit(MIGRATIONS + "R__sales.sql", "-- report\n");
        Git.run(repo, "switch", "-q", "-C", "work");
        return lavka;
    }

    /** Someone else's migration goes straight to main, and the work branch doesn't know about it. */
    private static TestRepo neighbourBrings(TestRepo lavka, String file) {
        Path repo = lavka.request("", "").repo();
        Git.run(repo, "switch", "-q", "main");
        lavka.commit(MIGRATIONS + file, "-- someone else's\n");
        Git.run(repo, "switch", "-q", "work");
        return lavka;
    }

    /** A test merge, like GitHub's: the proba branch is a fresh main with work merged into it. */
    private static Request trialMerge(Request request) {
        Git.run(request.repo(), "switch", "-q", "-c", "proba", "main");
        Git.run(request.repo(), "merge", "-q", "--no-ff", "-m", "Test merge", "work");
        return new Request(request.repo(), "main", "proba", request.title(), request.description());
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
