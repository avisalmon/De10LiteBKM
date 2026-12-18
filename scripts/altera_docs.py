"""Build a local, searchable Altera knowledge base: the official manuals as Markdown + Quartus's own Tcl reference.

  python scripts/altera_docs.py fetch [--group G] [--only ID] [--all]       download the catalogue's manuals
                                                                            (--all adds the 'extra' group; --refresh)
  python scripts/altera_docs.py tcl                                         dump Quartus 17.1's Tcl help (offline)
  python scripts/altera_docs.py find <words...> [--top N]                   search everything downloaded
  python scripts/altera_docs.py status                                      what is downloaded, what is missing
  python scripts/altera_docs.py rebuild                                     convert the cached pages again (offline)
  python scripts/altera_docs.py discover <words...>                         find more manuals on docs.altera.com
  python scripts/altera_docs.py add <docs.altera.com URL or ID>             add one to your own list, then fetch it

Where things go (knowledge/, see knowledge/README.md):
  knowledge/catalog.csv        the BKM's chosen manuals (committed)      knowledge/my_catalog.csv  your additions
  knowledge/altera/<id>-<slug>.md   one Markdown file per manual, every section with its source URL
  knowledge/quartus_tcl/<tool>.md   every Tcl command of quartus_sh / _sta / _stp / _cdb, with its full help
  knowledge/INDEX.md           what is there
Everything except README.md and catalog.csv is git-ignored: the manuals are Altera's copyrighted text, so each user
downloads a private copy and the public repo never republishes them.

How it reads docs.altera.com (a Fluid Topics portal): browsers get a JavaScript app, crawlers get plain HTML of every
topic. This script names itself honestly (USER_AGENT), only requests paths the site's robots.txt allows (/r/ pages and
/sitemap/), one request at a time with a pause between them, and keeps what it has, so a stopped run resumes.
Standard library only.
"""
import argparse
import csv
import gzip
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from html.parser import HTMLParser

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KB = os.path.join(ROOT, "knowledge")
CATALOG = os.path.join(KB, "catalog.csv")
MY_CATALOG = os.path.join(KB, "my_catalog.csv")
DOCS = os.path.join(KB, "altera")
TCL_DIR = os.path.join(KB, "quartus_tcl")
CACHE = os.path.join(KB, ".cache")
INDEX = os.path.join(KB, "INDEX.md")
SITE = "https://docs.altera.com"
USER_AGENT = "DE10LiteBKM-docbot/1.0 (+https://github.com/avisalmon/De10LiteBKM; one private copy per user)"
ALLOWED = ("/r/", "/sitemap")          # robots.txt: Disallow / , Allow /r/* and the sitemaps (checked 2026-12-18)
SKIP_TOPICS = re.compile(r"revision history|document archives|^\d*\.?\s*archives", re.I)
FIELDS = ["id", "version", "group", "title", "why"]


# ---------------------------------------------------------------- HTTP

def get(path, delay):
    """GET a docs.altera.com path that robots.txt allows; polite and retried. Returns text or None (404)."""
    url = path if path.startswith("http") else SITE + path
    local = url[len(SITE):] if url.startswith(SITE) else ""
    if not local.startswith(ALLOWED):
        raise ValueError(f"refusing {url}: not a path docs.altera.com allows for crawlers")
    for attempt in range(5):
        time.sleep(delay if attempt == 0 else delay + 2 ** attempt * 2)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "text/html,*/*"})
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if e.code in (403, 401):
                sys.exit(f"FAIL: docs.altera.com refused {url} ({e.code}). Stop here: do not work around it.")
            wait = int(e.headers.get("Retry-After", "0") or 0)
            if wait:
                time.sleep(min(wait, 300))
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            print(f"  network: {e}; retrying", flush=True)
    raise ConnectionError(f"gave up on {url} after 5 tries (offline?)")


# ---------------------------------------------------------------- HTML -> Markdown

