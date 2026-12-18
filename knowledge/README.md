# knowledge/: your local Altera knowledge base

Altera's own AI assistant (QuartusIQ, Quartus Prime Pro 26.3) is said to know "20,000 internal documents". That
knowledge is not offered for MAX 10 or Quartus Lite. This folder gives your chat the public part of it, on your PC:

* **The official manuals** for the DE10-Lite's chip and our tools, as plain Markdown files. That means the MAX 10
  handbooks, the Quartus Standard user guides (timing, debug, scripting, coding style) and the IP guides. Every
  section keeps the address of its source page.
* **Quartus's own Tcl reference.** Every Tcl command of `quartus_sh`, `quartus_sta`, `quartus_stp` and `quartus_cdb`
  is dumped from Quartus 17.1 itself, so it matches the tools you actually run.

Your chat searches these files before it answers a Quartus or MAX 10 question, and it cites the manual it used. The
BKM's own notes come first, because they were measured on the board (the skills, `docs/gotchas.md`).

## Build it

Ask your chat **"build the Altera knowledge base"**. It follows the skill `search-altera-docs`. By hand:

```
.\env\Scripts\python.exe scripts\altera_docs.py fetch     # the manuals in catalog.csv (about 30-45 minutes, resumable)
.\env\Scripts\python.exe scripts\altera_docs.py tcl       # Quartus's Tcl reference (about 2 minutes, offline)
.\env\Scripts\python.exe scripts\altera_docs.py find signal tap trigger
```

## What is here

| Path | What | In git? |
|---|---|---|
| `README.md` | this page | yes |
| `catalog.csv` | the manuals the BKM chose, with the reason for each | yes |
| `my_catalog.csv` | manuals you added (`altera_docs.py add <id or address>`) | no |
| `altera/` | the downloaded manuals, one `.md` each | **no** |
| `quartus_tcl/` | the Tcl reference | **no** |
| `INDEX.md` | what you have | no |

The manuals are Altera's copyrighted text. Each user downloads a private copy for their own use. Never commit them,
publish them or paste them into a public page: quote a sentence and link the source address instead.
