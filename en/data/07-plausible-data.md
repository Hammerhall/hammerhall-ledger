# Realistic test data: seasons, weekdays, and prices

> "Make Your Own Database" · Article 7 · 30 min read
>
> **Who it's for.** You built a dataset, and the reports on it are flat: every
> month looks like the one before. To follow along, you'll need JDK 25, Maven,
> and the `velo` sandbox after
> [Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids).
>
> **What's inside.** How to write down a season in nineteen numbers. Why you
> can't just throw away the extra rides. How the price depends on the day of
> the ride, and which questions the dataset still won't answer.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why data needs a winter

The person who asks for the bike share report had a question: "In which month do we
need the bikes least? We'll send them in for repairs." A query on the dataset from
Article 6 gave 18,002 rides in January and 20,280 in July. So there's never a good
time for repairs: in January, Olkhovsk rides as if it were July.

The query is right. The randomness repeats, and the ids stay put. But the dataset has
no winter, because nobody put one there.

There's something worse. Mix up the months in the query, and you won't notice: all the
rows of the report look nearly the same. Flat data doesn't argue, even with a wrong
query.

🔑 What makes data realistic is shares and rules, not chance. Chance decides who will
ride and at what minute. How many rides there will be and what they cost is up to you,
and you write it down in numbers.

If you came for one answer, here it is. Write down how much quieter a quiet day is
than the busiest one. Compute the price by the rule of the day when the ride took
place. Then look at the totals by month and pin them down with a test.

The example is the bike share of an invented city, Olkhovsk. There's no bike share in
`hammerhall-data`: it's an example for the article. We made up the shares and the
fares below as well. The complete files are in "The full example" at the end. The
`import` lines are there too: the short snippets leave them out.

---

## Part 1. How many rides: the season

### A share of the busiest day

A **share** is a number from 0 to 1: how big this day is compared with the busiest
one. A **season** is a table of such shares laid out over the calendar. We have two of
them, by month and by weekday:

```java
private static final double[] MONTH = {                    // January…December: the peak is June and July
        0.05, 0.05, 0.15, 0.45, 0.80, 1.00, 1.00, 0.95, 0.75, 0.40, 0.10, 0.05};

private static final double[] WEEKDAY = {0.80, 0.80, 0.80, 0.85, 0.90, 1.00, 0.95};    // from Monday
…
public static double share(LocalDate day) {
    DayOfWeek dow = isHoliday(day) ? DayOfWeek.SUNDAY : day.getDayOfWeek();
    return MONTH[day.getMonthValue() - 1] * WEEKDAY[dow.getValue() - 1];    // arrays start at zero
}
```

The shares are multiplied. A Saturday in June is 1.00 × 1.00, the busiest day. A
Wednesday in January is 0.05 × 0.80, which is 0.04: twenty-five times quieter. The
`isHoliday` method treats a holiday as a Sunday. Its list of holidays is simplified.

Twelve months and seven weekdays make 19 numbers. A table of "every month by every
weekday" would take 84. We pay for being brief with an assumption: a Saturday beats a
Monday by as much in winter as in summer. If that's not true in your business, go for
the big table.

### Why not throw away the extra rides

The simplest thing is to take the finished file and keep every twentieth ride in
January. The number will come out right: 900. Let's see what happened to the bikes.
The dataset from Article 6 is in your `out` folder; on Windows, run the commands in
Git Bash:

```bash
gzip -dc out/ride.tsv.gz | awk -F'\t' '
  NR == 1 || (substr($6, 1, 7) == "2026-01" && $1 % 20) { next }
  substr($6, 1, 7) == "2026-01" { n++; if (place[$2] != $4) jumps++ }
  { place[$2] = $5 }
  END { print jumps " of " n }'
```

```
796 of 900
```

`awk` reads the table row by row, and `$2` is the second column. The program remembers
where each bike was left (`$5`) and compares that with where it was taken next (`$4`).

In 796 rides out of 900, the bike was taken somewhere other than where it had been
left. It was returned to one station and set off from another. We threw away the rides
in between. A dataset like that lies in any report about stations.

So the season has to step in earlier, before there is a ride.

### The season changes the wait

A bike's day in `Rides` is a chain: it waits for a rider, goes, and waits again. The
share changes the wait:

