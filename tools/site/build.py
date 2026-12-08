#!/usr/bin/env python3
"""
Iron Ledger — сборка раздела hammerhall.io/ledger. Живёт в hammerhall-ledger, рядом с текстами (с 03.12).

Тексты пишутся в Markdown — <рубрика>/<NN>-<слово>.md (articles/, testing/, streams/, algorithms/),
переводы — en/<рубрика>/…, — а на сайт уходят готовыми HTML-страницами: сборка кладёт их в
tools/site/public/ (ledger/ и en/ledger/), конвейер Ledger выкладывает эту папку на сайт.
Сайт их только показывает: React и зависимости сайта в сборке не участвуют.

Запуск — из корня hammerhall-ledger:
    cd tools/site && npm ci && cd ../..
    python3 tools/site/build.py [--out <папка>] [--published <файл>] [--og] [--hold …]

🔑 Сборка, правило и решение — одно место (ADR владельца 01.12 «три сборки»): сайт, газета и статьи —
три проекта и три сборки; общий вид — договором, а не общим кодом. Договор с сайтом — tools/site/contract/:
токены цветов, правила шапки, разделы и подвал, круг оформлений, шрифты. Поменялся вид сайта — поправь
договор здесь отдельным PR и пересобери раздел (README.md, «Договор с сайтом»).

🔑 Языки (25.10): русский — /ledger/…, переводы — /en/ledger/… из папки en/
Ledger; выпуск циклом, пары hreflang, переключатель языка в шапке. Нет папки
en/ — собирается только русский. Как устроено — «Языки» в README.md рядом.

🔴 С 09.10 раздел — библиотека из рубрик: «Статьи», «Тесты», «Стримы»,
«Алгоритмы». «Истории слов» с 14.11 — в газете gm.hammerhall.io/words, из раздела
убраны полностью (16.11); старые адреса уводит в газету сам сайт. Адреса — /ledger/<рубрика>/<номер>-<слово>,
по-английски; подписи на сайте — по-русски.

Нужно: pandoc 3.1.3, Python 3.10+ с pygments 2.21.0 (requirements.txt) и node_modules этой папки
(npm ci): оттуда шрифты шапки и тесты. --og — ещё и картинки для превью (Playwright + Chromium):
рисуются в tools/site/og/ (исходники, в репозитории); без флага картинки берутся оттуда как есть.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import html
import json
import math
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import get_lexer_by_name

import tries

HERE = Path(__file__).resolve().parent
SITE = "https://hammerhall.io"
# 🔑 Адреса страниц — БЕЗ слеша на конце (08.10), как у кабинета: /ledger,
# /ledger/articles/0-before-spring — рядом с /mentors и /bootcamp. Сайт
# отдаёт папку по адресу без слеша, а адрес со слешем уводит на него кодом 308.
# ⚠️ Файлы раздела — стили, скрипт, картинки — лежат в папке /ledger/
# и адресуются через ASSETS: ledger.css относительно /ledger ушёл бы
# в корень сайта.
SECTION_PATH = "/ledger"
ASSETS = "/ledger/"
SECTION = "Iron Ledger"


# ═══════════════════════════════════════════════════════════════════════
#  Языки (25.10)
#
#  🔑 Один сайт, обе аудитории индексируются. Русский — без приписки:
#  /ledger/… (адреса уже в поиске и не меняются). Остальные языки — приписка
#  ПЕРВЫМ сегментом: /en/ledger/…, потом /es/ledger/…, /de/ledger/… Адрес
#  текста на любом языке — тот же номер и то же слово: /en/ledger/articles/4-web.
#
#  Исходники — Ledger: русский в <рубрика>/, остальные в <язык>/<рубрика>/,
#  имена файлов те же.
#
#  Новый язык — строка здесь, словарь T[язык] ниже, оверлей в OVERLAYS
#  (как EN) и папка <язык>/ в Ledger. Код страниц про языки не знает.
#
#  ⚠️ Автоперехода по языку браузера нет: поисковик ходит без языка и должен
#  видеть каждую версию по её адресу. Язык выбирает человек — переключателем.
# ═══════════════════════════════════════════════════════════════════════
LANGS = {
    "ru": {"prefix": "", "src": "", "og_locale": "ru_RU", "short": "RU"},
    "en": {"prefix": "/en", "src": "en", "og_locale": "en_US", "short": "EN"},
    # "es": {"prefix": "/es", "src": "es", "og_locale": "es_ES", "short": "ES"},
    # "de": {"prefix": "/de", "src": "de", "og_locale": "de_DE", "short": "DE"},
}
DEFAULT_LANG = "ru"          # x-default в hreflang; язык без приписки


def section(lg: str) -> str:
    """Адрес раздела на языке: ru → /ledger, en → /en/ledger."""
    return LANGS[lg]["prefix"] + SECTION_PATH


def page(lg: str, *parts: str) -> str:
    """Адрес внутри раздела: page('en', 'articles', '4-web') → /en/ledger/articles/4-web."""
    return "/".join([section(lg), *[p for p in parts if p]])


def url_of(lg: str, rel: str) -> str:
    """Полный адрес страницы по её месту в разделе: '' — главная, 'articles/4-web' — текст."""
    return SITE + page(lg, rel)


# ═══════════════════════════════════════════════════════════════════════
#  Рубрики (09.10)
#
#  🔴 Номер — часть адреса и не меняется никогда. Статья вышла под номером 4 —
#  она навсегда /ledger/articles/4-…: адрес уже в поиске, в чатах, в закладках.
#  Новую статью между вышедшими вставляют с буквой, как 3а и 3б (в адресе
#  латиницей: 3a-…, 3b-…). Перенумеровать — значит сломать чужие ссылки.
#
#  🔑 Нумерация сквозная ВНУТРИ рубрики: в «Статьях» 0–18 идут через все три
#  цикла и не начинаются заново. Общего счёта на весь раздел нет: рубрики
#  читают отдельно.
#
#  Текст опубликован, если в Ledger есть его файл: адрес 4-web ↔ файл
#  <рубрика>/04-web.md (attach_sources). Файла нет — «скоро»: номер, адрес
#  и заголовок уже есть, страницы нет. Статья выходит — её файл ложится
#  в Ledger, а строке манифеста дают desc (описание для поиска, до 160 знаков).
#
#  Цикл без единой вышедшей статьи на странице рубрики свёрнут в строку:
#  название, номера, описание — «готовится».
# ═══════════════════════════════════════════════════════════════════════
ARTICLES = {
    "key": "articles",
    "label": "Статьи",
    "unit": "Статья",
    "next_word": "следующая",
    "order": "по порядку, с нуля",
    "back": "Все статьи",
    "card": "От основ Java до сервиса на Spring Boot 4 — три серии, по порядку, с нуля.",
    "title": "Статьи о Java и Spring Boot 4 — Iron Ledger",
    "desc": "Серия статей: от основ Java до сервиса на Spring Boot 4 — записи, "
            "Maven, тесты, контейнер Spring, настройки. По порядку, с нуля.",
    "og": "Статьи о Java и Spring Boot 4",
    "intro": [
        "Статьи о том, как писать сервис на Java и Spring Boot 4. Каждая статья "
        "начинается с задачи, а не с инструмента, и объясняет каждое новое "
        "слово там, где оно появилось. Все примеры можно повторить у себя.",
        "Читай по порядку, с нуля: статья опирается на прошлые. Нумерация "
        "сквозная — через все циклы.",
    ],
    "cycles": [
        {
            "name": "От Java к Spring Boot",
            "id": "java-to-spring-boot",
            "lead": "Что нужно знать до Spring, зачем он вообще нужен, как устроен Spring Boot 4, как приложение хранит данные и отвечает по HTTP.",
            "example": "проект-пример «Игровой день»",
            "blurb": "Первый цикл: от основ Java до первого приложения "
                     "на Spring Boot 4 — с базой, ручками и тестами.",
            "items": [
                {"num": "0", "slug": "0-before-spring",
                 "desc": "Записи, перечисления с кодом, непроверяемые исключения, "
                         "Maven и тесты по таблице на JUnit 6 — всё, что нужно "
                         "знать до первого Spring-приложения."},
                {"num": "1", "slug": "1-why-spring",
                 "desc": "Собираем приложение руками, а потом отдаём сборку "
                         "контейнеру Spring: внедрение через конструктор, бины, "
                         "@Component, @Configuration и @Bean, тесты без Spring."},
                {"num": "2", "slug": "2-spring-boot-4",
                 "desc": "Как стартует Spring Boot 4: автонастройка, встроенный "
                         "Tomcat, новые стартеры, настройки из YAML, профилей "
                         "и окружения, проверка при старте."},
                {"num": "3а", "slug": "3a-table-and-migration",
                 "title": "Данные, часть 1: таблица и миграция", "desc": "Таблица на SQL, которая сама стережёт правила, миграции Flyway и проверка миграции на настоящем Postgres в Docker."},
                {"num": "3б", "slug": "3b-entity-and-transaction",
                 "title": "Данные, часть 2: сущность, хранилище, транзакция", "desc": "Сущность и хранилище: как Java-объект становится строкой таблицы, транзакция «всё или ничего» и тест на настоящей базе."},
                {"num": "4", "slug": "4-web",
                 "title": "Первая ручка: как приложение отвечает по HTTP", "desc": "Первая ручка: HTTP и curl, контроллер и JSON, ошибки как ответы, тест веб-слоя с заглушкой Mockito — без базы."},
                {"num": "4а", "slug": "4a-write-endpoint",
                 "title": "Ручка, которая принимает: тело запроса, проверка, `201` и `409`", "desc": "Ручка, которая принимает: тело в записи-запросе, проверка @Valid и 400 в общей форме, 201 и Location, 409 и срез с JSON-телом."},
                {"num": "5", "slug": "5-full-endpoint",
                 "title": "Ручка целиком: слои, доступ, страницы, тесты всех слоёв", "desc": "Ручка целиком: слои и записи вместо сущностей, страницы списка, вход и роли на Spring Security, тесты каждого слоя."},
            ],
        },
        {
            "name": "От Spring к системе",
            "id": "spring-to-system",
            "lead": "Следующий шаг: как приложение живёт среди других программ — стенд, события, метрики и тесты, которые сторожат правила проекта.",
            "example": "проект-пример «Игровой день»",
            "blurb": "Второй цикл — для тех, кто прошёл первый: стенд на Docker, "
                     "события и JSON всерьёз, объекты-значения, данные посложнее, "
                     "метрики и тесты, которые стерегут правила проекта.",
            "items": [
                {"num": "6", "slug": "6-stand",
                 "title": "Стенд своими руками: Docker, образ, compose, `.env`, скрипты bash", "desc": "Образ и контейнер: Dockerfile и compose для песочницы с базой, проверка здоровья и два скрипта bash, которые не врут."},
                {"num": "7", "slug": "7-events-json",
                 "title": "События: JSON всерьёз — Jackson 3, `sealed`, `switch` по образцу, эталоны", "desc": "JSON всерьёз: Jackson 3 в запись и в дерево, закрытый интерфейс и switch по образцу, незнакомые события и файлы-эталоны."},
                {"num": "8", "slug": "8-value-objects",
                 "title": "Объекты-значения: приведение, проверки, маскировка", "desc": "Объекты-значения: строка, которая сама приводит себя к виду и не бывает неверной; маскировка секретов и тесты."},
                {"num": "9", "slug": "9-data-further",
                 "title": "Данные дальше: конвертеры JPA, JSON в столбце, выборки по времени, индексы", "desc": "Данные дальше: перечисление в столбце, JSON в столбце и JSONB, выборка «что давно висит» без чтения всей таблицы."},
                {"num": "10", "slug": "10-metrics",
                 "title": "Метрики: счётчик, датчик, таймер, теги — и дежурство в игровой день", "desc": "Метрики Micrometer: счётчик, датчик, таймер и теги, которые нельзя; путь числа до панели и дежурство в игровой день."},
                {"num": "11", "slug": "11-guard-tests",
                 "title": "Тесты-сторожа: тесты, которые проверяют правила проекта", "desc": "Тесты-сторожа: тест, который читает файлы проекта, правила регулярными выражениями и проверка, что сторож умеет краснеть."},
            ],
        },
        {
            "name": "От системы к делу",
            "id": "system-to-business",
            "lead": "Как правила дела — сроки, деньги, обещания людям — живут в коде.",
            "example": "CRM спортивного клуба",
            "blurb": "Третий цикл — код, за которым стоит работа живого бизнеса: "
                     "следующий шаг с датой, статусы, которые ставит только система, "
                     "деньги в копейках, правила в настройках, оплата, о которой "
                     "никто не сообщил, Lombok и MapStruct и миграции, которые "
                     "помнят решения.",
            "items": [
                {"num": "12", "slug": "12-what-crm-does",
                 "title": "Что делает CRM: следующий шаг с датой", "desc": "Что делает CRM: следующий шаг с датой. Её центр — задача менеджеру с двумя сроками, а не стадия сделки."},
                {"num": "13", "slug": "13-lead-statuses",
                 "title": "Статусы лида: какие ставит человек, а какой — только система", "desc": "Статусы лида: почему один статус ставит только система, что будет, если хранить их номером, и почему число на панели — определение."},
                {"num": "14", "slug": "14-money-in-code",
                 "title": "Деньги в коде: копейки, скидки, округление", "desc": "Деньги в коде: целые копейки вместо double, цена со скидками и округлением, правило «ровно одно из двух» в базе и в коде."},
                {"num": "15", "slug": "15-sales-rules-in-settings",
                 "title": "Правила продаж — в настройках", "desc": "Правила продаж в настройках: точка напоминания, проверка на остановленных часах, @Scheduled и ночной обход, который переживает сбой."},
                {"num": "16", "slug": "16-unreported-payment",
                 "title": "Оплата, о которой никто не сообщил", "desc": "Оплата, о которой никто не сообщил: как CRM её находит, три условия пропажи строки и почему ошибаться надо в дешёвую сторону."},
                {"num": "16а", "slug": "16a-job-without-a-person",
                 "title": "Задание без человека: почему ночной опрос получил бы 401", "desc": "Задание без человека: почему ночной вызов получил бы 401, два HTTP-клиента с ключом службы и тест, который доказывает, что ключ уходит."},
                {"num": "17", "slug": "17-lombok-and-mapstruct",
                 "title": "Lombok и MapStruct: код, который пишут за тебя", "desc": "Lombok и MapStruct: что дописывают за тебя при компиляции, как MapStruct переводит сущность в ответ и чем за это платят."},
                {"num": "18", "slug": "18-migrations-remember",
                 "title": "Миграции помнят решения", "desc": "Миграции помнят решения: папка миграций как история, ключ одной задачи, что Hibernate сверяет при старте и как сменить ключ."},
            ],
        },
    ],
}

TESTING = {
    "key": "testing",
    "label": "Тесты",
    "unit": "Статья",
    "next_word": "следующая",
    "order": "по порядку",
    "back": "Все статьи о тестах",
    "card": "Как работать с тестами на проекте: писать их, читать красную сборку и верить зелёному тесту, только если видел его красным.",
    "title": "Тесты в Java: серия «От красного к зелёному» — Iron Ledger",
    "desc": "Серия для новичков о тестах: зачем они, первый модульный тест на JUnit 6 "
            "и AssertJ, красная сборка, какие случаи проверять, заглушки, база.",
    "og": "Тесты: от красного к зелёному",
    "intro": [
        "Отдельная серия для новичков: что такое тесты и чего от тебя ждут "
        "на проекте, как читать красную сборку, какие случаи проверять, как "
        "понять, что тест вообще что-то проверяет, как подменять соседей "
        "и проверять код вместе с настоящей базой.",
        "Читается сама по себе, рубрика «Статьи» для неё не нужна. Если тема "
        "уже разобрана там, статья подскажет, где. Читай по порядку: каждая "
        "статья — следующий шаг.",
    ],
    "cycles": [
        {
            "name": "От красного к зелёному",
            "id": "red-to-green",
            "lead": "Как работать с тестами на проекте: писать их, читать красную сборку и верить зелёному тесту, только если видел его красным.",
            "example": "«зачёт по сроку»",
            "blurb": "От первого теста до теста с настоящей базой. Сквозной "
                     "пример — зачёт по сроку; главная мысль — зелёному тесту "
                     "верят, только если видели его красным.",
            "items": [
                {"num": "1", "slug": "1-why-tests",
                 "desc": "Зачем тесты и чего ждут от новичка на проекте: тест против "
                         "проверки глазами, JUnit и AssertJ, Maven и Surefire, "
                         "отчёт сборки, пирамида тестов."},
                {"num": "2", "slug": "2-first-test",
                 "desc": "Первый модульный тест на JUnit 6 и AssertJ с нуля: класс, "
                         "метод, дано — когда — тогда, имя теста и как убедиться, "
                         "что каждый тест умеет краснеть."},
                {"num": "3", "slug": "3-red-test", "title": "Тест покраснел: что делать", "desc": "Красный отчёт: сообщение, стек и файлы отчётов, превращение ошибки в красный тест и «у меня зелёное, а в сборке красное»."},
                {"num": "4", "slug": "4-which-cases", "title": "Какие случаи проверять", "desc": "Какие случаи проверять: классы входов и границы, таблица случаев, один параметризованный тест, ошибки, пустой список и null."},
                {"num": "5", "slug": "5-test-that-checks-nothing", "title": "Тест, который ничего не проверяет", "desc": "Тест, который не умеет краснеть: как его починить, что покрытие JaCoCo показывает и о чём молчит, и проверка поломкой кода."},
                {"num": "6", "slug": "6-stubs", "title": "Когда вокруг твоего кода другой код", "desc": "Заглушки руками и Mockito: подмена базы, чужого сервиса и часов, и что подменять не нужно."},
                {"num": "7", "slug": "7-real-database", "title": "Тест с настоящей базой", "desc": "Что ловит только настоящая база: Postgres в Docker через Testcontainers и Flyway, общая база тестов без взаимных падений."},
            ],
        },
    ],
}

# Серия о Java Stream API (09.10): одна редакция, сразу для сайта —
# streams/ в Ledger. Сквозной пример — заказы кофейни;
# решения кузницы Stream Forge не раскрываются, на неё — ссылки «Реши в кузнице».
STREAMS = {
    "key": "streams",
    "label": "Стримы",
    "unit": "Статья",
    "next_word": "следующая",
    "order": "по порядку",
    "back": "Все статьи о стримах",
    "card": "Java Stream API от первого filter до своего коллектора. Теория к задачам кузницы Stream Forge.",
    "title": "Стримы в Java: Stream API по шагам — Iron Ledger",
    "desc": "Серия о Java Stream API: конвейер и ленивость, filter и map, Optional, "
            "сортировка, flatMap, groupingBy и коллекторы. С задачами в кузнице.",
    "og": "Стримы в Java: Stream API по шагам",
    "intro": [
        "Серия о том, как работать со стримами в Java: от первого конвейера "
        "вместо цикла до группировок и своего коллектора. Каждая статья "
        "начинается с задачи, а пример запускается одним файлом на Java 25.",
        "Читай по порядку: каждая статья опирается на прошлые. После каждой — "
        "бесплатные задачи на ту же тему в кузнице Stream Forge.",
    ],
    "cycles": [
        {
            "name": "Стримы по шагам",
            "id": "streams-step-by-step",
            "lead": "Java Stream API от первого filter до своего коллектора. Теория к задачам кузницы Stream Forge.",
            "example": "кофейня «Наковальня» и её заказы",
            "blurb": "Сквозной пример — заказы кофейни «Наковальня»: отбираем, "
                     "превращаем, сортируем, раскладываем по группам и считаем.",
            "items": [
                {"num": "1", "slug": "1-stream-instead-of-loop",
                 "desc": "Источник, промежуточные и конечная операции, лямбда, "
                         "ленивость, одноразовый стрим и toList() против "
                         "collect(Collectors.toList()) — на заказах кофейни."},
                {"num": "2", "slug": "2-filter-map-optional",
                 "desc": "Лямбды и ссылки на методы, findFirst, anyMatch и limit, Optional: orElse, orElseGet, orElseThrow — и почему orElse иногда работает зря."},
                {"num": "3", "slug": "3-sorting",
                 "desc": "sorted и компараторы: comparing, comparingInt, thenComparing, reversed и его ловушка; почему «ё» после «я», null в списке, min и max."},
                {"num": "4", "slug": "4-flatmap",
                 "desc": "flatMap: позиции всех заказов одним стримом; distinct и Set; почему две позиции «латте» равны или нет — equals и hashCode у записи."},
                {"num": "5", "slug": "5-grouping",
                 "desc": "collect и коллекторы: groupingBy и counting, порядок ключей и TreeMap, toMap и повтор ключа, partitioningBy — на заказах кофейни."},
                {"num": "6", "slug": "6-downstream-collectors",
                 "desc": "Коллекторы внутри groupingBy: mapping, summingInt, averagingInt, maxBy и collectingAndThen, filtering против filter, flatMapping, teeing."},
                {"num": "7", "slug": "7-streams-over-maps",
                 "desc": "Стрим по Map: entrySet, сортировка по значению, «топ-3», ничьи, почему comparingByValue().reversed() не компилируется, LinkedHashMap."},
                {"num": "8", "slug": "8-number-streams",
                 "desc": "IntStream и mapToInt: sum, average и OptionalDouble, summaryStatistics, range вместо счётного цикла; переполнение int и как его поймать."},
                {"num": "9", "slug": "9-two-collections",
                 "desc": "Заказы и гости с картами лояльности: почему стрим внутри стрима тонет на больших данных и как построить индекс через toMap за один проход."},
                {"num": "10", "slug": "10-own-collector",
                 "desc": "Collector.of: из чего состоит коллектор; peek для отладки; когда цикл честнее стрима — состояние, ранний выход, исключения, индексы."},
            ],
        },
    ],
}

ALGORITHMS = {
    "key": "algorithms",
    "label": "Алгоритмы",
    "unit": "Статья",
    "next_word": "следующая",
    "order": "по порядку",
    "back": "Все статьи об алгоритмах",
    "card": "Алгоритмы на стримах: множества и пары, порядок и окна, средние и разброс — и сколько стоит каждое решение.",
    "title": "Алгоритмы на стримах в Java — Iron Ledger",
    "desc": "Серия об алгоритмах на Java Stream API: множества, пары, сходство, порядок и окна, "
            "медиана, ранги, разброс, корреляция — и сколько стоит каждое решение.",
    "og": "Алгоритмы на стримах",
    "intro": [
        "Серия об алгоритмах, которые решают на стримах: как сравнивать "
        "коллекции, искать пары, мерить сходство, считать по порядку и судить "
        "о каждом по опоре — среднему, медиане, рангу. Каждая статья показывает "
        "цену решения — сколько операций оно делает и как их число растёт, "
        "когда данных вдвое больше.",
        "Stream API здесь уже знаком — его объясняет рубрика «Стримы». "
        "Сквозной пример — месяц заказов кофейни «Наковальня»; пример каждой "
        "статьи запускается одним файлом на Java 25. Это теория к слою mind "
        "кузницы Stream Forge.",
    ],
    "cycles": [
        {
            "name": "Сравнить коллекции",
            "id": "compare-collections",
            "lead": "Алгоритмы на стримах: множества, пары, сходство — и сколько стоит каждое решение, когда данных становится вдвое больше.",
            "example": "месяц заказов кофейни «Наковальня»",
            "blurb": "Что общего, что одинаковое, кто на кого похож — и почему "
                     "перебор всех пар не взлетает.",
            "items": [
                {"num": "1", "slug": "1-set-algebra",
                 "desc": "Пересечение, объединение, разность и подмножество на месяце кофейни: "
                         "зачем копия перед retainAll и почему contains у списка стоит n·m."},
                {"num": "2", "slug": "2-set-as-key",
                 "desc": "Множество как ключ карты: одной группировкой находим самые популярные "
                         "комбо, ловим изменённый ключ и считаем, во сколько раз это дешевле пар."},
                {"num": "3", "slug": "3-all-pairs",
                 "desc": "Сколько стоит перебор всех пар, почему вдвое больше данных — вчетверо "
                         "больше работы и как сортировка находит самые близкие траты дешевле."},
                {"num": "4", "slug": "4-inverted-index",
                 "desc": "Пары внутри заказа, ключ пары без порядка, обратный индекс «позиция → "
                         "гости» и блокинг: когда они экономят работу, а когда нет."},
                {"num": "5", "slug": "5-jaccard",
                 "desc": "Коэффициент Жаккара: почему доля общего честнее числа общих, что делать "
                         "с пустыми наборами и NaN, как печатать double и взвешивать по штукам."},
                {"num": "6", "slug": "6-vectors",
                 "desc": "Гость как вектор из двенадцати чисел: косинус против расстояния, z-оценка "
                         "для признаков разного масштаба и пять ближайших соседей одного новичка."},
            ],
        },
        {
            "name": "Порядок и соседи",
            "id": "order-and-neighbors",
            "lead": "Когда важен порядок: сосед слева, два указателя, серии, окна и первое появление — и почему готовый порядок избавляет от работы заново.",
            "example": "месяц заказов кофейни «Наковальня»",
            "blurb": "Отсортированный ряд, сосед слева, серии и разрывы, скользящее окно "
                     "и копилка увиденного — и сколько работы экономит порядок.",
            "items": [
                {"num": "7", "slug": "7-sort-and-scan",
                 "desc": "Проход с соседом слева, ловушка != у Integer, пары «почти двойников» двумя "
                         "указателями и слияние двух упорядоченных рядов — со счётом сравнений."},
                {"num": "8", "slug": "8-runs-and-gaps",
                 "desc": "Серии дней подряд и перерывы: приём «день минус место», цикл против "
                         "группировки, края ряда, ничья у самых длинных и цена сборки рядов."},
                {"num": "9", "slug": "9-sliding-window",
                 "desc": "Окно в k дней наивно и скользящее, скользящее среднее, префиксные суммы "
                         "для тысячи вопросов и счётчики в карте для разных гостей в окне."},
                {"num": "10", "slug": "10-first-seen",
                 "desc": "Первое появление: toMap с Math::min, putIfAbsent и порядок первой встречи; "
                         "копилка увиденного, Stream.iterate и внешнее состояние в стриме."},
            ],
        },
        {
            "name": "Опора и отклонение",
            "id": "baseline-and-deviation",
            "lead": "Как судить о каждом по одной величине на всех: доли и округление, среднее, медиана, ранг, разброс, концентрация и связь двух величин.",
            "example": "месяц заказов кофейни «Наковальня»",
            "blurb": "Числа без сюрпризов, две фазы, медиана и перцентили, ранги, top-k, "
                     "разброс, концентрация, исключение по одному и корреляция.",
            "items": [
                {"num": "11", "slug": "11-numbers",
                 "desc": "Проценты без нуля, доли с суммой ровно 100, порог без деления, HALF_UP "
                         "и HALF_EVEN, копейки в long, порядок сложения double и деление на ноль."},
                {"num": "12", "slug": "12-two-passes",
                 "desc": "Опору не узнать, пока не прошёл всех: две фазы против опоры внутри filter, "
                         "teeing, отношение сумм против среднего отношений, взвешенное среднее."},
                {"num": "13", "slug": "13-median-and-percentiles",
                 "desc": "Медиана против среднего и выбросов, чётное n, перцентиль тремя "
                         "определениями, цена сортировки и быстрый выбор для одной медианы."},
                {"num": "14", "slug": "14-ranks-and-ties",
                 "desc": "Сквозной номер, спортивный, плотный и средний ранг при ничьих, ранги "
                         "всех одной сортировкой и проходом, перцентильный ранг."},
                {"num": "15", "slug": "15-top-k",
                 "desc": "Десять лучших без сортировки всех: куча PriorityQueue, проверка вершины, "
                         "три ловушки кучи и ничья на границе k — со счётом сравнений."},
                {"num": "16", "slug": "16-spread-and-z-score",
                 "desc": "Дисперсия и σ на n и на n − 1, z-оценка как мера необычного, "
                         "коэффициент вариации, формула одного прохода и способ Уэлфорда."},
                {"num": "17", "slug": "17-concentration",
                 "desc": "Насколько всё держится на немногих: доля лидеров, HHI, коэффициент Джини "
                         "по парам и по отсортированному ряду, энтропия Шеннона."},
                {"num": "18", "slug": "18-leave-one-out",
                 "desc": "Опора без одного элемента: среднее из итогов за O(1), два лучших для "
                         "максимума, медиана без одного и z-оценка против остальных."},
                {"num": "19", "slug": "19-correlation",
                 "desc": "Корреляция Пирсона, прямая методом наименьших квадратов и R², "
                         "Спирмен на средних рангах, выброс и связь по построению."},
            ],
        },
    ],
}

# 🧊 «Книга решений» (/ledger/decisions) — скрыта до разморозки записей
# (IronLedger/kniga-reshenij/README.md): ни карточки, ни страниц. Появится —
# рубрикой с unit «Запись», адреса 1-…, по порядку.
RUBRICS = [ARTICLES, TESTING, STREAMS, ALGORITHMS]

# ═══════════════════════════════════════════════════════════════════════
#  Английская редакция (25.10) — ОВЕРЛЕЙ, а не второй манифест
#
#  🔑 Номера, адреса, порядок и циклы — только в манифесте выше: у перевода
#  они те же. Здесь — лишь тексты на английском: подписи рубрики, имена
#  и описания циклов, заголовки «скоро» и описания для поиска.
#
#  🔴 Выпуск — ЦИКЛОМ (решение владельца 24.10): "released": True у цикла.
#  Тексты выпущенного цикла выходят вместе; нет файла хоть одного — сборка
#  стоит. Файл из невыпущенного цикла лежит в Ledger и ждёт — на сайт
#  не выходит, сборка об этом говорит. Исключение (08.12) — "untranslated":
#  новый текст выпущенного цикла, вышедший по-русски раньше перевода, на этом
#  языке «скоро»; перевод лёг — строку из списка убрать.
#
#  Рубрика без выпущенного цикла — без своей страницы: на главной раздела
#  её карточка без ссылки, «In the works».
#
#  ⚠️ Заголовок вышедшего текста берётся из файла, как у русских; title
#  здесь — для «скоро» и «Продолжение следует». desc — до 160 знаков.
# ═══════════════════════════════════════════════════════════════════════
EN = {
    "articles": {
        "label": "Articles",
        "unit": "Article",
        "next_word": "next",
        "order": "in order, from zero",
        "back": "All articles",
        "card": "From the basics of Java to a service on Spring Boot 4: three series, in order, from zero.",
        "title": "Articles on Java and Spring Boot 4 — Iron Ledger",
        "desc": "A series from the basics of Java to a service on Spring Boot 4: records, Maven, tests, "
                "the Spring container, configuration. In order, from zero.",
        "og": "Articles on Java and Spring Boot 4",
        "intro": [
            "Articles on writing a service in Java and Spring Boot 4. Every article "
            "starts with a task, not a tool, and explains each new word where it "
            "first appears. You can reproduce every example yourself.",
            "Read in order, from zero: each article builds on the ones before it. "
            "Numbering runs through all the cycles.",
        ],
        "cycles": {
            "java-to-spring-boot": {
                "lead": "What to know before Spring, why it exists at all, how Spring Boot 4 is built, how an application stores data and answers over HTTP.",
                "example": "the example project \"Game Day\"",
                "released": True,
                # 08.12: 4а вышла по-русски, перевода ещё нет — в выпущенном цикле она «скоро»,
                # остальные тексты цикла выходят как прежде. Перевод лёг — строку убрать.
                "untranslated": ["4a-write-endpoint"],
                "name": "From Java to Spring Boot",
                "blurb": "The first cycle: from the basics of Java to your first application "
                         "on Spring Boot 4, with a database, endpoints, and tests.",
            },
            "spring-to-system": {
                "lead": "The next step: how an application lives among other programs. A staging environment, events, metrics, and tests that guard the project's rules.",
                "example": "the example project \"Game Day\"",
                "name": "From Spring to a System",
                "blurb": "The second cycle, for those who finished the first: a staging environment "
                         "on Docker, events and JSON done properly, value objects, harder data, "
                         "metrics, and tests that guard the project's rules.",
            },
            "system-to-business": {
                "lead": "How the rules of a business (deadlines, money, promises to people) live in code.",
                "example": "the CRM of a sports club",
                "name": "From a System to the Business",
                "blurb": "The third cycle: code with a real business behind it. A next step with "
                         "a date, statuses only the system can set, money in code, rules in settings, "
                         "a payment nobody reported, Lombok and MapStruct, and migrations that "
                         "remember decisions.",
            },
        },
        "items": {
            "0-before-spring": {
                "title": "What to know before Spring",
                "desc": "Records, enums with a code, unchecked exceptions, Maven, and table-driven "
                        "tests on JUnit 6: what to know before your first Spring application.",
            },
            "1-why-spring": {
                "title": "Why Spring",
                "desc": "Wire an application by hand, then let the Spring container do it: "
                        "constructor injection, beans, @Component, @Configuration, @Bean.",
            },
            "2-spring-boot-4": {
                "title": "Spring Boot 4 for absolute beginners",
                "desc": "How Spring Boot 4 starts: auto-configuration, embedded Tomcat, the new "
                        "starters, settings from YAML, profiles and the environment, checks at startup.",
            },
            "3a-table-and-migration": {
                "title": "Data, part 1: a table and a migration",
                "desc": "A SQL table that guards its own rules, Flyway migrations, and a migration "
                        "test against a real Postgres in Docker.",
            },
            "3b-entity-and-transaction": {
                "title": "Data, part 2: entity, repository, transaction",
                "desc": "How a Java object becomes a table row, an all-or-nothing transaction, "
                        "and a test against a real database.",
            },
            "4-web": {
                "title": "Your first endpoint: how an application answers over HTTP",
                "desc": "HTTP and curl, a controller and JSON, errors as responses, and a web layer "
                        "test with a Mockito mock, no database needed.",
            },
            "4a-write-endpoint": {"title": "An endpoint that accepts: a request body, validation, "
                                          "`201` and `409`"},
            "5-full-endpoint": {
                "title": "The full endpoint: layers, access, paging, tests on every layer",
                "desc": "Layers and records instead of entities, paged lists, sign-in and roles "
                        "with Spring Security, and tests for every layer.",
            },
            "6-stand": {"title": "Build your own staging environment: Docker, an image, compose, "
                                 "`.env`, bash scripts"},
            "7-events-json": {"title": "Events: JSON done properly — Jackson 3, `sealed`, "
                                       "pattern `switch`, golden files"},
            "8-value-objects": {"title": "Value objects: normalization, validation, masking"},
            "9-data-further": {"title": "Data, further: JPA converters, JSON in a column, "
                                        "time-based queries, indexes"},
            "10-metrics": {"title": "Metrics: counter, gauge, timer, tags — and on-call duty "
                                    "on Game Day"},
            "11-guard-tests": {"title": "Guard tests: tests that check the project's rules"},
            "12-what-crm-does": {"title": "What a CRM does: the next step with a date"},
            "13-lead-statuses": {"title": "Lead statuses: which ones a person sets, and which "
                                          "only the system can"},
            "14-money-in-code": {"title": "Money in code: cents, discounts, rounding"},
            "15-sales-rules-in-settings": {"title": "Sales rules belong in settings"},
            "16-unreported-payment": {"title": "A payment nobody reported"},
            "16a-job-without-a-person": {"title": "A job without a person: why the nightly poll "
                                                  "would get a `401`"},
            "17-lombok-and-mapstruct": {"title": "Lombok and MapStruct: code written for you"},
            "18-migrations-remember": {"title": "Migrations remember decisions"},
        },
    },
    "testing": {
        "label": "Tests",
        "unit": "Article",
        "next_word": "next",
        "order": "in order",
        "back": "All articles on tests",
        "card": "How to work with tests on a project: write them, read a red build, and trust a green test only if you saw it red.",
        "title": "Tests in Java: the \"From Red to Green\" series — Iron Ledger",
        "desc": "A series for newcomers on tests: why they matter, a first unit test with JUnit 6 "
                "and AssertJ, a red build, which cases to test, stubs, a database.",
        "og": "Tests: from red to green",
        "intro": [
            "A separate series for newcomers: what tests are and what a project expects "
            "of you, how to read a red build, which cases to test, how to tell whether "
            "a test checks anything at all, how to replace neighbors, and how to test "
            "code together with a real database.",
            "It stands on its own: you don't need the \"Articles\" section for it. If "
            "a topic is covered there, the article tells you where. Read in order: "
            "each article is the next step.",
        ],
        "cycles": {
            "red-to-green": {
                "lead": "How to work with tests on a project: write them, read a red build, and trust a green test only if you saw it red.",
                "example": "\"a deadline pass\"",
                "released": True,
                "name": "From Red to Green",
                "blurb": "From the first test to a test with a real database. The running "
                         "example is a deadline check; the main idea: trust a green test only "
                         "if you have seen it red.",
            },
        },
        "items": {
            "1-why-tests": {
                "title": "Why tests, and what the project expects from you",
                "desc": "Why tests matter and what a project expects from a newcomer: a test versus "
                        "checking by eye, JUnit and AssertJ, Maven and Surefire, the test pyramid.",
            },
            "2-first-test": {
                "title": "Your first unit test: from an empty file to a green report",
                "desc": "A first unit test with JUnit 6 and AssertJ from scratch: the class, the method, "
                        "given-when-then, the name, and making sure each test can go red.",
            },
            "3-red-test": {
                "title": "The test went red: what to do",
                "desc": "A red report: the message, the stack trace and report files, turning a bug into "
                        "a red test, and \"green on my machine, red in the build.\"",
            },
            "4-which-cases": {
                "title": "Which cases to test",
                "desc": "Which cases to test: input classes and boundaries, a table of cases, one "
                        "parameterized test, errors, an empty list, and null.",
            },
            "5-test-that-checks-nothing": {
                "title": "A test that checks nothing",
                "desc": "A test that can't go red: how to fix it, what JaCoCo coverage shows and what "
                        "it hides, and checking tests by breaking the code.",
            },
            "6-stubs": {
                "title": "When your code is surrounded by other code",
                "desc": "Stubs by hand and with Mockito: replacing the database, another service, "
                        "and the clock, and what not to replace.",
            },
            "7-real-database": {
                "title": "A test with a real database",
                "desc": "What only a real database catches: Postgres in Docker via Testcontainers "
                        "and Flyway, and one shared test database where tests don't break each other.",
            },
        },
    },
    "streams": {
        "label": "Streams",
        "unit": "Article",
        "next_word": "next",
        "order": "in order",
        "back": "All articles on streams",
        "card": "The Java Stream API from the first filter to your own collector. The theory behind the Stream Forge tasks.",
        "title": "Streams in Java: the Stream API step by step — Iron Ledger",
        "desc": "A series on the Java Stream API: the pipeline and laziness, filter and map, "
                "Optional, sorting, flatMap, groupingBy, and collectors.",
        "og": "Streams in Java: the Stream API step by step",
        "intro": [
            "A series on working with streams in Java: from the first pipeline instead "
            "of a loop to grouping and a collector of your own.",
        ],
        "cycles": {
            "streams-step-by-step": {
                "lead": "The Java Stream API from the first filter to your own collector. The theory behind the Stream Forge tasks.",
                "example": "the orders of a coffee shop",
                "name": "Streams, Step by Step",
                "blurb": "The running example is the orders of a coffee shop: we filter, "
                         "transform, sort, group, and count.",
            },
        },
        "items": {},
    },
    "algorithms": {
        "label": "Algorithms",
        "unit": "Article",
        "next_word": "next",
        "order": "in order",
        "back": "All articles on algorithms",
        "card": "Algorithms on streams: sets, pairs, similarity, and what each solution costs when the data doubles.",
        "title": "Algorithms with Java streams — Iron Ledger",
        "desc": "A series on algorithms with the Java Stream API: sets, pairs, an inverted index, "
                "the Jaccard index, vectors, and what each solution costs.",
        "og": "Algorithms with streams",
        "intro": [
            "A series on algorithms written with streams, and on what each solution costs.",
        ],
        "cycles": {
            "compare-collections": {
                "lead": "Algorithms on streams: sets, pairs, similarity, and what each solution costs when the data doubles.",
                "example": "a month of a coffee shop's orders",
                "name": "Comparing Collections",
                "blurb": "What is shared, what is the same, who resembles whom, and why "
                         "comparing every pair doesn't scale.",
            },
            "order-and-neighbors": {
                "lead": "When order matters: the left neighbour, two pointers, runs, windows and first "
                        "appearance, and why a ready order saves work.",
                "example": "a month of a coffee shop's orders",
                "name": "Order and Neighbours",
                "blurb": "A sorted row, the left neighbour, runs and gaps, a sliding window and "
                         "a running set of what was seen.",
            },
            "baseline-and-deviation": {
                "lead": "Judging each item against one value for all: shares and rounding, the mean, "
                        "the median, ranks, spread, concentration and correlation.",
                "example": "a month of a coffee shop's orders",
                "name": "Baseline and Deviation",
                "blurb": "Numbers without surprises, two passes, the median and percentiles, ranks, "
                         "top-k, spread, concentration, leave-one-out and correlation.",
            },
        },
        "items": {},
    },
}

OVERLAYS = {"en": EN}

# ═══════════════════════════════════════════════════════════════════════
#  Подписи страниц на каждом языке
#
#  🔑 Всё, что генератор пишет сам, — здесь, а не в коде страниц. Русские
#  строки — те же, что были до 25.10: русские страницы от появления
#  английских не меняются, кроме переключателя языка в шапке.
# ═══════════════════════════════════════════════════════════════════════

# 🔑 Версия — у Java (10.10): Java 25 — во всех рубриках, Spring Boot — в двух.
# «Spring Boot 4» — поколение: в примерах стоит 4.1.0, и это не расхождение.
# Spring 7 — в описании, а не в заголовке: заголовок длиннее ~60 знаков
# поисковик обрезает.
T = {
    "ru": {
        "index_title": "Iron Ledger — Java 25: Spring Boot 4, тесты, стримы и алгоритмы",
        "index_desc": ("Библиотека разработчика Hammerhall: тексты о Java 25, Spring Boot 4 и Spring 7, "
                       "тестах, стримах и алгоритмах. Сначала задача, потом инструмент."),
        "og_index": "Библиотека разработчика: Java, Spring Boot, стримы, алгоритмы",
        "skip": "К тексту",
        "nav_aria": "Разделы",
        "section_label": "Статьи",             # пункт шапки, подсвеченный на каждой странице раздела
        "pager_aria": "Соседние тексты",
        "anchor_aria": "Ссылка на раздел",
        "quote": "«{}»",
        "minutes": "читать минут {min}",
        "soon": "скоро",
        "folded": "Готовится.",
        "in_cycle": "в «{name}»",
        "in_rubric": "в рубрике «{label}»",
        "planned": "В планах",
        "og_rubric": "{section} · рубрика",
        "og_article": "{section} · «{cycle}» · статья {num}",
        # Оформления — по кругу от тёмного к светлому, имена как в src/theme.ts (THEME_NAMES).
        "theme_names": ("Сталь", "Ночь", "Утро", "Пергамент", "Луна"),
        "theme_say": "Оформление: {0}. Нажми — будет {1}",
        "theme_title": "Оформление: {0} → {1}",
        "switch_to": "Читать по-русски",      # подпись глобуса, который ВЕДЁТ на русский
        "nav": None,                           # у русской шапки — разделы сайта (G_NAV)
        "full_example": "## Пример целиком",
        # ── «Г» (30.11, концепт: LedgerG, ArticleG) ──
        "forms": {"txt": ("текст", "текста", "текстов"), "art": ("статья", "статьи", "статей"),
                  "ser": ("серия", "серии", "серий")},
        "sections": ("Один раздел", "Два раздела", "Три раздела", "Четыре раздела", "Пять разделов", "Шесть разделов"),
        "hero_kick": "Статьи · Iron Ledger · {n} · бесплатно",
        "hero_h1": "{sections}. Читать\u00a0— бесплатно",   # неразрывный: тире не начинает строку (поле 1360, 08.12)
        "hero_lead": "Тексты о Java 25 — по порядку, с задачами. Каждый текст начинается с задачи, а не с инструмента. "
                     "Читать можно без регистрации — с начала или с любой серии.",
        "hm": ("{h} ч {m} мин", "{h} ч", "{m} мин"),
        "of_reading": "{t} чтения",
        "tiles_aria": "Разделы статей",
        "series_k": "серия {k} из {n}",
        "series_one": "серия",
        "read_start": "Читать с начала",
        "series_next": "Серия {k} из {n} →",
        "example": "Сквозной пример — {x}.",
        "open_series": "Открыть серию «{}»",
        "section_caps": "Раздел «{}»",
        "free_line": "{arts} · ≈ {t} чтения · бесплатно",
        "min_short": "{m} мин",
        "where_aria": "Где ты",
        "toc_aria": "Содержание статьи",
        "unit_of": "{unit} {num} из {n}",
        "key_label": "Главное",
        "checked": "Отмечено: {k} из {n}",
        "check_h": "Проверь себя",
        "forge_h": "Реши в кузнице",
        "next_h": "Что дальше",
        "next_link": "Дальше — «{title}» →",
        "all_series": "Все статьи серии",
        "series_back": "← серия «{name}» · {arts}",
        "next_unit": "{unit} {num} →",
        "soon_unit": "{unit} {num} · скоро",
        "chip_part": r"^Часть (\d+[а-я]?)\.\s*",
        "after_kick": "Прочитал — дальше",
        "after_h": "Теория — здесь, руки набивают в\u00a0Hammerhall",   # «в» не висит в конце строки (08.12)
        "after_p": "Стримы и алгоритмы закрепляют задачами кузницы. Серии «Статьи» и «Тесты» — то, что нужно "
                   "новичку до первой задачи в буткемпе и лаборатории.",
    },
    "en": {
        "index_title": "Iron Ledger — Java 25: Spring Boot 4, tests, streams, algorithms",
        "index_desc": ("Hammerhall's developer library: texts on Java 25, Spring Boot 4 and Spring 7, "
                       "tests, streams and algorithms. The task first, then the tool."),
        "og_index": "A developer's library: Java, Spring Boot, streams, algorithms",
        "skip": "Skip to text",
        "nav_aria": "Sections",
        "section_label": "Articles",
        "pager_aria": "Previous and next",
        "anchor_aria": "Link to section",
        "quote": "\"{}\"",
        "minutes": "{min} min read",
        "soon": "coming soon",
        "folded": "In preparation.",
        "in_cycle": "in \"{name}\"",
        "in_rubric": "in \"{label}\"",
        "planned": "In the works",
        "og_rubric": "{section} · section",
        "og_article": "{section} · \"{cycle}\" · Article {num}",
        "theme_names": ("Steel", "Night", "Morning", "Parchment", "Moon"),
        "theme_say": "Appearance: {0}. Press for {1}",
        "theme_title": "Appearance: {0} → {1}",
        "switch_to": "Read in English",
        # Короткая шапка, как у английской газеты: приложение пока только по-русски.
        "nav": (("GM, Midgard", "https://gm.hammerhall.io/en"),),
        "full_example": "## The full example",
        "forms": {"txt": ("text", "texts", "texts"), "art": ("article", "articles", "articles"),
                  "ser": ("series", "series", "series")},
        "sections": ("One section", "Two sections", "Three sections", "Four sections", "Five sections", "Six sections"),
        "hero_kick": "Articles · Iron Ledger · {n} · free",
        "hero_h1": "{sections}. Free to read",
        "hero_lead": "Texts on Java 25, in order, with tasks. Every text starts with a task, not a tool. "
                     "No sign-up: start from the beginning or from any series. What isn't translated yet is in Russian.",
        "hm": ("{h} h {m} min", "{h} h", "{m} min"),
        "of_reading": "{t} of reading",
        "tiles_aria": "Article sections",
        "series_k": "series {k} of {n}",
        "series_one": "series",
        "read_start": "Read from the start",
        "series_next": "Series {k} of {n} →",
        "example": "Running example: {x}.",
        "open_series": "Open the series \"{}\"",
        "section_caps": "Section \"{}\"",
        "free_line": "{arts} · ≈ {t} of reading · free",
        "min_short": "{m} min",
        "where_aria": "You are here",
        "toc_aria": "Contents",
        "unit_of": "{unit} {num} of {n}",
        "key_label": "Key point",
        "checked": "Checked: {k} of {n}",
        "check_h": "Check yourself",
        "forge_h": "Solve it in the forge",
        "next_h": "What's next",
        "next_link": "Next: \"{title}\" →",
        "all_series": "All articles in the series",
        "series_back": "← series \"{name}\" · {arts}",
        "next_unit": "{unit} {num} →",
        "soon_unit": "{unit} {num} · coming soon",
        "chip_part": r"^Part (\d+[a-z]?)\.\s*",
        "after_kick": "",
    },
}

# Шапка текста: «> «Цикл» · статья N · читать минут M» у статей и тестов.
# По-английски: «> "Cycle" · Article N · M min read». «выпуск» / Issue — запас регулярки
# с тех пор, как здесь были «Истории слов» (до 14.11).
META_RE = {
    "ru": re.compile(r"^>\s*«?(?P<cycle>[^»·]+?)»?\s*·\s*(?:статья|выпуск)\s+(?P<num>\S+)\s*·"
                     r"\s*читать минут\s+(?P<min>[\d–-]+)\s*$"),
    "en": re.compile(r"^>\s*\"?(?P<cycle>[^\"·]+?)\"?\s*·\s*(?:Article|Issue)\s+(?P<num>\S+)\s*·"
                     r"\s*(?P<min>[\d–-]+)\s+min read\s*$"),
}
META_HINT = {
    "ru": "«> «Цикл» · статья N · читать минут N»",
    "en": "«> \"Cycle\" · Article N · N min read»",
}
SLUG_RE = re.compile(r"^(?P<num>\d+[ab]?)-[a-z0-9]+(?:-[a-z0-9]+)*$")
NUM_RE = re.compile(r"^(?P<n>\d+)(?P<letter>[аб]?)$")
LATIN = str.maketrans({"а": "a", "б": "b"})


# ───────────────────────────────────────────────────────────────────────
#  Токены — копия сайта (договор, 03.12)
#
#  До 03.12 блоки брались из src/index.css сайта при каждой сборке. С переездом
#  сборки в Ledger у статей — своя копия (contract/tokens.css): поменялась палитра
#  сайта — поправь копию отдельным PR и пересобери раздел.
# ───────────────────────────────────────────────────────────────────────
# Темы сайта, кроме «Стали» — она в :root. С 30.11 их пять, как в шапке «Г».
THEME_BLOCKS = (":root", "[data-theme='night']", "[data-theme='morning']",
                "[data-theme='parchment']", "[data-theme='light']")


CONTRACT = HERE / "contract"
OG_SRC = HERE / "og"


def contract_tokens() -> str:
    """Блоки :root и тем (Ночь, Утро, Пергамент, Луна) — копия токенов сайта (contract/tokens.css)."""
    css = (CONTRACT / "tokens.css").read_text(encoding="utf-8").removesuffix("\n")
    for selector in THEME_BLOCKS:
        m = re.search(re.escape(selector) + r" \{\n(.*?)\n\}", css, flags=re.S)
        if not m:
            sys.exit(f"в contract/tokens.css нет блока {selector} — поправь договор")
        if len([ln for ln in m.group(1).splitlines() if ln.strip().startswith("--")]) < 10:
            sys.exit(f"в блоке {selector} договора подозрительно мало токенов")
    return css


# ───────────────────────────────────────────────────────────────────────
#  Шапка — копия сайта (30.11; договор — 03.12)
#
#  🔑 Владелец 30.11, 18:00: «шапка однозначная везде должна быть». Правила
#  шапки «Г» живут у сайта одним блоком — между «ОБЩАЯ ШАПКА» и «КОНЕЦ
#  ОБЩЕЙ ШАПКИ»; у статей — его копия, contract/header.css, вставляется как
#  есть. Своих правил шапки у раздела нет.
# ───────────────────────────────────────────────────────────────────────
HEADER_FROM = "/* ═══ ОБЩАЯ ШАПКА"
HEADER_TO = "/* ═══ КОНЕЦ ОБЩЕЙ ШАПКИ"
HEADER_MUST = (".g-head {", ".g a.g-mark {", ".g-nav {", ".g-tools {", ".g a.g-icon,", ".g-half {",
               ".g a.g-cta {", ".g a.g-pill {", ".g-ava {", "@media (max-width: 820px)")


def contract_header() -> str:
    """Блок общей шапки — копия блока g.css сайта (contract/header.css), целиком, с телефонным видом."""
    block = (CONTRACT / "header.css").read_text(encoding="utf-8")
    if not block.startswith(HEADER_FROM) or HEADER_TO in block:
        sys.exit("contract/header.css — не блок «ОБЩАЯ ШАПКА» сайта: поправь договор")
    missing = [m for m in HEADER_MUST if m not in block]
    if missing:
        sys.exit(f"в contract/header.css нет {', '.join(missing)} — поправь договор")
    return block


# Начертания шапки: знак — IBM Plex Serif 700 (латиница: «Hammerhall»), остальное — IBM Plex Sans
# 400, 600 и 700. Файлы — из тех же пакетов @fontsource, что у приложения (src/g/fonts.ts), с
# диапазонами символов: браузер качает только то, что встретил. Текст статей — прежним шрифтом.
# Шрифты шапки и (с 01.12, концепт «Г») текста: заголовки — IBM Plex Serif, подписи и код — JetBrains Mono.
# Только начертания, которые есть у сайта (src/g/fonts.ts): лишнее — лишние файлы.
HEADER_FONTS = (("ibm-plex-sans", 400, ("cyrillic", "latin")),
                ("ibm-plex-sans", 600, ("cyrillic", "latin")),
                ("ibm-plex-sans", 700, ("cyrillic", "latin")),
                ("ibm-plex-serif", 600, ("cyrillic", "latin")),
                ("ibm-plex-serif", 700, ("cyrillic", "latin")),
                ("jetbrains-mono", 500, ("cyrillic", "latin")),
                ("jetbrains-mono", 600, ("cyrillic", "latin")))
FONTS_DIR = "fonts"


def header_fonts(out: Path) -> str:
    """@font-face шапки и сами файлы в <раздел>/fonts/. Берёт woff2 из node_modules/@fontsource."""
    faces: list[str] = []
    keep: dict[str, str] = {}                     # файл → пакет
    for pkg, weight, subsets in HEADER_FONTS:
        src = HERE / "node_modules" / "@fontsource" / pkg
        sheet = src / f"{weight}.css"
        if not sheet.is_file():
            sys.exit(f"нет {sheet} — шрифты шапки берутся из пакетов @fontsource: npm ci в tools/site")
        text = sheet.read_text(encoding="utf-8")
        for sub in subsets:
            name = f"{pkg}-{sub}-{weight}-normal"
            m = re.search(r"/\* " + re.escape(name) + r" \*/\s*(@font-face \{.*?\})", text, flags=re.S)
            if not m:
                sys.exit(f"в {sheet} нет начертания {name} — пакет поменялся, поправь build.py")
            face = re.sub(r"src: url\(\./files/([\w-]+\.woff2)\) format\('woff2'\)(, url\([^)]*\) format\('woff'\))?;",
                          lambda mm: f"src: url({ASSETS}{FONTS_DIR}/{mm.group(1)}) format('woff2');", m.group(1))
            if "unicode-range" not in face or f"{ASSETS}{FONTS_DIR}/{name}.woff2" not in face:
                sys.exit(f"начертание {name} без диапазона символов или файла — пакет поменялся, поправь build.py")
            faces.append(face)
            keep[f"{name}.woff2"] = pkg
    fonts = out / FONTS_DIR
    fonts.mkdir(parents=True, exist_ok=True)
    for f in fonts.iterdir():
        if f.name not in keep:
            f.unlink()
    for name, pkg in sorted(keep.items()):
        data = (HERE / "node_modules" / "@fontsource" / pkg / "files" / name).read_bytes()
        target = fonts / name
        if not target.is_file() or target.read_bytes() != data:
            target.write_bytes(data)
    return "\n".join(faces)


# ───────────────────────────────────────────────────────────────────────
#  Markdown → HTML
# ───────────────────────────────────────────────────────────────────────
def inline(text: str) -> str:
    """Заголовок из манифеста: экранировать и превратить `код` в <code>."""
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(text))


def plain(text: str) -> str:
    return text.replace("`", "")


def split_article(md: str, lg: str = DEFAULT_LANG) -> tuple[str, dict, str]:
    lines = md.splitlines()
    if not lines or not lines[0].startswith("# "):
        sys.exit("текст должен начинаться с «# Заголовок»")
    title = lines[0][2:].strip()
    i = 1
    while i < len(lines) and not lines[i].strip():
        i += 1
    m = META_RE[lg].match(lines[i]) if i < len(lines) else None
    if not m:
        sys.exit(f"{title}: нет строки {META_HINT[lg]}")
    meta = {k: v.strip() for k, v in m.groupdict().items()}
    i += 1
    if i < len(lines) and lines[i].strip() == ">":   # пустая строка цитаты после шапки
        i += 1
    return title, meta, "\n".join(lines[i:]) + "\n"


def pandoc(md: str) -> str:
    return subprocess.run(
        ["pandoc", "-f", "gfm", "-t", "html", "--no-highlight"],
        input=md, capture_output=True, text=True, check=True,
    ).stdout


PRE_RE = re.compile(r'<pre(?: class="(?P<lang>[\w+-]+)")?><code>(?P<code>.*?)</code></pre>', re.S)
FORMATTER = HtmlFormatter(nowrap=True)


# Шапка блока кода, как в концепте «Г»: язык слева, имя файла справа (когда его видно из кода).
LANG_LABEL = {"java": "Java", "xml": "XML", "yaml": "YAML", "yml": "YAML", "sql": "SQL", "json": "JSON",
              "bash": "bash", "sh": "bash", "shell": "bash", "properties": "properties", "dockerfile": "Dockerfile",
              "groovy": "Groovy", "kotlin": "Kotlin", "http": "HTTP", "text": "", "console": "консоль"}
DECL_RE = re.compile(r"^(?:public\s+|final\s+|sealed\s+|abstract\s+)*(?:record|class|enum|interface)\s+(\w+)", re.M)


FILE_LINE_RE = re.compile(r"\s*(?://|#|--)\s*(?:[\w.-]+/)*([\w-]+\.(?:java|xml|ya?ml|sql|json|sh|properties|toml|env))\b")
FENCE_RE = re.compile(r"^```(\w+)\n(.*?)^```", re.S | re.M)


def _flat(code: str) -> list[str]:
    """Строки кода без комментариев в конце и без отступов — для сверки фрагмента с файлом."""
    return [" ".join(line.split("//")[0].split()) for line in code.split("\n")]


def files_in(md: str) -> tuple[dict[str, list[str]], str]:
    """Файлы статьи (концепт «Г»: у фрагмента в шапке — файл, из которого он взят).

    Имя → строки: блоки, у которых первая строка — «// путь/Имя.java». И файл по умолчанию —
    когда пример целиком запускается одной командой «java Coffee.java»: тогда все фрагменты
    на Java — из него, как на столе концепта.
    """
    files: dict[str, list[str]] = {}
    for m in FENCE_RE.finditer(md):
        name = FILE_LINE_RE.match(m.group(2).split("\n", 1)[0])
        if name:
            files.setdefault(name.group(1), []).extend(_flat(m.group(2)))
    runs = set(re.findall(r"^\s*(?:\$\s*)?java\s+([\w-]+\.java)\b", md, re.M))
    return files, (runs.pop() if len(runs) == 1 else "")


def owner_of(lang: str, code: str, files: dict[str, list[str]]) -> str:
    """Из какого файла статьи фрагмент: первая содержательная строка есть ровно в одном файле того же языка."""
    ext = {"java": ".java", "xml": ".xml", "yaml": ".yaml", "yml": ".yml", "sql": ".sql"}.get(lang)
    key = next((line for line in _flat(code) if len(line) > 12), None)
    if ext is None or key is None:
        return ""
    hits = [name for name, lines in files.items() if name.endswith(ext) and key in lines]
    return hits[0] if len(hits) == 1 else ""


def file_of(lang: str, code: str, files: dict[str, list[str]] | None = None, default: str = "") -> str:
    """Имя файла: из первой строки «// путь/Имя.java»; из файлов статьи, где фрагмент лежит; файл
    по умолчанию у статьи с одним запускаемым файлом; из объявления верхнего уровня; pom.xml у Maven."""
    first = code.lstrip("\n").split("\n", 1)[0]
    m = FILE_LINE_RE.match(first)
    if m:
        return m.group(1)
    owner = owner_of(lang, code, files or {})
    if owner:
        return owner
    if lang == "java" and default:
        return default
    if lang == "java":
        # Одно объявление верхнего уровня и ни одного метода снаружи — имя файла по нему.
        decls = DECL_RE.findall(code)
        loose = re.search(r"^(?:void|static|public\s+static|[A-Z]\w*(?:<[^>]*>)?\s+\w+\s*\()", code, re.M)
        return f"{decls[0]}.java" if len(decls) == 1 and not loose else ""
    if lang == "xml" and "<project" in code:
        return "pom.xml"
    return ""


# Вывод программы, компилятора, теста — без языка в исходнике. В концепте («out») — пунктирная рамка
# на фоне страницы, ошибка — цветом акцента.
FAIL_RE = re.compile(r"\berror:|Exception\b|\bERROR\b|FAILURE|\bFAILED\b|No enum constant")


def highlighter(files: dict[str, list[str]] | None = None, default: str = ""):
    """Подсветка блоков кода статьи: шапка «язык · файл», как в концепте; вывод — рамкой «out»."""
    def _highlight(m: re.Match) -> str:
        lang = m.group("lang")
        code = html.unescape(m.group("code"))
        if lang:
            body = highlight(code, get_lexer_by_name(lang), FORMATTER).rstrip("\n")
            label, fname = LANG_LABEL.get(lang, lang), file_of(lang, code, files, default)
            bar = (f'<div class="code-h"><span>{html.escape(label)}</span><span>{html.escape(fname)}</span></div>'
                   if label or fname else "")
            return f'<div class="code">{bar}<pre data-lang="{lang}"><code>{body}</code></pre></div>'
        kind = "code out fail" if FAIL_RE.search(code) else "code out"
        return f'<div class="{kind}"><pre><code>{m.group("code")}</code></pre></div>'
    return _highlight


def postprocess(body: str, lg: str = DEFAULT_LANG, md: str = "") -> str:
    body = body.replace("<blockquote>", '<blockquote class="lead">', 1)
    body = PRE_RE.sub(highlighter(*files_in(md)), body)
    body = re.sub(r"<table>", '<div class="table-wrap"><table>', body)
    body = body.replace("</table>", "</table></div>")
    body = re.sub(r'<tr class="(?:header|odd|even)">', "<tr>", body)
    # Якорь у разделов: ссылку на «Часть 2» можно кинуть в чат.
    aria = T[lg]["anchor_aria"]
    # ⚠️ re.S (01.12): заголовок, перенесённый в исходнике на две строки, иначе оставался без якоря.
    body = re.sub(
        r'<(h[23]) id="([^"]+)">(.*?)</\1>',
        lambda m: f'<{m.group(1)} id="{m.group(2)}">{" ".join(m.group(3).split())}'
                  f'<a class="anchor" href="#{m.group(2)}" aria-label="{aria}">#</a></{m.group(1)}>',
        body, flags=re.S,
    )
    return body


def reading_minutes(md: str, lg: str = DEFAULT_LANG) -> int:
    """Стандарт серии: слова без кода / 130 + строки кода в теле / 40, вверх до 5."""
    body = md.split(T[lg]["full_example"])[0]
    code_lines = 0
    for block in re.findall(r"```[^\n]*\n(.*?)```", body, flags=re.S):
        code_lines += len(block.strip("\n").splitlines())
    text = re.sub(r"```.*?```", " ", body, flags=re.S)
    words = len(re.findall(r"\w+", text))
    return int(math.ceil((words / 130 + code_lines / 40) / 5) * 5)


# ───────────────────────────────────────────────────────────────────────
#  Манифест: проверки и порядок
# ───────────────────────────────────────────────────────────────────────
def ledger_slug(filename: str) -> str:
    """01-why-tests.md → 1-why-tests: адрес без ведущего нуля, как в манифесте."""
    m = re.match(r"^0*(\d+[ab]?)-(.+)\.md$", filename)
    if not m:
        sys.exit(f"файл Ledger «{filename}» не по образцу «NN-слово.md»")
    return f"{m.group(1)}-{m.group(2)}"


def src_dir(ledger: Path, lg: str, r: dict) -> Path:
    """Папка рубрики в Ledger: ru → articles/, en → en/articles/."""
    return ledger / LANGS[lg]["src"] / r["key"] if LANGS[lg]["src"] else ledger / r["key"]


def attach_sources(ledger: Path, out: Path, lg: str, rubrics: list[dict], live: frozenset[str] = frozenset()) -> None:
    """
    🔑 Манифест не хранит имён файлов: файл берётся по адресу (4-web ↔ 04-web.md).
    Файл есть — текст вышел (it["src"]), нет — «скоро».

    Исключение — "untranslated" у цикла в оверлее: новый текст вышел по-русски раньше перевода,
    на этом языке он «скоро», а цикл не снимается с выпуска (08.12, статья 4а).

    🔴 Страница уже на сайте, а файла в Ledger нет — стоп, а не тихое «скоро»:
    снять вышедший текст с адреса — отдельное решение, а не опечатка в имени файла.
    «Уже на сайте» — страница в папке сборки или адрес из live (--published: в конвейере
    это адреса живых карт сайта — папка сборки там всегда пустая).

    У перевода — ещё выпуск циклом: текст выходит, только если его цикл выпущен
    ("released" в оверлее); у выпущенного цикла нет хоть одного файла — стоп.
    """
    gated = lg != DEFAULT_LANG
    for r in rubrics:
        folder = src_dir(ledger, lg, r)
        names = ({ledger_slug(f.name): f.name for f in folder.glob("*.md")}
                 if folder.is_dir() else {})
        for c in r["cycles"]:
            released = not gated or c.get("released", False)
            for it in c["items"]:
                on_site = ((out / r["key"] / it["slug"] / "index.html").is_file()
                           or page(lg, r["key"], it["slug"]) in live)
                if r.get("planned") and not gated:
                    continue
                if it["slug"] in names and released:
                    it["src"] = names[it["slug"]]
                elif it["slug"] in names:
                    print(f"  {lg}/{r['key']}/{names[it['slug']]}: цикл «{c['name']}» ещё не выпущен "
                          f"на {lg} — на сайт не выйдет")
                elif released and gated and it["slug"] in c.get("untranslated", ()):
                    print(f"  {lg}/{r['key']}/{it['slug']}: цикл «{c['name']}» выпущен на {lg}, "
                          f"а перевода ещё нет (\"untranslated\") — на {lg} «скоро»")
                elif released and gated:
                    num = re.match(r"(\d+)([ab]?)", it["slug"])
                    expect = f"{int(num.group(1)):02d}{num.group(2)}{it['slug'][num.end():]}.md"
                    sys.exit(f"{lg}/{r['key']}/{it['slug']}: цикл «{c['name']}» выпущен на {lg}, "
                             f"а файла {folder}/{expect} нет — цикл выходит целиком: "
                             f"добавь перевод или сними \"released\"")
                if on_site and "src" not in it:
                    sys.exit(f"{lg}/{r['key']}/{it['slug']}: страница на сайте есть, а текст "
                             f"не выходит (нет файла в {folder} или цикл не выпущен) — снять "
                             f"вышедший текст с адреса можно только отдельным решением")
        # ⚠️ Файл без строки в манифесте не выходит: номер и адрес выдаёт манифест,
        # а не имя файла. Молча пропускать его нельзя — скажем вслух.
        known = {it["slug"] for it in items_of(r)}
        for slug in sorted(set(names) - known):
            print(f"⚠️ {folder.relative_to(ledger)}/{names[slug]}: в манифесте нет строки {slug} — "
                  f"на сайт не выйдет")


def items_of(r: dict) -> list[dict]:
    """Все тексты рубрики по порядку номеров — через все циклы."""
    return [it for c in r["cycles"] for it in c["items"]]


def is_out(it: dict) -> bool:
    return "src" in it


def has_page(r: dict) -> bool:
    """Есть ли у рубрики своя страница: не в планах и хоть один текст вышел."""
    return not r.get("planned") and any(is_out(it) for it in items_of(r))


def num_range(r: dict) -> str:
    its = items_of(r)
    return f"{its[0]['num']}–{its[-1]['num']}"


def check_manifest() -> None:
    """Номер — в адресе, адреса уникальны, описание для поиска — до 160 знаков."""
    for r in RUBRICS:
        if r.get("planned"):
            continue
        seen_slugs, seen_nums = set(), set()
        last = (-1, "")
        for it in items_of(r):
            nm = NUM_RE.match(it["num"])
            if not nm:
                sys.exit(f"{r['key']}: номер «{it['num']}» — число, можно с буквой а или б")
            key = (int(nm.group("n")), nm.group("letter"))
            if key <= last:
                sys.exit(f"{r['key']}: номер {it['num']} стоит не по порядку — манифест идёт по возрастанию")
            last = key
            m = SLUG_RE.match(it["slug"])
            if not m or m.group("num") != it["num"].translate(LATIN):
                sys.exit(f"{r['key']}: адрес «{it['slug']}» должен начинаться с номера "
                         f"«{it['num'].translate(LATIN)}-» и состоять из латиницы, цифр и дефисов")
            if it["slug"] in seen_slugs or it["num"] in seen_nums:
                sys.exit(f"{r['key']}: номер {it['num']} или адрес {it['slug']} повторяется")
            seen_slugs.add(it["slug"])
            seen_nums.add(it["num"])
            if is_out(it) and not it.get("desc"):
                sys.exit(f"{r['key']}/{it['slug']}: у вышедшего текста нужно desc — описание для поиска")
            if is_out(it) and len(it["desc"]) > 160:
                sys.exit(f"{r['key']}/{it['slug']}: описание длиннее 160 знаков ({len(it['desc'])})")
            if not is_out(it) and "title" not in it:
                sys.exit(f"{r['key']}/{it['slug']}: у «скоро» нужен заголовок")
        for key in ("title", "desc", "card"):
            if len(r[key]) > (160 if key != "title" else 90):
                sys.exit(f"{r['key']}: {key} слишком длинное ({len(r[key])})")


# Тексты рубрики, которые переводятся; остальное (key, layout…) — из манифеста.
RUBRIC_TEXT = ("label", "unit", "next_word", "order", "back", "card", "title", "desc", "og", "intro")


def localize(lg: str) -> list[dict]:
    """
    Манифест на языке lg: номера, адреса и порядок — из RUBRICS, тексты — из оверлея.
    Для русского — сам RUBRICS. Номер с буквой — латиницей: 3a, а не 3а.
    """
    if lg == DEFAULT_LANG:
        return RUBRICS
    ov = OVERLAYS.get(lg)
    if ov is None:
        sys.exit(f"{lg}: язык есть в LANGS, а оверлея в OVERLAYS нет")
    unknown = set(ov) - {r["key"] for r in RUBRICS}
    if unknown:
        sys.exit(f"{lg}: в оверлее рубрики, которых нет в манифесте: {sorted(unknown)}")
    rubrics = []
    for r in RUBRICS:
        o = ov.get(r["key"])
        if o is None:
            sys.exit(f"{lg}: в оверлее нет рубрики {r['key']}")
        missing = [k for k in RUBRIC_TEXT if k not in o]
        if missing:
            sys.exit(f"{lg}/{r['key']}: в оверлее нет {missing}")
        lr = {k: v for k, v in r.items() if k not in RUBRIC_TEXT and k != "cycles"}
        lr.update({k: o[k] for k in RUBRIC_TEXT})
        ids = {c["id"] for c in r["cycles"]}
        if set(o["cycles"]) - ids or set(o["items"]) - {it["slug"] for it in items_of(r)}:
            sys.exit(f"{lg}/{r['key']}: в оверлее циклы или тексты, которых нет в манифесте: "
                     f"{sorted(set(o['cycles']) - ids)} "
                     f"{sorted(set(o['items']) - {it['slug'] for it in items_of(r)})}")
        lr["cycles"] = []
        for c in r["cycles"]:
            oc = o["cycles"].get(c["id"])
            if oc is None or "name" not in oc or ("blurb" in c and "blurb" not in oc):
                sys.exit(f"{lg}/{r['key']}: у цикла {c['id']} в оверлее нужны name"
                         + (" и blurb" if "blurb" in c else ""))
            lc = {"id": c["id"], "name": oc["name"], "released": bool(oc.get("released")),
                  "untranslated": list(oc.get("untranslated", ()))}
            if "blurb" in c:
                lc["blurb"] = oc["blurb"]
            lc.update({k: oc[k] for k in ("lead", "example") if k in oc})
            lc["items"] = []
            for it in c["items"]:
                oi = o["items"].get(it["slug"], {})
                li = {"num": it["num"].translate(LATIN), "slug": it["slug"]}
                li.update({k: oi[k] for k in ("title", "desc", "tile") if k in oi})
                lc["items"].append(li)
            lr["cycles"].append(lc)
        rubrics.append(lr)
    return rubrics


def check_localized(lg: str, rubrics: list[dict]) -> None:
    """Перевод: у вышедшего — desc до 160, у рубрики со страницей у каждого «скоро» — title."""
    for r in rubrics:
        for key in ("title", "desc", "card"):
            if len(r[key]) > (160 if key != "title" else 90):
                sys.exit(f"{lg}/{r['key']}: {key} слишком длинное ({len(r[key])})")
        if not has_page(r):
            continue
        for it in items_of(r):
            if is_out(it) and not it.get("desc"):
                sys.exit(f"{lg}/{r['key']}/{it['slug']}: у вышедшего текста нужно desc в оверлее")
            if is_out(it) and len(it["desc"]) > 160:
                sys.exit(f"{lg}/{r['key']}/{it['slug']}: описание длиннее 160 знаков ({len(it['desc'])})")
            if not is_out(it) and "title" not in it:
                sys.exit(f"{lg}/{r['key']}/{it['slug']}: у «скоро» нужен заголовок в оверлее")


# ───────────────────────────────────────────────────────────────────────
#  Страницы
#
#  🔑 Место страницы в разделе — rel: '' — главная, 'articles' — рубрика,
#  'articles/4-web' — текст. Одно и то же rel на разных языках — одна и та же
#  страница: по нему строятся hreflang, карта сайта и переключатель языка.
#
#  ctx — что знает страница о сборке: её язык (lg), метки версии стилей (v),
#  какие страницы вышли на каждом языке (pub) и какие языки собираются (built).
# ───────────────────────────────────────────────────────────────────────
def alternates(ctx: dict, rel: str) -> list[tuple[str, str]]:
    """Версии страницы на всех языках — только если их больше одной. x-default — русская."""
    have = [lg for lg in ctx["built"] if rel in ctx["pub"][lg]]
    if len(have) < 2:
        return []
    alt = [(lg, url_of(lg, rel)) for lg in have]
    if DEFAULT_LANG in have:
        alt.append(("x-default", url_of(DEFAULT_LANG, rel)))
    return alt


def switch_target(ctx: dict, to: str, rel: str) -> str:
    """Куда ведёт переключатель на язык to: та же страница, иначе её рубрика, иначе главная."""
    pub = ctx["pub"][to]
    for cand in (rel, rel.split("/")[0], ""):
        if cand in pub:
            return page(to, cand)
    return page(to, "")


def head(ctx: dict, rel: str, *, title: str, desc: str, og_type: str,
         jsonld: dict | None = None) -> str:
    lg, v = ctx["lg"], ctx["v"]
    url = url_of(lg, rel)
    image = url + "/og.png"
    ld = ""
    if jsonld:
        ld = ('\n<script type="application/ld+json">'
              + json.dumps(jsonld, ensure_ascii=False).replace("</", "<\\/")
              + "</script>")
    alt = "".join(f'\n<link rel="alternate" hreflang="{code}" href="{href}">'
                  for code, href in alternates(ctx, rel))
    e = html.escape
    return f"""<!doctype html>
