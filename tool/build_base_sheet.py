#!/usr/bin/env python3
"""Makes the printable base setup sheet (lychnion#152) from the help texts.

    python3 -I tool/build_base_sheet.py [--check-only]

Reads help/<lang>/10-base-sheet.md, the same text the app shows, and
writes assets/help/base-sheet-<lang>.pdf: one A4 page, black on white. Run it
again after changing the text, then look at the pages.

The page is a small HTML file printed by Google Chrome or Chromium without a
window, so nothing has to be installed. Set CHROME to its path if it is not
found. The fonts are the app's own (BIZ UDPGothic, SIL OFL 1.1, free to
embed). The last section of the text is the part to fill in by hand; it is
drawn as boxes at the top. The first section is the introduction, without
its heading.

Stops when a sheet is not exactly one page, or when a character came from
another font (system fonts may not be free to embed). Each PDF ends with a comment
holding a hash of its text and of this script, so test/base_sheet_test.dart
can tell when a PDF is out of date. --check-only compares these hashes and
writes nothing.
"""
import hashlib
import html
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tool"))
sys.dont_write_bytecode = True
from build_help import read_topic  # noqa: E402

NAME = "10-base-sheet.md"
MARK = b"%lychnion-sheet-source "

# Print sizes: read at arm's length, also from a black-and-white printer.
CSS = """
@font-face { font-family: Sheet; font-weight: 400; src: url("%(regular)s"); }
@font-face { font-family: Sheet; font-weight: 700; src: url("%(bold)s"); }
@page { size: A4; margin: 0; }
* { box-sizing: border-box; margin: 0; padding: 0; }
body { width: 210mm; padding: 8mm 11mm 6mm; color: #000; background: #fff;
       font: 400 %(size)s/%(leading)s Sheet; line-break: strict; }
h1 { font-size: 19pt; line-height: 1.2; margin-bottom: 1.2mm; }
h2 { font-size: 12.5pt; line-height: 1.25; margin: 1.8mm 0 .6mm;
     padding-top: 1mm; border-top: .6mm solid #000; }
ol, ul { padding-left: 6mm; }
li { margin-bottom: .4mm; }
li::marker { font-weight: 700; }
b { font-weight: 700; }
b, span { white-space: nowrap; }
.fill { border: .6mm solid #000; padding: 1.2mm 2mm; margin-top: 1.5mm; }
.fill h2 { border: 0; margin: 0 0 1mm; padding: 0; }
.boxes { display: flex; gap: 3mm; margin-bottom: 1.2mm; }
.boxes div { flex: 1; height: 14mm; border: .3mm solid #000; padding: .8mm 1.5mm;
             font-size: 9.5pt; line-height: 1.2; }
"""
SIZES = {"ja": ("10.4pt", "1.4"), "en": ("10.3pt", "1.32")}


def source_hash(src):
    return hashlib.sha256(src.read_bytes() + b"\0" + Path(__file__).read_bytes()).hexdigest()


# The menu button. Drawn, since the sheet's font has no such character and
# Chrome would embed a system font instead.
DOTS = ('<svg width=".5em" height="1em" viewBox="0 0 8 16" role="img" aria-label="menu" style="vertical-align:-.15em">'
        '<circle cx="4" cy="3" r="1.6"/><circle cx="4" cy="8" r="1.6"/><circle cx="4" cy="13" r="1.6"/></svg>')


def inline(text):
    """Escaped text, with the app's button names in bold."""
    text = re.sub(r"(「[^」]+」|&quot;.+?&quot;)", r"<b>\1</b>", html.escape(text))
    return text.replace("⋮", DOTS).replace("Wi-Fi", "<span>Wi-Fi</span>")


def blocks(text):
    """[(tag, items)]: numbered and bulleted lists, and paragraphs."""
    out = []
    for line in filter(None, map(str.strip, text.splitlines())):
        m = re.match(r"(\d+\.|-) (.*)", line)
        tag = "p" if not m else "ul" if m[1] == "-" else "ol"
        if tag == "p" or not out or out[-1][0] != tag:
            out.append((tag, []))
        out[-1][1].append(m[2] if m else line)
    return out


