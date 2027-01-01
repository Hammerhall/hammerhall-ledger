# Raw responses in JSONB: what to keep whole and what to put into columns

> "When Data Changes" · Article 20 · 30 min read
>
> **Who it's for.** Someone else's program sends you JSON, and you put a few
> fields from it into the database. To follow along, you'll need JDK 25,
> Maven, Python 3, the `velo` sandbox after
> [Article 19](https://hammerhall.io/en/ledger/data/19-work-calendar),
> and Postgres 16 or newer with `contrib` (on Ubuntu and in the Docker image
> it's already there).
>
> **What's inside.** A column that was added today and is filled in for the
> past five months. One percent sign that costs you a whole message. And a
> backslash: the load eats it, sometimes without a single error.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why keep what nobody asked about

On December 1, somebody at the bike share asked: which stations are running low on
battery? The stations know. They've been sending their charge every morning since July 1,
and in five months, 2448 messages like that have come in. But the database doesn't say a
word about the charge.

Nobody lost the messages. The loader was written earlier, when the stations didn't mention
a battery. It kept what the reports needed: the id of the station, the number of broken
locks, and the time the message arrived. It threw everything else away. The new field went
the same way, and there was no error: an extra field didn't bother the loader.

You can teach it the new field in an hour. But the stations won't send July again.

If you came for one answer, here it is:

1. Keep the whole message in a column of type `jsonb`. That's the **raw response**: what
   someone else's program sent, before you've picked anything out of it.
2. Put the fields people ask about every day next to it, in ordinary columns.
3. When you need one more, add a generated column. Postgres will get it out of the saved
   messages, including the ones from past months.
4. A column like that has to forgive other people's mistakes. A strict one will reject the
   whole message.

We'll go through this on `velo`, a data generator for an invented bike share in the city
of Olkhovsk. A single chain of commands already builds its dataset and loads it into
Postgres. There's no bike share in `hammerhall-data`: it's an example for the article.
The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. The field nobody expected

### What the stations sent

The dataset has a seventh table now, `message`, with the messages of the stations. There
are sixteen stations, and each one writes once a day, shortly after five in the morning.
Over 426 days, that came to 6816 messages.

Take the files from "The full example," put them into `velo`, and make the edits it
describes. Then build the dataset and load it into a new database:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in full medium small; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
python3 -I tools/check_release.py out expected/velo-data-v2-small.tsv
createdb velo_raw
psql -q -d velo_raw -v out=out -v profile=small -f schema/load.psql
```

```
schema/velo.sql: tables 7
…
message.tsv.gz      6816 rows, parts 6, content b7da9c5ae5702ee3…
…
RELEASE IS OK
…
 message  |     6816 |   6816
(7 rows)
…
The database is ready.
```

The commands are the same as in
[Article 16](https://hammerhall.io/en/ledger/data/16-history): `Ddl` rewrote the schema
file, and `freeze` wrote the expectations, what the dataset has to be in each of its
three sizes. The build has 205 tests, all green.

Open one more terminal window in the same folder, and the database in it: `psql velo_raw`.
That's where the SQL commands go. Here's what station 7 sent on June 30 and the next
morning:

```sql
SET timezone = 'UTC';
SELECT body FROM message WHERE id IN (4358, 4380) ORDER BY id;
```

```
SET
                                                body
----------------------------------------------------------------------------------------------------
 {"sent": "2026-06-30T05:00:11+03:00", "faulty": 0, "station": 7, "firmware": "2.4"}
 {"sent": "2026-07-01T05:00:59+03:00", "faulty": 0, "battery": 50, "station": 7, "firmware": "3.0"}
(2 rows)
```

This is **JSON**, text where every value has a name. The name is called a key. The
second message has one more of them: the firmware went from 2.4 to 3.0, and `battery`
appeared, the charge in percent. Nobody announced it.

The first command settles which clock we use. The database stores moments in UTC, and
`psql` shows them in your machine's time zone. With this line, your times will match ours.

### Taking only what you need

Let's recreate the problem. Make a table the way that loader would have left it, without
the message itself, and ask it about the charge:

```sql
CREATE TABLE message_short AS SELECT id, station_id, received_at, faulty FROM message;
SELECT battery FROM message_short;
```

```
SELECT 6816
ERROR:  column "battery" does not exist
LINE 1: SELECT battery FROM message_short;
               ^
```

There are as many rows as messages. `faulty` holds the number of broken locks, and the
report on them adds up. That's how five months go by: as long as people ask the old
questions, you don't see the loss.

It's like copying the date and the amount out of a letter and throwing the letter away.
You can add a column for the charge here too, but it will only start filling up tomorrow
morning.

### The body is intact

In our table, the whole message sits in the `body` column. We'll call it the **body**. You
can still get the charge out of it:

```sql
ALTER TABLE message ADD COLUMN battery integer
    GENERATED ALWAYS AS ((body->>'battery')::integer) STORED;
SELECT count(*) AS messages, count(battery) AS with_battery FROM message;
```

```
ALTER TABLE
 messages | with_battery
----------+--------------
     6816 |         2448
(1 row)
```

The column is a few seconds old, and it's filled in for 2448 rows. Here's what the first
command is made of:

* `body->>'battery'` gets the value for a key out of the body, as text. If there's no
  such key, the result is empty;
* `::integer` turns the text into a whole number;
* `GENERATED ALWAYS AS (…) STORED` declares a **generated column**. You don't tell the
  database the value, you tell it how to compute one. It computes it for every row, new
  and old, and stores it with the others.

Now an ordinary query can answer the question. Here are the messages from the last
morning, November 30, where the charge is below a quarter:

```sql
SELECT station_id, battery FROM message WHERE received_at >= '2026-11-30' AND battery < 25;
```

```
 station_id | battery
------------+---------
          8 |      20
(1 row)
```

It's time for a new battery at station 8.

🔑 Keep the raw message whole, and put what you need next to it in columns. The columns
answer today's questions, and the body answers the ones nobody has asked yet.

---

## Part 2. What deserves a column

### Every field has its place

Then why not store the body alone? Here's how `velo.sql` describes `message`:

```sql
CREATE TABLE message (
    id bigint PRIMARY KEY,
    station_id integer NOT NULL REFERENCES station (id),
    received_at timestamptz NOT NULL,
    faulty integer NOT NULL,
    body jsonb NOT NULL,
    CONSTRAINT message_object CHECK (jsonb_typeof(body) = 'object')
);
```

The id of the station and the number of broken locks are in the body, but they're repeated
as columns. Let's sort out all the fields:

| field | where it lives | why |
|---|---|---|
| `received_at` | only in a column | the station never sent it: the loader wrote down the time of arrival |
| `station_id` | in a column and in the body | it's a foreign key: the database won't accept a message from a station that doesn't exist |
| `faulty` | in a column and in the body | people count the lock report every day |
| `battery` | at first, only in the body | it became a column when somebody asked about it |
| `firmware`, `note` | only in the body | nobody has asked about them yet |

A field gets a column when it gets a reader. There's no reason to create columns just in
case: the body is your "just in case."

The last line of the description, `message_object`, makes sure that the body is an
object, which means JSON in curly braces. A lone number or a list is legal JSON too, but
no message looks like that.

### Who writes to a column

`faulty` and `battery` look alike, but they have different owners. The first was written
during the load, and the second is computed by the database. Try to correct the charge by
hand:

```sql
UPDATE message SET battery = 100 WHERE id = 6816;
```

```
ERROR:  column "battery" can only be updated to DEFAULT
DETAIL:  Column "battery" is a generated column.
```

A generated column can't argue with the body. `faulty` can: edit it, and one row will hold
two answers to one question. In the generator, the `columnsRepeatTheBody` test watches for
that. In a live database, nobody does.

Then why not generate them all? Because a release, a folder with files, is also read
without Postgres. In the file, the number of broken locks has to be there already, and a
generated column exists only in the database.

It doesn't get in the way of loading, by the way. We emptied a table that had `battery`
and loaded the same file with the same command. The file has five fields, and the
database computed the sixth on its own.

⚠️ On a big table, a column like this is a job for the night. Postgres rewrites the whole
table, and while it's writing, nobody else gets near it. With our 6816 rows, you won't
notice.

### The time won't compute

The body also has `sent`, the time the message was sent. Let's make a column for it too:

```sql
ALTER TABLE message ADD COLUMN sent timestamptz
    GENERATED ALWAYS AS ((body->>'sent')::timestamptz) STORED;
```

```
ERROR:  generation expression is not immutable
```

A generated column accepts only **immutable** expressions: the same data always gives the
same answer. Turning text into a moment in time isn't like that. If the text has no time
zone in it, Postgres will take one from the connection settings, and "5 a.m." will be a
different time for two different people.

The stations do put a time zone in the text, `+03:00`. But Postgres judges the conversion,
not our data. If you need `sent` as a column, the loader will fill it in, just as it does
with `received_at`.

---

## Part 3. What the database won't accept

### One percent sign

One day the firmware will change again, and instead of the number `87`, you'll get the
string `"87%"`. A person will understand. Will the database?

```sql
INSERT INTO message (id, station_id, received_at, faulty, body)
VALUES (6817, 7, now(), 0, '{"station":7,"battery":"87%"}');
```

```
ERROR:  invalid input syntax for type integer: "87%"
```

⚠️ What's lost isn't the field, it's the whole message. The column couldn't be computed,
so the row didn't go into the table, and neither did the body, which was the point of it
all. With a file, it would have been even worse. We spoiled one value out of 6816 this
way, and `COPY` didn't load a single row.

The column was added for convenience, and now it decides what gets into the database.

### A column that forgives

Let a value it doesn't understand leave the column empty, and let the message through.
We'll create the column again and repeat the insert:

```sql
ALTER TABLE message DROP COLUMN battery;
ALTER TABLE message ADD COLUMN battery integer GENERATED ALWAYS AS
    (CASE WHEN jsonb_typeof(body->'battery') = 'number' THEN (body->'battery')::integer END) STORED;
INSERT INTO message (id, station_id, received_at, faulty, body)
VALUES (6817, 7, now(), 0, '{"station":7,"battery":"87%"}');
SELECT station_id, battery, body FROM message WHERE id = 6817;
DELETE FROM message WHERE id = 6817;
```

```
ALTER TABLE
ALTER TABLE
INSERT 0 1
 station_id | battery |               body
------------+---------+----------------------------------
          7 |         | {"battery": "87%", "station": 7}
(1 row)

DELETE 1
```

The arrow is shorter here. `->` also gets the value for a key, but leaves it as JSON
instead of turning it into text. That's why the `jsonb_typeof` function can ask what
type it is. A number will go into the column. A string, `null`, or a missing key will
leave it empty.

You can notice an empty place and look into it: the body is right there. For a lost
message, there's nowhere to look.

⚠️ The column doesn't forgive everything. A number above two billion won't fit into
`integer`, and the message will be lost again, this time with the error
`integer out of range`. If you don't trust the numbers either, give the column the type
`numeric`. Ours accepted even 8,700,000,000.

The table's rules judge the same way. `NOT NULL`, the foreign key, `message_object`: any
one of them rejects the whole message. In `velo`, that's on purpose: our own generator
writes the messages, and it's better if a wrong one doesn't get through. Be gentler with
someone else's program: require only the id, the time of arrival, and the body.

### `json` or `jsonb`

Postgres has two types for JSON. Give them the same string:

```sql
SELECT '{"b": 1,  "a": 1.10, "b": 2}'::json AS json, '{"b": 1,  "a": 1.10, "b": 2}'::jsonb AS jsonb;
```

```
             json             |        jsonb
------------------------------+---------------------
 {"b": 1,  "a": 1.10, "b": 2} | {"a": 1.10, "b": 2}
(1 row)
```

`json` stores the text character for character. `jsonb` parses it first and stores the
value. The extra space is gone, the keys are in a different order, and of the two `b`s,
only the last one is left. The number came through unharmed, even the zero in `1.10` is
there.

The documentation recommends `jsonb` unless you have a special need, such as the order
of the keys. It takes a little longer to write, but it's faster to read: the text
doesn't have to be parsed all over again every time.

⚠️ For `jsonb`, "whole" means all the keys and values, but not all the characters. If you
need the text itself, down to the last space, put a `text` column next to it. It will also
take what `jsonb` won't:

```sql
SELECT '{"note":"\u0000"}'::jsonb AS jsonb;
```

```
ERROR:  unsupported Unicode escape sequence
LINE 1: SELECT '{"note":"\u0000"}'::jsonb AS jsonb;
               ^
DETAIL:  \u0000 cannot be converted to text.
CONTEXT:  JSON data, line 1: {"note":"\u0000...
```

That's how JSON writes the character with the number zero. The `json` type will let it
through, but text in Postgres can't contain a character like that.

---

## Part 4. The trip through a file

### Two backslashes instead of one

Sometimes a station adds a note in words, and there may be quotes in it. See how a message
like that looks in a release file. This command and the ones after it are for an ordinary
terminal, not for `psql`:

```bash
gzip -dc out/message.tsv.gz | sed -n '3p' | cut -d, -f5
```

```
"note":"dock 23: the lock \\"sticks\\""}
```

A quote inside the string would close it too early. So JSON puts a backslash in front of
it: `\"`. But here there are two, and the second one is for `COPY`. To that command, a
backslash is a special character too: it starts `\N`, the empty value from
[Article 16](https://hammerhall.io/en/ledger/data/16-history). `COPY` will eat one of
the two, and `\"` will reach the database, just as it was.

The first backslash comes from the `Json` class, which writes the message. The second is
added by the `JSON` type in the schema description:

```java
case JSON -> oneLine((String) value).replace("\\", "\\\\");
```

In Java, you double the backslash in a string too, so `"\\"` is one backslash and
`"\\\\"` is two. Remove `.replace(…)` in `ColType`, build the release, and load it into
an empty database:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
python3 -I tools/check_release.py out
createdb velo_bad
psql -q -d velo_bad -v out=out -v profile=small -f schema/load.psql
```

```
…
RELEASE IS OK
psql:schema/load.psql:25: ERROR:  invalid input syntax for type json
DETAIL:  Token "sticks" is invalid.
…
```

The release is OK, and you can't load it. The script compares the file with the
manifest, the packing list from the same folder, and they match: everything had gone bad
before the list was written. The script doesn't read the JSON. The expectations file
would have helped, but only one written before the breakage. Write it with the same
broken generator, and everything will match.

Put `.replace(…)` back, run `mvn -q compile`, and delete the `out` folder. The
`backslashInJsonIsDoubled` test guards this spot: it compares a line of the file with a
sample.

### Damage without an error

We were still lucky. Without the backslash, the JSON fell apart, and the database noticed.
Take another note. JSON lets you write a character by its number. The curly apostrophe is
`\u2019`, and it's the very same apostrophe:

```bash
cat > target/note.tsv <<'EOF'
{"note":"dock 4 won\u2019t open"}
EOF
psql -d velo_raw -c "CREATE TABLE note (body jsonb)"
psql -d velo_raw -c "\copy note FROM 'target/note.tsv'" -c "SELECT body FROM note"
```

```
CREATE TABLE
COPY 1
               body
-----------------------------------
 {"note": "dock 4 wonu2019t open"}
(1 row)
```

`COPY` saw a backslash in front of the letter `u`, didn't know any such character,
dropped the backslash, and kept the letter. The JSON came out legal, and the load is
satisfied. The mechanic will get the note and wonder what a `wonu2019t` is.

⚠️ When you put JSON into a file for `COPY`, double every backslash. For `INSERT`, you
don't have to. We inserted the same string with a command, and the apostrophe arrived.

### How `hammerhall-data` does it

There are JSON fields there too. The rule for them is written
[right next to the type itself](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/schema/ColType.java#L21-L22)
(the quotes here are translated from Russian): "only for raw payloads…: facts go into
fields, and the payload's key fields are repeated as columns." A payload is the body of
a message. In the crypto exchange dataset, for example, the replies of the network's
nodes are stored whole,
["as they were sent and received."](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/crp/README.md?plain=1#L138)

They were stricter with the backslash there: it's banned. If the generator finds a
quote, a backslash, or a tab inside a string, it stops with an error.
["There's nothing to escape: a field never contains a backslash."](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/Json.java#L102-L109)
That works as long as you make up the texts yourself. You can't forbid someone else's
program to use quotes, and then you'll have to double the backslash.

### What it costs

* **Space.** With the body, the table takes up about 1.3 MB for us, and `message_short`,
  which has no body, takes half a megabyte.
* **The column lives in the database, not in the dataset.** Load the next release into a
  clean database, and it won't have `battery`. Keep the command in a separate file, like
  the links in [Article 18](https://hammerhall.io/en/ledger/data/18-one-database).
* 🔴 **Raw messages also keep what you never asked for.** If a rider's phone number comes
  in the body, it will end up in the database and in every dump of it. Decide whether
  you're allowed to keep it there before the first load.

When your own program writes the message, and every one of its fields has a column, the
body adds nothing. Then the columns are enough.

Close the `psql` window and delete both databases:
`dropdb velo_raw && dropdb velo_bad`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. For five months, the loader took only what it needed from the messages and never once
   failed. What was it losing, and why didn't anyone notice?
2. The `battery` column was created in December. How did it get values from July?
3. Why is `received_at` only in a column, and `firmware` only in the body?
4. `faulty` can hold something other than what's in the body, and `battery` can't.
   What's the difference?
5. A station sent `"87%"`. What will be left in the database if the column is strict?
   And if it forgives?
6. A message has two `b` keys. What will `json` show, and what will `jsonb` show?
7. The check said "RELEASE IS OK," and the database didn't accept the release. What did
   the script compare, and what didn't it look at?
8. A file has `\u2019` with a single backslash. What will end up in the database, and
   who will warn you about it?

---

## What's next

A station writes once a day. The lock of a bike on the move writes once a minute, and
that makes millions of pings.
[Article 21, "A table that doesn't fit in memory"](https://hammerhall.io/en/ledger/data/21-big-events):
how to write one, and how to store it.

## Sources

* [PostgreSQL: JSON Types](https://www.postgresql.org/docs/current/datatype-json.html):
  how `jsonb` differs from `json`, and what it won't accept;
* [PostgreSQL: Generated Columns](https://www.postgresql.org/docs/current/ddl-generated-columns.html):
  what you can and can't do in a generated column;
* [PostgreSQL: COPY](https://www.postgresql.org/docs/current/sql-copy.html): the "Text
  Format" section, on what a backslash means;
* [hammerhall-data: Json.java](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/io/Json.java#L102-L109):
  the rules for JSON that never has a backslash in it.

---

## The full example, with imports

This is the `velo` sandbox after Article 20. You need JDK 25, Maven, Python 3, `gzip`, and
Postgres 16 or newer with `contrib`. The commands have been run on Linux with PostgreSQL
16.15 and 17.12, and the database ones on Windows too, in Docker, with the
`postgres:17-alpine` image. The other files come from
[Articles 1–19](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they are.

There are five new files, and six more to replace whole. You won't find
`schema/velo.sql` and `expected/velo-data-v2-*.tsv` here: `Ddl` writes the first, and
`freeze` writes the rest. Two files are edited in place.

In `release/SOURCE.md`, add the table to the list of files and to the sizes, each time
as the last row:

```
| `message.tsv.gz` | what the stations said about themselves, whole JSON | the `velo` generator |
```

```
| `message` | 6816 | 6816 | 6816 |
```

In the same file, correct the first line under the sizes and the first line of the
"License" section:

```
Stations with their messages, bikes, home stations, and the calendar are the same in every size; riders and rides in `small` are about a hundredth of `full`,
```

```
Generated data (`bike`, `rider`, `ride`, `home`, `calendar`, `message`) is CC0 1.0: use it anywhere, paid work included, with no need
```

In `VeloContractTest`, add `message` to the tables that are the same in every size:

```java
// fragment: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home", "calendar", "message")) {
```

A station's message, the writing of JSON, and the messages for the whole period are new
files:

```java
// src/main/java/example/velo/model/Message.java
package example.velo.model;

import java.time.Instant;
import java.util.Objects;

/**
 * A station's message: what it said about itself in the morning.
 *
 * @param id         id, greater than zero
 * @param station    the station
 * @param receivedAt when the message arrived (UTC)
 * @param faulty     how many locks don't work: reports need this field, so it's taken out of the body
 * @param body       the message itself, JSON: whole and with every field, even the ones we know nothing about
 */
public record Message(long id, int station, Instant receivedAt, int faulty, String body) {
    public Message {
        if (id <= 0) throw new IllegalArgumentException("message id must be > 0: " + id);
        Objects.requireNonNull(receivedAt, "receivedAt");
        Objects.requireNonNull(body, "body");
    }
}
```

```java
// src/main/java/example/velo/io/Json.java
package example.velo.io;

import java.util.Map;
import java.util.StringJoiner;

/**
 * Writes JSON on one line: the keys in the order they were put in, with no spaces and no line breaks.
 * The generator has no reason to read JSON, so it doesn't need a library either.
 */
public final class Json {
    private Json() {
    }

    /** An object: {@code {"station":7,"battery":87}}. The order of the keys is the order of the map. */
    public static String object(Map<String, ?> fields) {
        StringJoiner out = new StringJoiner(",", "{", "}");
        fields.forEach((key, v) -> out.add(quote(key) + ":" + value(v)));
        return out.toString();
    }

    private static String value(Object v) {
        return switch (v) {
            case null -> "null";
            case Integer n -> n.toString();
            case String s -> quote(s);
            default -> throw new IllegalArgumentException("we don't write this to JSON: " + v.getClass());
        };
    }

    /** A string in quotes. A quote, a backslash, or a control character inside gets a backslash in front. */
    static String quote(String s) {
        StringBuilder out = new StringBuilder("\"");
        for (char c : s.toCharArray()) {
            switch (c) {
                case '"', '\\' -> out.append('\\').append(c);
                case '\n' -> out.append("\\n");
                case '\t' -> out.append("\\t");
                default -> {
                    if (c < 0x20) throw new IllegalArgumentException("control character in text: " + (int) c);
                    out.append(c); // letters of any alphabet go in as they are
                }
            }
        }
        return out.append('"').toString();
    }
}
```

```java
// src/main/java/example/velo/gen/Messages.java
package example.velo.gen;

import example.velo.io.Json;
import example.velo.model.Message;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The stations' morning messages: one a day, shortly after five. */
public final class Messages {
    static final LocalTime SENT = LocalTime.of(5, 0);
    /** From this day on, the stations run the new firmware and send the battery charge too. */
    static final LocalDate NEW_FIRMWARE = LocalDate.of(2026, 7, 1);
    /** The share of messages with at least one faulty lock. */
    static final double FAULTY = 0.06;

    private Messages() {
    }

    /** The messages of all past days, in order of arrival. */
    public static List<Message> generate(Streams streams, Ids ids, List<Station> stations, Period period) {
        Streams.Stream stream = streams.stream("message");
        List<Message> out = new ArrayList<>();
        for (LocalDate day : period.pastDays()) {
            List<Message> morning = new ArrayList<>();
            for (Station s : stations) morning.add(message(s, day, stream.at(s.id(), day)));
            morning.sort(Comparator.comparing(Message::receivedAt).thenComparing(Message::station));
            for (Message m : morning) {
                out.add(new Message(ids.next("message"), m.station(), m.receivedAt(), m.faulty(), m.body()));
            }
        }
        return out;
    }

    private static Message message(Station s, LocalDate day, SplitMix64 r) {
        Instant sent = day.atTime(SENT).toInstant(Period.ZONE).plusSeconds(r.between(0, 59));
        int faulty = r.chance(FAULTY) ? r.between(1, 3) : 0;
        Map<String, Object> body = new LinkedHashMap<>(); // the keys stay in the order they were put in
        body.put("station", s.id());
        body.put("sent", DateTimeFormatter.ISO_OFFSET_DATE_TIME.format(sent.atOffset(Period.ZONE)));
        body.put("firmware", day.isBefore(NEW_FIRMWARE) ? "2.4" : "3.0");
        body.put("faulty", faulty);
        if (faulty > 0) body.put("note", "dock " + r.between(1, s.docks()) + ": the lock \"sticks\"");
        if (!day.isBefore(NEW_FIRMWARE)) body.put("battery", battery(s, day));
        // a temporary id: the message gets its real one once the whole morning is in order
        return new Message(1, s.id(), sent.plusSeconds(r.between(0, 90)), faulty, Json.object(body));
    }

    /** The charge, percent: from 100 down to 17 in 120 days, then a new battery. Stations differ. */
    private static int battery(Station s, LocalDate day) {
        long days = (day.toEpochDay() + 11L * s.id()) % 120;
        return (int) (100 - days * 7 / 10);
    }
}
```

The schema, with a new column type and a new table, and the build:

```java
// src/main/java/example/velo/schema/ColType.java
package example.velo.schema;

import example.velo.money.Money;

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
    MOMENT("timestamptz"),
    /** Money: kopecks as an integer in the program; rubles with two decimals in files and the database. */
    MONEY("numeric(12,2)"),
    /** A raw message: JSON on one line. In the database, {@code jsonb}. */
    JSON("jsonb");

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
            case MONEY -> Money.format((Long) value);
            case TEXT -> clean((String) value);
            // a backslash means something to COPY too: don't double it, and other text reaches the database
            case JSON -> oneLine((String) value).replace("\\", "\\\\");
            // numbers as digits, LocalDate as 2026-06-01, Instant as 2026-06-01T09:00:00Z
            case INT, BIGINT, DATE, MOMENT -> value.toString();
        };
    }

    private static String oneLine(String json) {
        if (json.contains("\t") || json.contains("\n")) {
            throw new IllegalArgumentException("JSON is not on one line: " + json);
        }
        return json;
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
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
import example.velo.model.Message;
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

    /** The kinds of day with a separator: from the enum, not typed by hand. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * All tables; a table that is referenced comes before the one that references it. New ones go at the end:
     * the first four are the same as in {@code velo-data-v1}, down to the last row.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR, MESSAGE);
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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
        print(release.table(VeloSchema.MESSAGE, messages));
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
    UNION ALL SELECT 'message', count(*) FROM message) l ON l.name = e.name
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
for t in station bike rider ride home calendar message; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

Tests, the first two new:

```java
// src/test/java/example/velo/io/JsonTest.java
package example.velo.io;

import org.junit.jupiter.api.Test;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class JsonTest {

    @Test
    void keysKeepTheirOrder() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("station", 7);
        body.put("firmware", "3.0");
        body.put("note", null);

        assertThat(Json.object(body)).isEqualTo("{\"station\":7,\"firmware\":\"3.0\",\"note\":null}");
    }

    /** A quote inside a string would close it too early, and a line break is forbidden in JSON. */
    @Test
    void awkwardCharactersAreEscaped() {
        assertThat(Json.quote("the lock \"sticks\"")).isEqualTo("\"the lock \\\"sticks\\\"\"");
        assertThat(Json.quote("C:\\log\nnext\t!")).isEqualTo("\"C:\\\\log\\nnext\\t!\"");
        assertThatThrownBy(() -> Json.quote("\u0007")).hasMessage("control character in text: 7");
    }

    @Test
    void unknownTypeIsRefused() {
        assertThatThrownBy(() -> Json.object(Map.of("price", 1.5)))
                .hasMessageStartingWith("we don't write this to JSON");
    }
}
```

```java
// src/test/java/example/velo/gen/MessagesTest.java
package example.velo.gen;

import example.velo.model.Message;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class MessagesTest {
    private static final List<Message> ALL = until(Period.VELO.now());

    private static List<Message> until(LocalDate now) {
        return Messages.generate(new Streams(42), new Ids(), StationSource.stations(),
                Period.VELO.withNow(now));
    }

    private static LocalDate day(Message m) {
        return m.receivedAt().atOffset(Period.ZONE).toLocalDate();
    }

    /** 426 days times 16 stations: each one reports every morning. */
    @Test
    void everyStationReportsEveryMorning() {
        assertThat(ALL).hasSize(426 * 16);
        assertThat(ALL.stream().map(m -> day(m) + " " + m.station()).distinct()).hasSize(ALL.size());
    }

    /** The new field appeared on its own, unannounced: yesterday it wasn't there, today it is. */
    @Test
    void batteryAppearsWithTheNewFirmware() {
        assertThat(ALL).allSatisfy(m -> assertThat(m.body().contains("\"battery\":"))
                .isEqualTo(!day(m).isBefore(LocalDate.of(2026, 7, 1))));
    }

    /** The columns next to the body repeat it and never argue with it. */
    @Test
    void columnsRepeatTheBody() {
        assertThat(ALL).allSatisfy(m -> assertThat(m.body())
                .startsWith("{\"station\":" + m.station() + ",\"sent\":\"" + day(m) + "T05:00:")
                .contains(",\"faulty\":" + m.faulty()));
        assertThat(ALL).filteredOn(m -> m.faulty() > 0).hasSizeBetween(300, 500)
                .allSatisfy(m -> assertThat(m.body()).contains("the lock \\\"sticks\\\""));
    }

    @Test
    void longerPeriodOnlyAddsATail() {
        List<Message> june = until(LocalDate.of(2026, 6, 1));

        assertThat(ALL.subList(0, june.size())).isEqualTo(june);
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

    /** In the file, the backslash is doubled: COPY eats one of the two, and the JSON arrives as it was. */
    @Test
    void backslashInJsonIsDoubled() {
        assertThat(ColType.JSON.text("{\"note\":\"the lock \\\"sticks\\\"\"}"))
                .isEqualTo("{\"note\":\"the lock \\\\\"sticks\\\\\"\"}");
        assertThatThrownBy(() -> ColType.JSON.text("{\n}")).hasMessageStartingWith("JSON is not on one line");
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
