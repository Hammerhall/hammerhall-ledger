# One schema definition: CREATE TABLE, a TSV file, and a test that catches schema drift

> "Make Your Own Database" · Article 3 · 25 min read
>
> **Who it's for.** A column was added to the database, but the data file was
> forgotten, or the other way around. To follow along, you'll need JDK 25,
> Maven, and the `velo` sandbox after
> [Article 2](https://hammerhall.io/en/ledger/data/2-source-snapshot). You
> don't have to install a database for this article.
>
> **What's inside.** Where a table's columns are actually written down, and
> how those places drift apart. A description in Java from which a program
> writes both the `CREATE TABLE` and the rows of the file. And a test that
> goes red when the schema file falls behind the description.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why describe a table once

Someone asked for a new column: how many docks at a station have charging. It went
into the database with a single line. The next day a fresh dataset was being loaded
into an empty database, and the load stopped:

```
ERROR:  missing data for column "electric_docks"
CONTEXT:  COPY station, line 2: "1	Railway Square	58.41262	36.23518	30"
```

The database expects six columns, and the file has five. The program that writes the
file didn't know about the new column. Neither did the dataset's description or the
file's header. The columns of one table are written down in several places, and only
one of them was changed.

The message was printed by Postgres 16. By the end of this series, that's the database
our dataset will live in, and `COPY` is its command for loading files, covered in
[Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download).

If you came for one answer, here it is. Describe the table once, in code: the column's
name, its type, a comment, and where to get the value. Let a program write the
`CREATE TABLE` command, the file's header, and every one of its rows.

🔑 There is one description, and a program writes everything else from it.

The example is the same, the bike share of an invented city, Olkhovsk: stations,
bikes, riders, rides. There's no bike share in `hammerhall-data`: it's an example for
the article.

### The sandbox

Take the new files from "The full example" and put them into `velo` on top of the old
ones. The `import` lines are there too: the short snippets leave them out. One file is
missing on purpose, because a program will write it:

```bash
mkdir schema
mvn compile
java -cp target/classes example.velo.schema.Ddl
```

```
schema/velo.sql: tables 4
```

Now there's something to check. Build it with the tests: there are 45, and all of them
are green:

```bash
mvn verify
```

---

## Part 1. One column, several places

### In the file: TSV

A dataset is published as files, one per table. A simple format for that is
**TSV** (tab-separated values). A line of the file is a row of the table, and
the first line holds the column names. The station snapshot from Article 2 is
written this way too.

Why not CSV, where a comma separates the fields? Commas turn up in the text itself,
and then the field goes into quotes. If the text has quotes as well, you need rules
for the quotes. A tab almost never appears in a station's name. TSV simply forbids it
inside a field, and no other rules are needed.

### In the database: DDL

A **schema** is the list of tables: which columns they have, of what type, and how the
tables are connected. You explain it to the database with commands called **DDL**
(data definition language). The main one is `CREATE TABLE`:

```sql
CREATE TABLE bike (
    id bigint PRIMARY KEY,
    kind text NOT NULL,
    home_station_id integer NOT NULL REFERENCES station (id),
    since date NOT NULL
);
COMMENT ON TABLE bike IS 'Bikes';
COMMENT ON COLUMN bike.id IS 'Bike id';
…
```

* `bigint`, `text`, `date` are types: a big integer, text, a day;
* `PRIMARY KEY` is the row's id. It never repeats and is never empty;
* `NOT NULL` means the column won't have empty values;
* `REFERENCES station (id)` is a reference. The database won't accept a bike from
  station 99 if there's no such station;
* `COMMENT` puts an explanation right into the database. Everyone who looks at the
  table will see it, with no separate description to hunt for.

### How they drift apart

The first version usually looks like this:

```java
// fragment: three lists of columns, each one edited separately
String ddl = "CREATE TABLE station (id integer, name text, lat double precision, lon double precision, …)";
String header = "id\tname\tlat\tlon\tdocks";
String line = s.id() + "\t" + s.name() + "\t" + s.lat() + "\t" + s.lon() + "\t" + s.docks();
```

`\t` is that same tab. On the day they're written, all three lists are right. After
that they're edited one at a time:

| what was done | what the database will say |
|---|---|
| added a column only to the database | `missing data for column "electric_docks"` |
| added it only to the file | `extra data after last expected column` |
| swapped two columns only in the database | nothing |
| forgot to update a comment | nothing |

In the first two cases the load failed, and that's the good outcome. The third
is worse. In the `CREATE TABLE`, `lat` and `lon`, latitude and longitude,
traded places. The file is the same, the load went through, and all 16
stations are there. Here's the first one:

```
 id |      name      |   lat    |   lon    
----+----------------+----------+----------
  1 | Railway Square | 36.23518 | 58.41262
```

`COPY` didn't compare the names. It was told to skip the first line, and it
lays out the fields in order. Both columns hold fractions, so the database
didn't notice. And Olkhovsk moved almost three thousand kilometers, to Iran.

💡 `COPY` can compare the header with the table if you ask it to: `HEADER MATCH`. That
will catch a swap, but only during the load, on the computer of the person who
downloaded the dataset. It's better if the swap never happens at all.

---

## Part 2. The description everything is written from

### A column knows everything about itself

Let's gather everything there is to know about a column into one record:

```java
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value) {
```

A name, a type, the table it refers to, and an explanation in words. The last field,
`value`, matters most: it's a function that gets the value. Hand it a station, and it
returns, say, the number of docks. `T` is the record the value is taken from:
`Station`, `Bike`, `Ride`.

A table is a name, an explanation, and a list of columns. Here are the stations in
full:

```java
public static final Table<Station> STATION = new Table<>("station", "Bike share stations", List.of(
        Column.of("id", INT, "Station id at the source", Station::id),
        Column.of("name", TEXT, "Name", Station::name),
        Column.of("lat", DOUBLE, "Latitude, degrees", Station::lat),
        Column.of("lon", DOUBLE, "Longitude, degrees", Station::lon),
        Column.of("docks", INT, "How many bikes the rack holds", Station::docks)));
```

`Station::docks` is that function: "take `docks` from the station." In tables with
references, the line ends with `.ref("station")`. All four tables sit side by side in
the `VeloSchema` class.

The header and a line of the file now go through the same list:

```java
public String header() {
    return columns.stream().map(Column::name).collect(Collectors.joining("\t"));
}

public String line(T row) {
    return columns.stream().map(c -> c.text(row)).collect(Collectors.joining("\t"));
}
```

For the first station, these two methods give:

```
id	name	lat	lon	docks
1	Railway Square	58.41262	36.23518	30
```

The snapshot from Article 2 starts exactly the same way. A station was read from the
file, turned into a `Station` record, and turned back into a line, and nothing got
lost along the way. A test keeps an eye on this, `stationLinesMatchTheSource`, and
we'll need it soon.

Reorder the columns in the description, and they move everywhere at once. The
header and the line have nothing left to disagree about.

### A type answers twice

The number of docks is an `integer` in the database and digits in the file. A day is a
`date` in the database and `2026-06-01` in the file. Write these answers down in
different places, and one day they'll disagree. So a single enum, `ColType`, answers
both questions. The type's name in the database is right next to the value,
`INT("integer")`, and a method gives the text for the file:

```java
public String text(Object value) {
    return switch (this) {
        // Locale.ROOT: a Russian locale would put a comma where the point should be
        case DOUBLE -> String.format(Locale.ROOT, "%.5f", (Double) value);
        case TEXT -> clean((String) value);
        // numbers as digits, LocalDate as 2026-06-01, Instant as 2026-06-01T09:00:00Z
        case INT, BIGINT, DATE, MOMENT -> value.toString();
    };
}
```

You could choose a different form for a value. We write the start of a ride as
`2026-06-01T09:00:00Z`, where the Z at the end means UTC, coordinated universal time.
In `hammerhall-data` there's a number in the same spot: how many seconds have passed
since 1970. The database doesn't take that for a date, so it's converted during the
load. Either way works, as long as the form in the file and the type in the database
are written side by side, in one value of `ColType`.

⚠️ Look at `Locale.ROOT`. A **locale** is the language and country settings, which
Java takes from the system. On a computer with Russian settings (German ones do the
same), `String.format` without a locale writes a fraction with a comma. Remove
`Locale.ROOT` and build:

```
[ERROR]   TableTest.localeOfTheMachineDoesNotMatter:44
expected: "58.41262"
 but was: "58,41262"
```

The database won't accept a file like that:

```
ERROR:  invalid input syntax for type double precision: "58,41262"
```

The test switches on a Russian locale on purpose, so it goes red on any machine.
Without it, the bug would live only on some of the team's computers. Put `Locale.ROOT`
back.

### What doesn't go into the file

The `clean` method turns away text with a tab, a line break, or a backslash, and an
empty string too. With the first two it's clear why: the line of the file would fall
apart. The backslash is trickier. For `COPY` it starts a special sequence, and
"River\Port" would load as "RiverPort" without a single error.

We could learn to escape these characters; `COPY` has rules for that. But a station
name with a tab inside almost certainly means the source is damaged. Better to stop
and take a look at it.

---

## Part 3. A schema file that doesn't fall behind

### A program writes the CREATE TABLE

The `Ddl` class goes through the same columns and puts the command together:

```java
for (Column<?> c : t.columns()) {
    // the first column is the key; the dataset has no empty values, so the rest are NOT NULL
    String rule = lines.isEmpty() ? " PRIMARY KEY" : " NOT NULL";
    String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
    lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
    comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
}
```

The order of the tables matters too. A ride refers to a bike. Create the rides first,
and the database will answer `relation "bike" does not exist`. `Ddl` checks this on
its own, long before any database. In `VeloSchema.tables()`, put the rides right after
the stations, and it will refuse to write the file:

```
ride.bike_id: table bike is not described above
```

Java writes an exception's message to the error stream, not to the regular output. If
you ever see gibberish there, add a second flag, `-Dstderr.encoding=UTF-8`, to the one
from Article 1, `-Dstdout.encoding=UTF-8`.

Put the order back. You've already seen the file that `Ddl` wrote: the command for the
bikes in Part 1 came from `schema/velo.sql`. In all, it has four tables and a comment
on every column.

⚠️ The program writes the file itself. It could print to the screen and leave the
saving to `>`, but in a Windows console that's an easy way to get a file in a
different encoding.

### Why keep what a program writes

You can get this file at any moment, and still it's in the repository. People create a
database from it, and for that they need neither Java nor Maven. It's read by those
who know SQL and don't know Java. And when the schema changes, the commit shows the
command itself, not just an edit in a class.

The price is a risk: the file can fall behind. Someone edited the description, forgot
to run `Ddl`, and once again the column isn't written everywhere. So there's a test
right next to it:

```java
@Test
void schemaFileIsUpToDate() throws IOException {
    assertThat(Files.readString(Ddl.FILE))
            .as("update it: java -cp target/classes example.velo.schema.Ddl")
            .isEqualTo(Ddl.script(VeloSchema.tables()));
}
```

It writes the schema again, in memory, and compares it with the file character by
character. The string in `as` ends up in the message: the test went red, and here's
the command that fixes it.

### Add a column

Let's add the charging column once more, but this time to the description. In
`VeloSchema`, in the `STATION` table, replace the last line with two:

```java
// fragment: Olkhovsk has no docks with charging yet, so it's zero everywhere
        Column.of("docks", INT, "How many bikes the rack holds", Station::docks),
        Column.of("electric_docks", INT, "How many docks have charging", s -> 0)));
```

This zero is real: we know there are no such docks. Don't confuse it with "no data"
from Article 2. Build:

```
[ERROR]   DdlTest.schemaFileIsUpToDate:20 [update it: java -cp target/classes example.velo.schema.Ddl]
expected:
  "-- Schema of the velo dataset. Written by the Ddl program from VeloSchema: don't edit by hand.
…
      electric_docks integer NOT NULL
…
[ERROR]   TableTest.stationLinesMatchTheSource:35
expected: "1	Railway Square	58.41262	36.23518	30"
 but was: "1	Railway Square	58.41262	36.23518	30	0"
```

The first test prints both schemas in full; here they're shortened. It says that the
schema file doesn't have the column, and it suggests the command. The second one shows
that a line of the data file is already new, with a zero at the end. Nobody edited it:
it grew along with the description.

Run the command from the hint and build once more:

```bash
java -cp target/classes example.velo.schema.Ddl
mvn verify
```

```
[ERROR]   TableTest.stationLinesMatchTheSource:35
expected: "1	Railway Square	58.41262	36.23518	30"
 but was: "1	Railway Square	58.41262	36.23518	30	0"
…
[ERROR] Tests run: 45, Failures: 1, Errors: 0, Skipped: 0
```

The schema has caught up with the description: `velo.sql` now has both the column and
the comment on it. What's still red is the test where a station's line is written by
hand. That's how it should be. The dataset changed, and a person has to confirm it by
adding a zero to the test.

One line in the description changed the `CREATE TABLE`, the comment, the header, and
every line of the file. At the beginning of the article that took four edits, and
three of them were forgotten.

Put the description back as it was and compile the classes, `mvn -q compile`. Then run
`Ddl` once more, and `mvn verify`: the sandbox is green again. The charging column
won't be in the next articles.

### A typo is drift too

The test doesn't count tables or search the file for column names. It compares the
whole text, so it sees the small things too. Edit one comment in the description and
don't run `Ddl`, and the same `schemaFileIsUpToDate` will go red. People read the
comments, and an old comment on a new column will mislead them more surely than no
comment at all.

---

## Part 4. What else is written from the description

### How `hammerhall-data` does it

In `hammerhall-data` the description works the same way, only there are more tables:
the store dataset has over forty. Here's what
[the code itself](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/schema/Table.java#L9-L10)
says about it (the comments there are in Russian; here they're translated):

```
There is one table description: the TSV (field order and types), the DDL, the ER diagram, and the fields in
SOURCE.md.
```

The DDL there comes out as two files. The first creates the tables, the second adds
the keys and references, and the load runs between them. `velo` has one file: the
tables are small, and the references are checked right away, on every row.

An ER diagram is a picture of the schema: tables and the lines between them. A program
draws it too, and the rule for the lines had to be put into words. Almost every table
refers to a shared one, such as the list of cities. Draw every connection in every
picture, and that table will gather, as
[the comment](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/schema/SchemaDot.java#L204-L207)
puts it, "a bundle of someone else's lines." So the picture of a group of tables shows
only the connections that start from that group. A person would do this without
thinking, but a program has to be told.

The pictures are kept fresh with the same technique as ours. Each one stores the
checksum of the text it was drawn from. If the description changed and the picture was
forgotten, the checksums don't match and the test is red.

### What it costs

* **The schema is now edited in Java.** Someone who knows only SQL can't add a column
  on their own. For reading, they have `velo.sql`.
* **The program can do only what it was taught.** A new type means a new value in
  `ColType` and an answer to both of its questions.
* **The description is poorer than SQL itself.** It has no rules like "a ride ends
  after it starts." That's on purpose: in
  [Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt) we'll plant
  errors in the dataset, and a database with such rules wouldn't accept it.

For a single table of three columns, all this is too much: three lines by hand will
do. The description pays off when two places have to know about the same column: the
database and the file. With a dataset, that's true from day one.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. A column was added to the database but not to the file. What will the load say? And
   the other way around?
2. Why did the load go through without an error when `lat` and `lon` were swapped?
   With which two station columns wouldn't that work?
3. Why does a column's description hold a function, and not just a name and a type?
4. Your tests are green, but a colleague's file has commas instead of points. Where do
   you look?
5. Why does `clean` refuse a backslash, even though it doesn't break the line of the
   file?
6. You can get `velo.sql` at any moment. Why is it in the repository, and what makes
   sure it doesn't fall behind?
7. You added a column, and two tests went red. Which one does the command fix, and
   which one do you edit by hand? Why?

---

## What's next

There are stations, there's a schema, and the other three tables are empty. The bikes,
riders, and rides will be made up by a program, and it has to make up the same thing
every time.
[Article 4, "Repeatable randomness"](https://hammerhall.io/en/ledger/data/4-repeatable-randomness):
why one extra random number changes the whole dataset.

## Sources

* [PostgreSQL: CREATE TABLE](https://www.postgresql.org/docs/current/sql-createtable.html):
  types, keys, and references;
* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html): the "Text
  Format" section: tabs, the backslash, and `HEADER`;
* [PostgreSQL: COMMENT](https://www.postgresql.org/docs/current/sql-comment.html):
  comments inside the database and how to see them;
* [IANA: text/tab-separated-values](https://iana.org/assignments/media-types/text/tab-separated-values):
  the whole TSV format on one page;
* [Graphviz: DOT Language](https://graphviz.org/doc/info/lang.html): the language that
  `hammerhall-data` uses to describe its schema pictures.

---

## The full example, with imports

This is the `velo` sandbox after Article 3: only the new and changed files. Put them
at the paths in their first lines. Replace the `.gitattributes` file: it has gained a
rule for the schema file.

`schema/velo.sql` itself isn't here on purpose: your own `Ddl` will write it. The
commands are at the beginning of the article.

`.gitattributes`:

```
# The input snapshot is bytes under a sha256 checksum: git must not change its line endings (core.autocrlf on Windows).
src/main/resources/source/* -text
# A test compares the schema file character by character: its line endings are the same on every machine.
schema/*.sql text eol=lf
```

```java
// src/main/java/example/velo/schema/ColType.java
package example.velo.schema;

import java.util.Locale;

/**
 * A column type: what it is called in the database and how a value is written to a TSV file. Both answers are
 * in one place: otherwise the database would expect one thing and the file would bring another.
 */
public enum ColType {
    INT("integer"),
    BIGINT("bigint"),
    DOUBLE("double precision"),
    TEXT("text"),
    DATE("date"),
    MOMENT("timestamptz");

    private final String sql;

    ColType(String sql) {
        this.sql = sql;
    }

    /** The type in Postgres. */
    public String sql() {
        return sql;
    }

    /** The value as text for TSV. */
    public String text(Object value) {
        return switch (this) {
            // Locale.ROOT: a Russian locale would put a comma where the point should be
            case DOUBLE -> String.format(Locale.ROOT, "%.5f", (Double) value);
            case TEXT -> clean((String) value);
            // numbers as digits, LocalDate as 2026-06-01, Instant as 2026-06-01T09:00:00Z
            case INT, BIGINT, DATE, MOMENT -> value.toString();
        };
    }

    /** A tab or a line break would break the file, and a backslash would break the load into Postgres. */
    private static String clean(String s) {
        if (s.isEmpty() || s.contains("\t") || s.contains("\n") || s.contains("\\")) {
            throw new IllegalArgumentException("this text can't be written to TSV: '" + s + "'");
        }
        return s;
    }
}
```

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
 */
public record Column<T>(String name, ColType type, String ref, String about, Function<T, Object> value) {

    /** An ordinary column, without a reference. */
    public static <T> Column<T> of(String name, ColType type, String about, Function<T, Object> value) {
        return new Column<>(name, type, null, about, value);
    }

    /** The same column, but with a reference to an id in the table {@code table}. */
    public Column<T> ref(String table) {
        return new Column<>(name, type, table, about, value);
    }

    /** The column's value in this record, as text for TSV. */
    String text(T row) {
        return type.text(value.apply(row));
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
 */
public record Table<T>(String name, String about, List<Column<T>> columns) {
    public Table {
        columns = List.copyOf(columns);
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
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;

import java.util.List;

import static example.velo.schema.ColType.BIGINT;
import static example.velo.schema.ColType.DATE;
import static example.velo.schema.ColType.DOUBLE;
import static example.velo.schema.ColType.INT;
import static example.velo.schema.ColType.MOMENT;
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
            Column.of("home_station_id", INT, "Home station", Bike::homeStation).ref("station"),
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
            Column.of("price_kop", BIGINT, "Price, kopecks", Ride::priceKop)));

    /** All tables; a table that is referred to comes before the one that refers to it. */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE);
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
            // the first column is the key; the dataset has no empty values, so the rest are NOT NULL
            String rule = lines.isEmpty() ? " PRIMARY KEY" : " NOT NULL";
            String ref = c.ref() == null ? "" : " REFERENCES " + c.ref() + " (id)";
            lines.add("    " + c.name() + " " + c.type().sql() + rule + ref);
            comments.add("COMMENT ON COLUMN %s.%s IS '%s';\n".formatted(t.name(), c.name(), c.about()));
        }
        return "CREATE TABLE " + t.name() + " (\n" + String.join(",\n", lines) + "\n);\n"
                + String.join("", comments);
    }
}
```

```java
// src/test/java/example/velo/schema/TableTest.java
package example.velo.schema;

import example.velo.model.Ride;
import example.velo.model.Station;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.Instant;
import java.util.Locale;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class TableTest {

    @Test
    void headerAndLineKeepTheSameOrder() {
        Instant start = Instant.parse("2026-06-01T09:00:00Z");
        Ride ride = new Ride(1, 7, 3, 2, 5, start, start.plusSeconds(600), 9900);

        assertThat(VeloSchema.RIDE.header()).isEqualTo(
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice_kop");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t9900");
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

    @Test
    void referenceToUnknownTableIsRefused() {
        // rides refer to bikes, and the list has no bikes
        assertThatThrownBy(() -> Ddl.script(List.of(VeloSchema.STATION, VeloSchema.RIDE)))
                .hasMessage("ride.bike_id: table bike is not described above");
    }
}
```
