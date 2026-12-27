#!/usr/bin/env python3
"""Builds the offline handbook that ships inside the app (ios/FiliusPad/Help).

Source: the Starlight docs of the filius.app website repository
(filius-project/filius-app-website, src/content/docs/{docs,en/docs,fr/docs}).

    pip install markdown
    python3 ios/scripts/generate_offline_help.py ../filius-app-website

The output is committed, so the app build itself needs no Python. Run the script
again whenever the website docs change.
"""

from __future__ import annotations

import html
import re
import shutil
import sys
from pathlib import Path

import markdown

LANGUAGES = {"de": "docs", "en": "en/docs", "fr": "fr/docs"}
PAGE_ORDER = [
    "index",
    "getting-started",
    "interface",
    "devices",
    "design",
    "simulation",
    "networking",
    "applications",
    "compatibility",
    "troubleshooting",
    "about",
]
UI = {
    "de": {"contents": "Inhalt", "offline": "Offline-Handbuch · Stand der Website filius.app"},
    "en": {"contents": "Contents", "offline": "Offline handbook · from the filius.app website"},
    "fr": {"contents": "Sommaire", "offline": "Manuel hors ligne · d’après le site filius.app"},
}
ASIDE_TITLES = {
    "de": {"note": "Hinweis", "tip": "Tipp", "caution": "Achtung", "danger": "Wichtig"},
    "en": {"note": "Note", "tip": "Tip", "caution": "Caution", "danger": "Important"},
    "fr": {"note": "Remarque", "tip": "Astuce", "caution": "Attention", "danger": "Important"},
}
SITE = "https://filius.app"

CSS = """
:root { color-scheme: light dark; --ink:#17203F; --muted:#596170; --bg:#F3F4F7; --panel:#FFFFFF;
  --line:#C9CDD6; --link:#1D4ED8; --accent:#D90F1B; }
@media (prefers-color-scheme: dark) {
  :root { --ink:#E6E9F2; --muted:#AEB4C0; --bg:#0F1320; --panel:#1C2233; --line:#2A3144; --link:#60A5FA; }
}
* { box-sizing: border-box; }
body { margin:0; font: -apple-system-body; font-family: -apple-system, system-ui, sans-serif;
  background: var(--bg); color: var(--ink); line-height: 1.55; -webkit-text-size-adjust: 100%; }
main { max-width: 760px; margin: 0 auto; padding: 20px 22px 60px; }
nav.toc { max-width: 760px; margin: 0 auto; padding: 12px 22px 0; display:flex; flex-wrap:wrap; gap:6px; }
nav.toc a { font-size: 0.85em; padding: 4px 10px; border-radius: 999px; background: var(--panel);
  border: 1px solid var(--line); color: var(--ink); text-decoration: none; }
nav.toc a.current { background: var(--accent); border-color: var(--accent); color: #fff; }
h1 { font-size: 1.8em; line-height: 1.2; margin: 0.4em 0 0.2em; }
p.lead { color: var(--muted); margin-top: 0; }
h2 { margin-top: 1.8em; padding-top: 0.4em; border-top: 1px solid var(--line); }
h3 { margin-top: 1.4em; }
a { color: var(--link); }
code { font-family: ui-monospace, Menlo, monospace; font-size: 0.9em; background: var(--panel);
  border: 1px solid var(--line); border-radius: 5px; padding: 0 4px; }
pre { background: var(--panel); border: 1px solid var(--line); border-radius: 10px; padding: 12px; overflow-x: auto; }
pre code { border: 0; padding: 0; }
img { max-width: 100%; height: auto; border-radius: 10px; }
img.doc-device { float: right; width: 56px; margin: 0 0 8px 12px; border-radius: 8px;
  background: #fff; padding: 4px; }
img.doc-shot, p > img:only-child { display:block; margin: 12px auto; border: 1px solid var(--line); }
table { border-collapse: collapse; width: 100%; font-size: 0.92em; display:block; overflow-x:auto; }
th, td { border: 1px solid var(--line); padding: 6px 8px; text-align: left; vertical-align: top; }
th { background: var(--panel); }
aside { border-left: 4px solid var(--link); background: var(--panel); border-radius: 8px;
  padding: 8px 14px; margin: 16px 0; }
aside.tip { border-color: #15803D; } aside.caution { border-color: #C2410C; } aside.danger { border-color: var(--accent); }
aside > strong:first-child { display:block; margin-bottom: 2px; }
footer { color: var(--muted); font-size: 0.8em; margin-top: 40px; border-top: 1px solid var(--line); padding-top: 10px; }
h2:target, h3:target { animation: flash 1.6s ease-out; }
@keyframes flash { from { background: rgba(217,15,27,0.18); } to { background: transparent; } }
"""


def split_front_matter(text: str) -> tuple[dict[str, str], str]:
    meta: dict[str, str] = {}
    if text.startswith("---"):
        _, front, body = text.split("---", 2)
        for line in front.splitlines():
            match = re.match(r"^(title|description):\s*(.*)$", line)
            if match:
                meta[match.group(1)] = match.group(2).strip().strip('"').strip("'")
        return meta, body
    return meta, text


