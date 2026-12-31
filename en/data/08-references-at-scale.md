# References across hundreds of millions of rows: how to check foreign keys without running out of memory

> "Make Your Own Database" · Article 8 · 25 min read
>
> **Who it's for.** You publish a dataset as files, and there's no database
> nearby to check the foreign keys. Or a `HashSet<Long>` of ids no longer fits
> in memory. To follow along, you'll need JDK 25, Maven, and the `velo`
> sandbox after
> [Article 7](https://hammerhall.io/en/ledger/data/7-plausible-data).
>
> **What's inside.** A check that stops the build on a ride without a rider.
> A hundred million ids in 16 MB: one bit per id. And what to do when the ids
> aren't consecutive, or don't fit in memory at all.
>
> **Where it comes from.** The Hammerhall team makes open datasets: the code
> is in [hammerhall-data](https://github.com/Hammerhall/hammerhall-data).
> The techniques come from there, and the `velo` example was written for
> these articles: you can build it and break it on your own computer.

---

## Why check references

A bike share rider asked for their data to be deleted. The row in the rider table was
erased, but the rides stayed. Now the person who asks for the report counts the
revenue in two ways, and the answers disagree:

| how it was counted | rides | revenue, ₽ |
|---|--:|--:|
| straight through all the rides | 111,099 | 26,279,305.35 |
| rider by rider, then added up | 111,063 | 26,270,900.50 |

36 rides are missing, and 8404 rubles 85 kopecks with them. And not one program
failed: every file was read, and every row in it is right.

The bike share and the city of Olkhovsk are invented. There's no bike share in
`hammerhall-data`: it's an example for the article. But the numbers in the table are
real: a program counted them.

A **reference** is a column that holds the id of a row in another table. A ride has
four of them: the bike, the rider, the station where the bike was taken, and the
station where it was returned. In a database that's a foreign key, the word
`REFERENCES` from [Article 3](https://hammerhall.io/en/ledger/data/3-one-schema). A
database won't accept a ride without a rider. Here's what Postgres 16 answers:

```
ERROR:  insert or update on table "ride" violates foreign key constraint "ride_rider_id_fkey"
DETAIL:  Key (rider_id)=(7) is not present in table "rider".
```

But `velo` produces files, and there's no database next to it. Someone who
downloads them may read them with a program and never notice. Someone who
loads them into a database will be refused on the biggest table and get the id
of one rider, even if a hundred were lost. That's why the build itself checks
the references, before the file is written.

If you came for one answer, here it is. Put the ids of the rows that are referred to
into a set, and ask it about every reference. If the ids are consecutive, take a
`BitSet`: that's one bit per id. If they're scattered, take a sorted `long[]` and
binary search: eight bytes per id.

---

## Part 1. A ride without a rider

### The list of references already exists

The check has to know which columns are references. You could list them by hand, but a
month from now a new column will appear in the schema, and nobody will add it to the
list.

In Article 3, the description of a column already holds the name of the table it
refers to. The check, `RefCheck`, takes it from there:

```java
Column<T> key = table.columns().getFirst();                // the first column is the row's id
List<Column<T>> refs = table.columns().stream().filter(c -> c.ref() != null).toList();
```

Add a reference to the schema, and it's already being checked.

### Remember the ids, look up the reference

After that it's one pass over the rows. We remember the id of the row itself, and look
up the id in each reference among those remembered earlier:

```java
IdSet own = new IdSet();
long count = 0;
for (T row : rows) {
    own.add(key.number(row));
    count++;
    for (Column<T> c : refs) {
        checked++;
        long target = c.number(row);
        if (!ids.get(c.ref()).contains(target)) {          // that table had no such row
            …
        }
    }
}
…
ids.put(table.name(), own);                                // the next tables will refer to these ids
```

`ids` is a `Map`: a table's name and its ids. `IdSet` is our own set of ids. For now,
think of it as an ordinary `HashSet<Long>`: it has the same `add`, `contains`, and
`size`. We'll see in Part 2 what makes it better. The complete files are in "The full
example" at the end. The `import` lines are there too: the short snippets leave them
out.

The table that is referred to comes before the one that refers to it: stations, bikes,
riders, rides. Get the order wrong, and the check will say so directly instead of
declaring every ride broken at once:

```
ride: table rider is not checked yet
```

### Check first, then write

In `Main`, the check comes before the writing. A table with a broken reference
never gets to disk:

```java
private static <T> void table(Path out, RefCheck refs, Table<T> table, List<T> rows) throws IOException {
    refs.table(table, rows);
    refs.orThrow();                                        // there's an error: we go no further
    TsvGzWriter.Info i = TsvGzWriter.write(out, table, rows);
    …
}
```

Take the files from "The full example," put them into `velo` on top of the old ones,
and build the dataset:

```bash
mvn verify
java -cp target/classes example.velo.Main out
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz       6875 rows  content 4c81bfcb43fbed27…
ride.tsv.gz      111099 rows  content dfa4e58f12e5079b…
references checked 444596, ids took 17960 bytes
```

There are that many references because each of the 111,099 rides has four, and each of
the two hundred bikes has one, its home station.

Now lose rider 7. In `Main`, replace the line about `RIDER`:

```java
// fragment: rider 7 was deleted, but their rides stayed
table(out, refs, VeloSchema.RIDER, data.riders().stream().filter(r -> r.id() != 7).toList());
```

```bash
mvn -q compile
java -cp target/classes example.velo.Main out-7
```

```
station.tsv.gz       16 rows  content b147854e0feeb390…
bike.tsv.gz         200 rows  content 593334be3915ef9c…
rider.tsv.gz       6874 rows  content 0a161734b972d6a1…
Exception in thread "main" java.lang.IllegalStateException: errors 36, the first ones: [ride 163: rider_id = 7, but rider has no such id, …
```

The last line is shortened: the check names the first five errors and says how many
there are in all. There they are, those 36 rides.

⚠️ Three tables are still sitting in `out-7`. Each one is checked and written
right away, and the trouble turned up on the fourth.
[Article 12](https://hammerhall.io/en/ledger/data/12-release) is about how not
to publish a half-finished folder like that by mistake.

Put the line in `Main` back.

---

## Part 2. One bit per id

### How much a `HashSet<Long>` weighs

`velo` has 6875 riders, and their ids will fit anywhere. But the airline dataset from
`hammerhall-data` has 47 million tickets, and 70.8 million flight segments refer to
them
([README](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/README.md)).

Let's measure how much memory ids ask for. Save this program next to `pom.xml`. In
Java 25 you can run a small program straight from its source, without a class around
`main` and almost without `import`:

```java
// MeasureMemory.java — how much memory the ids take: MeasureMemory.java hashset|idset|dates HOW_MANY
import example.velo.check.IdSet;

void main(String[] args) {
    long count = Long.parseLong(args[1]);
    long before = used();
    long size, after;
    if (args[0].equals("hashset")) {
        var ids = new HashSet<Long>();
        for (long id = 1; id <= count; id++) ids.add(id);
        after = used();
        size = ids.size();                                 // up to this line the set stays in memory
    } else {
        // dates — an id made of a date and a counter: 20261201000000001
        long start = args[0].equals("dates") ? 20_261_201_000_000_000L : 0;
        var ids = new IdSet();
        for (long i = 1; i <= count; i++) ids.add(start + i);
        after = used();
        size = ids.size();
    }
    IO.println("ids " + size + ", KB used: " + (after - before) / 1024);
}

long used() {
    System.gc();                                           // clear the garbage, then count what's used
    var jvm = Runtime.getRuntime();
    return jvm.totalMemory() - jvm.freeMemory();
}
```

Java objects live in the **heap**, and the `-Xmx512m` flag won't let it grow past 512
MB. Five million consecutive ids, starting from 1:

```bash
java -Xmx512m -cp target/classes MeasureMemory.java hashset 5000000
```

```
ids 5000000, KB used: 306783
```

That's 300 MB, about 63 bytes per id. The number itself, a `long`, takes up eight. The
rest is packaging:

| what `HashSet` keeps for each id | bytes |
|---|--:|
| a `Long` object: the number lives inside it | 24 |
| a node: a hash, references to the id, the value, and the neighbor | 32 |
| a cell in the array of nodes; there are more cells than needed | about 7 |

### A rack with numbered docks

Remember how in [Article 6](https://hammerhall.io/en/ledger/data/6-stable-ids) the ids
were handed out one after another: 1, 2, 3, and so on? Then there's no need to store
the ids themselves.

Picture a rack at a station where every dock has a number. To find out whether dock
seven is taken, you look at dock seven. Nobody keeps a list of the docks that are
taken.

A **bitmap** works the same way. It's a long row of bits, and an id is a place in the
row. A one means "this id exists," a zero means "it doesn't":

```
id      0  1  2  3  4  5  6  7  8  9
bit     0  1  1  1  1  1  1  0  1  1
                             ↑
                   rider 7 was deleted
```

You don't have to write a bitmap yourself. Java has **`BitSet`**, a class from
`java.util`: `set(8)` puts a one, `get(7)` looks at a bit, and `cardinality()` counts
the ones. The row grows on its own when an id comes in that's bigger than all the
others.

Inside `IdSet` there's just such a `BitSet`, named `dense`. The same five million, and
then a hundred:

```bash
java -Xmx512m -cp target/classes MeasureMemory.java idset 5000000
java -Xmx512m -cp target/classes MeasureMemory.java idset 100000000
java -Xmx512m -cp target/classes MeasureMemory.java hashset 100000000
```

```
ids 5000000, KB used: 1537
ids 100000000, KB used: 16897
Exception in thread "main" java.lang.OutOfMemoryError: Java heap space
```

| ids | `HashSet<Long>` | `IdSet` |
|--:|--:|--:|
| 5 million | 300 MB | 1.5 MB |
| 100 million | didn't fit in 512 MB | 16.5 MB |

Measured on Java 25, on a machine with two processors. Your numbers will be a little
different: the program measures the whole heap, not just the set.

🔑 When ids are consecutive, don't store the id, store a bit in its place.

### One big id

⚠️ A bitmap pays for the biggest id, not for how many there are. Put a single id into
a `BitSet`, two billion, and it will take up 238 MB: the row had to be stretched all
the way to that place.

That's why the bitmap has a limit, `DENSE_LIMIT`. It's 2²⁸, about 268 million, and the
bitmap won't grow beyond 32 MB:

```java
public void add(long id) {
    if (id >= 0 && id < DENSE_LIMIT) {
        dense.set((int) id); // id < 2^28 fits into an int
        return;
    }
    …                                                      // the others go elsewhere: Part 3
}
```

⚠️ The limit is checked before `(int) id`, and that matters. `BitSet` understands only
`int`, and Java silently drops the extra bits in a conversion like this. Id
5,000,000,000 would turn into 705,032,704, and the bitmap would answer "yes" about a
row that never existed.

---

## Part 3. When the ids aren't consecutive

### A sorted array

An id may have been handed out by someone else's system. For example,
20261201000000001: a date and a counter within the day. You can't stretch a bitmap
that far. But it's still a number, and eight bytes per id is a lot less than
sixty-three. So we put the ids into a plain `long[]` array, without objects.

What's left is to search it quickly. You can't go through a hundred million numbers
for every reference. So the array is sorted and searched with a **binary search**: you
look in the middle and immediately throw out the half where the number can't be. Then
you do the same with the half that's left. For five million ids, 23 steps are enough;
for a hundred million, 27.

Java already has both parts, `Arrays.sort` and `Arrays.binarySearch`:

```java
public boolean contains(long id) {
    if (id >= 0 && id < DENSE_LIMIT) return dense.get((int) id);
    sortOnce();
    // binarySearch looks only at the first othersCount cells; a result ≥ 0 means found
    return Arrays.binarySearch(others, 0, othersCount, id) >= 0;
}
```

```bash
java -Xmx512m -cp target/classes MeasureMemory.java dates 5000000
```

```
ids 5000000, KB used: 66049
```

That's 64.5 MB. The ids themselves would need only 38, but the array grows by
doubling, and it still has free space in it.

⚠️ In an unsorted array, `binarySearch` won't crash. The documentation says the result
is undefined, which means it can be anything. That's why `add` clears the "sorted"
mark, and `sortOnce` checks it before the search and sorts again if it has to.

Hence the rule: first all the `add` calls, then all the `contains` calls. If you
alternate them, there will be a sort before every search. On our machine, 40,000 ids
took from 0.7 to 2 seconds when mixed, and less than a hundredth of a second in order.

### An id handed out twice

A set doesn't notice a repeat: put a seven into it twice, and there will be one
inside. So `RefCheck` counts the rows as well:

```java
if (own.size() != count) error(table.name() + ": rows " + count + ", distinct ids " + own.size());
```

The check won't tell you which id was handed out twice. That's the price of keeping it
simple. Then again, it costs one addition per row.

💡 If the file is already sorted by id, you don't need a set for this at all. Equal ids
stand side by side, and it's enough to compare a row with the previous one. That's
what `hammerhall-data` does too
([`Integrity.java`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/Integrity.java#L34);
the quotes from it are translated here from Russian): "repeats are only ever
neighbors: compare with the previous row."

---

## Part 4. When the array doesn't fit either

### Sorted runs on disk

Eight bytes per id isn't much, until there are a billion ids: then you need eight
gigabytes. This is where an **external sort** helps. It sorts what doesn't fit in
memory as a whole, and keeps part of the work on disk.

Say only four ids fit in memory, and there are twelve of them:

```
a chunk from memory    sorted and written to disk
9  2  7  4        →    run 1:   2  4  7  9
8  4 11  1        →    run 2:   1  4  8 11
5 12  3 10        →    run 3:   3  5 10 12

merge             →    1  2  3  4  4  5  7  8  9 10 11 12
                                ↑  ↑
                          a repeat: side by side
```

Each chunk is sorted in memory and written to a file of its own, which is called a
**sorted run**. There's order inside a run, and none between runs. The **merge**
brings that order. All the runs are opened at once, and you look only at the first
number of each. The smallest one is taken, and the next number from the same run steps
into its place. The numbers come out in ascending order, and equal ones come one after
another.

During the merge, only a few numbers from each run are in memory. So you can check a
billion ids for repeats even in a small heap, as long as there's enough disk.

In `hammerhall-data`, the class that looks for repeats this way is
[`LongRuns`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/LongRuns.java#L18-L21),
and its run is 4 million keys, 32 MB. Here's how it's described: "a full array… is
sorted and flushed to disk as a run; at the end, the runs are merged, and equal
neighbors are a repeat."

Databases do the same thing. According to the documentation, a sort in Postgres that
has used up its `work_mem` memory writes temporary files to disk.

`velo` has no merge of its own. Its longest table is the rides, and the bitmap of
their ids takes up 16 KB.

### The reference came before its target

In `velo`, a rider is always written before their ride. In a big dataset, tables are
often written at the same time, and a reference can get ahead of the row it points to.
It's too early to say "there's no such id": it's still on its way.

In that case the reference is put aside. First in memory, and when too many have piled
up, on disk. What was put aside is checked once the second table is written to the
end. In `hammerhall-data`, the disk is handled by the class
[`LongSpill`](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/core/src/main/java/io/hammerhall/data/core/check/LongSpill.java#L14-L15),
which leaves up to 4 million references per foreign key in memory.

### What it costs

* **The ids of the target stay in memory anyway.** The external sort found the
  repeats, but each reference is easier to look up in a bitmap or an array. In the
  airline dataset, the keys of the tickets and flight segments take "≈ 4–4.5 GB"
  ([the dataset's description](https://github.com/Hammerhall/hammerhall-data/blob/64307aac97969f47fc25a85fa3c7eea08dc62de0/air/dataset.properties#L16-L18)),
  and it's given an 8 GB heap.
* **A set only answers "yes" or "no."** It won't give you a rider's name by id; for
  that you need a `Map` with all its packaging.
* **The check sees the id, not the meaning.** Write down rider 8's ride as rider 7's,
  and it will keep quiet: there is such a rider. Business rules are checked
  separately, and that's
  [Article 10](https://hammerhall.io/en/ledger/data/10-planted-dirt).

---

## Check yourself

Answer in your own words, out loud or on paper. If you can't, reread the section.

1. There are rides without a rider in the file, and not one program failed. How can
   you tell that the dataset is spoiled?
2. Why is the list of references taken from the schema instead of being written in the
   check itself?
3. Where do the 63 bytes per id in `HashSet<Long>` come from, if a `long` takes up
   eight?
4. How much memory will a bitmap take if there are only three ids: 1, 2, and
   200,000,000?
5. What will happen if you remove the limit check and simply write
   `dense.set((int) id)`?
6. Why shouldn't you go back and forth between `add` and `contains`?
7. An id was handed out twice. How did the check notice, if a set doesn't keep
   repeats?
8. Why do equal ids end up side by side after the runs are merged?

---

## What's next

[Article 9, "One dataset in three sizes"](https://hammerhall.io/en/ledger/data/9-three-sizes):
you don't build a hundred million rows for every small edit. You need a small dataset,
and you can't simply cut it out of the big one: the references are exactly what will
break.

## Sources

* [Java 25: BitSet](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/BitSet.html):
  how `size()` differs from `length()` and `cardinality()`;
* [Java 25: Arrays](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Arrays.html):
  what `binarySearch` promises and what it doesn't;
* [Java 25: HashMap](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/HashMap.html):
  why the table has spare cells; `HashSet` keeps its ids in one;
* [PostgreSQL: Foreign Keys](https://www.postgresql.org/docs/current/ddl-constraints.html#DDL-CONSTRAINTS-FK):
  the same references, but the database checks them;
* [PostgreSQL: work_mem](https://www.postgresql.org/docs/current/runtime-config-resource.html#GUC-WORK-MEM):
  when a sort moves to temporary files.

---

## The full example, with imports

This is the `velo` sandbox after Article 8. There are four new files: `IdSet`,
`RefCheck`, and the tests for them. Replace two more, `Column` and `Main`, completely.
The rest stays as it was after Article 7. `MeasureMemory.java` isn't included here: it
lives next to the project, not in it.

A set of ids, a bitmap and a sorted array:

```java
// src/main/java/example/velo/check/IdSet.java
package example.velo.check;

import java.util.Arrays;
import java.util.BitSet;

/**
 * A set of ids without {@code HashSet<Long>}. Dense non-negative ids (1, 2, 3…, as {@code Ids} hands them
 * out) are kept as a bitmap: one bit for each number from 0 to the largest, 100 million ids from 12.5 MB.
 * Others (negative, huge) go into a {@code long[]} array: it is sorted once, searched with a binary search,
 * and takes 8 bytes per id.
 *
 * <p>First all the {@link #add} calls, then {@link #contains}: the array is sorted on the first lookup.
 */
public final class IdSet {
    /** The limit of the bitmap: ids below it go into the bitmap; it won't grow beyond 32 MB. */
    static final long DENSE_LIMIT = 1L << 28;

    private final BitSet dense = new BitSet();
    private long[] others = new long[16];
    private int othersCount;
    private boolean sorted = true;

    public void add(long id) {
        if (id >= 0 && id < DENSE_LIMIT) {
            dense.set((int) id); // id < 2^28 fits into an int
            return;
        }
        if (othersCount == others.length) others = Arrays.copyOf(others, othersCount * 2); // grow twofold
        others[othersCount++] = id;
        sorted = false;
    }

    public boolean contains(long id) {
        if (id >= 0 && id < DENSE_LIMIT) return dense.get((int) id);
        sortOnce();
        // binarySearch looks only at the first othersCount cells; a result ≥ 0 means found
        return Arrays.binarySearch(others, 0, othersCount, id) >= 0;
    }

    /** How many distinct ids. */
    public long size() {
        sortOnce();
        return dense.cardinality() + othersCount;
    }

    /** A memory estimate, bytes: the bitmap (by the largest id) plus the array (by capacity, not count). */
    public long bytes() {
        return dense.size() / 8 + 8L * others.length;
    }

    /** Sorts the array and drops repeats: once, after a series of add calls. */
    private void sortOnce() {
        if (sorted) return;
        Arrays.sort(others, 0, othersCount);
        int w = 0;
        for (int i = 0; i < othersCount; i++) {
            if (w == 0 || others[i] != others[w - 1]) others[w++] = others[i]; // repeats are not copied
        }
        othersCount = w;
        sorted = true;
    }
}
```

The reference check, based on the schema description:

```java
// src/main/java/example/velo/check/RefCheck.java
package example.velo.check;

import example.velo.schema.Column;
import example.velo.schema.Table;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Every reference leads to a row: a ride has its bike, its rider, and both stations. Which columns are
 * references, it learns from the schema. Tables come in order: the target first, then those referring to it.
 */
public final class RefCheck {
    /** How many errors to keep in words: the first few are enough to see the cause. */
    private static final int SHOW = 5;

    private final Map<String, IdSet> ids = new HashMap<>();
    private final List<String> errors = new ArrayList<>();
    private long checked;
    private long broken;

    /** Checks a table and remembers its ids: the next tables will refer to them. */
    public <T> void table(Table<T> table, Iterable<T> rows) {
        Column<T> key = table.columns().getFirst();
        List<Column<T>> refs = table.columns().stream().filter(c -> c.ref() != null).toList();
        for (Column<T> c : refs) {
            if (!ids.containsKey(c.ref())) {
                throw new IllegalStateException(table.name() + ": table " + c.ref() + " is not checked yet");
            }
        }
        IdSet own = new IdSet();
        long count = 0;
        for (T row : rows) {
            own.add(key.number(row));
            count++;
            for (Column<T> c : refs) {
                checked++;
                long target = c.number(row);
                if (!ids.get(c.ref()).contains(target)) {
                    error(table.name() + " " + key.number(row) + ": " + c.name() + " = " + target + ", but "
                            + c.ref() + " has no such id");
                }
            }
        }
        // a set doesn't keep repeats: fewer distinct ids than rows means some id was given out twice
        if (own.size() != count) error(table.name() + ": rows " + count + ", distinct ids " + own.size());
        ids.put(table.name(), own);
    }

    private void error(String what) {
        broken++;
        if (errors.size() < SHOW) errors.add(what);
    }

    /** Stops the build if anything didn't add up. */
    public void orThrow() {
        if (broken > 0) throw new IllegalStateException("errors " + broken + ", the first ones: " + errors);
    }

    /** How many references were checked. */
    public long checked() {
        return checked;
    }

    /** How much memory the ids took, bytes. */
    public long bytes() {
        return ids.values().stream().mapToLong(IdSet::bytes).sum();
    }
}
```

The column description now has a `number` method:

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

    /** The value of an id column as a number: a key or a reference. */
    public long number(T row) {
        return ((Number) value.apply(row)).longValue(); // Integer and Long are both Numbers
    }
}
```

A check before each table is written:

```java
// src/main/java/example/velo/Main.java
package example.velo;

import example.velo.check.RefCheck;
import example.velo.gen.VeloData;
import example.velo.io.TsvGzWriter;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;

import java.io.IOException;
import java.nio.file.Path;
import java.util.List;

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

Tests:

```java
// src/test/java/example/velo/check/IdSetTest.java
package example.velo.check;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class IdSetTest {

    @Test
    void denseIdsGoToBitmap() {
        IdSet ids = new IdSet();
        for (long id = 1; id <= 1_000_000; id++) ids.add(id);
        assertThat(ids.contains(1)).isTrue();
        assertThat(ids.contains(1_000_000)).isTrue();
        assertThat(ids.contains(0)).isFalse();
        assertThat(ids.contains(1_000_001)).isFalse();
        assertThat(ids.size()).isEqualTo(1_000_000);
        // one bit per id: a million ids is about 131 KB (the bitmap doubles as it grows); in long[] it's 8 MB
        assertThat(ids.bytes()).isLessThan(150_000);
    }

    @Test
    void sparseIdsGoToSortedArray() {
        IdSet ids = new IdSet();
        long[] odd = {-7, 5_000_000_000L, Long.MAX_VALUE, IdSet.DENSE_LIMIT, -7}; // -7 twice
        for (long id : odd) ids.add(id);
        ids.add(42); // a dense one next to the others
        assertThat(ids.contains(-7)).isTrue();
        assertThat(ids.contains(5_000_000_000L)).isTrue();
        assertThat(ids.contains(Long.MAX_VALUE)).isTrue();
        assertThat(ids.contains(IdSet.DENSE_LIMIT)).isTrue();
        assertThat(ids.contains(42)).isTrue();
        assertThat(ids.contains(-8)).isFalse();
        assertThat(ids.contains(4_999_999_999L)).isFalse();
        assertThat(ids.size()).isEqualTo(5); // the repeated -7 doesn't count
    }

    @Test
    void addAfterSearchIsFoundToo() {
        IdSet ids = new IdSet();
        ids.add(-1);
        assertThat(ids.contains(-2)).isFalse(); // the array is sorted
        ids.add(-2);                            // and unsorted again
        assertThat(ids.contains(-2)).isTrue();
    }
}
```

```java
// src/test/java/example/velo/check/RefCheckTest.java
package example.velo.check;

import example.velo.gen.VeloData;
import example.velo.model.Rider;
import example.velo.schema.VeloSchema;
import example.velo.time.Period;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class RefCheckTest {
    private static final VeloData DATA =
            VeloData.generate(42, Period.VELO.withNow(LocalDate.of(2025, 11, 1)));

    private static RefCheck check(List<Rider> riders) {
        RefCheck refs = new RefCheck();
        refs.table(VeloSchema.STATION, DATA.stations());
        refs.table(VeloSchema.BIKE, DATA.bikes());
        refs.table(VeloSchema.RIDER, riders);
        refs.table(VeloSchema.RIDE, DATA.rides());
        return refs;
    }

    @Test
    void everyReferenceFindsItsRow() {
        RefCheck refs = check(DATA.riders());

        refs.orThrow(); // threw nothing, so everything adds up
        // a bike has one reference, a ride has four
        assertThat(refs.checked()).isEqualTo(DATA.bikes().size() + 4L * DATA.rides().size());
    }

    /** A rider was deleted, but their rides stayed: the check names both the ride and the column. */
    @Test
    void lostRiderIsNoticed() {
        List<Rider> riders = new ArrayList<>(DATA.riders());
        riders.remove(6); // the rider with id 7

        assertThatThrownBy(() -> check(riders).orThrow())
                .hasMessageContaining("rider_id = 7, but rider has no such id");
    }

    @Test
    void sameNumberTwiceIsNoticed() {
        List<Rider> riders = new ArrayList<>(DATA.riders());
        riders.add(riders.getFirst());

        assertThatThrownBy(() -> check(riders).orThrow()).hasMessageContaining("rider: rows");
    }

    @Test
    void targetGoesFirst() {
        assertThatThrownBy(() -> new RefCheck().table(VeloSchema.BIKE, DATA.bikes()))
                .hasMessage("bike: table station is not checked yet");
    }
}
```
