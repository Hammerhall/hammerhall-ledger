# Change history: why `UPDATE` rewrites the past

> "When Data Changes" · Article 16 · 30 min read
>
> **Who it's for.** You edit database rows in place, and the report for last
> month gives a different answer today. To follow along, you'll need JDK 25,
> Maven, Python 3, the `velo` sandbox after
> [Article 15](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile),
> and Postgres 16 or newer with `contrib` (on Ubuntu and in the Docker image
> it's already there).
>
> **What's inside.** A table where the past stays put. A rule that makes
> Postgres itself refuse a second record for the same days. And a gap in the
> history: the database won't notice it, so you'll need a check of your own.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why remember how it was

How many bikes called Tech Park their home station on October 15, 2025? That day, the
database had an answer: none. Today, a little over a year later, you send the same query
to the same database, and it says five.

Nobody lost any rows, and there's nothing wrong with the query. But over that year,
bikes were moved from station to station, and every move was recorded like this:

```sql
UPDATE bike SET home_station_id = 15 WHERE id = 59;
```

Station 15 is Tech Park. Bike 59 was moved there on November 1 of that year, and the new
station went right on top of the old one. Where the bike belonged before is no longer
written anywhere in the database. So the October report takes the November station and
doesn't mention it.

If you came for one answer, here it is. Don't change the row: add a new one next to it.
Give every row a first day and an end day, and let the old one end on the same day the
next one starts. The question "how was it on October 15" will find the row that was in
effect on October 15. And making sure that two rows never argue about the same day is a
job for the database itself.

We'll try this on `velo`, a data generator for an invented bike share in the city of
Olkhovsk. Its database has already been built and loaded into Postgres
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)). There's no
bike share in `hammerhall-data`: it's an example for the article. The complete files are
in "The full example" at the end. The `import` lines are there too: the short snippets
leave them out.

---

## Part 1. Where the past goes

### A dataset where bikes get moved

Every bike belongs to a station, its **home station**. Until now, `velo` knew one home
station per bike: the one it was given on the day it was bought. From now on, on the
first of every month, about four bikes in a hundred are moved to another station, and
the generator remembers every move.

Take the files from "The full example" and put them into `velo`. In
`dataset.properties`, set `version=velo-data-v2`; Part 4 is about the new version. Then
build the dataset and load it into a new database:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
rm -rf out && java -cp target/classes example.velo.Main out small freeze
python3 -I tools/check_release.py out
createdb velo_v2
psql -q -d velo_v2 -v out=out -v profile=small -f schema/load.psql
```

```
schema/velo.sql: tables 5
velo-data-v2: inputs checked 1
…
home records 294: no gaps, no overlaps
…
home.tsv.gz          294 rows, parts 0, content a5de2a83bd688fce…
…
RELEASE IS OK
…
 home    |      294 |    294
(5 rows)
…
The database is ready.
```

You know these commands from the first series. `Ddl` rewrote the schema file, and
`freeze` wrote the expectations: what the dataset of the new version has to be. The
script checked the `out` folder, and `load.psql` loaded it into the database. What's new
is the fifth table, `home`. Your content checksum
([Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)) will come out the
same.

Open a second terminal window next to this one, and the database in it: `psql velo_v2`.
That's where the SQL commands go, and the output is under each one.

### Overwrite it and ask again

Two columns of the `bike` table matter here. `since` is the day the bike went into
service, and `home_station_id` still holds the station it was given when it was bought.
Let's put the current station there instead. A year of ordinary `UPDATE`s would have done
exactly that. We'll wrap the edit in a transaction, and `ROLLBACK` at the end will undo
it:

```sql
BEGIN;
SELECT count(*) FROM bike WHERE home_station_id = 15 AND since <= DATE '2025-10-15';

UPDATE bike SET home_station_id = home.station_id
FROM home
WHERE home.bike_id = bike.id AND home.valid_to IS NULL
  AND home.station_id <> bike.home_station_id;

SELECT count(*) FROM bike WHERE home_station_id = 15 AND since <= DATE '2025-10-15';
ROLLBACK;
```

```
BEGIN
 count
-------
     0
(1 row)

UPDATE 74
 count
-------
     5
(1 row)

