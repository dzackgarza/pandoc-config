#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["beautifulsoup4"]
# ///
"""Semantic test for tikzcd.lua pandoc filter.

Reads markdown fixtures from tests/fixtures/, runs them through the filter,
and asserts on the re-parsed JSON AST from pandoc's own format readers.
"""

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

from bs4 import BeautifulSoup

HERE = Path(__file__).resolve().parent
FILTER = HERE.parent / "filters" / "tikzcd.lua"
FIXTURES = HERE / "fixtures"

passed = 0
failed = 0


def pandoc_transform(
    input_path: Path, to_fmt: str, env: dict[str, str] | None = None
) -> subprocess.CompletedProcess:
    """Run the filter: transform markdown into to_fmt."""
    return subprocess.run(
        [
            "pandoc",
            "--lua-filter",
            str(FILTER),
            "-f",
            "markdown+raw_tex",
            "-t",
            to_fmt,
            str(input_path),
        ],
        capture_output=True,
        text=True,
        env=env,
    )


def reparse_as_json(text: str, from_fmt: str) -> dict | None:
    """Parse text with pandoc's from_fmt reader, return JSON AST or None."""
    cp = subprocess.run(
        ["pandoc", "-f", from_fmt, "-t", "json"],
        input=text,
        capture_output=True,
        text=True,
    )
    return json.loads(cp.stdout) if cp.returncode == 0 else None


def check(name: str) -> None:
    global passed, failed
    passed += 1
    print(f"  [PASS] {name}")


def fail(name: str, detail: str) -> None:
    global passed, failed
    failed += 1
    print(f"  [FAIL] {name}: {detail}")


def find_blocks(doc: dict) -> list:
    """Return all blocks from a JSON AST document."""
    return doc.get("blocks", [])


def figure_has_image_with_width(
    figure_block: dict, width_val: str = r"\columnwidth"
) -> bool:
    """Check a Figure block contains an Image with a given width attribute."""
    caption, labels, contents = figure_block["c"]
    for inner in contents:
        inlines = inner.get("c", []) if inner["t"] in ("Plain", "Para") else []
        for il in inlines:
            if il["t"] == "Image":
                _, _, kvs = il["c"][0]
                for k, v in kvs:
                    if k == "width" and width_val in v:
                        return True
    return False


def div_has_span_with_image(div_block: dict, span_class: str) -> bool:
    """Check a Div block contains a Span with given class containing an Image."""
    attrs, contents = div_block["c"]
    for inner in contents:
        inlines = inner.get("c", []) if inner["t"] in ("Plain", "Para") else []
        for il in inlines:
            if il["t"] == "Span":
                span_attrs = il["c"][0]
                if span_class in span_attrs[1]:
                    for span_inner in il["c"][1]:
                        if isinstance(span_inner, dict) and span_inner["t"] == "Image":
                            return True
    return False


def assert_latex(name: str, input_path: Path, predicate) -> None:
    """Transform markdown → LaTeX via filter, re-parse LaTeX → JSON AST, assert."""
    cp = pandoc_transform(input_path, "latex")
    if cp.returncode != 0:
        fail(name, f"filter crashed (rc={cp.returncode}): {cp.stderr.strip()}")
        return
    doc = reparse_as_json(cp.stdout, "latex")
    if doc is None:
        fail(name, "re-parsing LaTeX output failed")
        return
    if predicate(doc):
        check(name)
    else:
        fail(name, "AST predicate returned False")


def assert_html(name: str, input_path: Path, predicate) -> None:
    """Transform markdown → HTML via filter, parse DOM with BeautifulSoup, assert."""
    cp = pandoc_transform(input_path, "html")
    if cp.returncode != 0:
        fail(name, f"filter crashed (rc={cp.returncode}): {cp.stderr.strip()}")
        return
    soup = BeautifulSoup(cp.stdout, "html.parser")
    if predicate(soup):
        check(name)
    else:
        fail(name, "DOM predicate returned False")


def assert_exit(name: str, input_path: Path, expected_rc: int = 83) -> None:
    """Assert filter exits with a specific non-zero code (crash test)."""
    cp = pandoc_transform(input_path, "latex")
    if cp.returncode == expected_rc:
        check(name)
    else:
        stderr = cp.stderr.strip() or "(none)"
        fail(name, f"expected rc={expected_rc}, got rc={cp.returncode}: {stderr}")


def test_standalone_template() -> None:
    tpl = HERE.parent / "templates" / "standalone-tikz.tex"
    if tpl.exists():
        check("template file exists")
    else:
        fail("template file exists", f"not found at {tpl}")