VOID = {"br", "img", "hr", "meta", "link", "input", "col", "area", "base", "wbr", "source"}


class Node:
    def __init__(self, tag, attrs, parent=None):
        self.tag, self.attrs, self.parent, self.kids = tag, dict(attrs), parent, []


class Tree(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = self.cur = Node("root", [])

    def handle_starttag(self, tag, attrs):
        node = Node(tag, attrs, self.cur)
        self.cur.kids.append(node)
        if tag not in VOID:
            self.cur = node

    def handle_startendtag(self, tag, attrs):
        self.cur.kids.append(Node(tag, attrs, self.cur))

    def handle_endtag(self, tag):
        n = self.cur
        while n is not self.root and n.tag != tag:
            n = n.parent
        if n is not self.root:
            self.cur = n.parent

    def handle_data(self, data):
        self.cur.kids.append(data)


def parse(text):
    t = Tree()
    t.feed(text)
    return t.root


def find_all(node, tag):
    for k in node.kids:
        if isinstance(k, Node):
            if k.tag == tag:
                yield k
            yield from find_all(k, tag)


def inline(node):
    """The text of a node on one line, with code / bold / figure marks."""
    if isinstance(node, str):
        return re.sub(r"\s+", " ", node)
    if node.tag in ("script", "style"):
        return ""
    if node.tag == "br":
        return " "
    if node.tag == "img":
        alt = node.attrs.get("alt") or ""
        return f"[figure: {alt}]" if alt else "[figure]"
    inner = "".join(inline(k) for k in node.kids)
    if node.tag in ("code", "samp", "kbd", "tt") and inner.strip():
        return f"`{inner.strip()}`"
    if node.tag in ("b", "strong") and inner.strip():
        return f"**{inner.strip()}**"
    return inner


BLOCK = {"p", "div", "section", "article", "ul", "ol", "li", "table", "pre", "h1", "h2", "h3", "h4", "h5", "h6",
         "dl", "dt", "dd", "figure", "figcaption", "blockquote", "header", "footer", "aside", "nav", "main"}


def has_block(node):
    return any(isinstance(k, Node) and (k.tag in BLOCK or has_block(k)) for k in node.kids)


def span(cell, name):
    try:
        return max(1, min(int(cell.attrs.get(name) or 1), 100))
    except ValueError:
        return 1


def table_md(node):
    """A Markdown table. Merged cells (rowspan / colspan) are copied into every row and column they cover, so each
    row reads on its own; stacked header rows (a 'Frequency' over 'Min | Typ | Max') become one header row."""
    grid, head_rows, carry = [], 0, {}          # carry: column -> [rows left, text] from a rowspan above
    for tr in find_all(node, "tr"):
        cells = [k for k in tr.kids if isinstance(k, Node) and k.tag in ("td", "th")]
        if not cells and not carry:
            continue
        row, col = [], 0
        for cell in cells + [None]:
            while col in carry:                 # columns still covered by a cell from a row above
                left, text = carry[col]
                row.append(text)
                carry[col] = [left - 1, text]
                if left - 1 == 0:
                    del carry[col]
                col += 1
            if cell is None:
                break
            text = " ".join(inline(cell).split()).replace("|", "\\|")
            down = span(cell, "rowspan")
            for _ in range(span(cell, "colspan")):
                row.append(text)
                if down > 1:
                    carry[col] = [down - 1, text]
                col += 1
        if head_rows == len(grid) and tr.parent.tag == "thead":
            head_rows += 1                      # the leading rows inside <thead> are the header
        grid.append(row)
    if not grid:
        return ""
    width = max(len(r) for r in grid)
    grid = [r + [""] * (width - len(r)) for r in grid]
    head_rows = max(1, head_rows)
    header = []
    for c in range(width):                      # one header row: the distinct texts of the stacked header rows
        parts = []
        for r in grid[:head_rows]:
            if r[c] and r[c] not in parts:
                parts.append(r[c])
        header.append(" ".join(parts) or " ")
    caption = next(find_all(node, "caption"), None)
    out = [f"*{' '.join(inline(caption).split())}*", ""] if caption else []
    out += ["| " + " | ".join(header) + " |", "|" + "---|" * width]
    out += ["| " + " | ".join(c or " " for c in r) + " |" for r in grid[head_rows:]]
    return "\n".join(out)


def blocks(node, depth=0):
    """Markdown lines of a block-level tree."""
    out, buf = [], []

    def flush():
        text = " ".join("".join(buf).split())
        if text:
            out.append(text)
        buf.clear()

    for k in node.kids:
        if isinstance(k, str) or (k.tag not in BLOCK and not has_block(k)):
            buf.append(inline(k))
            continue
        flush()
        if k.tag in ("script", "style", "nav", "aside"):
            continue
        if k.tag == "table":
            out.append(table_md(k))
        elif k.tag == "pre":
            code = "".join(k_text(k)).rstrip()
            out.append("```\n" + code + "\n```")
        elif k.tag in ("ul", "ol"):
            n = 0
            for li in k.kids:
                if isinstance(li, Node) and li.tag == "li":
                    n += 1
                    mark = f"{n}." if k.tag == "ol" else "-"
                    sub = blocks(li, depth + 1)
                    first, *rest = sub or [""]
                    out.append("  " * depth + f"{mark} {first}")
                    out += ["  " * (depth + 1) + line for line in rest]
        elif k.tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            out.append("**" + " ".join(inline(k).split()) + "**")
        else:
            cls = k.attrs.get("class", "")
            sub = blocks(k, depth)
            if "note" in cls.split() and sub:
                sub[0] = "> " + sub[0]
            out += sub
    flush()
    return [line for line in out if line.strip()]


def k_text(node):
    for k in node.kids:
        if isinstance(k, str):
            yield k
        elif k.tag == "br":
            yield "\n"
        else:
            yield from k_text(k)


def topic_markdown(page):
    root = parse(page)
    main = next(find_all(root, "main"), None)
    if main is None:
        return ""
    return "\n\n".join(blocks(main))


def book_toc(page):
    """(title, date, [(number_title, url)]) from a manual's crawler page."""
    root = parse(page)
    title = next(find_all(root, "title"), None)
    title = " ".join(inline(title).split()) if title else ""
    date = re.search(r" - (\d{4}-\d{2}-\d{2})$", title)
    nav = next(find_all(root, "nav"), None)
    toc = []
    if nav is not None:
        for a in find_all(nav, "a"):
            toc.append((" ".join(inline(a).split()), a.attrs.get("href", "")))
    h1 = next(find_all(root, "h1"), None)
    name = " ".join(inline(h1).split()) if h1 else title
    return name, (date.group(1) if date else ""), toc


# ---------------------------------------------------------------- the catalogue

def read_catalog(path):
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8", newline="") as f:
        return [r for r in csv.DictReader(f) if r.get("id") and not r["id"].startswith("#")]


def catalog():
    seen, rows = set(), []
    for r in read_catalog(CATALOG) + read_catalog(MY_CATALOG):
        if r["id"] not in seen:
            seen.add(r["id"])
            rows.append(r)
    return rows


def slugify(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:70]


def doc_file(row):
    for name in os.listdir(DOCS) if os.path.isdir(DOCS) else []:
        if name.startswith(row["id"] + "-") and name.endswith(".md"):
            return os.path.join(DOCS, name)
    return None


def short_title(name):
    return re.split(r" - (?=[A-Z])", name)[0].strip()


def cached(row, n, url, delay, refresh, offline):
    """A page of a manual, kept gzipped in knowledge/.cache/html/<id>/ so a better converter can rebuild every
    manual offline (`rebuild`) and a stopped download resumes. n = 0 is the manual's contents page."""
    path = os.path.join(CACHE, "html", row["id"], f"{n:04d}.html.gz")
    if os.path.exists(path) and not refresh:
        with gzip.open(path, "rt", encoding="utf-8") as f:
            return f.read()
    if offline:
        return None
    page = get(url, delay)
    if page is not None:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with gzip.open(path, "wt", encoding="utf-8") as f:
            f.write(page)
    return page


def fetch_book(row, delay, refresh, offline=False):
    """Download one manual topic by topic into knowledge/altera/<id>-<slug>.md (resumable).
    offline=True rebuilds it from the cached pages only."""
    have = doc_file(row)
    if have and not refresh and not offline:
        print(f"  have  {row['id']}  {os.path.basename(have)}")
        return True
    page = cached(row, 0, f"/r/docs/{row['id']}/{row.get('version') or 'current'}", delay, refresh, offline)
    if page is None:
        print(f"  {'NOT CACHED' if offline else 'MISSING'} {row['id']}/{row.get('version')}"
              + ("" if offline else ": no such manual (check the id/version)"))
        return False
    name, date, toc = book_toc(page)
    title = row.get("title") or short_title(name)
    if not toc:
        print(f"  EMPTY {row['id']}: no table of contents (an unstructured PDF? those are not fetched)")
        return False
    print(f"  {'build' if offline else 'get  '} {row['id']}  {title} ({date}, {len(toc)} topics)", flush=True)
    missing = 0
    parts = [f"# {title}", "",
             f"Altera manual {row['id']}, version '{row.get('version') or 'current'}', dated {date}. "
             f"Source: {SITE}/r/docs/{row['id']}/{row.get('version') or 'current'}",
             f"Downloaded {time.strftime('%Y-%m-%d')} by scripts/altera_docs.py for private use. Altera's text, not the "
             "BKM's: the BKM's own measured notes (skills, docs/gotchas.md) win where they differ.", ""]
    for i, (heading, url) in enumerate(toc, 1):
        if SKIP_TOPICS.search(heading) or not url:
            continue
        num = re.match(r"^((?:\d+|[A-Z])(?:\.\d+)*)\.\s", heading)
        level = 2 + min((num.group(1).count(".") if num else 0), 3)
        topic = cached(row, i, url, delay, refresh, offline)
        missing += topic is None
        body = topic_markdown(topic) if topic else ""
        if i % 50 == 0 and not offline:
            print(f"        {i}/{len(toc)}", flush=True)
        parts += ["#" * level + " " + heading, f"<!-- source: {url} -->", "", body, ""]
    if offline and missing:
        print(f"        {missing} topics not cached: run fetch --only {row['id']} --refresh to complete it")
    os.makedirs(DOCS, exist_ok=True)
    if have:
        os.remove(have)
    out = os.path.join(DOCS, f"{row['id']}-{slugify(title)}.md")
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(parts))
    return True