ROLLBACK
```

Look at the two counts. It's one query with two answers: 0 before the edit, 5 after. The
current stations come from the `home` table, and we'll get to it in Part 2.

⚠️ The database made no mistake and gave no warning. To it, these are 74 ordinary edits.
Now a report printed a year ago disagrees with the database, and there's nothing left to
prove that the report is right.

### Four ways to treat the old value

The ways to store something that changes were described long ago, and each has a number.
The numbers come from Ralph Kimball's work on data warehouses:

| number | what happens to the old value | where we have it |
|--:|---|---|
| 0 | the first one is kept, new ones aren't written | `bike.home_station_id`: the station on the day of purchase |
| 1 | it's overwritten | the `UPDATE` we rolled back |
| 2 | it stays, and the new one is added as a row | the `home` table |
| 3 | it goes to the next column, "previous station" | nowhere |

To find the second way in a search engine, type SCD2: slowly changing dimension, type 2.
It's the one you need when people ask about the past.

The others aren't wrong. Type 0 tells you honestly where the bike started. Type 3
remembers one step back. And type 1 is fine when the old value was never true: a typo in
a station's name gets overwritten, and there's no reason to keep it.

🔑 You don't rewrite the past. You add to it.

---

## Part 2. Records with dates

### Five rows instead of one

See what `home` knows about bike 12:

```sql
SELECT * FROM home WHERE bike_id = 12 ORDER BY id;
```

```
 id  | bike_id | station_id | valid_from |  valid_to
-----+---------+------------+------------+------------
  12 |      12 |          9 | 2025-10-01 | 2025-12-01
 207 |      12 |          8 | 2025-12-01 | 2026-04-01
 228 |      12 |         13 | 2026-04-01 | 2026-06-01
 241 |      12 |          5 | 2026-06-01 | 2026-07-01
 252 |      12 |         10 | 2026-07-01 |
(5 rows)
```

It was bought on October 1, 2025, and station 9 became its home. It has been moved four
times since, and not one of the earlier stations is gone.

Each row here is a **version**: a station and its **validity period**, the days on which
it's true. `valid_from` is the first day, and `valid_to` is the day the period ended. The
last row has no end, because the next move isn't planned yet. There's one bike, but five
ids in the `id` column: an id belongs to a version.

In the generator, a move takes a few lines in the `Homes` class:

```java
int i = open.get(b.id());
Home old = out.get(i);
out.set(i, old.closed(day));       // the old one ends on the same day…
open.put(b.id(), out.size());
out.add(new Home(ids.next("home"), b.id(), other(stations, old.station(), r),
        day, null));               // …as the new one starts
```

`open` is a `Map` that remembers where in the list each bike's latest record is. Look at
`day`: it's there twice, as the end of the old record and the start of the new one. The
`closed` method gives a record its end. That's called **closing a record**, and nothing
else in it ever changes.

### The end day isn't included

On June 1, 2026, bike 12 was moved from station 13 to station 5. The date `2026-06-01`
ended up in two rows. So where did the bike belong that day?

To station 5. The first day is part of the period, and the end day isn't. The short way
to write that is with brackets: `[2026-04-01,2026-06-01)`. A square one means the
boundary is included, and a round one means it isn't.

It's tempting to write it the way people write vacations: "through May 31." But then you
have to add a day at every seam, and sooner or later somebody will forget to. With our
periods, a seam is checked with a plain equals sign.

⚠️ Agree on this once, and for everyone. If we had read the end day as included, the bike
share would have had 193 bikes on November 1, 2026. It has 180: the thirteen that were
moved that day would have counted at both stations.

### The same question, asked of the history

Postgres has a ready-made type for a period like this, a **range**: both boundaries in
one value. The `daterange` function builds a range of dates. Its default brackets are the
same as ours, and it reads an empty boundary as "no limit." The `@>` operator checks
whether a day falls inside the range:

```sql
SELECT count(*) FROM home
WHERE station_id = 15 AND daterange(valid_from, valid_to) @> DATE '2025-10-15';
```

```
 count
-------
     0
(1 row)
```

None again, just as the database said back in October. Put July 1, 2026, into the query,
and Tech Park has 2 bikes. Put in December 1, and it has 6. The answer depends on the day
you ask about, not on the day you ask.

### Empty doesn't mean "today"

⚠️ It's so easy to read an empty `valid_to` as "in effect now." Let's check that against
the numbers. The dataset's "today" is December 1, 2026: everything before it has already
happened, and everything after it is a plan. The dataset has 200 records with no end, but
180 bikes in service. Twenty more have been bought and given a home station, but they
won't arrive until April 1, 2027. Their records have no end yet, and no beginning yet
either.

That's also why `home` has no "current" column. Kimball recommends one, and
`hammerhall-data` does have it in places. That's how the
[fee history of the crypto exchange](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/schema/schema-tables.sql#L207-L216)
works: its periods are `[from, to)` too, with `is_current` next to them. For a release,
that's correct and convenient, because a release has one "today" forever. In a live
database, a flag like that goes stale all by itself. April 1 will come, the bikes will
arrive, and the twenty flags will stay as they were until somebody fixes them.

### Empty in the file

Until now, `velo` had no empty values at all, and the schema said `NOT NULL` everywhere.
Now there's one column that may stay empty. In the schema description
([Article 3](https://hammerhall.io/en/ledger/data/3-one-schema)), `orNull` says so:

```java
Column.of("valid_to", DATE, "End day, excluded; empty means no end", Home::to)
        .orNull()
