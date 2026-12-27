#!/usr/bin/env python
"""The course's progress file and lesson helpers (stage 2 lessons in lessons/NN_name/). Standard library only.

  python scripts/lesson.py status                 where the student is: current lesson, checks passed
  python scripts/lesson.py open  <N> [slide]      show lesson N's slides in VS Code (or the browser), at a slide
  python scripts/lesson.py open  <N> [chapter] [--lang he|en]
                                                  a web lesson (lesson.json "page": "web"): its page in the browser,
                                                  at a chapter, in the student's language (remembered)
  python scripts/lesson.py start <N>              copy the lesson's work files to my_designs/lessons/NN_name/
  python scripts/lesson.py check <N> <name>       record that check <name> passed (only after you verified it)
  python scripts/lesson.py done  <N>              all checks passed -> mark the lesson done
  python scripts/lesson.py ask   <N> <concept> <got|partial|not> "<question>" "<their answer, in short>"
                                                  record an understanding question you asked and how it went
  python scripts/lesson.py note  <N> "<what you noticed>"
                                                  record an observation about the student (hard, easy, liked, style)

Progress lives in my_designs/lessons/progress.json (git-ignored, the student's own); the same questions and notes are
also written, readable, to my_designs/lessons/learning_log.md. Each lesson's checks and concepts are listed in
lessons/NN_name/lesson.json; its coaching script is lessons/NN_name/coach.md. status shows, for every concept, the
latest verdict, and lists what is still weak or never asked: re-ask those later, in other words.
"""

import datetime
import json
import os
import shutil
import sys
import time
import webbrowser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LESSONS = ROOT / "lessons"
WORK = ROOT / "my_designs" / "lessons"
PROGRESS = WORK / "progress.json"
LOG = WORK / "learning_log.md"
VERDICTS = ("got", "partial", "not")
# Never copied to the student: build output and generated project files (the coach regenerates those)
SKIP = {"db", "incremental_db", "output_files", "logs", "work", "transcript", "greybox_tmp"}


def lesson(n):
    for d in sorted(LESSONS.glob(f"{int(n):02d}_*")):
        if (d / "lesson.json").exists():
            meta = json.loads((d / "lesson.json").read_text(encoding="utf-8"))
            meta["dir"] = d
            return meta
    sys.exit(f"FAIL: no lesson {n} in {LESSONS}")


def load():
    if PROGRESS.exists():
        return json.loads(PROGRESS.read_text(encoding="utf-8"))
    return {"current": 0, "lessons": {}}


def save(progress):
    WORK.mkdir(parents=True, exist_ok=True)
    PROGRESS.write_text(json.dumps(progress, indent=2) + "\n", encoding="utf-8")


def entry(progress, n):
    return progress["lessons"].setdefault(str(int(n)), {"started": None, "checks": [], "done": None})


def today():
    return datetime.date.today().isoformat()


def latest_verdicts(progress, n):
    """concept -> the latest answer recorded for it in lesson n."""
    out = {}
    for a in progress.get("understanding", []):
        if a["lesson"] == int(n):
            out[a["concept"]] = a
    return out


def cmd_status():
    progress = load()
    print(f"Current lesson: {progress['current']}" + (f"   (language: {progress['lang']})" if progress.get("lang") else ""))
    for n, e in sorted(progress["lessons"].items(), key=lambda kv: int(kv[0])):
        meta = lesson(n)
        passed = [c for c in e["checks"] if c in meta["checks"]]
        state = f"done {e['done']}" if e["done"] else f"checks {len(passed)}/{len(meta['checks'])}"
        print(f"  {int(n):2d} {meta['title']}: {state}")
        if not e["done"]:
            for name in meta["checks"]:
                print(f"       [{'x' if name in e['checks'] else ' '}] {name}")
        seen = latest_verdicts(progress, n)
        concepts = list(meta.get("concepts", {})) + [c for c in seen if c not in meta.get("concepts", {})]
        if concepts:
            mark = {"got": "ok ", "partial": "~  ", "not": "NO "}
            print("       understanding:")
            for c in concepts:
                a = seen.get(c)
                print(f"         {mark[a['verdict']] if a else '?  '} {c}" + (f"  ({a['date']})" if a else "  (not asked yet)"))
    weak = []
    for n in progress["lessons"]:
        for c, a in latest_verdicts(progress, n).items():
            if a["verdict"] != "got":
                weak.append(f"lesson {int(n)}: {c} ({a['verdict']}: {a['answer']})")
    if weak:
        print("Still weak (re-ask later, in other words):")
        for w in weak:
            print(f"  - {w}")
    notes = progress.get("notes", [])[-5:]
    if notes:
        print("Recent notes:")
        for x in notes:
            print(f"  - {x['date']} lesson {x['lesson']}: {x['text']}")
    return 0