def test_svg_directory() -> None:
    d = Path(os.environ.get("FIGURES_DIR", Path.home() / "figures")) / "rendered"
    d.mkdir(parents=True, exist_ok=True)
    if d.is_dir():
        check("SVG directory exists")
    else:
        fail("SVG directory exists", f"cannot create {d}")


def test_tikzcd_latex() -> None:
    """LaTeX output: Figure block with Image[width=\\columnwidth]."""
    path = FIXTURES / "tikzcd" / "input.md"

    def check_ast(doc):
        return any(
            b["t"] == "Figure" and figure_has_image_with_width(b)
            for b in find_blocks(doc)
        )

    assert_latex("Figure > Image[width=\\columnwidth]", path, check_ast)


def test_tikzcd_html() -> None:
    """HTML output: Div[text-align:center] > Span.tikzcd > Image."""
    path = FIXTURES / "tikzcd" / "input.md"

    def check_dom(soup):
        div = soup.find("div", style="text-align:center;")
        if not div:
            return False
        span = div.find("span", class_="tikzcd")
        if not span:
            return False
        return span.find("svg") is not None

    assert_html("div.center > span.tikzcd > svg", path, check_dom)


def test_tikzpicture_latex() -> None:
    """LaTeX output: Figure block with Image[width=\\columnwidth]."""
    path = FIXTURES / "tikzpicture" / "input.md"

    def check_ast(doc):
        return any(
            b["t"] == "Figure" and figure_has_image_with_width(b)
            for b in find_blocks(doc)
        )

    assert_latex("Figure > Image[width=\\columnwidth]", path, check_ast)


def test_tikzpicture_html() -> None:
    """HTML output: Div[text-align:center] > Span.tikzpic > svg."""
    path = FIXTURES / "tikzpicture" / "input.md"

    def check_dom(soup):
        div = soup.find("div", style="text-align:center;")
        if not div:
            return False
        span = div.find("span", class_="tikzpic")
        if not span:
            return False
        return span.find("svg") is not None

    assert_html("div.center > span.tikzpic > svg", path, check_dom)


def test_fenced_div_latex() -> None:
    """Fenced div with tikzcd: filter processes nested RawBlock, same as top-level."""
    path = FIXTURES / "fenced-div" / "input.md"

    def check_ast(doc):
        return any(
            b["t"] == "Figure" and figure_has_image_with_width(b)
            for b in find_blocks(doc)
        )

    assert_latex("Figure > Image[width=\\columnwidth]", path, check_ast)


def test_fenced_div_html() -> None:
    """Fenced div with tikzcd: produces <svg> (filter processes nested RawBlocks)."""
    path = FIXTURES / "fenced-div" / "input.md"

    def check_dom(soup):
        return soup.find("svg") is not None

    assert_html("contains <svg>", path, check_dom)


def test_multiple_blocks_latex() -> None:
    """Two tikz blocks in one document → 2 Figure blocks."""
    path = FIXTURES / "multiple-blocks" / "input.md"

    def check_ast(doc):
        figures = [
            b
            for b in find_blocks(doc)
            if b["t"] == "Figure" and figure_has_image_with_width(b)
        ]
        return len(figures) == 2

    assert_latex("2 Figure blocks with Image", path, check_ast)


def test_multiple_blocks_html() -> None:
    """Two tikz blocks → 2 <svg> elements."""
    path = FIXTURES / "multiple-blocks" / "input.md"

    def check_dom(soup):
        return len(soup.find_all("svg")) == 2

    assert_html("2 <svg> elements", path, check_dom)


def test_tikzcode_latex() -> None:
    """```tikz code block: Figure with Image[width=\\columnwidth]."""
    path = FIXTURES / "tikzcode" / "input.md"

    def check_ast(doc):
        figures = [
            b
            for b in find_blocks(doc)
            if b["t"] == "Figure" and figure_has_image_with_width(b)
        ]
        return len(figures) == 1

    assert_latex("1 Figure block, python block not compiled", path, check_ast)


def test_tikzcode_html() -> None:
    """```tikz code block: Div > Span.tikzcode > svg."""
    path = FIXTURES / "tikzcode" / "input.md"

    def check_dom(soup):
        div = soup.find("div", style="text-align:center;")
        if not div:
            return False
        span = div.find("span", class_="tikzcode")
        if not span:
            return False
        return span.find("svg") is not None

    assert_html("div.center > span.tikzcode > svg", path, check_dom)


def test_tikz_snippet_html() -> None:
    """A fenced TikZ snippet uses the shared standalone template."""
    path = FIXTURES / "tikz-snippet" / "input.md"

    def check_dom(soup):
        span = soup.find("span", class_="tikzcode")
        return span is not None and span.find("svg") is not None

    assert_html("fenced TikZ snippet produces svg", path, check_dom)


