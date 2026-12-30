"""Write a project's tabbed documentation page (projects/<name>/index.html) from its RTL and its doc/ folder.

  python scripts/project_doc.py projects/<name>            write index.html
  python scripts/project_doc.py projects/<name> --check    fail when index.html is not what the sources give now

One page, five kinds of tab:
  Overview        doc/overview.html (what it is and does)
  Block diagram   doc/diagram.json (the top level; a box with "go" opens that block), then doc/connectivity.html
  Blocks          one view per block in doc/project.json: its module header, parameters and ports READ FROM THE RTL,
                  the next level down (doc/blocks/<id>.json, a diagram), its spec (doc/blocks/<id>.html), the RTL
  Resources       doc/resources.html: what the last build uses (logic elements, registers, memory bits and M9K
                  blocks, multipliers, PLLs, pins) and every clock with its frequency, Fmax and slack. Written by
                  python scripts/de10.py report projects/<name> --html  into logs/resources.html: this script copies
                  it into doc/ when it is there (so run the report after each build, then this script), and
                  doc/resources_notes.html, when present, follows it (what runs on each clock, what the big users are)
  the project's   every doc/extra/NN_name.html, in order; its first line is  <!-- tab: Title -->

doc/project.json:
  {"title": "...", "lead": "...", "badges": ["...", "ok:Runs on the board"],
   "blocks": [{"id": "sine", "module": "sine_gen", "file": "../../lib/rtl/sine_gen.sv", "kind": "ip",
               "summary": "one line", "diagram": "diagram.json"}]}
  kind: "blk" the project's own module, "ip" a library module. file: from the project folder.
  diagram: optional, the block's next-level diagram when it is not doc/blocks/<id>.json (the top: "diagram.json").

A diagram (doc/diagram.json, doc/blocks/<id>.json):
  {"w": 960, "h": 300, "label": "one sentence for screen readers",
   "boxes": [{"x": 10, "y": 30, "w": 150, "h": 56, "t": "title", "s": "small line", "k": "blk|ip|pin", "go": "sine"}],
   "wires": [{"d": "M160,58 H200", "t": "label", "x": 163, "y": 52, "dash": false, "noarrow": false}],
   "notes": [{"x": 12, "y": 18, "t": "text"}]}
The fragments are plain HTML; they may use the classes of projects/project.css.
"""
import argparse
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GITHUB = "https://github.com/avisalmon/De10LiteBKM"
MARK = '<meta name="bkm-doc" content="tabs">'
esc = html.escape


def read(path):
    return path.read_text(encoding="utf-8").replace("\r\n", "\n")


def parse_module(text, name):
    """The header of module `name`: (header text, parameters, ports). A port is (direction, type, width, name,
    comment); a parameter is (name, value, comment)."""
    m = re.search(r"^[ \t]*module\s+" + re.escape(name) + r"\b", text, re.M)
    if not m:
        sys.exit(f"FAIL: module {name} not found")
    end = text.index(");", m.start())
    # a parameter list ends with ")(" : the port list's own ");" is the one after it
    head = text[m.start():end + 2]
    if re.search(r"#\s*\(", head) and not re.search(r"\)\s*\(", head):
        end = text.index(");", end + 2)
        head = text[m.start():end + 2]
    params, ports = [], []
    for line in head.split("\n"):
        code, _, note = line.partition("//")
        code, note = code.strip().rstrip(",").strip(), note.strip()
        p = re.match(r"parameter\s+(?:\w+\s+)*?(\w+)\s*=\s*(.+)$", code)
        if p:
            params.append((p.group(1), p.group(2).strip(), note))
            continue
        p = re.match(r"(input|output|inout)\b(.*)$", code)
        if not p:
            continue
        rest = p.group(2)
        kind = " ".join(w for w in ("reg", "signed") if re.search(r"\b" + w + r"\b", rest))
        width = re.search(r"\[[^\]]+\]", rest)
        rest = re.sub(r"\[[^\]]+\]|\b(reg|wire|logic|signed)\b", " ", rest)
        for one in rest.split(","):
            one = one.split("=")[0].strip()
            if one:
                ports.append((p.group(1), kind, width.group(0) if width else "", one, note))
    return head.replace("\t", "    "), params, ports