def convert_asides(body: str, lang: str) -> str:
    def replace(match: re.Match[str]) -> str:
        kind = match.group(1)
        title = match.group(2) or ASIDE_TITLES[lang].get(kind, kind.title())
        inner = markdown.markdown(match.group(3).strip(), extensions=["tables", "fenced_code"])
        return (
            f'\n<aside class="{kind}" markdown="0"><strong>{html.escape(title)}</strong>'
            f"{inner}</aside>\n"
        )

    return re.sub(
        r"^:::(\w+)(?:\[([^\]]*)\])?\s*\n(.*?)\n:::\s*$",
        replace,
        body,
        flags=re.S | re.M,
    )


def rewrite_links(body: str, lang: str) -> str:
    lang_prefix = "" if lang == "de" else f"/{lang}"

    def link(match: re.Match[str]) -> str:
        target = match.group(1)
        anchor = ""
        if "#" in target:
            target, anchor = target.split("#", 1)
            anchor = "#" + anchor
        page = re.fullmatch(r"\.{1,2}/([\w-]+)/?", target)
        if page:
            return f"]({page.group(1)}.html{anchor})"
        if target in ("./", "../", ""):
            return f"](index.html{anchor})" if target else match.group(0)
        if re.fullmatch(rf"{lang_prefix}/quickstart/?", target):
            return f"](getting-started.html{anchor})"
        if target.startswith("/"):
            return f"]({SITE}{target}{anchor})"
        return match.group(0)

    return re.sub(r"\]\(([^)\s]+)\)", link, body)


def rewrite_images(body: str, used_assets: set[str]) -> str:
    def image(match: re.Match[str]) -> str:
        path = match.group(2)
        used_assets.add(path)
        return f"{match.group(1)}../assets/{path}"

    body = re.sub(r'(src=")/docs-assets/([^"]+)', image, body)
    return re.sub(r"(\]\()/docs-assets/([^)\s]+)", image, body)


def anchor_device_headings(rendered: str) -> str:
    """Gives each device heading a stable id (device-pc, device-cable, ...).

    Headings differ per language; the app links to these ids instead.
    """

    return re.sub(
        r'<h2(?: id="[^"]*")?>(.*?)</h2>(\s*(?:<p>)?<img class="doc-device" src="\.\./assets/devices/([\w-]+)\.png")',
        lambda m: f'<h2 id="device-{m.group(3)}">{m.group(1)}</h2>{m.group(2)}',
        rendered,
    )


def page_html(lang: str, slug: str, meta: dict[str, str], content: str, toc: list[tuple[str, str]]) -> str:
    links = "".join(
        f'<a href="{s}.html"{" class=current" if s == slug else ""}>{html.escape(t)}</a>' for s, t in toc
    )
    description = meta.get("description", "")
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(meta.get("title", slug))}</title>
<link rel="stylesheet" href="../style.css">
</head>
<body>
<nav class="toc" aria-label="{UI[lang]["contents"]}">{links}</nav>
<main>
<h1>{html.escape(meta.get("title", slug))}</h1>
{f'<p class="lead">{html.escape(description)}</p>' if description else ""}
{content}
<footer>{UI[lang]["offline"]}</footer>
</main>
</body>
</html>
"""


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    website = Path(sys.argv[1]).resolve()
    docs_root = website / "src/content/docs"
    assets_root = website / "public/docs-assets"
    output = Path(__file__).resolve().parents[1] / "FiliusPad/Help"
    if output.exists():
        shutil.rmtree(output)
    output.mkdir(parents=True)
    (output / "style.css").write_text(CSS.strip() + "\n", encoding="utf-8")

    used_assets: set[str] = set()
    for lang, folder in LANGUAGES.items():
        sources = {p.stem: p for p in (docs_root / folder).glob("*.md")}
        slugs = [s for s in PAGE_ORDER if s in sources] + sorted(set(sources) - set(PAGE_ORDER))
        parsed = {s: split_front_matter(sources[s].read_text(encoding="utf-8")) for s in slugs}
        toc = [(s, parsed[s][0].get("title", s)) for s in slugs]
        (output / lang).mkdir()
        for slug in slugs:
            meta, body = parsed[slug]
            body = convert_asides(body, lang)
            body = rewrite_links(body, lang)
            body = rewrite_images(body, used_assets)
            rendered = markdown.markdown(
                body,
                extensions=["tables", "fenced_code", "toc", "md_in_html", "sane_lists"],
                extension_configs={"toc": {"permalink": False}},
            )
            rendered = anchor_device_headings(rendered)
            (output / lang / f"{slug}.html").write_text(
                page_html(lang, slug, meta, rendered, toc), encoding="utf-8"
            )

    for asset in sorted(used_assets):
        source = assets_root / asset
        if not source.exists():
            print(f"warning: missing asset {asset}", file=sys.stderr)
            continue
        target = output / "assets" / asset
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)

    print(f"Wrote {output} ({len(used_assets)} images)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