TIKZJAX_EXAMPLES = [
    "plot",
    "circuitikz",
    "pgfplots",
    "chemfig",
]


def test_tikzjax_examples_latex() -> None:
    """All obsidian-tikzjax examples produce Figure with Image."""
    for name in TIKZJAX_EXAMPLES:
        path = FIXTURES / name / "input.md"

        def check_ast(doc):
            return any(
                b["t"] == "Figure" and figure_has_image_with_width(b)
                for b in find_blocks(doc)
            )

        assert_latex(f"{name}: Figure > Image", path, check_ast)


def test_tikzjax_examples_html() -> None:
    """All obsidian-tikzjax examples produce Div > Span.tikzcode > svg."""
    for name in TIKZJAX_EXAMPLES:
        path = FIXTURES / name / "input.md"

        def check_dom(soup):
            div = soup.find("div", style="text-align:center;")
            if not div:
                return False
            span = div.find("span", class_="tikzcode")
            if not span:
                return False
            return span.find("svg") is not None

        assert_html(f"{name}: div.center > span.tikzcode > svg", path, check_dom)


def test_tikzcd_complex_labels_html() -> None:
    """Complex labels with \\mathrm, ^{}, \\text{} produce valid SVG."""
    path = FIXTURES / "tikzcd-complex-labels" / "input.md"

    def check_dom(soup):
        div = soup.find("div", style="text-align:center;")
        if not div:
            return False
        span = div.find("span", class_="tikzcd")
        if not span:
            return False
        svg = span.find("svg")
        if not svg:
            return False
        glyphs = svg.find_all("g", id=True)
        return len(glyphs) > 10

    assert_html(
        "complex labels: div.center > span.tikzcd > svg with glyphs", path, check_dom
    )


def test_tikzcd_complex_labels_latex() -> None:
    """Complex labels with \\mathrm, ^{}, \\text{} produce raw LaTeX output."""
    path = FIXTURES / "tikzcd-complex-labels" / "input.md"

    def check_raw(cp):
        return "\\includesvg" in cp.stdout

    cp = pandoc_transform(path, "latex")
    if cp.returncode != 0:
        fail(
            "complex labels: raw LaTeX output",
            f"filter crashed (rc={cp.returncode}): {cp.stderr.strip()}",
        )
        return
    if check_raw(cp):
        check("complex labels: raw LaTeX contains \\includesvg")
    else:
        fail("complex labels: raw LaTeX output", "no \\includesvg found in output")


def test_cache_only() -> None:
    """TIKZ_CACHE_ONLY=1 never compiles: a miss fails with a marker, a hit renders."""
    with tempfile.TemporaryDirectory() as work:
        cache = Path(work) / "cache"
        source = Path(work) / "input.md"
        source.write_text(
            f"\\begin{{tikzcd}} X_{{{uuid.uuid4().hex}}} \\ar[r] & Y \\end{{tikzcd}}\n"
        )
        only = {**os.environ, "SVG_DIR": str(cache), "TIKZ_CACHE_ONLY": "1"}
        cp = pandoc_transform(source, "html", only)
        if (
            cp.returncode != 0
            and "[tikzcd-cache-miss]" in cp.stderr
            and not list(cache.glob("*.svg"))
        ):
            check("cache-only miss fails with a marker and compiles nothing")
        else:
            fail(
                "cache-only miss fails with a marker and compiles nothing",
                f"rc={cp.returncode}, svgs={list(cache.glob('*.svg'))}: {cp.stderr.strip()}",
            )
        compiled = pandoc_transform(
            source, "html", {**os.environ, "SVG_DIR": str(cache)}
        )
        cp = pandoc_transform(source, "html", only)
        if compiled.returncode == 0 and cp.returncode == 0 and "<svg" in cp.stdout:
            check("cache-only hit renders the cached figure")
        else:
            fail(
                "cache-only hit renders the cached figure",
                f"rc={compiled.returncode}/{cp.returncode}: {cp.stderr.strip()}",
            )


