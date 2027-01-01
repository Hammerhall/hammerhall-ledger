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

## Where the data comes from

Everything except the stations was made by the `velo` generator: a program, not someone else's database or
living people. The stations are taken from the city's open data, unchanged. The build reads them only from
the snapshot in the repository and never goes online.

## Sizes

| table | small | medium | full |
|---|--:|--:|--:|
| `station` | 16 | 16 | 16 |
| `bike` | 200 | 200 | 200 |
| `rider` | 69 | 688 | 6875 |
| `ride` | 1209 | 11875 | 111632 |
| `home` | 294 | 294 | 294 |

Stations, bikes, and their home stations are the same in every size; riders and rides in `small` are about a hundredth of `full`,
in `medium` a tenth.

## Careful

The rides contain deliberate errors: real data is never clean. Which ones and how many, we don't say:
finding them is up to you.

## Attribution

- Vélo Stations, Olkhovsk Open Data Portal — https://opendata.example.org/olkhovsk/bike-stations; license CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)

## License

Generated data (`bike`, `rider`, `ride`, `home`) is CC0 1.0: use it anywhere, paid work included, with no need
to credit us. The stations (`station`) are CC BY 4.0 and belong to their author: if you use them, credit
the author as above. The text is in `LICENSE`.
