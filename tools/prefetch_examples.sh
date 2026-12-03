#!/usr/bin/env bash
# Качает всё, что Maven берёт для примеров статей, — один раз, одной машиной, в ~/.m2/repository.
#
# Зачем (03.12): примеры идут параллельно, по задаче на пример, и на чистой машине каждая задача
# качала Spring Boot с Maven Central сама — десятки задач разом, с общих адресов GitHub. Central
# на такое отвечает 429 Too Many Requests (https://central.sonatype.org/faq/429-error/), и пример
# краснеет не по своей вине. Совет Central — не повторять настойчивее, а не качать одно и то же
# заново. Поэтому examples.yml кладёт ~/.m2/repository после этого скрипта в кэш GitHub, а задачи
# примеров берут его оттуда и работают с Maven без сети (EXAMPLES_MAVEN_OFFLINE=1 в run_examples.sh).
#
# Качается: для каждого разного pom.xml — зависимости, плагины и провайдер surefire; потом всё, что
# проверки статей берут у Maven сверх pom.xml, — по списку examples/prefetch-extras.txt.
#
# Сначала разложить примеры: python3 tools/extract_examples.py
# Запуск из корня репозитория: bash tools/prefetch_examples.sh
#
# Красный — только если Maven не смог скачать зависимости проекта и плагинов. Ошибки кода
# примеров здесь не красят: это дело задач примеров, у каждой — своя.
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD="${EXAMPLES_BUILD:-$ROOT/build/examples}"
LOGS="${PREFETCH_LOGS:-$ROOT/build/prefetch}"

if [ ! -d "$BUILD" ]; then
    echo "Нет $BUILD — сначала: python3 tools/extract_examples.py" >&2
    exit 2
fi
mkdir -p "$LOGS"

# Примеров больше, чем разных pom.xml: многие стоят на одном проекте. Одинаковый pom — один проход.
mapfile -t poms < <(find "$BUILD" -name pom.xml -not -path '*/target/*' | LC_ALL=C sort)
declare -A seen
dirs=()
for pom in "${poms[@]}"; do
    sum=$(sha256sum "$pom" | cut -d' ' -f1)
    [ -n "${seen[$sum]:-}" ] && continue
    seen[$sum]=1
    dirs+=("$(dirname "$pom")")
done
echo "Примеров: ${#poms[@]}, разных pom.xml: ${#dirs[@]}"

# go-offline — зависимости проекта, плагины и их зависимости. Ещё один прогон verify без тестов
# берёт то, что плагины докачивают только при запуске (провайдер surefire для JUnit); его исход
# не важен — код примера может и не собраться, проверяют это задачи примеров.
# Проверено 03.12: после этого скрипта все вызовы Maven 42 примеров и их проверок проходят с mvn -o —
# Maven не попросил ни одного файла сверх скачанного. Мимо кэша — только docker build статьи 06:
# его Dockerfile (текст статьи) запускает mvnw внутри контейнера, и тот качает сам.
# Без повторов (03.12): Central отказывает машине GitHub с 429 целиком, повторы через минуту только
# добавляют запросов и растягивали провал до 40 минут. Первая неудача — стоп; Re-run — другая машина.
mvn_once() {  # mvn_once <папка> <журнал> <аргументы mvn…> — 0, если прошло
    local dir=$1 log=$2
    shift 2
    (cd "$dir" && mvn -B -ntp "$@") >"$log" 2>&1
}
stop() {  # stop <что> <журнал> — сказать, что не скачалось и почему, и выйти
    echo "  ❌ $1 — Maven не скачал:"
    errors "$2"
    if grep -qE 'status code: 429|HTTP Status: 429|Too Many Requests' "$2"; then
        echo "::error::Maven Central ответил 429 Too Many Requests этой машине — Re-run failed jobs: будет другая машина"
    else
        echo "::error::$1: Maven не скачал — строки выше"
    fi
    exit 1
}
fetch() {  # fetch <папка проекта> <журнал> — 0, если зависимости скачаны
    local dir=$1 log=$2
    mvn_once "$dir" "$log" dependency:go-offline || return 1
    # Фильтр — на метод, которого нет: классы тестов находятся (иначе surefire не берёт
    # провайдер), а не запускается ни один тест — Docker и время не нужны.
    (cd "$dir" && mvn -B -ntp verify '-Dtest=*#prefetchNoSuchMethod' -Dsurefire.failIfNoSpecifiedTests=false) \
        >"$log.verify" 2>&1 || true
}
errors() {  # errors <журнал> — строки ошибок Maven без общих советов
    grep -E '^\[ERROR\]' "$1" | grep -vE 'BUILD FAILURE|To see the full stack|Re-run Maven|For more information|Help 1|^\[ERROR\] *$' \
        | head -n 8 | sed 's/^/      /'
}

for dir in "${dirs[@]}"; do
    name=${dir#"$BUILD"/}
    log="$LOGS/$(echo "$name" | tr '/' '_').log"
    start=$SECONDS
    fetch "$dir" "$log" || stop "$name" "$log"
    echo "  ✅ $name ($((SECONDS - start)) с)"
done

# Что проверки статей берут у Maven сверх pom.xml: одна строка — аргументы mvn, выполняются в первом
# проекте. Без оболочки: строка делится по пробелам, ни $(…), ни кавычек.
EXTRAS="${PREFETCH_EXTRAS:-$ROOT/examples/prefetch-extras.txt}"
extras=0
if [ -f "$EXTRAS" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        line=${line%%#*}
        read -ra args <<<"$line"
        [ "${#args[@]}" -gt 0 ] || continue
        extras=$((extras + 1))
        log="$LOGS/extra-$extras.log"
        mvn_once "${dirs[0]}" "$log" "${args[@]}" || stop "${args[*]} (examples/prefetch-extras.txt)" "$log"
        echo "  ✅ ${args[*]}"
    done <"$EXTRAS"
fi
echo "Сверх pom.xml — строк: $extras"

# Отметки неудачных загрузок в кэш не берём: по ним Maven в задаче примера даже не попробовал бы скачать.
find "$HOME/.m2/repository" -name '*.lastUpdated' -delete 2>/dev/null || true
echo "Локальный репозиторий: $(du -sh "$HOME/.m2/repository" 2>/dev/null | cut -f1), файлов $(find "$HOME/.m2/repository" -type f 2>/dev/null | wc -l)"
echo "Зависимости всех примеров — в ~/.m2/repository."