def diagram(spec, ids):
    """Inline SVG from a diagram description."""
    w, h = spec["w"], spec["h"]
    out = [f'<div class="diagram"><svg viewBox="0 0 {w} {h}" role="img" aria-label="{esc(spec["label"])}">',
           '<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" '
           'orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="currentColor" style="color:var(--d-stroke)"/>'
           '</marker></defs>']
    for n in spec.get("notes", []):
        out.append(f'<text class="small" x="{n["x"]}" y="{n["y"]}">{esc(n["t"])}</text>')
    for b in spec.get("boxes", []):
        k = b.get("k", "blk")
        box = (f'<rect class="{k}" x="{b["x"]}" y="{b["y"]}" width="{b["w"]}" height="{b["h"]}" '
               f'rx="{6 if k == "pin" else 8}"/><text x="{b["x"] + 12}" y="{b["y"] + 24}">{esc(b["t"])}</text>')
        for i, line in enumerate(b.get("s", "").split("|") if b.get("s") else []):
            box += f'<text class="small" x="{b["x"] + 12}" y="{b["y"] + 42 + 15 * i}">{esc(line)}</text>'
        if b.get("go"):
            if b["go"] not in ids:
                sys.exit(f'FAIL: a diagram box opens "{b["go"]}", which is not a block in doc/project.json')
            box = f'<a class="go" href="#block-{b["go"]}"><title>Open this block</title>{box}</a>'
        out.append(box)
    for c in spec.get("wires", []):
        dash = ' stroke-dasharray="5 4"' if c.get("dash") else ""
        arrow = "" if c.get("noarrow") else ' marker-end="url(#arr)"'
        out.append(f'<path class="wire" d="{c["d"]}"{dash}{arrow}/>')
        if c.get("t"):
            out.append(f'<text class="small" x="{c["x"]}" y="{c["y"]}">{esc(c["t"])}</text>')
    out.append("</svg></div>")
    return "\n".join(out)


def table(head, rows, cls="ports"):
    cells = lambda r, tag: "".join(f"<{tag}>{c}</{tag}>" for c in r)
    return (f'<div class="tablewrap"><table class="{cls}"><thead><tr>{cells(head, "th")}</tr></thead><tbody>'
            + "".join(f"<tr>{cells(r, 'td')}</tr>" for r in rows) + "</tbody></table></div>")