def open_in_browser(meta, page, anchor, lang):
    # Windows drops '#anchor' and '?query' from a file URL it opens, so open a one-line redirect page instead
    jump = WORK / "open.html"
    target = "../../" + page + (f"?lang={lang}" if lang else "") + (f"#{anchor}" if anchor else "")
    jump.write_text(f'<!doctype html><meta charset="utf-8"><title>Opening lesson {meta["id"]}</title>'
                    f'<script>location.replace("{target}")</script><a href="{target}">Open the lesson</a>\n',
                    encoding="utf-8")
    webbrowser.open(jump.as_uri())
    print(f"OK: opened lesson {meta['id']} in the browser ({page}{'#' + anchor if anchor else ''}"
          f"{', ' + lang if lang else ''})")
    return 0


def cmd_open_web(meta, page, args):
    """A lesson page (lesson.json "page": "web", since 2026-12-18): one scrolling page in the browser, in chapters.
    open N [chapter] [--lang he|en]; the language is remembered in progress.json for the next open."""
    lang = None
    if "--lang" in args:
        i = args.index("--lang")
        lang = args[i + 1] if i + 1 < len(args) else None
        args = args[:i] + args[i + 2:]
        if lang not in ("en", "he"):
            sys.exit("FAIL: --lang en or --lang he")
    chapter = args[0] if args else None
    chapters = meta.get("chapters", [])
    if chapter and chapter.isdigit() and chapters:
        chapter = chapters[min(int(chapter), len(chapters) - 1)]
    if chapter and chapters and chapter not in chapters:
        sys.exit(f"FAIL: lesson {meta['id']} has no chapter '{chapter}' (it has: {', '.join(chapters)})")
    progress = load()
    if lang:
        progress["lang"] = lang
        save(progress)
    return open_in_browser(meta, page, chapter, lang or progress.get("lang"))


def cmd_open(n, slide=None, *flags):
    """In a VS Code tab when the course extension runs (tools/vscode-course: it watches show.json and answers in
    slides.json), else in the browser. --browser skips VS Code. A web lesson page always opens in the browser."""
    meta = lesson(n)
    page = (meta["dir"] / "index.html").relative_to(ROOT).as_posix()
    WORK.mkdir(parents=True, exist_ok=True)
    if meta.get("page") == "web":
        return cmd_open_web(meta, page, [a for a in (slide, *flags) if a])
    if slide == "--browser":
        slide, flags = None, ("--browser",)
    if "--browser" not in flags:
        answer = WORK / "slides.json"
        before = answer.stat().st_mtime if answer.exists() else 0
        (WORK / "show.json").write_text(json.dumps({"lesson": meta["id"], "slide": int(slide) if slide else None,
                                                    "at": datetime.datetime.now().isoformat()}) + "\n", encoding="utf-8")
        for _ in range(20):  # the extension answers within a second
            time.sleep(0.25)
            if answer.exists() and answer.stat().st_mtime > before:
                print(f"OK: lesson {meta['id']} is showing in VS Code{f' at slide {slide}' if slide else ''}")
                return 0
        print("(no VS Code tab answered: opening the browser instead; scripts/course_extension.py install fixes that)")
    return open_in_browser(meta, page, str(int(slide)) if slide else None, None)


