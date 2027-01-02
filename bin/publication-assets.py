"""Pin authored resources by content. Publication verifies the pins offline."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path
from tempfile import NamedTemporaryFile, TemporaryDirectory

SOURCES = ("bib/references.bib", "templates/css/mathjax-macros.html")
GENERATOR = "bin/generate-mathjax-config.py"
MANIFEST = "styles/macros/mathjax-sources.txt"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def replace(path, data):
    with NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        stream.write(data)
    temporary = Path(stream.name)
    temporary.chmod(0o644)
    temporary.replace(path)


def snapshot(home, inputs):
    with TemporaryDirectory() as tmp:
        report = Path(tmp) / "sources.json"
        subprocess.run(["uv", "run", "--offline", "--project", str(Path(__file__).resolve().parents[1]),
                        str(home / GENERATOR), "--out-dir", tmp, "--source-receipt", str(report)],
                       stdout=subprocess.DEVNULL, check=True)
        if (Path(tmp) / "mathjax-macros.html").read_bytes() != inputs[SOURCES[1]]:
            raise ValueError(f"{home / SOURCES[1]} is stale. Regenerate the MathJax export before refresh.")
        return {
            "outputs": {key: digest(value) for key, value in inputs.items()},
            "mathjax": json.loads(report.read_text()),
            "bibliography": "Better BibTeX export for the Quarto book",
        }


def assets(action, directory, home):
    receipt = directory / "pandoc-pins.json"
    if receipt.is_symlink():
        raise ValueError(f"Refusing symlink {receipt}")
    if action == "refresh":
        inputs = {name: (home / name).read_bytes() for name in SOURCES}
        record = snapshot(home, inputs)
        for name in SOURCES:
            target = directory / Path(name).name
            if target.is_symlink():
                raise ValueError(f"Refusing to replace symlink {target}")
            if target.exists():
                old = target.read_bytes()
                if old != inputs[name]:
                    backup = Path.home() / ".local/state/pandoc/publication-assets" / digest(old)
                    backup.parent.mkdir(parents=True, exist_ok=True)
                    replace(backup, old)
                    print(f"Archived {target} at {backup}")
        for name, content in inputs.items():
            target = directory / Path(name).name
            if not target.exists() or target.read_bytes() != content:
                replace(target, content)
        replace(receipt, (json.dumps(record, indent=2) + "\n").encode())
    record = json.loads(receipt.read_text())
    pins = record["outputs"]
    if set(pins) != set(SOURCES):
        raise ValueError(f"{receipt}: unexpected set of publication assets")
    provenance = record["mathjax"]["inputs"]
    if not {GENERATOR, MANIFEST} < set(provenance):
        raise ValueError(f"{receipt}: incomplete MathJax provenance")
    for name, expected in provenance.items():
        source = home / name
        if not source.resolve().is_relative_to(home.resolve()):
            raise ValueError(f"{receipt}: invalid source path {name}")
        if not source.is_file():
            print(f"MathJax input unavailable: {source}")
        elif digest(source.read_bytes()) != expected:
            print(f"MathJax input changed: {source}")
    for name, expected in pins.items():
        target = directory / Path(name).name
        if not target.exists() and not target.is_symlink():
            source = home / name
            data = source.read_bytes()
            if digest(data) != expected:
                raise ValueError(f"{source} cannot supply publication pin {expected}")
            replace(target, data)
        if target.is_symlink() or digest(target.read_bytes()) != expected:
            raise ValueError(f"{target} differs from its publication pin in {receipt}")
        live = home / name
        status = "unavailable" if not live.is_file() else (
            "current" if digest(live.read_bytes()) == expected else "changed")
        print(f"publication {target} sha256={expected}  live {live} {status}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["verify", "refresh"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    assets(args.action, args.directory, Path.home() / ".pandoc")
