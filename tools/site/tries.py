"""«Попробуй» в статьях Iron Ledger — живые схемы концепта «Г» (владелец 01.12, 11:32:
«„попробуй“ в статьях сделать… посмотри по концепту»).

Источник — доски концепта `ArticleG` (g_article.py: порядок шагов, конечная операция, дважды
по одному стриму, конвейер) и `ArticleG2` (g_article2.py: TaskKey.parse, фазы сборки, таблица
задачи → тесты, отчёт JaCoCo). Тексты и данные — со столов концепта; они же — из самих статей
(вывод программ, сообщения исключений, строки таблицы теста), сверены с текстами 01.12.

🔑 Всё содержимое — здесь, в разметке: у каждой схемы несколько состояний, и тексты всех
состояний лежат в атрибутах `data-alt` / `data-cls` (JSON-массив по номеру состояния).
`ledger.js` только переключает номер (`wireTry`). Без скрипта видно состояние по умолчанию —
схема читается как обычная картинка с подписью.

⚠️ Без `style="…"`: задержки анимации и ширины — классами (`ledger.css`, блок «Попробуй»).

Где стоит схема — `TRY`: статья → (id заголовка, место в разделе, схема). Место:
`code:N` — после N-го блока кода раздела (−1 — после последнего), `p:N` — после N-го абзаца,
`table` — после первой таблицы. Раздел — от заголовка до следующего <h2>/<h3>.
"""

from __future__ import annotations

import html
import json
import re

LABEL = "Попробуй"


def _attr(values: list) -> str:
    return html.escape(json.dumps(values, ensure_ascii=False), quote=True)


def _classes(base: str, classes: list[str] | None, k0: int) -> str:
    c = " ".join(x for x in (base, classes[k0] if classes else "") if x)
    return f' class="{c}"' if c else ""


def _alt(tag: str, texts: list[str], base: str = "", classes: list[str] | None = None, extra: str = "", k0: int = 0) -> str:
    """Элемент с текстом по состоянию; `classes` — добавочный класс по состоянию; `k0` — состояние в разметке."""
    data = f' data-alt="{_attr(texts)}"' + (f' data-cls="{_attr(classes)}"' if classes else "")
    return f"<{tag}{_classes(base, classes, k0)}{data}{extra}>{html.escape(texts[k0])}</{tag}>"


def _wrap(tag: str, base: str, classes: list[str], inner: str, k0: int = 0) -> str:
    """Обёртка с классом по состоянию — содержимое не меняется."""
    return f'<{tag}{_classes(base, classes, k0)} data-cls="{_attr(classes)}">{inner}</{tag}>'


def _bar(title: str, buttons: str) -> str:
    return (f'<div class="lg-try-bar"><span class="lg-try-lab">{LABEL} · {html.escape(title)}</span>'
            f'<span class="lg-try-sp"></span>{buttons}</div>')


def _set(k: int, text: str, on: bool) -> str:
    return (f'<button type="button" class="lg-try-b" data-set="{k}" aria-pressed="{"true" if on else "false"}">'
            f'{html.escape(text)}</button>')


def _figure(kind: str, state: int, inner: str, states: int) -> str:
    return f'<figure class="lg-try" data-try="{kind}" data-state="{state}" data-states="{states}">{inner}</figure>'


# ── «Стрим вместо цикла» (streams/1) ─────────────────────────────────

GUESTS = "[Глеб, Дина, Вера, Борис]"
ERR = ("Coffee.java:60: error: cannot find symbol\n            .filter(order -> order.total() >= 500)\n"
       "                                  ^\n  symbol:   method total()\n  location: variable order of type String")
LOG_ON = ("filter: заказ 1\nfilter: заказ 2\nfilter: заказ 3\nfilter: заказ 4\nmap:    заказ 4\n"
          "filter: заказ 5\nfilter: заказ 6\nmap:    заказ 6\n…")
EXC = "IllegalStateException: stream has already been operated upon or closed"
CONVEYOR = [("pass", "Глеб"), ("drop", ""), ("pass", "Дина"), ("pass", "Вера"), ("drop", ""), ("pass", "Борис")]


