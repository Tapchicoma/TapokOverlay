#!/usr/bin/env bash
#
# devmanual.sh — read the locally installed Gentoo Development Guide as text.
#
# Pages are named by their path below html/, sections by their HTML anchor, so
# https://devmanual.gentoo.org/general-concepts/slotting/index.html#sub-slots
# is `general-concepts/slotting#sub-slots`. references/devmanual.md maps tasks
# to pages.
#
# Usage: devmanual.sh --check            print the html directory if installed
#        devmanual.sh PAGE[#SECTION]...  print pages, or just those sections
#        devmanual.sh --toc [PAGE]       list pages, or one page's sections
#        devmanual.sh --search REGEX     matching lines as page#section: text
#
# DEVMANUAL_DIR overrides the autodetected html directory.
# Exit status: 0 ok, 1 no such page/section/match, 2 usage,
#              3 app-doc/devmanual is not installed (ask the user to install it).

set -uo pipefail

usage() { sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; }
case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  '') usage >&2; exit 2 ;;
esac

# ${PF} is part of the path, so it changes with every devmanual snapshot.
html=${DEVMANUAL_DIR:-$(printf '%s\n' "${EPREFIX:-}"/usr/share/doc/devmanual-*/html | sort -V | tail -n1)}
if [ ! -f "$html/index.html" ]; then
  cat >&2 <<'MSG'
devmanual.sh: app-doc/devmanual is not installed.
Ask the user to install it (needs root, do not run it yourself):
    emerge --ask --noreplace app-doc/devmanual
If they decline, read the same page online:
    https://devmanual.gentoo.org/<page>/index.html#<section>
MSG
  exit 3
fi
[ "$1" = --check ] && { printf '%s\n' "$html"; exit 0; }

exec python3 -I - "$html" "$@" <<'PY'
import re
import signal
import sys
from html.parser import HTMLParser
from pathlib import Path

signal.signal(signal.SIGPIPE, signal.SIG_DFL)  # allow `| head`
root = Path(sys.argv[1])
args = sys.argv[2:]


def fail(msg, code=1):
    print(f"devmanual.sh: {msg}", file=sys.stderr)
    sys.exit(code)


class Page(HTMLParser):
    """Flatten <main> into sections: [level, anchor, title, text]."""

    def __init__(self, name):
        super().__init__()
        self.sections = [[0, "", "", ""]]
        self.in_main = self.in_pre = self.in_cell = False
        self.heading = None
        self.feed((root / name / "index.html").read_text(encoding="utf-8"))
        for s in self.sections:
            s[2] = " ".join(s[2].split())
            s[3] = re.sub(r"\n[ \n]*\n", "\n\n", s[3]).strip("\n")

    def out(self, text):
        self.sections[-1][3] += text

    def handle_starttag(self, tag, attrs):
        if tag == "main":
            self.in_main = True
        if not self.in_main:
            return
        if re.fullmatch("h[1-6]", tag):
            self.heading = tag
            self.sections.append([int(tag[1]), dict(attrs).get("id", ""), "", ""])
        elif tag == "pre":
            self.in_pre = True
            self.out("\n\n```\n")
        elif tag in ("td", "th"):
            self.in_cell = True
            self.out("| ")
        elif self.in_cell:
            return
        elif tag == "li":
            self.out("\n- ")
        elif tag in ("p", "table", "ul", "ol", "dl", "dt"):
            self.out("\n\n")
        elif tag in ("br", "dd"):
            self.out("\n")

    def handle_endtag(self, tag):
        if tag == "main":
            self.in_main = False
        elif tag == self.heading:
            self.heading = None
        elif tag == "pre" and self.in_pre:
            self.in_pre = False
            self.out("\n```\n\n")
        elif tag in ("td", "th"):
            self.in_cell = False
            self.out(" ")
        elif tag == "tr" and self.in_main:
            self.out("|\n")
        elif tag in ("p", "table", "ul", "ol", "dl") and self.in_main and not self.in_cell:
            self.out("\n\n")

    def handle_data(self, data):
        if not self.in_main:
            return
        if self.heading:
            self.sections[-1][2] += data
            return
        if not self.in_pre:
            data = re.sub(r"\s+", " ", data)
            if self.sections[-1][3][-1:] in ("", "\n", " "):
                data = data.lstrip()
        self.out(data)


def load(name):
    if not (root / name / "index.html").is_file():
        fail(f"no page '{name}'; list them with --toc")
    return Page(name)


def pages():
    names = (p.parent.relative_to(root).as_posix() for p in root.rglob("index.html"))
    return sorted(n for n in names if n != ".")


def toc(page):
    return "\n".join(f"{'  ' * (lvl - 2)}#{anchor}  {title}"
                     for lvl, anchor, title, _ in page.sections if anchor)


def show(ref):
    name, _, anchor = ref.partition("#")
    name = name.removesuffix("index.html").strip("/")
    page = load(name)
    chosen = page.sections
    if anchor:
        start = next((i for i, s in enumerate(chosen) if s[1] == anchor), None)
        if start is None:
            fail(f"no section '#{anchor}' in {name}; it has:\n{toc(page)}")
        end = next((i for i in range(start + 1, len(chosen))
                    if chosen[i][0] <= chosen[start][0]), len(chosen))
        chosen = chosen[start:end]
    print(f"<!-- devmanual: {ref} -->")
    for level, _, title, text in chosen:
        if title:
            print(f"\n{'#' * level} {title}")
        if text:
            print(f"\n{text}")
    print()


if args[0] == "--toc":
    if len(args) > 2:
        fail("--toc takes at most one page", 2)
    print(toc(load(args[1].strip("/"))) if len(args) == 2 else "\n".join(pages()))
elif args[0] == "--search":
    if len(args) != 2:
        fail("--search takes exactly one regex", 2)
    try:
        rx = re.compile(args[1], re.I)
    except re.error as e:
        fail(f"bad regex: {e}", 2)
    hits = 0
    for name in pages():
        for _, anchor, title, text in Page(name).sections:
            for line in [title, *text.splitlines()]:
                m = rx.search(line)
                if m:
                    hits += 1
                    a = max(0, m.start() - 70)
                    where = f"{name}#{anchor}" if anchor else name
                    print(f"{where}: {line[a:m.end() + 70].strip()}")
    if not hits:
        fail(f"nothing matches '{args[1]}'")
elif args[0].startswith("-"):
    fail(f"unknown option '{args[0]}'", 2)
else:
    for ref in args:
        show(ref)
PY
