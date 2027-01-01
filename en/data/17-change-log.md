# The change log: keeping a database copy in sync without nightly reloads

> "When Data Changes" · Article 17 · 35 min read
>
> **Who it's for.** You have a database and a copy of it, and the copy lags
> behind or lies. To follow along, you'll need JDK 25, Maven, Python 3,
> the `velo` sandbox after
> [Article 16](https://hammerhall.io/en/ledger/data/16-history), Postgres 16
> or newer with `contrib` (on Ubuntu and in the Docker image it's already
> there), and the right to restart the server.
>
> **What's inside.** The log where Postgres already writes down every edit:
> we'll open it and read it. A copy that catches up with the database on its
> own. And two things that break without a word from anyone: a bookmark set
> too late and a bookmark left behind.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why a copy needs a log

The bike share runs its reports on a copy of the database, so that a heavy query doesn't
get in the way of handing out bikes. One morning, the revenue in the database and in the
copy was 84.80 ₽ (rubles) apart. Both had the same number of rides, 111,632: the new ones
had been added to the copy overnight, all according to plan. But the afternoon before,
somebody had corrected the price of ride 2 from 284.80 ₽ to 200. That didn't create a new
row, so there was nothing to add.

The bike share is invented: its database is built by `velo`, a data generator made for
these articles, and it's already loaded. There's no bike share in `hammerhall-data`: it's
an example for the article.

You could reload the whole copy from scratch every night. Then the price would arrive. But
the copy would always be yesterday's, and you'd be hauling the entire database: 119
thousand rows for the sake of the sixty that one day touched.

If you came for one answer, here it is:

1. Postgres itself writes every edit to a log, and you can read that log from outside.
2. Put a bookmark in the log at the very moment the copy is taken. The bookmark is called
   a slot.
3. Subscribe the copy to the log starting at that bookmark. It will repeat everything that
   changed afterward on its own.
4. Compare the copy by content. Row counts match even when the copy is wrong.

The complete files are in "The full example" at the end. The `import` lines are there too:
the short snippets leave them out.

---

## Part 1. Two databases and a comparison

### Two identical databases

Take the files from "The full example" and put them into `velo`. Build the full release,
the `full` profile: in the small one, the next day didn't get a single ride. Check it and
load it into two databases, `velo` and `velo_copy`:

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out full
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv
dropdb --if-exists velo
dropdb --if-exists velo_copy
for b in velo velo_copy; do
    createdb $b
    psql -q -d $b -v out=out -v profile=full -f schema/load.psql
done
```

The build has 179 tests, all green. Each load ends with the line "The database is ready."

You may still have databases with these names from earlier articles, and `dropdb` will
delete them without asking. If you keep something of your own under those names, pick
others.

From here on, you'll need to be a superuser: nobody else may change the server's settings.
In Docker that's `postgres`, the user you log in as. On Ubuntu, give yourself the right:
`sudo -u postgres psql -c "ALTER ROLE $USER SUPERUSER"`.

### The row count will fool you

Let's recreate the problem. Correct the price in the database, leave the copy alone, and
ask both of them:

```bash
psql -d velo -c "UPDATE ride SET price = 200 WHERE id = 2"
for b in velo velo_copy; do psql -d $b -Atc "SELECT count(*), sum(price) FROM ride"; done
```

```
UPDATE 1
111632|26407371.05
111632|26407455.85
```

The row counts match, and the revenue doesn't. But a sum of money sees only money: change
the station of a ride, and the revenue will match.

What we need is a comparison that doesn't care what was changed. We've already had one, in
[Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes): the content
checksum, one short number for a whole table. There it was computed from a file, header
line included. A database has no header line, so the numbers will be different. The
`tools/db_sums.sh` script computes them:

```bash
for t in station bike rider ride home; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Here `COPY` works in the other direction: it doesn't load a table, it prints one. The
`sha256sum` program computes the checksum of what was printed, and for the eye, the first
sixteen characters are enough.

⚠️ Without `ORDER BY id`, the comparison would lie. A table doesn't remember the order of
its rows, and Postgres puts a corrected row in a new place. We checked: we corrected a
price and then put it back. The rows in the two databases were the same, and the checksums
without sorting came out different.

Compare the databases:

```bash
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'the copy is the same'
```

```
4c4
< ride      111632  ea98cafc8975d604…
---
> ride      111632  efac2182b01353dc…
```

`diff` prints only what differs: the row from `velo` on top, the row from the copy below.
One table is to blame. Put the price back:

```bash
psql -q -d velo -c "UPDATE ride SET price = 284.80 WHERE id = 2"
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'the copy is the same'
```

```
the copy is the same
```

The script's weak spot is the list of tables in its first line. Forget `home` there, and a
copy without a single home record will pass for a correct one. That's why a test,
`LoadFileTest`, checks the list against the schema.

### The next day

The dataset's "today" is December 1, 2026. What happened during that day is something the
generator knows. A new class, `NextDay`, builds the dataset twice, as of the morning and
as of the evening:

```java
VeloData morning = VeloData.generate(Main.SEED, Period.VELO.withNow(day), profile);
VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(day.plusDays(1)), profile);
List<Home> moves = tail(evening.homes(), morning.homes());
```

Ids are handed out in order of time
([Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids)), so everything new is in
the tail of each table. `NextDay` writes that tail down as SQL commands:

```bash
java -cp target/classes example.velo.change.NextDay target/day.sql full
head -5 target/day.sql
```

```
-- 2026-12-01, full: moves 6, riders 15, rides 33
BEGIN;
UPDATE home SET valid_to = '2026-12-01' WHERE id = 27;
INSERT INTO home VALUES ('295', '27', '14', '2026-12-01', NULL);
COMMIT;
```

The `home` table stores the bikes' home stations: which one a bike belongs to, and from
which day to which. Moving a bike to another station is two commands in one transaction:
close the old record, open the new one
([Article 16](https://hammerhall.io/en/ledger/data/16-history)). Remember these lines:
we'll meet them again in the log. Don't replay the day just yet.

---

## Part 2. The log and the bookmark

### What the server already writes down

Before changing the table files, Postgres writes the edit to its **write-ahead log**, WAL
for short. If the server crashes, then after a restart it rereads the WAL and brings back
everything it had managed to confirm. Don't mix it up with the server log: that one is
written for people, and the WAL is what the server keeps for itself.

A person can't read the WAL: it's all bytes. But Postgres knows how to translate it back
into edits of tables, such as "this row appeared in `home`." That's **logical decoding**.
Try to switch it on:

```bash
psql -d velo -c "SELECT pg_create_logical_replication_slot('look', 'test_decoding')"
```

```
ERROR:  logical decoding requires wal_level >= logical
```

By default, the server writes to the WAL only what it needs for itself. Decoding needs a
little more, and that's what the `wal_level` setting is for. The output here is from
PostgreSQL 16; from version 17 on, the names of settings in errors are in quotes. On
version 19, there will be no error: decoding switches itself on with the first bookmark.
Delete it with `SELECT pg_drop_replication_slot('look')` and carry on with the article:

```bash
psql -d velo -c "ALTER SYSTEM SET wal_level = logical"
```

The command has saved the setting, but it takes effect after a restart. On Ubuntu, that
looks like this:

```bash
sudo systemctl restart postgresql
psql -d velo -Atc "SHOW wal_level"
```

```
logical
```

A restart disconnects everyone. So in a live database, people switch this setting on ahead
of time, not on the day they need a copy.

In Docker, it goes at the end of the run command:
`postgres:17-alpine -c wal_level=logical`.

### A bookmark

A **slot** (replication slot) is a bookmark in the WAL. The server remembers how far the
reader has gotten, and the next time it hands out the edits from that place. There can be
several bookmarks: each reader has its own.

Let's look at the log with our own eyes, in a separate database called `look`. We'll set a
bookmark there and replay the first move:

```bash
createdb -T velo look
psql -d look -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('look', 'test_decoding')"
head -5 target/day.sql | psql -q -d look
```

```
look
```

The `-T` flag copies an existing database inside the server. The command will refuse if
anyone is connected to `velo`, so close any open `psql` windows. `test_decoding` is an
output plugin: it decides what text the edits are printed as. This one was made as an
example and ships with Postgres.

You read the log with a function, and it has a long list of options. Put the query into a
variable, since you'll need it again:

```bash
SEE="SELECT data FROM pg_logical_slot_get_changes('look', NULL, NULL,
    'include-xids', '0', 'skip-empty-xacts', '1')"
psql -d look -Atc "$SEE"
```

```
BEGIN
table public.home: UPDATE: id[bigint]:27 bike_id[bigint]:27 station_id[integer]:6
    valid_from[date]:'2025-10-01' valid_to[date]:'2026-12-01'
table public.home: INSERT: id[bigint]:295 bike_id[bigint]:27 station_id[integer]:14
    valid_from[date]:'2026-12-01' valid_to[date]:null
COMMIT
```

We wrapped the long lines. The two `NULL`s in the query mean "read to the end," and the
other words leave out transaction numbers and empty transactions.

It's the same move from `day.sql`: the same order, the same transaction. So on the
reader's side, the bike won't spend a single moment without a home station, or with two.

Run the last command again, and it will print nothing. The function didn't only read the
edits, it also moved the bookmark. Its neighbor `pg_logical_slot_peek_changes` can look
without moving anything.

### What you won't see in the log

Start deleting a record and change your mind:

```bash
psql -d look -c "BEGIN" -c "DELETE FROM home WHERE id = 1" -c "ROLLBACK"
psql -d look -Atc "$SEE"
```

```
BEGIN
DELETE 1
ROLLBACK
```

That was the database answering. The log said nothing: a transaction that was rolled back
isn't shown to the reader.

You also won't see what was there before. Look again at the `UPDATE` from the move: the
record now ends on December 1, but nothing says what was in that place before the edit. By
default, a deleted row leaves even less behind. Delete two records, and in between, ask
the log to go into more detail:

```bash
psql -q -d look -c "DELETE FROM home WHERE id = 295"
psql -q -d look -c "ALTER TABLE home REPLICA IDENTITY FULL"
psql -q -d look -c "DELETE FROM home WHERE id = 27"
psql -d look -Atc "$SEE"
```

```
BEGIN
table public.home: DELETE: id[bigint]:295
COMMIT
BEGIN
table public.home: DELETE: id[bigint]:27 bike_id[bigint]:27 station_id[integer]:6
    valid_from[date]:'2025-10-01' valid_to[date]:'2026-12-01'
COMMIT
```

The **replica identity** is how the reader recognizes a row that was changed or deleted.
By default it's the primary key, and for a copy that's enough: all it needs is to find
the row on its side. The word `FULL` puts the whole old row into the log. That's for
those who ask "and what was there before," and they pay for it with space in the log.

### A log isn't a history

In Article 16, the past was kept in the `home` table. The log won't replace it:

| | the `home` table | the log |
|---|---|---|
| what it answers | where the bike belonged in July | what was changed, and in what order |
| who keeps it | you, by the rules of the bike share | the server, on its own |
| how long it lives | as long as the table does | until it has been read |

You don't need the `look` database anymore:

```bash
dropdb look
```

The bookmark belonged to the database and was deleted with it. Part 4 will show why you
can't leave it behind.

---

## Part 3. The copy catches up with the database

### Bookmark, day, subscription

You won't have to repeat the edits by hand. Postgres has **logical replication** for that,
and it has two parts. A **publication** lives in the source and names the tables whose
edits it gives away. A **subscription** lives in the copy: it knows the source's address,
reads the log, and repeats the edits on its side.

Right now the databases are identical. Create a publication and set a bookmark:

```bash
psql -d velo -c "CREATE PUBLICATION velo FOR ALL TABLES"
psql -d velo -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('velo_copy', 'pgoutput')"
```

```
CREATE PUBLICATION
velo_copy
```

`pgoutput` is an output plugin too, but this one is for a subscription, not for the eye.
The order of these commands matters. We tried it the other way around: a bookmark, a new
row, and only then a publication. The subscription stopped with the error
`publication … does not exist`. From version 18 on, it's worse: there's no error, but the
row isn't in the copy either. All you get is one warning in the server log.

Now replay the day, only in `velo`, and compare:

```bash
psql -q -d velo -f target/day.sql
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'the copy is the same'
```

```
3,5c3,5
< rider       6890  577b55dbbb88702c…
< ride      111665  c795010105253e76…
< home         300  fbaf3f23067b577b…
---
> rider       6875  2649b3ac5efc3978…
> ride      111632  efac2182b01353dc…
> home         294  a48088c812f5dc98…
```

The copy is a day behind. The server will tell you how much of the log is waiting for it:

```bash
SLOTS="SELECT slot_name, active,
    pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), confirmed_flush_lsn)) AS behind
    FROM pg_replication_slots"
psql -d velo -c "$SLOTS"
```

```
 slot_name | active | behind
-----------+--------+--------
 velo_copy | f      | 311 kB
(1 row)
```

`active` says whether anyone is reading right now, and `behind` is how much has been
written since the bookmark. Your number will be a little different. Subscribe the copy:

```bash
psql -d velo_copy -c "CREATE SUBSCRIPTION velo_copy CONNECTION 'dbname=velo' PUBLICATION velo
    WITH (slot_name = 'velo_copy', create_slot = false, copy_data = false)"
sleep 2
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh velo_copy) && echo 'the copy is the same'
```

```
CREATE SUBSCRIPTION
the copy is the same
```

The day arrived in full, all 54 transactions of it, and we didn't haul a single old row
again. We subscribed after the day was over, but the bookmark was set before it, and the
server handed over everything written since.

What the words in the command mean:

* `CONNECTION` is the source's address. The server itself knocks on that door, not
  `psql`, and the server knows nothing about the variables in your terminal. Here the
  source is on the same server, so the database name was enough. If the port isn't 5432,
  add `port=…`;
* `copy_data = false` means the copy already has the rows, and there's no need to bring
  them;
* `create_slot = false` means the bookmark is already set.

⚠️ When the source and the copy are on the same server, set the bookmark yourself, as we
did here. Leave it to the subscription, and the command will hang. The documentation warns
about this. We tried: five seconds went by without an answer.

🔑 A snapshot of the database plus the log from the same point gives you the same thing as
a fresh full load. The whole technique rests on the words "from the same point."

### The bookmark was set too late

Let's change the order. In `velo`, the day is already over. Load a third database from the
same release, set the bookmark now, and subscribe:

```bash
createdb late
psql -q -d late -v out=out -v profile=full -f schema/load.psql
psql -d velo -Atc "SELECT slot_name FROM pg_create_logical_replication_slot('late', 'pgoutput')"
psql -d late -c "CREATE SUBSCRIPTION late CONNECTION 'dbname=velo' PUBLICATION velo
    WITH (slot_name = 'late', create_slot = false, copy_data = false)"
```

```
…
The database is ready.
late
CREATE SUBSCRIPTION
```

Does the subscription work? Correct that same price once more and ask all three databases:

```bash
psql -d velo -c "UPDATE ride SET price = 200 WHERE id = 2"
sleep 2
for b in velo velo_copy late; do psql -d $b -Atc "SELECT price FROM ride WHERE id = 2"; done
```

```
UPDATE 1
200.00
200.00
200.00
```

The edit made it to both. What's left is to compare `late` as a whole:

```bash
diff <(bash tools/db_sums.sh velo) <(bash tools/db_sums.sh late) && echo 'the copy is the same'
```

```
3,5c3,5
< rider       6890  577b55dbbb88702c…
< ride      111665  82c48d589f8f06c4…
< home         300  fbaf3f23067b577b…
---
> rider       6875  2649b3ac5efc3978…
> ride      111632  ea98cafc8975d604…
> home         294  a48088c812f5dc98…
```

In this copy, December 1 never happened: no riders, no rides, no moves.

⚠️ Meanwhile, the subscription is on, fresh edits keep arriving, and there isn't a single
error in the server log. The server hands over everything written after the bookmark, and
the day came before it. It will never arrive on its own. The only way to see that is to
compare the content.

Get rid of the third database:

```bash
psql -d late -c "DROP SUBSCRIPTION late"
dropdb late
```

```
NOTICE:  dropped replication slot "late" on publisher
DROP SUBSCRIPTION
```

Along with the subscription, its bookmark in the source is gone too.

### If you can't stop the database

It all worked out for us because the databases were identical when the bookmark was set. A
live database has no such moment: while the copy is being made, people keep writing to the
source. But a new slot can give you a snapshot of the database exactly as it was at the
slot's starting point, and a subscription makes use of that. When the source and the copy
are on different servers, one command without `WITH` is enough:

```sql
CREATE SUBSCRIPTION velo_copy CONNECTION 'host=… dbname=velo user=…' PUBLICATION velo;
```

It will set the bookmark, bring over what's already there, and move on through the log,
all by itself. Create the tables in the copy beforehand, empty. We checked this with two
servers on one machine, correcting prices before the command, while it ran, and after. The
checksums matched.

### How `hammerhall-data` does it

For us, Postgres looks after the copy. But other programs read the log too: search, a
reporting warehouse, a neighboring service. The technique is called **CDC**, change data
capture. An edit reaches them as a separate event. The wrapper for the event is often the
one used by Debezium, a program that reads database logs and passes the changes on:

* `op` is what was done: `c` for created, `u` for updated, `d` for deleted, `r` for read
  from a snapshot;
* `before` and `after` are the row before the edit and after it.

In `hammerhall-data`, change logs come in the same wrapper. It's described
[in one place](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/cdc/Cdc.java#L63-L68)
for all the datasets at once. This is how it explains the `before` column (translated
here from Russian):

```java
// fragment: hammerhall-data, Cdc.java
.col("before", JSON, "The row before the edit: whole with REPLICA IDENTITY FULL, only the key with DEFAULT; "
        + "NULL for c and r").nullable()
```

An event can reach someone else's program twice, and out of order. What to do then is up
to whoever reads the log. Our copy doesn't have that worry: Postgres itself applies the
edits, in the order in which the source confirmed them.

---

## Part 4. What it costs

### The bookmark left behind

As long as the bookmark is there, the server doesn't delete the log that comes after it:
the reader might come back. Whether the reader is still alive, a slot doesn't know. Switch
the subscription off and rewrite the table of rides twice, without changing anything in
it:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy DISABLE"
psql -d velo -c "UPDATE ride SET price = price" -c "UPDATE ride SET price = price"
psql -d velo -c "$SLOTS"
```

```
ALTER SUBSCRIPTION
UPDATE 111665
UPDATE 111665
 slot_name | active | behind
-----------+--------+--------
 velo_copy | f      | 69 MB
(1 row)
```

Not one new row, and about 70 megabytes of log have piled up. Switch the subscription on,
and in a few seconds the copy will catch up:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy ENABLE"
sleep 10
psql -d velo -c "$SLOTS"
```

```
ALTER SUBSCRIPTION
 slot_name | active | behind
-----------+--------+---------
 velo_copy | t      | 0 bytes
(1 row)
```

🔴 And what if there's nobody left to switch it on? The copy was deleted together with its
server, and the bookmark stayed. The log piles up as long as there's room on the disk, and
it's not the copy that suffers, it's the source. If a reader is gone, delete its bookmark:
`SELECT pg_drop_replication_slot('name')`.

The `max_slot_wal_keep_size` setting puts a limit on it. By default, there isn't one.
Set it, and the server will sacrifice the copy rather than the disk. We gave the
bookmark 32 MB and wrote more than that. In the copy's server log:

```
ERROR:  can no longer get changes from replication slot "velo_copy"
```

From version 18 on, it's `can no longer access`. A copy like that has to be loaded from
scratch.

### Rows travel, tables don't

What goes into the log for the copy is rows. `CREATE TABLE` and `ALTER TABLE` don't go in,
and you have to repeat them by hand. Here's what comes of that:

| what you did | what comes of it |
|---|---|
| added a `phone` column to the source only | the server log says `… "public.rider" is missing replicated column: "phone"`; add it to the copy, and it will catch up on its own |
| wrote a rider into the copy by hand, and then that id arrived | `duplicate key value violates unique constraint "rider_pkey"`, from version 18 on `conflict=insert_exists`; the copy waits until the extra one is removed |
| created a table without a primary key in the source | the source itself refuses the `UPDATE`: `cannot update table "note" because it does not have a replica identity…` |

Hence the order: a new column goes into the copy first, then into the source. And nobody
writes to the copy by hand, ever.

All three of these are loud. A new table can fail quietly. Create one the right way, first
in the copy, then in the source, and add a row:

```bash
for b in velo_copy velo; do
    psql -q -d $b -c "CREATE TABLE note (id int PRIMARY KEY, body text)"
done
psql -q -d velo -c "INSERT INTO note VALUES (1, 'the lock at Tech Park sticks')"
sleep 2
psql -d velo_copy -Atc "SELECT count(*) FROM note"
```

```
0
```

⚠️ The row didn't arrive, and again there's no error. A `FOR ALL TABLES` publication picks
up future tables too, but the subscription remembers the list from the day it was created.
Ask it to read the list again:

```bash
psql -d velo_copy -c "ALTER SUBSCRIPTION velo_copy REFRESH PUBLICATION"
sleep 5
psql -d velo_copy -Atc "SELECT count(*) FROM note"
```

```
ALTER SUBSCRIPTION
1
```

Our comparison would have kept quiet too: the `note` table isn't on its list. In `velo`, a
new table is added to `VeloSchema`, and `LoadFileTest` stays red until the table is on the
script's list.

⚠️ The copy doesn't check the foreign keys of the rows that arrive: as far as it's
concerned, the source has already done that. Delete a rider from the copy by hand, and
their next ride will go into the table without a single word.

### When a reload is enough

| | reload from scratch | the log |
|---|---|---|
| the copy is behind | by a day | by seconds |
| what travels | the whole database | only the edits |
| the schema has changed | it comes along by itself | you repeat it by hand |
| the copy is gone | the source won't notice | the log piles up at the source |
| how to check | by content checksum | by content checksum |

If the database is small and you need the report once a day, stick with the reload. A log
has to be looked after.

### Clean up after yourself

```bash
psql -d velo_copy -c "DROP SUBSCRIPTION velo_copy"
psql -d velo -c "DROP PUBLICATION velo"
psql -d velo -Atc "SELECT count(*) FROM pg_replication_slots"
```

```
NOTICE:  dropped replication slot "velo_copy" on publisher
DROP SUBSCRIPTION
DROP PUBLICATION
0
```

The zero at the end means there are no bookmarks left. `dropdb velo && dropdb velo_copy`
will delete the databases, and `ALTER SYSTEM RESET wal_level` plus a restart will put
the setting back.

⚠️ Reset it while a bookmark is still there, and the server won't start. It will give
the reason in the server log:

```
FATAL:  logical replication slot "x" exists, but wal_level < logical
```

PostgreSQL 19 will start: there, a bookmark can live with the default setting.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The database and the copy have the same number of rows. What could still be
   different, and how do you catch it?
2. Why does `db_sums.sh` sort the rows, if both tables have the same ones?
3. The bookmark was set in the morning, and the copy subscribed in the evening. What
   will the copy be missing? And the other way around: the day went by, and only then
   came the bookmark?
4. The subscription is on, and a new price arrived within a second. Does that prove the
   copy is complete?
5. Why do closing the old home record and opening the new one reach the copy together,
   not one at a time?
6. The copy was deleted, and a week later the source ran out of disk space. What did
   somebody forget to do?
7. Riders need a new column. Where do you add it first, in the database or in the copy,
   and why?
8. A table was created both in the database and in the copy, and in the copy it's empty.
   There are no errors. What is the subscription missing?

---

## What's next

So far, a single dataset has lived in the database. But the city's portal, where the
bike share's stations came from, also has trams, and they have a `station` table of
their own.
[Article 18, "One database for several datasets"](https://hammerhall.io/en/ledger/data/18-one-database):
how to settle them side by side and link them.

## Sources

* [PostgreSQL: Logical Decoding Concepts](https://www.postgresql.org/docs/current/logicaldecoding-explanation.html):
  what a slot is, what it remembers, and why you have to delete one you don't need;
* [PostgreSQL: CREATE SUBSCRIPTION](https://www.postgresql.org/docs/current/sql-createsubscription.html):
  `copy_data`, `create_slot`, and why the command hangs on a single server;
* [PostgreSQL: Logical Replication Restrictions](https://www.postgresql.org/docs/current/logical-replication-restrictions.html):
  what replication doesn't bring;
* [PostgreSQL: Conflicts](https://www.postgresql.org/docs/current/logical-replication-conflicts.html):
  what makes a copy stop, and how to get it going again;
* [Debezium: PostgreSQL connector](https://debezium.io/documentation/reference/stable/connectors/postgresql.html):
  what an event consists of, and what the letters in `op` mean.

---

## The full example, with imports

This is the `velo` sandbox after Article 17. You need JDK 25, Maven, Python 3, `gzip`, and
Postgres 16 or newer with `contrib`. The commands have been run on Linux with PostgreSQL
16.15 and 17.12, and the database ones on Windows too, in Docker, with the
`postgres:17-alpine` image. The other files come from
[Articles 1–16](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they are.
There are three new files, and `LoadFileTest` has gained one check.

A day at the bike share as SQL commands:

```java
// src/main/java/example/velo/change/NextDay.java
package example.velo.change;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Home;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * The next day at the bike share, as SQL commands, in the order it happened: bike moves, new riders, rides.
 * Usage: {@code java -cp target/classes example.velo.change.NextDay FILE [small|medium|full]}
 */
public final class NextDay {
    private NextDay() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("usage: … example.velo.change.NextDay FILE [small|medium|full]");
            System.exit(2);
        }
        Profile profile = args.length > 1 ? Profile.parse(args[1]) : Profile.SMALL;
        Files.writeString(Path.of(args[0]), script(profile, Period.VELO.now()));
    }

    /**
     * Everything the dataset gained in a day. There's no need to look for differences: ids are handed out in
     * order of time, so whatever is new is the tail of each table.
     */
    public static String script(Profile profile, LocalDate day) {
        VeloData morning = VeloData.generate(Main.SEED, Period.VELO.withNow(day), profile);
        VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(day.plusDays(1)), profile);
        List<Home> moves = tail(evening.homes(), morning.homes());
        List<Rider> riders = tail(evening.riders(), morning.riders());
        List<Ride> rides = tail(evening.rides(), morning.rides());

        Map<Long, Home> open = new HashMap<>(); // bike → the record that had no end in the morning
        for (Home h : morning.homes()) if (h.to() == null) open.put(h.bikeId(), h);

        StringBuilder sql = new StringBuilder("-- %s, %s: moves %d, riders %d, rides %d%n".formatted(
                day, profile.code(), moves.size(), riders.size(), rides.size()));
        for (Home h : moves) {
            // closing one and opening the other is a single event, so it's a single transaction
            sql.append("BEGIN;\nUPDATE home SET valid_to = '").append(h.from()).append("' WHERE id = ")
                    .append(open.get(h.bikeId()).id()).append(";\n");
            sql.append(insert(VeloSchema.HOME, h)).append("COMMIT;\n");
        }
        for (Rider r : riders) sql.append(insert(VeloSchema.RIDER, r)); // no BEGIN: its own transaction
        for (Ride r : rides) sql.append(insert(VeloSchema.RIDE, r));
        return sql.toString();
    }

    private static <T> List<T> tail(List<T> evening, List<T> morning) {
        return evening.subList(morning.size(), evening.size());
    }

    /** An {@code INSERT} from a file row: the same values that would have gone into the release. */
    static <T> String insert(Table<T> table, T row) {
        return Arrays.stream(table.line(row).split("\t"))
                .map(v -> v.equals("\\N") ? "NULL" : "'" + v.replace("'", "''") + "'")
                .collect(Collectors.joining(", ", "INSERT INTO " + table.name() + " VALUES (", ");\n"));
    }
}
```

Comparing databases:

```bash
#!/usr/bin/env bash
# tools/db_sums.sh
# Checksums of the tables in a database: row counts and the sha256 of the content in id order. The same rows
# give the same checksum, whichever database they are in. Usage: bash tools/db_sums.sh DATABASE
set -euo pipefail
export PGTZ=UTC PGCLIENTENCODING=UTF8          # or moments and accents would depend on the machine
for t in station bike rider ride home; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Tests:

```java
// src/test/java/example/velo/change/NextDayTest.java
package example.velo.change;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Home;
import example.velo.model.Rider;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class NextDayTest {
    private static final LocalDate DAY = Period.VELO.now();
    private static final List<String> FULL = NextDay.script(Profile.FULL, DAY).lines().toList();

    private static long count(String start) {
        return FULL.stream().filter(l -> l.startsWith(start)).count();
    }

    /** There are exactly as many commands as the dataset would gain rows if you built it tomorrow. */
    @Test
    void dayIsTheTailOfTomorrowsRelease() {
        VeloData morning = VeloData.generate(Main.SEED, Period.VELO, Profile.FULL);
        VeloData evening = VeloData.generate(Main.SEED, Period.VELO.withNow(DAY.plusDays(1)), Profile.FULL);

        assertThat(count("INSERT INTO ride ")).isEqualTo(evening.rides().size() - morning.rides().size());
        assertThat(count("INSERT INTO rider ")).isEqualTo(evening.riders().size() - morning.riders().size());
        assertThat(count("INSERT INTO home ")).isEqualTo(evening.homes().size() - morning.homes().size());
        assertThat(FULL).endsWith(NextDay.insert(VeloSchema.RIDE, evening.rides().getLast()).strip());
    }

    /** A move is two commands in one transaction: never a moment with no home station, or with two. */
    @Test
    void moveIsOneTransaction() {
        assertThat(count("UPDATE home ")).isPositive().isEqualTo(count("INSERT INTO home "));
        for (int i = 0; i < FULL.size(); i++) {
            if (!FULL.get(i).startsWith("UPDATE home ")) continue;
            assertThat(FULL.get(i - 1)).isEqualTo("BEGIN;");
            assertThat(FULL.get(i + 1)).startsWith("INSERT INTO home ");
            assertThat(FULL.get(i + 2)).isEqualTo("COMMIT;");
        }
    }

    @Test
    void missingValueAndQuoteAreWrittenAsSqlWantsThem() {
        assertThat(NextDay.insert(VeloSchema.HOME, new Home(295, 12, 15, DAY, null)))
                .isEqualTo("INSERT INTO home VALUES ('295', '12', '15', '2026-12-01', NULL);\n");
        assertThat(NextDay.insert(VeloSchema.RIDER, new Rider(1, "O'Spoke", DAY)))
                .isEqualTo("INSERT INTO rider VALUES ('1', 'O''Spoke', '2026-12-01');\n");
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

    /** A forgotten table is the most dangerous one: comparing the copies won't say a word about it. */
    @Test
    void everyTableIsSummed() throws IOException {
        String text = Files.readString(Path.of("tools", "db_sums.sh"));

        assertThat(text).contains("for t in " + String.join(" ", TABLES) + "; do");
    }
}
```