def conveyor(label: str, paused: bool = False, cls_states: list[str] | None = None) -> str:
    """Конвейер концепта (`conveyor` в art_common.py): заказы едут слева направо, filter отсеивает, map превращает в имя."""
    movers = "".join(
        f'<div class="cv {kind} d{k}"><span class="a">заказ</span>'
        + (f'<span class="b">{html.escape(name)}</span>' if kind == "pass" else "") + "</div>"
        for k, (kind, name) in enumerate(CONVEYOR))
    data = f' data-cls="{_attr(cls_states)}"' if cls_states else ""
    return (f'<div class="lg-cv{" paused" if paused else ""}" role="img" aria-label="{html.escape(label)}"{data}>'
            '<div class="lg-cv-belt" aria-hidden="true"></div>'
            '<span class="lg-cv-src">orders.stream()</span>'
            '<div class="lg-cv-gate g1" aria-hidden="true"></div><span class="lg-cv-st g1">filter ≥ 500</span>'
            '<div class="lg-cv-gate g2" aria-hidden="true"></div><span class="lg-cv-st g2">map → гость</span>'
            f'<span class="lg-cv-end">toList()</span>{movers}</div>')


def conveyor_figure() -> str:
    return ('<figure class="lg-fig">'
            + conveyor("Конвейер: заказы едут слева направо; filter отсеивает те, что меньше 500 ₽; map превращает заказ в имя гостя")
            + '<figcaption>filter отбраковывает, map превращает заказ в имя, toList() собирает ответ.</figcaption></figure>')


def order_demo() -> str:
    flow = ('<div class="lg-try-flow"><span>Stream&lt;Order&gt;</span><i aria-hidden="true">→</i>'
            + _alt("span", ["filter", "map"], "op") + '<i aria-hidden="true">→</i>'
            + _alt("span", ["Stream<Order>", "Stream<String>"]) + '<i aria-hidden="true">→</i>'
            + _alt("span", ["map", "filter"], "op") + '<i aria-hidden="true">→</i>'
            + _alt("span", [f"Stream<String> → {GUESTS}", "у String нет total() ✗"], "", ["", "bad"]) + "</div>")
    inner = (_bar("порядок шагов", _set(0, "filter → map", True) + _set(1, "map → filter", False))
             + flow
             + _alt("pre", [GUESTS, ERR], "lg-try-out", ["ok", "fail"], ' role="status"')
             + "<figcaption>После map по конвейеру едут строки — у строки нет суммы заказа.</figcaption>")
    return _figure("order", 0, inner, 2)


def lazy_demo() -> str:
    inner = (_bar("конечная операция", _set(0, "без неё", True) + _set(1, ".toList()", False))
             + conveyor("Конвейер: без конечной операции стоит, с toList() — заказы едут по одному через filter и map",
                        paused=True, cls_states=["paused", ""])
             + _alt("pre", ["конвейер собран, конечной операции нет", LOG_ON], "lg-try-out", ["", ""], ' role="status"'))
    return _figure("lazy", 0, inner, 2)


def once_demo() -> str:
    buttons = ('<button type="button" class="lg-try-b hot" data-next>lazy.count()</button>'
               '<button type="button" class="lg-try-b quiet" data-reset>новый стрим</button>')
    first = _wrap("div", "lg-try-cell", ["", "ok", "ok"], "<span>первый вызов</span>" + _alt("b", ["—", "4", "4"]))
    second = _wrap("div", "lg-try-cell", ["", "", "bad"], "<span>второй вызов</span>" + _alt("b", ["—", "—", EXC], "small"))
    inner = _bar("дважды по одному стриму", buttons) + f'<div class="lg-try-two" role="status">{first}{second}</div>'
    return _figure("once", 0, inner, 3)


# ── «Что нужно знать до Spring» (articles/0) ─────────────────────────

CASES = [  # показ, итог, шаг, на котором остановилось (-1 — дошёл до конца)
    ("GD-130", "TaskKey[number=130]", -1),
    ("␣GD-130␣", "TaskKey[number=130]", -1),
    ("GD-1", "TaskKey[number=1]", -1),
    ("gd-130", "IllegalArgumentException: ключ начинается с GD-: gd-130", 2),
    ("GD-0130", "IllegalArgumentException: после GD- нужен номер: цифры, без нуля впереди: GD-0130", 3),
    ("GD-", "IllegalArgumentException: после GD- нужен номер: цифры, без нуля впереди: GD-", 3),
    ("130", "IllegalArgumentException: ключ начинается с GD-: 130", 2),
    ("GD-12a", "IllegalArgumentException: после GD- нужен номер: цифры, без нуля впереди: GD-12a", 3),
    ("null", "IllegalArgumentException: ключ не задан", 0),
    ("GD-99999999999", 'NumberFormatException: For input string: "99999999999"', 4),
]
STEPS = ["raw != null", "strip()", 'startsWith("GD-")', 'matches("[1-9][0-9]*")', "parseInt", "new TaskKey"]


