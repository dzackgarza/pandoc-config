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
import time
import uuid
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

from bs4 import BeautifulSoup

HERE = Path(__file__).resolve().parent
FILTER = HERE.parent / "filters" / "tikzcd.lua"
FIXTURES = HERE / "fixtures"

passed = 0
failed = 0


def pandoc_transform(
    input_path: Path,
    to_fmt: str,
    env: dict[str, str] | None = None,
    cwd: Path | None = None,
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
        cwd=cwd,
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


def test_blocks_latex() -> None:
    """A top-level tikzcd and a tikzpicture inside a div → 2 Figure blocks with Image[width=\\columnwidth]."""
    path = FIXTURES / "multiple-blocks" / "input.md"

    def check_ast(doc):
        figures = [
            b
            for b in find_blocks(doc)
            if b["t"] == "Figure" and figure_has_image_with_width(b)
        ]
        return len(figures) == 2

    assert_latex("2 Figure blocks with Image[width=\\columnwidth]", path, check_ast)


def test_blocks_html() -> None:
    """HTML output: each block is a centered Div > Span.<kind> > svg, the second inside its div."""
    path = FIXTURES / "multiple-blocks" / "input.md"

    def check_dom(soup):
        centered = 'div[style="text-align:center;"] > span'
        diagram = soup.select(f"{centered}.tikzcd svg")
        drawing = soup.select(f"div.definition {centered}.tikzpic svg")
        return (
            len(soup.find_all("svg")) == 2
            and len(diagram) == 1
            and len(diagram[0].find_all("g", id=True)) > 10
            and len(drawing) == 1
        )

    assert_html(
        "tikzcd with the glyphs of its labels, tikzpicture inside its div",
        path,
        check_dom,
    )


def test_tikzcode_latex() -> None:
    """```tikz code block with circuitikz, pgfplots and chemfig: Figure with Image[width=\\columnwidth]."""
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


def test_cache_only() -> None:
    """TIKZ_CACHE_ONLY=1 never compiles: a miss fails with a marker, a hit renders.

    The folder of the document and the cache have a space in their path."""
    with tempfile.TemporaryDirectory(prefix="tikz filter ") as work:
        cache = Path(work) / "figure cache" / "rendered"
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
            source, "html", {**os.environ, "SVG_DIR": str(cache)}, Path(work)
        )
        figures = [list(cache.glob(f"dzgtikz-*.{kind}")) for kind in ("svg", "pdf")]
        if compiled.returncode == 0 and "<svg" in compiled.stdout and all(figures):
            check("SVG and PDF are written to a cache path with a space")
        else:
            fail(
                "SVG and PDF are written to a cache path with a space",
                f"rc={compiled.returncode}, figures={figures}: {compiled.stderr.strip()}",
            )
        folders = sorted(p.name for p in Path(work).iterdir() if p.is_dir())
        if folders == ["figure cache"]:
            check("the filter makes no folder of its own in the working directory")
        else:
            fail(
                "the filter makes no folder of its own in the working directory",
                str(folders),
            )
        cp = pandoc_transform(source, "html", only)
        if compiled.returncode == 0 and cp.returncode == 0 and "<svg" in cp.stdout:
            check("cache-only hit renders the cached figure")
        else:
            fail(
                "cache-only hit renders the cached figure",
                f"rc={compiled.returncode}/{cp.returncode}: {cp.stderr.strip()}",
            )


def test_edit_input() -> None:
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        document = root / "input.md"
        document.write_text("")
        local = root / "shared.tikz"
        central = root / "figures" / local.name
        central.parent.mkdir()
        central.write_text("central")
        env = {
            **os.environ,
            "PANDOC_DOC_PATH": str(document),
            "FIGURES_SOURCE_DIR": str(central.parent),
            "TIKZ_EDIT_INPUT": local.name,
        }
        for expected in (central, local, central):
            if expected == local:
                local.write_text("nearer")
            elif local.exists():
                local.unlink()
            result = pandoc_transform(document, "plain", env)
            result.check_returncode()
            if json.loads(result.stdout) != str(expected):
                fail("edit selects the current figure", result.stdout)
                return
        central.unlink()
        missing = pandoc_transform(document, "plain", env)
        if missing.returncode == 0 or local.name not in missing.stderr:
            fail("edit reports the missing figure", missing.stderr)
            return
        check("edit follows nearer files and reports a missing figure")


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