```java
double pause = OPEN_SECONDS / (PER_BIKE * Season.share(day));    // the average wait for a rider, seconds
int at = (int) r.exponential(pause);                             // how soon the first one came
while (at < OPEN_SECONDS) {                                      // while the bike share is open
    int seconds = r.between(5 * 60, 45 * 60);                    // rides for 5 to 45 minutes
    …
    at += seconds + (int) r.exponential(pause);                  // got there and waits again
}
```

`exponential` gives a random wait with the average you ask for: usually short, once in
a while long.

The bike share is open 17 hours a day, and on a busy day four riders come to each bike
(`PER_BIKE`). So the average wait for one is 4 hours 15 minutes. On a January
Wednesday the share is 0.04, and the wait grows 25 times, to 106 hours. The working
day will be over long before that. That's why, on six out of seven days like this, the
bike won't move at all.

And the chain is still whole. However long the bike waits, its next ride will start
where the last one ended.

### Look at the months

Take the files from "The full example" and put them into `velo` on top of the old
ones. One column in the schema description has changed, so first rewrite the schema
file with the command from
[Article 3](https://hammerhall.io/en/ledger/data/3-one-schema). Part 2 will tell you
which column it is.

```bash
mvn compile
java -cp target/classes example.velo.schema.Ddl
mvn verify
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz       6875 rows  content 4c81bfcb43fbed27…
ride.tsv.gz      111099 rows  content dfa4e58f12e5079b…
```

This is the output of the last command. There are now 111,099 rides instead of
266,912. The other three tables are the same to the last character: the season doesn't
touch them, and the bikes have a stream of randomness of their own (Article 4). Now
count the rides and the average price by month:

```bash
gzip -dc out/ride.tsv.gz | LC_ALL=C awk -F'\t' '
  NR > 1 { m = substr($6, 1, 7); n[m]++; sum[m] += $8 }
  END { for (m in n) printf "%s %6d %.2f\n", m, n[m], sum[m] / n[m] }' | sort
```

```
2025-10   6616 231.19
2025-11   1583 231.18
2025-12    852 232.33
2026-01    902 238.20
2026-02    840 237.53
2026-03   2475 233.93
2026-04   8148 237.77
2026-05  15019 236.40
2026-06  17037 236.08
2026-07  17775 237.31
2026-08  17273 236.61
2026-09  13149 238.37
2026-10   7521 237.88
2026-11   1909 237.88
```

Look at the middle column. The question about repairs has an answer now: December to
February. And a query that mixed up the months will give itself away at first glance.

⚠️ The month here comes from a time in UTC, and we got away with it. The bike share is
open from 6:00 to 23:00, which is 3:00 to 20:00 in UTC, and the day comes out the
same. If it were open around the clock, a ride at one in the morning on July 1 would
land in June. In that case, convert the time to local time first.

### Why not exactly twenty times

The shares of July and January differ by a factor of 20. July has 19.7 times as many
rides, so everything seems to match. But there are 180 bikes in summer and 160 in
winter. Let's count per bike per day:

| month | expected, 4 × average share | came out |
|---|--:|--:|
| January 2026 | 0.18 | 0.18 |
| July 2026 | 3.48 | 3.19 |

Winter matched, and summer fell short. While a bike is out on a ride, it isn't waiting
for a new rider. In winter you don't notice those 25 minutes, but in summer they eat
up about 8% of the demand. It isn't a bug, and a real bike share works the same way:
nobody can take a bike that's already taken.

So a share is an input, not a promise. What came out of it is measured on the finished
dataset. The test for this has a **range**, two bounds instead of an exact number:

```java
assertThat(july).isBetween(january * 15, january * 25);
```

The seed is fixed, so we could have compared with 17,775. But a test like that would
go red after any edit and tell you only that "something is different." The range says
what matters to us: people ride a lot more in summer.

Remove the `Season.share(day)` factor from `pause`, and it goes red:

```
[ERROR]   RidesTest.summerIsBusierThanWinter:42
Expecting actual:
  20280L
to be between:
  [270030L, 450050L]
```

### Someone else's table is about someone else's business

`hammerhall-data` has an invented online movie theater, and its season works the same
way: the month is multiplied by the weekday. Here are
[its months](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/main/java/io/hammerhall/data/mov/site/SiteRules.java#L62-L63)
(the comment there is in Russian; here it's translated):

```java
/** The month: winter is higher, July is a slump. */
static final double[] MONTH = {1.12, 1.06, 1.02, 0.97, 0.92, 0.92, 0.80, 0.90, 0.96, 1.00, 1.04, 1.08};
```

The numbers hover around one: they multiply an ordinary day, they aren't shares of the
busiest one. But the main thing is the shape, and it's the other way around. In summer
people watch fewer movies and ride bikes more. Copy this table as it is, and the bike
share's best month will be January.

The technique works for everyone, but every business has numbers of its own. Ours are
made up. If a dataset is about a real business, the shares come from published
reports. New York City's Department of Transportation, for example, published the city
bike share's average rides per day, month by month. The link is in the sources.
Wherever you got a number, write that down next to it.

---

## Part 2. What a ride costs: the rule of the day

### The price follows from the ride

You could take a random number from 100 to 500 ₽ (rubles), and the average price would
look about right. But the very first query, "how much is a minute," would show
nonsense: ten minutes cost more than forty.

So a price isn't picked, it's computed. Starting a ride costs 49 ₽, and a minute costs
5 ₽ on a classic bike and 8 ₽ on an electric one. On top of that comes VAT, a tax that
the seller adds to the price and hands over to the state:

```java
static long price(BikeKind kind, int seconds, LocalDate day) {
    long perMinute = Money.ofRub(kind == BikeKind.ELECTRIC ? 8 : 5);      // rubles to kopecks
    long net = Money.ofRub(49) + Money.mulDiv(perMinute, seconds, 60);    // without tax
    return Vat.gross(net, day);                                           // with that day's tax
}
```

Money here is a whole number of kopecks, hundredths of a ruble, in a `long`. Why it
isn't a `double` is covered in the article
["Money in code"](https://hammerhall.io/en/ledger/articles/14-money-in-code) from the
series "From a System to the Business."

### December 31 and January 1

The standard VAT rate in Russia has been 22% since January 1, 2026; before that it was
20%. Our dataset starts in October 2025, and the boundary runs right through it:

```java
public static int ratePct(LocalDate day) {
    return day.isBefore(RATE_22_FROM) ? 20 : 22;           // RATE_22_FROM is January 1, 2026
}
```

One and the same ride, ten minutes on a classic bike:

| day | without tax | rate | price |
|---|--:|--:|--:|
| December 31, 2025 | 99.00 ₽ | 20% | 118.80 ₽ |
| January 1, 2026 | 99.00 ₽ | 22% | 120.78 ₽ |

⚠️ The rate goes by the day of the ride. Write a single number in the code, today's
22%, and everything will build. But 9051 rides from 2025 will get more expensive after
the fact: instead of 2,093,427.36 ₽, the bike share will have earned 2,128,323.68 ₽.
Last year's report, which matched yesterday, won't match today.

The rule goes beyond tax. A fare, a discount, a fee: anything that changes
over time has to be looked up by the date of the event, not the date of the
build.

### Can you see the rate in the average price

Go back to the totals by month. In December the average price is 232.33 ₽, and in
January it's 238.20 ₽, a difference of 5.87 ₽. Tax explains 3.87 ₽ of it: that's what
two extra percent of the price without tax add to 232.33. The rest is chance. Winter
has fewer than a thousand rides a month, and ten long ones are enough to shift the
average.

So you can't check the rate by the average price. What holds it is a test with exact
kopecks, based on the table above. A range is good for randomness, and a rule is
checked exactly.

### Round in one place

A minute costs 500 kopecks, and a second costs 8 and a third. Kopecks can't be
divided into parts, so you have to round. In Article 6 we didn't: dividing
a `long` by a `long` in Java drops the remainder. Now division with rounding
lives in a single method:

```java
public static long mulDiv(long a, long num, long den) {
    …
    long p = Math.multiplyExact(a, num);                   // multiply first; if it doesn't fit, an exception
    long q = p / den;                                      // the whole part
    long r = Math.abs(p % den);                            // the remainder
    if (r >= den - r) q += Long.signum(p);                 // half or more: one more kopeck
    return q;
}
```

We recomputed the whole dataset, dropping the remainder in both the price and
the tax. The price came out different for 72,368 rides out of 111,099, and the
whole difference is 920.28 ₽ out of 26,279,305.35 ₽. It's pocket change. But
a report that gets compared with the receipts won't match in two rows out of
three.

A half goes away from zero: 2.5 becomes 3, and −2.5 becomes −3. According to the
documentation, exact decimal numbers in Postgres, the `numeric` type, are rounded the
same way. So a query that recomputes the price will get the same kopecks.

### One line of the schema

The file used to have a `price_kop` column with kopecks, 15766 for the first ride. The
person who asks for the report would rather have rubles: `157.66`. In the schema
description, that's one line:

```java
Column.of("price", MONEY, "Price with VAT, rubles", Ride::priceKop)
```

`MONEY` is a new column type: kopecks in the program, rubles with two decimals in the
file, `numeric(12,2)` in the database. Along with that line, the file's header, its
values, and the `CREATE TABLE` all changed.

If you forget to update `schema/velo.sql`, `DdlTest` will go red and tell you the
command. That's why Article 3 asked you to keep the schema in one place.

```
org.opentest4j.AssertionFailedError:
[update it: java -cp target/classes example.velo.schema.Ddl]
```

---

## Part 3. Where realism ends

### Ask about something nobody put in

The person who asks for the report is happy and has another question: "At what time do
we have the most rides? We'll put an extra person downtown." Count the rides by hour.
The time in the file is UTC, so add three:

```bash
gzip -dc out/ride.tsv.gz | awk -F'\t' '
  NR > 1 { n[substr($6, 12, 2) + 3]++ }
  END { for (h in n) print h, n[h] }' | sort -n
```

```
6 6647
7 6617
8 6474
9 6540
…
21 6524
22 6558
```

It's flat, like the months in Article 6. There's no morning peak and no evening one:
we never told the generator anything about hours. We also never told it that downtown
is busier than the outskirts, or that one rider goes out every day and another once a
year.

There's a quieter limit too. The generator picks a rider and doesn't ask whether
they're free. So 278 times in fourteen months, one person is riding two bikes at once.
That's not a bug: in real life, people do take two bikes on one account. But you can't
use a dataset like this to count how many people are on the road right now.

### Start with the questions

You can't write a whole city into a generator, and you don't need to. Start with the
questions the dataset will be asked, and decide for each one which pattern is behind
it:

| question | what has to be in the data | in `velo` |
|---|---|---|
| when to repair the bikes | shares of the months | yes |
| on which day to bring in more people | shares of the weekdays | yes |
| how much of the price is tax | the rate by the day of the ride | yes |
| at what time to move bikes downtown | shares of the hours and stations | no |
| who has stopped riding | frequent and rare riders | no |

If you need hours, there will be a third array, this time with 24 numbers. The
movie theater from `hammerhall-data` has one, and people there watch in the
evening, from 19:00 to midnight.

Every pattern costs something. You have to get its numbers from somewhere and then
hold them with a test, or the next edit will wipe them out. So don't add more than you
need, and say in the dataset's description what it doesn't have.

🔴 The more realistic a dataset is, the easier it is to forget that it's invented. It
says nothing about a real city. A chart with a beautiful summer peak proves only that
we wrote a one for June and July into `MONTH`. Data like this is for testing queries
and programs; decisions about a real bike share are made on real rides.

### The rule changed, so the dataset changed

The season rewrote all the rides, and id 5000 is a different one now. We warned you
about this in Article 6: ids hold as long as the dataset is being extended, and
changing a rule makes a new dataset. It's released under a new version, and the old
references lead to the old release.

But you can still extend it as before. A day's share depends on the date and on
nothing else: not on the last day of the dataset, not on the number of rides. The test
`longerPeriodOnlyAddsATail` from the last article is green.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. What's wrong with a dataset where all the months are the same, if the query is
   right? And if the query is wrong?
2. Monday's share is 0.80, and April's is 0.45. What's the share of a Monday in April,
   and how many times quieter is it than the busiest day?
3. Why can't you take the finished file and throw away 19 January rides out of 20?
4. The shares of July and January differ by a factor of 20, but the rides per bike
   differ by less. Where did the rest go?
5. When does a test hold a range, and when an exact number? Give an example of each
   from the article.
6. The tax rate was written as a single number. What will happen to last year's
   report?
7. Why was division with rounding moved into a single method?
8. Which question will `velo` answer with a flat line? What do you have to add to get
   an answer?

---

## What's next

Every ride has a bike, a rider, and two stations. Who will check that all of them
exist when there are hundreds of millions of rides instead of a hundred thousand?
That's
[Article 8, "References across hundreds of millions of rows"](https://hammerhall.io/en/ledger/data/8-references-at-scale).

## Sources

* [Citi Bike: average rides per day by month](https://www.nyc.gov/html/dot/downloads/pdf/citi-bike-daily-trip-averages-by-month.pdf):
  what the season of a real bike share looks like, 2013–2016;
* [A letter from the Russian tax service on the move to 22% VAT](https://www.consultant.ru/document/cons_doc_LAW_523620/):
  which rate applies to which sales;
* [PostgreSQL: Numeric Types](https://www.postgresql.org/docs/current/datatype-numeric.html):
  `numeric` for money and the rule for rounding a half;
* [hammerhall-data: SiteRules](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/mov/src/main/java/io/hammerhall/data/mov/site/SiteRules.java#L50-L89):
  the months, weekdays, and hours of the invented movie theater.

---

## The full example, with imports

This is the `velo` sandbox after Article 7: only the new and changed files; the rest
are from earlier articles. The file `schema/velo.sql` isn't shown here: the `Ddl`
program writes it, and the command is in Part 1.

```java
// src/main/java/example/velo/gen/Season.java
package example.velo.gen;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.MonthDay;
import java.util.Set;

/**
 * The seasons of the bike share: a day's share of the peak, "month × weekday". In winter the bikes hardly
 * move, in summer they are all taken; on Saturday people ride more than on Monday. A holiday is a Sunday.
 *
 * <p>The list of holidays is simplified: the same dates every year. Moved days off (the government sets
 * them every year) are left out on purpose: two or three wrong days a year can't be seen in the number of
 * rides, and the calendar of moved days is a big topic of its own.
 */
public final class Season {
    private Season() {
    }

    /** The month's share, January…December: the peak is June and July. */
    private static final double[] MONTH = {
            0.05, 0.05, 0.15, 0.45, 0.80, 1.00, 1.00, 0.95, 0.75, 0.40, 0.10, 0.05};

    /** The weekday's share, Monday…Sunday: the peak is Saturday. */
    private static final double[] WEEKDAY = {0.80, 0.80, 0.80, 0.85, 0.90, 1.00, 0.95};

    /** Holidays, a simplified list without the year: the dates don't change. */
    private static final Set<MonthDay> HOLIDAYS = Set.of(
            MonthDay.of(1, 1), MonthDay.of(1, 2), MonthDay.of(1, 3), MonthDay.of(1, 4),
            MonthDay.of(1, 5), MonthDay.of(1, 6), MonthDay.of(1, 7), MonthDay.of(1, 8),
            MonthDay.of(2, 23), MonthDay.of(3, 8), MonthDay.of(5, 1), MonthDay.of(5, 9),
            MonthDay.of(6, 12), MonthDay.of(11, 4));

    public static boolean isHoliday(LocalDate day) {
        return HOLIDAYS.contains(MonthDay.from(day));
    }

    /** The day's share of the peak (a Saturday in June), from 0 to 1. */
    public static double share(LocalDate day) {
        DayOfWeek dow = isHoliday(day) ? DayOfWeek.SUNDAY : day.getDayOfWeek();
        // getValue(): Monday is 1, Sunday is 7; arrays start at zero
        return MONTH[day.getMonthValue() - 1] * WEEKDAY[dow.getValue() - 1];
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
        // the average wait, seconds: on a quiet day there are fewer riders, so the wait is longer
        double pause = OPEN_SECONDS / (PER_BIKE * Season.share(day));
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

```java
// src/main/java/example/velo/money/Money.java
package example.velo.money;

/**
 * Money is kopecks in a {@code long}: exact, with no {@code double} and no fractions. Rubles with kopecks
 * appear only when writing to a file: {@link #format(long)}. Division: {@link #mulDiv}, half away from zero.
 */
public final class Money {
    private Money() {
    }

    /** Whole rubles → kopecks: {@code ofRub(49)} = 4900. */
    public static long ofRub(long rub) {
        return Math.multiplyExact(rub, 100); // overflow is an exception, not silent garbage
    }

    /**
     * {@code a × num / den}, rounded to an integer: half away from zero (2.5 → 3; −2.5 → −3), as at a till.
     * We divide once, at the very end, so no kopecks are lost on the steps in between.
     */
    public static long mulDiv(long a, long num, long den) {
        if (den <= 0) throw new IllegalArgumentException("divisor must be > 0: " + den);
        long p = Math.multiplyExact(a, num); // the whole product, no rounding
        long q = p / den;                    // the whole part, truncated toward zero
        long r = Math.abs(p % den);          // the remainder without a sign: 0 ≤ r < den
        // r ≥ den − r is the same as "2r ≥ den", but doesn't overflow when den is large
        if (r >= den - r) q += Long.signum(p);
        return q;
    }

    /** Kopecks → a string for TSV: 4900 → "49.00", −510 → "-5.10". */
    public static String format(long kop) {
        long a = Math.abs(kop);
        String k = a % 100 < 10 ? "0" + a % 100 : String.valueOf(a % 100); // kopecks always take two digits
        return (kop < 0 ? "-" : "") + a / 100 + "." + k;
    }
}
```

```java
// src/main/java/example/velo/money/Vat.java
package example.velo.money;

import java.time.LocalDate;

/**
 * VAT by the date of the sale: 20% up to and including December 31, 2025, 22% from January 1, 2026. The
 * rate goes by the day of the ride, not of the build: rides on December 31 and January 1 cost differently.
 */
public final class Vat {
    private Vat() {
    }

    /** The first day of the 22% rate. */
    public static final LocalDate RATE_22_FROM = LocalDate.of(2026, 1, 1);

    /** The rate on a date, percent. */
    public static int ratePct(LocalDate day) {
        return day.isBefore(RATE_22_FROM) ? 20 : 22;
    }

    /** VAT on top of an amount without tax, kopecks: {@code net × rate / 100}, half away from zero. */
    public static long onTop(long netKop, LocalDate day) {
        return Money.mulDiv(netKop, ratePct(day), 100);
    }

    /** The price with VAT, kopecks: the amount without tax plus the tax. */
    public static long gross(long netKop, LocalDate day) {
        return netKop + onTop(netKop, day);
    }
}
```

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
    MONEY("numeric(12,2)");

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
            Column.of("price", MONEY, "Price with VAT, rubles", Ride::priceKop)));

    /** All tables; a table that is referred to comes before the one that refers to it. */
    public static List<Table<?>> tables() {
        return List.of(STATION, BIKE, RIDER, RIDE);
    }
}
```

```java
// src/test/java/example/velo/gen/SeasonTest.java
package example.velo.gen;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;

class SeasonTest {

    @ParameterizedTest(name = "{0}: {1}")
    @CsvSource({
            "2026-06-13, 1.00",   // a Saturday in June: the peak
            "2026-06-15, 0.80",   // a Monday in June
            "2026-01-14, 0.04",   // a Wednesday in January: 0.05 × 0.80
            "2026-06-12, 0.95",   // Russia Day, a Friday: same as a Sunday
            "2026-05-01, 0.76",   // May 1, a Friday: same as a Sunday, 0.80 × 0.95
    })
    void shareIsMonthTimesWeekday(LocalDate day, double share) {
        assertThat(Season.share(day)).isCloseTo(share, within(1e-9));
    }

    @Test
    void holidaysAreTheSameEveryYear() {
        assertThat(Season.isHoliday(LocalDate.of(2025, 11, 4))).isTrue();
        assertThat(Season.isHoliday(LocalDate.of(2026, 11, 4))).isTrue();
        assertThat(Season.isHoliday(LocalDate.of(2026, 11, 5))).isFalse();
    }

    @Test
    void shareStaysBetweenZeroAndOne() {
        for (LocalDate d = LocalDate.of(2026, 1, 1); d.getYear() == 2026; d = d.plusDays(1)) {
            assertThat(Season.share(d)).isBetween(0.0, 1.0);
        }
    }
}
```

```java
// src/test/java/example/velo/gen/RidesTest.java
package example.velo.gen;

import example.velo.model.BikeKind;
import example.velo.model.Ride;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;
import java.time.YearMonth;
import java.util.Map;
import java.util.stream.Collectors;

import static org.assertj.core.api.Assertions.assertThat;

class RidesTest {

    /** Ten minutes on a classic bike is 99 ₽ without tax; after that the day decides. */
    @ParameterizedTest(name = "{0}, {1} s, {2} → {3} kop.")
    @CsvSource({
            // kind,  seconds, day,       price, kop.
            "CLASSIC,   600,  2025-12-31, 11880",  // 99.00 ₽ + 20%
            "CLASSIC,   600,  2026-01-01, 12078",  // 99.00 ₽ + 22%: the same ride, one day later
            "ELECTRIC,  600,  2026-01-01, 15738",  // 129.00 ₽ + 22%
            "CLASSIC,   601,  2026-01-01, 12088",  // 99.08 ₽ (a second is 8.33 kop.) + 22%
    })
    void priceByKindTimeAndDay(BikeKind kind, int seconds, LocalDate day, long price) {
        assertThat(Rides.price(kind, seconds, day)).isEqualTo(price);
    }

    /** In July people ride twenty times more than in January: the months' shares are 1.00 and 0.05. */
    @Test
    void summerIsBusierThanWinter() {
        VeloData data = VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2026, 8, 1)));
        Map<YearMonth, Long> byMonth = data.rides().stream().collect(Collectors.groupingBy(
                r -> YearMonth.from(r.startedAt().atOffset(Period.ZONE)), Collectors.counting()));

        long january = byMonth.get(YearMonth.of(2026, 1));
        long july = byMonth.get(YearMonth.of(2026, 7));
        assertThat(july).isBetween(january * 15, january * 25);
    }
}
```

```java
// src/test/java/example/velo/money/MoneyTest.java
package example.velo.money;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class MoneyTest {

    /** a × num / den: half goes away from zero, less than half goes to zero. */
    @ParameterizedTest(name = "{0} × {1} / {2} = {3}")
    @CsvSource({
            // a,   num, den, expected
            "  5,     1,   2,   3",  // 2.5 → 3: exactly half goes away from zero
            "  7,     1,   3,   2",  // 2.33 → 2
            "  8,     1,   3,   3",  // 2.67 → 3
            " -5,     1,   2,  -3",  // −2.5 → −3: away from zero, symmetrically
            "4950,   20, 100, 990",  // 20% VAT on 49.50 ₽ is exactly 9.90 ₽
            "  1,    22, 100,   0",  // 0.22 kop. → 0
            "  3,    22, 100,   1",  // 0.66 kop. → 1
            "  25,   22, 100,   6",  // 5.5 kop. → 6
    })
    void mulDivRoundsHalfUp(long a, long num, long den, long expected) {
        assertThat(Money.mulDiv(a, num, den)).isEqualTo(expected);
    }

    @Test
    void mulDivRejectsZeroDivisor() {
        assertThatThrownBy(() -> Money.mulDiv(1, 1, 0)).isInstanceOf(IllegalArgumentException.class);
    }

    @ParameterizedTest(name = "{0} kop. → {1}")
    @CsvSource({"0, 0.00", "5, 0.05", "4900, 49.00", "123456, 1234.56", "-510, -5.10"})
    void formatsTwoDigits(long kop, String text) {
        assertThat(Money.format(kop)).isEqualTo(text);
    }

    @Test
    void rublesToKopecks() {
        assertThat(Money.ofRub(49)).isEqualTo(4900);
    }
}
```

```java
// src/test/java/example/velo/money/VatTest.java
package example.velo.money;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class VatTest {

    /** Where the rates meet: the last day of 20% and the first day of 22%. */
    @ParameterizedTest(name = "{0}: {1} kop. + {2}% = {3}")
    @CsvSource({
            // day,       net,  rate,  with VAT
            "2025-12-31,  10000,   20,    12000",
            "2026-01-01,  10000,   22,    12200",
            "2025-12-31,     25,   20,       30",  // 5 kop. exactly
            "2026-01-01,     25,   22,       31",  // 5.5 kop. → 6: half away from zero
            "2026-01-01,      1,   22,        1",  // 0.22 kop. → 0
    })
    void rateByDay(LocalDate day, long net, int rate, long gross) {
        assertThat(Vat.ratePct(day)).isEqualTo(rate);
        assertThat(Vat.gross(net, day)).isEqualTo(gross);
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
                "id\tbike_id\trider_id\tfrom_station_id\tto_station_id\tstarted_at\tended_at\tprice");
        assertThat(VeloSchema.RIDE.line(ride)).isEqualTo(
                "1\t7\t3\t2\t5\t2026-06-01T09:00:00Z\t2026-06-01T09:10:00Z\t99.00");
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
