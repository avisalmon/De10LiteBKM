"""Build a lesson page (lessons/NN_name/index.html) from its sources in lessons/NN_name/page_src/:

    python scripts/lesson_page/build.py lessons/02_seven_segment

page_src/meta.json   {"id", "title_en", "title_he", "description"}
page_src/body.html   the chapters: <section class="ch" id="..." data-en="..." data-he="..."> ... (hero first)
page_src/lesson.js   window.LESSON = { id, IMG, TOURS, init(C) { ... } }   (C: helpers from base.js)
The style (base.css) and the shared script (base.js: language switch, chapter rail, step-by-step tours on
screenshots, virtual board with 7-segment digits) live next to this file, so every lesson looks and works the same.
The built page is self-contained: open it straight from disk. Check it with: node scripts/page_check.mjs <page>.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def build(folder):
    folder = Path(folder)
    src = folder / "page_src"
    meta = json.loads((src / "meta.json").read_text(encoding="utf-8"))
    n = meta["id"]
    css = (HERE / "base.css").read_text(encoding="utf-8")
    js = (HERE / "base.js").read_text(encoding="utf-8")
    body = (src / "body.html").read_text(encoding="utf-8")
    lesson_js = (src / "lesson.js").read_text(encoding="utf-8")
    page = f"""<!DOCTYPE html>
<html lang="en" data-lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Lesson {n} · {meta['title_en']} · DE10-Lite course</title>
<meta name="description" content="{meta['description']}">
<!-- built by scripts/lesson_page/build.py from page_src/: edit those, then rebuild -->
<style>
{css}</style>
</head>
<body>
<header class="top">
  <div class="wrap">
    <a class="brand" href="../../index.html"><span class="brand-dot" aria-hidden="true"></span>DE10-Lite</a>
    <span class="title"><span lang="en">Lesson {n} · {meta['title_en']}</span><span lang="he">שיעור {n} · {meta['title_he']}</span></span>
    <div class="langs" role="group" aria-label="Language">
      <button type="button" data-set-lang="en" aria-pressed="true">English</button>
      <button type="button" data-set-lang="he" aria-pressed="false">עברית</button>
    </div>
  </div>
  <div class="bar" id="bar"></div>
</header>

<nav aria-label="Chapters"><ol class="rail" id="rail"></ol></nav>

<main>
{body}
</main>

<footer>
  <div class="wrap">
    <span lang="en">DE10-Lite FPGA BKM · the course · lesson {n}.</span><span lang="he">DE10-Lite FPGA BKM · הקורס · שיעור {n}.</span>
    <button type="button" class="reset" id="reset"><span lang="en">Reset this page's progress</span><span lang="he">איפוס ההתקדמות בדף</span></button>
  </div>
</footer>

<script>
{lesson_js}
</script>
<script>
{js}</script>
</body>
</html>
"""
    (folder / "index.html").write_text(page, encoding="utf-8")
    print(f"OK: {folder / 'index.html'} ({len(page) // 1024} KB)")


if __name__ == "__main__":
    for f in sys.argv[1:] or [None]:
        if not f:
            sys.exit(__doc__)
        build(f)
