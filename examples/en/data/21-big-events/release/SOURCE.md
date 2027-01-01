# velo — Olkhovsk bike share data

A sample dataset: the stations, bikes, riders, and rides of a city bike share. The city, the bike share,
the people, and the names are invented; any resemblance is a coincidence.

## What's inside

| file | what | where from |
|---|---|---|
| `station.tsv.gz` | bike share stations | input: the city's open data, a snapshot |
| `bike.tsv.gz` | bikes | the `velo` generator |
| `rider.tsv.gz` | riders | the `velo` generator |
| `ride.tsv.gz` | rides | the `velo` generator |
| `home.tsv.gz` | where each bike belonged, and when | the `velo` generator |
| `calendar.tsv.gz` | work calendar, day by day | input: the law and government resolutions, a snapshot |
| `message.tsv.gz` | what the stations said about themselves, whole JSON | the `velo` generator |
| `ping.tsv.gz` | pings from bikes on the move, one a minute | the `velo` generator |

## New in velo-data-v2

The tables of the first version are the same down to the last row: same names, columns, and content checksums.
New: `home`, `calendar`, `message`, and `ping`. Queries written for the first version answer as before.

## Where the data comes from

Everything except the stations was made by the `velo` generator: a program, not someone else's database or
living people. The stations are taken from the city's open data, unchanged. The build reads them only from
the snapshot in the repository and never goes online.

The calendar is real, and it is Russian: the holidays come from Article 112 of the Labor Code, and the moved
days off from government resolutions No. 1335 (for 2025), No. 1466 (2026), and No. 1187 (2027). Every such day
names its basis. The list was made for this dataset, as of December 1, 2026; 2028 has no moved days in it yet.

## Sizes

| table | small | medium | full |
|---|--:|--:|--:|
| `station` | 16 | 16 | 16 |
| `bike` | 200 | 200 | 200 |
| `rider` | 69 | 688 | 6875 |
| `ride` | 1209 | 11875 | 111632 |
| `home` | 294 | 294 | 294 |
| `calendar` | 638 | 638 | 638 |
| `message` | 6816 | 6816 | 6816 |
| `ping` | 29460 | 290840 | 2741539 |

Stations with their messages, bikes, home stations, and the calendar are the same in every size; riders, rides, and pings in `small` are about a hundredth of `full`,
in `medium` a tenth.

## Careful

The rides contain deliberate errors: real data is never clean. Which ones and how many, we don't say:
finding them is up to you.

## Attribution

- Vélo Stations, Olkhovsk Open Data Portal — https://opendata.example.org/olkhovsk/bike-stations; license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)

## License

Generated data (`bike`, `rider`, `ride`, `home`, `calendar`, `message`, `ping`) is CC0 1.0: use it anywhere, paid work included, with no need
to credit us. The stations (`station`) are CC BY 4.0 and belong to their author: if you use them, credit
the author as above. The text is in `LICENSE`.
