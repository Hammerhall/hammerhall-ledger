# IDs that don't shift: stable ids for a growing dataset

> "Make Your Own Database" · Article 6 · 30 min read
>
> **Who it's for.** You rebuilt a dataset for a longer period, and references
> to the old rows now lead to the wrong place. To follow along, you'll need
> JDK 25, Maven, and the `velo` sandbox after
> [Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes).
>
> **What's inside.** Why ids shift when a dataset is extended. In what order to
> hand them out so that the old ones stay in place. Why a dataset needs its
> own "today," and which test holds all of this together.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why an id should stay put

At the beginning of March, the person who asks for the bike share report found a
strange ride and wrote it down: "id 5000, bike 10, October 31." A month later the
dataset was extended, with March added. Now id 5000 is bike 8 on January 18. The
program is the same, the random numbers are the same, and there's no bug in the code.
But the note leads to the wrong place.

A row's id lives longer than the release where someone saw it. It gets copied:

* into a report and into an issue: "look at ride 5000";
* into a test of a query: "ride 5000 started on October 31";
* into another table, built separately: a complaint stores the id of a ride.

In all three places, people expect the id to mean the same thing in the next release.
And an id that has shifted won't make anything crash. There is a row with that id,
it's just a different one, and the mistake is noticed late.

If you came for one answer, here it is. Hand out ids in the order in which the events
happened, day by day. A new month goes to the end, and the old rows don't shift. The
rest of the article is about why the order that first comes to mind breaks, what else
can drag the past along, and which test keeps it all in place.

The example is the bike share of an invented city, Olkhovsk. There's no bike share in
`hammerhall-data`: it's an example for the article. The sandbox already has stations
and bikes, and now riders and rides will join them. The complete files are in "The
full example" at the end. The `import` lines are there too: the short snippets leave
them out.

---

## Part 1. Where the shift comes from

### Bike by bike

