"""The local Altera knowledge base (scripts/altera_docs.py): the HTML -> Markdown conversion, the catalogue, the
politeness rules and that Altera's text can never be committed. Offline: no request leaves the PC."""

import csv
import subprocess
from pathlib import Path

import altera_docs as ad
import pytest

ROOT = Path(__file__).resolve().parent.parent

TOPIC = """<html><body><header><h1>x</h1></header><aside><nav><a href="u">nav</a></nav></aside><main><section>
<article><div class="body"><p class="p">Each multiplier has an <samp class="ph codeph">aclr</samp> input.</p>
<div class="p">Modes:<ul><li>One 18 x 18</li><li>Two 9 x 9<ul><li>signed</li></ul></li></ul></div>
<table><caption>Table 1. Counts</caption><thead><tr><th>Device</th><th>18x18</th></tr></thead>
<tbody><tr><td>10M50</td><td>144</td></tr><tr><td>a|b</td><td><b>x</b></td></tr></tbody></table>
<pre>create_clock -period 20 [get_ports CLK]
derive_pll_clocks</pre><div class="note"><p>Note: keep it simple.</p></div>
<img src="f.png" alt="Block diagram"/></div></article></section></main></body></html>"""

BOOK = """<html><head><title>MAX 10 Embedded Multipliers User Guide - Provides things. - 2024-03-08</title></head>
<body><header><h1>MAX 10 Embedded Multipliers User Guide - Provides things. - 2024-03-08</h1></header><aside><nav><ul>
<li><a href="https://docs.altera.com/r/docs/1/current/g/a">1. Overview</a></li>
<li><a href="https://docs.altera.com/r/docs/1/current/g/b">2.1. Input Register</a></li></ul></nav></aside></body></html>"""


def test_a_topic_becomes_clean_markdown():
    md = ad.topic_markdown(TOPIC)
    assert "Each multiplier has an `aclr` input." in md
    assert "- One 18 x 18" in md and "  - signed" in md
    assert "*Table 1. Counts*" in md and "| Device | 18x18 |" in md and "| 10M50 | 144 |" in md
    assert "a\\|b" in md and "**x**" in md, "a pipe inside a cell must not break the table"
    assert "```\ncreate_clock -period 20 [get_ports CLK]\nderive_pll_clocks\n```" in md
    assert "> Note: keep it simple." in md and "[figure: Block diagram]" in md
    assert "nav" not in md, "the page's navigation is not part of the topic"


MERGED = """<main><table><thead><tr><th rowspan="2">Device</th><th colspan="3">Frequency</th><th rowspan="2">Unit</th>
</tr><tr><th>Min</th><th>Typ</th><th>Max</th></tr></thead><tbody>
<tr><td>10M02</td><td rowspan="2">55</td><td rowspan="2">82</td><td rowspan="2">116</td><td rowspan="3">MHz</td></tr>
<tr><td>10M04</td></tr><tr><td>10M50</td><td>35</td><td>52</td><td>77</td></tr></tbody></table></main>"""


def test_merged_table_cells_are_copied_into_every_row():
    """MAX 10 datasheet tables merge cells across devices: each row must still read on its own (bug of 2026-12-18:
    the 10M50 row of the oscillator table came out blank)."""
    md = ad.topic_markdown(MERGED)
    assert "| Device | Frequency Min | Frequency Typ | Frequency Max | Unit |" in md
    assert "| 10M04 | 55 | 82 | 116 | MHz |" in md and "| 10M50 | 35 | 52 | 77 | MHz |" in md


def test_a_manual_page_gives_its_title_date_and_contents():
    name, date, toc = ad.book_toc(BOOK)
    assert ad.short_title(name) == "MAX 10 Embedded Multipliers User Guide" and date == "2024-03-08"
    assert toc == [("1. Overview", "https://docs.altera.com/r/docs/1/current/g/a"),
                   ("2.1. Input Register", "https://docs.altera.com/r/docs/1/current/g/b")]


def test_only_paths_robots_txt_allows_are_ever_requested():
    for path in ("/api/khub/maps", "/api/khub/documents", "https://docs.altera.com/internal/api/x",
                 "https://example.com/r/docs/1"):
        with pytest.raises(ValueError):
            ad.get(path, 0)
    assert "+https://github.com/avisalmon/De10LiteBKM" in ad.USER_AGENT, "say who we are"
    assert "Mozilla" not in ad.USER_AGENT and "Googlebot" not in ad.USER_AGENT, "never pose as a browser or Google"


def test_the_catalogue_is_complete_and_unique():
    rows = list(csv.DictReader(open(ROOT / "knowledge" / "catalog.csv", encoding="utf-8")))
    assert [*rows[0]] == ad.FIELDS
    ids = [r["id"] for r in rows]
    assert len(ids) == len(set(ids)) and len(rows) >= 20
    for r in rows:
        assert r["id"].isalnum() and r["version"] and r["group"] in {"max10", "quartus", "ip", "extra"}
        assert r["title"] and r["why"], f"{r['id']}: every manual says what it is and why it is here"


def test_altera_text_can_never_be_committed():
    must_ignore = ["knowledge/altera/683467-max-10.md", "knowledge/quartus_tcl/quartus_sta.md", "knowledge/INDEX.md",
                   "knowledge/my_catalog.csv", "knowledge/.cache/683467/0001.md"]
    done = subprocess.run(["git", "check-ignore", "--no-index", *must_ignore], cwd=ROOT, capture_output=True, text=True)
    assert set(done.stdout.split()) == set(must_ignore)
    keep = subprocess.run(["git", "check-ignore", "--no-index", "knowledge/README.md", "knowledge/catalog.csv"],
                          cwd=ROOT, capture_output=True, text=True)
    assert keep.stdout.strip() == "", "the README and the catalogue are part of the BKM"