def cmd_start(n):
    meta = lesson(n)
    dest = WORK / meta["slug"]
    for rel in meta.get("work", []):
        src = meta["dir"] / rel
        out = dest / rel
        if out.exists():
            print(f"kept: {out.relative_to(ROOT)} already exists (the student's work is never overwritten)")
            continue
        if src.is_dir():
            shutil.copytree(src, out, ignore=shutil.ignore_patterns(*SKIP))
        else:
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, out)
        print(f"copied: {out.relative_to(ROOT)}")
    progress = load()
    progress["current"] = meta["id"]
    e = entry(progress, n)
    e["started"] = e["started"] or today()
    save(progress)
    print(f"OK: lesson {meta['id']} started, work folder {dest.relative_to(ROOT)}")
    return 0


def cmd_check(n, name):
    meta = lesson(n)
    if name not in meta["checks"]:
        sys.exit(f"FAIL: lesson {meta['id']} has no check '{name}' (it has: {', '.join(meta['checks'])})")
    progress = load()
    e = entry(progress, n)
    if name not in e["checks"]:
        e["checks"].append(name)
    save(progress)
    left = [c for c in meta["checks"] if c not in e["checks"]]
    print(f"OK: {name} passed. " + (f"Left: {', '.join(left)}" if left else "All checks passed: run done."))
    return 0


def cmd_done(n):
    meta = lesson(n)
    progress = load()
    e = entry(progress, n)
    left = [c for c in meta["checks"] if c not in e["checks"]]
    if left:
        print(f"FAIL: not yet, still to pass: {', '.join(left)}")
        return 1
    e["done"] = e["done"] or today()
    progress["current"] = max(progress["current"], meta["id"] + 1)
    save(progress)
    print(f"OK: lesson {meta['id']} done")
    return 0


def log_line(text):
    WORK.mkdir(parents=True, exist_ok=True)
    if not LOG.exists():
        LOG.write_text("# My learning log\n\nWritten by the course's chat as you learn: the questions it asked you, how your\n"
                       "answers went, and what it noticed. Yours alone (git-ignored).\n\n", encoding="utf-8")
    with LOG.open("a", encoding="utf-8") as f:
        f.write(text + "\n")


def cmd_ask(n, concept, verdict, question, answer=""):
    """One understanding question: which concept, how it went (got / partial / not), what was asked, what they said."""
    meta = lesson(n)
    if verdict not in VERDICTS:
        sys.exit(f"FAIL: verdict must be one of {', '.join(VERDICTS)}")
    known = meta.get("concepts", {})
    if known and concept not in known:
        print(f"(note: '{concept}' is not one of lesson {meta['id']}'s concepts: {', '.join(known)}; recorded anyway)")
    progress = load()
    entry(progress, n)  # the lesson shows in status even before start
    progress.setdefault("understanding", []).append({"lesson": meta["id"], "concept": concept, "verdict": verdict,
                                                     "question": question, "answer": answer, "date": today()})
    save(progress)
    icon = {"got": "✅", "partial": "🟡", "not": "❌"}[verdict]
    log_line(f"- {today()} · lesson {meta['id']} · **{concept}** {icon} Q: {question}" + (f" · A: {answer}" if answer else ""))
    print(f"OK: recorded {concept}: {verdict}")
    return 0


def cmd_note(n, text):
    meta = lesson(n)
    progress = load()
    progress.setdefault("notes", []).append({"lesson": meta["id"], "text": text, "date": today()})
    save(progress)
    log_line(f"- {today()} · lesson {meta['id']} · note: {text}")
    print("OK: noted")
    return 0


def main(argv):
    commands = {"status": cmd_status, "open": cmd_open, "start": cmd_start, "check": cmd_check, "done": cmd_done,
                "ask": cmd_ask, "note": cmd_note}
    if not argv or argv[0] not in commands:
        print(__doc__)
        return 2
    try:
        return commands[argv[0]](*argv[1:])
    except TypeError:
        print(__doc__)
        return 2


if __name__ == "__main__":
    os.chdir(ROOT)
    sys.exit(main(sys.argv[1:]))