def block_view(folder, b, ids):
    src = (folder / b["file"]).resolve()
    if not src.exists():
        sys.exit(f"FAIL: {b['file']} (block {b['id']}) not found")
    text = read(src)
    head, params, ports = parse_module(text, b["module"])
    repo_path = src.relative_to(ROOT).as_posix()
    where = "library, lib/rtl" if b.get("kind") == "ip" else "this project"
    out = [f'<section class="block" id="block-{b["id"]}" data-block="{b["id"]}">',
           f'<h2><code>{esc(b["module"])}</code></h2>',
           f'<p class="lead-small">{esc(b["summary"])} <span class="where">{where}: <code>{esc(repo_path)}</code></span></p>',
           "<h3>Module header</h3>", f"<pre><code>{esc(head)}</code></pre>"]
    if params:
        out += ["<h3>Parameters</h3>", table(("Parameter", "Default", "What it sets"),
                [(f"<code>{esc(n)}</code>", f"<code>{esc(v)}</code>", esc(c)) for n, v, c in params])]
    out += ["<h3>Inputs and outputs</h3>", table(("Direction", "Width", "Port", "What it carries"),
            [(d + (f" <span class='kind'>{k}</span>" if k else ""), f"<code>{esc(w)}</code>" if w else "1 bit",
              f"<code>{esc(n)}</code>", esc(c)) for d, k, w, n, c in ports])]
    inner = folder / "doc" / b.get("diagram", f'blocks/{b["id"]}.json')
    if inner.exists():
        out += ["<h3>Next level: what is inside</h3>", diagram(json.loads(read(inner)), ids)]
    spec = folder / "doc" / "blocks" / f'{b["id"]}.html'
    if not spec.exists():
        sys.exit(f"FAIL: doc/blocks/{b['id']}.html (the block's spec) is missing")
    out += ["<h3>Block spec</h3>", read(spec).strip()]
    lines = text.rstrip("\n").split("\n")
    code = "\n".join(f'<span class="ln">{i:4d}</span>  {esc(l.replace(chr(9), "    "))}' for i, l in enumerate(lines, 1))
    rel = b["file"]
    out += ["<h3>RTL</h3>",
            f'<p><a class="btn alt" href="{esc(rel)}">Open {esc(src.name)}</a> '
            f'<a class="btn alt" href="{GITHUB}/blob/main/{esc(repo_path)}">View it on GitHub</a></p>',
            f'<details class="rtl"><summary>Show the RTL here ({len(lines)} lines)</summary>'
            f"<pre><code>{code}</code></pre></details>", "</section>"]
    return "\n".join(out)


SCRIPT = """<script>
(function () {
  var tabs = [].slice.call(document.querySelectorAll('[role=tab]'));
  var panels = [].slice.call(document.querySelectorAll('[role=tabpanel]'));
  var blocks = [].slice.call(document.querySelectorAll('section.block'));
  var chips = [].slice.call(document.querySelectorAll('.chips a'));
  document.documentElement.classList.add('js');
  function show(tab, block) {
    tabs.forEach(function (t) { t.setAttribute('aria-selected', t.dataset.tab === tab ? 'true' : 'false'); });
    panels.forEach(function (p) { p.hidden = p.id !== 'tab-' + tab; });
    if (tab === 'blocks') {
      block = block || blocks[0].dataset.block;
      blocks.forEach(function (b) { b.hidden = b.dataset.block !== block; });
      chips.forEach(function (c) { c.classList.toggle('here', c.dataset.block === block); });
    }
  }
  function route() {
    var h = location.hash.slice(1);
    if (h.indexOf('block-') === 0 && document.getElementById(h)) show('blocks', h.slice(6));
    else if (document.getElementById('tab-' + h)) show(h);
    else show(tabs[0].dataset.tab);
    setTimeout(function () {
      var y = document.querySelector('.tabs').offsetTop - 56;
      if (window.scrollY > y) window.scrollTo(0, y);
    }, 0);
  }
  tabs.forEach(function (t) { t.addEventListener('click', function () { location.hash = t.dataset.tab; }); });
  window.addEventListener('hashchange', route);
  route();
})();
</script>"""