<html lang="{lg}">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">{alt}
<meta name="theme-color" content="#0E1114">
<link rel="icon" type="image/svg+xml" href="/favicon.svg">
<meta property="og:type" content="{og_type}">
<meta property="og:site_name" content="Hammerhall">
<meta property="og:locale" content="{LANGS[lg]['og_locale']}">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{image}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<link rel="stylesheet" href="{ASSETS}ledger.css?v={v['css']}">
<script src="{ASSETS}ledger.js?v={v['js']}"></script>{ld}
</head>"""


# ───────────────────────────────────────────────────────────────────────
#  Шапка — общая шапка «Г» (30.11)
#
#  🔑 Владелец 30.11, 18:00: «перевод везде не „ру/англ“, а вот сеточка…
#  Это шапка однозначная везде должна быть». У статей — та же шапка, что у
#  сайта (src/g/GHeader.tsx) и газеты: знак, восемь разделов, глобус, круг
#  оформления, вход или кабинет. Разметка — здесь, правила — копией блока
#  g.css сайта (contract/header.css), шрифты — те же файлы. «Статьи» подсвечены
#  на КАЖДОЙ странице раздела: пункт ведёт в библиотеку целиком.
#
#  🔑 Страница статическая и не знает, вошёл ли человек. Поэтому в разметке
#  все варианты сразу, с пометкой data-for: guest — гостю, user — вошедшему,
#  admin — админу. По умолчанию видно гостевое; ledger.js спрашивает
#  /api/auth/me, как кабинет, и ставит <html data-who="…">. «Выйти» — та же
#  кнопка, что в кабинете: POST /api/auth/logout с защитным токеном, как
#  src/api.ts.
#
#  ⚠️ Сайт поменял разделы или шапку — поменяй здесь и в contract/site.json
#  и пересобери раздел. Расхождение страниц с договором ловит
#  src/ledgerHeader.test.ts этой папки.
#
#  🔑 Переводы — с КОРОТКОЙ шапкой, как у английской газеты: газета и статьи.
#  Приложение пока только по-русски — пунктов, ведущих на русские страницы,
#  английскому читателю не обещаем.
#
#  Глобус — перед кругом оформления, как в газете: ссылка на ту же страницу
#  на другом языке (нет перевода — на рубрику, потом на главную раздела).
#  Подпись — на языке, КУДА ведёт: «Read in English» на русской странице.
# ───────────────────────────────────────────────────────────────────────
GM_URL = "https://gm.hammerhall.io"

# Разделы сайта — как G_NAV в src/g/nav.ts: те же подписи, адреса и порядок.
G_NAV = (
    ("Доброе утро", GM_URL),
    ("Пути", "/paths"),
    ("Кузница", "/forges"),
    ("Литейные", "/foundries"),
    ("Буткемп", "/bootcamp"),
    ("Менторы", "/mentors"),
    ("Лидеры", "/leaders"),
    ("Статьи", SECTION_PATH),
)

# Хвост шапки — как в GHeader.tsx: гостю «Сколько стоит · Войти · Начать бесплатно»,
# вошедшему «[Админка] · Кабинет · ник · Выйти».
G_TAIL = """
    <a class="g-quiet g-wideonly" href="/sales" data-for="guest">Сколько стоит</a>
    <a class="g-quiet" href="/login" data-for="guest">Войти</a>
    <a class="g-cta" href="/register" data-for="guest">Начать бесплатно</a>
    <a class="g-quiet g-wideonly" href="/admin" data-for="admin">Админка</a>
    <a class="g-quiet" href="/cabinet" data-for="user">Кабинет</a>
    <a class="g-pill" href="/settings" title="Настройки" data-for="user"><span class="g-ava" aria-hidden="true" data-who-initial></span><span data-who-name></span></a>
    <button type="button" class="g-out" data-for="user" data-sign-out>Выйти</button>"""

# Значки — те же, что в GHeader.tsx и в шапке газеты.
ANVIL = ('<svg width="26" height="26" viewBox="0 0 24 24" aria-hidden="true">'
         '<path d="M2 7.5h14.5l4.5-2v3.5l-4.5 2H14v3h3v2.5H6.5V14h3v-3H6C3.8 11 2 9.6 2 7.5z" style="fill: var(--accent)"/>'
         '<rect x="5" y="18.5" width="13" height="2" rx="1" style="fill: var(--strong)"/></svg>')
GLOBE = ('<svg width="18" height="18" viewBox="0 0 16 16" aria-hidden="true">'
         '<g style="fill: none; stroke: currentColor; stroke-width: 1.3">'
         '<circle cx="8" cy="8" r="6.5"/><ellipse cx="8" cy="8" rx="2.7" ry="6.5"/>'
         '<path d="M1.5 8h13M2.6 4.6h10.8M2.6 11.4h10.8"/></g></svg>')
HALF = ('<svg width="18" height="18" viewBox="0 0 16 16" aria-hidden="true">'
        '<circle cx="8" cy="8" r="6.5" style="fill: none; stroke: currentColor; stroke-width: 1.5"/>'
        '<path class="g-half" d="M8 1.5a6.5 6.5 0 0 1 0 13z" style="fill: currentColor"/></svg>')


# Метка «набор» у «Буткемпа» — как в GHeader.tsx сайта (доска C; владелец 08.12, 14:16: «что идёт набор… статьи
# должны знать об этом»). В разметке она есть всегда, а видна, только пока ledger.js знает, что набор идёт:
# <html data-lab="open"> (ledger.css). Без скрипта и без ответа витрины — не видна.
LAB_BADGE = '<span class="g-badge" aria-hidden="true" data-lab-badge>набор</span>'


def _nav_link(label: str, href: str, active: str) -> str:
    current = ' class="active" aria-current="page"' if href == active else ""
    badge = LAB_BADGE if href == "/bootcamp" else ""
    return f'    <a href="{href}"{current}>{html.escape(label)}{badge}</a>'


def lang_switch(ctx: dict, rel: str) -> str:
    """Глобус на каждый другой язык раздела — та же страница на нём."""
    links = []
    for to in ctx["built"]:
        if to == ctx["lg"]:
            continue
        label = html.escape(T[to]["switch_to"])
        links.append(f'\n    <a class="g-icon" href="{switch_target(ctx, to, rel)}" hreflang="{to}" lang="{to}" '
                     f'data-lang-switch="{to}" title="{label}" aria-label="{label}">{GLOBE}</a>')
    return "".join(links)


def theme_button(lg: str) -> str:
    """Круг оформления. В разметке — подпись для «Стали»; ledger.js перепишет под выбранное."""
    t = T[lg]
    now, nxt = t["theme_names"][0], t["theme_names"][1]
    say = html.escape(t["theme_say"].format(now, nxt))
    title = html.escape(t["theme_title"].format(now, nxt))
    return (f'\n    <button type="button" class="g-icon" data-theme-toggle aria-label="{say}" '
            f'title="{title}">{HALF}</button>')


def topbar(ctx: dict, rel: str) -> str:
    lg = ctx["lg"]
    t = T[lg]
    home = section(lg)
    if t["nav"] is None:
        mark, items, tail = "/", G_NAV, G_TAIL
    else:
        mark, items, tail = home, (*t["nav"], (t["section_label"], home)), ""
    nav = chr(10).join(_nav_link(label, href, home) for label, href in items)
    return f"""<body>