def _note(fail: int) -> str:
    if fail < 0:
        return "Строка прошла все проверки — объект создан."
    if fail == 4:
        return ("Номер не влез в int: таблица в задаче — минимум, а не потолок. "
                "Нашёл такой край — напиши о нём в пул-реквесте.")
    return "Разбор остановился на подсвеченной проверке — дальше строка не пошла."


def parse_demo() -> str:
    buttons = "".join(_set(k, show, k == 0) for k, (show, _, _) in enumerate(CASES))
    def step_cls(j: int) -> list[str]:
        return ["bad" if j == fail else ("ok" if fail < 0 or j < fail else "") for _, _, fail in CASES]
    steps = "".join(_alt("span", [s] * len(CASES), "lg-try-step", step_cls(j))
                    + ('<i aria-hidden="true">→</i>' if j < len(STEPS) - 1 else "")
                    for j, s in enumerate(STEPS))
    inner = (f'<span class="lg-try-lab">{LABEL} · TaskKey.parse(…) на строках из таблицы задачи</span>'
             f'<div class="lg-try-cases">{buttons}</div>'
             f'<div class="lg-try-flow">{steps}</div>'
             + _alt("pre", [r for _, r, _ in CASES], "lg-try-out", ["ok" if f < 0 else "fail" for _, _, f in CASES], ' role="status"')
             + _alt("figcaption", [_note(f) for _, _, f in CASES]))
    return _figure("parse", 0, inner, len(CASES))


PHASES = [("compile", "компилирует твой код"), ("test", "компилирует и запускает тесты"),
          ("package", "собирает .jar"), ("verify", "финальные проверки, покрытие")]


def phase_demo() -> str:
    n = len(PHASES)
    last = n - 1
    buttons = "".join(_set(k, f"./mvnw {p}", k == last) for k, (p, _) in enumerate(PHASES))
    rows = "".join(
        _wrap("div", "lg-ph-row", ["on" if k <= s else "off" for s in range(n)],
              f'<b>{p}</b><span class="lg-ph-bar"><span class="d{k}"></span></span><span>{html.escape(t)}</span>', last)
        for k, (p, t) in enumerate(PHASES))
    outs = ["$ ./mvnw " + PHASES[s][0] + "\n" + "\n".join(f"[INFO] {p} ✓" for p, _ in PHASES[:s + 1]) + "\nBUILD SUCCESS"
            for s in range(n)]
    inner = (_bar("фазы сборки", buttons)
             + f'<div class="lg-ph play-a" data-flip>{rows}</div>'
             + _alt("pre", outs, "lg-try-out ok", None, ' role="status"', last))
    return _figure("phase", last, inner, n)


ROWS = [("GD-130", "130"), ("' GD-130 '", "130"), ("GD-1", "1"), ("gd-130", "ошибка"), ("GD-0130", "ошибка"),
        ("GD-", "ошибка"), ("130", "ошибка"), ("GD-12a", "ошибка"), ("null", "ошибка")]


def _seen(a: str, b: str) -> str:
    if a == "null":
        return "rejectsNull() — отдельный тест"
    q = '"' + a.strip("'") + '"'
    return f'{q} → "{b}"' if b != "ошибка" else f"{q} — ошибка"


def run_demo() -> str:
    rows = "".join(
        f'<div class="lg-run-row"><span class="lg-run-dot d{k}"><span class="rp">·</span><span class="rd">✓</span></span>'
        f'<span>{html.escape(a)}</span><span class="{"bad" if b == "ошибка" else ""}">{html.escape(b)}</span>'
        f'<span class="seen">{html.escape(_seen(a, b))}</span></div>'
        for k, (a, b) in enumerate(ROWS))
    button = '<button type="button" class="lg-try-b go" data-replay>▶ ./mvnw test</button>'
    inner = (_bar("таблица задачи → тесты", button)
             + '<div class="lg-run-row head" aria-hidden="true"><span></span><span>на входе</span><span>итог</span><span>как видно в отчёте</span></div>'
             + f'<div class="lg-run" data-flip>{rows}</div>'
             + _alt("p", ["Нажми ▶ — JUnit прогонит каждую строку таблицы как отдельный случай.",
                          "9 из 9 строк таблицы проверены — каждая отдельным случаем. BUILD SUCCESS"],
                    "lg-try-status", ["", "ok"], ' role="status"'))
    return _figure("run", 0, inner, 2)


