#!/usr/bin/env bash
# Адреса раздела, которые собирает прошлый main: строка — полный адрес.
#
#   bash tools/site/base_pages.sh [коммит] > published.txt      # без коммита — HEAD^1
#   python3 tools/site/build.py --published published.txt
#
# 🔴 Зачем: сборка в конвейере идёт в пустую папку, и «страница уже на сайте» она видит только так. Без этого
# опечатка в имени файла молча сняла бы вышедший текст с адреса (README, «Собрать»).
#
# Почему не с сайта: сборке он не нужен, а дорога от машин GitHub до него рвётся. 31.12 две сборки из четырёх
# покраснели, не дождавшись карты сайта, хотя сайт работал. Прошлый main знает те же адреса: на сайт попадает только
# то, что в нём. HEAD^1 — верхушка main и у пробного слияния пул-реквеста, и у пуша в main.
#
# Собирает прошлый main его же сборщиком, поэтому нужны LEDGER_LEGAL, pandoc и node_modules — как самой сборке.
set -euo pipefail

S=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$S/../.." && pwd)
PY=${PYTHON:-python3}
base=$(git -C "$R" rev-parse --verify -q "${1:-HEAD^1}^{commit}") || {
    echo "::error::нет коммита ${1:-HEAD^1}: у checkout нужен fetch-depth: 2 — без прошлого main охрана вышедших страниц не работает" >&2
    exit 1
}
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

mkdir "$W/main"
git -C "$R" archive "$base" | tar -xf - -C "$W/main"
ln -s "$S/node_modules" "$W/main/tools/site/node_modules"
"$PY" "$W/main/tools/site/build.py" --out "$W/out" > "$W/log" 2>&1 || {
    tail -n 20 "$W/log" >&2
    echo "::error::прошлый main (${base:0:7}) не собрался — его адреса неизвестны, сборку не пускаю" >&2
    exit 1
}

find "$W/out" -name sitemap.xml -exec cat {} + > "$W/maps"
{ grep -o '<loc>[^<]*</loc>' "$W/maps" || true; } | sed 's#^<loc>##; s#</loc>$##' | LC_ALL=C sort -u > "$W/list"
[ -s "$W/list" ] || { echo "::error::в картах прошлого main нет ни одного адреса — сборку не пускаю" >&2; exit 1; }
cat "$W/list"