<a class="skip" href="#main">{t['skip']}</a>
<header class="g g-head">
  <a class="g-mark" href="{mark}">{ANVIL}Hammerhall</a>
  <nav class="g-nav" aria-label="{t['nav_aria']}">
{nav}
  </nav>
  <span class="g-grow"></span>
  <div class="g-tools">{lang_switch(ctx, rel)}{theme_button(lg)}{tail}
  </div>
</header>"""


def breadcrumbs_ld(trail: list[tuple[str, str]]) -> dict:
    return {
        "@type": "BreadcrumbList",
        "itemListElement": [
            {"@type": "ListItem", "position": i, "name": label, "item": SITE + href}
            for i, (label, href) in enumerate(trail, 1)
        ],
    }


# ───────────────────────────────────────────────────────────────────────
#  «Г» (владелец 30.11, 23:36: «леджер тоже по концепту»): главная раздела,
#  рубрики и статьи — как LedgerG и ArticleG концепта.
#
#  🔑 Главная и рубрика — одна страница: сверху плитки разделов, под ними
#  серии раздела. Плитка — ссылка на страницу рубрики (без скрипта это
#  обычный переход); у рубрики та же страница с её разделом.
#  🔑 Серии — «сцена», как MorphStage сайта: выбранная — большой карточкой
#  слева, остальные — столбцом справа. Сцену собирает ledger.js; без скрипта
#  серии идут подряд, каждая целиком.
#  🔑 Цифры кузницы — те же, что STREAM_FACTS сайта (снимок платформы 19.11,
#  владелец 30.11: «как в концепте»); копия — contract/site.json, сверяет
#  src/ledgerConcept.test.ts этой папки.
# ───────────────────────────────────────────────────────────────────────
FORGE_TASKS, FORGE_FREE = 638, 35

# Значки концепта (pics.py, те же, что у дверей газеты и сайта): штрихи 24×24.
ICONS = {
    "articles": [("M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2zM4 19V5", ""), ("M8 7h7", "k-blink"),
                 ("M8 10h7", "k-blink2"), ("M8 13h4", "k-blink")],
    "testing": [("M5 4h14v16H5z", ""), ("M8 12l3 3 5-6", "k-flow")],
    "streams": [("M3 8c3-3 6 3 9 0s6 3 9 0", "k-flow"), ("M3 13c3-3 6 3 9 0s6 3 9 0", "k-flow"),
                ("M3 18c3-3 6 3 9 0s6 3 9 0", "k-flow")],
    "algorithms": [("M9.5 12a5 5 0 1 1 0 .01", "k-outl"), ("M14.5 12a5 5 0 1 1 0 .01", "k-outr")],
    "forge": [("M3 9h11l5-2v4l-5 2h-2v3h3v3H7v-3h3v-3H6C4.3 13 3 11.3 3 9z", ""),
              ("M17 2l1 2M21 3l-2 2M22 6h-2", "k-blink")],
    "foundries": [("M4 9h13l-1.6 7.2A3 3 0 0 1 12.5 19h-4a3 3 0 0 1-2.9-2.8zM17 11l4-3", ""),
                  ("M9 6c0-1 1-1.5 1-2.5M12.5 6c0-1 1-1.5 1-2.5", "k-rise")],
    "bootcamp": [("M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM2 20c0-3.3 2.7-6 6-6s6 2.7 6 6", ""),
                 ("M16 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM15 14.1c.3 0 .7-.1 1-.1 3.3 0 6 2.7 6 6", "k-bob")],
    "mentors": [("M4 5h16v10H9l-5 4z", ""), ("M8 9h8", "k-blink"), ("M8 12h5", "k-blink2")],
    "key": [("M8 6 3 12l5 6", "k-outl"), ("M16 6l5 6-5 6", "k-outr"), ("M13.5 5l-3 14", "k-blink")],
}


def icon(key: str, size: int = 28) -> str:
    paths = "".join(f'<path{f" class={chr(34)}{c}{chr(34)}" if c else ""} d="{d}"/>' for d, c in ICONS[key])
    return (f'<svg class="lg-ic" width="{size}" height="{size}" viewBox="0 0 24 24" aria-hidden="true">'
            f'{paths}</svg>')


# Промо Hammerhall — только по-русски: приложение пока русское (как «Попробовать руками» раньше).
PROMOS = (
    ("forge", "Кузница", f"Stream Forge: {FORGE_TASKS} задач с проверкой на сервере, {FORGE_FREE} — бесплатно.",
     "/forges", "В кузницу"),
    ("foundries", "Литейные", "82 изделия в 13 сериях: свой язык, свой Git, свой Spring. Скоро.",
     "/foundries", "К литейным"),
    ("bootcamp", "Буткемп и лаборатория", "Настоящий проект в команде, с ревью. Лаборатория идёт сейчас.",
     "/bootcamp", "О форматах"),
    ("mentors", "Менторы", "Разбор кода, пробное собеседование. Знакомство — бесплатно.", "/mentors", "К менторам"),
)
# Справа от раздела из одной серии — куда руки (концепт LedgerG, SECTIONS).
SIDE = {
    "testing": ("bootcamp", "Тесты на настоящем проекте",
                "В буткемпе и лаборатории тесты пишут к каждой задаче — и их смотрят на ревью.",
                "/bootcamp", "Буткемп и лаборатория"),
    "streams": ("forge", f"{FORGE_TASKS} задач на стримы",
                f"Stream Forge: проверка на сервере, {FORGE_FREE} задач — бесплатно. Прочитал — сразу решай.",
                "/forges", "В Stream Forge"),
    "algorithms": ("forge", "Задачи — в Stream Forge",
                   f"Алгоритмы на стримах закрепляются задачами кузницы: {FORGE_FREE} — бесплатно.",
                   "/forges", "В Stream Forge"),
}
# Рядом с «Реши в кузнице» и «Что дальше» в статье (концепт ArticleG, ArticleG2).
ASIDE_FORGE = ("streams", f"{FORGE_TASKS} задач на стримы", f"Проверка на сервере, {FORGE_FREE} задач — бесплатно.",
               "/forges", "Решить первую")
ASIDE_BOOT = ("bootcamp", "Буткемп и лаборатория", "Настоящий проект в команде. Лаборатория идёт сейчас.",
              "/bootcamp", "О форматах")


def form(lg: str, n: int, key: str) -> str:
    """«21 статья», «3 серии», «44 текста»; по-английски — 1 article, 2 articles."""
    f = T[lg]["forms"][key]
    if lg == "ru":
        k = n % 100
        w = f[2] if 11 <= k <= 14 else f[0] if k % 10 == 1 else f[1] if 2 <= k % 10 <= 4 else f[2]
    else:
        w = f[0] if n == 1 else f[1]
    return f"{n} {w}"


def low_min(it: dict) -> int:
    """«20–25» → 20: время серии — по нижней границе, как в концепте."""
    m = re.match(r"\d+", str(it.get("minutes", "")))
    return int(m.group()) if m else 0


def hm(lg: str, m: int) -> str:
    h, r = divmod(m, 60)
    both, hours, mins = T[lg]["hm"]
    return both.format(h=h, m=r) if h and r else hours.format(h=h) if h else mins.format(m=r)


def rubric_meta(lg: str, r: dict, *, reading: bool = False) -> str:
    """«21 статья · 3 серии · ≈ 10 ч 35 мин [чтения]» — по вышедшим текстам."""
    outs = [it for it in items_of(r) if is_out(it)]
    parts = [form(lg, len(outs), "art")]
    if len(r["cycles"]) > 1:
        parts.append(form(lg, len(r["cycles"]), "ser"))
    t = hm(lg, sum(low_min(it) for it in outs))
    parts.append("≈ " + (T[lg]["of_reading"].format(t=t) if reading else t))
    return " · ".join(parts)


def series_card(ctx: dict, r: dict, k: int) -> str:
    lg = ctx["lg"]
    t = T[lg]
    c, n = r["cycles"][k], len(r["cycles"])
    its = c["items"]
    outs = [it for it in its if is_out(it)]
    name = html.escape(c["name"])
    meta = form(lg, len(its), "art") + (f" · ≈ {hm(lg, sum(low_min(it) for it in outs))}" if outs else "")
    pos = t["series_k"].format(k=k + 1, n=n) if n > 1 else t["series_one"]
    lead = c.get("lead") or c.get("blurb", "")
    ex = f'<p class="lg-ex">{html.escape(t["example"].format(x=c["example"]))}</p>' if c.get("example") else ""
    acts = []
    if outs:
        acts.append(f'<a class="lg-btn" href="{page(lg, r["key"], outs[0]["slug"])}">{t["read_start"]}</a>')
    if n > 1:
        nxt = r["cycles"][(k + 1) % n]
        acts.append(f'<a class="lg-btn2" href="#{nxt["id"]}" data-series="{nxt["id"]}">'
                    f'{t["series_next"].format(k=(k + 1) % n + 1, n=n)}</a>')
    rows = []
    for it in its:
        if is_out(it):
            rows.append(f'<li><span class="n">{it["num"]}</span><a href="{page(lg, r["key"], it["slug"])}">'
                        f'{inline(it["title"])}</a><span class="m">{t["min_short"].format(m=it["minutes"])}</span></li>')
        else:
            rows.append(f'<li class="soon"><span class="n">{it["num"]}</span><span>{inline(it["title"])}</span>'
                        f'<span class="m">{t["soon"]}</span></li>')
    folded = "" if outs else f'<p class="lg-ex">{t["folded"]}</p>'
    full = (f'<div class="lg-full"><div class="lg-full-head"><div class="lg-full-text">'
            f'<p class="lg-kick">{html.escape(r["label"])} · {pos} · {meta}</p>'
            f'<h3 class="lg-sname">{name}</h3><p class="lg-slead">{html.escape(lead)}</p>{ex}{folded}</div>'
            + (f'<div class="lg-acts">{"".join(acts)}</div>' if acts else "")
            + f'</div><ol class="lg-list">{"".join(rows)}</ol></div>')
    mini = ""
    if n > 1:
        preview = "".join(f'<span>{it["num"]} · {html.escape(plain(it["title"]))}</span>' for it in its[:4])
        mini = (f'<button type="button" class="lg-mini" data-series="{c["id"]}" '
                f'aria-label="{html.escape(t["open_series"].format(c["name"]))}">'
                f'<span class="k">{t["series_k"].format(k=k + 1, n=n)}</span><span class="nm">{name}</span>'
                f'<span class="m">{meta}</span><span class="pv">{preview}</span></button>')
    return f'<section class="lg-series{" on" if k == 0 else ""}" id="{c["id"]}" aria-label="{name}">{mini}{full}</section>'


def side_block(ctx: dict, r: dict) -> str:
    """Раздел из одной серии: справа — сколько читать и куда руки (по-русски)."""
    lg = ctx["lg"]
    t = T[lg]
    outs = [it for it in items_of(r) if is_out(it)]
    head = (f'<p class="lg-caps">{html.escape(t["section_caps"].format(r["label"]))}</p>'
            f'<span class="lg-big">{len(outs)}</span>'
            f'<span class="lg-free">{html.escape(t["free_line"].format(arts=form(lg, len(outs), "art").split(" ", 1)[1], t=hm(lg, sum(low_min(i) for i in outs))))}</span>')
    promo = ""
    if lg == DEFAULT_LANG and r["key"] in SIDE:
        ic, title, text, href, cta = SIDE[r["key"]]
        promo = (f'<span class="lg-grow"></span><span class="lg-acc">{icon(ic, 34)}</span><b>{html.escape(title)}</b>'
                 f'<span>{html.escape(text)}</span><a class="lg-btn" href="{href}">{html.escape(cta)} →</a>')
    return f'<aside class="lg-side hov">{head}{promo}</aside>'


def promo_cards() -> str:
    return "".join(f'<a class="lg-promo hov" href="{href}"><span class="lg-acc">{icon(ic, 34)}</span><b>{html.escape(name)}</b>'
                   f'<span>{html.escape(text)}</span><span class="go">{cta} →</span></a>'
                   for ic, name, text, href, cta in PROMOS)


# 🔑 Строка реквизитов подвала (имя предпринимателя, ИНН, ОГРНИП) — НЕ в репозитории (владелец 03.12):
# репозиторий открытый, а реквизиты — личные данные. На сайте они в подвале каждой страницы, как и
# раньше; сборке их даёт переменная окружения LEDGER_LEGAL — в конвейере это переменная репозитория.
# Нет переменной — стоп: страница без реквизитов на сайт не выходит.
LEGAL_ENV = "LEDGER_LEGAL"
LEGAL_START = "© 2026 Платформа Hammerhall · "


def legal_line() -> str:
    line = os.environ.get(LEGAL_ENV, "").strip()
    if not line:
        sys.exit(f"нет {LEGAL_ENV} — строка реквизитов подвала (README, «Реквизиты»): "
                 f"export {LEGAL_ENV}='{LEGAL_START}…'")
    if not line.startswith(LEGAL_START) or "\n" in line:
        sys.exit(f"{LEGAL_ENV}: строка реквизитов должна начинаться с «{LEGAL_START}» и быть одной строкой")
    return html.escape(line, quote=False)


# Соцсети подвала — как social.ts и SocialLinks.tsx сайта (доска 31, владелец 17.12: «Значок с подписью»,
# «Под описанием Hammerhall»). Новая площадка — только правкой ADR-039 и договора contract/site.json.
SOCIAL_ICONS = {
    "telegram": "M21.9 4.3 18.7 19.4c-.2 1-.9 1.3-1.7.8l-4.8-3.5-2.3 2.2c-.3.3-.5.5-1 .5l.3-4.9 8.9-8c.4-.3-.1-.5-.6-.2L6.5 "
                "13.2 1.8 11.7c-1-.3-1-1 .2-1.5L20.5 3.1c.9-.3 1.6.2 1.4 1.2z",
    "github": "M12 .5a11.5 11.5 0 0 0-3.6 22.4c.6.1.8-.3.8-.6v-2c-3.2.7-3.9-1.5-3.9-1.5-.5-1.3-1.3-1.7-1.3-1.7-1-.7.1-.7.1-.7 "
              "1.2.1 1.8 1.2 1.8 1.2 1 1.8 2.8 1.3 3.5 1 .1-.8.4-1.3.7-1.6-2.6-.3-5.3-1.3-5.3-5.7 0-1.3.5-2.3 1.2-3.1-.1-.3-.5-1.5.1-3.1 "
              "0 0 1-.3 3.2 1.2a11 11 0 0 1 5.8 0c2.2-1.5 3.2-1.2 3.2-1.2.6 1.6.2 2.8.1 3.1.8.8 1.2 1.8 1.2 3.1 0 4.4-2.7 5.4-5.3 5.7.4.4.8 "
              "1.1.8 2.2v3.2c0 .3.2.7.8.6A11.5 11.5 0 0 0 12 .5z",
}
SOCIALS = [
    ("telegram", "Telegram", "https://t.me/CovenantCode",
     {"ru": "Канал Hammerhall в Telegram", "en": "Hammerhall channel on Telegram"}),
    ("github", "GitHub", "https://github.com/Hammerhall",
     {"ru": "Открытые хранилища Hammerhall", "en": "Hammerhall open repositories"}),
]


def social_links(lg: str) -> str:
    """Строка значков под описанием Hammerhall: свои SVG одним цветом с текстом, ссылка — в новой вкладке."""
    out = []
    for key, name, href, titles in SOCIALS:
        title = html.escape(titles.get(lg, titles["ru"]), quote=True)
        out.append(f'<a href="{href}" target="_blank" rel="noopener" title="{title}" aria-label="{title}">'
                   f'<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true" focusable="false">'
                   f'<path d="{SOCIAL_ICONS[key]}"/></svg><span>{name}</span></a>')
    return f'<div class="g-foot-soc">{"".join(out)}</div>'


def site_footer(lg: str) -> str:
    """Подвал — как GFooter.tsx сайта (сверяет src/ledgerConcept.test.ts). У перевода — короче:
    приложение пока русское. Значки соцсетей — у обоих."""
    if lg != DEFAULT_LANG:
        return f"""
