#!/usr/bin/env python3
"""Publish converted Markdown and its TeX4ht assets without dangling links."""
from __future__ import annotations

import argparse
import os
import re
import shutil
import tempfile
from pathlib import Path
from urllib.parse import unquote, urlsplit

IMAGE = re.compile(r'(!\[[^\]]*\]\()([^\s)]+)(\))')


def publish(markdown: Path, build: Path, target: Path) -> None:
    text = markdown.read_text()
    assets: dict[str, Path] = {}

    def replace(match: re.Match[str]) -> str:
        original = match.group(2)
        parsed = urlsplit(original)
        if parsed.scheme or original.startswith(('#', '//', '/')):
            return match.group(0)
        path = unquote(parsed.path)
        candidate = (build / path).resolve()
        if not candidate.is_relative_to(build.resolve()) or not candidate.is_file():
            raise ValueError(f'Missing or unsafe image asset: {original}')
        assets[path] = candidate
        return match.group(1) + f'{target.stem}.assets/{Path(path).name}' + match.group(3)

    converted = IMAGE.sub(replace, text)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.extract-ref-', dir=target.parent) as staging:
        staging_dir = Path(staging)
        asset_dir = staging_dir / f'{target.stem}.assets'
        asset_dir.mkdir()
        for name, source in assets.items():
            shutil.copyfile(source, asset_dir / Path(name).name)
        staged_markdown = staging_dir / target.name
        staged_markdown.write_text(converted)
        if assets:
            final_assets = target.parent / asset_dir.name
            final_assets.mkdir(exist_ok=True)
            for file in asset_dir.iterdir():
                os.replace(file, final_assets / file.name)
        os.replace(staged_markdown, target)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('markdown', type=Path)
    parser.add_argument('build', type=Path)
    parser.add_argument('target', type=Path)
    args = parser.parse_args()
    publish(args.markdown, args.build, args.target)


if __name__ == '__main__':
    main()
