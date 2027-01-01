# Hammerhall Ledger — English edition

[![Build and article examples](https://github.com/Hammerhall/hammerhall-ledger/actions/workflows/site.yml/badge.svg?branch=main)](https://github.com/Hammerhall/hammerhall-ledger/actions/workflows/site.yml)

Articles for newcomers to Java from Hammerhall. The English edition so far: the
"From Java to Spring Boot" cycle, the "From Red to Green" series on tests, the
Assurance series on pull request checks, and the Dataset Factory series on
datasets; more cycles follow.

**Easier to read on the site → [hammerhall.io/en/ledger](https://hammerhall.io/en/ledger)**

The same texts live here in Markdown. Links inside the articles lead to
the site. The code from the articles is in [`examples/en/`](../examples/en/):
every CI run builds it and runs its tests.

Russian edition → [README.md](../README.md).

---

# Dataset Factory

How to make your own dataset: take someone else's data by its license, make up
the rest, check it, and publish it. The techniques come from the open repository
[hammerhall-data](https://github.com/Hammerhall/hammerhall-data), and the
example is made for the articles: the `velo` sandbox, a data generator for an
invented bike share, in Java 25, without Spring. It grows from article to
article.

## Make Your Own Database

From the license of someone else's dataset to your own Postgres database, ready
to hand over.

| # | Article | Text | Code |
|---|---|---|---|
| 1 | [Why make your own data: dataset licenses and the word NonCommercial](https://hammerhall.io/en/ledger/data/1-why-own-data) | [md](data/01-why-own-data.md) | [example](../examples/en/data/01-why-own-data) |
| 2 | [Source snapshots: why an old report stopped matching, and what sha256 has to do with it](https://hammerhall.io/en/ledger/data/2-source-snapshot) | [md](data/02-source-snapshot.md) | [example](../examples/en/data/02-source-snapshot) |
| 3 | [One schema definition: CREATE TABLE, a TSV file, and a test that catches schema drift](https://hammerhall.io/en/ledger/data/3-one-schema) | [md](data/03-one-schema.md) | [example](../examples/en/data/03-one-schema) |
| 4 | [Repeatable randomness: seeds and a test data generator in Java](https://hammerhall.io/en/ledger/data/4-repeatable-randomness) | [md](data/04-repeatable-randomness.md) | [example](../examples/en/data/04-repeatable-randomness) |
| 5 | [Content, not bytes: why the same data gives a different sha256](https://hammerhall.io/en/ledger/data/5-content-not-bytes) | [md](data/05-content-not-bytes.md) | [example](../examples/en/data/05-content-not-bytes) |
| 6 | [IDs that don't shift: stable ids for a growing dataset](https://hammerhall.io/en/ledger/data/6-stable-ids) | [md](data/06-stable-ids.md) | [example](../examples/en/data/06-stable-ids) |
| 7 | [Realistic test data: seasons, weekdays, and prices](https://hammerhall.io/en/ledger/data/7-plausible-data) | [md](data/07-plausible-data.md) | [example](../examples/en/data/07-plausible-data) |
| 8 | [References across hundreds of millions of rows: how to check foreign keys without running out of memory](https://hammerhall.io/en/ledger/data/8-references-at-scale) | [md](data/08-references-at-scale.md) | [example](../examples/en/data/08-references-at-scale) |
| 9 | [One dataset in three sizes: green on small test data, broken on the full set](https://hammerhall.io/en/ledger/data/9-three-sizes) | [md](data/09-three-sizes.md) | [example](../examples/en/data/09-three-sizes) |
| 10 | [Dirty data on purpose: why to plant errors in test data, and how not to spoil the rest](https://hammerhall.io/en/ledger/data/10-planted-dirt) | [md](data/10-planted-dirt.md) | [example](../examples/en/data/10-planted-dirt) |
| 11 | [Passport, inputs, and a dataset graph: how sha256 tells you someone else's data has changed](https://hammerhall.io/en/ledger/data/11-passport-and-inputs) | [md](data/11-passport-and-inputs.md) | [example](../examples/en/data/11-passport-and-inputs) |
| 12 | [Releases: how to split a file over 2 GiB for GitHub Releases and put it back together](https://hammerhall.io/en/ledger/data/12-release) | [md](data/12-release.md) | [example](../examples/en/data/12-release) |
| 13 | [Checks after the download: why a manifest isn't enough, and how to load a dataset into Postgres](https://hammerhall.io/en/ledger/data/13-check-after-download) | [md](data/13-check-after-download.md) | [example](../examples/en/data/13-check-after-download) |
| 14 | [Names that don't exist: made-up people in test data and internal names in a release](https://hammerhall.io/en/ledger/data/14-names-that-dont-exist) | [md](data/14-names-that-dont-exist.md) | [example](../examples/en/data/14-names-that-dont-exist) |
| 15 | [Spec, code, and a contract test: why a dataset's description lies and how to catch it](https://hammerhall.io/en/ledger/data/15-spec-code-reconcile) | [md](data/15-spec-code-reconcile.md) | [example](../examples/en/data/15-spec-code-reconcile) |

## When Data Changes

The database is loaded, and the next day something in it has changed.

| # | Article | Text | Code |
|---|---|---|---|
| 16 | [Change history: why `UPDATE` rewrites the past](https://hammerhall.io/en/ledger/data/16-history) | [md](data/16-history.md) | [example](../examples/en/data/16-history) |
| 17 | [The change log: keeping a database copy in sync without nightly reloads](https://hammerhall.io/en/ledger/data/17-change-log) | [md](data/17-change-log.md) | [example](../examples/en/data/17-change-log) |
| 18 | [One database for several datasets: schemas and the keys between them](https://hammerhall.io/en/ledger/data/18-one-database) | [md](data/18-one-database.md) | [example](../examples/en/data/18-one-database) |
| 19 | [Work calendar: why you can't compute a working Saturday](https://hammerhall.io/en/ledger/data/19-work-calendar) | [md](data/19-work-calendar.md) | [example](../examples/en/data/19-work-calendar) |
| 20 | [Raw responses in JSONB: what to keep whole and what to put into columns](https://hammerhall.io/en/ledger/data/20-raw-json) | [md](data/20-raw-json.md) | [example](../examples/en/data/20-raw-json) |
| 21 | [A table that doesn't fit in memory: a stream in Java and partitions in Postgres](https://hammerhall.io/en/ledger/data/21-big-events) | [md](data/21-big-events.md) | [example](../examples/en/data/21-big-events) |

---

# Assurance

How to keep order in the world where the code lives: pull request checks you
can trust. The example is a city whose gate looks at what's being delivered to
its shops: the `vorota` sandbox, with rules in Java 25. Every rule has a bad
sample, and every run checks that the rule goes red on it.

## A Check You Can Trust

The checks that stand between a pull request and `main`, and how to know that
their green is real.

| # | Article | Text | Code |
|---|---|---|---|
| 1 | [Check first, then merge: required status checks on GitHub](https://hammerhall.io/en/ledger/assurance/1-check-before-merge) | [md](assurance/01-check-before-merge.md) | [example](../examples/en/assurance/01-check-before-merge) |
| 2 | [A check that never fails: continue-on-error, tee, and three more causes](https://hammerhall.io/en/ledger/assurance/2-check-that-never-fails) | [md](assurance/02-check-that-never-fails.md) | [example](../examples/en/assurance/02-check-that-never-fails) |
| 3 | [A check is a dependency too: pin a reusable workflow to a SHA, not a tag](https://hammerhall.io/en/ledger/assurance/3-gates-as-dependency) | [md](assurance/03-gates-as-dependency.md) | [example](../examples/en/assurance/03-gates-as-dependency) |
| 4 | [How much access a check needs: `permissions`, `GITHUB_TOKEN`, and a 403](https://hammerhall.io/en/ledger/assurance/4-token-rights) | [md](assurance/04-token-rights.md) | [example](../examples/en/assurance/04-token-rights) |
| 5 | [Pin GitHub Actions to a full SHA, and add a lockfile](https://hammerhall.io/en/ledger/assurance/5-pinned-actions) | [md](assurance/05-pinned-actions.md) | [example](../examples/en/assurance/05-pinned-actions) |
| 6 | [A secret "deleted" in the next layer: what stays in a Docker image](https://hammerhall.io/en/ledger/assurance/6-secret-in-a-layer) | [md](assurance/06-secret-in-a-layer.md) | [example](../examples/en/assurance/06-secret-in-a-layer) |
| 7 | [Where your Maven came from: `mvnw`, a checksum, and a mirror](https://hammerhall.io/en/ledger/assurance/7-build-wrapper) | [md](assurance/07-build-wrapper.md) | [example](../examples/en/assurance/07-build-wrapper) |
| 8 | [The scan looked at yesterday's image: Docker cache and outdated packages](https://hammerhall.io/en/ledger/assurance/8-stale-layer) | [md](assurance/08-stale-layer.md) | [example](../examples/en/assurance/08-stale-layer) |

## Cargo and Keys

What arrives in the build together with your code, and how not to lose the keys
to the warehouses.

| # | Article | Text | Code |
|---|---|---|---|
| 9 | [The license nobody read: third-party code in a Maven build](https://hammerhall.io/en/ledger/assurance/9-dependency-license) | [md](assurance/09-dependency-license.md) | [example](../examples/en/assurance/09-dependency-license) |
| 10 | [Your own API key format: a prefix, a checksum, and a rule for a secret scanner](https://hammerhall.io/en/ledger/assurance/10-key-format) | [md](assurance/10-key-format.md) | [example](../examples/en/assurance/10-key-format) |
| 11 | [Two secret scanners: how to compare them on your own samples and not fool yourself](https://hammerhall.io/en/ledger/assurance/11-two-scanners) | [md](assurance/11-two-scanners.md) | [example](../examples/en/assurance/11-two-scanners) |
| 12 | [The scanner missed a vulnerable jar: the name inside and the Maven coordinates](https://hammerhall.io/en/ledger/assurance/12-two-names) | [md](assurance/12-two-names.md) | [example](../examples/en/assurance/12-two-names) |

## When the Build Lies

Red that isn't the code's fault, and green you can't trust yet.

| # | Article | Text | Code |
|---|---|---|---|
| 13 | [The test database didn't start in time: is it your code or the runner?](https://hammerhall.io/en/ledger/assurance/13-code-or-runner) | [md](assurance/13-code-or-runner.md) | [example](../examples/en/assurance/13-code-or-runner) |
| 14 | [The build is green, but the tests never ran: `skipTests`, a threshold, and a line in `pom.xml`](https://hammerhall.io/en/ledger/assurance/14-softer-build) | [md](assurance/14-softer-build.md) | [example](../examples/en/assurance/14-softer-build) |
| 15 | [A migration edited after the fact: Flyway, checksum mismatch, and a check before the merge](https://hammerhall.io/en/ledger/assurance/15-past-migrations) | [md](assurance/15-past-migrations.md) | [example](../examples/en/assurance/15-past-migrations) |

---

# Bootcamp / Lab

How Hammerhall teams write code: the bootcamp works in public repositories,
the lab in private ones. The "From … to …" series cover what a newcomer
needs before their first task. Read the articles in order: they share one
example that grows from article to article, the example project "Game Day".

## From Java to Spring Boot

What to know before Spring, why you need it at all, how Spring Boot 4
works, how an application stores data and answers over HTTP.

| # | Article | Text | Code |
|---|---|---|---|
| 0 | [What to know before Spring](https://hammerhall.io/en/ledger/articles/0-before-spring) | [md](articles/00-before-spring.md) | [example](../examples/en/articles/00-before-spring) |
| 1 | [Why Spring](https://hammerhall.io/en/ledger/articles/1-why-spring) | [md](articles/01-why-spring.md) | [example](../examples/en/articles/01-why-spring) |
| 2 | [Spring Boot 4 for absolute beginners](https://hammerhall.io/en/ledger/articles/2-spring-boot-4) | [md](articles/02-spring-boot-4.md) | [example](../examples/en/articles/02-spring-boot-4) |
| 3a | [Data, part 1: a table and a migration](https://hammerhall.io/en/ledger/articles/3a-table-and-migration) | [md](articles/03a-table-and-migration.md) | [example](../examples/en/articles/03a-table-and-migration) |
| 3b | [Data, part 2: entity, repository, transaction](https://hammerhall.io/en/ledger/articles/3b-entity-and-transaction) | [md](articles/03b-entity-and-transaction.md) | [example](../examples/en/articles/03b-entity-and-transaction) |
| 4 | [Your first endpoint: how an application answers over HTTP](https://hammerhall.io/en/ledger/articles/4-web) | [md](articles/04-web.md) | [example](../examples/en/articles/04-web) |
| 5 | [The full endpoint: layers, access, paging, tests on every layer](https://hammerhall.io/en/ledger/articles/5-full-endpoint) | [md](articles/05-full-endpoint.md) | [example](../examples/en/articles/05-full-endpoint) |

## From Red to Green

How to work with tests on a project: writing them, reading a red build,
and trusting a green test only if you've seen it red.

| # | Article | Text | Code |
|---|---|---|---|
| 1 | [Why tests, and what the project expects from you](https://hammerhall.io/en/ledger/testing/1-why-tests) | [md](testing/01-why-tests.md) | [example](../examples/en/testing/01-why-tests) |
| 2 | [Your first unit test: from an empty file to a green report](https://hammerhall.io/en/ledger/testing/2-first-test) | [md](testing/02-first-test.md) | [example](../examples/en/testing/02-first-test) |
| 3 | [The test went red: what to do](https://hammerhall.io/en/ledger/testing/3-red-test) | [md](testing/03-red-test.md) | [example](../examples/en/testing/03-red-test) |
| 4 | [Which cases to test](https://hammerhall.io/en/ledger/testing/4-which-cases) | [md](testing/04-which-cases.md) | [example](../examples/en/testing/04-which-cases) |
| 5 | [A test that checks nothing](https://hammerhall.io/en/ledger/testing/5-test-that-checks-nothing) | [md](testing/05-test-that-checks-nothing.md) | [example](../examples/en/testing/05-test-that-checks-nothing) |
| 6 | [When your code is surrounded by other code](https://hammerhall.io/en/ledger/testing/6-stubs) | [md](testing/06-stubs.md) | [example](../examples/en/testing/06-stubs) |
| 7 | [A test with a real database](https://hammerhall.io/en/ledger/testing/7-real-database) | [md](testing/07-real-database.md) | [example](../examples/en/testing/07-real-database) |

Coming in English: "From Spring to a System" (6–11), "From a System to
the Business" (12–18), the "Streams, Step by Step" series and the rest
of the library. Until then, links to those texts lead to the Russian pages.

## New articles

Texts appear here on the day they go live on the site. Star ⭐ the
repository and press Watch to catch new ones.

## License

Texts — [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/):
share and adapt with attribution, not for sale, under the same terms.
Code from the articles and examples — [MIT](../LICENSE-CODE). Details —
[LICENSE.md](../LICENSE.md).