<footer class="g-foot">
  <div class="g-foot-cols">
    <div><span class="g-foot-name">Hammerhall</span><span class="g-muted">A platform of Java tasks checked on the server.</span>{social_links(lg)}</div>
    <div><span class="g-label">Read and listen</span><a href="{GM_URL}/en">Good Morning, Midgard</a><a href="{section(lg)}">Iron Ledger articles</a></div>
    <div><span class="g-label">Contact</span><a href="mailto:support@hammerhall.io">support@hammerhall.io</a></div>
  </div>
  <p class="g-foot-legal">© 2026 Hammerhall</p>
</footer>
"""
    return f"""
<footer class="g-foot">
  <div class="g-foot-cols">
    <div><span class="g-foot-name">Hammerhall</span><span class="g-muted">Платформа задач по Java с проверкой на сервере.</span>{social_links(lg)}</div>
    <div><span class="g-label">Практика</span><a href="/paths">Пути</a><a href="/forges">Кузница</a><a href="/foundries">Литейные</a><a href="/bootcamp">Буткемп</a><a href="/mentors">Менторы</a><a href="/leaders">Таблица лидеров</a></div>
    <div><span class="g-label">Читать и слушать</span><a href="{GM_URL}">«Доброе утро, Мидгард»</a><a href="{SECTION_PATH}">Статьи Iron Ledger</a></div>
    <div><span class="g-label">Документы</span><a href="/sales">Сколько стоит</a><a href="/plans">Что даёт подписка</a><a href="/legal/privacy">Политика конфиденциальности</a><a href="/legal/offer">Лицензионное соглашение</a><a href="/legal/terms">Оферта буткемпа</a><a href="/legal/profile">Согласие на открытый профиль</a><a href="mailto:support@hammerhall.io">support@hammerhall.io</a></div>
  </div>
  <p class="g-foot-legal">{legal_line()}</p>
