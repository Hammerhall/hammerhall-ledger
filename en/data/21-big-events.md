# A table that doesn't fit in memory: a stream in Java and partitions in Postgres

> "When Data Changes" · Article 21 · 35 min read
>
> **Who it's for.** Your program collects rows in a list and dies with an
> `OutOfMemoryError`. Or a table in the database keeps growing, and there's
> no good way to get rid of the old part. To follow along, you'll need JDK
> 25, Maven, Python 3, the `velo` sandbox after
> [Article 20](https://hammerhall.io/en/ledger/data/20-raw-json), and
> Postgres 16 or newer with `contrib` (on Ubuntu and in the Docker image
> it's already there).
>
> **What's inside.** A table written as a stream: 2.7 million rows in 64 MB
> of memory. In `hammerhall-data` there are a hundred million, but we won't
> go that far here. The same table in Postgres, split by month, and a month
> that leaves along with its space on the disk. And the `velo-data-v2`
> release, which ends the series.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why not hold the whole table

Ride 2 lasted 37 minutes. In the table of rides, it's one row. But once a minute, the
bike's lock reports how far it has gone, and that left 37 more rows. All the rides of
the bike share over fourteen months left 2,741,539 of them. The build put them into a
list, as it had with every table until then, and died:

```
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
```

It died because we deliberately gave it little memory, 64 MB. With the usual amount, a
list like this goes through. But a hundred million rows would take up about 7 GB in it,
and there are tables like that. The movie dataset in `hammerhall-data` has
[130,398,726 heartbeats from its player](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/mov/README.md?plain=1#L147-L148),
a single file of 1.54 GB. We won't build anything that big: you'll get 2.7 million rows
and a 25 MB release. Tight memory will stand in for the missing rows.

If you came for one answer, here it is. Don't put a table like that together in one piece
anywhere:

1. In the program, hand out the rows one at a time and write them to the file right
   away.
2. In the release, split the file into parts.
3. In the database, lay the table out by month, in partitions. Then one command gets rid
   of an old month, and the disk space is free at once.

We'll go through this on `velo`, a data generator for an invented bike share in the city
of Olkhovsk. There's no bike share in `hammerhall-data`: it's an example for the
article. The complete files are in "The full example" at the end. The `import` lines are
there too: the short snippets leave them out.

---

## Part 1. Out of the program as a stream

### A ping a minute

We'll call a message like that from the lock a **ping**. The dataset gets a new table for
pings, `ping`, the eighth and last. Take the files from "The full example," put them into
`velo`, and make the edits it describes. A program will rewrite the schema file and the
expectations, and you know the commands from
[Article 16](https://hammerhall.io/en/ledger/data/16-history):

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

The build is green, with 211 tests in it. The full dataset is still in `out`. Take a
look at its last table, at the place where the first ride gives way to the second:

```bash
cat out/ping.tsv.gz.??? | gzip -dc | sed -n '1,3p;22,24p'
```

```
id	ride_id	at	meters
1	1	2025-10-01T03:02:57Z	256
2	1	2025-10-01T03:03:57Z	488
21	1	2025-10-01T03:22:57Z	4623
22	2	2025-10-01T03:07:59Z	220
23	2	2025-10-01T03:08:59Z	428
```

A row has four fields: the id of the ping, the ride, the moment, and how many meters the
bike has gone since the ride began. What makes the table big isn't its width, it's the
number of rows:

| profile | rides | pings |
|---|--:|--:|
| `small` | 1209 | 29,460 |
| `medium` | 11,875 | 290,840 |
| `full` | 111,632 | 2,741,539 |

### The list didn't fit

The build kept all the earlier tables as lists. Let's do the same with the pings. In
`Main`, replace the line about `PING`:

```java
// fragment: Main.java, the pings as a list, like the other tables
var all = new java.util.ArrayList<example.velo.model.Ping>();
for (var ping : new Pings(new Streams(SEED), data.rides())) all.add(ping);
print(release.table(VeloSchema.PING, all));
```

The `-Xmx64m` flag won't let the program take more than 64 MB for its objects:

```bash
mvn -q compile
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
```

```
…
message.tsv.gz      6816 rows, parts 0, content b7da9c5ae5702ee3…
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
…
```

Seven tables are written, and the eighth isn't. There's no manifest either, and that's how
you recognize a finished release
([Article 12](https://hammerhall.io/en/ledger/data/12-release)).

We measured how much a row weighs in a list like this: about 70 bytes. Of those, 64 go
to two objects, the ping itself and the moment inside it. The rest is its place in the
list. From here on, it's simple arithmetic:

```
  2,741,539 rows × 70 bytes ≈ 190 MB
100,000,000 rows × 70 bytes ≈   7 GB
```

You can add memory. With `-Xmx512m`, this list went through, we checked. But tomorrow
there will be more rows, and you'll have to raise the flag again. And out of the whole
list, you only ever need one row at a time: the one being written right now.

### Rows one at a time

A **stream of rows** is a table that's handed out one row at a time: take it, write it,
forget it, ask for the next one. The word "stream" has already come up in these articles.
That's what we called a run of random numbers
([Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness)). Here the
stream is made of rows, and it doesn't need the `Stream` from Java.

A `for` loop in Java can walk over more than a list: anything that calls itself
**`Iterable`** will do. A class like that needs one method, `iterator()`. It starts a
walk, and from then on the iterator answers two questions: is there another row, and
what is it.

`Pings` is just that, an `Iterable`. Here's how it hands out a row:

```java
public Ping next() {
    …
    minute++;
    meters += random.between(120, 320); // 7 to 19 km/h
    return new Ping(++id, ride.id(), ride.startedAt().plusSeconds(60L * minute), meters);
}
```

A ping doesn't exist until someone asks for it. And once it's in the file, nobody needs
it anymore, and Java will take its memory back. Between two rows, all `Pings` remembers
is the current ride, the minute, the meters, and the last id.

In `Release`, one edit was enough. The `table` method used to ask for a list, and now it
asks for an `Iterable`:

```java
public <T> Manifest.TableFile table(Table<T> table, Iterable<T> rows) throws IOException {
```

Put the line in `Main` back the way it was, and repeat with the same memory:

```bash
mvn -q compile
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
```

```
…
ping.tsv.gz      2741539 rows, parts 23, content 069fe2a753bb72b6…
references checked 3195671
no internal names
```

The same 64 MB, and all the rows are there. You may get one part more or one fewer:
compression depends on the Java build.

The program does still keep some things in memory. The rides are still a list: there are
111,632 of them, and they fit. It also remembers the ids of the pings, because that's
how the check finds repeats. But that takes one bit per id, and a hundred million ids
took 16.5 MB. We measured that in
[Article 8](https://hammerhall.io/en/ledger/data/8-references-at-scale).

### The second pass

The `table` method goes over the rows twice: first it checks the references, then it
writes the file. With a list, you didn't have to think about that. With a stream,
there's a trap here. Slip the method an iterator that can be walked only once:

```java
// fragment: Main.java, one iterator for both passes
var once = new Pings(new Streams(SEED), data.rides()).iterator();
print(release.table(VeloSchema.PING, () -> once));
```

The arrow replaces a whole class: `Iterable` has one method, and the arrow answers for
it. Except that every time someone asks to start a walk, it gives out the same iterator,
already on its way:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
ping.tsv.gz            0 rows, parts 0, content 1dfa0ce5387ab73e…
references checked 41900
no internal names
```

⚠️ The file has zero rows, and the build is happy. The first pass read the pings to the
end and checked every reference. Nothing was left for the second one, and only a header
line landed on the disk. The only thing that will notice is the check against the
expectations
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)):

```bash
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv
```

```
…
FAIL ping.tsv.gz: content is not what the repository expects
…
RELEASE FAILED THE CHECK
```

That's why `table` asks for an `Iterable` and not for a ready-made iterator: every `for`
has to start from the beginning. And the second time, the same rows have to come out, or
else we'll write something other than what we checked. With `Pings`, they do come out
the same, because it draws its random numbers by the id of the ride. The
`everyPassGivesTheSame` test guards that.

Put the line in `Main` back and compile: `mvn -q compile`.

### More than 999 parts

Until now, `velo` cut files at 16 KiB, so that even the small dataset would have parts.
With that limit, the full dataset with its pings wouldn't build:

```
Exception in thread "main" java.lang.IllegalArgumentException: out/ping.tsv.gz: parts 1410 — more than 999
```

There are three digits in a part's name, and there are no names past `.999`. So the full
dataset has a different limit now:

```java
Release release = new Release(out, profile == Profile.FULL ? 1024 * 1024 : Parts.DEFAULT_LIMIT);
```

The rides changed along the way. They used to be in 135 parts, and now they're in three,
but the content checksum is the same, `607f3196f051e2c5…`. It's the file you cut, not
the table, and the limit has nothing to do with the data.

### How `hammerhall-data` does it

There, a class called `TableSink` takes in the rows of a table, and it has
[two modes](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/TableSink.java#L18-L23)
(the quotes are translated from Russian):

* `SORT`: "rows are collected in memory and sorted." It's "for reference data and tables
  of up to a few million rows";
* `STREAM`: "the sink writes right away and fails on the first row that's out of order."
  It's "for big tables."

And there's the price. To sort a table, you have to see all of it, and a stream sees one
row. So the rows have to arrive already in order.

In `velo`, they come ride by ride. Look at the beginning of the file again: ping 22 was
made fifteen minutes before ping 21. The first ride wasn't over yet when the second one
began. The ids of two pings can no longer tell you which one came first.

---

## Part 2. In the database, by month

### One table, fourteen partitions

Build the full dataset, check it, and load it into the `velo` database. You may still
have one from earlier articles, and it's no loss. If you keep something of your own
under that name, pick another one.

```bash
rm -rf out && java -Xmx64m -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv | tail -1
dropdb --if-exists velo
createdb velo
psql -q -d velo -v out=out -v profile=full -f schema/load.psql
```

```
…
RELEASE IS OK
…
 ping     |  2741539 | 2741539
(8 rows)
…
The database is ready.
```

Ask where the rows of `ping` really are:

```bash
psql -d velo -c "SELECT tableoid::regclass AS place, count(*) FROM ping
    GROUP BY 1 ORDER BY 1 LIMIT 4"
```

```
    place     | count
--------------+--------
 ping_2025_10 | 162654
 ping_2025_11 |  39121
 ping_2025_12 |  21186
 ping_2026_01 |  22588
(4 rows)
```

`tableoid` is a hidden column. Every row has it, and it says which table the row is
from. In `ping` itself, there isn't a single one.

A **partition** is an ordinary table that holds a piece of a big one. It's how people
keep paper receipts: a box per month, and an old month goes out by the box, not one slip
at a time. The big table stays on as the sign over the door: it takes the queries and
the inserts, and sorts the rows into partitions. There's nothing to install, partitions
are built into Postgres. The `load.psql` file doesn't know about them and loads `ping`
like any other table.

Here's what it looks like in `velo.sql`, with the long line wrapped:

```sql
CREATE TABLE ping (
    …
    CONSTRAINT ping_pkey PRIMARY KEY (id, at)
) PARTITION BY RANGE (at);
CREATE TABLE ping_2025_10 PARTITION OF ping
    FOR VALUES FROM ('2025-10-01T00:00+03:00') TO ('2025-11-01T00:00+03:00');
```

Read the boundaries like the validity periods in Article 16: the start is included, the
end isn't. Midnight here goes by the city's time, `+03:00`. By UTC, the month would
change at three in the morning.

`Ddl` writes fourteen commands like that. In the schema description, the table now has a
mark, `monthly("at")`, and the program goes by it to create a partition for every past
month of the dataset.

### When it's time to split a table

How much does all of this weigh? Put the query into a variable, since you'll need it
again:

```bash
SIZE="SELECT count(*) AS parts, pg_size_pretty(sum(pg_total_relation_size(inhrelid))) AS total
    FROM pg_inherits WHERE inhparent = 'ping'::regclass"
psql -d velo -c "$SIZE"
```

```
 parts | total
-------+--------
    14 | 244 MB
(1 row)
```

`pg_inherits` is a system list of which table is a partition of which. The size includes
the keys.

The documentation gives a rough yardstick: partitions pay off when a table is bigger
than the server's memory. Ours is a long way from that, and we split it for the sake of
the example. A hundred million rows like these would take up about 9 GB, and on many
servers that would be a different conversation. But that's a calculation: we haven't
loaded that many into Postgres. `hammerhall-data` has no partitions, and this technique
comes from the documentation.

### December 1

The dataset's "today" is December 1, 2026. The first ping of the new day arrives:

```bash
psql -d velo -c "INSERT INTO ping VALUES (2741540, 1, '2026-12-01 09:00+03', 200)"
```

```
ERROR:  no partition of relation "ping" found for row
DETAIL:  Partition key of the failing row contains (at) = (2026-12-01 06:00:00+00).
```

The time in the answer may be in a different time zone, depending on how your server is
set up. What matters is the first line: the last partition ended at midnight, and nobody
had created a new one. In a live database, every ping will be refused, starting with the
first minute of the month.

Create the partition and try again:

```bash
psql -d velo -c "CREATE TABLE ping_2026_12 PARTITION OF ping
    FOR VALUES FROM ('2026-12-01T00:00+03:00') TO ('2027-01-01T00:00+03:00')"
psql -d velo -c "INSERT INTO ping VALUES (2741540, 1, '2026-12-01 09:00+03', 200)"
```

```
CREATE TABLE
INSERT 0 1
```

⚠️ You create a partition ahead of time, by the calendar, not by the error. Postgres
won't do it for you. You need a scheduled job, and preferably one that works several
months ahead: January 1 is a bad day to remember this.

### The key no longer watches the id

In the dataset's other tables, the key is the id. Try the same thing here:

```bash
psql -d velo -c "CREATE TABLE p (id bigint PRIMARY KEY, at timestamptz NOT NULL)
    PARTITION BY RANGE (at)"
```

```
ERROR:  unique constraint on partitioned table must include all partitioning columns
DETAIL:  PRIMARY KEY constraint on table "p" lacks column "at" which is part of the partition key.
```

Postgres looks for repeats inside a partition: each one has its own index, and there's
no common one. So the key has to include the column the table was split by. That's where
`PRIMARY KEY (id, at)` comes from. Here's what it costs:

```bash
psql -d velo -c "INSERT INTO ping VALUES (1, 1, '2026-12-02 09:00+03', 200)"
psql -d velo -Atc "SELECT count(*) FROM ping WHERE id = 1"
```

```
INSERT 0 1
2
```

⚠️ There are two pings with id 1 now, and the database is happy: their times are
different. In `velo`, `RefCheck` watches over the ids, before the file is even written.
There have to be as many different ids as rows. A live database has no check like that,
and whoever hands out the ids is responsible for them.

Both December rows are made up. Get rid of them together with the partition:

```bash
psql -d velo -c "DROP TABLE ping_2026_12"
```

---

## Part 3. Getting rid of a month

### After a DELETE, the space is still taken

Hardly anyone needs old pings, but they take up space. First, see how you'd get rid of
them in an ordinary table. Put three summer months into one, day by day, and delete
July:

```bash
psql -d velo -c "CREATE TABLE summer AS SELECT * FROM ping
    WHERE at >= '2026-06-01T00:00+03:00' AND at < '2026-09-01T00:00+03:00' ORDER BY at"
SUMMER="SELECT count(*), pg_size_pretty(pg_total_relation_size('summer')) AS size FROM summer"
psql -d velo -c "$SUMMER"
psql -d velo -c "DELETE FROM summer
    WHERE at >= '2026-07-01T00:00+03:00' AND at < '2026-08-01T00:00+03:00'"
psql -d velo -c "VACUUM summer"
psql -d velo -c "$SUMMER"
```

```
SELECT 1282451
  count  | size
---------+-------
 1282451 | 74 MB
(1 row)

DELETE 439020
VACUUM
 count  | size
--------+-------
 843431 | 74 MB
(1 row)
```

A third of the rows are gone, and the table weighs the same. `DELETE` doesn't erase
rows, it marks them as deleted. **`VACUUM`** sweeps up after it, and from time to time
Postgres runs it on its own. But the swept space stays with the table, for new rows.
Only an empty tail of the file goes back to the disk, and July was in the middle.

The space isn't wasted, though. We added the whole of October to `summer`, 186,464 rows,
and the table didn't grow: October went where July had been. But if somebody else needs
the space, `DELETE` was no help.

### A partition goes as a whole

In `ping`, the same July is a separate table. You just drop it:

```bash
psql -d velo -c "DROP TABLE summer"
psql -d velo -c "DROP TABLE ping_2026_07"
psql -d velo -c "$SIZE"
```

```
DROP TABLE
DROP TABLE
 parts | total
-------+--------
    13 | 206 MB
(1 row)
```

It was 244 MB, and now it's 206. The same 439,020 rows left together with their file,
and there's nothing to sweep up after them.

🔴 `DROP TABLE` doesn't ask twice. If you aren't sure whether anyone needs the month,
take it out of the big table, but don't delete it:

```bash
psql -d velo -c "ALTER TABLE ping DETACH PARTITION ping_2026_08"
psql -d velo -Atc "SELECT count(*) FROM ping_2026_08" -c "SELECT count(*) FROM ping"
```

```
ALTER TABLE
425471
1877048
```

August is intact, all 425,471 rows of it, but it lives on its own now. You can export it
to an archive and then delete it. You can also put it back: `ATTACH PARTITION` with the
same boundaries.

⚠️ Now ask `ping` for the pings of the whole summer. Only June will answer, 417,960
rows, and the database won't say a word about the two missing months. If you've removed
a month, write that down where people read the report.

### What it costs

* **Partitions are work on a schedule.** Create one, drop another, every month.
* **You can split by only one thing.** We chose time, and that suits whoever queries and
  deletes by time. To find the pings of one ride, the database will have to look into
  every partition.
* **You can't refer to a ping by its id alone.** A foreign key from another table needs
  both the id and the time.
* **The pings weigh more than the rest of the dataset together.** Without them, the full
  release was 2.4 MB, and with them, it's 25.

🔑 A big table is never held in one piece. In the program it's a stream, in the release
it's parts, and in the database it's partitions.

---

## Part 4. The `velo-data-v2` release

### What's new

That was the last table, and the second version of the dataset is ready to hand over.
Whoever downloaded the first one will ask one thing: will my queries break? The answer
is in `SOURCE.md`, in a section of its own:

```
## New in velo-data-v2

The tables of the first version are the same down to the last row: same names, columns, and content checksums.
New: `home`, `calendar`, `message`, and `ping`. Queries written for the first version answer as before.
```

`OldTablesTest` from Article 16 guards the old tables, and since they're the same, the
queries will give the same answers. The list of new tables is up to the contract test
([Article 15](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile)), which has
gained a method. Cross `ping` out of the section and run
`mvn test -Dtest=VeloContractTest`:

```
[ERROR]   VeloContractTest.descriptionNamesWhatIsNew:89 [ping]
```

It goes red the other way around too: call a table new when it has been there all along.
Put `ping` back.

### The last chain

Let's build one database out of the whole series, with the trams next door
([Article 18](https://hammerhall.io/en/ledger/data/18-one-database)), and make a dump of
it. We'll take the medium size, it's faster:

```bash
rm -rf out && java -cp target/classes example.velo.Main out medium
python3 -I tools/check_release.py out expected/velo-data-v2-medium.tsv | tail -1
dropdb --if-exists olkhovsk
createdb olkhovsk
psql -q -d olkhovsk -v out=out -v profile=medium -f schema/base.psql
pg_dump -Fc -d olkhovsk -f target/olkhovsk.dump
createdb olkhovsk_copy
pg_restore --no-owner --exit-on-error -d olkhovsk_copy target/olkhovsk.dump
```

```
…
RELEASE IS OK
…
The database is ready.
The shared database is ready.
```

The content checksums will tell you whether everything arrived
([Article 17](https://hammerhall.io/en/ledger/data/17-change-log)):

```bash
export PGOPTIONS='-c search_path=velo'
diff <(bash tools/db_sums.sh olkhovsk) <(bash tools/db_sums.sh olkhovsk_copy) && echo 'the copy is the same'
bash tools/db_sums.sh olkhovsk_copy
unset PGOPTIONS
```

```
the copy is the same
station       16  d8741bf6c57c2029…
bike         200  62540e75e11b8dad…
rider        688  eea4198174d79aec…
ride       11875  323061964908b8ab…
home         294  a48088c812f5dc98…
calendar     638  c32b333321165f85…
message     6816  3d6ee7ac9dc89378…
ping      290840  70d6f9985749da75…
```

All eight tables matched. The dump brought along the fourteen partitions, and the link
to the trams too.

### Handing over the full dataset

What you publish is `full`, and you have to build it again, into a clean folder:

```bash
rm -rf out-full && java -Xmx64m -cp target/classes example.velo.Main out-full full
```

⚠️ The `out` folder that `check_release.py` checked won't do. The script joined the
parts, and now the whole files are sitting next to them. Whoever downloaded it would get
every big table twice.

From there on, it's the commands from
[Article 12](https://hammerhall.io/en/ledger/data/12-release), only with a different
name, `velo-data-v2`: a tag, a draft of the release, a look at the list of files, and
publishing. Leave the first version alone: other people's reports already stand on it.

You don't need the databases anymore:
`dropdb velo && dropdb olkhovsk && dropdb olkhovsk_copy` will delete them.

### What we ended up with

The first series ended with a loaded database. This one began the next day, when
something in it had changed. Here are the questions the database can answer now:

| question | what `velo` answers with | article |
|---|---|--:|
| how was it a year ago | `home`: the old isn't erased, it's closed | 16 |
| how does a copy catch up with the database | the server's log and a bookmark in it | 17 |
| how do you live next to someone else's dataset | a schema of its own, links in a separate file | 18 |
| is this a working day | `calendar`: the days are decreed, not computed | 19 |
| what did they send us that we didn't notice | `message`: the whole message | 20 |
| where do you put millions of rows | `ping`: a stream, parts, partitions | 21 |

The first version had four tables, and the second has eight. And in the old ones, not a
single row has changed.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The list of pings didn't go through in 64 MB, but it did in 512. Why isn't more
   memory the answer for a hundred million rows?
2. What does the program still keep in memory when it writes the pings as a stream?
3. The `table` method got an iterator that can be walked only once. Why did the
   references check out while the file is empty?
4. Ping 22 was made before ping 21. Why didn't the build sort them by time?
5. On the night of January 1, the database stopped accepting pings. What is it missing,
   and when should somebody have created it?
6. `ping` has two rows with id 1. Why did the key let them through?
7. A third of the rows were deleted from a table, `VACUUM` has run, and the file is the
   same size. Who will get the space?
8. Why can't you publish the folder that `check_release.py` checked as it is?

---

## What's next

The series is finished. `velo-data-v2` has history, a calendar, raw messages, and a table
with millions of rows. How to ask them questions is a subject of its own, and you
already have a dataset for it.

## Sources

* [PostgreSQL: Table Partitioning](https://www.postgresql.org/docs/current/ddl-partitioning.html):
  when to split a table, what its key is, and what a `DEFAULT` partition is, which we
  didn't talk about;
* [PostgreSQL: Routine Vacuuming](https://www.postgresql.org/docs/current/routine-vacuuming.html):
  where the space goes after a `DELETE`, and how to get it back after all;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html):
  `ATTACH` and `DETACH`, and what's locked in the meantime;
* [Java 25: Iterable](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Iterable.html):
  what a class has to be able to do to go into a `for`;
* [hammerhall-data: TableSink](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/TableSink.java#L14-L27):
  a sink for rows, with both modes side by side.

---

## The full example, with imports

This is the `velo` sandbox after Article 21. You need JDK 25, Maven, Python 3, `gzip`,
and Postgres 16 or newer with `contrib`. The commands have been run on Linux with
PostgreSQL 16.15 and 17.12, and the database ones on Windows too, in Docker, with the
`postgres:17-alpine` image. The other files come from
[Articles 1–20](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they
are.

There are three new files, and eight more to replace whole. You won't find
`schema/velo.sql` and `expected/velo-data-v2-*.tsv` here: `Ddl` writes the first, and
`freeze` writes the rest. Two files are edited in place.

In `release/SOURCE.md`, add the table to the list of files and to the sizes, each time
as the last row:

```
| `ping.tsv.gz` | pings from bikes on the move, one a minute | the `velo` generator |
```

```
| `ping` | 29460 | 290840 | 2741539 |
```

Right after the list of files, add a section:

```
## New in velo-data-v2

The tables of the first version are the same down to the last row: same names, columns, and content checksums.
New: `home`, `calendar`, `message`, and `ping`. Queries written for the first version answer as before.
```

In the same file, correct the first line under the sizes and the first line of the
"License" section:

```
Stations with their messages, bikes, home stations, and the calendar are the same in every size; riders, rides, and pings in `small` are about a hundredth of `full`,
```

```
Generated data (`bike`, `rider`, `ride`, `home`, `calendar`, `message`, `ping`) is CC0 1.0: use it anywhere, paid work included, with no need
```

In `VeloContractTest`, add a check, before the `fullIsWhatTheRepositoryExpects` method
and its comment:

```java
// fragment: VeloContractTest.java, a new method
    /** The "New in" section names exactly the tables that weren't in the first version. */
    @Test
    void descriptionNamesWhatIsNew() throws IOException {
        String old = Files.readString(Path.of("expected", "velo-data-v1-small.tsv"));
        String news = source.split("## New in " + passport.get("version") + "\n")[1].split("\n## ")[0];

        for (Table<?> t : VeloSchema.tables()) {
            boolean isNew = !old.contains("\n" + t.name() + "\t");
            assertThat(news.contains("`" + t.name() + "`")).as(t.name()).isEqualTo(isNew);
        }
    }

```

A ping and the stream of pings are new files:

```java
// src/main/java/example/velo/model/Ping.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * A ping: once a minute, a bike on the move says how far it has gone.
 *
 * @param id     id, greater than zero
 * @param rideId the ride
 * @param at     the moment of the ping (UTC)
 * @param meters meters since the start of the ride
 */
public record Ping(long id, long rideId, Instant at, int meters) {
    public Ping {
        if (id <= 0) throw new IllegalArgumentException("ping id must be > 0: " + id);
        Objects.requireNonNull(at, "at");
    }
}
```

```java
// src/main/java/example/velo/gen/Pings.java
package example.velo.gen;

import example.velo.model.Ping;
import example.velo.model.Ride;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.Duration;
import java.util.Iterator;
import java.util.List;
import java.util.NoSuchElementException;

/**
 * The pings of all rides: a stream, not a list. Only the current ride is in memory, and nobody keeps a ping
 * that has been read. Go through it as often as you like, it's always the same: randomness goes by ride id.
 */
public final class Pings implements Iterable<Ping> {
    private final Streams.Stream stream;
    private final List<Ride> rides;

    public Pings(Streams streams, List<Ride> rides) {
        this.stream = streams.stream("ping");
        this.rides = rides;
    }

    @Override
    public Iterator<Ping> iterator() {
        return new Iterator<>() {
            private final Iterator<Ride> next = rides.iterator();
            private Ride ride;
            private SplitMix64 random;
            private int minutes; // how many pings the ride has
            private int minute;  // how many of them are already out
            private int meters;
            private long id;

            @Override
            public boolean hasNext() {
                while (minute == minutes) { // the ride is over: take the next one
                    if (!next.hasNext()) return false;
                    ride = next.next();
                    random = stream.at(ride.id());
                    // abs: a ride with a planted error ends before it starts, but the bike did go somewhere
                    minutes = (int) Duration.between(ride.startedAt(), ride.endedAt()).abs().toMinutes();
                    minute = 0;
                    meters = 0;
                }
                return true;
            }

            @Override
            public Ping next() {
                if (!hasNext()) throw new NoSuchElementException();
                minute++;
                meters += random.between(120, 320); // 7 to 19 km/h
                return new Ping(++id, ride.id(), ride.startedAt().plusSeconds(60L * minute), meters);
            }
        };
    }
}
```

The schema description has learned to split a table by month:

```java
// src/main/java/example/velo/schema/Table.java
package example.velo.schema;

import java.util.List;
import java.util.stream.Collectors;

/**
 * A table description: {@code CREATE TABLE}, the file header, and every row of the file are written from it.
 * The first column is the row's id, the primary key.
 *
 * @param rules the rules the database enforces itself, apart from keys and references
 * @param month the column with the moment that splits the table by month in the database, or {@code null}
 */
public record Table<T>(String name, String about, List<Column<T>> columns, List<Rule> rules, String month) {
    public Table {
        columns = List.copyOf(columns);
        rules = List.copyOf(rules);
    }

    /** A table with no rules of its own. */
    public Table(String name, String about, List<Column<T>> columns) {
        this(name, about, columns, List.of());
    }

    /** A table with rules, but in one piece. */
    public Table(String name, String about, List<Column<T>> columns, List<Rule> rules) {
        this(name, about, columns, rules, null);
    }

    /** The same table, but with a partition per month in the database. */
    public Table<T> monthly(String column) {
        return new Table<>(name, about, columns, rules, column);
    }

    /** The first line of the TSV file: the column names. */
    public String header() {
        return columns.stream().map(Column::name).collect(Collectors.joining("\t"));
    }

    /** A line of the TSV file: the values in the same order as in the header. */
    public String line(T row) {
        return columns.stream().map(c -> c.text(row)).collect(Collectors.joining("\t"));
    }
}
```

```java
// src/main/java/example/velo/schema/Ddl.java
package example.velo.schema;

import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

/**
 * {@code CREATE TABLE} from the schema description. To update the file in the repository:
 * {@code java -cp target/classes example.velo.schema.Ddl schema/velo.sql}
 */
public final class Ddl {
    /** Where the schema file lives in the repository. */
    public static final Path FILE = Path.of("schema", "velo.sql");

    private Ddl() {
    }

    public static void main(String[] args) throws IOException {
        Path file = args.length > 0 ? Path.of(args[0]) : FILE;
        // we write the file ourselves, not through ">": on Windows the console would change the encoding
        Files.writeString(file, script(VeloSchema.tables()));
        System.out.println(file + ": tables " + VeloSchema.tables().size());
    }

    /** The whole schema file: tables in the order of the description. */
    public static String script(List<Table<?>> tables) {
        StringBuilder sql = new StringBuilder("""
                -- Schema of the velo dataset. Written by the Ddl program from VeloSchema: don't edit by hand.
                """);
        Set<String> extensions = new TreeSet<>();
        for (Table<?> t : tables) {
            for (Rule r : t.rules()) if (r.extension() != null) extensions.add(r.extension());
        }
        for (String e : extensions) {
            // the schema is named outright: otherwise the extension would land wherever search_path points
            sql.append("CREATE EXTENSION IF NOT EXISTS ").append(e).append(" WITH SCHEMA public;\n");
        }
        Set<String> known = new HashSet<>();
        for (Table<?> t : tables) {
            known.add(t.name()); // a table may refer to itself too
            for (Column<?> c : t.columns()) {
                if (c.ref() != null && !known.contains(c.ref())) {
                    throw new IllegalArgumentException(
                            t.name() + "." + c.name() + ": table " + c.ref() + " is not described above");
                }
            }
            sql.append('\n').append(createTable(t));
        }
        return sql.toString();
    }

    /** One table and the comments on it. */
    static String createTable(Table<?> t) {
        List<String> lines = new ArrayList<>();
        List<String> comments = new ArrayList<>();
        comments.add("COMMENT ON TABLE %s IS '%s';\n".formatted(t.name(), t.about()));
        for (Column<?> c : t.columns()) {
            // the first column is the key; only a column described that way may be empty
            boolean key = lines.isEmpty() && t.month() == null; // with partitions, the key goes below
            String rule = key ? " PRIMARY KEY" : c.optional() ? "" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        String end = ";\n";
        if (t.month() != null) {
            // Postgres checks uniqueness inside a partition, so the time column has to be part of the key
            lines.add("    CONSTRAINT %s_pkey PRIMARY KEY (%s, %s)".formatted(
                    t.name(), t.columns().getFirst().name(), t.month()));
            end = " PARTITION BY RANGE (" + t.month() + ");\n" + months(t.name());
        }
        for (Rule r : t.rules()) lines.add("    CONSTRAINT " + r.name() + " " + r.sql());
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n)" + end
                + String.join("", comments);
    }

    /** A partition for each past month of the dataset; a month goes by the city's time. */
    private static String months(String table) {
        StringBuilder sql = new StringBuilder();
        for (LocalDate m = Period.VELO.from(); m.isBefore(Period.VELO.now()); m = m.plusMonths(1)) {
            String name = table + "_" + m.toString().substring(0, 7).replace('-', '_'); // ping_2025_10
            sql.append("CREATE TABLE %s PARTITION OF %s FOR VALUES FROM ('%s') TO ('%s');\n".formatted(
                    name, table, midnight(m), midnight(m.plusMonths(1))));
        }
        return sql.toString();
    }

    private static String midnight(LocalDate day) {
        return day.atStartOfDay().atOffset(Period.ZONE).toString(); // 2025-10-01T00:00+03:00
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
import example.velo.model.Message;
import example.velo.model.Ping;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
import static example.velo.schema.ColType.JSON;
import static example.velo.schema.ColType.MOMENT;
import static example.velo.schema.ColType.MONEY;
import static example.velo.schema.ColType.TEXT;

/** The bike share schema: the only place that says which tables and columns the dataset has. */
public final class VeloSchema {
    private VeloSchema() {
    }

    public static final Table<Station> STATION = new Table<>("station", "Bike share stations", List.of(
            Column.of("id", INT, "Station id at the source", Station::id),
            Column.of("name", TEXT, "Name", Station::name),
            Column.of("lat", DOUBLE, "Latitude, degrees", Station::lat),
            Column.of("lon", DOUBLE, "Longitude, degrees", Station::lon),
            Column.of("docks", INT, "How many bikes the rack holds", Station::docks)));

    public static final Table<Bike> BIKE = new Table<>("bike", "Bikes", List.of(
            Column.of("id", BIGINT, "Bike id", Bike::id),
            Column.of("kind", TEXT, "Kind: classic or electric", b -> b.kind().code()),
            Column.of("home_station_id", INT, "Home station on the day of purchase", Bike::homeStation)
                    .ref("station"),
            Column.of("since", DATE, "In the bike share since", Bike::since)));

    public static final Table<Rider> RIDER = new Table<>("rider", "Riders", List.of(
            Column.of("id", BIGINT, "Rider id", Rider::id),
            Column.of("name", TEXT, "Name, invented", Rider::name),
            Column.of("joined", DATE, "Sign-up day", Rider::joined)));

    public static final Table<Ride> RIDE = new Table<>("ride", "Rides", List.of(
            Column.of("id", BIGINT, "Ride id", Ride::id),
            Column.of("bike_id", BIGINT, "Bike", Ride::bikeId).ref("bike"),
            Column.of("rider_id", BIGINT, "Rider", Ride::riderId).ref("rider"),
            Column.of("from_station_id", INT, "Taken at", Ride::fromStation).ref("station"),
            Column.of("to_station_id", INT, "Returned at", Ride::toStation).ref("station"),
            Column.of("started_at", MOMENT, "Start, UTC", Ride::startedAt),
            Column.of("ended_at", MOMENT, "End, UTC", Ride::endedAt),
            Column.of("price", MONEY, "Price with VAT, rubles", Ride::priceKop)));

    public static final Table<Home> HOME = new Table<>("home", "History of home stations", List.of(
            Column.of("id", BIGINT, "Record id", Home::id),
            Column.of("bike_id", BIGINT, "Bike", Home::bikeId).ref("bike"),
            Column.of("station_id", INT, "Home station", Home::station).ref("station"),
            Column.of("valid_from", DATE, "First day, included", Home::from),
            Column.of("valid_to", DATE, "End day, excluded; empty means no end", Home::to)
                    .orNull()),
            List.of(
                    Rule.of("home_days", "CHECK (valid_to > valid_from)"),
                    // one bike's validity periods don't overlap
                    Rule.of("home_once", "EXCLUDE USING gist (bike_id WITH =,"
                            + " daterange(valid_from, valid_to) WITH &&)").with("btree_gist")));

    public static final Table<CalendarDay> CALENDAR = new Table<>("calendar",
            "Work calendar", List.of(
            Column.of("id", BIGINT, "Row id", CalendarDay::id),
            Column.of("country", TEXT, "Country, ISO 3166-1, two letters", CalendarDay::country),
            Column.of("day", DATE, "Day", CalendarDay::day),
            Column.of("kind", TEXT, "Kind of day: " + dayKinds(", "), d -> d.kind().code()),
            Column.of("basis", TEXT, "What set it; empty for an ordinary day", CalendarDay::basis).orNull()),
            List.of(
                    Rule.of("calendar_once", "UNIQUE (country, day)"),
                    Rule.of("calendar_country", "CHECK (country ~ '^[A-Z]{2}$')"),
                    Rule.of("calendar_kind", "CHECK (kind IN ('" + dayKinds("', '") + "'))")));

    public static final Table<Message> MESSAGE = new Table<>("message", "Station messages", List.of(
            Column.of("id", BIGINT, "Message id", Message::id),
            Column.of("station_id", INT, "Station", Message::station).ref("station"),
            Column.of("received_at", MOMENT, "When it arrived, UTC", Message::receivedAt),
            Column.of("faulty", INT, "How many locks are faulty", Message::faulty),
            Column.of("body", JSON, "The whole message, as it came", Message::body)),
            List.of(Rule.of("message_object", "CHECK (jsonb_typeof(body) = 'object')")));

    public static final Table<Ping> PING = new Table<>("ping", "Pings: one per minute of a ride", List.of(
            Column.of("id", BIGINT, "Ping id", Ping::id),
            Column.of("ride_id", BIGINT, "Ride", Ping::rideId).ref("ride"),
            Column.of("at", MOMENT, "Moment, UTC", Ping::at),
            Column.of("meters", INT, "Meters since the start of the ride", Ping::meters))).monthly("at");

    /** The kinds of day with a separator: from the enum, not typed by hand. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * All tables; a table that is referenced comes before the one that references it. New ones go at the end:
     * the first four are the same as in {@code velo-data-v1}, down to the last row.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR, MESSAGE, PING);
    }
}
```

The release takes a stream, and the build, the load, and the comparison take an eighth
table:

```java
// src/main/java/example/velo/release/Release.java
package example.velo.release;

import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.io.TsvGzWriter;
import example.velo.passport.Passport;
import example.velo.schema.Table;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Stream;

/** The release folder: tables (large ones in parts), {@code manifest.json}, the license, and the sources. */
public final class Release {
    /** The texts of the release; they live in the repository, in the {@code release} folder. */
    static final List<String> TEXTS = List.of("LICENSE", "SOURCE.md");

    private final Path dir;
    private final long partLimit;
    private final RefCheck refs = new RefCheck();
    private final List<Manifest.TableFile> files = new ArrayList<>();

    /** Starts a release. The folder must be empty: a stray part could be left over from the last build. */
    public Release(Path dir, long partLimit) throws IOException {
        Files.createDirectories(dir);
        try (Stream<Path> old = Files.list(dir)) {
            if (old.findAny().isPresent()) throw new IllegalStateException("folder not empty: " + dir);
        }
        this.dir = dir;
        this.partLimit = partLimit;
    }

    /**
     * Checks the references, writes the table, and splits the file if it's big. Reads the rows twice, never
     * collects them, so a list isn't required: anything that can start from the beginning will do.
     */
    public <T> Manifest.TableFile table(Table<T> table, Iterable<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow(); // a dataset with a broken reference never gets to disk
        TsvGzWriter.Info i = TsvGzWriter.write(dir, table, rows);
        List<String> parts = Parts.split(dir.resolve(i.file()), partLimit).stream()
                .map(p -> p.getFileName().toString()).toList();
        var file = new Manifest.TableFile(i.file(), i.table(), i.rows(), i.bytes(),
                i.sha256(), i.sha256Tsv(), parts);
        files.add(file);
        return file;
    }

    /** The check before the manifest: the folder has everything else, and the text is the second argument. */
    public interface LastCheck {
        void orThrow(Path dir, String manifest) throws IOException;
    }

    /**
     * Puts in the texts, asks the last check, writes the manifest. The manifest goes last: if it is there,
     * the release is complete and checked.
     */
    public Manifest finish(Passport passport, Profile profile, long seed, LastCheck last) throws IOException {
        for (String text : TEXTS) Files.copy(Path.of("release", text), dir.resolve(text));
        Manifest m = new Manifest(passport.get("code"), passport.get("version"), profile.code(), seed,
                List.copyOf(files));
        last.orThrow(dir, m.toJson()); // if it refuses, there is no manifest: the release is unfinished
        m.write(dir);
        return m;
    }

    /** How many references were checked. */
    public long checkedRefs() {
        return refs.checked();
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.HistoryCheck;
import example.velo.check.Invariants;
import example.velo.check.PublicNames;
import example.velo.gen.Calendar;
import example.velo.gen.Ids;
import example.velo.gen.Messages;
import example.velo.gen.Pings;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.CalendarDay;
import example.velo.model.Message;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
import example.velo.random.Streams;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.release.Parts;
import example.velo.release.Release;
import example.velo.schema.VeloSchema;
import example.velo.source.CalendarSource;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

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
        HistoryCheck.orThrow(data.bikes(), data.homes());
        System.out.println("home records " + data.homes().size() + ": no gaps, no overlaps");
        // the calendar isn't random and doesn't depend on the size: it's the same for every dataset we build
        List<CalendarDay> calendar = Calendar.generate(Period.VELO.from(), Period.VELO.to(),
                CalendarSource.days());
        List<Message> messages = Messages.generate(new Streams(SEED), new Ids(), data.stations(),
                Period.VELO);

        // full has millions of pings: with parts of 16 KiB there would be more than 999
        Release release = new Release(out, profile == Profile.FULL ? 1024 * 1024 : Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
        print(release.table(VeloSchema.MESSAGE, messages));
        print(release.table(VeloSchema.PING, new Pings(new Streams(SEED), data.rides())));
        System.out.println("references checked " + release.checkedRefs());
        // names go last: we check everything that the person downloading will see
        Manifest manifest = release.finish(passport, profile, SEED, PublicNames::orThrow);
        System.out.println("no internal names");
        return manifest;
    }

    private static void print(Manifest.TableFile f) {
        System.out.printf("%-16s %7d rows, parts %d, content %.16s…%n",
                f.name(), f.rows(), f.parts().size(), f.sha256Tsv());
    }
}
```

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
\setenv EXPECTED expected/velo-data-v2-:profile.tsv

BEGIN;
\ir velo.sql

-- the order is as in the schema: tables that are referred to come first
\copy station FROM PROGRAM 'gzip -dc "$OUT/station.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy bike FROM PROGRAM 'gzip -dc "$OUT/bike.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy rider FROM PROGRAM 'gzip -dc "$OUT/rider.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ride FROM PROGRAM 'gzip -dc "$OUT/ride.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy home FROM PROGRAM 'gzip -dc "$OUT/home.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy calendar FROM PROGRAM 'gzip -dc "$OUT/calendar.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy message FROM PROGRAM 'gzip -dc "$OUT/message.tsv.gz"' WITH (FORMAT text, HEADER true)
\copy ping FROM PROGRAM 'gzip -dc "$OUT/ping.tsv.gz"' WITH (FORMAT text, HEADER true)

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
    UNION ALL SELECT 'ride', count(*) FROM ride
    UNION ALL SELECT 'home', count(*) FROM home
    UNION ALL SELECT 'calendar', count(*) FROM calendar
    UNION ALL SELECT 'message', count(*) FROM message
    UNION ALL SELECT 'ping', count(*) FROM ping) l ON l.name = e.name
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

```bash
#!/usr/bin/env bash
# tools/db_sums.sh
# Checksums of the tables in a database: row counts and the sha256 of the content in id order. The same rows
# give the same checksum, whichever database they are in. Usage: bash tools/db_sums.sh DATABASE
set -euo pipefail
export PGTZ=UTC PGCLIENTENCODING=UTF8          # or moments and accents would depend on the machine
for t in station bike rider ride home calendar message ping; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Tests, a new one and an old one with one new method:

```java
// src/test/java/example/velo/gen/PingsTest.java
package example.velo.gen;

import example.velo.model.Ping;
import example.velo.model.Ride;
import example.velo.random.Streams;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.util.AbstractList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;

import static org.assertj.core.api.Assertions.assertThat;

class PingsTest {
    private static final List<Ride> RIDES = VeloData.generate(42, Period.VELO, Profile.SMALL).rides();
    private static final Pings PINGS = new Pings(new Streams(42), RIDES);

    private static List<Ping> read(Iterable<Ping> pings) {
        return StreamSupport.stream(pings.spliterator(), false).toList();
    }

    /** The stream is read twice, to check and to write. If they differed, we'd write unchecked rows. */
    @Test
    void everyPassGivesTheSame() {
        assertThat(read(PINGS)).isEqualTo(read(PINGS)).hasSizeGreaterThan(20_000);
    }

    @Test
    void onePingAMinute() {
        Map<Long, List<Ping>> byRide = read(PINGS).stream().collect(Collectors.groupingBy(Ping::rideId));

        for (Ride r : RIDES) {
            List<Ping> own = byRide.get(r.id());
            assertThat(own).hasSize((int) Duration.between(r.startedAt(), r.endedAt()).abs().toMinutes());
            for (int i = 0; i < own.size(); i++) {
                assertThat(own.get(i).at()).isEqualTo(r.startedAt().plusSeconds(60L * (i + 1)));
                if (i > 0) assertThat(own.get(i).meters()).isGreaterThan(own.get(i - 1).meters());
            }
        }
    }

    /** For the first hundred pings, only the first rides are read, not all of them. */
    @Test
    void ridesAreReadOneByOne() {
        AtomicInteger asked = new AtomicInteger();
        List<Ride> counting = new AbstractList<>() {
            @Override
            public Ride get(int index) {
                asked.incrementAndGet();
                return RIDES.get(index);
            }

            @Override
            public int size() {
                return RIDES.size();
            }
        };
        Iterator<Ping> pings = new Pings(new Streams(42), counting).iterator();
        for (int i = 0; i < 100; i++) pings.next();

        assertThat(asked.get()).isLessThan(20); // the shortest ride is five minutes
    }

    @Test
    void ridesWithoutPingsAreSkipped() {
        assertThat(read(new Pings(new Streams(42), List.of()))).isEmpty();
    }
}
```

```java
// src/test/java/example/velo/schema/DdlTest.java
package example.velo.schema;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class DdlTest {

    /** Changed the description? Update the file: it is in the repository, databases are created from it. */
    @Test
    void schemaFileIsUpToDate() throws IOException {
        assertThat(Files.readString(Ddl.FILE))
                .as("update it: java -cp target/classes example.velo.schema.Ddl")
                .isEqualTo(Ddl.script(VeloSchema.tables()));
    }

    @Test
    void createTableComesFromTheDescription() {
        Table<Integer> table = new Table<>("shift", "Shifts", List.of(
                Column.of("id", ColType.INT, "Id", n -> n),
                Column.<Integer>of("station_id", ColType.INT, "Where", n -> n).ref("station")));

        assertThat(Ddl.createTable(table)).isEqualTo("""
                CREATE TABLE shift (
                    id integer PRIMARY KEY,
                    station_id integer NOT NULL REFERENCES station (id)
                );
                COMMENT ON TABLE shift IS 'Shifts';
                COMMENT ON COLUMN shift.id IS 'Id';
                COMMENT ON COLUMN shift.station_id IS 'Where';
                """);
    }

    /** Only a column described that way may be empty, and a table rule keeps its name in the table. */
    @Test
    void optionalColumnAndRule() {
        Table<Integer> table = new Table<>("shift", "Shifts", List.of(
                Column.of("id", ColType.INT, "Id", n -> n),
                Column.<Integer>of("ends", ColType.DATE, "End", n -> null).orNull()),
                List.of(Rule.of("shift_ends", "CHECK (ends > DATE '2025-01-01')").with("btree_gist")));

        assertThat(Ddl.createTable(table)).startsWith("""
                CREATE TABLE shift (
                    id integer PRIMARY KEY,
                    ends date,
                    CONSTRAINT shift_ends CHECK (ends > DATE '2025-01-01')
                );
                """);
        assertThat(Ddl.script(List.of(table)))
                .contains("CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;");
    }

    /** A table by months: the time column is in the key, and there are as many partitions as past months. */
    @Test
    void monthlyTableIsSplit() {
        String sql = Ddl.createTable(VeloSchema.PING);

        assertThat(sql).contains("""
                    CONSTRAINT ping_pkey PRIMARY KEY (id, at)
                ) PARTITION BY RANGE (at);
                CREATE TABLE ping_2025_10 PARTITION OF ping FOR VALUES FROM ('2025-10-01T00:00+03:00') TO"""
                + " ('2025-11-01T00:00+03:00');\n");
        assertThat(sql.lines().filter(l -> l.contains(" PARTITION OF "))).hasSize(14);
        assertThat(sql).contains("ping_2026_11").doesNotContain("ping_2026_12"); // December is yet to come
    }

    @Test
    void referenceToUnknownTableIsRefused() {
        // rides refer to bikes, and the list has no bikes
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: table bike is not described above");
    }
}
```