In [Article 4](https://hammerhall.io/en/ledger/data/4-repeatable-randomness), the
bikes got their ids in a loop: first, second, third. With rides, the first idea is the
same. Take a bike, go through its days, and give each ride the next id:

```java
// fragment: we won't do it this way
for (Bike bike : bikes) {
    for (LocalDate day : days) {
        for (Ride ride : bikeDay(bike, day)) {             // one bike's rides for a day
            out.add(withId(ride, ids.next("ride")));       // the same ride, but with an id
        }
    }
}
```

The first 525 ids go to bike 1, and bike 2 gets the next one. Now add March. The first
bike has more rides, and the others had to move over:

| bike | dataset up to March 1 | dataset up to April 1 |
|--:|--:|--:|
| 1 | 1–525 | 1–650 |
| 2 | 526–1079 | 651–1321 |
| 3 | 1080–1634 | 1322–1974 |
| 4 | 1635–2200 | 1975–2668 |

The March rides didn't go to the end, they went inside: a little piece after each
bike. And every such piece pushes everyone behind it.

### Measure the shift

Take the rest of the files from "The full example" and put them into `velo` at the
paths in their first lines. Add one more file to the root of the sandbox,
`ExtendPeriod.java`. It builds the dataset twice, up to March 1 and up to April 1, and
looks at whether each id still holds the same ride:

```java
// ExtendPeriod.java
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;

static final int N = 5000;

void main() {
    List<Ride> before = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 3, 1))).rides();
    List<Ride> after = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 4, 1))).rides();

    Comparator<Ride> byBike = Comparator.comparing(Ride::bikeId).thenComparing(Ride::startedAt);
    compare("bike by bike",
            before.stream().sorted(byBike).toList(), after.stream().sorted(byBike).toList());
    compare("day by day", before, after);
}

void compare(String order, List<Ride> before, List<Ride> after) {
    int moved = 0;
    for (int i = 0; i < before.size(); i++) {
        if (!same(before.get(i), after.get(i))) moved++;
    }
    IO.println(order);
    IO.println("  was:  " + text(before.get(N - 1)));
    IO.println("  now:  " + text(after.get(N - 1)));
    IO.println("  a different ride under the same id: " + moved + " of " + before.size());
}

boolean same(Ride a, Ride b) {
    return a.bikeId() == b.bikeId() && a.startedAt().equals(b.startedAt());
}

String text(Ride r) {
    return "id " + N + " — bike " + r.bikeId() + ", " + r.startedAt().atOffset(Period.ZONE).toLocalDate();
}
```

That's the whole file. In Java 25 you can run a small program straight from its
source: you don't need a class around `main`, and `List` and `LocalDate` are available
without an `import`. There's no naive order in `velo`, so the program sorts the same
rides by bike itself.

```bash
mvn verify
java -cp target/classes ExtendPeriod.java
```

```
bike by bike
  was:  id 5000 — bike 10, 2025-10-31
  now:  id 5000 — bike 8, 2026-01-18
  a different ride under the same id: 87578 of 88103
day by day
  was:  id 5000 — bike 85, 2025-10-09
  now:  id 5000 — bike 85, 2025-10-09
  a different ride under the same id: 0 of 88103
```

If you see gibberish instead of the dash, add the flag `-Dstdout.encoding=UTF-8` right
after `java`.

Look at the last line for each order. In the first, only the 525 rides of bike 1
survived. The second is the one we're heading for.

### The id shifted, not the ride

The rides themselves didn't change. In the new dataset too, bike 10 sets off on
October 31 in the very same second. Its random numbers are computed from an address:
the seed (the starting number, one for the whole dataset), the table's name, the
bike's id, and the day. That was the whole technique of Article 4.

The only thing in the row that depends on its neighbors is the ride's id. It's handed
out in turn, and any new row ahead of it shifts it.

You could compute the id from the address as well, for example as a hash (Article 4)
of the bike and the day. There would be no shift, but the numbers would come out huge
and scattered. Consecutive ids have advantages of their own. They show the order,
they're easy to read out loud, and in
[Article 8](https://hammerhall.io/en/ledger/data/8-references-at-scale) they'll save
memory. So we'll keep the queue and find one where whatever is new always goes last.

---

## Part 2. Ids in the order of time

### Who hands out the ids

```java
public final class Ids {
    private final Map<String, Long> next = new TreeMap<>();

    public long next(String table) {                       // the table's next id: 1, 2, 3…
        long id = next.getOrDefault(table, 1L);
        next.put(table, id + 1);
        return id;
    }
    …
}
```

Every table has a queue of its own: riders don't use up the ids of rides. The class
itself promises nothing; it gives ids to whoever comes up. Whether they'll shift is
decided by the order in which rows come to it.

### Day by day

Let's swap the loops. Now the days are on the outside, and the bikes are inside:

```java
public List<Ride> generate(Period period) {
    List<Ride> out = new ArrayList<>();
    int known = 0;                                         // how many riders have signed up already
    for (LocalDate day : period.pastDays()) {              // days in order, from the first to yesterday
        while (known < riders.size() && !riders.get(known).joined().isAfter(day)) known++;
        out.addAll(day(day, known));
    }
    return out;
}
```

`Period` is the time span of the dataset; Part 3 covers it, and `known` too. And
here's a single day:

```java
private List<Ride> day(LocalDate day, int known) {
    List<Ride> drafts = new ArrayList<>();
    for (Bike bike : bikes) {
        if (!bike.since().isAfter(day)) drafts.addAll(bikeDay(bike, day, known));
    }
    // by start time, and within the same second by bike id
    drafts.sort(Comparator.comparing(Ride::startedAt).thenComparing(Ride::bikeId));
    List<Ride> out = new ArrayList<>();
    for (Ride d : drafts) out.add(withId(d, ids.next("ride")));    // only now come the ids
    return out;
}
```

`bikeDay` makes up one bike's rides for a day. The bike waits for a rider, goes, waits
again, and so on until closing time. For now the id of these rides is temporary: it's
1 for all of them. When the day is complete, the rides line up by start time and get
their real ids. `Ride` is a record, and you can't change a field in it, so `withId`
makes a copy.

Riders work the same way. `Riders` goes day by day, and whoever signed up today gets
the next id.

🔑 An id is handed out in the order in which the event happened. Then
everything new lines up behind the old, and nothing can push the old out of
place.

### Why sort within a day

For extending the dataset, the outer loop alone would be enough. Remove `drafts.sort`,
and `ExtendPeriod.java` will still answer "0 of 88103": a new day goes behind the old
ones either way.

But id 1 will go to bike 1, which set off at 9:27. Bike 149 set off at 6:00, and its
id will be bigger. With sorting, a bigger id means "started no earlier." That's handy
wherever you're looking for the latest: the last hundred rides are the last hundred
ids.

### Two rides in the same second

⚠️ The dataset has 1420 seconds in which two rides started at once, sometimes three.
Their times are equal, and which of them comes first is decided by the second sort
key, the bike's id.

Delete `thenComparing(Ride::bikeId)`, and nothing will change today: the dataset will
come out the same. `List.sort` promises not to reorder equal elements, and the bikes
come in order of their ids. The trouble will come later. Someone will start going
through the bikes from the end, or processing them in several threads, and the equal
ones will land in a different order. We tried it by going from the end: without the
second key, 2840 rides changed their ids; with it, not one did.

Hence a rule for any sort done before handing out ids: no two rows may be left equal.
The last key is whatever is certain to tell such rows apart. For us it's the bike: it
never sets off twice in the same second.

### How `hammerhall-data` does it

In `hammerhall-data`, ids are handed out by a class with the same name,
[Ids](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Ids.java).
The rule is written in its javadoc, translated here from Russian:

> an id is handed out in the order in which entities appear in time (day after day;
> within a day, by a stable key), and then extending the period adds new ids to the tail
> without touching the old ones.

An "entity" here is anything that has an id of its own: a ride, a rider, an order. A
"stable key" is something that doesn't depend on the order you go through the rows in.
For us, that's the second when the ride started, plus the bike.

---

## Part 3. The dataset has its own "today"

### The date is an input too

The dataset's rides end with yesterday. Which day is that, exactly? The first idea is
to ask the clock, `LocalDate.now()`. We did just that: we built the dataset on
December 24, 2026, and got 281,907 rides. For December 25 it already comes to 282,569.

The code and the seed are the same, and the dataset is different every day. The
content checksum, the one you recognize the same data by (Article 5), won't match
anything. A test that knows the number of rows will go red in the morning all by
itself. So the program gets its date the same way it gets the seed, as a number in the
code:

```java
public record Period(LocalDate from, LocalDate to, LocalDate now) {
    public static final Period VELO = new Period(
            LocalDate.of(2025, 10, 1), LocalDate.of(2027, 6, 30), LocalDate.of(2026, 12, 1));
    …
    public List<LocalDate> pastDays() {
        return from.datesUntil(now).toList();              // from "from" to "now"; "now" itself is left out
    }
    …
}
```

**The dataset's "today"** (`now`) is the day before which everything in it has already
happened. There are rides for every day before it, and none for the day itself or
later. The data can't tell you when the dataset was actually built, and it doesn't
matter.

Extending the dataset now means changing one date and releasing a new version. In
`ExtendPeriod.java`, that's what `withNow` does: the same start, another "today."

⚠️ The JDK has a class named `Period` as well, `java.time.Period`. Your IDE will
gladly put that one into the `import`, and the code won't compile. The one you need is
`example.velo.time.Period`.

Next to the dates, `Period` holds `ZONE`, Olkhovsk time: a constant three hours from
UTC. The name of a zone, `Europe/Moscow`, would let us down here. Zone rules come with
the JDK and change (Article 5), and the boundary of the day would move along with
them.

### The plan is known in advance

`Period` has a third date too, `to`. It's later than "today," and plans are known up
to that day. The bike share buys bikes in deliveries:

```java
static final List<Delivery> DELIVERIES = List.of(
        new Delivery(LocalDate.of(2025, 10, 1), 160),
        new Delivery(LocalDate.of(2026, 4, 1), 20),
        new Delivery(LocalDate.of(2027, 4, 1), 20));       // still on its way, but already bought
```

The last delivery will arrive four months after "today." Bikes 181–200 are already in
the table, but they have no rides. When `now` gets to the spring of 2027, the ids will
be in place, because they were handed out ahead of time.

⚠️ The deliveries are listed in order of their days, and a new one is added at the
end. Insert ten bikes for September 1, 2026, and id 181 will pass to one of them. The
whole last delivery will shift by ten. And the generator picks a bike's kind and
station by its id (Article 4), so with a new id those will change too.

### The past doesn't peek into the future

An id that stays in place doesn't mean the whole row does. For every ride, the
generator picks a rider, and here's how:

```java
long rider = riders.get(r.between(0, known - 1)).id();     // only from those who have signed up
```

`r` is the generator from Article 4, and `known` is how many riders have signed up by
that day. They're at the start of the list, because their ids were handed out in order
too.

⚠️ Write something simpler instead of `known - 1`: `riders.size() - 1`. Everything
will compile, and not a single id will shift. But then the dataset is extended, the
list of riders grows from 2750 to 3215, and the same random number lands on a
different rider:

| ride 5000, October 9, 2025 | rider |
|---|--:|
| dataset up to March 1 | 1653 |
| dataset up to April 1 | 1932 |

Of 88,103 rides, 88,013 changed. And there's a second mistake here. Rider 1653 signed
up on December 17 but was already riding on October 9.

One rule fixes both. A ride knows only what was known on its day: how many
riders had signed up, where the bike was standing. The length of the whole
list, the last day of the dataset, the total number of rows: all of that is
information from the future. Use any of it, and extending the dataset will
rewrite the past.

---

## Part 4. What holds it in place

### The old dataset is the beginning of the new one

There's no need to check ids, riders, and prices separately. There's only one promise:
the old dataset is the beginning of the new one, row for row. So that's what we'll
write:

```java
@Test
void longerPeriodOnlyAddsATail() {
    assertThat(APRIL.rides()).hasSizeGreaterThan(MARCH.rides().size());
    assertThat(APRIL.rides().subList(0, MARCH.rides().size())).isEqualTo(MARCH.rides());
    assertThat(APRIL.riders().subList(0, MARCH.riders().size())).isEqualTo(MARCH.riders());
    assertThat(APRIL.bikes()).isEqualTo(MARCH.bikes());    // the purchase plans are the same
}
```

`MARCH` and `APRIL` are two datasets with a different "today." Records are compared by
all their fields, so the test sees both a shifted id and someone else's rider. With
`riders.size() - 1` from the previous section, it fails on the second line:

```
[ERROR]   VeloDataTest.longerPeriodOnlyAddsATail:29
```

After that, AssertJ prints both lists, thousands of lines. They're left out here. If
you tried it yourself, put the line back and build: `mvn -q compile`.

⚠️ It's easy to think the first line of the test isn't needed. Without it, the test
would be green even when the extension added nothing: an empty tail doesn't touch the
old rows either.

### What is allowed to change

In `hammerhall-data`, a test like this is called
[extendingThePeriodKeepsHistory](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/test/java/io/hammerhall/data/mov/site/SiteReleaseTest.java#L175-L222).
When it fails, the message says: "the history of the short run changed when the period
was extended."

But it doesn't compare every field. Next to the test is a list of the ones that are
allowed to change. For a payment, for example, those are its status and the refund
date: in March the payment was paid, and in April the money was returned. It's the
same row with the same id; its story just wasn't over on the day of the release.

`velo` has no such list, and here's why. The bike share closes at 23:00, and the
longest ride is 45 minutes. No ride crosses midnight, so none crosses "today" either.
If the dataset ever gets subscriptions that are canceled six months later, it will
need a list too.

### Build it and check

```bash
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz       6875 rows  content 4c81bfcb43fbed27…
ride.tsv.gz      266912 rows  content 4929ee6050aca570…
```

On the right is the beginning of the content checksum. Yours is the same: it doesn't
depend on the machine or on the day of the build.

### What an id doesn't promise

Ids hold as long as the dataset is being extended. Other edits change them:

* **A different rule means a different dataset.** Change the seed, how often people
  ride, or the fare, and the rows will be different. A dataset like that is released
  under a new version. In the next article, this will happen to us.
* **The start doesn't move.** We moved it one day earlier, to September 30, and
  257,959 rows out of 266,912 changed.
* **The past doesn't get additions.** There's nowhere to put a forgotten October ride:
  in its own day it would shift everyone, and in the tail its id would no longer
  follow time.

### What it costs

Until a day is complete, not one of its rides gets an id, which means the day is held
in memory. And two ids show how many rides there were between them. For an invented
bike share that's no secret, but a real one might not want to show such a thing.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The dataset was extended by a month, and id 5000 turned out to be a different ride.
   Why did nobody see an error?
2. The rides were numbered bike by bike. Whose ids will survive an extension, and
   whose won't?
3. Randomness doesn't depend on the order of calls. Why didn't that save the ids?
4. Why have a second sort key if the same dataset comes out today without it?
5. What breaks if you take "today" from `LocalDate.now()`? Name two things.
6. A rider was picked from the whole list, not from those who had already signed up.
   Which two mistakes appeared at once?
7. The bike share decides to add ten more bikes, dated last fall. What will happen to
   the ids of the delivery that's already in the plan?
8. When does an extension test need a list of fields that are allowed to change?

---

## What's next

The ids stay in place, but there are as many rides in January as in July.
[Article 7, "Realistic test data"](https://hammerhall.io/en/ledger/data/7-plausible-data)
will add winter, Saturdays, and a price that depends on the day.

## Sources

* [Java 25: List.sort](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/List.html#sort(java.util.Comparator)):
  the promise not to reorder equal elements;
* [Java 25: LocalDate](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/time/LocalDate.html):
  `datesUntil`, and a warning about `now()` in tests;
* [Java 25: Compact Source Files](https://docs.oracle.com/en/java/javase/25/language/compact-source-files-instance-main-methods.html):
  a program in a single file without a class;
* [hammerhall-data: Ids](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Ids.java):
  the rule for ids in `hammerhall-data`;
* [hammerhall-data: SiteReleaseTest](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/test/java/io/hammerhall/data/mov/site/SiteReleaseTest.java#L175-L222):
  the extension test and the list of fields that are allowed to change.

---

## The full example, with imports

This is the `velo` sandbox after Article 6: only the new and changed files; the rest
are from earlier articles. Replace `Bikes.java` and `BikesTest.java` completely.
`ExtendPeriod.java` from Part 1 isn't included here: you need it only once.

```java
// src/main/java/example/velo/time/Period.java
package example.velo.time;

import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;

/**
 * The dataset's time: from which day to which it speaks, and which day in it is "today". The dataset doesn't
 * know the real date: otherwise the same program would build different data tomorrow.
 *
 * @param from the first day
 * @param to   the last day: plans are known up to and including it, for example which bikes will be delivered
 * @param now  the dataset's "today": rides happened only on the days before it
 */
public record Period(LocalDate from, LocalDate to, LocalDate now) {
    /** The time of the velo release. */
    public static final Period VELO = new Period(
            LocalDate.of(2025, 10, 1), LocalDate.of(2027, 6, 30), LocalDate.of(2026, 12, 1));
    /** Olkhovsk time: a constant offset from UTC, with no daylight saving time. */
    public static final ZoneOffset ZONE = ZoneOffset.ofHours(3);

    public Period {
        if (!from.isBefore(now) || now.isAfter(to)) {
            throw new IllegalArgumentException("need from < now ≤ to: " + from + ", " + now + ", " + to);
        }
    }

    /** The past days in order: from {@code from} to {@code now}, {@code now} itself not included. */
    public List<LocalDate> pastDays() {
        return from.datesUntil(now).toList();
    }

    /** The same start, but another "today". */
    public Period withNow(LocalDate day) {
        return new Period(from, to, day);
    }
}
```

```java
// src/main/java/example/velo/gen/Ids.java
package example.velo.gen;

import java.util.Map;
import java.util.TreeMap;

/**
 * Hands out ids: each table has its own sequence, starting at 1. By itself it promises nothing. Ids don't
 * shift if they are handed out in time order: extend the dataset, and the new ids go to the tail.
 */
public final class Ids {
    private final Map<String, Long> next = new TreeMap<>();

    /** The table's next id: 1, 2, 3… */
    public long next(String table) {
        long id = next.getOrDefault(table, 1L);
        next.put(table, id + 1);
        return id;
    }

    /** How many ids the table has received so far. */
    public long issued(String table) {
        return next.getOrDefault(table, 1L) - 1;
    }
}
```

```java
// src/main/java/example/velo/gen/Bikes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** The bikes: kind and home station are random, but always the same for the same id. */
public final class Bikes {
    /** A delivery: on which day it arrived and how many bikes. */
    record Delivery(LocalDate day, int bikes) {
    }

    /** All deliveries in day order. The last is on its way: after the dataset's "today", but paid for. */
    static final List<Delivery> DELIVERIES = List.of(
            new Delivery(LocalDate.of(2025, 10, 1), 160),
            new Delivery(LocalDate.of(2026, 4, 1), 20),
            new Delivery(LocalDate.of(2027, 4, 1), 20));
    /** The share of electric bikes. */
    static final double ELECTRIC = 0.3;

    private Bikes() {
    }

    /** The bikes of all deliveries that arrive no later than the end of the period. */
    public static List<Bike> generate(Streams streams, Ids ids, List<Station> stations, Period period) {
        Streams.Stream stream = streams.stream("bike");
        List<Bike> out = new ArrayList<>();
        for (Delivery delivery : DELIVERIES) {
            if (delivery.day().isAfter(period.to())) break;
            for (int i = 0; i < delivery.bikes(); i++) {
                long id = ids.next("bike");
                SplitMix64 r = stream.at(id); // every id gets its own generator
                BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
                Station home = stations.get(r.between(0, stations.size() - 1));
                out.add(new Bike(id, kind, home.id(), delivery.day()));
            }
        }
        return out;
    }
}
```

```java
// src/main/java/example/velo/gen/Riders.java
package example.velo.gen;

import example.velo.model.Rider;
import example.velo.time.Period;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** Riders: they sign up day by day, and the id follows the order of signing up. */
public final class Riders {
    /** How many people signed up on opening day. */
    static final int FIRST_DAY = 500;
    /** How many come on each following day. */
    static final int PER_DAY = 15;

    private Riders() {
    }

    public static List<Rider> generate(Ids ids, Period period) {
        List<Rider> out = new ArrayList<>();
        for (LocalDate day : period.pastDays()) {
            int count = day.equals(period.from()) ? FIRST_DAY : PER_DAY;
            for (int i = 0; i < count; i++) {
                long id = ids.next("rider");
                out.add(new Rider(id, "Rider " + id, day)); // we'll make up names in Article 14
            }
        }
        return out;
    }
}
```

```java
// src/main/java/example/velo/gen/Rides.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.model.Rider;
import example.velo.model.Station;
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
    /** How many rides a day one bike makes, on average. */
    static final double PER_BIKE = 4;

    private final Streams.Stream stream;
    private final Ids ids;
    private final List<Station> stations;
    private final List<Bike> bikes;
    private final List<Rider> riders;
    /** Where the bike is now: the next ride starts where the last one ended. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders) {
        this.stream = streams.stream("ride");
        this.ids = ids;
        this.stations = stations;
        this.bikes = bikes;
        this.riders = riders;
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
        for (Ride d : drafts) out.add(withId(d, ids.next("ride")));
        return out;
    }

    /** One bike's day: waits for a rider, goes, waits again, and so on until closing time. */
    private List<Ride> bikeDay(Bike bike, LocalDate day, int known) {
        List<Ride> out = new ArrayList<>();
        SplitMix64 r = stream.at(bike.id(), day);
        Instant open = day.atTime(OPEN).toInstant(Period.ZONE);
        double pause = OPEN_SECONDS / PER_BIKE; // the average wait, seconds
        int at = (int) r.exponential(pause);
        while (at < OPEN_SECONDS) {
            int seconds = r.between(5 * 60, 45 * 60);
            long rider = riders.get(r.between(0, known - 1)).id();
            int from = place.get(bike.id());
            int to = stations.get(r.between(0, stations.size() - 1)).id();
            Instant start = open.plusSeconds(at);
            Instant end = start.plusSeconds(seconds);
            // the id is temporary: the ride gets its real one when the day is in order
            out.add(new Ride(1, bike.id(), rider, from, to, start, end, price(bike.kind(), seconds)));
            place.put(bike.id(), to);
            at += seconds + (int) r.exponential(pause);
        }
        return out;
    }

    /** 49 ₽ to start, then by the minute: 5 ₽ classic, 8 ₽ electric. Kopecks as an integer. */
    static long price(BikeKind kind, int seconds) {
        long perMinute = kind == BikeKind.ELECTRIC ? 800 : 500;
        return 4900 + perMinute * seconds / 60; // the fraction of a kopeck is dropped; rounding: Article 7
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }
}
```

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

/** The whole dataset in memory. Depends only on the arguments of {@link #generate}: no clock, no network. */
public record VeloData(List<Station> stations, List<Bike> bikes, List<Rider> riders, List<Ride> rides) {

    public static VeloData generate(long seed, Period period) {
        Streams streams = new Streams(seed);
        Ids ids = new Ids();
        List<Station> stations = StationSource.stations();
        List<Bike> bikes = Bikes.generate(streams, ids, stations, period);
        List<Rider> riders = Riders.generate(ids, period);
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders).generate(period);
        return new VeloData(stations, bikes, riders, rides);
    }
}
```

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;

/** Builds the dataset: {@code java -cp target/classes example.velo.Main FOLDER}. */
public final class Main {
    /** The starting number of the randomness. Change it, and a different dataset comes out. */
    public static final long SEED = 42;

    private Main() {
    }

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("usage: java -cp target/classes example.velo.Main FOLDER");
            System.exit(2);
        }
        Path out = Path.of(args[0]);
        VeloData data = VeloData.generate(SEED, Period.VELO);
        print(TsvGzWriter.write(out, VeloSchema.STATION, data.stations()));
        print(TsvGzWriter.write(out, VeloSchema.BIKE, data.bikes()));
        print(TsvGzWriter.write(out, VeloSchema.RIDER, data.riders()));
        print(TsvGzWriter.write(out, VeloSchema.RIDE, data.rides()));
    }

    private static void print(TsvGzWriter.Info i) {
        System.out.printf("%-15s %7d rows  content %.16s…%n", i.file(), i.rows(), i.sha256Tsv());
    }
}
```

```java
// src/test/java/example/velo/gen/BikesTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.Streams;
import example.velo.source.StationSource;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class BikesTest {
    private final List<Station> stations = StationSource.stations();

    private List<Bike> bikes(long seed, LocalDate to) {
        Period period = new Period(Period.VELO.from(), to, LocalDate.of(2026, 3, 1));
        return Bikes.generate(new Streams(seed), new Ids(), stations, period);
    }

    /** A new delivery arrived, and the first hundred and sixty didn't change. */
    @Test
    void newDeliveryDoesNotChangeTheOldBikes() {
        List<Bike> before = bikes(42, LocalDate.of(2026, 3, 31));
        List<Bike> after = bikes(42, LocalDate.of(2026, 4, 1));

        assertThat(before).hasSize(160);
        assertThat(after).hasSize(180);
        assertThat(after.subList(0, 160)).isEqualTo(before);
    }

    @Test
    void aboutThirtyPercentAreElectric() {
        long electric = bikes(42, LocalDate.of(2027, 6, 30)).stream()
                .filter(b -> b.kind() == BikeKind.ELECTRIC).count();

        assertThat(electric).isBetween(45L, 75L); // out of 200, about 60
    }

    @Test
    void otherSeedGivesOtherBikes() {
        LocalDate to = LocalDate.of(2026, 3, 31);

        assertThat(bikes(43, to)).isNotEqualTo(bikes(42, to));
    }
}
```

```java
// src/test/java/example/velo/gen/VeloDataTest.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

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

    /** A bike doesn't jump: it is taken next time from the place where it was returned. */
    @Test
    void bikeStartsWhereItStopped() {
        Map<Long, Integer> place = new HashMap<>();
        for (Bike b : MARCH.bikes()) place.put(b.id(), b.homeStation());
        for (Ride r : MARCH.rides()) {
            assertThat(r.fromStation()).isEqualTo(place.put(r.bikeId(), r.toStation()));
        }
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
