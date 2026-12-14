#!/usr/bin/env python3
"""Checks the static site before you push. Run: python3 scripts/check_site.py

- every page's tags open and close properly
- no scripts, iframes or resources loaded from other sites (zero-tracking rule)
- internal links and #anchors point at something that exists
- each home page has #download with the same links as scripts/release.sh uploads
"""
import re
import sys
from html.parser import HTMLParser
from pathlib import Path

SITE = Path(__file__).resolve().parent.parent
DOWNLOAD_BASE = "https://github.com/InnovAxons-apps/salaty-site/releases/latest/download/"
PLAY = "https://play.google.com/store/apps/details?id=com.innovaxons.salaty"
HOMES = ["index.html", "ar/index.html", "id/index.html", "ur/index.html", "tr/index.html", "fr/index.html"]
VOID = {"meta", "link", "br", "img", "input", "hr", "source", "wbr"}


class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.stack, self.ids, self.hrefs, self.errors = [], set(), [], []
        self.loads = []  # (tag, url) fetched automatically by the browser

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            if a["id"] in self.ids:
                self.errors.append(f"duplicate id {a['id']}")
            self.ids.add(a["id"])
        if tag == "a" and a.get("href"):
            self.hrefs.append(a["href"])
        if tag in ("script", "iframe", "object", "embed"):
            self.errors.append(f"<{tag}> not allowed")
        if tag in ("img", "source", "audio", "video") and a.get("src"):
            self.loads.append((tag, a["src"]))
        if tag == "link" and a.get("rel") in ("stylesheet", "icon", "preload", "manifest"):
            self.loads.append((tag, a.get("href", "")))
        if tag not in VOID:
            self.stack.append((tag, self.getpos()[0]))

    def handle_endtag(self, tag):
        if tag in VOID:
            return
        if not self.stack or self.stack[-1][0] != tag:
            self.errors.append(f"line {self.getpos()[0]}: unexpected </{tag}>")
            return
        self.stack.pop()


def target_exists(path: str) -> bool:
    p = SITE / path.lstrip("/")
    return p.is_file() or (p / "index.html").is_file()


def main() -> int:
    problems = []
    pages = sorted(SITE.glob("**/*.html"))
    parsed = {}
    for f in pages:
        rel = f.relative_to(SITE).as_posix()
        if rel.startswith(("release/", "node_modules/")):
            continue
        pg = Page()
        pg.feed(f.read_text(encoding="utf-8"))
        pg.close()
        parsed[rel] = pg
        problems += [f"{rel}: {e}" for e in pg.errors]
        if pg.stack:
            problems.append(f"{rel}: unclosed tags {[t for t, _ in pg.stack]}")
        for tag, url in pg.loads:
            if re.match(r"^(https?:)?//", url):
                problems.append(f"{rel}: <{tag}> loads from another site: {url}")

    for rel, pg in parsed.items():
        for href in pg.hrefs:
            if href.startswith("#"):
                if href[1:] not in pg.ids:
                    problems.append(f"{rel}: missing anchor {href}")
            elif href.startswith("/"):
                path, _, frag = href.partition("#")
                if not target_exists(path):
                    problems.append(f"{rel}: broken link {href}")
                elif frag:
                    other = parsed.get((path.lstrip("/") + ("index.html" if path.endswith("/") else "")))
                    if other and frag not in other.ids:
                        problems.append(f"{rel}: missing anchor {href}")

    release_sh = (SITE / "scripts/release.sh").read_text()
    names = re.search(r"^NAMES=\((.*)\)$", release_sh, re.M).group(1)
    expected = {DOWNLOAD_BASE + n for n in re.findall(r'"([^"]+)"', names)} | {DOWNLOAD_BASE + "SHA256SUMS.txt"}
    for rel in HOMES:
        pg = parsed.get(rel)
        if not pg:
            problems.append(f"{rel}: missing page")
            continue
        if "download" not in pg.ids:
            problems.append(f"{rel}: no #download section")
        have = {h for h in pg.hrefs if h.startswith(DOWNLOAD_BASE)}
        if have != expected:
            problems.append(f"{rel}: download links differ: missing {sorted(expected - have)}, extra {sorted(have - expected)}")
        if PLAY not in pg.hrefs:
            problems.append(f"{rel}: no Google Play link")
        other_dl = [h for h in pg.hrefs if "/releases/" in h and "/download/" in h and not h.startswith(DOWNLOAD_BASE)]
        if other_dl:
            problems.append(f"{rel}: download link with another base: {other_dl}")

    if problems:
        print("\n".join(problems))
        print(f"\nFAILED: {len(problems)} problem(s) in {len(parsed)} pages")
        return 1
    print(f"OK: {len(parsed)} pages, {len(HOMES)} home pages with #download ({len(expected)} release files + Google Play)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