</footer>
"""


def library_page(ctx: dict, rubrics: list[dict], active: dict | None) -> str:
    """Главная раздела (active=None) и страница рубрики: шапка, плитки разделов, серии раздела."""
    lg = ctx["lg"]
    t = T[lg]
    shown = [r for r in rubrics if has_page(r)]
    cur = active or shown[0]
    total = sum(1 for r in shown for it in items_of(r) if is_out(it))
    tiles = []
    for r in rubrics:
        if not has_page(r):
            tiles.append(f'<span class="lg-tile off"><span class="lg-acc">{icon(r["key"])}</span>'
                         f'<b>{html.escape(r["label"])}</b><span class="m">{t["planned"]}</span></span>')
            continue
        # Выбранный раздел — рамкой; на странице рубрики её плитка ещё и «текущая страница».
        cls = "lg-tile on" if r is cur else "lg-tile"
        here = ' aria-current="page"' if r is cur and active is not None else ""
        tiles.append(f'<a class="{cls} hov" href="{page(lg, r["key"])}"{here}>'
                     f'<span class="lg-acc">{icon(r["key"])}</span><b>{html.escape(r["label"])}</b>'
                     f'<span class="m">{rubric_meta(lg, r)}</span></a>')
    n = len(cur["cycles"])
    stage = "".join(series_card(ctx, cur, k) for k in range(n))
    if n == 1:
        stage += side_block(ctx, cur)
    h_hero, h_sec = ("h1", "h2") if active is None else ("p", "h1")
    after = ""
    if t["after_kick"]:
        after = f"""
  <section class="lg-after">
    <div class="lg-cols">
      <div><p class="lg-kick">{t['after_kick']}</p><h2 class="lg-h2">{t['after_h']}</h2></div>
      <p class="lg-lead">{t['after_p']}</p>
    </div>
    <div class="lg-promos">{promo_cards()}</div>
  </section>"""
    if active is None:
        rel, title, desc, og_type, ld = "", t["index_title"], t["index_desc"], "website", None
    else:
        rel, title, desc, og_type = cur["key"], cur["title"], cur["desc"], "website"
        trail = [(SECTION, section(lg)), (cur["label"], page(lg, cur["key"]))]
        ld = {"@context": "https://schema.org", **breadcrumbs_ld(trail)}
    sections_word = t["sections"][min(len(rubrics), len(t["sections"])) - 1]
    return f"""{head(ctx, rel, title=title, desc=desc, og_type=og_type, jsonld=ld)}
{topbar(ctx, rel)}
<main id="main" class="lg">
  <section class="lg-hero lg-cols">
    <div><p class="lg-kick">{t['hero_kick'].format(n=form(lg, total, 'txt'))}</p>
    <{h_hero} class="lg-h1">{t['hero_h1'].format(sections=sections_word)}</{h_hero}></div>
    <p class="lg-lead">{t['hero_lead']}</p>
  </section>
  <nav class="lg-tiles" aria-label="{t['tiles_aria']}">{''.join(tiles)}</nav>
  <div class="lg-shead hov">
    <span class="lg-acc">{icon(cur['key'], 46)}</span>
    <{h_sec} class="lg-sh">{html.escape(cur['label'])} <span class="m">· {rubric_meta(lg, cur, reading=True)}</span></{h_sec}>
    <p>{html.escape(cur['card'])}</p>
  </div>
  <div class="lg-stage n{n}{' one' if n == 1 else ''}" data-n="{n}">{stage}</div>{after}