```

In a release file, an empty value needs a mark of its own. `COPY`, the command Postgres
reads tables with, expects `\N`. Here's the last record of bike 12:

```bash
gzip -dc out/home.tsv.gz | sed -n '253p'
```

```
252	12	10	2026-07-01	\N
```

⚠️ You can't just leave nothing between the tabs. With a date, the load will stop with
the error `invalid input syntax for type date: ""`. Text is worse: it will load silently
as an empty string, and "unknown" will turn into "known to be empty."

---

## Part 3. What the database guards and what it doesn't

### Two records for the same days

On December 5, bike 12 is moved to Tech Park. The new record went in, but somebody forgot
to close the old one:

```sql
INSERT INTO home VALUES (295, 12, 15, DATE '2026-12-05', NULL);
```

```
ERROR:  conflicting key value violates exclusion constraint "home_once"
DETAIL:  Key (bike_id, daterange(valid_from, valid_to))=(12, [2026-12-05,)) conflicts with existing key (bike_id, daterange(valid_from, valid_to))=(12, [2026-07-01,)).
```

Postgres refused and showed both records: the new one and the one it ran into. The
`home_once` rule is part of the table itself. Here's the end of the table in `velo.sql`:

```sql
    valid_from date NOT NULL,
    valid_to date,
    CONSTRAINT home_days CHECK (valid_to > valid_from),
    CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&)
);
```

`CHECK` looks at one row: the end has to come after the start. It lets an empty end
through, because there's nothing to compare.

**`EXCLUDE`** looks at pairs of rows. Read it like this: there can't be two rows where
the bike is the same (`=`) and the periods overlap (`&&`). The familiar `UNIQUE` wouldn't
have helped. It catches equal values, and here the dates are different, yet both records
still lay claim to December 6.

### The `btree_gist` extension

`EXCLUDE` relies on a GiST index. An index like that knows how to compare ranges, but not
ordinary numbers like a bike's id. In a new, empty database, Postgres won't create a
table like this:

```
ERROR:  data type bigint has no default operator class for access method "gist"
```

The missing piece comes with an **extension**, an add-on for Postgres that you switch on
separately in each database. We need `btree_gist`. It's in `contrib`, the set of add-ons
that ships with Postgres itself, so there's nothing to download. The first command in
`velo.sql` switches it on:

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
```

You don't have to be a superuser for that: the `CREATE` privilege on the database is
enough. The extension and both rules go into a dump
([Article 15](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile)) along with
the table.

### Moving a bike the right way

First close the old record, then open the new one:

```sql
BEGIN;
UPDATE home SET valid_to = DATE '2026-12-05' WHERE bike_id = 12 AND valid_to IS NULL;
INSERT INTO home VALUES (295, 12, 15, DATE '2026-12-05', NULL);
COMMIT;
SELECT * FROM home WHERE bike_id = 12 AND id >= 252 ORDER BY id;
```

```
BEGIN
UPDATE 1
INSERT 0 1
COMMIT
 id  | bike_id | station_id | valid_from |  valid_to
-----+---------+------------+------------+------------
 252 |      12 |         10 | 2026-07-01 | 2026-12-05
 295 |      12 |         15 | 2026-12-05 |
(2 rows)
```

The `UPDATE` hasn't gone away, but now it writes to one field, and that field was empty.
You can't swap the two commands. `EXCLUDE` checks each one right away, without waiting
for `COMMIT`, and it will answer the `INSERT` with the same error.

⚠️ The transaction is a must here. If the connection drops between the two commands and
there's no transaction, the old record stays closed and the new one never appears. The
bike belongs nowhere, and nobody will find out. The next experiment shows why.

### A gap

Imagine a typo: the new record was given December 10 as its start instead of December 5.

```sql
UPDATE home SET valid_from = DATE '2026-12-10' WHERE id = 295;
```

```
UPDATE 1
```

The old record ended on December 5, and the next one started on December 10. For five
days, the bike has no home station at all. And the database answered exactly the way it
answers a correct edit.

⚠️ `EXCLUDE` compares rows with each other. A gap is a place where there's no row, and the
rule has nothing to compare.

Put December 5 back with the same command. In `velo`, the build itself looks for mistakes
like this, before any files are written. The `HistoryCheck` class goes through a bike's
records and requires each one to start on the day the one before it ended. Let's test the
check too. In `Homes`, close the old record a day earlier:

