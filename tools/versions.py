#!/usr/bin/env python3
"""Одно место версий — pom.xml в корне. Здесь — где ещё эти номера написаны: примеры, проверки, статьи.

    python3 tools/versions.py            # сверить: расхождение — строка «файл:строка» и код 1
    python3 tools/versions.py write      # переписать всё под pom.xml

Номера, которые ведёт сам Spring Boot (JUnit, AssertJ, Lombok, Micrometer, Hibernate, плагины Maven), берутся из его
spring-boot-dependencies в ~/.m2 — после сборки любого примера он там есть. Нет — эти места не сверяются,
о чём сказано строкой; в CI это красное: шаг стоит после загрузки зависимостей, и файл там обязан быть.

Чего здесь нет нарочно: истории («это Boot 2–3», «поддержка Java 25 — с JaCoCo 0.8.14») и нарочно старых
версий (JUnit 4 в testing/02). Новое место с номером — строка в PLACES.
"""
import os
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
NS = {"m": "http://maven.apache.org/POM/4.0.0"}
SKIP = {"build", "node_modules", ".venv"}
BOM = "org/springframework/boot/spring-boot-dependencies/{0}/spring-boot-dependencies-{0}.pom"

# (номер, файлы, выражение с одной группой — самим номером)
PLACES = [
    ("boot", "examples/**/pom.xml", r"<artifactId>spring-boot-starter-parent</artifactId>\s*<version>([^<]+)<"),
    ("boot", "**/*.md", r"<artifactId>spring-boot-starter-parent</artifactId>\s*<version>([^<]+)<"),
    ("boot", "examples/prefetch-extras.txt", r"org\.springframework\.boot:[\w-]+:(\S+)"),
    ("boot", "**/*.md", r"Spring Boot (\d+\.\d+\.\d+)\b"),
    ("boot.line", "**/*.md", r"(?:Spring Boot \| |последняя |the latest |Spring Boot )(\d+\.\d+)(?=\.x|,| \||$)"),
    ("boot.line", "**/*.md", r"(?:В|в|и|In) Boot (?!4\.0\b)(\d+\.\d+)\b(?!\.\d)"),      # «в Boot 4.0 убрали» — история
    ("boot.line", "**/*.md", r"(?:^|\. )Boot (\d+\.\d+) (?:этого сам|doesn't do)"),
    ("boot.line", "**/16a-job-without-a-person.md", r"Spring Boot (\d+\.\d+): Calling"),
    ("boot.line", "examples/**/checks.sh", r"Boot (?!4\.0\b)(\d+\.\d+)\b(?!\.\d)"),
    ("boot.line", "examples/**/checks.sh", r"docs\.spring\.io/spring-boot/(\d+\.\d+)/"),
    ("boot", "examples/**/checks.sh", r"Boot (\d+\.\d+\.\d+)\b"),
    ("boot", "examples/prefetch-extras.txt", r"BOM Boot (\d+\.\d+\.\d+)\b"),
    ("boot.line", "tools/site/build.py", r"на Spring Boot (\d+\.\d+) — растёт"),
    ("boot.line", "**/16a-job-without-a-person*", r"docs\.spring\.io/spring-boot/(\d+\.\d+)/"),
    ("java", "examples/**/pom.xml", r"<java\.version>(\d+)<"),
    ("java", ".github/workflows/*.yml", r'java-version: "(\d+)"'),
    ("java", "**/*.md", r"^\| Java \| (\d+) \|"),
    ("java", "data/01-*.md", r"<maven\.compiler\.release>(\d+)<"),        # песочница velo: её pom.xml — в статье
    ("junit", "data/01-*.md", r"<artifactId>junit-bom</artifactId>\s*<version>([^<]+)<"),
    ("assertj", "data/01-*.md", r"<artifactId>assertj-core</artifactId>\s*<version>([^<]+)<"),
    ("maven-resources", "data/01-*.md", r"<artifactId>maven-resources-plugin</artifactId>\s*<version>([^<]+)<"),
    ("maven-compiler", "data/01-*.md", r"<artifactId>maven-compiler-plugin</artifactId>\s*<version>([^<]+)<"),
    ("maven-jar", "data/01-*.md", r"<artifactId>maven-jar-plugin</artifactId>\s*<version>([^<]+)<"),
    ("velo.surefire", "data/01-*.md", r"<artifactId>maven-surefire-plugin</artifactId>\s*<version>([^<]+)<"),
    ("jacoco", "examples/**/pom.xml", r"<artifactId>jacoco-maven-plugin</artifactId>\s*<version>([^<]+)<"),
    ("jacoco", "**/testing/05-*.md", r"<artifactId>jacoco-maven-plugin</artifactId>\s*<version>([^<]+)<"),
    ("jacoco", "**/testing/05-*.md", r"(?:В песочнице — |The sandbox uses )([\d.]+\d)"),
    ("jacoco", "examples/**/checks.sh", r"JACOCO=(?:org\.jacoco:jacoco-maven-plugin:)?([\d.]+\d)"),
    ("mapstruct", "articles/17-*.md", r"<mapstruct\.version>([^<]+)<"),
    ("mapstruct", "examples/prefetch-extras.txt", r"org\.mapstruct:mapstruct(?:-processor)?:(\S+)"),
    ("wiremock", "examples/**/checks.sh", r"WIREMOCK_VERSION=(\S+)"),
    ("wiremock", "examples/prefetch-extras.txt", r"wiremock-standalone:(\S+)"),
    ("junit", "**/*.md", r"docs\.junit\.org/([\d.]+)/"),
    ("junit", "examples/**/checks.sh", r"docs\.junit\.org/([\d.]+)/"),
    ("junit", "examples/prefetch-extras.txt", r"junit-platform-console-standalone:(\S+)"),
    ("junit", "examples/prefetch-extras.txt", r"junit-vintage-engine:(\S+)"),
    ("lombok", "**/*.md", r"даёт Lombok ([\d.]+\d)"),
    ("lombok", "examples/articles/17-*/checks.sh", r'"\$LOMBOK" \'\^([\d.\\]+)\$'),
    ("mapstruct", "examples/articles/17-*/checks.sh", r'"\$MAPSTRUCT" \'\^([\d.\\]+)\$'),
    ("lombok", "examples/prefetch-extras.txt", r"org\.projectlombok:lombok:(\S+)"),
    ("micrometer.line", "**/*.md", r"это Micrometer (\d+\.\d+)"),
    ("micrometer.line", "examples/articles/10-*/checks.sh", r"(?:Micrometer |micrometer-core-)(\d+\\?\.\d+)"),
    ("hibernate", "**/*.md", r"hibernate-orm/tree/([\d.]+)/"),
    ("hibernate.line", "**/*.md", r"docs\.hibernate\.org/orm/(\d+\.\d+)/"),
    ("hibernate.line", "examples/**/checks.sh", r"docs\.hibernate\.org/orm/(\d+\.\d+)/"),
]