def test_document_macros() -> None:
    """A figure draws the commands that the document defines before it."""
    fixture = FIXTURES / "document-macros" / "input.md"
    assert_html(
        "a raw and a fenced figure draw with the commands of the document",
        fixture,
        lambda soup: len(soup.find_all("svg")) == 2,
    )

    def one_figure(definition: str, body: str) -> str:
        return f"{definition}\n\n\\begin{{tikzcd}}\n{body}\n\\end{{tikzcd}}\n"

    def key(text: str) -> str:
        with tempfile.TemporaryDirectory() as work:
            source = Path(work) / "input.md"
            source.write_text(text)
            env = {**os.environ, "SVG_DIR": work, "TIKZ_CACHE_ONLY": "1"}
            stderr = pandoc_transform(source, "html", env).stderr
        return stderr.split("[tikzcd-cache-miss] ")[1].split()[0]

    used = r"\newcommand{\figname}{%s}"
    body = r"\figname & B"
    if key(one_figure(used % "A", body)) != key(one_figure(used % "C", body)):
        check("a changed command draws the figures that use it again")
    else:
        fail("a changed command draws the figures that use it again", "same key")
    other = r"\newcommand{\figother}{%s}"
    if key(one_figure(other % "A", "X & B")) == key(one_figure(other % "C", "X & B")):
        check("a changed command keeps the figures that do not use it")
    else:
        fail("a changed command keeps the figures that do not use it", "new key")

    late = "\\begin{tikzcd}\n\\figlate\n\\end{tikzcd}\n\n\\newcommand{\\figlate}{L}\n"
    with tempfile.TemporaryDirectory() as work:
        source = Path(work) / "input.md"
        source.write_text(late)
        cp = pandoc_transform(source, "latex", {**os.environ, "SVG_DIR": work})
    if "[tikzcd-figure-error] 2|Undefined control sequence.|" in cp.stderr:
        check("a command defined after the figure is unknown in it, as in TeX")
    else:
        fail("a command defined after the figure is unknown in it, as in TeX", cp.stderr[-600:])


@contextmanager
def loaded_template(work: str, env: dict[str, str]) -> Iterator[tuple[subprocess.Popen, dict[str, str]]]:
    """A TeX that has read the template, and the environment of its figure jobs."""
    with tempfile.TemporaryDirectory(dir=work) as folder:
        server = subprocess.Popen(
            ["pandoc", "lua", str(FILTER)],
            stdin=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env={**env, "TIKZ_TEX_SERVE": "1", "TIKZ_TEX_FOLDER": folder},
        )
        assert server.stderr is not None
        assert server.stderr.readline() == "[tikzcd-template-loaded]\n"
        yield server, {**env, "TIKZ_TEX_FOLDER": folder}
        server.communicate()


def figure_job(source: Path, env: dict[str, str]) -> subprocess.Popen:
    """Start the job of one figure."""
    job = subprocess.Popen(
        ["pandoc", "lua", str(FILTER)],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        env=env,
    )
    assert job.stdin is not None
    job.stdin.write(source.read_text())
    job.stdin.close()
    job.stdin = None
    return job


def figure_errors(stderr: str) -> list[str]:
    return [line for line in stderr.splitlines() if line.startswith("[tikzcd-figure-error]")]


def tex_processes(name: str) -> list[int]:
    """The processes of TeX that were started with a path that holds `name`."""
    found = subprocess.run(["pgrep", "-f", f"lualatex.*{name}"], capture_output=True, text=True)
    return [int(pid) for pid in found.stdout.split()]


