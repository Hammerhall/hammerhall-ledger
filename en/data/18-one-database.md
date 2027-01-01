# One database for several datasets: schemas and the keys between them

> "When Data Changes" · Article 18 · 30 min read
>
> **Who it's for.** You already have one dataset in the database and need a
> second one next to it, but its tables have the same names. To follow
> along, you'll need JDK 25, Maven, Python 3, the `velo` sandbox after
> [Article 17](https://hammerhall.io/en/ledger/data/17-change-log), and
> Postgres 16 or newer with `contrib` (on Ubuntu and in the Docker image
> it's already there).
>
> **What's inside.** Two tables with one name in one database, and not one
> file of either dataset touched. A query that answers sometimes 16 and
> sometimes 14, without a single error. And a link between datasets: how to
> add it to imperfect data, and how not to lose it when a dataset is
> reissued.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why two datasets need one database

At which tram stops can you switch to a bike, and how many docks are there? That's what
the person who asked for the report wanted to know. The bike share is already in the
database. The stops are on the city's portal, 14 rows in one file. A five-minute job, and
then the load stopped:

```
psql:tram/tram.sql:14: ERROR:  relation "station" already exists
```

The database already has a `station` table, with the bike share's stations in it. To the
trams, a `station` is a stop. The name went to whoever came first.

Renaming one of the tables doesn't take long. But datasets are released again and again,
and you'd have to rename every time: in the table description, in the load, in every
query. With the neighbor, also in files you didn't write.

If you came for one answer, here it is:

1. Give each dataset its own Postgres schema and load it there. The `search_path` setting
   says where, and the dataset's files stay as they were.
2. In a query across two datasets, write each table together with its schema:
   `velo.station`, `tram.station`.
3. A link between datasets is an ordinary foreign key. Keep it in a separate file. When a
   dataset is reissued, you'll have to put the key back.

We'll go through this on `velo`, a data generator for an invented bike share in the city
of Olkhovsk. The bike share's database is already built and loaded, and now the trams of
the same city are moving in. There's no bike share in `hammerhall-data`: it's an example
for the article. The complete files are in "The full example" at the end.

---

## Part 1. Where to put the second dataset

### The neighbor

A **neighbor** is someone else's dataset that will live in the same database. Ours,
`tram`, was taken from the portal as a snapshot, a copy as of one day: December 1, 2026.
It has two tables: `line`, with three tram lines, and `station`, with fourteen stops.
Here's the file with the stops:

```
id	name	line_id	bike_station_id
1	Train Station	1	1
2	City Theater	1	10
…
13	Boatyard	3	17
14	Old Mill	3	\N
```

The last column is the id of the bike share station nearby, and the portal filled it in.
`\N` means "empty": there's no bike share nearby
([Article 16](https://hammerhall.io/en/ledger/data/16-history)). Remember the Boatyard
stop. The portal gives it station 17, and the bike share has sixteen stations.

Take the files from "The full example" and put them into `velo`. Build the release, the
folder with the bike share's tables, and try to load both datasets into one empty
database (`proba` is Russian for a trial run):

```bash
mvn verify
rm -rf out && java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv | tail -1
createdb proba
psql -q -d proba -v out=out -v profile=small -f schema/load.psql
psql -q -d proba -f tram/load.psql
```

```
…
RELEASE IS OK
…
The database is ready.
psql:tram/tram.sql:14: ERROR:  relation "station" already exists
```

The exit code is 3. The table of lines isn't in the database either, even though it was
created earlier: a dataset loads in a single transaction
([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)).

### Why not two databases

The first idea is to give the trams a database of their own. The names won't collide
there. But the report needs both tables at once, and a connection to Postgres sees one
database. You can't put a key across the border either:

```bash
createdb apart
psql -d apart -c "CREATE TABLE stop (bike_station_id integer REFERENCES proba.public.station (id))"
```

```
ERROR:  cross-database references are not implemented: "proba.public.station"
```

So there's nobody to watch over the ids. Write station 99 next to a stop, and both
databases will keep quiet.

### Why not a prefix

The second idea is to call the tables `velo_station` and `tram_station`. One database,
different names, and the key will hold.

Now count the edits. In the bike share, that's `velo.sql`, `load.psql`, the control
queries inside it, and the database comparison from Article 17. With the neighbor, it's
the neighbor's files, which don't belong to you. Either of the two puts out a new release,
and you edit again. And the files you checked aren't the files you'll load.

### A schema is a table's last name

A **schema** in Postgres is a separate list of names inside a database. It's a lot like
folders: two folders can hold files with the same name. Only you can put a folder inside a
folder, and you can't put a schema inside a schema.

A table's full name is written with a dot: `velo.station`, `tram.station`. There's nothing
to install for this, schemas are built into Postgres. You're already using one. Everything
you've loaded so far is in the `public` schema, which every new database has. That's why
the error above said `proba.public.station`: database, schema, table.

⚠️ The word "schema" has already come up in these articles, and it meant something else:
the description of the tables, the `velo.sql` file
([Article 3](https://hammerhall.io/en/ledger/data/3-one-schema)). In this article, a
schema is the place where tables live, and let's call `velo.sql` the description.

🔑 A schema is a table's last name. The dataset under it doesn't change: the same files,
the same names, a different place.

---

## Part 2. Two datasets, one command

### search_path says where

The files of both datasets say `CREATE TABLE station`, with no schema at all. So how do
they end up in different ones?

Postgres looks up a name without a schema in a list. The list is called
**`search_path`**, and every connection has its own. A new table goes into the first
schema on the list. An existing one is taken from the first schema where that name turns
up. Change the list, and the same file does its work in a different place.

All of `schema/base.psql` rests on this. Here's the middle of it:

```sql
CREATE SCHEMA velo;
CREATE SCHEMA tram;
…
SET search_path = velo;
\ir load.psql
SET search_path = tram;
\ir ../tram/load.psql
RESET search_path;
```

`\ir` runs another file and counts the path from its own location. The first `load.psql`
is the very one that used to load the bike share into a separate database. It knows
nothing about neighbors, and it has no reason to.

Run it from the project root, since the paths to the table files start there:

```bash
createdb olkhovsk
psql -q -d olkhovsk -v out=out -v profile=small -f schema/base.psql
```

```
…
 ride    |     1209 |   1209
 home    |      294 |    294
(5 rows)
…
The database is ready.
The shared database is ready.
```

The bike share dataset prints "The database is ready." once the row counts of all its
tables match. The last line comes from `base.psql` itself.

### Same dataset, different place

Let's check that the move didn't change anything. In the `proba` database, the bike share
lives alone. In `olkhovsk`, it has a neighbor. Compare them by content checksum: we've had
a script for that since
[Article 17](https://hammerhall.io/en/ledger/data/17-change-log). It knows nothing about
schemas either, so we'll hand it the list from outside, in the `PGOPTIONS` environment
variable. `psql` passes the settings in it to the server when it opens a connection:

```bash
diff <(bash tools/db_sums.sh proba) <(PGOPTIONS='-c search_path=velo' bash tools/db_sums.sh olkhovsk) \
  && echo 'the dataset is the same'
```

```
the dataset is the same
```

Five tables, five identical checksums. Other queries written for a separate database will
work the same way: you don't have to change the names in them.

### A label on the schema

The schema's name says whose dataset it is. Which version and which size, you can't tell
from the name, and the tables don't say a word about it. So at the end of `base.psql`,
there are two labels:

```sql
\set velo 'velo-data-v2, ':profile
COMMENT ON SCHEMA velo IS :'velo';
COMMENT ON SCHEMA tram IS 'tram, snapshot 2026-12-01';
```

`COMMENT ON` keeps an explanation in the database itself. Tables and columns already have
theirs in `velo.sql`, and here a whole dataset gets one. You can read the labels with
`\dn+`:

```bash
psql -d olkhovsk -c "\dn+ velo|tram"
```

```
                         List of schemas
 Name |  Owner   | Access privileges |        Description
------+----------+-------------------+---------------------------
 tram | postgres |                   | tram, snapshot 2026-12-01
 velo | postgres |                   | velo-data-v2, small
(2 rows)
```

In the `Owner` column, you'll see your own user.

Now you can answer the person who asked for the report. Let's try one stop, the fifth:

```bash
psql -d olkhovsk -c "SELECT t.name AS stop, v.name AS bikes, v.docks
  FROM tram.station t JOIN velo.station v ON v.id = t.bike_station_id WHERE t.id = 5"
```

```
   stop    |   bikes   | docks
-----------+-----------+-------
 Tech Park | Tech Park |    28
(1 row)
```

Two `station` tables met in one query and didn't argue.

### One query, two answers

Writing the schema in front of every name gets old fast. It seems easier to put both into
`search_path` and get by with short names from then on. Try it twice, in a different
order, and the third time don't put in anything:

```bash
psql -d olkhovsk -Atc "SET search_path = velo, tram" -c "SELECT count(*) FROM station"
psql -d olkhovsk -Atc "SET search_path = tram, velo" -c "SELECT count(*) FROM station"
psql -d olkhovsk -c "SELECT count(*) FROM station"
```

```
SET
16
SET
14
ERROR:  relation "station" does not exist
LINE 1: SELECT count(*) FROM station
                             ^
```

The `-At` flags take away the frame around the table. The first answer is bike share
stations, and the second is tram stops. The query is the same, and there's no error. What
decided it was the order of the list, and the list itself can be a long way from the
query: one line up, in someone else's file, in the connection settings.

The third time, Postgres took the default list. It has `public` and a schema named after
the user, if anyone created one. There are no tables there, so we got an error. Of the
three answers, this is the most useful one: it tells you that the question is incomplete.

⚠️ Keep one schema with tables in `search_path`, and short names will have one meaning. If
you write a query across two datasets, put the schema in front of every table.

### Who guards base.psql

The description of the bike share is written by a program, but `base.psql` is written by
hand. One wrong word is all it takes. Put the wrong schema before `load.psql`,
`SET search_path = tram;`, and run the test:

```bash
mvn test -Dtest=BaseFilesTest
```

```
[ERROR]   BaseFilesTest.everySetGoesToItsOwnSchema:61
Expecting actual:
…
to contain:
  "SET search_path = velo;
\ir load.psql
"
```

Put `velo` back. The test reads the files as text and doesn't need a database. It checks
three more things: the label against the version in the dataset's passport, the headers of
the neighbor's files against the neighbor's tables, and the link between the datasets. The
next part is about that one.

---

## Part 3. A link between datasets

### The key that was refused

A foreign key keeps a ride from referring to a rider who doesn't exist. It works the same
way between schemas. Let's call a key like that a **link** and put one from the stops to
the stations:

```bash
psql -d olkhovsk -c "ALTER TABLE tram.station
  ADD FOREIGN KEY (bike_station_id) REFERENCES velo.station (id)"
```

```
ERROR:  insert or update on table "station" violates foreign key constraint "station_bike_station_id_fkey"
DETAIL:  Key (bike_station_id)=(17) is not present in table "station".
```

Before adding a key, Postgres checks the rows that are already in the table. One of
them failed the check, and there's no key. It's the Boatyard: the portal has already
written the station down, but the bike share hasn't opened it yet.

This isn't a loading error. Both datasets are intact, and each matches its source. They
just don't match each other, and with two owners, that will happen often.

### NOT VALID: I vouch for the new rows

What do you do with the number 17? You can't erase it: it's someone else's data, and
`tram/SOURCE.md` promises that it hasn't been changed. You can do without a key, but then
tomorrow 99 will end up in that column, and 1700 after it.

There's a third way. The words **`NOT VALID`** at the end of the command tell Postgres to
add the key and skip the check of the old rows. With new ones, it's strict from the start.
That's how the link is written, in the `schema/links.sql` file:

```sql
ALTER TABLE tram.station
    ADD CONSTRAINT x_tram_station_bike_station_id__velo_station
    FOREIGN KEY (bike_station_id) REFERENCES velo.station (id) NOT VALID;
```

`base.psql` ran this file last, so the link is already in the database. Add a stop with a
station id that the bike share doesn't have:

```bash
psql -d olkhovsk -c "INSERT INTO tram.station VALUES (15, 'New Stop', 3, 99)"
```

```
ERROR:  insert or update on table "station" violates foreign key constraint "x_tram_station_bike_station_id__velo_station"
DETAIL:  Key (bike_station_id)=(99) is not present in table "station".
```

The link works in the other direction too. Once the bike share opens station 17, Postgres
won't let you delete it: the Boatyard points to it. And then you'll be able to check the
old rows with `VALIDATE CONSTRAINT`.

⚠️ `NOT VALID` is a promise about new rows only. If you come across it in someone else's
database, don't assume that every id in the column has something behind it. You can see it
in the table's description, at the very end of the line:

```bash
psql -d olkhovsk -c "\d tram.station"
```

```
…
Foreign-key constraints:
    "station_line_id_fkey" FOREIGN KEY (line_id) REFERENCES tram.line(id)
    "x_tram_station_bike_station_id__velo_station" FOREIGN KEY (bike_station_id) REFERENCES velo.station(id) NOT VALID
```

### A name you can find it by

Reread the first error in this part. It names a table twice, and both times it's
`station`. But those are different tables: stops in the first line, stations in the
second. Postgres didn't say which schemas. It made up the name of the key by itself,
`station_bike_station_id_fkey`, and that doesn't clear anything up either.

So we name links ourselves, and always the same way: `x`, where from, two underscores,
where to. In the second error, that name saved the day: you can see both `tram_station`
and `velo_station` in it.

⚠️ A name in Postgres can be up to 63 bytes long. Postgres will cut off the rest and tell
you so in a `NOTICE`, which is easy to miss in a long load. After that, two long names may
turn out the same. `BaseFilesTest` keeps an eye on the rule and the length.

### How `hammerhall-data` does it

There's a shared database there, `world-db-v1`: twelve datasets, each in its own schema.
The description puts it briefly (translated here from Russian): "A dataset's schema is
[its release as is](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/README.md?plain=1#L65-L73)."
Names collided there too: three datasets at once turned out to have a `payments` table.
The loader does the same thing as our `base.psql`:
[it creates a schema, sets `search_path`](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/load-world.sh#L504-L508),
and runs the files of the release.

There are hundreds of links between datasets there, and they're named
[by the same rule](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/world-links.sql#L690).
When a name is too long, the program adds a hash to it, so that no two end up the same.
When old rows fail the check, the link is added
[with `NOT VALID`](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/world-links.sql#L596-L598).

One more thing there is worth borrowing. Every dataset needs cities and countries, but
they're stored once, in a schema of their own, and the others refer to it. If your
datasets need a common list, give it its own schema, not a corner in one of theirs.

---

## Part 4. The dataset was reissued

### First ask who will be affected

There's a new `velo`. You replace a dataset as a whole: drop the schema and load it
again. Before you do, ask the database what will go along with it. Without the word
`CASCADE`, the command won't touch a schema that isn't empty, but it will list
everything:

```bash
psql -d olkhovsk -c "DROP SCHEMA velo"
```

```
ERROR:  cannot drop schema velo because other objects depend on it
DETAIL:  table velo.station depends on schema velo
constraint x_tram_station_bike_station_id__velo_station on table tram.station depends on table velo.station
table velo.bike depends on schema velo
…
HINT:  Use DROP ... CASCADE to drop the dependent objects too.
```

Look at the third line. It isn't about the bike share, it's about the neighbor's table.
`CASCADE` takes away everything in the schema, and everything that depended on it,
wherever that may be.

### The link is gone, and the database is happy

Drop the schema, load the dataset back into the same place, and repeat the insert that the
database turned away a little while ago:

```bash
psql -d olkhovsk -c "DROP SCHEMA velo CASCADE"
psql -q -d olkhovsk -v out=out -v profile=small \
  -c "CREATE SCHEMA velo" -c "SET search_path = velo" -f schema/load.psql
psql -d olkhovsk -c "INSERT INTO tram.station VALUES (15, 'New Stop', 3, 99)"
```

```
NOTICE:  drop cascades to 6 other objects
DETAIL:  drop cascades to table velo.station
drop cascades to constraint x_tram_station_bike_station_id__velo_station on table tram.station
…
The database is ready.
INSERT 0 1
```

The bike share came back down to the last row, and the load is satisfied. But a stop with
station 99 went in without any objection: there's no link anymore. One line in a `NOTICE`
told you about the loss, and in a script, nobody will read it.

The dataset couldn't have brought the link back: it doesn't know it has neighbors. That's
exactly why the link is in a separate file. Delete the extra stop, run `links.sql`, and
label the schema, because the label went away with it:

```bash
psql -d olkhovsk -c "DELETE FROM tram.station WHERE id = 15"
psql -d olkhovsk -f schema/links.sql
psql -d olkhovsk -c "COMMENT ON SCHEMA velo IS 'velo-data-v2, small'"
```

```
DELETE 1
ALTER TABLE
COMMENT
```

⚠️ The stop has to go before `links.sql`. Leave it there, and the link will be added
without a word: `NOT VALID` doesn't check old rows. So run the file with the links right
after loading the dataset, before anyone has written anything to the neighbor's schema.

### One extension for the whole database

The home stations of the bikes are guarded by a rule that needs the `btree_gist`
extension ([Article 16](https://hammerhall.io/en/ledger/data/16-history)). An extension
is installed in a database once, but what's in it has to live in some schema too. If you
don't say which, it goes into the first schema on the list, and that's `velo`. Drop that
one with `CASCADE`, and the extension disappears from the whole database, along with
other people's rules that relied on it. That's why `velo.sql` says `WITH SCHEMA public`.

You pay for that when you move out. Make a dump
([Article 15](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile)) of a single
schema with the `-n` flag, and restore it into an empty database:

```bash
pg_dump -Fc -n velo -d olkhovsk -f target/velo.dump
createdb moved
pg_restore --no-owner --exit-on-error -d moved target/velo.dump
```

```
pg_restore: error: could not execute query: ERROR:  data type bigint has no default operator class for access method "gist"
…
    ADD CONSTRAINT home_once EXCLUDE USING gist (bike_id WITH =, daterange(valid_from, valid_to) WITH &&);
```

The tables and the rows arrived, but the rule didn't. The extension belongs to the whole
database: it goes into a dump of the database, but not into a dump of one schema. Install
it first, and everything will be restored:

```bash
dropdb moved && createdb moved
psql -d moved -c "CREATE EXTENSION btree_gist"
pg_restore --no-owner --exit-on-error -d moved target/velo.dump
```

That won't work with the trams. A dump of the `tram` schema will trip over the link: it
leads to `velo`, and the new database has no such schema.

### What it costs

One database for several datasets gives you queries across them and a key between them. In
return, there's more work:

* the order of loading: datasets, labels, links. Reissuing a single dataset takes all
  three steps too;
* a schema on every table in queries that cross the border;
* the load is no longer "all or nothing." Each dataset finishes its own transaction, and
  if the link fails, the datasets stay in the database without it;
* each dataset has its own license. If you hand over the whole database, include
  `tram/SOURCE.md`: CC BY 4.0 requires you to name the author of the stops
  ([Article 1](https://hammerhall.io/en/ledger/data/1-why-own-data)).

If there's no question that needs both datasets at once, keep them apart.

You don't need the test databases anymore:
`dropdb proba && dropdb apart && dropdb moved` will delete them.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. Why shouldn't you rename the neighbor's table to `tram_station`, even though the key
   would work after that?
2. There isn't a word about schemas in `load.psql`. How did it manage to load the bike
   share into `velo`?
3. A colleague sends you the query `SELECT count(*) FROM station`. They get 14, you get
   16, and there are no errors. What will you ask first?
4. An ordinary key on the stops was refused. Which row got in the way, and why isn't that
   a loading error?
5. A link was added with `NOT VALID`. What will the database let through, and what won't
   it accept anymore?
6. The bike share was dropped with `CASCADE` and loaded again, and all the numbers
   matched. What is the database missing?
7. Why do you delete the stop with station 99 before `links.sql`, and not after?
8. A dump of the `velo` schema alone wouldn't restore into an empty database. What isn't
   in it?

---

## What's next

The city sends stations and stops as a snapshot. Working days and days off seem like
something you could work out yourself: Saturday, Sunday, and a list of holidays.
[Article 19, "Work calendar"](https://hammerhall.io/en/ledger/data/19-work-calendar): why
you can't, and where a working Saturday came from.

## Sources

* [PostgreSQL: Schemas](https://www.postgresql.org/docs/current/ddl-schemas.html): the
  full name, `public`, and how `search_path` works;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html):
  what `NOT VALID` promises and what it doesn't;
* [PostgreSQL: CREATE EXTENSION](https://www.postgresql.org/docs/current/sql-createextension.html):
  which schema an extension goes into;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html): the
  `-n` flag, and why a dump like that may fail to restore;
* [hammerhall-data: the loader of the shared database](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/world/load-world.sh):
  the same steps for twelve datasets.

---

## The full example, with imports

This is the `velo` sandbox after Article 18: new files, plus two lines in
`.gitattributes`. You need JDK 25, Maven, Python 3, `gzip`, and Postgres 16 or newer with
`contrib`. The commands have been run on Linux with PostgreSQL 16.15 and 17.12, and the
database ones on Windows too, in Docker, with the `postgres:17-alpine` image. The other
files come from [Articles 1–17](https://hammerhall.io/en/ledger/data/1-why-own-data) and
stay as they are. The article adds no generator code, and the dataset stays the same.

A command creates the neighbor's tables. Run it from the project root. The fields here are
separated by a vertical bar, and `tr` turns it into a tab: when you copy from a page, tabs
often turn into spaces.

```bash
mkdir -p tram
tr '|' '\t' > tram/line.tsv <<'EOF'
id|name
1|Train Station — Tech Park
2|River Port — North Market
3|Circle Line
EOF
tr '|' '\t' > tram/station.tsv <<'EOF'
id|name|line_id|bike_station_id
1|Train Station|1|1
2|City Theater|1|10
3|University|1|7
4|Stadium|1|11
5|Tech Park|1|15
6|River Port|2|2
7|Embankment|2|9
8|Potters Street|2|6
9|North Market|2|8
10|Depot|2|\N
11|Linden Avenue|3|12
12|Hospital|3|14
13|Boatyard|3|17
14|Old Mill|3|\N
EOF
```

The neighbor's description and its load:

```sql
-- tram/tram.sql
-- The trams of Olkhovsk: someone else's dataset, from the city's portal as is. We didn't name the tables.
CREATE TABLE line (
    id integer PRIMARY KEY,
    name text NOT NULL
);
COMMENT ON TABLE line IS 'Lines';

CREATE TABLE station (
    id integer PRIMARY KEY,
    name text NOT NULL,
    line_id integer NOT NULL REFERENCES line (id),
    bike_station_id integer
);
COMMENT ON TABLE station IS 'Stops';
COMMENT ON COLUMN station.bike_station_id IS 'Id of the bike share station nearby; empty means there is none';
```

```sql
-- tram/load.psql
-- The trams go wherever search_path points. In one transaction, like the bike share.
\set ON_ERROR_STOP 1
SET client_encoding = 'UTF8';
BEGIN;
\ir tram.sql
\copy line FROM 'tram/line.tsv' WITH (FORMAT text, HEADER true)
\copy station FROM 'tram/station.tsv' WITH (FORMAT text, HEADER true)
COMMIT;
```

`tram/SOURCE.md`:

```markdown
# tram — the trams of Olkhovsk

An example neighbor dataset: lines and stops, snapshot 2026-12-01. The city, lines, and portal are invented.

Source: Tram Stops, Olkhovsk Open Data Portal, https://opendata.example.org/olkhovsk/tram;
license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). The data is unchanged.
```

The shared database and the link:

```sql
-- schema/base.psql
-- Two datasets in one database: each has its own schema, with the links between them on top.
--
--   createdb olkhovsk
--   psql -q -d olkhovsk -v out=out -v profile=small -f schema/base.psql
--
-- Run it from the project root; out is the folder of the velo release, checked with tools/check_release.py.
\set ON_ERROR_STOP 1
CREATE SCHEMA velo;
CREATE SCHEMA tram;

-- a name without a schema is created and looked up where search_path points: load.psql knows no neighbors
SET search_path = velo;
\ir load.psql
SET search_path = tram;
\ir ../tram/load.psql
RESET search_path;

-- what's in the database is written on the schemas themselves: \dn+
\set velo 'velo-data-v2, ':profile
COMMENT ON SCHEMA velo IS :'velo';
COMMENT ON SCHEMA tram IS 'tram, snapshot 2026-12-01';

\ir links.sql
\echo 'The shared database is ready.'
```

```sql
-- schema/links.sql
-- The links between datasets, in a file of their own: reload a reissued dataset, and this brings them back.
-- NOT VALID: new rows are checked, old ones aren't. The portal has an id the bike share doesn't have yet.
ALTER TABLE tram.station
    ADD CONSTRAINT x_tram_station_bike_station_id__velo_station
    FOREIGN KEY (bike_station_id) REFERENCES velo.station (id) NOT VALID;
```

A rule for git, so that it doesn't change line endings on Windows:

```
# .gitattributes — append to the end
# Someone else's dataset: neither we nor git edit its files.
tram/* text eol=lf
```

The test:

```java
// src/test/java/example/velo/schema/BaseFilesTest.java
package example.velo.schema;

import example.velo.passport.Passport;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.regex.MatchResult;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/** The shared database is written by hand; this test keeps it in step with both schemas. */
class BaseFilesTest {
    private static final Pattern LINK = Pattern.compile(
            "ALTER TABLE (\\w+)\\.(\\w+)\\s+ADD CONSTRAINT (\\w+)\\s+FOREIGN KEY \\((\\w+)\\)"
                    + " REFERENCES velo\\.(\\w+) \\(id\\)");

    private static String text(String first, String... more) throws IOException {
        return Files.readString(Path.of(first, more));
    }

    private static List<MatchResult> links() throws IOException {
        List<MatchResult> found = LINK.matcher(text("schema", "links.sql")).results().toList();
        assertThat(found).as("links in links.sql").isNotEmpty();
        return found;
    }

    /** A link points to a table the bike share has, and the types on both sides are the same. */
    @Test
    void linkPointsToARealTableOfTheSameType() throws IOException {
        for (MatchResult link : links()) {
            Table<?> target = VeloSchema.tables().stream()
                    .filter(t -> t.name().equals(link.group(5))).findFirst().orElseThrow();
            String type = target.columns().getFirst().type().sql();

            assertThat(text("tram", "tram.sql")).contains("CREATE TABLE " + link.group(2) + " (")
                    .contains("    " + link.group(4) + " " + type);
        }
    }

    /** Postgres cuts a name longer than 63 bytes, and two long names may become one. */
    @Test
    void linkNameFits() throws IOException {
        for (MatchResult link : links()) {
            assertThat(link.group(3).getBytes(StandardCharsets.UTF_8)).hasSizeLessThanOrEqualTo(63);
            assertThat(link.group(3)).isEqualTo("x_%s_%s_%s__velo_%s".formatted(
                    link.group(1), link.group(2), link.group(4), link.group(5)));
        }
    }

    /** Before each dataset comes its schema: mix them up, and the neighbor's tables land in the wrong one. */
    @Test
    void everySetGoesToItsOwnSchema() throws IOException {
        assertThat(text("schema", "base.psql"))
                .containsSubsequence("CREATE SCHEMA velo;", "CREATE SCHEMA tram;")
                .contains("SET search_path = velo;\n\\ir load.psql\n")
                .contains("SET search_path = tram;\n\\ir ../tram/load.psql\n")
                .containsSubsequence("\\ir ../tram/load.psql", "\\ir links.sql");
    }

    /** The version written on the schema is the one in the dataset's passport. */
    @Test
    void schemaIsSignedWithTheVersion() throws IOException {
        String version = Passport.read(Path.of(Passport.FILE)).get("version");

        assertThat(text("schema", "base.psql")).contains("\\set velo '" + version + ", ':profile");
    }

    /** The headers of the neighbor's files are the columns of its tables, in the same order. */
    @Test
    void neighbourFilesMatchTheirTables() throws IOException {
        for (String table : List.of("line", "station")) {
            String body = text("tram", "tram.sql")
                    .split("CREATE TABLE " + table + " \\(\n")[1].split("\n\\);")[0]; // between ( and )
            List<String> columns = body.lines().map(l -> l.strip().split(" ")[0]).toList();

            assertThat(text("tram", table + ".tsv").lines().findFirst())
                    .hasValue(String.join("\t", columns));
        }
    }
}
```
