"""Какие примеры гонять: изменённые файлы — на входе (по одному на строку), JSON-список примеров — на выходе.

Зачем (03.12): каждый коммит гонял все 42 примера — правка одной статьи ждала сорок задач. Теперь идут
только примеры, которых правка касается.

Пример идёт, если изменились:
  * его статья (article в example.json) или файлы его папки examples/<пример>/ — тогда и все примеры,
    что стоят на нём (base), по всей цепочке: их проект собирается поверх его;
  * его проверки (checks.sh) или файл, который они упоминают, — тогда только он: проекта это не меняет.
Все примеры — если изменились общие инструменты (tools/, кроме tools/site/), список докачек Maven
или сам конвейер примеров, и при --all.

    git diff --name-only BASE HEAD | python3 tools/select_examples.py
    python3 tools/select_examples.py --all </dev/null
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXAMPLES = ROOT / "examples"
EVERYTHING = {"examples/prefetch-extras.txt", ".github/workflows/examples.yml"}


def load_examples():
    found = {}
    for spec in sorted(EXAMPLES.rglob("example.json")):
        name = spec.parent.relative_to(EXAMPLES).as_posix()
        data = json.loads(spec.read_text(encoding="utf-8"))
        checks = spec.parent / "checks.sh"
        found[name] = {
            "article": data["article"],
            "base": data.get("base"),
            "checks": checks.read_text(encoding="utf-8") if checks.exists() else "",
        }
    return found


def touches_everything(path):
    return path in EVERYTHING or (path.startswith("tools/") and not path.startswith("tools/site/"))


def mentions(text, path):
    """Проверки упоминают путь path — и это не английский двойник (en/testing/… при пути testing/…)."""
    start = 0
    while True:
        i = text.find(path, start)
        if i < 0:
            return False
        before = text[i - 1] if i > 0 else ""
        if not path.startswith("en/") and text[max(0, i - 3):i] == "en/":
            start = i + 1
            continue
        if before in ("", "/", '"', "'", " ", "=", "\t", "\n"):
            return True
        start = i + 1


def select(changed, examples):
    """(список примеров, почему) для изменённых путей changed."""
    wide = sorted(p for p in changed if touches_everything(p))
    if wide:
        return sorted(examples), "все — изменились общие файлы: " + ", ".join(wide[:3])
    code, checks_only = set(), set()
    for name, ex in examples.items():
        for path in changed:
            # своя статья — раньше упоминаний: проверки примера упоминают и её
            if path == ex["article"]:
                code.add(name)
            elif path == f"examples/{name}/checks.sh":
                checks_only.add(name)
            elif path.startswith(f"examples/{name}/"):
                code.add(name)
            elif mentions(ex["checks"], path):
                checks_only.add(name)
    chain = set(code)
    grew = True
    while grew:
        grew = False
        for name, ex in examples.items():
            if name not in chain and ex["base"] in chain:
                chain.add(name)
                grew = True
    chosen = chain | checks_only
    direct = len(code | checks_only)
    return sorted(chosen), f"по правке — {direct}, по цепочке base — ещё {len(chosen) - direct}"


def main(argv):
    examples = load_examples()
    if "--all" in argv:
        chosen, why = sorted(examples), "все — так просили"
    else:
        changed = [line.strip() for line in sys.stdin if line.strip()]
        chosen, why = select(changed, examples)
    print(f"Примеры: {len(chosen)} из {len(examples)} ({why})", file=sys.stderr)
    for name in chosen:
        print(f"  {name}", file=sys.stderr)
    print(json.dumps(chosen, ensure_ascii=False))


if __name__ == "__main__":
    main(sys.argv[1:])