def line(version):
    return ".".join(version.split(".")[:2])


def numbers():
    """{имя: номер} из pom.xml в корне и, если он скачан, из spring-boot-dependencies того же Boot."""
    root = ET.parse(ROOT / "pom.xml").getroot()
    props = {p.tag.split("}")[1]: (p.text or "").strip() for p in root.find("m:properties", NS)}
    boot = root.findtext("m:parent/m:version", "", NS).strip()
    out = {"boot": boot, "boot.line": line(boot), "java": props["java.version"], "jacoco": props["jacoco.version"],
           "mapstruct": props["mapstruct.version"], "wiremock": props["wiremock.version"],
           "velo.surefire": props["velo.surefire.version"]}
    bom = pathlib.Path.home() / ".m2/repository" / BOM.format(boot)
    if bom.is_file():
        managed = {p.tag.split("}")[1]: (p.text or "").strip() for p in ET.parse(bom).getroot().find("m:properties", NS)}
        hibernate = managed["hibernate.version"].removesuffix(".Final")
        out |= {k: managed[k + "-plugin.version"] for k in ("maven-resources", "maven-compiler", "maven-jar")}
        out |= {"junit": managed["junit-jupiter.version"], "assertj": managed["assertj.version"],
                "lombok": managed["lombok.version"], "hibernate": hibernate,
                "hibernate.line": line(hibernate), "micrometer.line": line(managed["micrometer.version"])}
    return out


def main(argv):
    write, now = argv == ["write"], numbers()
    wrong, places = 0, set()                    # место — файл и позиция: два правила могут найти одно и то же
    for name, where, pattern in PLACES:
        if name not in now:
            wrong += bool(os.environ.get("CI"))
            print(f"ℹ️  {name}: не сверено — нет spring-boot-dependencies {now['boot']} в ~/.m2 ({where})")
            continue
        found = 0
        for path in sorted(ROOT.glob(where)):
            if SKIP & set(path.relative_to(ROOT).parts) or not path.is_file():
                continue
            text, out, at = path.read_text(encoding="utf-8"), [], 0
            for m in re.finditer(pattern, text, re.M):
                found += 1
                was, want = m.group(1), now[name]
                if "\\" in was:                     # номер внутри выражения проверки: 1\.18\.48
                    want = want.replace(".", "\\.")
                if was != want and (path, m.start(1)) in places:
                    continue
                places.add((path, m.start(1)))
                if was != want:
                    wrong += 1
                    n = text.count("\n", 0, m.start(1)) + 1
                    print(f"{'✏️ ' if write else '❌'} {path.relative_to(ROOT)}:{n}: {name} — {was}, в pom.xml — {want}")
                    out += [text[at:m.start(1)], want]
                    at = m.end(1)
            if write and out:
                path.write_text("".join(out) + text[at:], encoding="utf-8", newline="\n")
        if not found:                       # правило никого не нашло — статью переписали, а строку здесь забыли
            wrong += 1
            print(f"❌ {name}: правило не нашло ни одного места ({where}, /{pattern}/) — поправь PLACES")
    print(f"Мест: {len(places)}, {'поправлено' if write else 'расходится'}: {wrong}. " + ", ".join(f"{k} {v}" for k, v in now.items()))
    return 1 if wrong and not write else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