COV = [("public record TaskKey(int number) {", "none"), ("    public TaskKey {", "g"), ("        if (number < 1) {", "branch"),
       ('            throw new IllegalArgumentException("номер задачи — от 1, а пришло " + number);', "throw"),
       ("        }", "none"), ("    }", "none"), ("    public static TaskKey parse(String raw) { … }", "g"), ("}", "none")]


def cover_demo() -> str:
    def row(line: str, kind: str) -> str:
        code = f'<code>{html.escape(line)}</code>'
        if kind == "branch":
            return _wrap("div", "lg-cov-row", ["part", "full"], f'<span class="dia">◆</span>{code}')
        if kind == "throw":
            return _wrap("div", "lg-cov-row", ["miss", "full"], f"<span></span>{code}")
        return f'<div class="lg-cov-row{" full" if kind == "g" else ""}"><span></span>{code}</div>'
    rows = "".join(row(line, kind) for line, kind in COV)
    inner = (_bar("отчёт JaCoCo", _set(0, "тесты на parse", True) + _set(1, "+ rejectsZero()", False))
             + f'<div class="lg-cov">{rows}</div>'
             + _alt("p", ["Все тесты зелёные, но проверка number < 1 — жёлтая (пройдена одна дорога из двух), "
                          "а строка с throw — красная: сюда тесты не заходили.",
                          "Добавил тест на конструктор — проверка number < 1 пройдена по обеим дорогам, "
                          "строка с throw стала зелёной."], "lg-try-status", None, ' role="status"')
             + "<figcaption>Зелёная строка — тесты её выполнили, красная — ни один, жёлтая — выполнена не полностью. "
               "Ромбик — ветка: обе дороги, одна или ни одной.</figcaption>")
    return _figure("cover", 0, inner, 2)


# ── где стоят ───────────────────────────────────────────────────────

TRY: dict[str, list[tuple[str, str, object]]] = {
    "streams/1-stream-instead-of-loop": [
        ("три-части", "p:1", conveyor_figure),
        ("порядок-шагов-важен", "code:-1", order_demo),
        ("с-конечной-операцией--по-одному-элементу-через-весь-конвейер", "code:-1", lazy_demo),
        ("второй-раз--исключение", "code:-1", once_demo),
    ],
    "articles/0-before-spring": [
        ("фабричный-метод-вместо-конструктора", "code:-1", parse_demo),
        ("одна-команда--много-шагов", "table", phase_demo),
        ("решение-один-тест--много-строк", "code:-1", run_demo),
        ("покрытие-что-тесты-на-самом-деле-прошли", "code:1", cover_demo),
    ],
}

HEAD_RE = re.compile(r'<h([23]) id="([^"]+)"')
CODE_RE = re.compile(r'<div class="code[^"]*">.*?</pre></div>', re.S)
P_RE = re.compile(r"<p>.*?</p>", re.S)
TABLE_RE = re.compile(r'<div class="table-wrap">.*?</table></div>', re.S)


def place(body: str, key: str) -> str:
    """Вставить схемы статьи `рубрика/адрес`. Не нашёлся раздел или место — стоп: схема молча не пропадает."""
    for sid, where, make in reversed(TRY.get(key, [])):
        heads = [(m.start(), m.group(2)) for m in HEAD_RE.finditer(body)]
        at = next((i for i, (_, h) in enumerate(heads) if h == sid), None)
        if at is None:
            raise SystemExit(f"{key}: нет раздела #{sid} для «Попробуй» — заголовок поменялся, поправь tools/ledger/tries.py")
        start = heads[at][0]
        end = heads[at + 1][0] if at + 1 < len(heads) else len(body)
        part = body[start:end]
        kind, _, n = where.partition(":")
        found = list({"code": CODE_RE, "p": P_RE, "table": TABLE_RE}[kind].finditer(part))
        idx = (int(n) if n else 1)
        idx = idx - 1 if idx > 0 else idx
        if not found or not -len(found) <= idx < len(found):
            raise SystemExit(f"{key}: в разделе #{sid} нет места «{where}» для «Попробуй» — поправь tools/ledger/tries.py")
        cut = start + found[idx].end()
        body = body[:cut] + make() + body[cut:]
    return body
