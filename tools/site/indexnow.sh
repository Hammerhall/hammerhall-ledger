#!/usr/bin/env bash
# IndexNow — сообщить поисковикам, какие страницы раздела появились, изменились или пропали.
#
#   bash tools/site/indexnow.sh diff <собранная папка> <файл адресов с сайта> > changed.txt   # ДО выкладки
#   bash tools/site/indexnow.sh send changed.txt                                            # ПОСЛЕ выкладки
#
# ═══════════════════════════════════════════════════════════════════════════
#  ЗАЧЕМ (08.10)
#
#  Раздел /ledger открыт 02.10, а Яндекс его не находил: на раздел никто не ссылался, и робот узнавал
#  о страницах только из карты — когда доходил до неё сам. IndexNow — протокол Яндекса, Bing и других:
#  сайт сам говорит «эти адреса поменялись», и новая статья не ждёт обхода. Шлём Яндексу; участники
#  протокола передают адреса друг другу.
#
#  🔑 Что поменялось, видно только ДО выкладки: страницы раздела в репозитории не лежат (собираются
#  конвейером, 03.12), поэтому diff сравнивает каждую собранную страницу с той, что сейчас на сайте,
#  и добавляет адреса, которых в сборке больше нет. Протокол принимает и пропавший адрес: поисковик
#  сходит, не найдёт страницу раздела и уберёт её из выдачи.
#
#  🔑 Ключ — НЕ секрет: он лежит открытым файлом в корне сайта (https://hammerhall.io/<ключ>.txt),
#  так поисковик убеждается, что уведомление прислал владелец. Файл ключа — у сайта.
#
#  ⚠️ Только страницы (index.html), без картинок и стилей: лишние адреса протокол просит не слать.
#  Проба: INDEXNOW_DRY_RUN=1 … send — печатает запрос и ничего не отправляет.
# ═══════════════════════════════════════════════════════════════════════════
set -euo pipefail

HOST=hammerhall.io
SITE=https://$HOST
FROM=${LEDGER_SITE:-$SITE}     # откуда читать страницы для сравнения; другое — только для проверки скрипта
KEY=58fe1cb7883b452087a12bb5331dfd43
ENDPOINT=https://yandex.com/indexnow

case "${1:-}" in
    diff)
        out=${2:?"нужна собранная папка"}; live=${3:?"нужен файл адресов с сайта (published.sh)"}
        W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
        : > "$W/built"
        # Собранные страницы: <папка>/ledger/articles/4-web/index.html → https://hammerhall.io/ledger/articles/4-web
        (cd "$out" && find . -name index.html -type f) | LC_ALL=C sort | while IFS= read -r f; do
            path=${f#.}; path=${path%/index.html}
            echo "$SITE$path" >> "$W/built"
            code=$(curl -sS --max-time 20 -o "$W/page" -w '%{http_code}' "$FROM$path" 2>/dev/null || echo 000)
            if [ "$code" != 200 ] || ! cmp -s "$W/page" "$out/$f"; then
                echo "$SITE$path"
            fi
        done
        # Адреса с сайта, которых в сборке нет, — пропавшие.
        LC_ALL=C sort -u "$W/built" -o "$W/built"
        LC_ALL=C sort -u "$live" | LC_ALL=C comm -23 - "$W/built"
        ;;
    send)
        list=${2:?"нужен файл адресов (indexnow.sh diff)"}
        urls=()
        while IFS= read -r u; do
            [ -n "$u" ] || continue
            [[ "$u" =~ ^https://hammerhall\.io(/[a-z]{2})?/ledger(/[a-z0-9-]+)*$ ]] || { echo "не адрес раздела: $u" >&2; exit 1; }
            urls+=("$u")
        done < "$list"
        if [ ${#urls[@]} -eq 0 ]; then
            echo "страницы раздела не менялись — поисковикам сообщать нечего"
            exit 0
        fi
        # JSON руками: адреса проверены выше — ни кавычек, ни обратных слешей в них нет.
        joined=$(printf '"%s",' "${urls[@]}")
        payload=$(printf '{"host":"%s","key":"%s","keyLocation":"%s/%s.txt","urlList":[%s]}' \
            "$HOST" "$KEY" "$SITE" "$KEY" "${joined%,}")
        echo "IndexNow: ${#urls[@]} адрес(а/ов)"
        printf '  %s\n' "${urls[@]}"
        if [ "${INDEXNOW_DRY_RUN:-}" = 1 ]; then
            echo "$payload"
            exit 0
        fi
        # 200 и 202 — принято; 403 — ключ не совпал с файлом, 422 — адрес не с этого сайта, 429 — часто.
        code=$(curl -sS --max-time 20 -o /dev/null -w '%{http_code}' -X POST "$ENDPOINT" \
            -H 'Content-Type: application/json; charset=utf-8' --data "$payload")
        case "$code" in
            200|202) echo "✅ IndexNow принял ($code)" ;;
            *)       echo "❌ IndexNow ответил $code"; exit 1 ;;
        esac
        ;;
    *)
        echo "умею: diff <собранная папка> <адреса с сайта> | send <файл адресов>" >&2
        exit 2
        ;;
esac
