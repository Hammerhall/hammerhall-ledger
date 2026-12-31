# Repeatable randomness: seeds and a test data generator in Java

> "Make Your Own Database" · Article 4 · 30 min read
>
> **Who it's for.** You build test data with a program, and every time you
> edit the program, the dataset comes out different. For the first
> experiments, JDK 25 is enough. After that you'll need Maven and the `velo`
> sandbox after [Article 3](https://hammerhall.io/en/ledger/data/3-one-schema).
>
> **What's inside.** Why the whole dataset changes even though the seed is the
> same. How to give every row random numbers of its own that don't depend on
> its neighbors. And what you can trust in the JDK here, and what you're
> better off writing yourself.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why randomness should repeat

On Monday, someone built a report from the bike share dataset: 160 bikes, 48 of them
electric. On Tuesday, a small thing was added to the program, the battery charge of
the electric bikes, and the dataset was built again. Now there were 54 electric bikes.
The person who asked for the report wants to know when the other six were bought.
Nobody bought them.

The bike share is invented, and so is Olkhovsk, the city it runs in. There's no bike
share in `hammerhall-data`: it's an example for the article. The dataset has four
tables: stations, bikes, riders, and rides. The stations are already there; their list
came ready-made (Article 2). There's nowhere to get bikes from, so the program makes
them up: it picks the kind and the home station at random.

A random dataset still has to repeat. Three things depend on it:

* a report gets compared with the previous one, and a difference should tell you about
  an edit, not about the dataset having been rebuilt;
* a test that counted 48 electric bikes today has to count the same number tomorrow;
* when there's a mistake in ride 117, a colleague should find it on their own computer
  under the same id.

If you came for one answer, here it is: don't hand out numbers to all the rows from
one generator. Give each row its own, and compute its starting number from the table's
name and the row's id. Part 2 shows how to compute it and where people trip up.

---

## Part 1. One queue for everyone

### Pseudorandom numbers and the seed

A program doesn't flip a coin, it computes. A **pseudorandom number generator** is a
formula that remembers one number. From that number it computes the next one, gives it
to you, and remembers it in turn. To the eye, there's no order in numbers like these.
"Pseudo" means that in fact each one is determined by the one before it.

The very first number, the one the formula starts from, is called the **seed**.
Picture a thick book with random numbers printed on every page. The seed is the number
of the page where you started reading. Whoever opens the same page will read the same
numbers.

Java has a generator like this ready to use, the `java.util.Random` class.
`new Random()` opens the book in a new place every time. `new Random(42)` always opens
it on the same page. The number 42 itself means nothing. Any number will do, as long
as it's written in the code.

The documentation promises: two `Random` objects with the same seed will give the same
numbers if you call the same methods on them in the same order. People usually skip
the second half of that sentence, and that's where all the trouble is.

### Bikes from one queue

Let's write it the simplest way: one generator and a loop over the bikes. Save the
file `OneQueue.java` in any folder:

```java
// OneQueue.java — don't do this: one generator for all bikes
void main(String[] args) {
    boolean withCharge = args.length > 0;                  // on Tuesday, the battery charge as well
    var random = new Random(42);                           // one for everybody
    int electricTotal = 0;
    for (int id = 1; id <= 160; id++) {
        boolean electric = random.nextDouble() < 0.3;      // a fraction from 0 to 1: 3 in 10 are below 0.3
        int station = 1 + random.nextInt(16);              // one of the sixteen stations
        String charge = withCharge && electric ? ", charge " + random.nextInt(101) + "%" : "";
        String kind = electric ? "electric" : "classic";
        if (electric) electricTotal++;
        if (id <= 5) IO.println(id + ": " + kind + ", station " + station + charge);
    }
    IO.println("electric: " + electricTotal);
}
```

That's the whole file. In Java 25 you can run a small program straight from its
source: you don't need a class around `main`, and `Random` is available without an
`import`. Monday first:

```bash
java OneQueue.java
```

```
1: classic, station 11
2: electric, station 16
3: electric, station 11
4: electric, station 8
5: classic, station 5
electric: 48
```

Now Tuesday. Any word after the file name turns the charge on. Watch bike 3:

```bash
java OneQueue.java charge
```

```
1: classic, station 11
2: electric, station 16, charge 3%
3: classic, station 2
4: classic, station 6
5: classic, station 12
electric: 54
```

Bike 1 is the same, and bike 2 now has a charge. But the third one used to be electric
and became classic, and it moved from station 11 to station 2 as well. The seed is the
same, and `Random` kept its promise. What changed is the order of the calls.

### Why everyone shifted

The generator hands out numbers in turn, and the bikes wait in that queue one behind
another:

```
number    1        2           3        4           5          6           7
Monday    kind 1   station 1   kind 2   station 2   kind 3     station 3   kind 4
Tuesday   kind 1   station 1   kind 2   station 2   CHARGE 2   kind 3      station 3
```

On Monday, the fifth number decided what kind bike 3 would be. On Tuesday, the charge
of bike 2 took it, and everyone further back got someone else's number.

An extra number isn't the only way to shift the queue:

| what was done | who got someone else's numbers |
|---|---|
| added a number to one bike | all the bikes after it |
| removed a bike from the middle | all the bikes after it |
| went through the bikes in a different order | everyone whose place in the queue changed |
| bought more bikes at the end of the list | the riders, if their numbers come next from the same queue |

A separate `Random` for each table is only half the job. The riders stop depending on
the bikes, but inside each table the queue is still there.

⚠️ A test that says "build it twice and compare" won't catch this. As long as nobody
touches the program, the queue repeats without a mistake. It's an edit that shifts it.

---

## Part 2. Numbers by address

### A generator for every bike

If the queue is in the way, let's get rid of it. Let every bike have a generator of
its own: create it, take two or three numbers, throw it away. Then a neighbor can take
a hundred numbers if it likes, and nobody else will be affected.

What's left is to decide which seed to give bike 4. The first thing that comes to mind
is its id. Check what comes out:

```java
// Neighbors.java — seeds in a row: 1, 2, 3…
void main() {
    for (int id = 1; id <= 5; id++) {
        IO.println(id + ": " + new Random(id).nextDouble());
    }
}
```

```bash
java Neighbors.java
```

```
1: 0.7308781907032909
2: 0.7311469360199058
3: 0.731057369148862
4: 0.7306094602878371
5: 0.730519863614471
```

The numbers are almost the same. A bike becomes electric when its number is below 0.3.
With seeds like these, there won't be a single electric bike among the hundred and
sixty.

⚠️ With `Random`, neighboring seeds give similar first numbers. That's why the id gets
mixed first: 4 and 5 have to turn into two seeds that have nothing in common.

### The address: seed, table, id

The id alone isn't enough for another reason too. There's a bike 4 and there's a rider
4, and their numbers have to be different. So a row's seed is computed from three
parts: the seed of the whole dataset, the table's name, and the row's id. That's the
row's **address**:

```java
// fragment: the generator of bike 4
SplitMix64 r = new Streams(42).stream("bike").at(4);
```

* `Streams(42)` holds the dataset's seed, one for all the tables;
* `stream("bike")` is a **stream** of randomness: the numbers of one table. It has
  nothing but the word in common with `Thread` and with `Stream` from the collections;
* `at(4)` creates the generator of a single row. `SplitMix64` is its class; we'll get
  to it in the section after next.

All the sandbox code is in "The full example" at the end of the article. The `import`
lines are there too: the short snippets leave them out.

```
42      ─┐
"bike"  ─┼─→ mix ─→ the generator of bike 4 ─→ 0.095  0.389 …
4       ─┘                                      kind   station
```

Before, everyone took turns reading from the same page. Now each has a page of its
own, and its number is computed from the address.

🔑 A row's random numbers depend on its address, not on its place in the queue.

### A name and an id into one number

The table's name is text, and a generator needs a number. What turns text into a
number is a **hash**: a function that takes data of any length and computes a number
of a fixed size. The same text always gives the same hash. We use FNV-1a here. It's
short, and its description is public (RFC 9923):

```java
static long hash(String s) {
    long h = 0xcbf29ce484222325L;                          // the starting number, from the FNV specification
    for (byte b : s.getBytes(StandardCharsets.UTF_8)) {
        h ^= b & 0xff; // a byte in Java is signed, and we need 0 to 255
        h *= 0x100000001b3L;                               // the multiplier is from there too
    }
    return h;
}
```

Why not the ready-made `hashCode()`? For a string, its formula is written down in the
documentation, so it won't change tomorrow. But it has only 32 bits, and matches are
easy to find: the strings `"Aa"` and `"BB"` have the same hash, 2112. Two tables with
the same hash would share the same numbers.

⚠️ For enum values and ordinary objects, `hashCode()` won't do at all. The
documentation says outright that it may be different from one run to the next.

Now the parts of the address have to be put together and mixed:

```java
static long mix(long z) {                                  // in SplitMix64
    z = (z ^ (z >>> 30)) * 0xbf58476d1ce4e5b9L;
    z = (z ^ (z >>> 27)) * 0x94d049bb133111ebL;
    return z ^ (z >>> 31);
}
```

```java
private static long join(long a, long b) {                 // in Streams
    return SplitMix64.mix(SplitMix64.mix(a) + b);
}
```

You don't have to work through the shifts and multiplications in `mix`; what matters
is the result. Change one bit out of 64 going in, and about half of them change coming
out. After `mix`, the numbers 4 and 5 look nothing alike. And `join` attaches one more
part to the address: first the hash of the name to the dataset's seed, then the id to
whatever came out.

### A generator in two lines

What's left is to get numbers from the finished seed:

```java
public long nextLong() {
    state += GOLDEN;                                       // a constant step
    return mix(state);
}
```

That's all there is to **SplitMix64**: add a constant, mix, hand it over. The
algorithm was published in 2014, and its authors checked it with two large suites of
randomness tests.

The other methods are built on `nextLong()`. `nextDouble()` makes a fraction
from 0 to 1 out of the 64 bits, `chance(0.3)` answers "yes" three times out of
ten, and `between(1, 6)` rolls a die.

### Bikes by address

Here's the loop all of this was for:

```java
Streams.Stream stream = streams.stream("bike");
List<Bike> out = new ArrayList<>();
for (long id = 1; id <= count; id++) {
    SplitMix64 r = stream.at(id); // every id gets its own generator
    BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
    Station home = stations.get(r.between(0, stations.size() - 1));
    out.add(new Bike(id, kind, home.id(), OPENED));
}
```

Take the files from "The full example" and put them into `velo` on top of the old
ones. Next to `pom.xml`, save a program that shows the first few bikes:

```java
// ShowBikes.java — show as many bikes as you're asked for
import example.velo.gen.Bikes;
import example.velo.random.Streams;
import example.velo.schema.VeloSchema;
import example.velo.source.StationSource;

void main(String[] args) {
    int count = Integer.parseInt(args[0]);
    for (var bike : Bikes.generate(new Streams(42), StationSource.stations(), count)) {
        IO.println(VeloSchema.BIKE.line(bike));            // a line of the bike table, as in Article 3
    }
}
```

```bash
mvn verify
java -cp target/classes ShowBikes.java 3
```

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
```

The columns are the id, the kind, the home station, and the day the bike went into
service. Buy two more:

```bash
java -cp target/classes ShowBikes.java 5
```

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
4	electric	7	2025-10-01
5	electric	14	2025-10-01
```

The first three stayed put. But the queue could do that too, so let's repeat Tuesday.
First, count the electric ones:

```bash
java -cp target/classes ShowBikes.java 160 | grep -c electric
```

```
40
```

Then, in `Bikes.generate`, add the charge after the line with the station. The charge
itself doesn't go anywhere; for this experiment it's enough that the number is drawn:

```java
// fragment: one more number, drawn last
int charge = kind == BikeKind.ELECTRIC ? r.between(0, 100) : 0;
```

Build the sandbox, `mvn -q compile`, and count again with the same command. It's 40
again, and the first five lines are the same as before. It isn't 48, as in
`OneQueue.java`, because the generator is a different one. What matters is that the
edit doesn't change the number.

If you see `WARNING` lines with `sun.misc.Unsafe`, they're printed by Maven itself.
They have nothing to do with the sandbox.

### Inside an address, the queue is still there

⚠️ The numbers of a single bike still come one after another. Move the line with the
charge above the line with the station, build again, and show the first five:

```
1	classic	11	2025-10-01
2	classic	16	2025-10-01
3	classic	16	2025-10-01
4	electric	10	2025-10-01
5	electric	9	2025-10-01
```

The classic bikes didn't notice, but the electric ones, 4 and 5, moved: the
charge took the number that used to decide the station. There are two fixes.
Either a new number is always drawn last, or it gets an address of its own:

```java
// fragment: the charge has its own stream, so the order of lines no longer matters
int charge = streams.stream("bike.charge").at(id).between(0, 100);
```

Put `Bikes` back as it was: the bike share dataset has no charge.

An address can have a fourth part as well, the day: `at(7, day)`. With it, rider 7's
rides on June 1 don't depend on how they rode in May. Extend the dataset by a month,
and the past days stay the same.

---

## Part 3. What to trust, and what to write yourself

### Why we have our own generator

The JDK has two classes that could do. Since Java 17 there's also the
`java.util.random` package: the algorithms there have names, but its
documentation says that old ones may be removed over time. The difference
between the two classes is in what the documentation promises:

| generator | what is promised | what's missing |
|---|---|---|
| `Random` | the formula is written in the documentation, and every Java has to follow it | neighboring seeds give similar first numbers; only 48 of the seed's 64 bits are used |
| `SplittableRandom` | the same numbers for the same seed "in the same program" | the algorithm isn't named, and there's not a word about the next version of Java |
| our own `SplitMix64` | the formula sits next to your code | you have to write it and check it |

Today `new SplittableRandom(42)` and our `SplitMix64(42)` start with the same number,
`-4767286540954276203`. That's no surprise: according to the authors of SplitMix64,
it's their algorithm that went into the JDK under this name. But a dataset outlives a
single version of Java, and you can't lean on a match that nobody promised.

`hammerhall-data` reasoned the same way. The comment on its generator
([`Rng.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/random/Rng.java#L6-L7))
says, translated here from Russian: "our own, not from the JDK: the algorithm is fixed
here, so a release doesn't depend on the JDK version or the platform." A release is
the folder with the dataset that you give to other people (Article 1). And a stream is
opened by name there almost the same way as in `velo`
([`RandomStreams.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/random/RandomStreams.java#L29-L31)):

```java
// hammerhall-data: core/src/main/java/io/hammerhall/data/core/random/RandomStreams.java
public Stream stream(String name) {
    return new Stream(name, Rng.mix64(Rng.mix64(seed) ^ fnv64(name)));
}
```

### A typo you can't see

It's easy to make a mistake when you copy a formula into your own code. In `mix`,
replace the first `30` with `31` and run `mvn verify`:

```
[ERROR] Failures: 
[ERROR]   SplitMix64Test.sameNumbersAsOtherImplementations:16 
expected: "6457827717110365317"
 but was: "1752046940481551675"
[INFO] 
[ERROR] Tests run: 58, Failures: 1, Errors: 0, Skipped: 0
```

The other 57 tests are green. The numbers with the typo still look random, the shares
come out right, and the bikes repeat. Only one test noticed the swap: it compares the
first five numbers with the ones other people's programs computed. When you take a
well-known algorithm, take someone else's answer along with it.

The address itself is guarded by two other tests, `orderOfCallsDoesNotMatter` and
`moreBikesDoNotChangeTheOldOnes`. In `at(long key)`, put a clock in place of the
address, `new SplitMix64(System.nanoTime())`, and both will go red. A queue is another
matter: the second test wouldn't notice it, because new bikes at the end of the list
don't shift the old ones. Only the first test catches it.

### The last digit of a logarithm

The generator has a method called `exponential(10)`. It answers how many minutes to
wait for the next rider if the average wait is ten: mostly short, sometimes long.
There's a logarithm inside, and it comes from `StrictMath`, not from the familiar
`Math`. Here's the logarithm of one and the same number, 0.6558092834763625:

```
Math.log         -0.42188525871514687
StrictMath.log   -0.4218852587151469
```

This was taken on Java 25, Linux, an x86_64 processor. Both answers are right; the
difference is in the last digit. The documentation of `Math` allows it: on another
machine the answer may be different, and in return it can be computed faster.
`StrictMath` has to give the same result everywhere. On our machine, the two classes
disagree on about seven numbers out of a hundred.

For most calculations this doesn't matter. But a dataset with one different digit is a
different dataset. When you compare two builds (that's Article 5), the check will find
the difference, and it'll be right.

💡 This doesn't apply to addition and multiplication: Java is required to give the same
answer for them on any machine. So the fractions in `nextDouble()` are in no danger.

### What it costs

* **The name of a stream is now part of the data.** Rename `"bike"` to `"bikes"`, and
  the numbers of every bike change. It's the same with the id: it has to be permanent.
  Where to get one like that is the subject of
  [Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids).
* **Repeatable doesn't mean immune to edits.** Raise the share of electric bikes from
  0.3 to 0.35, and the ones whose number falls in that gap will change: 8 bikes out of
  160. The rest stay the same.
* **`between` is slightly uneven.** It multiplies a fraction by the length of the
  range, and some numbers come up a hair more often than others. For ranges of a few
  dozen numbers the bias is less than one trillionth, and no report will ever see it.
* **There's more code.** Instead of a single line, `new Random(42)`, there are two
  small classes and the tests for them.

🔴 For passwords and tokens a generator like this won't do, and neither will
`Random`. Anyone who finds out the seed can compute every number you get. For
secrets, Java has `SecureRandom`.

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. The seed is the same, but bike 3 changed its kind. Did `Random` break its promise?
2. The program was run twice, and the datasets matched. Why doesn't that mean the next
   edit won't shift every row?
3. What happens if you give a bike the generator `new Random(id)`? Why won't there be
   any electric ones at all?
4. What parts make up a row's address? What happens if you take the table's name out
   of it?
5. You added a new random number to a bike. Where do you put it so that the stations
   stay the same? What's the second way?
6. How does `Random`'s promise differ from the promise of `SplittableRandom`, and why
   isn't it enough for a dataset that the numbers happen to match today?
7. There's a typo in the formula, but the shares come out right and the rows repeat.
   Which test will catch it?
8. Why does `exponential` compute its logarithm with `StrictMath`?

---

## What's next

[Article 5, "Content, not bytes"](https://hammerhall.io/en/ledger/data/5-content-not-bytes):
now the dataset repeats row by row. And still, two files with the very same table
don't match.

## Sources

* [Java 25: Random](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Random.html):
  the promise about identical calls, and the formula itself;
* [Java 25: SplittableRandom](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/SplittableRandom.html):
  compare, and see what isn't promised here;
* [Java 25: Math](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/lang/Math.html):
  the second and third paragraphs, on why the last digit may differ;
* [Fast Splittable Pseudorandom Number Generators](https://2014.splashcon.org/details/oopsla2014/48/Fast-Splittable-Pseudorandom-Number-Generators):
  the paper by the authors of SplitMix64, Steele, Lea, and Flood, 2014;
* [Rosetta Code: Splitmix64](https://rosettacode.org/wiki/Pseudo-random_numbers/Splitmix64):
  the same algorithm in different languages, and numbers to check against;
* [RFC 9923](https://www.rfc-editor.org/rfc/rfc9923.html): the FNV-1a hash, with its
  starting number, its multiplier, and a discussion of when it's a good fit.

---

## The full example, with imports

This is the `velo` sandbox after Article 4: three new classes and three tests for
them. The files from Articles 1–3 stay as they are, and `pom.xml` doesn't change. The
programs `OneQueue.java`, `Neighbors.java`, and `ShowBikes.java` are printed in full
in the text; they aren't part of the build.

The number generator:

```java
// src/main/java/example/velo/random/SplitMix64.java
package example.velo.random;

/**
 * The SplitMix64 pseudorandom number generator. A formula computes the numbers from one starting number, the
 * seed: the same seed gives the same sequence on any machine. The algorithm is written here, not taken from
 * the JDK: the dataset has to come out the same on the next version of Java too.
 */
public final class SplitMix64 {
    /** The step of the state: 2^64 divided by the golden ratio, made odd. */
    private static final long GOLDEN = 0x9e3779b97f4a7c15L;

    private long state;

    public SplitMix64(long seed) {
        state = seed;
    }

    /** Mixes 64 bits: neighboring numbers going in give unrelated numbers coming out. */
    static long mix(long z) {
        z = (z ^ (z >>> 30)) * 0xbf58476d1ce4e5b9L;
        z = (z ^ (z >>> 27)) * 0x94d049bb133111ebL;
        return z ^ (z >>> 31);
    }

    /** The next 64 random bits. */
    public long nextLong() {
        state += GOLDEN;
        return mix(state);
    }

    /** A fraction from 0 (inclusive) to 1 (exclusive). */
    public double nextDouble() {
        return (nextLong() >>> 11) * 0x1.0p-53; // a double has 53 exact bits, so that's how many we take
    }

    /** An integer from {@code lo} to {@code hi}, both ends included. */
    public int between(int lo, int hi) {
        if (hi < lo) throw new IllegalArgumentException(lo + ".." + hi);
        return lo + (int) (nextDouble() * ((long) hi - lo + 1));
    }

    /** "Yes" with probability {@code p}. */
    public boolean chance(double p) {
        return nextDouble() < p;
    }

    /**
     * How long to wait for the next event if the average wait is {@code mean}: mostly short, sometimes long.
     * The logarithm is from {@code StrictMath}: the last bit of {@code Math.log} may depend on the machine.
     */
    public double exponential(double mean) {
        return -mean * StrictMath.log(1.0 - nextDouble()); // 1 − x > 0: there will be no logarithm of zero
    }
}
```

The address and the streams:

```java
// src/main/java/example/velo/random/Streams.java
package example.velo.random;

import java.nio.charset.StandardCharsets;
import java.time.LocalDate;

/**
 * Randomness by address. An entity's numbers depend on the seed, the stream name, the entity's id, and the
 * day, and on nothing else: not on the order of calls, not on how many entities came before it.
 *
 * <pre>{@code
 * Stream bikes = new Streams(42).stream("bike"); // one stream for the whole table
 * SplitMix64 r = bikes.at(17);                   // the numbers of bike 17, always the same ones
 * }</pre>
 */
public final class Streams {
    private final long seed;

    public Streams(long seed) {
        this.seed = seed;
    }

    /** A stream with a name. Different streams have unrelated numbers, even when the entity ids are equal. */
    public Stream stream(String name) {
        return new Stream(join(seed, hash(name)));
    }

    /** A stable string hash: FNV-1a, 64 bits, over UTF-8 bytes. */
    static long hash(String s) {
        long h = 0xcbf29ce484222325L;
        for (byte b : s.getBytes(StandardCharsets.UTF_8)) {
            h ^= b & 0xff; // a byte in Java is signed, and we need 0 to 255
            h *= 0x100000001b3L;
        }
        return h;
    }

    /** Two numbers into one, with mixing: join(1, 2) and join(2, 1) differ. */
    private static long join(long a, long b) {
        return SplitMix64.mix(SplitMix64.mix(a) + b);
    }

    /** A stream: hands out a generator by entity id. */
    public static final class Stream {
        private final long base;

        private Stream(long base) {
            this.base = base;
        }

        /** The generator of entity {@code key}. */
        public SplitMix64 at(long key) {
            return new SplitMix64(join(base, key));
        }

        /** The generator of entity {@code key} for the day {@code day}. */
        public SplitMix64 at(long key, LocalDate day) {
            return new SplitMix64(join(join(base, key), day.toEpochDay()));
        }
    }
}
```

The bikes:

```java
// src/main/java/example/velo/gen/Bikes.java
package example.velo.gen;

import example.velo.model.Bike;
import example.velo.model.BikeKind;
import example.velo.model.Station;
import example.velo.random.SplitMix64;
import example.velo.random.Streams;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** The bikes: kind and home station are random, but always the same for the same id. */
public final class Bikes {
    /** The day the bike share opened. */
    public static final LocalDate OPENED = LocalDate.of(2025, 10, 1);
    /** The share of electric bikes. */
    static final double ELECTRIC = 0.3;

    private Bikes() {
    }

    /** Bikes with ids from 1 to {@code count}. */
    public static List<Bike> generate(Streams streams, List<Station> stations, int count) {
        Streams.Stream stream = streams.stream("bike");
        List<Bike> out = new ArrayList<>();
        for (long id = 1; id <= count; id++) {
            SplitMix64 r = stream.at(id); // every id gets its own generator
            BikeKind kind = r.chance(ELECTRIC) ? BikeKind.ELECTRIC : BikeKind.CLASSIC;
            Station home = stations.get(r.between(0, stations.size() - 1));
            out.add(new Bike(id, kind, home.id(), OPENED));
        }
        return out;
    }
}
```

The tests:

```java
// src/test/java/example/velo/random/SplitMix64Test.java
package example.velo.random;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;

class SplitMix64Test {

    /** The reference: the first SplitMix64 numbers for seed 1234567, computed by others (Rosetta Code). */
    @Test
    void sameNumbersAsOtherImplementations() {
        SplitMix64 r = new SplitMix64(1234567);

        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("6457827717110365317");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("3203168211198807973");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("9817491932198370423");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("4593380528125082431");
        assertThat(Long.toUnsignedString(r.nextLong())).isEqualTo("16408922859458223821");
    }

    @Test
    void fractionsAreEvenlySpread() {
        SplitMix64 r = new SplitMix64(42);
        int[] tenths = new int[10];
        for (int i = 0; i < 100_000; i++) tenths[(int) (r.nextDouble() * 10)]++;

        // about 10,000 numbers in each tenth
        for (int n : tenths) assertThat(n).isBetween(9_600, 10_400);
    }

    @Test
    void bothBordersAreReached() {
        SplitMix64 r = new SplitMix64(42);
        int[] seen = new int[7];
        for (int i = 0; i < 1_000; i++) seen[r.between(1, 6)]++;

        assertThat(seen[0]).isZero();
        assertThat(seen[1]).isPositive();
        assertThat(seen[6]).isPositive();
    }

    @Test
    void exponentialIsRightOnAverage() {
        SplitMix64 r = new SplitMix64(42);
        double sum = 0;
        for (int i = 0; i < 100_000; i++) sum += r.exponential(10);

        assertThat(sum / 100_000).isCloseTo(10, within(0.1));
    }
}
```

```java
// src/test/java/example/velo/random/StreamsTest.java
package example.velo.random;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class StreamsTest {
    private final Streams streams = new Streams(42);

    /** The numbers of bike 17 don't depend on who was asked before it or how many times. */
    @Test
    void orderOfCallsDoesNotMatter() {
        Streams.Stream bikes = streams.stream("bike");
        long alone = bikes.at(17).nextLong();

        for (long id = 1; id < 17; id++) bikes.at(id).nextLong();

        assertThat(bikes.at(17).nextLong()).isEqualTo(alone);
    }

    /** One generator for everybody: an extra call by the first one shifted the numbers of the second. */
    @Test
    void oneGeneratorForAllDependsOnOrder() {
        SplitMix64 before = new SplitMix64(42);
        before.nextLong();                      // bike 1: one number
        long second = before.nextLong();        // bike 2

        SplitMix64 after = new SplitMix64(42);
        after.nextLong();
        after.nextLong();                       // bike 1 needed one more number
        assertThat(after.nextLong()).isNotEqualTo(second); // and bike 2 is already different
    }

    @Test
    void nameKeyAndDayAllMatter() {
        LocalDate day = LocalDate.of(2026, 6, 1);
        long base = streams.stream("ride").at(7, day).nextLong();

        assertThat(streams.stream("rider").at(7, day).nextLong()).isNotEqualTo(base);
        assertThat(streams.stream("ride").at(8, day).nextLong()).isNotEqualTo(base);
        assertThat(streams.stream("ride").at(7, day.plusDays(1)).nextLong()).isNotEqualTo(base);
        assertThat(new Streams(43).stream("ride").at(7, day).nextLong()).isNotEqualTo(base);
        assertThat(new Streams(42).stream("ride").at(7, day).nextLong()).isEqualTo(base);
    }

    /** Examples from the FNV specification: our hash is the same as everyone's. */
    @ParameterizedTest
    @CsvSource({"'', cbf29ce484222325", "a, af63dc4c8601ec8c", "foobar, 85944171f73967e8"})
    void hashIsFnv1a(String text, String hex) {
        assertThat(Long.toHexString(Streams.hash(text))).isEqualTo(hex);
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
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class BikesTest {
    private final List<Station> stations = StationSource.stations();

    /** Forty more bikes were bought, and the first hundred and sixty didn't change. */
    @Test
    void moreBikesDoNotChangeTheOldOnes() {
        List<Bike> before = Bikes.generate(new Streams(42), stations, 160);
        List<Bike> after = Bikes.generate(new Streams(42), stations, 200);

        assertThat(after.subList(0, 160)).isEqualTo(before);
    }

    @Test
    void aboutThirtyPercentAreElectric() {
        List<Bike> bikes = Bikes.generate(new Streams(42), stations, 10_000);
        long electric = bikes.stream().filter(b -> b.kind() == BikeKind.ELECTRIC).count();

        assertThat(electric).isBetween(2_850L, 3_150L);
    }

    @Test
    void otherSeedGivesOtherBikes() {
        assertThat(Bikes.generate(new Streams(43), stations, 160))
                .isNotEqualTo(Bikes.generate(new Streams(42), stations, 160));
    }
}
```