def test_lookup_record() -> None:
    """TIKZ_INPUT_LOOKUPS_FILE gets each step of an \\input lookup; without it nothing is written."""
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        document = root / "doc" / "input.md"
        figure = root / "figures" / "tikz" / "subfolder" / "shared.tikz"
        record = root / "lookups.jsonl"
        document.parent.mkdir()
        figure.parent.mkdir(parents=True)
        (root / "figures" / "tikz" / "other").mkdir()
        body = f"\\begin{{tikzpicture}}\n\\node {{{uuid.uuid4().hex}}};\n\\end{{tikzpicture}}\n"
        figure.write_text(body)
        document.write_text("\\input{shared.tikz}\n")
        env = {
            **os.environ,
            "PANDOC_DOC_PATH": str(document),
            "FIGURES_SOURCE_DIR": str(root / "figures"),
            "SVG_DIR": str(root / "cache"),
        }
        plain = pandoc_transform(document, "html", env)
        if plain.returncode == 0 and "<svg" in plain.stdout and not record.exists():
            check("no lookup record without the variable")
        else:
            fail(
                "no lookup record without the variable",
                f"rc={plain.returncode}, record={record.exists()}: {plain.stderr.strip()}",
            )
        recorded = pandoc_transform(
            document, "html", {**env, "TIKZ_INPUT_LOOKUPS_FILE": str(record)}
        )
        steps = (
            [json.loads(line) for line in record.read_text().splitlines()]
            if record.exists()
            else []
        )
        expected = [
            {
                "lookup": "file",
                "path": str(document.parent / "shared.tikz"),
                "exists": False,
            },
            {"lookup": "file", "path": str(figure), "exists": True},
            {
                "lookup": "read",
                "path": str(figure),
                "sha1": hashlib.sha1(body.encode()).hexdigest(),
            },
        ]
        listed = [
            sorted(step["entries"].split("/"))
            for step in steps
            if step["lookup"] == "directory"
            and step["path"] == str(root / "figures" / "tikz")
            and step["exists"]
        ]
        if (
            recorded.returncode == 0
            and recorded.stdout == plain.stdout
            and recorded.stderr == plain.stderr
            and all(step in steps for step in expected)
            and listed
            and all(entries == ["other", "subfolder"] for entries in listed)
        ):
            check(
                "lookup record holds the tested paths, the listed folder and the read file"
            )
        else:
            fail(
                "lookup record holds the tested paths, the listed folder and the read file",
                f"rc={recorded.returncode}, steps={steps}: {recorded.stderr.strip()}",
            )


def test_bad_tikz_crashes() -> None:
    """Invalid tikz must fail loudly and carry the actual lualatex transcript."""
    path = FIXTURES / "bad-tikz" / "input.md"
    cp = pandoc_transform(path, "latex")
    if cp.returncode == 83:
        check("crashes on invalid tikz")
    else:
        fail(
            "crashes on invalid tikz",
            f"expected rc=83, got rc={cp.returncode}: {cp.stderr.strip() or '(none)'}",
        )

    if (
        "[tikzcd-latex-log-begin]" in cp.stderr
        and "Undefined control sequence" in cp.stderr
        and "[tikzcd-latex-log-end]" in cp.stderr
    ):
        check("invalid tikz forwards the real lualatex log")
    else:
        fail(
            "invalid tikz forwards the real lualatex log",
            f"compiler transcript missing from stderr: {cp.stderr[-1200:]}",
        )


def main() -> None:
    tests = [
        (
            "infrastructure",
            [
                test_standalone_template,
                test_svg_directory,
            ],
        ),
        (
            "tikzcd",
            [
                test_tikzcd_latex,
                test_tikzcd_html,
            ],
        ),
        (
            "tikzpicture",
            [
                test_tikzpicture_latex,
                test_tikzpicture_html,
            ],
        ),
        (
            "fenced div with tikzcd",
            [
                test_fenced_div_latex,
                test_fenced_div_html,
            ],
        ),
        (
            "multiple blocks",
            [
                test_multiple_blocks_latex,
                test_multiple_blocks_html,
            ],
        ),
        (
            "tikz code block (```tikz)",
            [
                test_tikzcode_latex,
                test_tikzcode_html,
                test_tikz_snippet_html,
            ],
        ),
        (
            "cache-only mode",
            [
                test_cache_only,
            ],
        ),
        (
            "lookup record",
            [
                test_lookup_record,
            ],
        ),
        (
            "crash handling",
            [
                test_bad_tikz_crashes,
            ],
        ),
        (
            "tikz code block (obsidian-tikzjax examples)",
            [
                test_tikzjax_examples_latex,
                test_tikzjax_examples_html,
            ],
        ),
        (
            "complex labels (math in node labels)",
            [
                test_tikzcd_complex_labels_latex,
                test_tikzcd_complex_labels_html,
            ],
        ),
    ]

    for group_name, group_tests in tests:
        print(f"\n=== {group_name} ===")
        for t in group_tests:
            t()

    total = passed + failed
    print(f"\n{'=' * 50}")
    print(f"  {passed}/{total} passed, {failed} failed")
    sys.exit(1 if failed > 0 else 0)


if __name__ == "__main__":
    main()
