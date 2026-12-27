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
#
# Сайт не ответил (нет связи или 5xx) — это не «карты нет»: спрашиваем ещё, с паузами, до шести раз. 27.12 две
# сборки подряд покраснели из-за минутной потери связи по дороге от GitHub, а сайт в это время работал. Так и не
# ответил — код 1, даже если остальные карты на месте: охрана по половине адресов хуже красной сборки.
set -euo pipefail

SITE=https://hammerhall.io                 # адреса в картах — всегда этого сайта
FROM=${LEDGER_SITE:-$SITE}                 # откуда читать карты; другое — только для проверки скрипта
read -ra PAUSES <<<"${LEDGER_PAUSES:-15 30 45 60 60}"   # секунды между попытками; другое — только для проверки
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

# Код ответа карты; тело — в $W/map.xml.
ask() {
    local code pause
    for pause in "${PAUSES[@]}" last; do
        code=$(curl -sS --connect-timeout 10 --max-time 20 -o "$W/map.xml" -w '%{http_code}' "$FROM$1" 2>/dev/null) || code=000
        case "$code" in 000|5??) ;; *) break ;; esac
        [ "$pause" = last ] && break
        echo "$1: сайт не ответил ($code), спрошу ещё через $pause с" >&2
        sleep "$pause"
    done
    echo "$code"
}

got=0
: > "$W/locs"
for map in /ledger/sitemap.xml /en/ledger/sitemap.xml /sitemap.xml; do
    code=$(ask "$map")
    case "$code" in 000|5??) echo "сайт так и не ответил ($code): $FROM$map — без его адресов охрана вышедших страниц не работает" >&2; exit 1 ;; esac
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
