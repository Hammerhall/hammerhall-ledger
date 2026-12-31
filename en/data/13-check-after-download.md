# Checks after the download: why a manifest isn't enough, and how to load a dataset into Postgres

> "Make Your Own Database" · Article 13 · 30 min read
>
> **Who it's for.** You downloaded a dataset and want to know whether it's the
> right one. Or you publish your own and want anyone to be able to check that.
> To follow along, you'll need JDK 25, Maven, the `velo` sandbox after
> [Article 12](https://hammerhall.io/en/ledger/data/12-release), Python 3, and
> either Postgres 15 or newer or Docker.
>
> **What's inside.** Two questions to ask a download: did it arrive, and is it
> the right one? An expectations file, which answers the second. And at the end,
> a database of your own in Postgres and a check that every row made it in.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why check something that already matched

`hammerhall-data` has a dataset of airline tickets. At first one program built it, and
later that program was rewritten in Java. The description that travels with the data
said that fractions of a second had been dropped from the times. The last booking was
made at 23:59:58 and 579 thousandths. Drop them, and you're left with 23:59:58. But the
finished data says 23:59:59. The old program didn't drop the fractions: it rounded them.

Imagine that the new program had been written from the description. The number of rows
is the same, the file names are the same, the checksums match the packing list. But some
of the bookings have a different time, one second earlier. Who would notice? Only
someone who has it written down what the dataset should be.

If you came for one answer, here it is. Whoever downloads a dataset has two questions,
and different files answer them:

1. **Did it arrive?** Compare the checksum of each file with the packing list next to
   it. If it doesn't match, download it again.
2. **Is it the right one?** Compare the content checksum with the number the author
   keeps apart from the release, in the repository. If it doesn't match, this is a
   different dataset.

We'll go through both checks with `velo`, a data generator for an invented bike share in
the city of Olkhovsk. There's no bike share in `hammerhall-data`: it's an example for
the article.

A dataset is handed over as a folder, and that folder is called a release. After Article
12, in `velo` it's the `out` folder. It has four tables, and the large one is split into
parts. Next to them is the manifest, a packing list with the row count and the checksums
of every file. By the end of this article, all of it will be in a database.

The complete files are in "The full example" at the end.

---

## Part 1. Did it arrive?

### A check that needs nothing else

People who download your data want the data, not your generator. They won't install a
JDK and Maven for it, and they're right. So the check is written not in Java but as a
single file in **Python**. It's a language whose programs run straight from the source,
with no build. Linux usually has it already; for Windows and macOS, you can download it
from [python.org](https://www.python.org/downloads/). The script needs no libraries:
what comes with the language is enough.

Take the files from "The full example," put them into `velo` on top of the old ones,
build the sandbox, and check the release. If you still have the `out` folder from
Article 12, delete it: the build writes only into an empty one.

```bash
mvn verify
java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out
```

```
release velo-data-v1, profile small, seed 42
OK   station.tsv.gz — 16 rows
OK   bike.tsv.gz — 200 rows
OK   rider.tsv.gz — 69 rows
     ride.tsv.gz: joined from parts (2)
OK   ride.tsv.gz — 1209 rows
OK   LICENSE
OK   SOURCE.md
RELEASE IS OK
```

On Windows, write `py -3` instead of `python3`. The `-I` flag asks Python not to take
modules from the script's folder and not to read the environment variables that
configure it. Otherwise someone else's `json.py`, lying next to the script by accident,
would run instead of the real one.

### What it compares

The main thing is in the `problems` function. It returns a list of reasons, and an empty
list means "all is well":

```python
error = glue(d, entry)                                # put the file together from its parts
if error:
    return [error]
path = d / entry['name']
if sha256_file(path) != entry['sha256']:
    return ['file sha256 differs — a broken download?']  # we don't read a corrupt gzip any further
rows, sha_tsv = scan_tsv(path)                        # the rows and the content checksum
```

`entry` is the manifest's record of a table, and `d` is the release folder. The order
here is no accident. First comes the checksum of the compressed file, and only then the
content. There's no point in unpacking a damaged file: the error would be about
compressed data, when the download is to blame.

The script reports the result both in words and with its exit code, a number for other
programs: 0 means the release is OK, 1 means something didn't match, and 2 means there's
no manifest in the folder and nothing to check.

### Let's damage one byte

Copy the release and change a single byte in one of the parts:

```bash
cp -r out bad
printf 'x' | dd of=bad/ride.tsv.gz.002 bs=1 seek=100 conv=notrunc 2>/dev/null
python3 -I tools/check_release.py bad
```

```
…
     ride.tsv.gz: joined from parts (2)
FAIL ride.tsv.gz: file sha256 differs — a broken download?
OK   LICENSE
OK   SOURCE.md
RELEASE FAILED THE CHECK
```

The `dd` command wrote the letter `x` a hundred bytes from the start and left the rest
alone. The script still checked the other tables: only the rides need to be downloaded
again.

Now let's lose a whole part. Delete the joined file too: it's left over from the
previous check.

```bash
rm bad/ride.tsv.gz bad/ride.tsv.gz.001
python3 -I tools/check_release.py bad
```

```
…
FAIL ride.tsv.gz: missing parts: ride.tsv.gz.001
…
```

The script took the names of the parts from the manifest, so it could name the missing
one.

⚠️ The script writes into the release folder: the joined file appears next to the parts.
As long as all the parts are there, it's joined afresh on every run. An old one could be
left over from another download, and you can't trust it.

---

## Part 2. Is it the right one?

### A different dataset under the same name

`Main` has the line `SEED = 42`. It's the starting number of the randomness, and the
bikes and the rides grow from it
([Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness)). Change it
to 43, build the release into another folder, and check it:

```bash
mvn -q compile
java -cp target/classes example.velo.Main out43 small
python3 -I tools/check_release.py out43
```

```
release velo-data-v1, profile small, seed 43
OK   station.tsv.gz — 16 rows
OK   bike.tsv.gz — 200 rows
OK   rider.tsv.gz — 69 rows
     ride.tsv.gz: joined from parts (2)
OK   ride.tsv.gz — 1160 rows
OK   LICENSE
OK   SOURCE.md
RELEASE IS OK
```

There are 1160 rides instead of 1209, the bikes are different, and the version is the
same: `velo-data-v1`. And the script is happy, with exit code 0. It isn't wrong. It was
asked whether the folder matches its own packing list, and it does: the same program
that wrote the tables wrote the list.

A careful person will notice `seed 43` in the first line. But how would they know it
should be 42?

🔑 A manifest catches a broken download, not a wrong dataset. It sits next to the files,
and whoever replaces the files will replace it too.

### The expectations are in the repository

**Expectations** are the author's record of what the release should be. The file isn't
in the release. It's in the repository, next to the generator's code. Here's the one for
the small dataset, the whole of `expected/velo-data-v1-small.tsv`:

```
table	rows	sha256_tsv
station	16	b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
bike	200	593334be3915ef9cd951c722c3346fed2613dbaf7e1744cac9f7ce4be01c7a53
rider	69	1c64dd1178bf692c4f8536f6e304cde5ae86ac97f41910b46094fee4b3054cf5
ride	1209	31be23ec3a39c5463bbb03e4bd4869a4c83a5346f3f0ed821a6b3ff7e70ab6ba
```

The last column is the content checksum, that is, the checksum of the table's
uncompressed text
([Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)). The checksums
of the compressed files are left out on purpose. Build the same dataset on another
machine, and the compressed bytes may come out different, though the data is the same.

Pass the expectations file to the script as the second argument:

```bash
python3 -I tools/check_release.py out43 expected/velo-data-v1-small.tsv
```

```
release velo-data-v1, profile small, seed 43
OK   station.tsv.gz — 16 rows
FAIL bike.tsv.gz: content is not what the repository expects
OK   rider.tsv.gz — 69 rows
     ride.tsv.gz: joined from parts (2)
FAIL ride.tsv.gz: content is not what the repository expects
OK   LICENSE
OK   SOURCE.md
RELEASE FAILED THE CHECK
```

There are still 200 bikes, and the row count wouldn't show the swap. The
content checksum gave it away. The stations and the riders really did match:
there's nothing random in them. The stations come from a snapshot of the
source, and `velo` simply numbers its riders for now: "Rider 1," "Rider 2."

Now you can see who answers for what:

| what happened | the manifest from the folder | the expectations from the repository |
|---|---|---|
| a byte was damaged on the way | **will catch it** | will catch it |
| one part didn't download | **will catch it** | will catch it |
| the author released the dataset again under the old name | will match | **will catch it** |
| the files and the manifest were replaced together | will match | **will catch it** |
| both the release and the repository were replaced | will match | will match |

The last row is where this technique stops. Whoever can write to the repository can
rewrite the expectations too. Then again, an edit like that stays in the commit history,
where it can be found.

### Expectations guard the author too

`Main` still has the number 43. Run the test:

```bash
mvn test -Dtest=ExpectedTest
```

```
[an intended change? java -cp target/classes example.velo.Main FOLDER small freeze]
expected:
…
  bike	200	593334be3915ef9cd951c722c3346fed2613dbaf7e1744cac9f7ce4be01c7a53
…
 but was:
…
  bike	200	d2e9353085dfc17820bcd2ba67f9c89916b983cd7346259451f4b02ab101f4ed
…
```

The output is shortened: the test prints both files in full.

`ExpectedTest` went red. It builds the small dataset and compares it with the
expectations file. If you fix something in the generator and the data changes by
accident, you find out before the release, and not from the person who downloaded it.

Sometimes the dataset is changed on purpose. Then the build itself rewrites the
expectations, if you add the word `freeze`:

```bash
java -cp target/classes example.velo.Main out-new small freeze
```

The new checksums will go into the commit, and the commit will show that this edit
changed the data and not just the code. Nobody types `freeze` by accident.

Put 42 back in `Main` and build the project again. If you ran `freeze`, put the
expectations file back too.

### How `hammerhall-data` does it

It works the same way there. The description of
[the `Expected` class](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java#L27-L43)
says that the checksum of a compressed file is "a check of the download, not of
identity" (translated here from Russian). Identity here is the answer to the question of
whether this is the right dataset. The row count and the content checksum give that
answer.

There are two additions. Besides the checksums, the expectations hold control totals for
the tables, because a checksum only says "different," while a total hints at what
exactly doesn't match. And `freeze` there first checks the release against its manifest:
you can't write expectations from a damaged folder.

---

## Part 3. Your own database in Postgres

### Not one row at a time

The folder has been checked, and it's time to turn it into a database. **Postgres** is a
server that stores tables and answers queries about them. There are installers for every
system at [postgresql.org](https://www.postgresql.org/download/).

The schema is already there: the program writes the `velo.sql` file with the
`CREATE TABLE` commands
([Article 3](https://hammerhall.io/en/ledger/data/3-one-schema)). What's left is to move
the rows.

The first thing that comes to mind is an `INSERT` for every ride. With a thousand rows
you won't notice the difference; with a hundred million you'll wait a long time. For
large loads, Postgres has **`COPY`**, a command that reads a whole file into a table.
There's nothing to install: it's built into the server. The Postgres documentation says
that for a large number of rows, `COPY` is almost always faster than `INSERT`, even when
the inserts are gathered into one transaction.

`COPY` has a double, `\copy`. The plain command is carried out by the server, which
looks for the file on its own disk. `\copy` is carried out by **`psql`**, the program
for working with Postgres from the terminal. It reads the file on your side and passes
the rows to the server. `\copy` is the one we need.

### The load file

All the steps are gathered in `schema/load.psql`. Four lines that look alike load the
tables:

```sql
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)
```

* `FROM PROGRAM` takes the rows from the output of a command. The unpacked file never
  lands on the disk;
* `FORMAT text` means columns separated by tabs, exactly the way `velo` writes its
  tables;
* `HEADER true` skips the first line, the header. ⚠️ For this format, the flag appeared
  in Postgres 15; an older version will answer with an error;
* the order of the tables starts with the ones that are referred to. A ride refers to a
  rider, and Postgres checks the reference right away. Load the rides first, and it will
  refuse.

⚠️ `$OUT` here is an environment variable, not a `psql` variable. The `psql`
program doesn't substitute its own variables into a `\copy` line, and `:out`
would have stayed a string of letters. That's why `\setenv OUT :out` comes
earlier in the file.

### All or nothing

`BEGIN` and `COMMIT` wrap the load. This is a **transaction**: everything
between them either happens completely or leaves no trace. If the load breaks
off halfway through the rides, the database won't have even empty tables.

Without a transaction, half the dataset would be left there. It looks like a working
database: the tables are in place, the queries answer. But the answers are wrong, and
nothing tells you so.

⚠️ You also need the line `\set ON_ERROR_STOP 1` at the beginning of the file. We took
it out and loaded a damaged dataset. `psql` printed the error, went on, finished with
"The database is ready." and exited with zero. And there were no tables in the database.

### Load it

The `out` folder is still there from Part 1, and it's the one you need. Check it against
the expectations, create an empty database, and load it:

```bash
python3 -I tools/check_release.py out expected/velo-data-v1-small.tsv
createdb velo
psql -q -d velo -v out=out -v profile=small -f schema/load.psql
```

```
…
RELEASE IS OK
  name   | expected | loaded
---------+----------+--------
 station |       16 |     16
 bike    |      200 |    200
 rider   |       69 |     69
 ride    |     1209 |   1209
(4 rows)

 rides |  revenue  | first_day  |  last_day
-------+-----------+------------+------------
  1209 | 284826.70 | 2025-10-01 | 2026-11-30
(1 row)

The database is ready.
```

`createdb` creates an empty database. The `-v` flag passes the folder and the size of
the dataset to the file, and `-q` removes the extra messages. If your Postgres is on
another machine or under another name, say so before the commands, in the environment
variables `PGHOST`, `PGUSER`, and `PGPASSWORD`.

⚠️ An ordinary `psql` on Windows can't handle this load: it hands the `gzip` command not
to Git Bash but to Windows itself, which won't understand `$OUT`. Use Docker, which
comes up below. WSL, that is, Linux inside Windows, should work too, but we haven't run
the load there.

The check comes first, and not just for the sake of order: it also joins the parts, and
`load.psql` expects whole files.

The two queries inside the file are there as checks. The first compares the row counts
with the expectations from the repository. It writes them into a table that has a
condition on every row, a `CHECK`:

```sql
CONSTRAINT all_rows_loaded CHECK (loaded = expected)
```

If even one number is off, Postgres refuses, and the transaction is rolled back. You
don't have to look for the difference between two columns by eye.

The second query is for a person. Does this look like a bike share: how many rides, for
how much money, from what day to what day? Here it's a year and two months, 1209 rides,
and 284,826 rubles 70 kopecks.

### If you don't have Postgres installed

Docker is enough. It will start a ready-made server, and `psql` and `gzip` are inside
the same image. Run the commands from the root of the sandbox, with the `out` folder
already checked by the script:

```bash
docker run --rm -d --name velo-pg -e POSTGRES_PASSWORD=velo -v "${PWD}:/velo" -w /velo postgres:17-alpine
docker exec velo-pg pg_isready -h 127.0.0.1 -U postgres
docker exec velo-pg createdb -U postgres velo
docker exec velo-pg psql -q -U postgres -d velo -v out=out -v profile=small -f schema/load.psql
```

Repeat the second command until it answers `accepting connections`: the server needs a
few seconds. The fourth one will print the same two tables and "The database is ready."

⚠️ On Windows, run these commands in PowerShell. Git Bash will turn the path `/velo`
into a Windows path, and the server won't find the folder.

You can query the database like this:
`docker exec -it velo-pg psql -U postgres -d velo`. Stop the server with
`docker stop velo-pg`, and the database is gone: it lived inside the container.

### Lose one ride

Cut the last line off the unpacked table, compress it again, and load it into a new
database:

```bash
cp -r out short
gzip -dc out/ride.tsv.gz | sed '$d' | gzip > short/ride.tsv.gz
createdb velo2
psql -q -d velo2 -v out=short -v profile=small -f schema/load.psql
```

```
psql:schema/load.psql:40: ERROR:  new row for relation "total" violates check constraint "all_rows_loaded"
DETAIL:  Failing row contains (ride, 1209, 1208).
```

The load expected 1209 rows and got 1208. The exit code is 3, and there isn't a single
table in `velo2`. Keep the database: it'll come in handy once more.

### What the load won't see

This time, don't lose a row. Change a price in one instead. The first ride costs 189.20:

```bash
gzip -dc out/ride.tsv.gz | sed '2s/189\.20/999.20/' | gzip > short/ride.tsv.gz
psql -q -d velo2 -v out=short -v profile=small -f schema/load.psql
```

```
…
 ride    |     1209 |   1209
(4 rows)

 rides |  revenue  | first_day  |  last_day
-------+-----------+------------+------------
  1209 | 285636.70 | 2025-10-01 | 2026-11-30
(1 row)

The database is ready.
```

There are just as many rows, and the load is happy. Revenue grew by 810 rubles, and
there's nobody to say that it's wrong. The database counts rows, but it doesn't know the
content checksum.

A table like that has a different content checksum by now, and the expectations would
have given it away. So this is the order: first `check_release.py` with the
expectations, then the load. The load answers only for the last stretch, from the file
to the table. You don't need the `velo2` database anymore; `dropdb velo2` will delete
it.

The deliberate errors in `velo`
([Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt)) were loaded along
with everything else. That's how it should be: people look for them once they're in the
database.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The dataset was built with a different seed, and the check against the manifest is
   green. Why isn't this a mistake in the script?
2. Why are the expectations in the repository and not in the release folder?
3. A colleague built the same release on their machine, and the checksums of the
   compressed files are different. Will the check with the expectations go red?
4. Why does the script compare the checksum of the compressed file before it reads the
   content?
5. You fixed something in the generator, and `ExpectedTest` went red. When do you run
   `freeze`, and when do you go looking for a mistake?
6. The load broke off at the rides. What will be left in the database, and why is that
   better than three whole tables?
7. In the load file, `ride` was put above `rider`. What will Postgres answer?
8. Who will notice that the price of one ride was changed: the script or the load?

---

## What's next

You have a database: built, checked, and loaded. But the riders in it are called "Rider
1" and "Rider 2."
[Article 14, "Names that don't exist"](https://hammerhall.io/en/ledger/data/14-names-that-dont-exist):
how to give them names without touching any real people, and how to keep the wrong word
from slipping out.

## Sources

* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html): the
  formats, `HEADER`, and how `COPY` differs from `\copy`;
* [PostgreSQL: Populating a Database](https://www.postgresql.org/docs/current/populate.html):
  how to load a lot of rows, and why in one transaction;
* [PostgreSQL: psql](https://www.postgresql.org/docs/current/app-psql.html): `\copy`,
  variables, `ON_ERROR_STOP`, and the exit codes;
* [Python: Command line](https://docs.python.org/3/using/cmdline.html#cmdoption-I): what
  the `-I` flag turns off;
* [hammerhall-data: Expected](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Expected.java):
  what goes into the expectations of a real dataset.

---

## The full example, with imports

This is the `velo` sandbox after Article 13. You need JDK 25, Maven, Python 3, and
Postgres 15 or newer with the `psql` and `createdb` programs. The commands are meant for
Linux. On Windows, Parts 1 and 2 will work in Git Bash, and for Part 3, use Docker. The
other files come from
[Articles 1–12](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they
are.

Copy the expectations file for `small` from Part 2, with tabs between the columns. For
the other two sizes, the build will write them. Delete the `out-full` folder left from
earlier articles first. The numbers in the expectations have to come out the same as
ours: 11,875 rides in `medium` and 111,632 in `full`.

```bash
java -cp target/classes example.velo.Main out-medium medium freeze
java -cp target/classes example.velo.Main out-full full freeze
```

The check for a download:

```python
#!/usr/bin/env python3
# tools/check_release.py
"""Checks a downloaded velo release: needs only Python 3, with nothing to install.

Usage:   python3 -I tools/check_release.py FOLDER [EXPECTED]
Windows: py -3 -I tools/check_release.py FOLDER [EXPECTED]

The first question is whether it arrived: parts are joined, each file's checksum is as in manifest.json.
The second is whether it's the right one: the content checksum and the row count are as in the manifest and,
if the EXPECTED file from the repository is given (expected/velo-data-v1-small.tsv), as in that file.
Exit code: 0 — the release is OK, 1 — something didn't match, 2 — this is not a release folder.
"""
import gzip
import hashlib
import json
import pathlib
import sys

CHUNK = 1 << 20  # we read a megabyte at a time: a file of any size never loads into memory whole


def chunks(f):
    """A file in chunks, to the end."""
    return iter(lambda: f.read(CHUNK), b'')


def sha256_file(path):
    """The sha256 of the file as is, the compressed bytes."""
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in chunks(f):
            h.update(chunk)
    return h.hexdigest()


def scan_tsv(path):
    """(data rows, sha256 of the content), in one pass over the uncompressed file."""
    h = hashlib.sha256()
    lines = 0
    with gzip.open(path, 'rb') as f:
        for chunk in chunks(f):
            h.update(chunk)
            lines += chunk.count(b'\n')  # every line ends with "\n"
    return lines - 1, h.hexdigest()  # the first line is the header


def glue(d, entry):
    """Join a file from its parts in manifest order. Returns an error or None."""
    path = d / entry['name']
    parts = entry['parts']
    missing = [p for p in parts if not (d / p).exists()]
    if missing and not path.exists():
        return 'missing parts: ' + ', '.join(missing)
    if parts and not missing:
        with open(path, 'wb') as out:
            for p in parts:
                with open(d / p, 'rb') as f:
                    for chunk in chunks(f):
                        out.write(chunk)
        print('     %s: joined from parts (%d)' % (entry['name'], len(parts)))
    return None if path.exists() else 'no file'


def problems(d, entry, expected):
    """What is wrong with a table: a list of reasons, empty if all is well."""
    error = glue(d, entry)
    if error:
        return [error]
    path = d / entry['name']
    if sha256_file(path) != entry['sha256']:
        return ['file sha256 differs — a broken download?']  # we don't read a corrupt gzip any further
    rows, sha_tsv = scan_tsv(path)
    why = []
    if (rows, sha_tsv) != (entry['rows'], entry['sha256_tsv']):
        why.append('content is not what the manifest says')
    if expected is not None and expected.get(entry['table']) != (rows, sha_tsv):
        why.append('content is not what the repository expects')
    return why


def read_expected(path):
    """The expectations from the repository: table → (rows, sha256 of the content)."""
    lines = pathlib.Path(path).read_text(encoding='utf-8').splitlines()[1:]
    return {t: (int(rows), sha) for t, rows, sha in (line.split('\t') for line in lines)}


def check(d, expected):
    """Checks a release folder. True means everything matched."""
    m = json.loads((d / 'manifest.json').read_text(encoding='utf-8'))
    print('release %s, profile %s, seed %s' % (m['version'], m['profile'], m['seed']))
    ok = True
    for entry in m['files']:
        why = problems(d, entry, expected)
        ok = ok and not why
        if why:
            print('FAIL %s: %s' % (entry['name'], '; '.join(why)))
        else:
            print('OK   %s — %d rows' % (entry['name'], entry['rows']))
    lost = set(expected or ()) - {entry['table'] for entry in m['files']}
    if lost:
        ok = False
        print('FAIL missing tables: ' + ', '.join(sorted(lost)))
    for text in ('LICENSE', 'SOURCE.md'):  # without the license and the sources it is not a release
        if (d / text).is_file():
            print('OK   ' + text)
        else:
            ok = False
            print('FAIL %s — no file' % text)
    print('RELEASE IS OK' if ok else 'RELEASE FAILED THE CHECK')
    return ok


def main(argv):
    if len(argv) not in (2, 3):
        print(__doc__)
        return 2
    d = pathlib.Path(argv[1])
    if not (d / 'manifest.json').is_file():
        print('FAIL no manifest.json in', d, '— this is not a release folder')
        return 2
    return 0 if check(d, read_expected(argv[2]) if len(argv) == 3 else None) else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
```

The load into Postgres:

```sql
-- schema/load.psql
-- A finished velo release into an empty Postgres database:
--
--   createdb velo
--   psql -q -d velo -v out=out -v profile=small -f schema/load.psql
--
-- Run from the project root; out is the release folder. First run tools/check_release.py: it joins the parts.
-- Needs gzip. It is all one transaction: an error anywhere, and the database stays empty.
\set ON_ERROR_STOP 1
SET client_encoding = 'UTF8';
-- \copy doesn't substitute psql variables, so we pass the paths to the program through the environment
\setenv OUT :out
\setenv EXPECTED expected/velo-data-v1-:profile.tsv

BEGIN;
\ir velo.sql

-- the order is as in the schema: tables that are referred to come first
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)

-- the expectations from the repository go alongside, into a temporary table
CREATE TEMP TABLE expected (name text, rows bigint, sha256_tsv text) ON COMMIT DROP;
\copy expected FROM PROGRAM 'cat "$EXPECTED"' WITH (FORMAT text, HEADER true)
CREATE TEMP TABLE total (
    name text, expected bigint NOT NULL, loaded bigint NOT NULL,
    CONSTRAINT all_rows_loaded CHECK (loaded = expected)
) ON COMMIT DROP;

-- Query 1. Did everything load? If even one number is off, CHECK stops the load.
INSERT INTO total
SELECT e.name, e.rows, l.rows
FROM expected e LEFT JOIN (
    SELECT 'station' AS name, count(*) AS rows FROM station
    UNION ALL SELECT 'bike', count(*) FROM bike
    UNION ALL SELECT 'rider', count(*) FROM rider
    UNION ALL SELECT 'ride', count(*) FROM ride) l ON l.name = e.name
RETURNING *;
COMMIT;

-- Query 2. Does it look like a bike share? Rides, revenue, the first and last day in city time.
-- INTERVAL, not '+03': a string time zone has the opposite sign, and we'd be six hours early.
SELECT count(*) AS rides, sum(price) AS revenue,
       (min(started_at) AT TIME ZONE INTERVAL '3 hours')::date AS first_day,
       (max(started_at) AT TIME ZONE INTERVAL '3 hours')::date AS last_day
FROM ride;
\echo 'The database is ready.'
```

The expectations, and a build that can write them:

```java
// src/main/java/example/velo/release/Expected.java
package example.velo.release;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * The release's expectations: table, row count, content checksum. The file is in the repository, not in the
 * release. The manifest says the files arrived whole; the expectations say this is the right release.
 */
public final class Expected {
    private Expected() {
    }

    /** The expectations file: {@code expected/velo-data-v1-small.tsv}. */
    public static Path file(Manifest m) {
        return Path.of("expected", m.version() + "-" + m.profile() + ".tsv");
    }

    /** The expectations text. Checksums of compressed files don't go here: they differ between machines. */
    public static String text(Manifest m) {
        StringBuilder out = new StringBuilder("table\trows\tsha256_tsv\n");
        for (Manifest.TableFile f : m.files()) {
            out.append(String.join("\t", f.table(), String.valueOf(f.rows()), f.sha256Tsv())).append('\n');
        }
        return out.toString();
    }

    /** Writes the expectations: the dataset changed on purpose, and the commit shows it. */
    public static Path write(Manifest m) throws IOException {
        Path file = file(m);
        Files.createDirectories(file.getParent());
        return Files.writeString(file, text(m));
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

/**
 * Builds a release: {@code java -cp target/classes example.velo.Main FOLDER [small|medium|full] [freeze]}.
 * With {@code freeze} it also writes the expectations into the repository: this records an intended change.
 */
public final class Main {
    /** The starting number of the randomness. Change it, and a different dataset comes out. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        boolean freeze = args.length == 3 && args[2].equals("freeze");
        if (args.length < 1 || args.length > 2 && !freeze) {
            System.err.println("usage: … example.velo.Main FOLDER [small|medium|full] [freeze]");
            System.exit(2);
        }
        // no profile named: we take the small one, it builds in a second
        Manifest m = build(Path.of(args[0]), args.length > 1 ? Profile.parse(args[1]) : Profile.SMALL);
        if (freeze) System.out.println("expectations: " + Expected.write(m));
    }

    /** The whole way: inputs → data → business rules → files → manifest. Run it from the project root. */
    public static Manifest build(Path out, Profile profile) throws IOException {
        Passport passport = Passport.read(Path.of(Passport.FILE));
        int inputs = InputFiles.check(Path.of(""), passport); // the wrong input: the build won't start
        System.out.println(passport.get("version") + ": inputs checked " + inputs);

        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("planted: " + invariants.report());

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        System.out.println("references checked " + release.checkedRefs());
        return release.finish(passport, profile, SEED);
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-15s %7d rows, parts %d, content %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

Tests:

```java
// src/test/java/example/velo/release/ExpectedTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

class ExpectedTest {

    /** The code changed so that the data came out different: the test says so before the downloader does. */
    @Test
    void smallIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);

        assertThat(Expected.text(m))
                .as("an intended change? java -cp target/classes example.velo.Main FOLDER small freeze")
                .isEqualTo(Files.readString(Expected.file(m)));
    }
}
```

```java
// src/test/java/example/velo/schema/LoadFileTest.java
package example.velo.schema;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/** The load file is written by hand, so a test keeps it in step with the schema description. */
class LoadFileTest {
    private static final List<String> TABLES = VeloSchema.tables().stream().map(Table::name).toList();

    private static List<String> found(String regex) throws IOException {
        String text = Files.readString(Path.of("schema", "load.psql"));
        return Pattern.compile(regex, Pattern.MULTILINE).matcher(text).results()
                .map(m -> m.group(1)).toList();
    }

    /** All tables, each from its own file, reference targets first: the same order as in the schema. */
    @Test
    void everyTableIsLoadedInSchemaOrder() throws IOException {
        // \1 is "the same word as in the first parentheses": the table and the file must match
        assertThat(found("^\\\\copy (\\w+) FROM PROGRAM 'gzip -dc \"\\$OUT/\\1\\.tsv\\.gz\"'"))
                .isEqualTo(TABLES);
    }

    @Test
    void everyTableIsCounted() throws IOException {
        assertThat(found("SELECT '(\\w+)'.* FROM \\1\\b")).isEqualTo(TABLES);
    }
}
```

At the end of `.gitattributes`, add three lines so that git on Windows doesn't change
the line endings in these files:

```
schema/*.psql text eol=lf
# So are the release's expectations.
expected/*.tsv text eol=lf
```
