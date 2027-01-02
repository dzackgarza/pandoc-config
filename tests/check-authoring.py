"""Exercise the user filters and a supplied research book with real Pandoc and Quarto."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import os
import re
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
book = Path(sys.argv[1]).resolve()
language = json.loads((root / "filters/authoring.json").read_text())
rows = language["theorems"]
for style in ("environments.tex", "environments-arxiv.tex"):
    text = (root / "styles/macros" / style).read_text()
    environments = set(re.findall(r"^\\newtheorem\{([^}]+)\}", text, re.M))
    required = {row["divClass"] for row in rows} | set(language["numberedOnly"])
    assert required <= environments, (style, required - environments)
    assert not environments.intersection(language["proofEnvironments"].values())
examples = "\n\n".join(
    f'::: {{.{row["divClass"]} #{row["prefix"]}:fixture}}\nBody.\n:::\n\n@{row["prefix"]}:fixture'
    for row in rows
)
examples += "\n\n[@thm:fixture; @lem:fixture]\n\n[-@thm:fixture]\n\n[see @thm:fixture, (ii)]\n"
examples += "\n::: {.proof #thm:forbidden}\nBody\n:::\n"
examples += "\n::: {.note #note:a ref=note:b}\nNumbered note\n:::\n"
for alias in language["aliases"]:
    prefix = alias["prefix"]
    examples += f"\n::: {{.{prefix} #{prefix}:alias}}\nBody\n:::\n\n@{prefix}:alias\n"
latex = subprocess.check_output([
    "pandoc", "-f", "markdown", "-t", "latex", "--lua-filter", root / "filters/convert_amsthm_envs.lua"
], input=examples, text=True)
for row in rows:
    key = row["prefix"] + ":fixture"
    assert "\\begin{" + row["divClass"] + "}" in latex, key
    assert "\\label{" + key + "}" in latex and "\\cref{" + key + "}" in latex, key
assert "\\label{thm:forbidden}" not in latex and "(ii)" in latex
assert "\\begin{note}" in latex and "\\label{note:" not in latex
assert "\\cref{thm:fixture,lem:fixture}" in latex and "\\ref{thm:fixture}" in latex
for alias in language["aliases"]:
    key = alias["prefix"] + ":alias"
    assert "\\label{" + key + "}" in latex and "\\cref{" + key + "}" in latex
mixed = subprocess.check_output([
    "pandoc", "--biblatex", "-t", "latex", "--lua-filter", root / "filters/convert_amsthm_envs.lua"
], input="[@thm:a; @work; -@lem:b] [see @thm:c, (ii)]", text=True)
assert r"\cref{thm:a} \autocite{work} \ref{lem:b} see \cref{thm:c}, (ii)" in mixed, mixed
print("LaTeX families", len(rows), flush=True)

with TemporaryDirectory() as d:
    work = Path(d)
    (work / "_extensions").symlink_to(book / "_extensions")
    config = (book / "_quarto.yml").read_text().split("\ncustom-numbered-blocks:\n")[1]
    (work / "probe.qmd").write_text(
        "---\ntitle: Probe\nfilters:\n  - amsthm-refs\n  - amsthm-divs\n  - custom-numbered-blocks\n"
        "custom-numbered-blocks:\n" + config + "\n---\n\n" + examples
    )
    subprocess.run(["quarto", "render", "probe.qmd", "--to", "html"], cwd=work, check=True)
    html = (work / "probe.html").read_text()
    for alias in language["aliases"]:
        key = alias["prefix"] + ":alias"
        assert f'id="{key}"' in html and f'href="#{key}"' in html, key
    for row in rows:
        key = row["prefix"] + ":fixture"
        assert f'id="{key}"' in html and f'href="#{key}"' in html, (key, [line[:200] for line in html.splitlines() if key in line][:3])
    print("Quarto families", len(rows))

with TemporaryDirectory() as d:
    work = Path(d)
    filters = work / ".pandoc/filters"
    filters.mkdir(parents=True)
    for name in ["authoring.lua", "authoring.py", "citation-forms.lua"]:
        shutil.copy(root / "filters" / name, filters)
    rows.append(dict(prefix="trial", divClass="trialblock", displayName="Trial", group="result"))
    (filters / "authoring.json").write_text(json.dumps(language))
    forms = json.loads((root / "filters/citation-forms.json").read_text())
    next(form for form in forms if form["name"] == "stacks")["key"] = "Alternate"
    (filters / "citation-forms.json").write_text(json.dumps(forms))
    env = dict(os.environ, HOME=d)
    sys.path.insert(0, str(filters))
    import authoring
    assert "trial" in authoring.vocabulary()["theorem_families"]
    if len(sys.argv) > 2:
        projection = work / "authoring.generated.ts"
        projection.write_text(authoring.editor_source())
        subprocess.run(["bun", "-e", r"""
import assert from "node:assert/strict";
import { plugin } from "bun";
plugin({ name: "isolated catalog", setup(builder) {
  builder.onLoad({filter: /authoring\.generated\.ts$/}, async () =>
    ({loader: "ts", contents: await Bun.file(process.env.PROJECTION).text()}));
}});
const help = await import("./source/common/util/pandoc-quick-reference");
const refs = await import("./source/types/common/references");
assert.equal(refs.referenceFamilyOf("trial:x"), "trial");
assert.equal(refs.referenceFamilyOf("trials:x"), undefined);
assert.equal(refs.referenceFamilyDisplayName("trial"), "Trial");
assert.equal(help.THEOREM_CLASS_TO_PREFIX.trialblock, "trial");
assert(help.THEOREM_DIV_EXAMPLES.some(item =>
  item.label === "::: {.trialblock #trial:key}" && item.reference === "@trial:key"));
