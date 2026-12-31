# One dataset in three sizes: green on small test data, broken on the full set

> "Make Your Own Database" · Article 9 · 25 min read
>
> **Who it's for.** A test is green on small data, and the same program fails
> on the full set. Or the full dataset takes a long time to build, and you need
> a smaller one for every edit. To follow along, you'll need JDK 25, Maven,
> and the `velo` sandbox after
> [Article 8](https://hammerhall.io/en/ledger/data/8-references-at-scale).
>
> **What's inside.** Three ways to cut a small dataset out of a big one, and
> what each of them breaks. One generator for three sizes. And the questions
> a small dataset gets wrong even though nothing in it is broken.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why a dataset needs several sizes

A camera hangs over a bike share rack. The picture shows a bike being taken, and in
the corner there's the time, down to the second. You're asked for a program that finds
the ride by that time. It's a short one: the rides go into a `Map`, with the start
time as the key:

```java
// fragment: start time → ride
Map<Instant, Ride> byStart = rides.stream().collect(Collectors.toMap(Ride::startedAt, ride -> ride));
```

It was tried on the small dataset, which has 1203 rides. The map was built, and the
test was green. On the full one, with 111,099 rides, the same line failed:

```
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2025-10-01T06:39:59Z …
```

On the very first day, at 06:39:59, two bikes were taken at once, and a map can hold a
key only once. The full dataset has 386 seconds like that, and the small one has none.
The bug was in the program from the start, and the small dataset kept quiet about it.

The bike share and the city of Olkhovsk are invented. There's no bike share in
`hammerhall-data`: it's an example for the article, and its full dataset builds in
seconds. But the banks dataset over there has 309 million rows, and
[two hours](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/bnk/dataset.properties#L17-L19)
are set aside for building it. You can't check every edit on something like that. You
need a small dataset for everyday work, and you need to know what it keeps quiet
about.

If you came for one answer, here it is. Don't cut a small dataset out of the big one.
Build it with the same program, and ask for fewer riders and rides. Check every edit
on it, and before a release, check on the full one.

The complete files are in "The full example" at the end. The `import` lines are there
too: the short snippets leave them out.

---

## Part 1. Why not cut

The full dataset is already there, and the first thing that comes to mind is to take a
hundredth of it. Let's try three ways. The numbers below were counted on the full
`velo` dataset.

### Every hundredth row

We take every hundredth rider and every hundredth ride. That gives 69 riders and 1111
rides, a good size. Now the reference check from Article 8: every ride has to have its
bike, its rider, and its stations. It finds 1101 errors.

The riders and the rides were picked separately. Only ten rides ended up next to their
own rider, one in a hundred. The rest refer to nothing.

### The first rows

Then let's keep all the riders and take the first thousand rides or so. The references
are intact. But now the dataset ends on the morning of October 6, 2025, while the full
one runs for fourteen months. Winter, summer, New Year's, and the tax change in
January are gone: everything that made the dataset realistic in
[Article 7](https://hammerhall.io/en/ledger/data/7-plausible-data).

### A rider with all their rides

The third way is more careful. We take every hundredth rider and all of their rides:
69 riders, 1130 rides, the references are intact, and all the months are there.

Something else broke. A bike starts a ride where it was returned the last time
([Article 7](https://hammerhall.io/en/ledger/data/7-plausible-data)). Between two of
the rides that are left, dozens of other people rode it, and we threw them out. Now a
bike is returned to one station, and its next ride starts at another. There are 871
jumps like that.

⚠️ A cut keeps the connection it was made along and tears the others. Take riders with
their rides, and you tear the bike's path. Take bikes, and you tear a rider's history.

Sometimes there's no other way: the data is someone else's, and you can't build it
again. That's how the airline dataset in `hammerhall-data` works. Here's what it says
about its small size
([`dataset.properties`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/dataset.properties#L13),
translated here from Russian): "≈ 1% of the bookings from full, with all their
tickets, flight segments, and boarding passes; reference tables and flights are kept
whole." The cut goes by booking and takes everything that belongs to it. That has a
price too: to cut out something small, the program first has to read the whole big
thing.

### A run at a smaller scale

But `velo` has a generator. You can ask it to make less from the very beginning. Let's
compare:

| way | rides | references | months | a bike's path |
|---|--:|---|---|---|
| every hundredth row | 1111 | 1101 broken | all | torn |
| the first rows | 1111 | intact | six days of October | intact |
| a rider with all their rides | 1130 | intact | all | torn |
| a smaller run of the generator | 1203 | intact | all | intact |

In the last row, every column is intact: it's the same program, and it follows the
same rules. There are just fewer rides.

🔑 A small dataset is a separate run at a smaller scale, not a cut from the full one.

---

## Part 2. One generator, three sizes

### The profile

A **profile** is the size a dataset is built in. There are three of them, and they
differ in one number, the **scale**: what share of the full dataset's riders and rides
to take.

```java
public enum Profile {
    SMALL(0.01), MEDIUM(0.10), FULL(1.0);

    private final double scale;
    …
}
```

Not everything gets smaller. Sixteen stations times one hundredth is zero stations,
and there would be nowhere to ride. So the stations and bikes are the same in all
three datasets, and only what arrives every day gets smaller.

`hammerhall-data` reasons the same way
([`Profile.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Profile.java#L6-L7)):
a profile is "a run of the generator at a scale… not a cut," and the reference tables
"are the same in all profiles."

### Fewer rides: a longer wait for a rider

The generator doesn't throw out finished rides. In it, a bike waits for a rider, goes,
and waits again (Article 7). For the number of rides to be a hundred times smaller,
the wait has to be a hundred times longer:

```java
this.perBike = PER_BIKE * profile.scale();                 // in the constructor, once
…
double pause = OPEN_SECONDS / (perBike * Season.share(day));
```

⚠️ It's easy to apply the scale twice: in the constructor, and again where a day is
computed. Each line looks right on its own, but instead of a hundredth you get a
ten-thousandth. The test `flowIsScaledOnce` watches for this. Once you've taken the
article's files (below, in "Build all three"), multiply by `profile.scale()` one more
time in the constructor and run `mvn verify`:

```
[ERROR]   ProfileTest.flowIsScaledOnce:29
Expecting actual:
  9
to be close to:
  1110
by less than 20% but difference was 99.1891891891892%.
```

Nine rides instead of a thousand or so. Put the line back.

### Fewer riders: a share of the total

On an ordinary day, 15 new riders sign up. Take a hundredth of them, and you get 0.15,
which rounds to zero. And so it goes every day:

| | day 1 | day 2 | day 3 | … | over 14 months |
|---|--:|--:|--:|--:|--:|
| came to the full dataset | 500 | 15 | 15 | … | 6875 |
| a hundredth, rounded each day | 5 | 0 | 0 | … | 5 |
| a hundredth of everyone who has come so far | 5 | 5 | 5 | … | 69 |

So it's counted differently: how many riders the full dataset has in all by this day,
what share of them ours should have, and how many are still missing.

```java
full += PER_DAY;                                           // by this day, in the full dataset
long total = Math.round(full * profile.scale());           // this many should be in ours
while (ids.issued("rider") < total) {                      // add the missing ones
    …
}
```

⚠️ Round the total, not each portion. It's the same story with tax on a receipt: the
sum of the rounded parts and the rounded sum are different numbers.

### Build all three

Take the files from "The full example" and put them into `velo` on top of the old
ones. The size is now the second word of the command:

```bash
mvn verify
java -cp target/classes example.velo.Main out-small small
java -cp target/classes example.velo.Main out-full full
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz         69 rows  content 1c64dd1178bf692c…
ride.tsv.gz        1203 rows  content d2daf1e563ec4bad…
references checked 5012, ids took 824 bytes
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz       6875 rows  content 4c81bfcb43fbed27…
ride.tsv.gz      111099 rows  content dfa4e58f12e5079b…
references checked 444596, ids took 17960 bytes
```

Look at the first two lines. The content checksum
([Article 5](https://hammerhall.io/en/ledger/data/5-content-not-bytes)) is the same
for the stations and the bikes: these are the very same tables. And the full dataset
is the one from Article 8: the profiles didn't shift anything in it.

All three side by side:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| stations and bikes | 16 and 200 | 16 and 200 | 16 and 200 |
| riders | 69 | 688 | 6875 |
| rides | 1203 | 11,809 | 111,099 |
| folder on disk | 44 KB | 252 KB | 2.2 MB |
| the whole build, seconds | 0.3 | 0.5 | 1.0 |

The times were taken on two processors, Java 25, with a 512 MB heap: the
median of seven runs, and yours will be different. For `velo` it's a matter of
seconds, while the banks dataset gets two hours for the same thing. If you
don't name a size, `Main` will build `small`: there's no harm in starting the
fast one by accident.

---

## Part 3. What the small one keeps quiet about

### Two bikes in one second

Back to the camera. Save this program next to `pom.xml`. It counts seconds like that,
and then builds the map from the beginning of the article:

```java
// SameSecond.java — usage: SameSecond.java small|medium|full
import example.velo.gen.Profile;
import example.velo.gen.VeloData;
import example.velo.model.Ride;
import example.velo.time.Period;

void main(String[] args) {
    List<Ride> rides = VeloData.generate(42, Period.VELO, Profile.parse(args[0])).rides();
    Map<Instant, List<Ride>> bySecond = rides.stream().collect(Collectors.groupingBy(Ride::startedAt));
    long shared = bySecond.values().stream().filter(same -> same.size() > 1).count();
    IO.println("rides " + rides.size() + ", seconds with two or more bikes: " + shared);

    Map<Instant, Ride> byStart = rides.stream().collect(Collectors.toMap(Ride::startedAt, ride -> ride));
    IO.println("the map was built: " + byStart.size());
}
```

```bash
java -cp target/classes SameSecond.java small
java -cp target/classes SameSecond.java medium
java -cp target/classes SameSecond.java full
```

```
rides 1203, seconds with two or more bikes: 0
the map was built: 1203
rides 11809, seconds with two or more bikes: 4
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2026-04-24T13:46:43Z …
rides 111099, seconds with two or more bikes: 386
Exception in thread "main" java.lang.IllegalStateException: Duplicate key 2025-10-01T06:39:59Z …
```

The error messages are shortened here. `medium` has about nine times fewer rides, but
almost a hundred times fewer coincidences. That's because a coincidence takes two
rides at once. Each of them became ten times rarer, and the two of them meeting, a
hundred times:

```
full      386
medium    386 / (10 × 10)     ≈ 3.9      in fact 4
small     386 / (100 × 100)   ≈ 0.04     in fact 0
```

It isn't a quirk of the number 42. We built two hundred small datasets with different
seeds, the starting numbers of the generator, and 187 of them don't have a single
second like that.

⚠️ Rare things are the first to disappear from a small dataset. That's how you lose
everything that takes two rows coming together: two riders at one rack, two events at
the same instant, two identical names.

Fixing the program doesn't take long: each second in the map should have a list of
rides. There's a map like that right above, `bySecond`. But the only place you could
find out that the program was broken was the big dataset.

### Numbers from the small dataset

The other problem is quieter. Ask the three datasets in which month people ride the
most, and what a ride costs in January on average:

| | `small` | `medium` | `full` |
|---|--:|--:|--:|
| rides in June 2026 | 215 | 1886 | 17,037 |
| rides in July 2026 | 169 | 1824 | 17,775 |
| the busiest month | June | June | July |
| rides in January | 7 | 100 | 902 |
| average price in January, ₽ | 266.98 | 254.46 | 238.20 |

The small dataset is wrong about both the month and the price, and `medium` agrees
with it about the month. And nothing is broken. An average over seven rides depends on
each one of them: one long ride turns up, and the answer is different.

Some questions you can't ask the small dataset at all. It has just as many bikes, but
a hundred times fewer rides. That's six rides per bike in fourteen months; in the full
one, it's 555.

So the question for a small dataset is "does it work?" Leave the question "how many?"
to the full one.

### Give the test a tolerance

A size test has to be written with some slack too:

```java
assertThat(SMALL.rides().size()).isCloseTo(FULL.rides().size() / 100, withinPercentage(20));
assertThat(MEDIUM.rides().size()).isCloseTo(FULL.rides().size() / 10, withinPercentage(10));
```

`small` has 1203 rides, and an exact hundredth would be 1110. One reason is ordinary:
the fewer the rows, the more their number swings by chance. There's a second one.
While a bike is out on a ride, no other rider can have it. In the full dataset that
takes up a noticeable part of the day, and in the small one a bike is almost always
free. So the small one has slightly more than a hundredth of the rides: over twenty
different seeds, it came out 7% more on average.

The same thing was noticed in `hammerhall-data`, in the game dataset. The tolerances
there
([`Corridors.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/gam/src/main/java/io/hammerhall/data/gam/play/Corridors.java#L18-L21))
are "twice as wide in profiles smaller than `full`." And whatever depends on how many
players are around, such as the wait for an opponent, is only printed for them. With a
hundred times fewer people, the wait for an opponent is longer, and that's a different
game.

### Which one to build when

| size | when | what it shows |
|---|---|---|
| `small` | on every edit, in the tests | the program works, the references are intact, the numbers repeat |
| `medium` | when you try out queries on your laptop | the first rare cases |
| `full` | before a release, whole | everything else: rare cases, memory, time, file sizes |

The release check in `hammerhall-data` is built the same way
([`data.yml`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/.github/workflows/data.yml#L1-L2)):
"small twice on Ubuntu and on Windows… full on Ubuntu, with time and memory measured."
The cheap one is run four times, the expensive one once.

### What it costs

* **The datasets are different, not nested.** Not a single ride from `small` is in the
  full one. If you found a mistake in ride 500 of the full dataset, that id in the
  small one is someone else's ride.
* **You still have to do the full run.** The small one doesn't replace it; it keeps
  you from starting a full run over a typo.
* **Every size has to be checked.** The three datasets have different content
  checksums, and you'll have to store all of them.
  [Article 13](https://hammerhall.io/en/ledger/data/13-check-after-download) covers
  where they're kept.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. A program looks up a ride by its start time. Why does it work on `small` and fail
   on `full`?
2. We took every hundredth rider and every hundredth ride. Why did almost all the
   references turn out broken?
3. What will break if you take every hundredth bike and all of its rides?
4. Why don't the stations get smaller along with the rides?
5. You need one hundredth of fifteen riders a day. Why can't you round every day, and
   what do you do instead?
6. In the full dataset, some case that takes two rows coming together turned up 50
   times. How many times would you expect it in `medium`?
7. The small dataset says people ride the most in June. Why can't you trust it, even
   though there are no mistakes in it?

---

## What's next

[Article 10, "Dirty data on purpose"](https://hammerhall.io/en/ledger/data/10-planted-dirt):
our datasets are still too clean. Even a query with a mistake in it gives the right
answer on them.

## Sources

* [Java 25: Collectors](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/stream/Collectors.html):
  when `toMap` throws an exception, and how `groupingBy` differs from it;
* [hammerhall-data: Profile](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/gen/Profile.java):
  the whole class on one screen;
* [PostgreSQL: pg_dump](https://www.postgresql.org/docs/current/app-pgdump.html): the
  Notes section, on why a dump of only some of the tables may not load back.

---

## The full example, with imports

This is the `velo` sandbox after Article 9. There are two new files: `Profile` and the
test for it. Replace the other four completely; everything else stays as it was after
Article 8. `SameSecond.java` isn't included here: it lives next to the project, not in
it.

Three sizes:

```java
// src/main/java/example/velo/gen/Profile.java
package example.velo.gen;

import java.util.Locale;

/**
 * A profile is the same run at another scale, not a cut from the full dataset. Reference tables (stations,
 * bikes) are the same in all profiles; riders and rides per day are {@link #scale()} of the full ones.
 */
public enum Profile {
    SMALL(0.01), MEDIUM(0.10), FULL(1.0);

    private final double scale;

    Profile(double scale) {
        this.scale = scale;
    }

    /** The share of the "live" flow of {@code FULL}. */
    public double scale() {
        return scale;
    }

    /** The name on the command line: {@code small}, {@code medium}, {@code full}. */
    public String code() {
        return name().toLowerCase(Locale.ROOT); // ROOT: in a Turkish locale "I" won't become "ı"
    }

    public static Profile parse(String code) {
        for (Profile p : values()) if (p.code().equals(code)) return p;
        throw new IllegalArgumentException("profile: small | medium | full, not " + code);
    }
}
```

The riders, as a share of the total:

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

    /** The riders of all past days. */
    public static List<Rider> generate(Ids ids, Period period, Profile profile) {
        List<Rider> out = new ArrayList<>();
        long full = FIRST_DAY - PER_DAY; // how many riders the full profile has by this day
        for (LocalDate day : period.pastDays()) {
            full += PER_DAY;
            // the share is taken of the total, not of the day: 1% of fifteen people a day would round to zero
            long total = Math.round(full * profile.scale());
            while (ids.issued("rider") < total) {
                long id = ids.next("rider");
                out.add(new Rider(id, "Rider " + id, day)); // we'll make up names in Article 14
            }
        }
        return out;
    }
}
```

The rides, with the share in the pause between riders:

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
    /** Where the bike is now: the next ride starts where the last one ended. */
    private final Map<Long, Integer> place = new HashMap<>();

    public Rides(Streams streams, Ids ids, List<Station> stations, List<Bike> bikes, List<Rider> riders,
                 Profile profile) {
        this.perBike = PER_BIKE * profile.scale();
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
    static long price(BikeKind kind, int seconds, LocalDate day) {
        long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);
        long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);
        return Vat.gross(net, day);
    }

    private static Ride withId(Ride r, long id) {
        return new Ride(id, r.bikeId(), r.riderId(), r.fromStation(), r.toStation(),
                r.startedAt(), r.endedAt(), r.priceKop());
    }
}
```

The whole dataset; without a size, the full one is built, as before:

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
        List<Ride> rides = new Rides(streams, ids, stations, bikes, riders, profile).generate(period);
        return new VeloData(stations, bikes, riders, rides);
    }
}
```

The size is the second word of the command:

```java
// src/main/java/example/velo/Main.java
package example.velo;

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

The test:

```java
// src/test/java/example/velo/gen/ProfileTest.java
package example.velo.gen;

import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.withinPercentage;

class ProfileTest {
    private static final VeloData SMALL = VeloData.generate(42, Period.VELO, Profile.SMALL);
    private static final VeloData MEDIUM = VeloData.generate(42, Period.VELO, Profile.MEDIUM);
    private static final VeloData FULL = VeloData.generate(42, Period.VELO, Profile.FULL);

    @Test
    void referenceTablesAreTheSame() {
        assertThat(SMALL.stations()).isEqualTo(FULL.stations());
        assertThat(SMALL.bikes()).isEqualTo(FULL.bikes());
    }

    /** The scale is applied once: twice, and a hundredth would turn into a ten-thousandth. */
    @Test
    void flowIsScaledOnce() {
        assertThat(SMALL.riders()).hasSize(Math.round(FULL.riders().size() * 0.01f));
        assertThat(SMALL.rides().size()).isCloseTo(FULL.rides().size() / 100, withinPercentage(20));
        assertThat(MEDIUM.rides().size()).isCloseTo(FULL.rides().size() / 10, withinPercentage(10));
    }

    /** The small one is not a cut: its rides are not in the full dataset, it is another run. */
    @Test
    void smallIsNotAPartOfFull() {
        assertThat(FULL.rides()).doesNotContain(SMALL.rides().getFirst());
    }

    /** Two bikes taken in the same second: never in the small dataset, hundreds of times in the full one. */
    @Test
    void rareCaseLivesOnlyInFull() {
        assertThat(sameSecond(SMALL.rides())).isZero();
        assertThat(sameSecond(FULL.rides())).isGreaterThan(100);
    }

    private static int sameSecond(List<Ride> rides) {
        int n = 0;
        for (int i = 1; i < rides.size(); i++) {
            Ride a = rides.get(i - 1), b = rides.get(i);
            if (a.startedAt().equals(b.startedAt()) && a.bikeId() != b.bikeId()) n++;
        }
        return n;
    }

    @Test
    void unknownProfileIsRefused() {
        assertThat(Profile.parse("medium")).isEqualTo(Profile.MEDIUM);
        assertThatThrownBy(() -> Profile.parse("tiny"))
                .hasMessage("profile: small | medium | full, not tiny");
    }
}
```
