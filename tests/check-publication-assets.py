"""A stale export and a modified publication copy have different meanings."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from runpy import run_path
from shutil import copyfile
import subprocess
from tempfile import TemporaryDirectory

module = run_path(str(Path(__file__).resolve().parents[1] / "bin/publication-assets.py"))
assets = module["assets"]
with TemporaryDirectory() as directory:
    home = Path(directory)
    output = home / "assets"
    output.mkdir()
    root = Path(__file__).resolve().parents[1]
    generator = home / module["GENERATOR"]
    generator.parent.mkdir()
    copyfile(root / module["GENERATOR"], generator)
    manifest = home / module["MANIFEST"]
    manifest.parent.mkdir(parents=True)
    manifest.write_text("fixture.tex\n")
    source = manifest.parent / "fixture.tex"
    source.write_text(r"\newcommand{\fixture}{A}" + "\n")
    bib = home / "bib/references.bib"
    bib.parent.mkdir()
    bib.write_text("@book{example, title={Original}}")
    export = home / "templates/css/mathjax-macros.html"
    export.parent.mkdir(parents=True)
    subprocess.run(["uv", "run", "--offline", "--project", root, generator,
                    "--out-dir", home / "build", "--html", export], check=True)
    original = export.read_bytes()
    assets("refresh", output, home)
    receipt = (output / "pandoc-pins.json").read_bytes()
    source.write_text(r"\newcommand{\fixture}{B}" + "\n")
    log = StringIO()
    with redirect_stdout(log):
        assets("verify", output, home)
    assert f"MathJax input changed: {source}" in log.getvalue()
    try:
        assets("refresh", output, home)
    except ValueError as error:
        assert "stale" in str(error)
    else:
        raise AssertionError("refresh accepted a stale MathJax projection")
    assert (output / "pandoc-pins.json").read_bytes() == receipt
    export.write_text("updated")
    assets("verify", output, home)
    macro = output / "mathjax-macros.html"
    assert macro.read_bytes() == original
    macro.rename(output / "saved")
    try:
        assets("verify", output, home)
    except ValueError as error:
        assert "cannot supply publication pin" in str(error)
    else:
        raise AssertionError("restored a changed export")
    export.write_bytes(original)
    assets("verify", output, home)
    assert macro.read_bytes() == original
    macro.write_text("altered")
    try:
        assets("verify", output, home)
    except ValueError as error:
        assert "differs from its publication pin" in str(error)
    else:
        raise AssertionError("changed publication copy accepted")
