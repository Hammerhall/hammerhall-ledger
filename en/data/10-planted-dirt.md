# Dirty data on purpose: why to plant errors in test data, and how not to spoil the rest

> "Make Your Own Database" · Article 10 · 30 min read
>
> **Who it's for.** A report is right on test data and wrong on real data.
> To follow along, you'll need JDK 25, Maven, and the `velo` sandbox after
> [Article 9](https://hammerhall.io/en/ledger/data/9-three-sizes).
>
> **What's inside.** A report that's off by 1426.80 ₽ and says nothing. Two
> errors that the generator makes on purpose and writes down. And a check
> that looks for them on its own and stops the build if it finds anything
> but exactly those.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why spoil good data

Someone asked for a report on the bike share: how many rides there were, how much
revenue, how long a ride takes on average. The program was written in half an hour and
tried on a test dataset, and everything matched. Then it was run on real data, and the
revenue came out bigger than the money in the till.

There's no bike share in the `hammerhall-data` factory: it's an example for the
article. But we'll run the report for real. Take the sandbox after Article 9 and build
the small dataset into the folder `out-9`:

```bash
mvn verify
java -cp target/classes example.velo.Main out-9 small
```

Save the report itself next to `pom.xml`:

```java
// Report.java — a report on rides: java Report.java FOLDER
void main(String[] args) throws IOException {
    List<String[]> rides;                                        // the columns are as in schema/velo.sql
    try (var in = new GZIPInputStream(Files.newInputStream(Path.of(args[0], "ride.tsv.gz")))) {
        rides = new String(in.readAllBytes(), StandardCharsets.UTF_8).lines()
                .skip(1).map(line -> line.split("\t")).toList(); // the first line is the header
    }
    BigDecimal money = BigDecimal.ZERO;
    long seconds = 0;
    for (String[] r : rides) {
        money = money.add(new BigDecimal(r[7]));
        seconds += Duration.between(Instant.parse(r[5]), Instant.parse(r[6])).toSeconds();
    }
    IO.println("rides %d, revenue %s ₽, average %d s"
            .formatted(rides.size(), money, seconds / rides.size()));
}
```

In Java 25 you can run a small program straight from its source. It needs neither a
class around `main` nor any `import`: everything in the main module, `java.base`, is
visible right away.

```bash
java Report.java out-9
```

```
rides 1203, revenue 283399.90 ₽, average 1490 s
```

If you see gibberish or a "?" instead of ₽, run it like this:
`java -Dstdout.encoding=UTF-8 Report.java out-9`. The flag goes before the file name.

The numbers are right, and the program has two bugs. It believes that every ride is
recorded once and that the end always comes after the start. In this dataset, that's
how it is. A corrected report would give the same answer, down to the kopeck.

In real life, a station loses its connection and sends a ride twice, and its
clock runs slow. On a dataset where that never happens, a correct report and
a broken one look equally good. So we have to put those errors into it
ourselves.

Just spoiling a couple of rows isn't enough. A month from now nobody will remember
what was broken on purpose and what by accident.

If you came for one answer, here it is. Let the generator spoil a row by a rule and
write down its id. And before the release, have a separate check look for the errors
all over again and compare them with what was written down.

🔑 What's found must be exactly what was planted: not one error more and not one less.

---

## Part 1. Plant an error

### Which error is useful

A **planted error** is one that the generator made on purpose and remembers: which row
was spoiled, and how.

Garbage in place of a time is no good. The report will fail on it while parsing the
row, and everyone will see that at once. The useful error is a different one: the
report read the file to the end, said nothing, and gave the wrong answer. Errors like
that are taken from life.

| kind | what happened at the bike share | what the report will do |
|---|---|---|
| `BACKWARDS`, end before start | the clock ran slow at the station where the bike was returned | the ride's time will go negative and pull the average down |
| `TWICE`, recorded twice | the station didn't get a reply and sent the ride again | the ride and the money will be counted twice |

The reason isn't there for decoration: it tells you what the error looks like. A
repeat caused by the connection is the same ride in full: the bike, the rider, the
start second, the price. Only its id is different, because ids are handed out later.

The kinds and their shares are held by an enum in the new class `Planted`. The
complete files are in "The full example" at the end. The `import` lines are there too:
the short snippets leave them out.

```java
/** A kind of error and the share of rides that have it. */
public enum Kind {
    /** The station's clock was wrong: the end is recorded before the start. */
    BACKWARDS("end before start", 0.010),
    /** The station sent the ride twice: the second record is the same, the id is different. */
    TWICE("recorded twice", 0.005);
    …
}
```

The shares are made up: one ride in a hundred, and one in two hundred. We'll see in
Part 3 why they aren't any rarer.

### Which ride to spoil

Chance decides, but it's repeatable: with the same seed, the starting number of the
generator, the same rides get spoiled. Remember how in
[Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness) every row
took its random numbers from a stream of its own and by an address of its own? Now the
errors have their own stream too, `planted`:

```java
/** What to spoil in the ride, or {@code null} for nothing. */
private Kind kind(Ride r) {
    // a ride's address is its start second and its bike: bike ids are below a thousand, so no two collide
    SplitMix64 random = stream.at(r.startedAt().getEpochSecond() * 1000 + r.bikeId());
    double x = random.nextDouble();
    for (Kind k : Kind.values()) {
        if (x < k.share) return k;
        x -= k.share;
    }
    return null;
}
```

Each ride gets one roll, a number from 0 to 1. The first hundredth of that range
belongs to one error, the next five thousandths to the other, and the rest is clean.
That's why a ride never gets both errors at once.

The errors need their own stream so that the dirt doesn't touch what's clean. If this
number came from the stream of rides, the whole rest of the bike's day would shift:
different minutes, different stations, different riders.

The ride's id could have been the address, but it doesn't stay put. Each repeat takes
up an id, and all the ones after it shift by one. The start second and the bike don't
depend on the errors nearby.

### Spoil it and write it down

`Rides` used to hand out an id to the draft of a ride itself. Now it gives the draft
to `Planted`, which decides what goes into the dataset:

```java
void put(Ride draft, Ids next, List<Ride> out) {
    Kind kind = kind(draft);
    Ride ride = withId(draft, next.next("ride"));
    if (kind == Kind.BACKWARDS) {
        ride = backwards(ride);
        ids.get(kind).add(ride.id());
    }
    out.add(ride);
    if (kind == Kind.TWICE) {
        Ride again = withId(draft, next.next("ride"));
        ids.get(kind).add(again.id()); // the second record is the spoiled one: the first is real
        out.add(again);
    }
}
```

The most important lines here are the two with `ids.get(kind).add`. Without them we'd
just have a spoiled table; with them, every error has a record. The list goes into the
new `planted` field of `VeloData` and lives only in memory: it doesn't get into the
tables.

Take the seven files from "The full example," put them into `velo` on top of the old
ones, and build the dataset into another folder:

```bash
mvn verify
java -cp target/classes example.velo.Main out-10 small
```

```
planted: end before start — 10 (0.83 %), recorded twice — 6 (0.50 %)
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz         69 rows  content 1c64dd1178bf692c…
ride.tsv.gz        1209 rows  content 31be23ec3a39c546…
references checked 5036, ids took 824 bytes
```

The last column is the content checksum
([Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)): the same rows
always give the same one. For the stations, bikes, and riders it's what it was in
Article 9, and there are six more rides.

Here's what the planted errors look like in `ride`. The columns, in order: id, bike,
rider, from, to, start, end, price.

```
170	80	28	3	8	2026-04-11T05:17:48Z	2026-04-11T05:54:31Z	283.75
171	80	28	3	8	2026-04-11T05:17:48Z	2026-04-11T05:54:31Z	283.75
…
291	39	11	6	15	2026-05-12T15:55:07Z	2026-05-12T15:40:21Z	203.90
```

Rides 170 and 171 are one and the same. Ride 291 ended a quarter of an hour before it
started.

### The same report again

```bash
java Report.java out-10
```

```
rides 1209, revenue 284826.70 ₽, average 1464 s
```

The program didn't fail, and the numbers look plausible. But six rides are extra, the
revenue is too high by 1426.80 ₽, and the average ride got 26 seconds shorter. On real
data, there would be nothing to compare with.

Fix the report yourself: skip the repeat, and don't count the time where the end comes
before the start. The right answer is 1203 rides, 283399.90 ₽, and 1488 seconds.
That's two seconds less than on the clean dataset: the time of ten rides is unknown,
and they didn't go into the average. On `out-9`, the fixed report has to give the same
answer as the old one.

---

## Part 2. Find it yourself and compare

### Rules that are always true

The dirt is planted. How do you know that only what we meant to spoil is spoiled?

An **invariant** is a rule that has to be true for every row of the finished dataset.
For rides there are four of them:

* the end comes after the start;
* one bike isn't taken twice in the same second;
* a bike is taken from the station where it was left;
* the price matches the fare.

The first two are broken on purpose, according to a list. The other two must never be
broken. The new class `Invariants` checks all four.

The rule about the station used to be held by a test in `VeloDataTest`, and that test
is gone now. The test looked at one dataset, built for it. `Invariants` looks at every
dataset that anyone builds.

### The check doesn't know what was planted

```java
for (Ride r : data.rides()) {
    if (r.startedAt().equals(last.put(r.bikeId(), r.startedAt()))) {
        found.get(Planted.Kind.TWICE).add(r.id());
        continue; // the rest was already checked on the first record
    }
    if (!r.endedAt().isAfter(r.startedAt())) found.get(Planted.Kind.BACKWARDS).add(r.id());

    int stood = place.put(r.bikeId(), r.toStation());
    if (r.fromStation() != stood) {
        other.add("ride " + r.id() + ": taken at station " + r.fromStation()
                + ", but it was at " + stood);
    }
    …
}
```

The map `last` remembers when a bike was last taken, and the map `place` remembers
where it is. The `put` method stores a new value and returns the previous one, and
both comparisons rest on that. The rides come in order of their start time
([Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids)), so one pass is
enough.

⚠️ This code doesn't look into the list of what was planted. It would have been
simpler to take the ids from the list and make sure those rides really are spoiled.
But a check like that would only confirm itself: it wouldn't look for an error that
isn't on the list.

Violations of the last two rules pile up separately, in `other`. Nobody planted those,
so a single one is enough to stop the build.

### Compare in both directions

```java
for (Planted.Kind k : Planted.Kind.values()) {
    Set<Long> extra = minus(found.get(k), data.planted().get(k));
    Set<Long> lost = minus(data.planted().get(k), found.get(k));
    if (!extra.isEmpty() || !lost.isEmpty()) {
        throw new IllegalStateException(k.about() + ": not planted but found " + extra
                + "; planted but not found " + lost);
    }
    if (found.get(k).isEmpty()) throw new IllegalStateException(k.about() + ": none in the dataset");
}
```

The set `extra` holds what shouldn't be there, and `lost` holds what's missing. Ids
are compared, not counts: ten found and ten planted doesn't mean they're the same ten.

| | the check found it | the check didn't find it |
|---|---|---|
| **planted** | all in order | the planting or the check itself is broken |
| **not planted** | the generator made a mistake | the ride is clean, or we don't know this error |

Everyone remembers the extra ones. The missing ones get forgotten, though
they're what keeps the check itself honest. If it broke and stopped looking,
nothing extra would ever be found, and the build would be green every day. The
planted errors won't let it go quiet: they have to be found again on every
build.

💡 Tests are checked the same way. **Mutation testing** spoils the code on purpose and
watches whether at least one test goes red. If none does, the tests will miss that bug
in real life too.

### Before anything is written to disk

In `Main`, the check runs right after the generator, before any table is
written:

```java
VeloData data = VeloData.generate(SEED, Period.VELO, profile);
Invariants invariants = new Invariants(data);
invariants.orThrow();
System.out.println("planted: " + invariants.report());
```

If things don't match, not a single file will appear. And the "planted…" line goes
only into the build log. For whoever downloads the dataset, it would give the whole
game away.

---

## Part 3. Break it four ways

Each of these breaks is a single line. After the edit, build the classes and the
dataset, look at the answer, and put everything back:

```bash
mvn -q compile
java -cp target/classes example.velo.Main out-lom small
```

The outputs below show the first line of the error, with the long list of ids
shortened.

### "Fix" a planted error

Someone new reads `Planted`, sees a ride whose end comes before its start, and decides
it's a bug. In the `backwards` method they put `r.endedAt()` instead of
`r.startedAt().minus(time)`:

```
Exception in thread "main" java.lang.IllegalStateException: end before start: not planted but found []; planted but not found [291, 552, 707, …]
```

A check that looks only for extra errors wouldn't have noticed: there really are no
extra ones. The dataset would have come out with its times always in order, and once
again nobody would see the report's bug with the time.

### Make a mistake in the generator

Delete the line `place.put(bike.id(), to);` from `Rides.bikeDay`. The generator will
forget where the bike was left, and will hand it out from its home station every time:

```
Exception in thread "main" java.lang.IllegalStateException: violations 973, first: ride 18: taken at station 7, but it was at 8
```

Nobody planted that, so the first one is enough. With the ride's id and the two
stations, it doesn't take long to find the place in the generator.

### Spoil the check itself

In `Invariants`, replace the condition `!r.endedAt().isAfter(r.startedAt())` with
`r.endedAt().equals(r.startedAt())`. The check will start looking for rides of zero
length, and the dataset has none:

```
Exception in thread "main" java.lang.IllegalStateException: end before start: not planted but found []; planted but not found [291, 552, 707, …]
```

The message is the same as in the first break. The comparison sees that the lists
disagree, but it doesn't know which one is right. You'll have to look at both files,
and it's easier to start with the one that was changed last.

### Pick an error that's too rare

In `Kind`, give `BACKWARDS` a share of 0.001 instead of 0.010:

```
Exception in thread "main" java.lang.IllegalStateException: end before start: none in the dataset
```

The small dataset has 1203 real rides. With a share of one thousandth, there will be
one spoiled ride on average, but that's on average. The probability that there won't
be any is 0.999 to the power of 1203, about 30%.

And the lists did match: nothing on one side and nothing on the other. That's why an
empty kind is a refusal of its own. Otherwise the dataset would promise an error it
doesn't have. With the shares from the article, there's enough of a margin for all
three sizes:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| rides in `ride` | 1209 | 11,875 | 111,632 |
| end before start | 10 | 109 | 1071 |
| recorded twice | 6 | 66 | 533 |

---

## Part 4. Where the technique ends

### The check counts with the same method

In `Rides.price`, replace the expression `kind == BikeKind.ELECTRIC ? 8 : 5` with `8`.
A classic bike will now cost as much as an electric one. `Main` will build the dataset
as if nothing had happened, and the log will have the same "planted."

`Invariants` does check the price, but it gets it from the same `Rides.price`. Both
sides made the same mistake, and they matched. What the invariant catches here is
something else: that a ride's price didn't get lost or mixed up along the way.

The fare itself is held by `RidesTest` from
[Article 7](https://hammerhall.io/en/ledger/data/7-plausible-data): there the answer
is written as a number, 118.80 ₽ for ten minutes on December 31. With this break,
`mvn verify` will go red.

⚠️ A check that calls the code it's checking compares that code with itself. At least
one answer has to be worked out separately.

### Errors you know and errors you don't

You can only plant an error you've thought of. The bottom right cell of the table in
Part 2 holds clean rides mixed with errors nobody expected. The build can't tell them
apart. If you come across a new error in real data, add a kind to `Kind` and a rule to
`Invariants`, both at once. Without the kind there's nothing to test the rule with,
and without the rule the planted error won't be found.

### A database won't let this in

A table in Postgres can have rules of its own. Write `CHECK (ended_at > started_at)`
when you create `ride`, and the database won't accept a row where it isn't true.
That's good for a production database, but it won't load our dataset:

```
ERROR:  new row for relation "ride" violates check constraint "ride_check"
```

This output was taken on Postgres 16.15. The load stopped at ride 291, and the table
stayed empty: the command takes all the rows or none. How to load it is in
[Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download).

That's why `schema/velo.sql` has no such rules, and we left them out on purpose back
in [Article 3](https://hammerhall.io/en/ledger/data/3-one-schema). The database will
check the references between tables, and the bike share's own rules are held by
`Invariants`. That's the price of the technique: a dataset like this has less
protection in the database.

### Warn people about the dirt

Someone downloads the dataset, finds a ride that ended before it started, and decides
the generator is broken. To save them an evening, the dataset's description says it in
one line: there are errors here, and they're deliberate. It doesn't say which ones or
how many, or there would be nothing left to look for. You know everything about
`velo`, but then it was written for the articles. Its line will appear in
[Article 12](https://hammerhall.io/en/ledger/data/12-release), along with the release.

Dirt has another price. Everyone who counts anything on a dataset like this has to
clean it first, even if their question is about something else.

The factory's datasets have dirt in them too. What kind, we won't say: it's there to
be found.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The report has two bugs, but on the dataset from Article 9 it gave the right
   answer. Why?
2. How is a useful planted error different from garbage in place of a date?
3. Why do the errors need their own stream of randomness, and why is a ride's address
   the second and the bike, not the id?
4. Why doesn't `Invariants` look into the list of what was planted while it's
   searching?
5. Ten errors were found, and ten were planted. Why isn't that enough?
6. Someone "fixed" the `backwards` method. What would have happened if the check
   looked only for extra errors?
7. The error's share is 0.1%, and the dataset has 1203 rides. How many errors will
   there be on average, and why might the build stop anyway?
8. There's a mistake in the fare, and `Invariants` keeps quiet. Why, and which test
   will catch it?

---

## What's next

[Article 11, "Passport, inputs, and a dataset graph"](https://hammerhall.io/en/ledger/data/11-passport-and-inputs):
we now count our own errors one by one. But the stations came from outside, and
someone could have swapped them under the same name.

## Sources

* [PostgreSQL: Constraints](https://www.postgresql.org/docs/current/ddl-constraints.html):
  what `CHECK` checks, and when;
* [PIT: What is mutation testing?](https://pitest.org/): the same technique for tests:
  a bug is planted in the code to see who notices;
* [Java 25: Compact Source Files](https://docs.oracle.com/en/java/javase/25/language/compact-source-files-instance-main-methods.html):
  why `Report.java` manages without `class` and `import`;
* [Java 25: Map](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Map.html):
  what the `put` method returns when the key is already there.

---

## The full example, with imports

This is the `velo` sandbox after Article 10. There are three new files: `Planted`,
`Invariants`, and the test `InvariantsTest`. Replace the other four below completely;
everything else stays as it was after Article 9. `Report.java` from the beginning of
the article isn't included here: it lives next to the project, not in it.

The kinds of errors, their shares, the decision, and a record of every spoiled ride:

```java
// src/main/java/example/velo/gen/Planted.java
package example.velo.gen;

import example.velo.model.Ride;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.Duration;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * Errors planted in the rides on purpose: queries and reports are tested on them. Which ride is spoiled is
 * decided by a separate stream of randomness, so the other rides don't change because of it.
 */
public final class Planted {
    /** A kind of error and the share of rides that have it. */
    public enum Kind {
        /** The station's clock was wrong: the end is recorded before the start. */
        BACKWARDS("end before start", 0.010),
        /** The station sent the ride twice: the second record is the same, the id is different. */
        TWICE("recorded twice", 0.005);

        private final String about;
        private final double share;

        Kind(String about, double share) {
            this.about = about;
            this.share = share;
        }

        public String about() {
            return about;
        }
    }

    private final Streams.Stream stream;
    private final Map<Kind, Set<Long>> ids = new EnumMap<>(Kind.class);

    public Planted(Streams streams) {
        stream = streams.stream("planted");
        for (Kind k : Kind.values()) ids.put(k, new TreeSet<>());
    }

    /** What to spoil in the ride, or {@code null} for nothing. */
    private Kind kind(Ride r) {
        // a ride's address is its start second and its bike: bike ids are below a thousand, so no two collide
        SplitMix64 random = stream.at(r.startedAt().getEpochSecond() * 1000 + r.bikeId());
        double x = random.nextDouble();
        for (Kind k : Kind.values()) {
            if (x < k.share) return k;
            x -= k.share;
        }
        return null;
    }

    /** Gives a ride its id and puts it into the dataset, as is or with an error; the error is remembered. */
    void put(Ride draft, Ids next, List<Ride> out) {
        Kind kind = kind(draft);
        Ride ride = withId(draft, next.next("ride"));
        if (kind == Kind.BACKWARDS) {
            ride = backwards(ride);
            ids.get(kind).add(ride.id());
        }
        out.add(ride);
        if (kind == Kind.TWICE) {
            Ride again = withId(draft, next.next("ride"));
            ids.get(kind).add(again.id()); // the second record is the spoiled one: the first is real
            out.add(again);
        }
    }

    /** The ids of the spoiled rides, by kind. */
    public Map<Kind, Set<Long>> ids() {
        return ids;
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }

    private static Ride backwards(Ride r) {
        Duration time = Duration.between(r.startedAt(), r.endedAt());
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.startedAt().minus(time), r.priceKop());
    }
}
```

The business rules, and the comparison with what was planted:

```java
// src/main/java/example/velo/check/Invariants.java
package example.velo.check;

import example.velo.gen.Planted;
import example.velo.gen.Rides;
import example.velo.gen.VeloData;
import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.StringJoiner;
import java.util.TreeSet;

/**
 * Business rules on the finished dataset. The check doesn't know what was planted: it searches on its own and
 * then compares: exactly that must be found. An extra: the generator is wrong; a miss: the check or planting.
 */
public final class Invariants {
    private final VeloData data;
    private final Map<Planted.Kind, Set<Long>> found = new EnumMap<>(Planted.Kind.class);
    /** Violations nobody planted: the dataset must have none. */
    private final List<String> other = new ArrayList<>();

    public Invariants(VeloData data) {
        this.data = data;
        for (Planted.Kind k : Planted.Kind.values()) found.put(k, new TreeSet<>());
        look();
    }

    private void look() {
        Map<Long, Bike> bikes = new HashMap<>();
        Map<Long, Integer> place = new HashMap<>();  // where the bike is
        Map<Long, Instant> last = new HashMap<>();   // when it was last taken
        for (Bike b : data.bikes()) {
            bikes.put(b.id(), b);
            place.put(b.id(), b.homeStation());
        }
        for (Ride r : data.rides()) {
            if (r.startedAt().equals(last.put(r.bikeId(), r.startedAt()))) {
                found.get(Planted.Kind.TWICE).add(r.id());
                continue; // the rest was already checked on the first record
            }
            if (!r.endedAt().isAfter(r.startedAt())) found.get(Planted.Kind.BACKWARDS).add(r.id());

            int stood = place.put(r.bikeId(), r.toStation());
            if (r.fromStation() != stood) {
                other.add("ride " + r.id() + ": taken at station " + r.fromStation()
                        + ", but it was at " + stood);
            }
            int seconds = (int) Duration.between(r.startedAt(), r.endedAt()).abs().toSeconds();
            LocalDate day = r.startedAt().atOffset(Period.ZONE).toLocalDate();
            long price = Rides.price(bikes.get(r.bikeId()).kind(), seconds, day);
            if (r.priceKop() != price) {
                other.add("ride " + r.id() + ": price " + r.priceKop() + ", but by the fare it is " + price);
            }
        }
    }

    /** Stops the build if what was found is not exactly what was planted. */
    public void orThrow() {
        if (!other.isEmpty()) {
            throw new IllegalStateException("violations " + other.size() + ", first: " + other.getFirst());
        }
        for (Planted.Kind k : Planted.Kind.values()) {
            Set<Long> extra = minus(found.get(k), data.planted().get(k));
            Set<Long> lost = minus(data.planted().get(k), found.get(k));
            if (!extra.isEmpty() || !lost.isEmpty()) {
                throw new IllegalStateException(k.about() + ": not planted but found " + extra
                        + "; planted but not found " + lost);
            }
            if (found.get(k).isEmpty()) throw new IllegalStateException(k.about() + ": none in the dataset");
        }
    }

    private static Set<Long> minus(Set<Long> a, Set<Long> b) {
        Set<Long> out = new TreeSet<>(a);
        out.removeAll(b);
        return out;
    }

    /** How many of each were planted, as a line for the build log. It doesn't go into the release. */
    public String report() {
        StringJoiner out = new StringJoiner(", ");
        found.forEach((kind, ids) -> out.add(String.format(Locale.ROOT, "%s — %d (%.2f %%)",
                kind.about(), ids.size(), 100.0 * ids.size() / data.rides().size())));
        return out.toString();
    }
}
```

What's new in `Rides` is the `planted` field: it hands out the ids now. The `price`
method is now public, because the check calls it:

```java
// src/main/java/example/velo/gen/Rides.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
import example.velo.money.Money;
import example.velo.money.Vat;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Rides: day by day, and within a day bike by bike. Ids are handed out at the end of the day, when
 * its rides are lined up by start time.
 */
public final class Rides {
    /** The bike share is open from 6:00 to 23:00, city time. */
    static final LocalTime OPEN = LocalTime.of(6, 0);
    static final int OPEN_SECONDS = 17 * 3600;
    /** How many rides a bike makes on a peak day, on average; other days get their {@link Season#share}. */
    static final double PER_BIKE = 4;

    private final double perBike; // with the profile's scale: it is applied here and nowhere else
    private final Streams.Stream stream;
    private final Ids ids;
    private final List<Station> stations;
    private final List<Bike> bikes;
    private final List<Rider> riders;
    private final Planted planted;
    /** Where the bike is now: the next ride starts where the last one ended. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders,
                 Planted planted, Profile profile) {
        this.perBike = PER_BIKE * profile.scale();
        this.stream = streams.stream("ride");
        this.ids = ids;
        this.stations = stations;
        this.bikes = bikes;
        this.riders = riders;
        this.planted = planted;
        for (Bike b : bikes) place.put(b.id(), b.homeStation());
    }

    /** The rides of all past days. */
    public List<Ride> generate(Period period) {
        List<Ride> out = new ArrayList<>();
        int known = 0; // how many riders have signed up already: they are at the start of the list
        for (LocalDate day : period.pastDays()) {
            while (known < riders.size() && !riders.get(known).joined().isAfter(day)) known++;
            out.addAll(day(day, known));
        }
        return out;
    }

    private List<Ride> day(LocalDate day, int known) {
        List<Ride> drafts = new ArrayList<>();
        for (Bike bike : bikes) {
            if (!bike.since().isAfter(day)) drafts.addAll(bikeDay(bike, day, known));
        }
        // started in the same second: the bike id decides, because the order must always be the same
        drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));
        List<Ride> out = new ArrayList<>();
        for (Ride d : drafts) planted.put(d, ids, out); // an id and, once in a while, an error
        return out;
    }

    /** One bike's day: waits for a rider, goes, waits again, and so on until closing time. */
    private List<Ride> bikeDay(Bike bike, LocalDate day, int known) {
        List<Ride> out = new ArrayList<>();
        SplitMix64 r = stream.at(bike.id(), day);
        Instant open = day.atTime(OPEN).toInstant(Period.ZONE);
        // the average wait, seconds: on a quiet day there are fewer riders, so the wait is longer
        double pause = OPEN_SECONDS / (perBike * Season.share(day));
        int at = (int) r.exponential(pause);
        while (at < OPEN_SECONDS) {
            int seconds = r.between(5 * 60, 45 * 60);
            long rider = riders.get(r.between(0, known - 1)).id();
            int from = place.get(bike.id());
            int to = stations.get(r.between(0, stations.size() - 1)).id();
            Instant start = open.plusSeconds(at);
            Instant end = start.plusSeconds(seconds);
            // the id is temporary: the ride gets its real one when the day is in order
            out.add(new Ride(1, bike.id(), rider, from, to, start, end,
                    price(bike.kind(), seconds, day)));
            place.put(bike.id(), to);
            at += seconds + (int) r.exponential(pause);
        }
        return out;
    }

    /**
     * 49 ₽ to start, then by the minute: 5 ₽ classic, 8 ₽ electric; VAT on top at the rate of the ride's day.
     * We round twice, as on a receipt: the amount without tax, and the tax.
     */
    public static long price(BikeKind kind, int seconds, LocalDate day) {
        long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);
        long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);
        return Vat.gross(net, day);
    }
}
```

`VeloData` has a fifth field, the ids of the spoiled rides:

```java
// src/main/java/example/velo/gen/VeloData.java
package example.velo.gen;

import example.velo.model.Bike;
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
                       Map<Planted.Kind, Set<Long>> planted) {

    /** The full dataset. */
    public static VeloData generate(long seed, Period period) {
        return generate(seed, period, Profile.FULL);
    }

    public static VeloData generate(long seed, Period period, Profile profile) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(ids, period, profile);
        Planted planted = new Planted(streams);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, planted, profile)
                .generate(period);
        return new VeloData(stations, bikes, riders, rides, planted.ids());
    }
}
```

`Main` checks the dataset before writing it to disk:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.Invariants;
import example.velo.check.RefCheck;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

/** Builds the dataset: {@code java -cp target/classes example.velo.Main FOLDER [small|medium|full]}. */
public final class Main {
    /** The starting number of the randomness. Change it, and a different dataset comes out. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length < 1 || args.length > 2) {
            System.err.println("usage: java -cp target/classes example.velo.Main FOLDER [small|medium|full]");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        // no profile named: we take the small one, it builds in a second
        Profile profile = args.length == 2 ? Profile.parse(args[1]) : Profile.SMALL;
        VeloData data = VeloData.generate(SEED, Period.VELO, profile);
        Invariants invariants = new Invariants(data);
        invariants.orThrow();
        System.out.println("planted: " + invariants.report());
        RefCheck refs = new RefCheck();
        table(out, refs, VeloSchema.STATION, data.stations());
        table(out, refs, VeloSchema.BIKE, data.bikes());
        table(out, refs, VeloSchema.RIDER, data.riders());
        table(out, refs, VeloSchema.RIDE, data.rides());
        System.out.printf("references checked %d, ids took %d bytes%n", refs.checked(), refs.bytes());
    }

    /** Check the table first, then write it: a dataset with a broken reference never gets to disk. */
    private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
        refs.table(table, rows);
        refs.orThrow();
        TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
        System.out.printf("%-15s %7d rows  content %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

The test spoils a clean ride, fixes a spoiled one, and counts the shares:

```java
// src/test/java/example/velo/check/InvariantsTest.java
package example.velo.check;

import example.velo.gen.Planted;
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;
import java.util.function.UnaryOperator;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.withinPercentage;

class InvariantsTest {
    private static final VeloData SMALL = VeloData.generate(42, Period.VELO, Profile.SMALL);

    /** A dataset in which one ride was altered. */
    private static Invariants with(long id, UnaryOperator<Ride> change) {
        List<Ride> rides = new ArrayList<>(SMALL.rides());
        rides.set((int) id - 1, change.apply(rides.get((int) id - 1)));
        return new Invariants(
                new VeloData(SMALL.stations(), SMALL.bikes(), SMALL.riders(), rides, SMALL.planted()));
    }

    private static Ride priced(Ride r, long kop) {
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(), r.startedAt(),
                r.endedAt(), kop);
    }

    private static Ride minutes(Ride r, int minutes) {
        return new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(), r.toStation(), r.startedAt(),
                r.startedAt().plusSeconds(minutes * 60L), r.priceKop());
    }

    private static long clean() {
        return SMALL.rides().stream().map(Ride::id)
                .filter(id -> SMALL.planted().values().stream().noneMatch(ids -> ids.contains(id)))
                .findFirst().orElseThrow();
    }

    @Test
    void onlyPlantedErrorsAreFound() {
        assertThatCode(() -> new Invariants(SMALL).orThrow()).doesNotThrowAnyException();
    }

    /** An error in a clean ride is no longer "planted": the generator is broken. */
    @Test
    void anyOtherErrorStopsTheBuild() {
        assertThatThrownBy(() -> with(clean(), r -> priced(r, 1)).orThrow())
                .hasMessageContaining("price 1, but by the fare");
        assertThatThrownBy(() -> with(clean(), r -> minutes(r, -5)).orThrow())
                .isInstanceOf(IllegalStateException.class);
    }

    /** Somebody "fixed" a planted error: there is nothing left to find, and the build stops too. */
    @Test
    void repairedPlantedErrorIsNoticed() {
        long id = SMALL.planted().get(Planted.Kind.BACKWARDS).iterator().next();
        Ride broken = SMALL.rides().get((int) id - 1);
        int seconds = (int) (broken.startedAt().getEpochSecond() - broken.endedAt().getEpochSecond());

        assertThatThrownBy(() -> with(id, r -> new Ride(r.id(), r.bikeId(), r.riderId(), r.fromStation(),
                r.toStation(), r.startedAt(), r.startedAt().plusSeconds(seconds), r.priceKop())).orThrow())
                .hasMessage("end before start: not planted but found []; "
                        + "planted but not found [" + id + "]");
    }

    @Test
    void sharesAreAsPlanned() {
        VeloData full = VeloData.generate(42, Period.VELO);
        int rides = full.rides().size();

        assertThat(full.planted().get(Planted.Kind.BACKWARDS).size())
                .isCloseTo(rides / 100, withinPercentage(10));
        assertThat(full.planted().get(Planted.Kind.TWICE).size())
                .isCloseTo(rides / 200, withinPercentage(10));
    }
}
```

The test about the station is gone from `VeloDataTest`: `Invariants` does its job now:

```java
// src/test/java/example/velo/gen/VeloDataTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class VeloDataTest {
    private static final VeloData MARCH = until(LocalDate.of(2026, 3, 1));
    private static final VeloData APRIL = until(LocalDate.of(2026, 4, 1));

    private static VeloData until(LocalDate now) {
        return VeloData.generate(42, Period.VELO.withNow(now));
    }

    /** The dataset was extended by a month: everything old stayed in place, the new is in the tail. */
    @Test
    void longerPeriodOnlyAddsATail() {
        assertThat(APRIL.rides()).hasSizeGreaterThan(MARCH.rides().size());
        assertThat(APRIL.rides().subList(0, MARCH.rides().size())).isEqualTo(MARCH.rides());
        assertThat(APRIL.riders().subList(0, MARCH.riders().size())).isEqualTo(MARCH.riders());
        assertThat(APRIL.bikes()).isEqualTo(MARCH.bikes()); // the purchase plans are the same
    }

    /** What if we handed out ids bike by bike: from the second bike on, everything would shift. */
    @Test
    void numberingByBikeWouldShift() {
        assertThat(firstPlaceOfBike2(APRIL.rides())).isGreaterThan(firstPlaceOfBike2(MARCH.rides()));
    }

    private static int firstPlaceOfBike2(List<Ride> rides) {
        return rides.stream()
                .sorted(Comparator.comparing(Ride::bikeId).thenComparing(Ride::startedAt))
                .map(Ride::bikeId).toList().indexOf(2L);
    }

    @Test
    void numbersFollowTime() {
        List<Ride> rides = MARCH.rides();
        for (int i = 0; i < rides.size(); i++) assertThat(rides.get(i).id()).isEqualTo(i + 1);

        assertThat(rides).isSortedAccordingTo(Comparator.comparing(Ride::startedAt));
    }

    /** The spring delivery is already in the list of bikes, but there is nobody to ride it yet. */
    @Test
    void plannedBikesHaveNoRides() {
        List<Long> planned = MARCH.bikes().stream()
                .filter(b -> b.since().isAfter(LocalDate.of(2026, 3, 1))).map(Bike::id).toList();

        assertThat(planned).hasSize(40);
        assertThat(MARCH.rides()).extracting(Ride::bikeId).doesNotContainAnyElementsOf(planned);
    }
}
```