def body(text):
    return "".join(
        f"<p>{inline(items[0])}</p>" if tag == "p"
        else f"<{tag}>" + "".join(f"<li>{inline(i)}</li>" for i in items) + f"</{tag}>"
        for tag, items in blocks(text))


def page(lang, src):
    title, sections = read_topic(src)
    (_, intro), *steps, (fill_title, fill) = sections
    boxes = "".join(f"<div>{inline(i)}</div>" for tag, items in blocks(fill) if tag == "ul" for i in items)
    notes = "".join(f"<p>{inline(items[0])}</p>" for tag, items in blocks(fill) if tag == "p")
    size, leading = SIZES[lang]
    fonts = ROOT / "assets/fonts"
    css = CSS % {
        "regular": (fonts / "BIZUDPGothic-Regular.ttf").as_uri(),
        "bold": (fonts / "BIZUDPGothic-Bold.ttf").as_uri(),
        "size": size, "leading": leading,
    }
    return (
        f'<!doctype html><html lang="{lang}"><meta charset="utf-8">'
        f"<title>{html.escape(title)}</title><style>{css}</style><body>"
        f"<h1>{html.escape(title)}</h1>{body(intro)}"
        f'<div class="fill"><h2>{html.escape(fill_title)}</h2><div class="boxes">{boxes}</div>{notes}</div>'
        + "".join(f"<h2>{html.escape(h)}</h2>{body(t)}" for h, t in steps)
        + "</body></html>")


def chrome():
    names = ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser")
    for c in (os.environ.get("CHROME"),
              "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
              *map(shutil.which, names)):
        if c and Path(c).is_file():
            return c
    sys.exit("Google Chrome or Chromium not found: set CHROME to its path")


def build(lang, src, out):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page_file, pdf = Path(tmp, "sheet.html"), Path(tmp, "sheet.pdf")
        page_file.write_text(page(lang, src), encoding="utf-8")
        try:
            run = subprocess.run(
                [chrome(), "--headless", "--disable-gpu", f"--user-data-dir={tmp}/profile",
                 "--no-first-run", "--no-pdf-header-footer", f"--print-to-pdf={pdf}", page_file.as_uri()],
                capture_output=True, text=True, timeout=120)
        except subprocess.TimeoutExpired:
            sys.exit(f"{lang}: Chrome did not finish in 2 minutes")
        if run.returncode or not pdf.exists():
            sys.exit(f"{lang}: Chrome wrote no PDF (exit {run.returncode}):\n{run.stderr[-2000:]}")
        data = pdf.read_bytes()
    pages = len(re.findall(rb"/Type\s*/Page\b", data))
    if pages != 1:
        sys.exit(f"{lang}: {pages} pages, must be one: shorten the text or change SIZES")
    other = {f.decode() for f in re.findall(rb"/FontName\s*/([^\s/<>]+)", data) if b"BIZUDPGothic" not in f}
    if other:
        sys.exit(f"{lang}: also embeds {', '.join(sorted(other))}: a character is missing in the sheet's font")
    out.write_bytes(data.rstrip() + b"\n" + MARK + source_hash(src).encode() + b"\n")
    print(f"wrote {out.relative_to(ROOT)}: {len(data) // 1024} KB")


def main(check_only):
    for lang in SIZES:
        src = ROOT / "help" / lang / NAME
        out = ROOT / "assets/help" / f"base-sheet-{lang}.pdf"
        if not check_only:
            build(lang, src, out)
        elif not out.exists() or MARK + source_hash(src).encode() not in out.read_bytes():
            sys.exit(f"{out.relative_to(ROOT)} is out of date: run tool/build_base_sheet.py")


if __name__ == "__main__":
    main("--check-only" in sys.argv[1:])