</main>
{site_footer(lg)}
</body>
</html>
"""


def rubric_page(ctx: dict, r: dict) -> str:
    return library_page(ctx, ctx["rubrics"], r)


def index_page(ctx: dict, rubrics: list[dict]) -> str:
    return library_page(ctx, rubrics, None)


# ── Статья «Г»: подводка колонками, код с шапкой, «главное» и «осторожно», чек-лист ──
H2_RE = re.compile(r'<h2 id="(?P<id>[^"]+)">(?P<text>(?:(?!</h2>).)*?)(?:<a class="anchor"[^>]*>#</a>)?</h2>', re.S)


def chip(lg: str, text: str) -> str:
    """«Часть 1. Java, которая встретится…» → «1. Java»: подпись оглавления — до запятой, двоеточия, тире."""
    s = re.sub(r"<[^>]+>", "", text).strip()
    s = re.sub(T[lg]["chip_part"], r"\1. ", s)
    s = re.split(r",\s|:\s|\s—\s", s)[0]
    if len(s) > 34:
        s = s[:32].rsplit(" ", 1)[0] + "…"
    return html.escape(html.unescape(s))


def intro_box(body: str) -> str:
    """Подводка («> **Для кого.** … **Что будет.** …») — двумя колонками, как в концепте; прочее — строкой ниже."""
    m = re.search(r'<blockquote class="lead">(.*?)</blockquote>', body, re.S)
    if not m:
        return body
    cols, rest = [], []
    for p_ in re.findall(r"<p>(.*?)</p>", m.group(1), re.S):
        lab = re.match(r"<strong>([^<]+?)\.?</strong>\s*(.*)", p_, re.S)
        if lab and len(cols) < 2:
            cols.append(f'<div><b class="lg-lab">{lab.group(1).rstrip(".")}</b><p>{lab.group(2)}</p></div>')
        elif lab:
            rest.append(f'<p><b class="lg-lab">{lab.group(1).rstrip(".")}</b> {lab.group(2)}</p>')
        else:
            rest.append(f"<p>{p_}</p>")
    box = (f'<div class="lg-intro"><div class="lg-intro-cols">{"".join(cols)}</div>'
           + (f'<div class="lg-intro-more">{"".join(rest)}</div>' if rest else "") + "</div>")
    return body[:m.start()] + box + body[m.end():]


def callouts(lg: str, body: str) -> str:
    """⚠️ — «осторожно» рамкой; 🔑 — «главное» двойной рамкой. Текст до 🔑 остаётся абзацем."""
    def warn(m: re.Match) -> str:
        return (f'<div class="lg-warn"><span class="lg-warn-i" aria-hidden="true">!</span>'
                f'<p>{m.group(1).strip()}</p></div>')
    body = re.sub(r"<p>⚠️\s*(.*?)</p>", warn, body, flags=re.S)

    def key(m: re.Match) -> str:
        before, after = m.group(1).strip(), m.group(2).strip()
        after = re.sub(r"^(?:Это\s+)?главн(?:ая|ое)(?:\s+мысль)?:\s*", "", after, flags=re.I)
        after = re.sub(r"^(<strong>)?(\w)", lambda x: (x.group(1) or "") + x.group(2).upper(), after)
        box = (f'<div class="lg-key hov"><span class="lg-acc">{icon("key", 26)}</span>'
               f'<div><span class="lg-lab">{T[lg]["key_label"]}</span><p>{after}</p></div></div>')
        return (f"<p>{before}</p>" if before else "") + box
    return re.sub(r"<p>((?:(?!</p>).)*?)🔑\s*(.*?)</p>", key, body, flags=re.S)


def sections_of(body: str) -> list[tuple[int, int, str, str]]:
    """Разделы статьи: (начало, конец, id, заголовок) по <h2>."""
    hs = list(H2_RE.finditer(body))
    return [(h.start(), hs[i + 1].start() if i + 1 < len(hs) else len(body), h.group("id"), h.group("text"))
            for i, h in enumerate(hs)]


def aside(item: tuple) -> str:
    ic, title, text, href, cta = item
    return (f'<aside class="lg-card hov"><span class="lg-acc">{icon(ic, 32)}</span><b>{html.escape(title)}</b>'
            f'<span>{html.escape(text)}</span><a class="lg-btn" href="{href}">{html.escape(cta)}</a></aside>')


def article_body(ctx: dict, r: dict, a: dict, nxt: dict | None) -> tuple[str, str]:
    """Тело статьи «Г» и оглавление-чипы."""
    lg = ctx["lg"]
    t = T[lg]
    body = a["html"].replace("<hr />", "")
    body = intro_box(body)
    body = callouts(lg, body)
    if lg == DEFAULT_LANG:
        # «Попробуй» — живые схемы концепта (tries.py); тексты схем — русские.
        body = tries.place(body, f"{r['key']}/{a['slug']}")
    secs = sections_of(body)
    toc = "".join(f'<a href="#{i}">{chip(lg, txt)}</a>' for _, _, i, txt in secs)
    # С конца — чтобы позиции не съезжали.
    has_forge = any(re.sub(r"<[^>]+>", "", txt).strip() == t["forge_h"] for _, _, _, txt in secs)
    for start, end, sid, txt in reversed(secs):
        name = re.sub(r"<[^>]+>", "", txt).strip()
        part = body[start:end]
        if name == t["check_h"]:
            n = 0

            def box(m: re.Match) -> str:
                nonlocal n
                lis = re.findall(r"<li>(.*?)</li>", m.group(1), re.S)
                n = len(lis)
                return ('<ul class="lg-check">' + "".join(
                    f'<li><label><input type="checkbox"><span>{x}</span></label></li>' for x in lis) + "</ul>")
            part = re.sub(r"<ol[^>]*>(.*?)</ol>", box, part, count=1, flags=re.S)
            if n:
                count = t["checked"].format(k='<b data-check-done>0</b>', n=n)
                part = part.replace('<ul class="lg-check">', f'<p class="lg-count" data-check-count hidden>{count}</p>'
                                    f'<ul class="lg-check" data-check="{lg}/{r["key"]}/{a["slug"]}">', 1)
        if name == t["next_h"] and nxt:
            part += f'<p class="lg-nextlink"><a href="{page(lg, r["key"], nxt["slug"])}">{t["next_link"].format(title=html.escape(plain(nxt["title"])))}</a></p>'
        if lg == DEFAULT_LANG and (name == t["forge_h"] or (name == t["next_h"] and not has_forge)):
            part = f'<section class="lg-with-aside"><div>{part}</div>{aside(ASIDE_FORGE if name == t["forge_h"] else ASIDE_BOOT)}</section>'
        body = body[:start] + part + body[end:]
    return body, toc


def article_page(ctx: dict, r: dict, a: dict, cycle: dict, prev: dict | None, nxt: dict | None,
                 upcoming: list[dict], where: str) -> str:
    lg = ctx["lg"]
    t = T[lg]
    rel = f"{r['key']}/{a['slug']}"
    url = url_of(lg, rel)
    page_title = f"{plain(a['title'])} — {SECTION}"
    unit = r["unit"].lower() if lg == DEFAULT_LANG else r["unit"]
    # Путь для поисковика — раздел / рубрика / сам текст: последним звеном
    # BreadcrumbList называют текущую страницу.
    trail = [(SECTION, section(lg)), (r["label"], page(lg, r["key"]))]
    jsonld = {
        "@context": "https://schema.org",
        "@graph": [
            {
                "@type": "Article",
                "headline": plain(a["title"]),
                "description": a["desc"],
                "inLanguage": lg,
                "url": url,
                "image": url + "/og.png",
                "isPartOf": {"@type": "CreativeWorkSeries", "name": cycle["name"]},
                "publisher": {"@type": "Organization", "name": "Hammerhall", "url": SITE + "/"},
            },
            breadcrumbs_ld(trail + [(plain(a["title"]), page(lg, r["key"], a["slug"]))]),
        ],
    }
    series_href = f"{page(lg, r['key'])}#{cycle['id']}"
    minutes = t["minutes"].format(min=a["minutes"])
    of_n = t["unit_of"].format(unit=unit, num=a["num"], n=len(cycle["items"]))
    body, toc = article_body(ctx, r, a, nxt)
    left = (f'<a href="{series_href}"><span>{html.escape(t["series_back"].format(name=cycle["name"], arts=form(lg, len(cycle["items"]), "art")))}</span>'
            f'<b>{t["all_series"]}</b></a>')
    if nxt:
        right = (f'<a class="r" href="{page(lg, r["key"], nxt["slug"])}"><span>{t["next_unit"].format(unit=unit, num=nxt["num"])}</span>'
                 f'<b>{inline(nxt["title"])}</b></a>')
    elif upcoming:
        right = (f'<div class="r"><span>{t["soon_unit"].format(unit=unit, num=upcoming[0]["num"])}</span>'
                 f'<b>{inline(upcoming[0]["title"])}</b></div>')
    else:
        right = ""
    return f"""{head(ctx, rel, title=page_title, desc=a['desc'], og_type='article', jsonld=jsonld)}
{topbar(ctx, rel)}
<main id="main" class="lg">
  <nav class="lg-where" aria-label="{t['where_aria']}">
    <a href="{section(lg)}">{t['section_label']}</a><span aria-hidden="true">›</span>
    <a href="{series_href}">{html.escape(r['label'])} · {html.escape(t['quote'].format(cycle['name']))}</a><span aria-hidden="true">›</span>
    <span aria-current="page">{of_n}</span><span class="grow"></span><span>{minutes}</span>
  </nav>
  <article class="lg-art">
    <p class="lg-kick">{html.escape(t['quote'].format(cycle['name']))} · {unit} {a['num']} · {minutes}</p>
    <h1>{inline(a['title'])}</h1>
    <nav class="lg-toc" aria-label="{t['toc_aria']}">{toc}</nav>
{body}
    <nav class="lg-pn" aria-label="{t['pager_aria']}">{left}{right}</nav>
  </article>