```java
// fragment: Homes.java, "ended yesterday, started today"
out.set(i, old.closed(day.minusDays(1)));
```

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalStateException: home station history: errors 76, first: bike 5: gap from 2026-07-31 to 2026-08-01
```

Every bike that had ever been moved got an error, and there are exactly 76 of those. A
history like this won't make it into a release. Put the line back and compile the code
again: `mvn -q compile`.

A live database has no generator. There, you'll have to check the seams separately, on a
schedule: the database won't remind you. Here's who is responsible for what:

| what happened | who will notice |
|---|---|
| the end is before the start | the database, `home_days` |
| two records for one day | the database, `home_once` |
| there's no station with that id | the database, the foreign key |
| a gap between records | only `HistoryCheck` |
| the bike was taken away and nobody recorded it | nobody |

### How `hammerhall-data` does it

Next to the airline ticket dataset there, you'll find the generator of Postgres Pro's
demo database (Postgres Professional, MIT license). One of its tables stores the
validity period as a range right away, in the `validity` column, and
[the same rule guards it](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/air/gen/tables.sql#L366-L368):

```sql
-- fragment: hammerhall-data, air/gen/tables.sql
-- TODO: waiting for PG18
-- PRIMARY KEY (route_no, validity WITHOUT OVERLAPS)
EXCLUDE USING gist(route_no with =, validity with &&),
```

The authors were waiting for PostgreSQL 18. There, you can forbid overlaps right in the
primary key, with the words `WITHOUT OVERLAPS`. According to the documentation, a key like
that behaves like `EXCLUDE`, and it needs `btree_gist` for ordinary numbers too. We
haven't run this on version 18: `velo` has to work on 16 as well.

---

## Part 4. The dataset grew, and the old part stayed put

### New things go at the end

Now that there's `home`, the station column in `bike` looks unnecessary. You can't remove
it. People have already downloaded the first version of the dataset, and that column is
what their queries and their checks stand on. So the data in it is the same as before.
Only the comment got more precise: "Home station on the day of purchase."

The whole dataset works that way. New data came as a separate table, last on the list. It
takes its random numbers from a stream of its own
([Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness)), and the other
tables don't even notice. The `OldTablesTest` test guards that:

```java
assertThat(v2).startsWith(v1); // the same tables, the same rows, the same content checksums
```

`v1` and `v2` are the expectations files of the two versions
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)). Each has one
line per table: how many rows it has, and the checksum of its content. The new file has
to start with the old one, character for character.

In `hammerhall-data`, the crypto exchange dataset was extended the same way, with a new
table. Its description
[says so](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/README.md?plain=1#L12-L15)
(translated here from Russian): "The previous 27 tables are the same, byte for byte."

Edit the dataset's description, `release/SOURCE.md`: "The full example" says which lines.
Then write the expectations for all three sizes and run the tests:

```bash
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

The build is green, with 175 tests in it. You don't need the `velo_v2` database anymore:
close the window with `psql` and delete the database with `dropdb velo_v2`.

The old tables haven't changed, but the dataset has a different version now,
`velo-data-v2`. Whoever downloaded the first one has four tables, and under the old name
that's exactly how many they expect.

### One field of the past does change

[Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids) made a promise: extend the
dataset, and the old rows stay where they are. With history, that promise needs some fine
print. Extend the dataset by a month, and some of the bikes will be moved. Their earlier
records will get an end.

The id is the same, and so are the bike, the station, and the start. Only `valid_to`
changes, and only once: from empty to a date. The `HomesTest` test guards that. It
compares the dataset up to June 1 with the dataset up to July 1, and treats any other
difference as an error.

### What it costs

* **Questions get longer.** Every query has to remember the day. Forget it, and bike 12
  will show up in the answer five times.
* **A move is two commands and a transaction.** Leave them to a program: one day a person
  will close a record and get distracted by a phone call.
* **The rule takes up space.** The index behind `home_once` is 24 KB, and the table itself
  is 16. The database has to update the index too, on every write.
* **The table doesn't remember everything.** It knows how things were, but not when
  anyone found out. Correct a date after the fact, and yesterday's report disagrees with
  today's all over again.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The October report gives a different answer than it did a year ago, though not a
   single row was deleted. What happened?
2. The date of a move is in two records at once. Why doesn't the bike count twice on that
   day?
3. There are 200 records with no end, but 180 bikes in service. Where do the other twenty
   come from?
4. Why is a "current" column right in a finished release and wrong in a live database?
5. Why does `EXCLUDE` catch an overlap that `UNIQUE` would let through?
6. In the transaction for a move, the commands were swapped: `INSERT` first, then
   `UPDATE`. What will Postgres say?
7. Five days are missing between two records. Why did the database say nothing, and who in
   `velo` will find them?
8. The dataset was extended by a month. Which field of an old record is allowed to
   change, and which ones aren't?

---

## What's next

