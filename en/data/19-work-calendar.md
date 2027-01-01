# Work calendar: why you can't compute a working Saturday

> "When Data Changes" · Article 19 · 30 min read
>
> **Who it's for.** Your report decides for itself which days are working
> days: weekdays minus holidays. And it gets them wrong. To follow along,
> you'll need JDK 25, Maven, Python 3, the `velo` sandbox after
> [Article 18](https://hammerhall.io/en/ledger/data/18-one-database),
> and Postgres 16 or newer with `contrib` (on Ubuntu and in the Docker image
> it's already there).
>
> **What's inside.** Twelve days that a simple rule gets wrong, and for each
> one, who decided it. A table where a day has a country, a kind, and a
> basis. And a calendar that runs out one day: what to answer about a day
> that isn't in it.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why a report needs a calendar

How many times were bikes taken out on the working days of November 2025? The query said
968. It decided for itself which days were working days: weekdays minus the holiday on
November 4. That came to 19 days. Somebody checked it against the official **work
calendar**, a list of the days of the year that says whether people work on each one. It
had 19 too. The numbers matched, and the report went out.

But the days on the two lists are different. That year in Russia, Saturday, November 1,
was a working day, and Monday, November 3, was a day off. The rule lost one date and
picked up another that it shouldn't have, and the total doesn't show it. The right
answer is 973 rides.

Neither the week nor the list of holidays will tell you that this Saturday is a working
day. The government decided that, more than a year ahead.

If you came for one answer, here it is:

1. You don't compute a working day. It's set by law and by government resolution, anew
   for every year.
2. Take the list of holidays and moved days off ready-made, and save a copy with a date
   and a checksum. Turn it into a table, one row per day.
3. A calendar has a last day. About anything after that, its answer is "I don't know,"
   not "a working day."

We'll try this on `velo`, a data generator for an invented bike share in the city of
Olkhovsk. There's no bike share in `hammerhall-data`: it's an example for the article.
The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. Where the simple rule goes wrong

### Nineteen and nineteen

Take the files from "The full example" and put them into `velo`. It also says which three
files to edit by hand. The dataset will have six tables now, and the new one is called
`calendar`. Update the database description, write the expectations for all three sizes,
and build the project:

```bash
mvn -q compile
java -cp target/classes example.velo.schema.Ddl
for profile in small medium full; do
    rm -rf out
    java -cp target/classes example.velo.Main out $profile freeze
done
mvn verify
```

`Ddl` writes the `velo.sql` file with the `CREATE TABLE` commands. The word `freeze`
writes the **expectations**: how many rows each table has, and the checksum of its
content ([Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download)).
The build is green, with 197 tests in it.

The full dataset is still in the `out` folder, because it was built last. Check it and
load it into a new database. You may still have a `velo` database from earlier articles,
and `dropdb` will delete it without asking. If you keep something of your own under that
name, pick another one:

```bash
python3 -I tools/check_release.py out expected/velo-data-v2-full.tsv | tail -1
dropdb --if-exists velo
createdb velo
psql -q -d velo -v out=out -v profile=full -f schema/load.psql
```

```
RELEASE IS OK
…
 home     |      294 |    294
 calendar |      638 |    638
(6 rows)
…
The database is ready.
```

Now repeat the report. We'll count the same November in two ways, by the rule and by the
calendar:

```bash
psql -d velo -c "SELECT count(*) FILTER (WHERE extract(isodow FROM day) < 6 AND kind <> 'holiday') AS by_rule,
    count(*) FILTER (WHERE kind IN ('working', 'working_weekend')) AS by_calendar
  FROM ride JOIN calendar ON day = (started_at AT TIME ZONE INTERVAL '3 hours')::date
  WHERE country = 'RU' AND day BETWEEN '2025-11-01' AND '2025-11-30'"
```

```
 by_rule | by_calendar
---------+-------------
     968 |         973
(1 row)
```

`isodow` is the number of the day of the week, from 1 for Monday to 7 for Sunday.
`FILTER` leaves a counter only the rows that fit. The day of a ride goes by the time in
Olkhovsk, as in the earlier reports. The condition on `country` says whose calendar
we're asking. For now there's only one country in the table, but put a second one next
to it, and without the condition every ride will be counted twice.

The first counter is the simple rule itself. It knows the holidays, and it left out
November 4. November 1 and 3 are where it slipped.

### Six days, five kinds

Look at those days in the table itself:

```bash
psql -d velo -c "SELECT day, extract(isodow FROM day) AS dow, kind, basis FROM calendar
  WHERE day BETWEEN '2025-10-31' AND '2025-11-05' ORDER BY day"
```

```
    day     | dow |      kind       |               basis
------------+-----+-----------------+-----------------------------------
 2025-10-31 |   5 | working         |
 2025-11-01 |   6 | working_weekend | resolution No. 1335 of 2024-10-04
 2025-11-02 |   7 | weekend         |
 2025-11-03 |   1 | day_off         | resolution No. 1335 of 2024-10-04
 2025-11-04 |   2 | holiday         | Labor Code, art. 112, pt. 1
 2025-11-05 |   3 | working         |
(6 rows)
```

`basis` records what made the day the way it is. For an ordinary day, it's empty. There
are five kinds of day, and all of them turned up here:

| kind | what it is | do people work |
|---|---|---|
| `working` | an ordinary weekday | yes |
| `weekend` | an ordinary Saturday or Sunday | no |
| `holiday` | a holiday | no |
| `day_off` | a weekday that a day off was moved to | no |
| `working_weekend` | a Saturday or Sunday whose day off was given away | yes |

For the report, a single "working: yes or no" column would have been enough. But it
wouldn't tell you why a Saturday is suddenly a working day. And that's exactly what people
will ask about.

### Twelve days

The days of kind `day_off` and `working_weekend` are the ones the simple rule is wrong
about. List them for the dataset's whole period, a year and nine months:

```bash
psql -d velo -c "SELECT day, extract(isodow FROM day) AS dow, kind, basis FROM calendar
  WHERE kind IN ('day_off', 'working_weekend') ORDER BY day"
```

```
    day     | dow |      kind       |               basis
------------+-----+-----------------+-----------------------------------
 2025-11-01 |   6 | working_weekend | resolution No. 1335 of 2024-10-04
 2025-11-03 |   1 | day_off         | resolution No. 1335 of 2024-10-04
 2025-12-31 |   3 | day_off         | resolution No. 1335 of 2024-10-04
 2026-01-09 |   5 | day_off         | resolution No. 1466 of 2025-09-24
 2026-03-09 |   1 | day_off         | Labor Code, art. 112, pt. 2
 2026-05-11 |   1 | day_off         | Labor Code, art. 112, pt. 2
 2026-12-31 |   4 | day_off         | resolution No. 1466 of 2025-09-24
 2027-02-20 |   6 | working_weekend | resolution No. 1187 of 2026-09-17
 2027-02-22 |   1 | day_off         | resolution No. 1187 of 2026-09-17
 2027-05-03 |   1 | day_off         | Labor Code, art. 112, pt. 2
 2027-05-10 |   1 | day_off         | Labor Code, art. 112, pt. 2
 2027-06-14 |   1 | day_off         | Labor Code, art. 112, pt. 2
(12 rows)
```

Look at the last column. There's one law here,
[Article 112 of the Russian Labor Code](https://www.consultant.ru/document/cons_doc_LAW_34683/98ef2900507766e70ff29c0b9d8e2353ea80a1cf/).
It has five parts, and we need three of them:

* **the first** lists the holidays, fourteen dates. They don't change from year to year,
  and they're what the simple rule knows;
* **the second** says what to do when a holiday falls on a weekend. That day off goes to
  the nearest working day after the holiday. This is where five of the twelve days come
  from;
* **the fifth** lets the government move days off by its own decision. The second part
  already puts January in the government's hands: two days off that coincide with the
  New Year holidays go to other days of the year. This is where the other seven days
  come from.

Five of the days can be computed, since the law has a rule for them. For the other
seven, there's no rule, only a decision. There was one working Saturday in 2025, none in
2026, and one again in 2027. You can't derive the next year from those numbers.

🔑 A working day isn't computed, it's decreed. So the calendar comes into the dataset from
outside, as a ready-made list, just like the stations.

But we didn't compute those five days either. Otherwise half of the calendar would be
written by a program and the other half by a person, and with every disputed day you'd
have to find out whose it is. So there's one list for all twelve, and each day has a
basis.

---

## Part 2. The calendar comes as a snapshot

### What's in the snapshot

A **snapshot** is a copy of the source as of one day, with a date and a sha256 checksum
([Article 2](https://hammerhall.io/en/ledger/data/2-source-snapshot)). That's how the
stations have come into `velo` from the very beginning, and now the calendar comes the
same way. The stations are invented, and so are the riders, but the calendar is real,
and it's Russian: nobody has written a separate resolution for Olkhovsk.

Here's the beginning of the file:

```
day	kind	moved_from	basis
2025-11-03	day_off	2025-11-01	resolution No. 1335 of 2024-10-04
2025-11-04	holiday	\N	Labor Code, art. 112, pt. 1
2025-12-31	day_off	2025-01-05	resolution No. 1335 of 2024-10-04
```

`moved_from` says which day lost its day off. The `\N` mark means "empty": a holiday
wasn't moved from anywhere. The file has 41 rows, 29 holidays and 12 moved days off,
through the end of 2027. That it's the same number as the twelve days above is a
coincidence: those are ten days off and two working Saturdays. Ordinary days aren't in
the file. The week gives us those, and it doesn't need an owner.

The law and the resolutions are plain text, and we turned them into a table by hand.
That's why every row has its basis: open the resolution with that number and check.
You're free to pass a list like this on:
[laws and government resolutions](https://www.consultant.ru/document/cons_doc_LAW_64629/be05678dc42ddc67aae5be9ba9beebd367fb9a3f/)
aren't protected by copyright in Russia.

The dataset's passport keeps the checksum of the file. Change a single date in the
snapshot, and the build won't start
([Article 11](https://hammerhall.io/en/ledger/data/11-passport-and-inputs)).

### One move, two days

Look for Saturday, November 1, in the snapshot. It doesn't have a row of its own, it's
only there in the `moved_from` column, in Monday's row. What makes it a working day is
the program, in the `Calendar` class:

```java
Special s = named.get(day);          // what the snapshot says about the day
DayKind kind = CalendarSource.weekend(day) ? DayKind.WEEKEND : DayKind.WORKING;
String basis = null;
if (s != null) {
    kind = s.kind();
    basis = s.basis();
} else if (given.containsKey(day)) { // the day off was given away, no holiday: people work
    kind = DayKind.WORKING_WEEKEND;
    basis = given.get(day).basis();
}
```

`named` is a `Map` with the days from the snapshot. `given` is another one like it, with
the days that lost their day off.

We could have written a move as two rows: Monday is off, Saturday is on. But two rows
drift apart one day, when somebody forgets one of them. Here a move is one row, and you
can only forget all of it at once.

⚠️ Giving away a day off doesn't always mean going to work. January 3, 2026, is both a
Saturday and a holiday. The day off of that Saturday went to Friday, January 9, but the
holiday stayed where it was. So the program first looks at what is said about the day
itself, and only then at whether its day off was given away. We swapped the two checks,
and nine holidays went to work, May 9 among them.

### How `hammerhall-data` does it

There, the calendar of Russia is the `RuCalendar` class, and the working Saturdays in it
are
[written by hand](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/core/src/main/java/io/hammerhall/data/core/time/RuCalendar.java#L53-L56)
(the comment there is in Russian; here it's translated):

```java
// fragment: hammerhall-data, RuCalendar.java
/** Working Saturdays (moved by a resolution): 2024 — No. 1314, 2025 — No. 1335, 2027 — No. 1187. */
private static final Set<LocalDate> WORKING_WEEKEND = new TreeSet<>(List.of(
        LocalDate.of(2024, 4, 27), LocalDate.of(2024, 11, 2), LocalDate.of(2024, 12, 28),
        LocalDate.of(2025, 11, 1), LocalDate.of(2027, 2, 20)));
```

Five dates for four years, with the numbers of the resolutions next to them. There's no
formula there either.

The `wld` dataset, a collection of the countries and cities of the world, publishes this
calendar as a table, day by day through the end of 2030. The resolutions only go up to
2027, so every day is
[marked](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/wld/README.md?plain=1#L186-L192)
as belonging to an official year or a forecast. `velo` has no forecast: if it hasn't
been decreed, you won't find it in the table.

---

## Part 3. A table with an owner

### A country and a day

Here are the table's rules, as the `Ddl` class wrote them into `velo.sql`:

```sql
    CONSTRAINT calendar_once UNIQUE (country, day),
    CONSTRAINT calendar_country CHECK (country ~ '^[A-Z]{2}$'),
    CONSTRAINT calendar_kind CHECK (kind IN ('working', 'weekend', 'holiday', 'day_off', 'working_weekend'))
```

`velo` has only one country, but it has a column for it. Without that column, the table
wouldn't say whose calendar this is. And there'd be nowhere to put a second calendar next
to it: that one has a November 1 too.

Try to add Saturday, November 1, once more, first for Russia, then for the country `ZZ`:

```bash
psql -d velo -c "INSERT INTO calendar VALUES (639, 'RU', DATE '2025-11-01', 'weekend', NULL)"
psql -d velo -c "INSERT INTO calendar VALUES (639, 'ZZ', DATE '2025-11-01', 'weekend', NULL)"
```

```
ERROR:  duplicate key value violates unique constraint "calendar_once"
DETAIL:  Key (country, day)=(RU, 2025-11-01) already exists.
INSERT 0 1
```

The database didn't accept a second kind for the same day. But in another country, it's an
ordinary Saturday, and the row went in.

### A code, not a name

Now write the country as a word:

```bash
psql -d velo -c "INSERT INTO calendar VALUES (640, 'Russia', DATE '2025-11-01', 'weekend', NULL)"
```

```
ERROR:  new row for relation "calendar" violates check constraint "calendar_country"
DETAIL:  Failing row contains (640, Russia, 2025-11-01, weekend, null).
```

Everybody writes the name their own way: "Russia," "RF," "Russian Federation." To the
database, those are three countries, and the `calendar_once` rule won't stop them. So
people use a code. The international standard **ISO 3166-1** gives each country two
Latin letters, and Russia's are `RU`. Some of the codes are set aside for anyone who
needs to define something of their own, and `ZZ` is one of those. There's no real
country behind it, which is what makes it right for an experiment.

⚠️ The `calendar_country` rule checks the form, not the country. It will let any two
capital letters through. While there's one country, that's enough. When there are more,
create a table of countries and refer to it with a foreign key.

Delete the extra row:

```bash
psql -d velo -c "DELETE FROM calendar WHERE country = 'ZZ'"
```

```
DELETE 1
```

### Three questions for someone else's list

The calendar and the list of countries are **reference data**. That's the name for someone
else's list that your own data leans on. You don't edit it yourself, but it will change.
Before you take on reference data, ask it three questions:

| question | the calendar's answer |
|---|---|
| Who owns it? | the law and the government, and `basis` has the number |
| What identifies a record? | the country code and the day |
| Until what day is it right? | until December 31, 2027 |

People remember the third question when the list has already drifted apart from the one
next to it. In `wld`, the main currency of every country was checked against two
reference lists, and they
[disagreed about two countries](https://github.com/Hammerhall/hammerhall-data/blob/6482c2a481faf4c24d3c304a43092fea687ebea6/wld/README.md?plain=1#L165),
Bulgaria and Lesotho. The one they trust there is the one that gives dates for every
currency.

### No day, no answer

The table ends on June 30, 2027, and so does the whole dataset. Ask about the next day:

```bash
psql -d velo -c "SELECT kind FROM calendar WHERE day = DATE '2027-07-01'"
```

```
 kind
------
(0 rows)
```

That's neither "a working day" nor "a day off." It's "I don't know."

⚠️ In a report, you wouldn't see even that. An ordinary `JOIN` keeps only the rows that
found a match. The rides of July 2027 would drop out of the answer, and there would be no
error. So first compare the calendar's last day with the last day of the report, and only
then join them.

The generator speaks up by itself when the calendar ends. In the `Period` class, set the
last day of the dataset to `LocalDate.of(2028, 1, 31)` and build:

```bash
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
```

```
…
Exception in thread "main" java.lang.IllegalArgumentException:
    the calendar covers 2025-10-01 to 2027-12-31, but 2025-10-01 to 2028-01-31 is needed:
    a new year is not in it until it is decreed
…
```

We broke up the long line. Put June 30, 2027, back into `Period`:
`LocalDate.of(2027, 6, 30)`.

The last day of the snapshot is written in the code, as the `UNTIL` constant. You can't
learn it from the file. The last row there is about December 31, 2027, and after that
there's nothing. Either there are no holidays, or nobody knows about them yet.

We know in advance when that boundary will move. The resolution on moved days off for
the next year has to be published at least a month before that year begins. So 2028 will
be here by December 2027.

---

## Part 4. What it costs

### A number somebody else counted

A checksum proves that the snapshot is the same one. It doesn't prove that it's right,
and it was typed in by a person. Imagine that one move was left out: from Saturday, June
12, to Monday, June 14, 2027. Do that in a copy of the project, and honestly recompute
the checksum wherever it's written:

```bash
cp -r . ../velo-lost && cd ../velo-lost
snapshot=src/main/resources/source/calendar-ru-2026-12-01.tsv
was=$(sha256sum $snapshot | cut -c1-64)
sed -i '/^2027-06-14/d' $snapshot
now=$(sha256sum $snapshot | cut -c1-64)
sed -i "s/$was/$now/" dataset.properties src/main/resources/source/calendar-ru.snapshot
mvn -q compile
rm -rf out && java -cp target/classes example.velo.Main out small
mvn test -Dtest=CalendarTest
```

```
velo-data-v2: inputs checked 2
…
calendar.tsv.gz      638 rows, parts 0, content e7075a570fae0c03…
…
Expected size: 247 but was: 248 in:
…
[ERROR] Tests run: 7, Failures: 2, Errors: 0, Skipped: 0
…
```

The dataset was built and noticed nothing. Two tests went red, but they aren't worth the
same.

One remembers those same twelve days. We counted them from this very snapshot. If we'd
left the move out from the start, the test would have said eleven. It would have been
green, and it wouldn't have told us a thing.

The other holds the number 247. That's how many working days in 2027 were counted by the
legal reference service
[ConsultantPlus](https://www.consultant.ru/law/ref/calendar/proizvodstvennye/2027/), and
it didn't repeat our mistake. We got 248.

🔑 Check a list typed in by hand against a number that somebody else counted.

A number like that doesn't catch everything. Put down the move as Tuesday instead of
Monday, and there will be just as many working days. That's how it was in November 2025
too: 19 and 19. So the tests need both, the number and the list of days.

Go back to your own project with `cd -`.

### Why `calendar` lives in `velo`

[Article 18](https://hammerhall.io/en/ledger/data/18-one-database) tells you to give
shared reference data a schema of its own, and ours sits among the bike share's tables.
That's because it isn't shared yet. Only the bike share asks it anything, and the
calendar travels with it: the same release, the same expectations, the same command to
load it. When a neighbor needs it, it will move:

```bash
psql -d velo -c "CREATE SCHEMA ref" -c "ALTER TABLE calendar SET SCHEMA ref"
```

```
CREATE SCHEMA
ALTER TABLE
```

The rows, the key, and all three rules moved along with the table.

⚠️ The release doesn't know about the move. Load the dataset again, and the database
will have two calendars: the old one in `ref`, and a new one right next to the bike
share again. Once there are two or three neighbors, it's time for the calendar to become
a separate dataset with a version of its own.

### The bike share lives by the old rule

In `velo`, the `Season` class decides how many rides a day gets
([Article 7](https://hammerhall.io/en/ledger/data/7-plausible-data)). Its list of holidays
is simplified, and it has no moved days off at all. To `Season`, November 1 is still an
ordinary Saturday.

Now there's a calendar, and `Season` is the same as it was, on purpose. Fix it, and the
rides will change, but the old tables were promised byte for byte
([Article 16](https://hammerhall.io/en/ledger/data/16-history)). So 968 and 973 tell you
which days went into the report. Whether people ride differently on a working Saturday,
this data can't tell you.

### What else is on the bill

* **A new snapshot every fall.** You don't edit the old one, because earlier releases
  stand on it. The law also allows a day off to be moved in the middle of the year, if
  that's announced at least two months ahead.
* **The week here has five working days.** Anyone who works six needs a different
  calendar.
* **The table says nothing about hours.** On the day before a holiday, the working day
  is an hour shorter, and that's
  [Article 95](https://www.consultant.ru/document/cons_doc_LAW_34683/86287a710c97a09cdcebbbf1434ea8ee3f5cdf50/)
  of the same code. `wld` marks those days, `velo` doesn't.

Clean up after yourself: `dropdb velo && rm -rf ../velo-lost`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. November 2025 has 19 working days, both by the rule and by the calendar. Why is the
   report wrong anyway?
2. Five of the twelve days can be computed, and seven can't. What's the difference
   between them?
3. The snapshot has no row of its own for Saturday, November 1. How does the program
   know it's a working day?
4. January 3, 2026, gave its day off to January 9. Why didn't the third become a working
   day?
5. Why is the country written as a code, and what doesn't the `calendar_country` rule
   check?
6. A query about July 1, 2027, returned zero rows. What does that mean, and what will
   happen to that day's rides in a report?
7. A move was left out, and the checksums were honestly recomputed. Which of the two
   tests would have caught it even if the mistake had been there from day one?
8. When is it time for the calendar to move out of the bike share's schema into its own?

---

## What's next

Every column of the calendar was known in advance. Someone else's program makes no such
promise: today it sends four fields, tomorrow five, and people will ask about the fifth
one five months later.
[Article 20, "Raw responses in JSONB"](https://hammerhall.io/en/ledger/data/20-raw-json):
what to keep whole, and what to put into columns.

## Sources

* [The Labor Code, Article 112](https://www.consultant.ru/document/cons_doc_LAW_34683/98ef2900507766e70ff29c0b9d8e2353ea80a1cf/):
  the holidays, days off moved by law, and days off moved by decision;
* the government resolutions on moved days off:
  [No. 1335 of 2024-10-04](https://rg.ru/documents/2024/10/08/pravitelstvo-post1335-site-dok.html),
  [No. 1466 of 2025-09-24](https://www.consultant.ru/document/cons_doc_LAW_515170/),
  [No. 1187 of 2026-09-17](https://www.consultant.ru/law/hotdocs/95680.html): half a
  page each, so check the dates yourself;
* [The work calendar for 2027](https://www.consultant.ru/law/ref/calendar/proizvodstvennye/2027/):
  those same 247 days, counted by somebody else;
* [ISO 3166: glossary](https://www.iso.org/glossary-for-iso-3166.html): which codes are
  set aside for your own needs;
* [PostgreSQL: ALTER TABLE](https://www.postgresql.org/docs/current/sql-altertable.html):
  what moves along with a table when you use `SET SCHEMA`.

---

## The full example, with imports

This is the `velo` sandbox after Article 19. You need JDK 25, Maven, Python 3, `gzip`, and
Postgres 16 or newer with `contrib`. The commands have been run on Linux with PostgreSQL
16.15 and 17.12, and the database ones on Windows too, in Docker, with the
`postgres:17-alpine` image. The other files come from
[Articles 1–18](https://hammerhall.io/en/ledger/data/1-why-own-data) and stay as they are.

There are eight new files, and five more to replace whole. You won't find
`schema/velo.sql` and `expected/velo-data-v2-*.tsv` here: `Ddl` writes the first, and
`freeze` writes the rest. Three files are edited in place, and we'll start with those.

In `release/SOURCE.md`, add the table to the list of files and to the sizes, each time as
the last row:

```
| `calendar.tsv.gz` | work calendar, day by day | input: the law and government resolutions, a snapshot |
```

```
| `calendar` | 638 | 638 | 638 |
```

Add a paragraph to the end of the "Where the data comes from" section:

```
The calendar is real, and it is Russian: the holidays come from Article 112 of the Labor Code, and the moved
days off from government resolutions No. 1335 (for 2025), No. 1466 (2026), and No. 1187 (2027). Every such day
names its basis. The list was made for this dataset, as of December 1, 2026; 2028 has no moved days in it yet.
```

In the same file, correct the sentence under the sizes and the first line of the "License"
section:

```
Stations, bikes, their home stations, and the calendar are the same in every size; riders and rides in `small` are about a hundredth of `full`,
in `medium` a tenth.
```

```
Generated data (`bike`, `rider`, `ride`, `home`, `calendar`) is CC0 1.0: use it anywhere, paid work included, with no need
```

In `VeloContractTest`, add `calendar` to the tables that are the same in every size:

```java
// fragment: VeloContractTest.java, sizesInTheDescriptionAreReal
for (String same : List.of("station", "bike", "home", "calendar")) {
```

In `InputFilesTest`, import `example.velo.source.CalendarSource` and replace the last
test: the dataset has two inputs now.

```java
// fragment: InputFilesTest.java, in place of the old ownPassportMatchesTheSnapshot
/** The passport of velo itself: the inputs are there, each with the checksum from its snapshot. */
@Test
void ownPassportMatchesTheSnapshot() throws IOException {
    Passport velo = Passport.read(Path.of(Passport.FILE));

    assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(2);
    assertThat(velo.inputs()).extracting(Passport.Input::sha256Tsv).containsExactly(
            Snapshot.load(StationSource.SNAPSHOT).sha256(),
            Snapshot.load(CalendarSource.SNAPSHOT).sha256());
}
```

A command creates the calendar's snapshot. Run it from the project root. The fields here
are separated by a vertical bar, and `tr` turns it into a tab: when you copy from a
page, tabs often turn into spaces.

```bash
tr '|' '\t' > src/main/resources/source/calendar-ru-2026-12-01.tsv <<'EOF'
day|kind|moved_from|basis
2025-11-03|day_off|2025-11-01|resolution No. 1335 of 2024-10-04
2025-11-04|holiday|\N|Labor Code, art. 112, pt. 1
2025-12-31|day_off|2025-01-05|resolution No. 1335 of 2024-10-04
2026-01-01|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-02|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-03|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-04|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-05|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-06|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-07|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-08|holiday|\N|Labor Code, art. 112, pt. 1
2026-01-09|day_off|2026-01-03|resolution No. 1466 of 2025-09-24
2026-02-23|holiday|\N|Labor Code, art. 112, pt. 1
2026-03-08|holiday|\N|Labor Code, art. 112, pt. 1
2026-03-09|day_off|2026-03-08|Labor Code, art. 112, pt. 2
2026-05-01|holiday|\N|Labor Code, art. 112, pt. 1
2026-05-09|holiday|\N|Labor Code, art. 112, pt. 1
2026-05-11|day_off|2026-05-09|Labor Code, art. 112, pt. 2
2026-06-12|holiday|\N|Labor Code, art. 112, pt. 1
2026-11-04|holiday|\N|Labor Code, art. 112, pt. 1
2026-12-31|day_off|2026-01-04|resolution No. 1466 of 2025-09-24
2027-01-01|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-02|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-03|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-04|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-05|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-06|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-07|holiday|\N|Labor Code, art. 112, pt. 1
2027-01-08|holiday|\N|Labor Code, art. 112, pt. 1
2027-02-22|day_off|2027-02-20|resolution No. 1187 of 2026-09-17
2027-02-23|holiday|\N|Labor Code, art. 112, pt. 1
2027-03-08|holiday|\N|Labor Code, art. 112, pt. 1
2027-05-01|holiday|\N|Labor Code, art. 112, pt. 1
2027-05-03|day_off|2027-05-01|Labor Code, art. 112, pt. 2
2027-05-09|holiday|\N|Labor Code, art. 112, pt. 1
2027-05-10|day_off|2027-05-09|Labor Code, art. 112, pt. 2
2027-06-12|holiday|\N|Labor Code, art. 112, pt. 1
2027-06-14|day_off|2027-06-12|Labor Code, art. 112, pt. 2
2027-11-04|holiday|\N|Labor Code, art. 112, pt. 1
2027-11-05|day_off|2027-01-02|resolution No. 1187 of 2026-09-17
2027-12-31|day_off|2027-01-03|resolution No. 1187 of 2026-09-17
EOF
```

The description of the snapshot, and the dataset's passport, which has two inputs now:

```
# src/main/resources/source/calendar-ru.snapshot
# Snapshot of the calendar: holidays and moved days off in Russia from 2025-10-01 to 2027-12-31.
# The city is invented, but the calendar is real.
# The list was made from the law and three resolutions, named in the basis column and published at origin.
# The resolution for 2028 is due in the fall: a new file, a new date, a new checksum. The old one stays as is.
name=Holidays and Moved Days Off, by the Russian Labor Code and government resolutions
date=2026-12-01
origin=http://publication.pravo.gov.ru
license=CC0-1.0
file=calendar-ru-2026-12-01.tsv
sha256=8efeafaec84ba42b8d3bd7090b98a14eb15c81bfca95b0af290c79379898ef9a
```

```
# dataset.properties
# The dataset's passport: what it is, under which license, which sizes there are, and what it needs as input.
# The format is key=value: no spaces around "=", comments on their own line.
# Then bash, Python, and Java all read the file the same way.
code=velo
title=Olkhovsk bike share
version=velo-data-v2
license=CC0-1.0
profiles=small medium full

# Inputs are someone else's data. The checksum covers the content: compress the file differently and it's
# the same input, change even one row and the build won't start.
inputs=stations calendar
input.stations.file=src/main/resources/source/stations-2026-12-01.tsv
input.stations.sha256_tsv=b147854e0feeb3901fb1b26ba160d4e435b046233a500d5401e5194371e52fb2
input.calendar.file=src/main/resources/source/calendar-ru-2026-12-01.tsv
input.calendar.sha256_tsv=8efeafaec84ba42b8d3bd7090b98a14eb15c81bfca95b0af290c79379898ef9a
```

The day, its kind, the reading of the snapshot, and the calendar itself are new files:

```java
// src/main/java/example/velo/model/DayKind.java
package example.velo.model;

import java.util.Locale;

/** What a day can be: by the week, by the law, or because a day off was moved. */
public enum DayKind {
    /** A weekday, people work. */
    WORKING(true),
    /** An ordinary Saturday or Sunday. */
    WEEKEND(false),
    /** A holiday: the law names it. */
    HOLIDAY(false),
    /** A weekday that a day off was moved to. */
    DAY_OFF(false),
    /** A Saturday or Sunday whose day off was given to another day: people work. */
    WORKING_WEEKEND(true);

    private final boolean works;

    DayKind(boolean works) {
        this.works = works;
    }

    /** Do people work on a day like this? */
    public boolean works() {
        return works;
    }

    /** How the kind is written in the file and in the database: {@code day_off}. */
    public String code() {
        return name().toLowerCase(Locale.ROOT);
    }

    /** A kind from the way it is written in the file; an unknown one is an exception. */
    public static DayKind parse(String code) {
        for (DayKind k : values()) if (k.code().equals(code)) return k;
        throw new IllegalArgumentException("unknown kind of day: " + code);
    }
}
```

```java
// src/main/java/example/velo/model/CalendarDay.java
package example.velo.model;

import java.time.LocalDate;
import java.util.Objects;

/**
 * A day of the work calendar.
 *
 * @param id      row id, greater than zero
 * @param country the country as two letters, ISO 3166-1: each one has its own calendar
 * @param day     the day
 * @param kind    what it was or will be
 * @param basis   what decided it; {@code null} means nothing did, it's an ordinary day
 */
public record CalendarDay(long id, String country, LocalDate day, DayKind kind, String basis) {
    public CalendarDay {
        if (id <= 0) throw new IllegalArgumentException("calendar day id must be > 0: " + id);
        if (!country.matches("[A-Z]{2}")) {
            throw new IllegalArgumentException("country is two letters, ISO 3166-1, not " + country);
        }
        Objects.requireNonNull(day, "day");
        Objects.requireNonNull(kind, "kind");
    }
}
```

```java
// src/main/java/example/velo/source/CalendarSource.java
package example.velo.source;

import example.velo.model.DayKind;
import example.velo.snapshot.Snapshot;

import java.nio.charset.StandardCharsets;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/**
 * The special days of the calendar: from a snapshot, like the stations. It has only what somebody decided:
 * holidays and moved days off. Ordinary weekdays and weekends aren't in it, the week itself gives them.
 */
public final class CalendarSource {
    public static final String SNAPSHOT = "source/calendar-ru.snapshot";
    public static final String COUNTRY = "RU";
    /** From which day to which the snapshot knows every decision. Past that, silence means "don't know". */
    public static final LocalDate FROM = LocalDate.of(2025, 10, 1);
    public static final LocalDate UNTIL = LocalDate.of(2027, 12, 31);
    static final String HEADER = "day\tkind\tmoved_from\tbasis";

    private CalendarSource() {
    }

    /**
     * A day that was decided on.
     *
     * @param movedFrom the day this day off was taken from; {@code null} for a holiday
     * @param basis     the law or the resolution
     */
    public record Special(LocalDate day, DayKind kind, LocalDate movedFrom, String basis) {
    }

    /** The special days from the snapshot: the license is checked, the checksum matched. */
    public static List<Special> days() {
        Snapshot snapshot = Snapshot.load(SNAPSHOT);
        new InputCheck(InputCheck.VELO_RELEASE).accept(snapshot.input());
        return parse(snapshot.file(), new String(snapshot.read(), StandardCharsets.UTF_8));
    }

    static List<Special> parse(String file, String text) {
        List<String> lines = text.lines().toList();
        if (lines.isEmpty() || !lines.getFirst().equals(HEADER)) {
            throw new IllegalArgumentException(file + ": wrong header, expected " + HEADER);
        }
        List<Special> out = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            String[] f = lines.get(i).split("\t", -1);
            String where = file + ":" + (i + 1) + ": ";
            if (f.length != 4) {
                throw new IllegalArgumentException(where + "fields " + f.length + ", expected 4");
            }
            LocalDate from = f[2].equals("\\N") ? null : LocalDate.parse(f[2]);
            Special s = new Special(LocalDate.parse(f[0]), DayKind.parse(f[1]), from, f[3]);
            String error = error(s);
            if (error != null) throw new IllegalArgumentException(where + error);
            out.add(s);
        }
        return List.copyOf(out);
    }

    /** A checksum won't notice a typo made before it was computed; the day of the week notices some. */
    private static String error(Special s) {
        if (s.kind() == DayKind.HOLIDAY) return s.movedFrom() == null ? null : "a holiday is never moved";
        if (s.kind() != DayKind.DAY_OFF) return "the snapshot has holidays and moves, not " + s.kind().code();
        if (weekend(s.day())) return s.day() + " is a weekend anyway";
        if (s.movedFrom() == null || !weekend(s.movedFrom())) {
            return "moved from a day that is no weekend: " + s.movedFrom();
        }
        return null;
    }

    /** A Saturday or a Sunday. */
    public static boolean weekend(LocalDate day) {
        return day.getDayOfWeek().compareTo(DayOfWeek.SATURDAY) >= 0;
    }
}
```

```java
// src/main/java/example/velo/gen/Calendar.java
package example.velo.gen;

import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.source.CalendarSource;
import example.velo.source.CalendarSource.Special;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** The calendar, day by day: the week gives the ordinary days, the snapshot everything decided on top. */
public final class Calendar {
    private Calendar() {
    }

    /** All the days from {@code from} to {@code to}, both included. */
    public static List<CalendarDay> generate(LocalDate from, LocalDate to, List<Special> specials) {
        if (from.isBefore(CalendarSource.FROM) || to.isAfter(CalendarSource.UNTIL)) {
            throw new IllegalArgumentException("the calendar covers " + CalendarSource.FROM + " to "
                    + CalendarSource.UNTIL + ", but " + from + " to " + to
                    + " is needed: a new year is not in it until it is decreed");
        }
        Map<LocalDate, Special> named = new HashMap<>(); // day → what is said about it
        Map<LocalDate, Special> given = new HashMap<>(); // a day that lost its day off → to which day and why
        for (Special s : specials) {
            if (named.put(s.day(), s) != null) throw new IllegalArgumentException(s.day() + " named twice");
            if (s.movedFrom() != null) given.put(s.movedFrom(), s);
        }
        List<CalendarDay> out = new ArrayList<>();
        for (LocalDate day = from; !day.isAfter(to); day = day.plusDays(1)) {
            Special s = named.get(day);
            DayKind kind = CalendarSource.weekend(day) ? DayKind.WEEKEND : DayKind.WORKING;
            String basis = null;
            if (s != null) {
                kind = s.kind();
                basis = s.basis();
            } else if (given.containsKey(day)) { // the day off was given away, no holiday: people work
                kind = DayKind.WORKING_WEEKEND;
                basis = given.get(day).basis();
            }
            out.add(new CalendarDay(out.size() + 1, CalendarSource.COUNTRY, day, kind, basis));
        }
        return out;
    }
}
```

The schema, the build of the release, the load, and the database comparison, to replace:

```java
// src/main/java/example/velo/schema/VeloSchema.java
package example.velo.schema;

import example.velo.model.Bike;
import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.model.Home;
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

    /** The kinds of day with a separator: from the enum, not typed by hand. */
    private static String dayKinds(String separator) {
        return Arrays.stream(DayKind.values()).map(DayKind::code).collect(Collectors.joining(separator));
    }

    /**
     * All tables; a table that is referenced comes before the one that references it. New ones go at the end:
     * the first four are the same as in {@code velo-data-v1}, down to the last row.
     */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE, HOME, CALENDAR);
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
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.CalendarDay;
import example.velo.passport.InputFiles;
import example.velo.passport.Passport;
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

        Release release = new Release(out, Parts.DEFAULT_LIMIT);
        print(release.table(VeloSchema.STATION, data.stations()));
        print(release.table(VeloSchema.BIKE, data.bikes()));
        print(release.table(VeloSchema.RIDER, data.riders()));
        print(release.table(VeloSchema.RIDE, data.rides()));
        print(release.table(VeloSchema.HOME, data.homes()));
        print(release.table(VeloSchema.CALENDAR, calendar));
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
    UNION ALL SELECT 'calendar', count(*) FROM calendar) l ON l.name = e.name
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
for t in station bike rider ride home calendar; do
    rows=$(psql -d "$1" -Atc "SELECT count(*) FROM $t")
    sum=$(psql -d "$1" -Atc "COPY (SELECT * FROM $t ORDER BY id) TO STDOUT" | sha256sum | cut -c1-16)
    printf '%-8s %7d  %s…\n' "$t" "$rows" "$sum"
done
```

The tests, all new:

```java
// src/test/java/example/velo/gen/CalendarTest.java
package example.velo.gen;

import example.velo.model.CalendarDay;
import example.velo.model.DayKind;
import example.velo.source.CalendarSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CalendarTest {
    private static List<CalendarDay> days(LocalDate from, LocalDate to) {
        return Calendar.generate(from, to, CalendarSource.days());
    }

    private static DayKind kind(String day) {
        LocalDate d = LocalDate.parse(day);
        return days(d, d).getFirst().kind();
    }

    @Test
    void everyDayOnceAndInOrder() {
        List<CalendarDay> all = days(Period.VELO.from(), Period.VELO.to());

        assertThat(all).extracting(CalendarDay::day)
                .isEqualTo(Period.VELO.from().datesUntil(Period.VELO.to().plusDays(1)).toList());
        assertThat(all).extracting(CalendarDay::id).startsWith(1L, 2L, 3L);
    }

    /** One move changes two days: Saturday, November 1 became a working day, Monday, November 3 a day off. */
    @Test
    void transferChangesBothDays() {
        assertThat(kind("2025-11-01")).isEqualTo(DayKind.WORKING_WEEKEND);
        assertThat(kind("2025-11-02")).isEqualTo(DayKind.WEEKEND);
        assertThat(kind("2025-11-03")).isEqualTo(DayKind.DAY_OFF);
        assertThat(kind("2025-11-04")).isEqualTo(DayKind.HOLIDAY);
        assertThat(kind("2025-11-05")).isEqualTo(DayKind.WORKING);
    }

    /** January 3 gave its day off to January 9 but didn't become a working day: it's a holiday too. */
    @Test
    void holidayStaysHolidayWhenItsWeekendIsGivenAway() {
        assertThat(kind("2026-01-03")).isEqualTo(DayKind.HOLIDAY);
        assertThat(kind("2026-01-09")).isEqualTo(DayKind.DAY_OFF);
    }

    /** Where the simple rule "Saturday, Sunday, and holidays" is wrong: the very rule Season lives by. */
    @Test
    void simpleRuleIsWrongOnTwelveDays() {
        assertThat(days(Period.VELO.from(), Period.VELO.to()))
                .filteredOn(d -> d.kind().works() == simplyOff(d.day()))
                .extracting(d -> d.day().toString())
                .containsExactly("2025-11-01", "2025-11-03", "2025-12-31", "2026-01-09", "2026-03-09",
                        "2026-05-11", "2026-12-31", "2027-02-20", "2027-02-22", "2027-05-03", "2027-05-10",
                        "2027-06-14");
    }

    private static boolean simplyOff(LocalDate day) {
        return CalendarSource.weekend(day) || Season.isHoliday(day);
    }

    /** A number from someone else: others counted this year's working days too. Reveals a forgotten move. */
    @ParameterizedTest
    @ValueSource(ints = {2026, 2027})
    void yearHasAsManyWorkingDaysAsPublished(int year) {
        assertThat(days(LocalDate.of(year, 1, 1), LocalDate.of(year, 12, 31)))
                .filteredOn(d -> d.kind().works()).hasSize(247);
    }

    @Test
    void unknownYearIsRefused() {
        LocalDate to = LocalDate.of(2028, 1, 31);

        assertThatThrownBy(() -> days(Period.VELO.from(), to))
                .hasMessage("the calendar covers 2025-10-01 to 2027-12-31, but 2025-10-01"
                        + " to 2028-01-31 is needed: a new year is not in it until it is decreed");
    }
}
```

```java
// src/test/java/example/velo/source/CalendarSourceTest.java
package example.velo.source;

import example.velo.model.DayKind;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CalendarSourceTest {

    @Test
    void everySpecialDayHasItsBasis() {
        assertThat(CalendarSource.days()).hasSize(41).allSatisfy(s -> {
            assertThat(s.basis()).startsWith(s.kind() == DayKind.HOLIDAY ? "Labor Code, art. 112, pt. 1" : "")
                    .isNotBlank();
            assertThat(s.day()).isBetween(CalendarSource.FROM, CalendarSource.UNTIL);
        });
        assertThat(CalendarSource.days()).filteredOn(s -> s.day().equals(LocalDate.of(2025, 11, 3)))
                .singleElement().satisfies(s -> {
                    assertThat(s.movedFrom()).isEqualTo(LocalDate.of(2025, 11, 1));
                    assertThat(s.basis()).isEqualTo("resolution No. 1335 of 2024-10-04");
                });
    }

    /** Typos in the dates: the day of the week gives some of them away. */
    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "2025-11-03 day_off 2025-11-10     | moved from a day that is no weekend: 2025-11-10",
            "2025-11-02 day_off 2025-11-01     | 2025-11-02 is a weekend anyway",
            "2025-11-03 day_off \\N            | moved from a day that is no weekend: null",
            "2025-11-04 holiday 2025-11-01     | a holiday is never moved",
            "2025-11-01 working_weekend \\N    | the snapshot has holidays and moves, not working_weekend"})
    void typoIsRefusedWithTheLine(String line, String why) {
        String text = CalendarSource.HEADER + "\n" + line.replace(' ', '\t') + "\tresolution\n";

        assertThatThrownBy(() -> CalendarSource.parse("calendar.tsv", text))
                .hasMessage("calendar.tsv:2: " + why);
    }
}
```