</main>
{site_footer(lg)}
</body>
</html>
"""


def sitemap(entries: list[tuple[str, list[tuple[str, str]]]], today: str) -> str:
    """entries: (адрес, версии на других языках). xhtml:link — только у страниц с переводом."""
    lines = []
    for loc, alt in entries:
        if not alt:
            lines.append(f"  <url><loc>{loc}</loc><lastmod>{today}</lastmod></url>")
            continue
        links = "".join(f'\n    <xhtml:link rel="alternate" hreflang="{code}" href="{href}"/>'
                        for code, href in alt)
        lines.append(f"  <url><loc>{loc}</loc><lastmod>{today}</lastmod>{links}\n  </url>")
    ns = ' xmlns:xhtml="http://www.w3.org/1999/xhtml"' if any(alt for _, alt in entries) else ""
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"{ns}>\n'
            + "\n".join(lines) + "\n</urlset>\n")


LINK_RE = re.compile(r'href="(?P<site>https://hammerhall\.io)?(?P<pre>/[a-z]{2})(?P<sec>/ledger)'
                     r'(?P<rel>(?:/[^"#?]*)?)(?P<tail>[?#][^"]*)?"')


def fallback_links(ctx: dict, body: str, where: str) -> str:
    """
    🔑 Перевод ссылается на тексты на своём языке (/en/ledger/…), а переведены
    не все. Ссылка на страницу, которой на этом языке нет, уводится на русскую —
    тот же номер и то же слово. Якорь к заголовку оставляем только у рубрик
    и главной (id циклов общие); у текста он по-английски и на русской
    странице не найдётся — снимаем.
    """
    lg = ctx["lg"]
    prefix = LANGS[lg]["prefix"]

    def fix(m: re.Match) -> str:
        if m.group("pre") != prefix:
            return m.group(0)
        rel = m.group("rel").strip("/")
        if rel in ctx["pub"][lg]:
            return m.group(0)
        tail = m.group("tail") or ""
        if tail.startswith("#") and "/" in rel:
            tail = ""
        new = f'href="{m.group("site") or ""}{page(DEFAULT_LANG, rel)}{tail}"'
        ctx["fallbacks"].append(f"{where} → {page(DEFAULT_LANG, rel)}{tail}")
        return new

    return LINK_RE.sub(fix, body)


# ───────────────────────────────────────────────────────────────────────
def load_texts(ledger: Path, lg: str, rubrics: list[dict], hold: set[str]) -> None:
    """Прочитать вышедшие тексты языка: заголовок, минуты и HTML тела."""
    for r in rubrics:
        folder = src_dir(ledger, lg, r)
        for c in r["cycles"]:
            for it in c["items"]:
                if not is_out(it):
                    continue
                md = (folder / it["src"]).read_text(encoding="utf-8")
                title, meta, rest = split_article(md, lg)
                if lg == DEFAULT_LANG and f"{r['key']}/{it['slug']}" in hold:
                    # Придержан: в оглавлении — «скоро», страницы нет.
                    for k in ("src", "desc"):
                        it.pop(k)
                    it["title"] = title
                    continue
                if meta["cycle"] != c["name"] or meta["num"] != it["num"]:
                    sys.exit(f"{LANGS[lg]['src'] + '/' if LANGS[lg]['src'] else ''}{r['key']}/{it['src']}: "
                             f"шапка «{meta['cycle']}» · {meta['num']} не совпадает "
                             f"с манифестом «{c['name']}» · {it['num']}")
                it["title"] = title
                it["minutes"] = meta["min"]
                it["html"] = postprocess(pandoc(rest), lg, md)
                print(f"  {lg}/{r['key']}/{it['slug']}: в шапке {meta['min']}, "
                      f"по формуле {reading_minutes(md, lg)}")


def load_published(path: str | None) -> frozenset[str]:
    """
    Адреса, которые уже на сайте: строка — /ledger/… или https://hammerhall.io/ledger/…;
    пустые строки и «#…» — мимо. Конвейер берёт их из живых карт сайта (tools/site/published.sh).
    """
    if not path:
        return frozenset()
    live = set()
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith(SITE):
            line = line[len(SITE):]
        if not re.fullmatch(r"(/[a-z]{2})?/ledger(/[a-z0-9-]+)*", line):
            sys.exit(f"--published: не адрес раздела — {line}")
        live.add(line)
    if not live:
        sys.exit(f"--published {path}: ни одного адреса — живые карты не прочитались? Без них охрана вышедших "
                 f"страниц не работает")
    return frozenset(live)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ledger", default=str(HERE.parents[1]),
                    help="корень hammerhall-ledger (источник текстов); по умолчанию — этот репозиторий")
    ap.add_argument("--out", default=str(HERE / "public"),
                    help="куда собрать: <out>/ledger и <out>/en/ledger; по умолчанию — tools/site/public")
    ap.add_argument("--published", default=None,
                    help="файл с адресами, которые уже на сайте; без него «уже на сайте» — то, что лежит в --out")
    ap.add_argument("--og", action="store_true", help="перерисовать картинки превью")
    ap.add_argument("--hold", default="",
                    help="рубрика/адрес через запятую (testing/2-first-test): русский текст готов, "
                         "но пока «скоро»")
    args = ap.parse_args()
    hold = {re.sub(r"^ledger/", "", h.strip().strip("/")) for h in args.hold.split(",") if h.strip()}

    ledger = Path(args.ledger).resolve()
    live = load_published(args.published)
    legal_line()                                   # нет реквизитов — стоп до сборки, а не на середине
    for r in RUBRICS:
        if not r.get("planned") and not (ledger / r["key"]).is_dir():
            sys.exit(f"нет папки {ledger / r['key']} — укажи репозиторий Ledger: --ledger <путь>")
    public = Path(args.out).resolve()

    def out_of(lg: str) -> Path:
        return public / LANGS[lg]["prefix"].strip("/") / "ledger" if LANGS[lg]["prefix"] else public / "ledger"

    # 🔑 Какие языки собираем: русский — всегда; перевод — если в Ledger есть его
    # папка (en/). Нет папки — собираем без него и говорим об этом. Но если
    # страницы перевода уже на сайте, а папки нет — стоп: снять перевод с адресов
    # молча нельзя.
    built = [DEFAULT_LANG]
    for lg in LANGS:
        if lg == DEFAULT_LANG:
            continue
        if (ledger / LANGS[lg]["src"]).is_dir():
            built.append(lg)
        elif any(out_of(lg).rglob("index.html")) or any(p == section(lg) or p.startswith(section(lg) + "/")
                                                          for p in live):
            sys.exit(f"{lg}: страницы перевода на сайте есть ({out_of(lg).relative_to(public)}), "
                     f"а папки {lg}/ в Ledger нет — снять перевод с адресов можно только отдельным решением")
        else:
            print(f"  {lg}: папки {lg}/ в Ledger нет — собираю без этого языка")

    # ⚠️ Проверка манифеста — ПОСЛЕ сопоставления с файлами: «вышел» = файл в Ledger,
    # и только тогда видно, что у вышедшего текста нет desc.
    sites: dict[str, list[dict]] = {}
    for lg in built:
        rubrics = localize(lg)
        attach_sources(ledger, out_of(lg), lg, rubrics, live)
        sites[lg] = rubrics
    check_manifest()
    for lg in built[1:]:
        check_localized(lg, sites[lg])

    out = out_of(DEFAULT_LANG)
    out.mkdir(parents=True, exist_ok=True)

    # 🔴 --hold — для текста, который ЕЩЁ не вышел. Опечатка в адресе молча
    # опубликовала бы текст, а придержанный вышедший снял бы страницу с адреса,
    # который «не меняется никогда»: снять текст с сайта — отдельное решение.
    known = {f"{r['key']}/{it['slug']}": it for r in RUBRICS if not r.get("planned")
             for it in items_of(r) if is_out(it)}
    for h in sorted(hold):
        if h not in known:
            sys.exit(f"--hold {h}: такого готового текста в манифесте нет — пиши рубрика/адрес, "
                     f"например testing/2-first-test")
        if (out / h / "index.html").is_file() or page(DEFAULT_LANG, h) in live:
            sys.exit(f"--hold {h}: текст уже на сайте — придержать можно только тот, что ещё не вышел")

    for lg in built:
        load_texts(ledger, lg, sites[lg], hold)
        for r in sites[lg]:
            if not has_page(r) and lg == DEFAULT_LANG and not r.get("planned"):
                sys.exit(f"{r['key']}: в рубрике нет ни одного опубликованного текста — "
                         f"сделай её planned, пока не выйдет первый")

    # Что вышло на каждом языке — до того, как рисовать хоть одну страницу:
    # от этого зависят hreflang, переключатель и ссылки перевода.
    pub: dict[str, set[str]] = {}
    for lg in built:
        rels = {""}
        for r in sites[lg]:
            if has_page(r):
                rels.add(r["key"])
                rels.update(f"{r['key']}/{it['slug']}" for it in items_of(r) if is_out(it))
        pub[lg] = rels

    css = (HERE / "assets" / "ledger.css").read_text(encoding="utf-8")
    for mark in ("/* @tokens */", "/* @fonts */", "/* @header */"):
        if css.count(mark) != 1:
            sys.exit(f"в assets/ledger.css нет ровно одной метки {mark}")
    css = css.replace("/* @tokens */", contract_tokens())
    css = css.replace("/* @fonts */", header_fonts(out))
    css = css.replace("/* @header */", contract_header())
    js = (HERE / "assets" / "ledger.js").read_text(encoding="utf-8")
    (out / "ledger.css").write_text(css, encoding="utf-8")
    (out / "ledger.js").write_text(js, encoding="utf-8")
    v = {"css": hashlib.sha1(css.encode()).hexdigest()[:8],
         "js": hashlib.sha1(js.encode()).hexdigest()[:8]}

    published: dict[str, list[str]] = {lg: [] for lg in built}
    og_jobs: list[dict] = []
    fallbacks: list[str] = []
    for lg in built:
        t = T[lg]
        ctx = {"lg": lg, "v": v, "pub": pub, "built": built, "fallbacks": fallbacks, "rubrics": sites[lg]}
        lout = out_of(lg)
        lout.mkdir(parents=True, exist_ok=True)
        expected: set[Path] = set()
        if lg == DEFAULT_LANG:
            expected.add(lout / FONTS_DIR)           # шрифты шапки (header_fonts) — не страница
        og_jobs.append({"path": lout / "og.png", "kicker": SECTION, "title": t["og_index"],
                        "meta": f"hammerhall.io{section(lg)}"})
        for r in sites[lg]:
            if not has_page(r):
                continue
            its = items_of(r)
            outs = [it for it in its if is_out(it)]
            rdir = lout / r["key"]
            rdir.mkdir(exist_ok=True)
            expected.add(rdir)
            (rdir / "index.html").write_text(rubric_page(ctx, r), encoding="utf-8")
            published[lg].append(r["key"])
            og_jobs.append({"path": rdir / "og.png", "kicker": t["og_rubric"].format(section=SECTION),
                            "title": r["og"], "meta": f"hammerhall.io{page(lg, r['key'])}"})

            cycle_of = {id(it): c for c in r["cycles"] for it in c["items"]}
            for i, a in enumerate(outs):
                prev = outs[i - 1] if i > 0 else None
                nxt = outs[i + 1] if i + 1 < len(outs) else None
                cycle = cycle_of[id(a)]
                # Что готовится дальше — в том же цикле; цикл закончился — дальше по рубрике.
                pos = cycle["items"].index(a)
                upcoming = [it for it in cycle["items"][pos + 1:] if not is_out(it)]
                where = t["in_cycle"].format(name=cycle["name"])
                if not upcoming:
                    upcoming = [it for it in its[its.index(a) + 1:] if not is_out(it)]
                    where = t["in_rubric"].format(label=r["label"])
                d = rdir / a["slug"]
                d.mkdir(exist_ok=True)
                expected.add(d)
                if lg != DEFAULT_LANG:
                    a["html"] = fallback_links(ctx, a["html"], page(lg, r["key"], a["slug"]))
                (d / "index.html").write_text(article_page(ctx, r, a, cycle, prev, nxt, upcoming, where),
                                              encoding="utf-8")
                published[lg].append(f"{r['key']}/{a['slug']}")
                kicker = t["og_article"].format(section=SECTION, cycle=cycle["name"], num=a["num"])
                og_jobs.append({"path": d / "og.png", "kicker": kicker,
                                "title": plain(a["title"]), "meta": t["minutes"].format(min=a["minutes"])})

        (lout / "index.html").write_text(index_page(ctx, sites[lg]), encoding="utf-8")

        # 🔑 Папки, которых в манифесте больше нет, — собранные этим же генератором
        # страницы (только index.html и og.png): убираем, иначе старый адрес
        # продолжал бы отдавать старую страницу. С чем-то ещё внутри — не трогаем.
        # Снизу вверх (14.11): сначала страницы рубрики, потом её главная — иначе
        # главная ушедшей рубрики ещё держит папки страниц и остаётся до второго запуска.
        for d in sorted((p for p in lout.rglob("*") if p.is_dir()), reverse=True):
            if d in expected or any(d in e.parents for e in expected) or not d.exists():
                continue
            index = d / "index.html"
            generated = (index.is_file()
                         and f'href="{ASSETS}ledger.css' in index.read_text(encoding="utf-8")
                         and {f.name for f in d.iterdir()} <= {"index.html", "og.png"})
            if generated:
                shutil.rmtree(d)
                print(f"  убрана старая папка {d.relative_to(public)} — адреса больше нет")
            else:
                print(f"⚠️ {d.relative_to(public)}: папки нет в манифесте, и это не собранная генератором "
                      f"страница — разберись руками")

    if fallbacks:
        print(f"  ссылки перевода на страницы, которых на этом языке нет, — на русские ({len(fallbacks)}):")
        for f in fallbacks:
            print(f"    {f}")

    # 🔑 Карта — у каждого языка своя, в папке языка (владелец 03.12: «три карты в robots.txt»):
    # /ledger/sitemap.xml и /en/ledger/sitemap.xml — только адреса своего пути (протокол
    # sitemaps.org). Корень сайта, его разделы и robots.txt — у сайта: он перечисляет все три карты.
    today = dt.date.today().isoformat()
    for lg in built:
        ctx = {"lg": lg, "pub": pub, "built": built}
        entries: list[tuple[str, list[tuple[str, str]]]] = [(url_of(lg, ""), alternates(ctx, ""))]
        entries += [(url_of(lg, rel), alternates(ctx, rel)) for rel in published[lg]]
        (out_of(lg) / "sitemap.xml").write_text(sitemap(entries, today), encoding="utf-8")

    # 🔑 Превью — исходники в tools/site/og/ по тем же путям, что на сайте: перерисовка на каждой
    # сборке давала бы новые байты (шрифты и сглаживание машины). --og рисует их туда, сборка копирует.
    for j in og_jobs:
        j["src"] = OG_SRC / j["path"].relative_to(public)
    if args.og:
        render_og(og_jobs)
    for j in og_jobs:
        if j["src"].is_file():
            j["path"].parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(j["src"], j["path"])
    missing = [str(j["path"].relative_to(public)) for j in og_jobs if not j["path"].is_file()]
    if missing:
        sys.exit("нет картинок превью: " + ", ".join(missing) + " — запусти с --og и закоммить tools/site/og/")
    for lg in built:
        print(f"✅ {lg}: страниц {len(published[lg])} + главная раздела → {out_of(lg)}")


def render_og(jobs: list[dict]) -> None:
    from playwright.sync_api import sync_playwright
    tpl = (HERE / "assets" / "og.html").read_text(encoding="utf-8")
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": 1200, "height": 630})
        for j in jobs:
            page.set_content(tpl.replace("{{kicker}}", html.escape(j["kicker"]))
                                .replace("{{title}}", html.escape(j["title"]))
                                .replace("{{meta}}", html.escape(j["meta"])))
            j["src"].parent.mkdir(parents=True, exist_ok=True)
            page.screenshot(path=str(j["src"]), type="png")
        browser.close()


if __name__ == "__main__":
    main()
