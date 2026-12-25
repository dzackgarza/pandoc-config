#!/usr/bin/env python3
"""Repair TeX4ht theorem links using its own AUX label kind and HTML anchors.

TeX4ht sometimes links a theorem reference to its enclosing section even
though it emits the theorem's numbered anchor. No TeX source is interpreted.
"""
from __future__ import annotations

import argparse
import html
import re
from pathlib import Path

LABEL = re.compile(r'\\newlabel\{([^{}]+)\}.*?\{(theorem|definition|remark|equation|figure)\.[^{}]+\}\{\}')
REFERENCE = re.compile(r"(<a\s+href=['\"]#)([^'\"]+)(['\"][^>]*>)([^<]*)(<!--\s*tex4ht:ref:\s*([^\s]+)\s*-->)(</a>)", re.DOTALL)
ANCHOR = re.compile(r"\bid=['\"]([^'\"]+)['\"]")


def repair(text: str, aux: str) -> str:
    kinds = {match.group(1): match.group(2) for match in LABEL.finditer(aux)}
    anchors = set(ANCHOR.findall(text))

    def replace(match: re.Match[str]) -> str:
        before, old, middle, printed, comment, key, after = match.groups()
        kind = kinds.get(key)
        if kind is None:
            return match.group(0)
        number = html.unescape(re.sub(r'<[^>]+>', '', printed)).strip()
        candidates = [anchor for anchor in anchors if anchor == f'{kind}.{number}']
        if len(candidates) != 1:
            raise ValueError(f'Cannot identify unique {kind} anchor for {key}: {number}')
        return before + candidates[0] + middle + printed + comment + after

    return REFERENCE.sub(replace, text)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument('html', type=Path)
    parser.add_argument('aux', type=Path)
    args = parser.parse_args()
    original = args.html.read_text()
    repaired = repair(original, args.aux.read_text())
    args.html.write_text(repaired)


if __name__ == '__main__':
    main()
