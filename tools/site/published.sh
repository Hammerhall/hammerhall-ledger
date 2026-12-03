#!/usr/bin/env bash
# Адреса раздела, которые уже на сайте, — из живых карт: строка — полный адрес.
#
#   bash tools/site/published.sh > published.txt
#   python3 tools/site/build.py --published published.txt
#
# 🔴 Зачем: сборка в конвейере идёт в пустую папку, и «страница уже на сайте» она видит только
# так. Без этого опечатка в имени файла молча сняла бы вышедший текст с адреса (README, «Собрать»).
#
# Карты — /ledger/sitemap.xml и /en/ledger/sitemap.xml (с 03.12); пока их нет — общая карта сайта.
# Ни одна карта не прочиталась — код 1: без адресов охрана не работает, и сборка не должна идти.
set -euo pipefail

SITE=https://hammerhall.io                 # адреса в картах — всегда этого сайта
FROM=${LEDGER_SITE:-$SITE}                 # откуда читать карты; другое — только для проверки скрипта
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

got=0
: > "$W/locs"
for map in /ledger/sitemap.xml /en/ledger/sitemap.xml /sitemap.xml; do
    code=$(curl -sS --max-time 20 -o "$W/map.xml" -w '%{http_code}' "$FROM$map" 2>/dev/null || echo 000)
    [ "$code" = 200 ] || continue
    got=$((got + 1))
    # Ответ — в файл, потом grep по файлу: без `curl | grep` под pipefail.
    { grep -o '<loc>[^<]*</loc>' "$W/map.xml" || true; } | sed 's#^<loc>##; s#</loc>$##' >> "$W/locs"
done
[ "$got" -gt 0 ] || { echo "ни одна карта сайта не прочиталась ($FROM) — охрана вышедших страниц без адресов не работает" >&2; exit 1; }

site_re=${SITE//./\\.}
{ grep -E "^${site_re}(/[a-z]{2})?/ledger(/[a-z0-9-]+)*$" "$W/locs" || true; } | LC_ALL=C sort -u > "$W/ledger"
[ -s "$W/ledger" ] || { echo "в картах сайта нет ни одного адреса раздела — что-то не то, сборку не пускаю" >&2; exit 1; }
cat "$W/ledger"