def test_figure_job() -> None:
    """Jobs that share one TeX draw what the filter draws."""
    with tempfile.TemporaryDirectory(prefix="tikz job ") as work:
        source = Path(work) / "input.md"
        env = {**os.environ, "PANDOC_DOC_PATH": str(source)}
        sources = []
        for index, body in enumerate(
            [
                "\\figname{X} \\ar[r] & Y",
                # The commands of one figure are not there in another one.
                "\\gdef\\figname#1{Z} \\figname{X} \\ar[r] & \\label{one} Y",
                "\\figname{X} \\ar[d] \\\\ \\label{one} Z",
                "X & \\figunknown",
            ]
        ):
            sources.append(Path(work) / f"{index}.md")
            sources[-1].write_text(
                "\\DeclareMathOperator{\\figop}{Op}\n\n\\newcommand{\\figname}[1]{\\figop(#1)}\n\n"
                f"\\begin{{tikzcd}}\n{body}\n\\end{{tikzcd}}\n"
            )
        filtered = [
            pandoc_transform(one, "html", {**env, "SVG_DIR": f"{work}/filter"}) for one in sources
        ]
        with loaded_template(work, {**env, "SVG_DIR": f"{work}/job"}) as (_, shared):
            jobs = [figure_job(one, shared) for one in sources]
            results = [job.communicate() for job in jobs]
            if all("<svg" in out and out == run.stdout for (out, _), run in zip(results[:3], filtered)):
                check("figure jobs that share one TeX write the HTML of the filter")
            else:
                fail(
                    "figure jobs that share one TeX write the HTML of the filter",
                    "".join(err for _, err in results)[-600:],
                )
            found = figure_errors(results[3][1])
            if found and found == figure_errors(filtered[3].stderr):
                check("a figure job names the errors of the filter, with their lines")
            else:
                fail("a figure job names the errors of the filter, with their lines", str(found))

        if tex_processes(Path(work).name) == []:
            check("the TeX with the template ends with its input")
        else:
            fail("the TeX with the template ends with its input")


def test_stopped_figure_job() -> None:
    """A stopped job leaves no TeX behind, and a job outlives the template."""
    with tempfile.TemporaryDirectory(prefix="tikz stop ") as work:
        source = Path(work) / "input.md"
        source.write_text(
            f"\\begin{{tikzcd}}\n\\directlua{{while not lfs.attributes('{work}/go') do end}}A\n\\end{{tikzcd}}\n"
        )
        name = Path(work).name
        env = {**os.environ, "SVG_DIR": work, "PANDOC_DOC_PATH": str(source)}

        def wait_for(number: int) -> bool:
            end = time.monotonic() + 20
            while len(tex_processes(name)) != number and time.monotonic() < end:
                time.sleep(0.02)
            return len(tex_processes(name)) == number

        with loaded_template(work, env) as (server, shared):
            alone = len(tex_processes(name))
            job = figure_job(source, shared)
            began = wait_for(alone + 2)
            job.kill()
            job.communicate()
            if began and wait_for(alone):
                check("the TeX of a stopped figure job ends")
            else:
                fail("the TeX of a stopped figure job ends", str(tex_processes(name)))

            job = figure_job(source, shared)
            began = wait_for(alone + 2)
            server.kill()
            (Path(work) / "go").touch()
            stdout, stderr = job.communicate()
            if began and "<svg" in stdout and wait_for(0):
                check("a figure job goes on when the TeX with the template is stopped")
            else:
                fail("a figure job goes on when the TeX with the template is stopped", stderr[-600:])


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
            "tikzcd and tikzpicture blocks",
            [
                test_blocks_latex,
                test_blocks_html,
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
                test_edit_input,
                test_lookup_record,
            ],
        ),
        (
            "commands of the document",
            [
                test_document_macros,
            ],
        ),
        (
            "figure job",
            [
                test_figure_job,
                test_stopped_figure_job,
            ],
        ),
        (
            "crash handling",
            [
                test_bad_tikz_crashes,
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