"""], cwd=sys.argv[2], env=dict(os.environ, PROJECTION=str(projection)), check=True)
        print("Editor reference classification and help")
    assert authoring.resolve("stacks-04WM").work == "Alternate"
    bib = work / "fixture.bib"
    bib.write_text("@book{Alternate, title={Fixture work}, year={2026}}\n")
    rendered = subprocess.check_output([
        "pandoc", "--lua-filter", filters / "citation-forms.lua", "--citeproc",
        "--bibliography", bib, "-t", "html",
    ], input="[@stacks-04WM; @stacks-02LS]", text=True)
    assert rendered.count('id="ref-Alternate"') == 1, rendered
    for tag in ("04WM", "02LS"):
        assert f'href="https://stacks.math.columbia.edu/tag/{tag}"' in rendered, rendered
    for target, script, expected in [
        ("latex", root / "filters/convert_amsthm_envs.lua", "\\cref{trial:x}"),
        ("native", book / "_extensions/local/amsthm-refs/amsthm-refs.lua", "longref"),
    ]:
        loader = work / "fixture.lua"
        loader.write_text(
            "local env = pandoc.system.environment()\n"
            f"env.HOME = {json.dumps(d)}\n"
            f"pandoc.system.with_environment(env, function() dofile({json.dumps(str(script))}) end)\n"
        )
        result = subprocess.check_output(["pandoc", "--biblatex", "--lua-filter", loader, "--lua-filter",
            filters / "citation-forms.lua", "-t", target], text=True, env=env,
            input="@trial:x\n\n[@stacks-04WM; @stacks-02LS] @stacks-04Wm @stacks-04WMX")
        for required in [expected, "Alternate", "tag/04WM", "tag/02LS", "stacks-04Wm", "stacks-04WMX"]:
            assert required in result, (required, result)
    sys.path.insert(0, str(book.parents[1] / "scripts"))
    original_home = os.environ["HOME"]
    os.environ["HOME"] = d
    from docs_literature_sources import SourceResolver
    from docs_literature_citations import Chapter
    from pandoc_authoring import authored_key, locator_url, resolve
    key = authored_key("stacks", "04WM")
    assert resolve(key).work == "Alternate"
    url = locator_url("Alternate", "Tag 04WM")
    assert url == resolve(key).url
    resolver = SourceResolver.__new__(SourceResolver)
    resolver.citations = {"Alternate": {"title": "Changed work"}}
    resolver.web = {url: {"fragment": "result"}}
    end, link, reason = resolver.resolve(key, key, "")
    assert link == url + "#result" and end["citation"]["title"] == "Changed work" and not reason
    html = '<div id="thm:x"><span class="citation" data-cites="Alternate">[1]</span></div>'
    chapter = Chapter(html, [{"block": "thm:x", "part": "statement", "work": key, "locator": "",
                              "links": [{"href": link, "label": "result"}]}])
    chapter.feed(html)
    assert not chapter.pending["thm:x", "statement"] and chapter.edits
    os.environ["HOME"] = original_home
    print("Synthetic family and changed work")

with TemporaryDirectory() as d:
    work = Path(d)
    central = work / "figures"
    central.mkdir()
    other = work / "other"
    other.mkdir()
    local = work / "diagram.tikz"
    fallback = central / local.name
    record = work / "lookups"
    env = dict(os.environ, PANDOC_DOC_PATH=str(work / "main.md"), FIGURES_SOURCE_DIR=str(central),
               TIKZ_INPUT_LOOKUPS_FILE=str(record), SVG_DIR=d)
    cmd = ["pandoc", "-f", "markdown", "--lua-filter", root / "filters/tikzcd.lua"]

    def check_selection(expected):
        selected = subprocess.check_output(cmd + ["-t", "plain"], env=dict(env, TIKZ_EDIT_INPUT=local.name),
                                           input="", text=True)
        assert Path(json.loads(selected)) == expected
        record.write_text("")
        run = subprocess.run(cmd + ["-t", "html"], env=env, capture_output=True, text=True,
                             input="```tikz\n\\input{diagram.tikz}\n```\n")
        events = [json.loads(line) for line in record.read_text().splitlines()]
        read = [Path(event["path"]) for event in events if event["lookup"] == "read"]
        assert read == [expected], (read, run.stderr)
        assert any(Path(e["path"]) == expected.parent / "nested.tikz" for e in events)

    fallback.write_text(r"\input{nested.tikz}")
    check_selection(fallback)
    local.write_text(fallback.read_text())
    check_selection(local)
    env["PANDOC_DOC_PATH"] = str(other / "main.md")
    check_selection(fallback)
    env["PANDOC_DOC_PATH"] = str(work / "main.md")
    local.rename(work / "old")
    check_selection(fallback)
    (work / "old").rename(local)
    check_selection(local)
    print("Edit and render agree across document roots, creation, deletion and recovery")
    if len(sys.argv) > 2:
        subprocess.run(["node", "--import", "tsx", root / "tests/check-tikz-edit.cjs", work, root],
                       cwd=sys.argv[2], check=True, timeout=60)
        print("Zettlr external editor file and resource arguments")