def build(folder):
    name = folder.name
    doc = folder / "doc"
    cfg = json.loads(read(doc / "project.json"))
    ids = [b["id"] for b in cfg["blocks"]]
    tabs = [("overview", "Overview"), ("diagram", "Block diagram"), ("blocks", "Blocks")]
    panels = {}

    panels["overview"] = read(doc / "overview.html").strip()

    panels["diagram"] = ("<h2>Block diagram</h2>\n<p>A coloured box is a block: click it to open its header, ports, "
                         "next level, spec and RTL.</p>\n" + diagram(json.loads(read(doc / "diagram.json")), ids))
    if (doc / "connectivity.html").exists():
        panels["diagram"] += "\n<h2>Connectivity</h2>\n" + read(doc / "connectivity.html").strip()

    chips = "".join(f'<a href="#block-{b["id"]}" data-block="{b["id"]}" class="{b.get("kind", "blk")}">'
                    f'{esc(b["module"])}</a>' for b in cfg["blocks"])
    panels["blocks"] = (f'<nav class="chips" aria-label="Blocks">{chips}</nav>\n'
                        + "\n".join(block_view(folder, b, ids) for b in cfg["blocks"]))

    if not (doc / "resources.html").exists():
        sys.exit(f"FAIL: doc/resources.html is missing: python scripts/de10.py report projects/{name} --html "
                 f"(after a build), then run this again")
    tabs.append(("resources", "Resources"))
    panels["resources"] = read(doc / "resources.html").strip()
    if (doc / "resources_notes.html").exists():
        panels["resources"] += "\n" + read(doc / "resources_notes.html").strip()

    for extra in sorted((doc / "extra").glob("*.html")) if (doc / "extra").is_dir() else []:
        text = read(extra)
        m = re.match(r"\s*<!--\s*tab:\s*(.+?)\s*-->", text)
        if not m:
            sys.exit(f"FAIL: {extra.name}: the first line must be <!-- tab: Title -->")
        tid = re.sub(r"^\d+_", "", extra.stem)
        tabs.append((tid, m.group(1)))
        panels[tid] = text[m.end():].strip()

    badges = "".join(f'<span class="badge{" ok" if b.startswith("ok:") else ""}">{esc(b.split(":", 1)[-1] if b.startswith("ok:") else b)}</span>'
                     for b in cfg.get("badges", []))
    tablist = "".join(f'<button role="tab" type="button" data-tab="{t}" aria-controls="tab-{t}">{esc(label)}</button>'
                      for t, label in tabs)
    body = "\n".join(f'<section role="tabpanel" id="tab-{t}" aria-label="{esc(label)}">\n{panels[t]}\n</section>'
                     for t, label in tabs)
    title, lead = esc(cfg["title"]), esc(cfg["lead"])
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} on the DE10-Lite</title>
<meta name="description" content="{lead}">
{MARK}
<link rel="stylesheet" href="../project.css">
</head>
<body>
<!-- GENERATED by scripts/project_doc.py from doc/ and the RTL. Edit those, then run it again. -->
<header class="top"><div class="wrap"><a class="brand" href="../../index.html"><span class="brand-dot" aria-hidden="true"></span><span class="brand-name">DE10-Lite FPGA BKM</span></a><nav class="nav" aria-label="Site"><a href="../../examples/index.html">Examples</a><a href="../index.html">Projects</a><a href="{GITHUB}/tree/main/projects/{name}">GitHub</a></nav></div></header>
<main>
<header class="cover compact"><div class="cover-text">
<nav class="crumbs"><a href="../../index.html">DE10-Lite BKM</a> / <a href="../index.html">Projects</a> / {title}</nav>
<h1>{title}</h1>
<p class="lead">{lead}</p>
<div class="badges">{badges}</div>
</div></header>
<div class="tabs" role="tablist" aria-label="Sections of this page">{tablist}</div>
{body}
</main>
{SCRIPT}
</body>
</html>
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("project_dir")
    ap.add_argument("--check", action="store_true", help="fail when index.html is out of date")
    a = ap.parse_args()
    folder = Path(a.project_dir).resolve()
    fresh = folder / "logs" / "resources.html"          # the last build's report, when this computer made one
    if fresh.exists() and not a.check:
        (folder / "doc" / "resources.html").write_text(read(fresh), encoding="utf-8", newline="\n")
    page = build(folder)
    target = folder / "index.html"
    if a.check:
        if not target.exists() or read(target) != page:
            sys.exit(f"FAIL: {target.relative_to(ROOT)} is out of date: python scripts/project_doc.py {a.project_dir}")
        print("OK: index.html is up to date")
        return
    target.write_text(page, encoding="utf-8", newline="\n")
    print(f"OK: {target.relative_to(ROOT)} ({len(page) // 1024} kB)")


if __name__ == "__main__":
    main()
