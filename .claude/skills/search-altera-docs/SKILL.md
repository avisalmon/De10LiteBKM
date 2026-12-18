---
name: search-altera-docs
description: >
  Build and use a local, searchable Altera knowledge base on the user's PC: the official MAX 10, Quartus Standard and
  IP manuals from docs.altera.com as Markdown (every section with its source address), plus Quartus 17.1's own Tcl
  reference for every command. Search it before answering an Altera question and cite the manual. This is the public
  part of what QuartusIQ (Quartus Pro only) knows, for MAX 10 and Quartus Lite. Script: scripts/altera_docs.py.
  TRIGGER: "build the knowledge base", "Altera docs", "the manual", "what does the datasheet say", "look it up",
  "Quartus documentation", "Tcl command", "SDC command", "QuartusIQ", "knowledge base", "user guide", "handbook".
---

# Search the Altera manuals (and build the local copy first)

**Why:** a model's memory of Altera details is often wrong or from another chip family. The manuals are right for
MAX 10. With a local copy, the chat looks things up and cites the source instead of guessing. Altera's own assistant,
QuartusIQ, ships only with Quartus Prime Pro, which does not support MAX 10. This is how a user of this BKM gets
the public part of that knowledge.

## 1. Is it built?

`.\env\Scripts\python.exe scripts\altera_docs.py status` prints the manuals present and missing, plus the Tcl reference.
Everything lives in `knowledge/` (see `knowledge/README.md`). Only `README.md` and `catalog.csv` there are in git.

## 2. Build it (once per PC; tell the user what it does in one sentence first)

Say: *"I'll download Altera's public MAX 10 and Quartus manuals into a private folder on your PC, so I can look
things up instead of guessing. It takes about half an hour in the background, and you can keep working."*

1. `.\env\Scripts\python.exe scripts\altera_docs.py tcl`: about 30 seconds, offline. It needs Quartus 17.1 installed.
   It writes `knowledge/quartus_tcl/quartus_sh|sta|stp|cdb.md`, about 800 commands with their full help, from the
   Quartus version the user actually runs.
2. `.\env\Scripts\python.exe -u scripts\altera_docs.py fetch`: **run it in the background**. It fetches the 29
   manuals in `knowledge/catalog.csv`: the MAX 10 handbooks, the Quartus Standard user guides (timing, debug,
   scripting, coding style, simulation) and the IP guides. That is about 2,500 pages, one request at a time, 0.5 s
   apart: about 30 to 45 minutes. The result is about 15 MB of Markdown plus the raw pages, gzipped, in
   `knowledge/.cache/html/`. If it stops (sleep, network), run the same command again: it resumes from what it
   already has.
3. Optional, only when needed: `fetch --group extra` adds two very large manuals. They are Embedded Peripherals (JTAG
   UART, PIO, timers) and Platform Designer, about 1,900 more pages.
4. Prove it: `status` shows `ok` on every line, and a `find` for something you know returns the right section.
   Example: `find "9 x 9" multiplier` finds the MAX 10 Embedded Multipliers guide.

## 3. Use it: look it up before you answer

* `.\env\Scripts\python.exe scripts\altera_docs.py find <words...>` lists ranked sections with the manual, the
  heading, the file, the source address and matching lines. A section must contain every word; `--any` loosens
  that. Put a phrase in quotes (`"set_input_delay"`, `"9 x 9"`). Then **read the section itself** in the `.md` file
  around that heading; your Grep tool works on `knowledge/` too.
* For a Tcl or SDC command, search `knowledge/quartus_tcl/` (the version installed here) before the manuals, which
  describe 18.1 Standard or newer.
* **Order of trust:** first this BKM's own notes (the skills and `docs/gotchas.md`, measured on the board), then
  the MAX 10 / 17.1 sources, then newer manuals. If a manual and the BKM disagree, say so and test on the board.
* **Cite.** Name the manual and section and give the source address from the `<!-- source: ... -->` line under the
  heading, so the user can open the original.
* **Not built?** If a question needs Altera detail that the skills do not cover (an IP parameter, an SDC option, an
  electrical limit, a configuration mode), offer the build once (section 2). Meanwhile answer with care and say it
  is unchecked.

## 4. More manuals

* `.\env\Scripts\python.exe scripts\altera_docs.py discover max-10 lvds` searches the site's public list of manuals.
  Words match the manual's address, such as `max-10`, `pll`, `timing`, `fifo`.
* `.\env\Scripts\python.exe scripts\altera_docs.py add <id or docs.altera.com/r/docs/... address> --why "<reason>"`
  adds the manual to `knowledge/my_catalog.csv` (git-ignored, the user's own list) and fetches it.
* Maintainer: a manual every user needs goes into `knowledge/catalog.csv` with a reason. Keep the default set small.

## 5. Rules: polite and legal

* The manuals are Altera's copyrighted text: a **private copy per user**. Never commit `knowledge/altera/` or
  `knowledge/quartus_tcl/` (git-ignored), never publish them or paste long passages into project pages. Quote a line
  and link the source.
* The script requests only paths the site's robots.txt allows (`/r/...` and the sitemaps). It names itself in its
  User-Agent, makes one request at a time, and pauses between requests. Never lower `--delay` below 0.5, never run two
  fetches at once, and never fake a browser or a search engine to get around a refusal. A 401 or 403 makes it stop:
  report it and leave it.
* Only public pages are fetched: no login, and nothing from the MyAltera account.

## How it works (if it breaks)

docs.altera.com is a Fluid Topics portal. Browsers get a JavaScript app with no text in it. Crawlers (any honest
non-browser User-Agent) get plain server-rendered HTML instead. A manual's page `/r/docs/<id>/current` holds the
table of contents in `<nav>`, and each topic page holds its text in `<main>`. The script turns that HTML into Markdown
(headings, lists, tables, code, notes) with the standard library only. Versioned manuals answer only to their full
address: `/r/docs/<id>/<version>` without the trailing title gives 404, so use `current` or paste the whole address
into `add`. Tables merge cells (`rowspan`/`colspan`, e.g. one value for several devices). The converter copies each
merged value into every row it covers and joins stacked header rows, so each row reads on its own.
If the output is wrong or the site changes, inspect one topic page's HTML (in `knowledge/.cache/html/<id>/`), fix
`topic_markdown`/`table_md`/`book_toc`, add a case to `tests/test_altera_docs.py`, then `altera_docs.py rebuild`
converts every cached manual again offline. Record the fix (`improve-this-guide`).