def write_index():
    lines = ["# Local Altera knowledge base", "",
             "Made by `scripts/altera_docs.py` (skill `search-altera-docs`). Private copy: never commit or publish.", "",
             "| Group | Manual | File |", "|---|---|---|"]
    for row in catalog():
        path = doc_file(row)
        if path:
            first = open(path, encoding="utf-8").readline().lstrip("# ").strip()
            lines.append(f"| {row['group']} | {first} | `altera/{os.path.basename(path)}` |")
    if os.path.isdir(TCL_DIR):
        for name in sorted(os.listdir(TCL_DIR)):
            lines.append(f"| tcl | Quartus 17.1 Tcl reference: {name[:-3]} | `quartus_tcl/{name}` |")
    with open(INDEX, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def cmd_fetch(args):
    rows = [r for r in catalog() if (r["group"] == args.group if args.group else
                                     args.only or args.all or r["group"] != "extra") and
            (not args.only or r["id"] in args.only.split(","))]
    if not rows:
        sys.exit("nothing to fetch (check --group / --only against knowledge/catalog.csv)")
    print(f"{len(rows)} manuals -> {os.path.relpath(DOCS, ROOT)} (one request at a time, {args.delay}s apart)")
    ok = 0
    for r in rows:
        try:
            ok += fetch_book(r, args.delay, args.refresh)
        except ConnectionError as e:
            print(f"FAIL: {e}. Run the same command again later: it resumes.")
            break
        write_index()
    print(f"done: {ok}/{len(rows)} manuals. Index: knowledge/INDEX.md")
    return 0 if ok == len(rows) else 1


def cmd_rebuild(args):
    """Convert every cached manual again (after a converter fix): no network."""
    rows = [r for r in catalog() if os.path.isdir(os.path.join(CACHE, "html", r["id"]))]
    for r in rows:
        fetch_book(r, 0, False, offline=True)
    write_index()
    print(f"rebuilt {len(rows)} manuals from knowledge/.cache/html (manuals downloaded before the cache existed: "
          "fetch --only <id> --refresh)")
    return 0


# ---------------------------------------------------------------- Quartus's own Tcl help (offline)

TCL_TOOLS = ["quartus_sh", "quartus_sta", "quartus_stp", "quartus_cdb"]


def quartus(name):
    from de10 import tool
    return tool(name)


def run_tcl(exe, script):
    with tempfile.NamedTemporaryFile("w", suffix=".tcl", delete=False) as f:
        f.write(script)
    try:
        out = subprocess.run([exe, "-t", f.name], capture_output=True, text=True, errors="replace").stdout
    finally:
        os.remove(f.name)
    return out


def section_list(text, header):
    m = re.search(header + r":\s*\n-+\s*\n(.*?)(?:\n-{5,}|\Z)", text, re.S)
    return m.group(1).split() if m else []


def cmd_tcl(args):
    os.makedirs(TCL_DIR, exist_ok=True)
    for name in TCL_TOOLS:
        exe = quartus(name)
        top = subprocess.run([exe, "--tcl_eval", "help"], capture_output=True, text=True, errors="replace").stdout
        pkgs = sorted(set(re.findall(r"::quartus::\w+", top)))
        print(f"{name}: {len(pkgs)} packages", flush=True)
        script = "".join(
            f'catch {{load_package {p.split("::")[-1]}}}\nputs "@@PKG {p}"\ncatch {{puts [help -pkg {p}]}}\n'
            for p in pkgs)   # in a -t script `help` returns its text instead of printing it
        listing = run_tcl(exe, script)
        sections = ["# " + name + " Tcl reference (Quartus Prime 17.1 Lite, from its own help)", "",
                    f"Made by `scripts/altera_docs.py tcl` from `{name} -t` running `help -pkg` and "
                    "`help -cmd <c>`. Run a command's help yourself: "
                    f"`{name} --tcl_eval help -cmd <command>`.", ""]
        body = ""
        for chunk in listing.split("@@PKG ")[1:]:
            pkg, _, text = chunk.partition("\n")
            cmds = section_list(text, "Tcl Commands")
            desc = re.search(r"Description:\s*\n-+\s*\n(.*?)\n-{5,}", text, re.S)
            body += f"\n## Package {pkg.strip()}\n\n{' '.join(desc.group(1).split()) if desc else ''}\n\n"
            body += "Commands: " + ", ".join(f"`{c}`" for c in cmds) + "\n"
            script = "".join(f'puts "@@CMD {c}"\ncatch {{puts [help -cmd {c}]}}\n' for c in cmds)
            script = f"catch {{load_package {pkg.strip().split('::')[-1]}}}\n" + script
            for part in run_tcl(exe, script).split("@@CMD ")[1:]:
                cmd, _, help_text = part.partition("\n")
                help_text = re.sub(r"\n\s*Info[ :(].*", "", help_text).strip("-\n ")
                body += f"\n### {cmd.strip()}\n\n```\n{help_text.strip()}\n```\n"
        usage = subprocess.run([exe, "--help"], capture_output=True, text=True, errors="replace").stdout
        sections += [f"## {name} command line (`{name} --help`)", "", "```", usage.strip(), "```", body]
        with open(os.path.join(TCL_DIR, name + ".md"), "w", encoding="utf-8") as f:
            f.write("\n".join(sections))
    write_index()
    print("done: knowledge/quartus_tcl/")
    return 0


# ---------------------------------------------------------------- search

def sections_of(path):
    """(heading, source_url, text) for every section of a knowledge file."""
    book, heading, url, buf, out = "", "", "", [], []
    for line in open(path, encoding="utf-8"):
        if line.startswith("# ") and not book:
            book = line[2:].strip()
            continue
        if re.match(r"#{2,6} ", line):
            if buf:
                out.append((heading, url, "".join(buf)))
            heading, url, buf = line.lstrip("#").strip(), "", []
            continue
        m = re.match(r"<!-- source: (\S+) -->", line)
        if m:
            url = m.group(1)
            continue
        buf.append(line)
    if buf:
        out.append((heading, url, "".join(buf)))
    return book, out


def cmd_find(args):
    files = []
    for folder in (DOCS, TCL_DIR):
        if os.path.isdir(folder):
            files += [os.path.join(folder, n) for n in sorted(os.listdir(folder)) if n.endswith(".md")]
    if not files:
        sys.exit("The knowledge base is empty: run  python scripts/altera_docs.py fetch  (and  tcl) first.")
    words = [w.lower() for w in args.words]
    hits = []
    for path in files:
        book, secs = sections_of(path)
        for heading, url, text in secs:
            low, head = text.lower(), heading.lower()
            found = [w for w in words if w in low or w in head]
            if len(found) < len(words) and not args.any:
                continue
            if not found:
                continue
            score = sum(low.count(w) for w in words) + 10 * sum(w in head for w in words) + 5 * len(found)
            hits.append((score, book, heading, url, path, text))
    hits.sort(key=lambda h: -h[0])
    for score, book, heading, url, path, text in hits[:args.top]:
        lines = [ln.strip() for ln in text.splitlines() if any(w in ln.lower() for w in words)]
        print(f"\n== {book} > {heading}\n   {os.path.relpath(path, ROOT)}" + (f"\n   {url}" if url else ""))
        for ln in lines[:3]:
            print("   | " + (ln[:220] + "..." if len(ln) > 220 else ln))
    print(f"\n{len(hits)} sections matched{'' if args.any else ' all words'}; showing {min(len(hits), args.top)}."
          + ("" if hits or args.any else " Try --any, fewer or different words."))
    return 0


# ---------------------------------------------------------------- status, discover, add

def cmd_status(args):
    rows = catalog()
    have = [r for r in rows if doc_file(r)]
    print(f"Manuals: {len(have)}/{len(rows)} downloaded in knowledge/altera/")
    for r in rows:
        print(f"  {'ok ' if doc_file(r) else '-- '} {r['group']:<8} {r['id']:<8} {r['title']}")
    tcl = sorted(os.listdir(TCL_DIR)) if os.path.isdir(TCL_DIR) else []
    print(f"Quartus Tcl reference: {', '.join(tcl) if tcl else 'not made yet (python scripts/altera_docs.py tcl)'}")
    size = sum(os.path.getsize(os.path.join(d, n)) for d in (DOCS, TCL_DIR) if os.path.isdir(d) for n in os.listdir(d))
    print(f"Size on disk: {size / 1e6:.1f} MB")
    return 0


def sitemap_urls(delay):
    cache = os.path.join(CACHE, "sitemap.json")
    if os.path.exists(cache) and time.time() - os.path.getmtime(cache) < 7 * 86400:
        return json.load(open(cache, encoding="utf-8"))
    index = get("/sitemap.xml", delay)
    urls = []
    for loc in re.findall(r"<loc>([^<]+)</loc>", index):
        if "/structured/" in loc:
            urls += re.findall(r"<loc>([^<]+)</loc>", get(loc, delay) or "")
    os.makedirs(CACHE, exist_ok=True)
    json.dump(urls, open(cache, "w", encoding="utf-8"))
    return urls


def cmd_discover(args):
    words = [w.lower() for w in args.words]
    best = {}
    for url in sitemap_urls(args.delay):
        m = re.match(re.escape(SITE) + r"/r/docs/([\w]+)/([^/]+)(?:/([^/]+))?$", url)
        if not m or not all(w in url.lower() for w in words):
            continue
        doc, ver, slug = m.groups()
        entry = best.setdefault(doc, {"versions": set(), "slug": ""})
        entry["versions"].add(ver)
        entry["slug"] = slug or entry["slug"]
    if not best:
        print("No manual matches all the words. Try fewer words (they match the address, e.g. max-10, pll, timing).")
    for doc, e in sorted(best.items(), key=lambda kv: kv[1]["slug"]):
        vers = sorted(e["versions"], key=lambda v: (v != "current", v), reverse=False)
        print(f"  {doc:<8} {e['slug'] or '(title on the page)':<75} versions: {', '.join(vers[:6])}")
    print("Add one:  python scripts/altera_docs.py add <id>   (or paste its docs.altera.com address)")
    return 0


def cmd_add(args):
    # A versioned manual answers only to its full address (<version>/<title-slug>); 'current' works alone.
    m = re.search(r"/r/docs/(\w+)/([^/?#]+)(?:/([^/?#]+))?", args.what)
    doc, ver = (m.group(1), m.group(2) if m.group(2) == "current" or not m.group(3) else
                f"{m.group(2)}/{m.group(3)}") if m else (args.what.strip(), "current")
    if not re.fullmatch(r"\w+", doc):
        sys.exit("give a docs.altera.com/r/docs/... address or a manual id such as 683047")
    if any(r["id"] == doc for r in catalog()):
        print(f"{doc} is already in the catalogue")
    else:
        page = get(f"/r/docs/{doc}/{ver}", args.delay)
        if page is None:
            sys.exit(f"no manual {doc}/{ver} on docs.altera.com")
        name, date, toc = book_toc(page)
        new = not os.path.exists(MY_CATALOG)
        with open(MY_CATALOG, "a", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, FIELDS)
            if new:
                w.writeheader()
            w.writerow({"id": doc, "version": ver, "group": "mine", "title": short_title(name), "why": args.why})
        print(f"added {doc}: {short_title(name)} ({date}, {len(toc)} topics) to knowledge/my_catalog.csv")
    args.group, args.only, args.refresh, args.all = None, doc, False, False
    return cmd_fetch(args)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--delay", type=float, default=0.5, help="seconds between requests (be polite; default 0.5)")
    sub = p.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("fetch")
    f.add_argument("--group")
    f.add_argument("--only", help="comma-separated manual ids")
    f.add_argument("--refresh", action="store_true", help="download again even if present")
    f.add_argument("--all", action="store_true", help="also the 'extra' group (two very large manuals)")
    sub.add_parser("tcl")
    sub.add_parser("rebuild")
    s = sub.add_parser("find")
    s.add_argument("words", nargs="+")
    s.add_argument("--top", type=int, default=8)
    s.add_argument("--any", action="store_true", help="sections with any of the words, not all")
    sub.add_parser("status")
    d = sub.add_parser("discover")
    d.add_argument("words", nargs="+")
    a = sub.add_parser("add")
    a.add_argument("what")
    a.add_argument("--why", default="")
    args = p.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    return {"fetch": cmd_fetch, "tcl": cmd_tcl, "find": cmd_find, "status": cmd_status, "rebuild": cmd_rebuild,
            "discover": cmd_discover, "add": cmd_add}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