One database keeps the history, but reports often run on another one, a copy. Reloading it
from scratch every night takes a long time, and comparing row counts isn't reliable.
[Article 17, "The change log"](https://hammerhall.io/en/ledger/data/17-change-log): how to
send the copy only what has changed.

## Sources

* [PostgreSQL: Range Types](https://www.postgresql.org/docs/current/rangetypes.html):
  brackets, an empty boundary, and `EXCLUDE` with room bookings as the example;
* [PostgreSQL: btree_gist](https://www.postgresql.org/docs/current/btree-gist.html):
  what the extension adds, and who may switch it on;
* [PostgreSQL: CREATE TABLE](https://www.postgresql.org/docs/current/sql-createtable.html):
  `CHECK`, `EXCLUDE`, and `WITHOUT OVERLAPS`;
* [Kimball Group: Design Tip #152](https://www.kimballgroup.com/2013/02/design-tip-152-slowly-changing-dimension-types-0-4-5-6-7/):
  all the ways to store what changes, with their numbers;
* [hammerhall-data: tables.sql](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/air/gen/tables.sql#L366-L368):
  the same rule in someone else's schema.

---

## The full example, with imports

This is the `velo` sandbox after Article 16. You need JDK 25, Maven, Python 3, `gzip`, and
Postgres 16 or newer with `contrib`. The commands have been run on Linux with PostgreSQL
16.15 and 17.12, and the database ones on Windows too, in Docker, with the
`postgres:17-alpine` image.
[Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download) explains how to
get Postgres from Docker. The other files come from
[Articles 1–15](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they are.

There are seven new files, and nine more to replace whole. You won't find
`schema/velo.sql` and `expected/velo-data-v2-*.tsv` here: `Ddl` writes the first, and
`freeze` writes the rest. Four files are edited in place.

In `dataset.properties`, change the version:

```
version=velo-data-v2
```

In `release/SOURCE.md`, add the table to the list of files and to the sizes, each time as
the last row:

```
| `home.tsv.gz` | where each bike belonged, and when | the `velo` generator |
```

```
| `home` | 294 | 294 | 294 |
```

In the same file, correct the sentence under the sizes and the "License" section:

```
Stations, bikes, and their home stations are the same in every size; riders and rides in `small` are about a hundredth of `full`,
in `medium` a tenth.
```

```
Generated data (`bike`, `rider`, `ride`, `home`) is CC0 1.0: use it anywhere, paid work included, with no need
```

`ReleaseTest` used to take the rides as the last table. Now the last one is `home`, so
look it up by name:

```java
// fragment: ReleaseTest.java, in place of the line with getLast()
// by name, not "the last one": the dataset keeps gaining tables
Manifest.TableFile rides = m.files().stream().filter(f -> f.table().equals("ride")).findFirst()
        .orElseThrow();
```

In `VeloContractTest`, add `home` to the tables that are the same in every size:

```java
// fragment: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home")) {
```

The record, its history, and the check are new files:

```java
// src/main/java/example/velo/model/Home.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * A bike's home station: which one it is, and from which day to which. Move the bike to another station,
 * and the old record stays: it only gains an end, and a new record is added next to it.
 *
 * @param id      the record's id, greater than zero: each version has its own, it's not the bike's id
 * @param bikeId  the bike
 * @param station its home station
 * @param from    the first day, included
 * @param to      the day it ended, excluded; {@code null} means no end is set
 */
public record Home(long id, long bikeId, int station, LocalDate from, LocalDate to) {
    public Home {
        if (id <= 0) throw new IllegalArgumentException("home record id must be > 0: " + id);
        Objects.requireNonNull(from, "from");
        if (to != null && !to.isAfter(from)) {
            throw new IllegalArgumentException("home record " + id + ": end " + to
                    + " is not after start " + from);
        }
    }

    /** The same record, but with an end. Nothing else in an old record ever changes. */
    public Home closed(LocalDate day) {
        return new Home(id, bikeId, station, from, day);
    }
}
```

```java
// src/main/java/example/velo/gen/Homes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * The history of home stations. A bike gets its first record on the day it was bought, and on the first of
 * every month some of the bikes are moved to another station.
 */
public final class Homes {
    /** The share of bikes moved on the first of the month. */
    static final double MOVED = 0.04;

    private Homes() {
    }

    /** The home records of all bikes: purchases first, then the moves, day by day. */
    public static List<Home> generate(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes,
                                          Period period) {
        Streams.Stream stream = streams.stream("home"); // a stream of its own: the older tables won't shift
        List<Home> out = new ArrayList<>();
        Map<Long, Integer> open = new HashMap<>(); // bike → the place of its open record in the list
        for (Bike b : bikes) {
            // ids follow the order of recording, not the start day: the spring 2027 delivery is already known
            open.put(b.id(), out.size());
            out.add(new Home(ids.next("home"), b.id(), b.homeStation(), b.since(), null));
        }
        for (LocalDate day : period.pastDays()) {
            if (day.getDayOfMonth() != 1) continue;
            for (Bike b : bikes) {
                if (!b.since().isBefore(day)) continue; // not delivered yet, or delivered today
                SplitMix64 r = stream.at(b.id(), day);
                if (!r.chance(MOVED)) continue;
                int i = open.get(b.id());
                Home old = out.get(i);
                out.set(i, old.closed(day)); // the old one ends on the same day…
                open.put(b.id(), out.size());
                out.add(new Home(ids.next("home"), b.id(), other(stations, old.station(), r),
                        day, null));         // …as the new one starts
            }
        }
        return out;
    }

    /** Any station except the current one; all the others are equally likely. */
    private static int other(List<Station> stations, int now, SplitMix64 r) {
        int id = stations.get(r.between(0, stations.size() - 2)).id(); // the last one is a spare
        return id == now ? stations.getLast().id() : id;
    }
}
```

```java
// src/main/java/example/velo/check/HistoryCheck.java
package example.velo.check;

import example.velo.model.Bike;
import example.velo.model.Home;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * A history with no gaps and no overlaps: from the day it was bought, a bike has exactly one home station
 * on every day. The database stops an overlap too, but it can't see a gap: a table has no empty places.
 */
public final class HistoryCheck {
    private HistoryCheck() {
    }

    /** Stops the build if any bike's history has a break in it. */
    public static void orThrow(List<Bike> bikes, List<Home> homes) {
        Map<Long, List<Home>> byBike = new HashMap<>();
        for (Home h : homes) byBike.computeIfAbsent(h.bikeId(), id -> new ArrayList<>()).add(h);
        List<String> errors = new ArrayList<>();
        for (Bike b : bikes) {
            String error = look(b, byBike.getOrDefault(b.id(), List.of()));
            if (error != null) errors.add("bike " + b.id() + ": " + error);
        }
        if (!errors.isEmpty()) {
            throw new IllegalStateException("home station history: errors " + errors.size()
                    + ", first: " + errors.getFirst());
        }
    }

    /** What's wrong with a bike's history, or {@code null} if all is well. */
    private static String look(Bike b, List<Home> history) {
        if (history.isEmpty()) return "no home records";
        if (history.getFirst().station() != b.homeStation()) return "first station is not the purchase one";
        LocalDate next = b.since(); // the day the next record has to start on
        for (Home h : history) {
            if (next == null) return "record " + h.id() + " after an open one";
            if (h.from().isAfter(next)) return "gap from " + next + " to " + h.from();
            if (h.from().isBefore(next)) return "two home stations from " + h.from() + " to " + next;
            next = h.to();
        }
        return next == null ? null : "no home station from " + next;
    }
}
```

```java
// src/main/java/example/velo/schema/Rule.java
package example.velo.schema;

/**
 * A table rule that the database itself enforces: a check on one row ({@code CHECK}) or a ban on a pair
 * ({@code EXCLUDE}).
 *
 * @param name      the name: the error will use it
 * @param sql       the condition, in SQL
 * @param extension the Postgres extension the rule can't be created without, or {@code null}
 */
public record Rule(String name, String sql, String extension) {

    /** A rule that plain Postgres can handle. */
    public static Rule of(String name, String sql) {
        return new Rule(name, sql, null);
    }

    /** The same rule, but it needs an extension. */
    public Rule with(String extension) {
        return new Rule(name, sql, extension);
    }
}
```

The schema description has learned about empty values and rules:

```java
// src/main/java/example/velo/schema/Column.java
package example.velo.schema;

import java.util.function.Function;

/**
 * A table column: everything there is to know about it, in one place.
 *
 * @param <T>   the record the value is taken from: {@code Ride}, {@code Bike}…
 * @param name  the name in the database and in the file header
 * @param type  the type
 * @param ref   the table this column refers to, or {@code null}
 * @param about what it is, in words: goes into the database as a comment
 * @param value how to get the value from the record
 * @param optional may it be empty: {@code null} means "no value", both in the file and in the database
 */
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value,
                        boolean optional) {
    /** An empty value in the file: this is what {@code COPY} expects in text format. */
    static final String NULL = "\\N";

    /** An ordinary column, without a reference. */
    public static <T> Column<T> of(String name, ColType type, String about, Function<T, Object> value) {
        return new Column<>(name, type, null, about, value, false);
    }

    /** The same column, but with a reference to an id in the table {@code table}. */
    public Column<T> ref(String table) {
        return new Column<>(name, type, table, about, value, optional);
    }

    /** The same column, but the value may be missing. */
    public Column<T> orNull() {
        return new Column<>(name, type, ref, about, value, true);
    }

    /** The column's value in this record, as text for TSV. */
    String text(T row) {
        Object v = value.apply(row);
        if (v != null) return type.text(v);
        if (!optional) throw new IllegalArgumentException(name + ": no value, but the column is required");
        return NULL;
    }

    /** The value of an id column as a number: a key or a reference. */
    public long number(T row) {
        return ((Number) value.apply(row)).longValue(); // Integer and Long are both Numbers
    }
}
```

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
 */
public record Table<T>(String name, String about, List<Column<T>> columns, List<Rule> rules) {
    public Table {
        columns = List.copyOf(columns);
        rules = List.copyOf(rules);
    }

    /** A table with no rules of its own. */
    public Table(String name, String about, List<Column<T>> columns) {
        this(name, about, columns, List.of());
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

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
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
            String rule = lines.isEmpty() ? " PRIMARY KEY" : c.optional() ? "" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        for (Rule r : t.rules()) lines.add("    CONSTRAINT " + r.name() + " " + r.sql());
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n);\n"
                + String.join("", comments);
    }
}
```

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.List;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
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

    /**
     * All tables; a table that is referenced comes before the one that references it. New ones go at the end:
     * the first four are the same as in {@code velo-data-v1}, down to the last row.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME);
    }
}
```

The dataset, the build, and the load, now with a fifth table:

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;

import java.util.List;
import java.util.Map;
import java.util.Set;

/** The whole dataset in memory. Depends only on the arguments of {@link #generate}: no clock, no network. */
public record VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides,
                       Map<Planted.Kind, Set<Long>> planted, List<Home> homes) {

    /** The dataset without the history, for the checks that don't need it. */
    public VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides,
                    Map<Planted.Kind, Set<Long>> planted) {
        this(stations, bikes, riders, rides, planted, List.of());
    }

    /** The full dataset. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(streams, ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        List<Home> homes = Homes.generate(streams, ids, stations, bikes, period);
        return new VeloData(stations, bikes, riders, rides, planted.ids(), homes);
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.HistoryCheck;
import example.velo.check.Invariants;
import example.velo.check.PublicNames;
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
        HistoryCheck.orThrow(data.bikes(), data.homes());
        System.out.println("home records " + data.homes().size() + ": no gaps, no overlaps");

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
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
    UNION ALL SELECT 'home', count(*) FROM home) l ON l.name = e.name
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

New tests:

```java
// src/test/java/example/velo/gen/HomesTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class HomesTest {
    private static final VeloData NOW = VeloData.generate(42, Period.VELO, Profile.SMALL);

    private static List<Home> until(LocalDate now) {
        return VeloData.generate(42, Period.VELO.withNow(now), Profile.SMALL).homes();
    }

    /** The first record is the purchase: the station and the day are the same as in the bike's row. */
    @Test
    void firstRecordIsThePurchase() {
        for (Bike b : NOW.bikes()) {
            Home first = NOW.homes().stream().filter(h -> h.bikeId() == b.id()).findFirst().orElseThrow();
            assertThat(first.station()).isEqualTo(b.homeStation());
            assertThat(first.from()).isEqualTo(b.since());
        }
    }

    /** Moves happen on the first of the month and only to another station: no empty records. */
    @Test
    void movesHappenOnTheFirstDayOfAMonth() {
        List<Home> closed = NOW.homes().stream().filter(h -> h.to() != null).toList();

        assertThat(closed).hasSizeGreaterThan(50);
        for (Home old : closed) {
            assertThat(old.to().getDayOfMonth()).isEqualTo(1);
            assertThat(NOW.homes()).anyMatch(h -> h.bikeId() == old.bikeId() && h.from().equals(old.to())
                    && h.station() != old.station());
        }
    }

    /** The dataset was extended: the old ids stay put. One thing may change: a record gains an end. */
    @Test
    void longerPeriodOnlyClosesOldRecords() {
        List<Home> before = until(LocalDate.of(2026, 6, 1));
        List<Home> after = until(LocalDate.of(2026, 7, 1));

        assertThat(after).hasSizeGreaterThan(before.size());
        int closed = 0;
        for (int i = 0; i < before.size(); i++) {
            if (after.get(i).equals(before.get(i))) continue;
            assertThat(before.get(i).to()).isNull();
            assertThat(after.get(i)).isEqualTo(before.get(i).closed(LocalDate.of(2026, 6, 1)));
            closed++;
        }
        assertThat(closed).isEqualTo(after.size() - before.size()); // each move closed exactly one record
    }

    /** Bikes still on their way to the warehouse have no end either: "no end" doesn't mean "today". */
    @Test
    void openDoesNotMeanCurrent() {
        List<Home> open = NOW.homes().stream().filter(h -> h.to() == null).toList();

        assertThat(open).hasSize(200);
        assertThat(open).filteredOn(h -> h.from().isAfter(Period.VELO.now())).hasSize(20);
    }
}
```

```java
// src/test/java/example/velo/check/HistoryCheckTest.java
package example.velo.check;

import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Bike;
import example.velo.model.Home;
import example.velo.model.BikeKind;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

class HistoryCheckTest {
    private static final LocalDate MAY = LocalDate.of(2026, 5, 1);
    private static final LocalDate JUNE = LocalDate.of(2026, 6, 1);
    private static final List<Bike> BIKE = List.of(new Bike(17, BikeKind.CLASSIC, 3, MAY));

    private static Home home(long id, int station, LocalDate from, LocalDate to) {
        return new Home(id, 17, station, from, to);
    }

    private static void refused(String why, Home... homes) {
        assertThatThrownBy(() -> HistoryCheck.orThrow(BIKE, List.of(homes)))
                .hasMessage("home station history: errors 1, first: bike 17: " + why);
    }

    @Test
    void generatedHistoryIsWhole() {
        VeloData data = VeloData.generate(42, Period.VELO, Profile.SMALL);

        HistoryCheck.orThrow(data.bikes(), data.homes()); // if something is off, the test fails and says why
    }

    /** The old one ended on June 1, the new one started on June 1: the day belongs to the new one. */
    @Test
    void endOfOneIsTheStartOfTheNext() {
        List<Home> homes = List.of(home(1, 3, MAY, JUNE), home(2, 9, JUNE, null));

        HistoryCheck.orThrow(BIKE, homes);
    }

    @Test
    void gapIsFound() {
        refused("gap from 2026-06-01 to 2026-06-02",
                home(1, 3, MAY, JUNE), home(2, 9, JUNE.plusDays(1), null));
    }

    @Test
    void overlapIsFound() {
        refused("two home stations from 2026-06-01 to 2026-06-02",
                home(1, 3, MAY, JUNE.plusDays(1)), home(2, 9, JUNE, null));
        refused("record 2 after an open one", home(1, 3, MAY, null), home(2, 9, JUNE, null));
    }

    @Test
    void historyStartsWithThePurchaseAndIsNotCutOff() {
        refused("no home records");
        refused("first station is not the purchase one", home(1, 9, MAY, null));
        refused("gap from 2026-05-01 to 2026-06-01", home(1, 3, JUNE, null));
        refused("no home station from 2026-06-01", home(1, 3, MAY, JUNE));
    }
}
```

```java
// src/test/java/example/velo/release/OldTablesTest.java
package example.velo.release;

import example.velo.gen.Profile;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.assertj.core.api.Assertions.assertThat;

/** The second version only adds: the first version's tables are in it, down to the last row. */
class OldTablesTest {

    @ParameterizedTest
    @EnumSource(Profile.class)
    void firstVersionIsTheBeginningOfTheSecond(Profile profile) throws IOException {
        String v1 = Files.readString(Path.of("expected", "velo-data-v1-" + profile.code() + ".tsv"));
        String v2 = Files.readString(Path.of("expected", "velo-data-v2-" + profile.code() + ".tsv"));

        assertThat(v2).startsWith(v1); // the same tables, the same rows, the same content checksums
    }
}
```

Tests that gained one method each:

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

    @Test
    void referenceToUnknownTableIsRefused() {
        // rides refer to bikes, and the list has no bikes
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: table bike is not described above");
    }
}
```

```java
// src/test/java/example/velo/schema/TableTest.java
package example.velo.schema;

import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Station;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Locale;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TableTest {

    @Test
    void headerAndLineKeepTheSameOrder() {
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 2, 5, start, start.plusSeconds(600), 9900);

        assertThat(VeloSchema.RIDE.header()).isEqualTo(
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t99.00");
    }

    /** No value means {@code \N} in the file, not an empty place and not the word null. */
    @Test
    void missingValueHasItsOwnSign() {
        Home open = new Home(1, 17, 3, LocalDate.of(2026, 5, 1), null);

        assertThat(VeloSchema.HOME.line(open)).isEqualTo("1\t17\t3\t2026-05-01\t\\N");
        assertThatThrownBy(() -> Column.of("name", ColType.TEXT, "Name", x -> null).text("anything"))
                .hasMessage("name: no value, but the column is required");
    }

    /** The stations went through the record and came back as the same lines that are in the snapshot. */
    @Test
    void stationLinesMatchTheSource() {
        Station first = StationSource.stations().getFirst();

        assertThat(VeloSchema.STATION.line(first)).isEqualTo("1\tRailway Square\t58.41262\t36.23518\t30");
    }

    /** In a Russian locale a fraction is written with a comma; in the file it is always a point. */
    @Test
    void localeOfTheMachineDoesNotMatter() {
        Locale before = Locale.getDefault();
        try {
            Locale.setDefault(Locale.of("ru", "RU"));
            assertThat(ColType.DOUBLE.text(58.41262)).isEqualTo("58.41262");
        } finally {
            Locale.setDefault(before); // there is one locale for the whole program: always put it back
        }
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "River\tPort", "River\nPort", "River\\Port"})
    void textThatWouldBreakTheFileIsRefused(String name) {
        assertThatThrownBy(() -> ColType.TEXT.text(name))
                .hasMessageStartingWith("this text can't be written to TSV");
    }
}
```
