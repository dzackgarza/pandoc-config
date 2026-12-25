"""Integration acceptance for the real TeX4ht-based extract-ref recipe."""
from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


@unittest.skipUnless(all(shutil.which(x) for x in ('make4ht', 'pandoc', 'just')), 'TeX4ht toolchain unavailable')
class ExtractRefAcceptance(unittest.TestCase):
    def test_theorem_bibtex_and_internal_links(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paper = root / 'paper'
            paper.mkdir()
            (paper / 'main.tex').write_text(
                '\\documentclass{article}\n'
                '\\usepackage{hyperref}\n'
                '\\newtheorem{theorem}{Theorem}[section]\n'
                '\\begin{document}\n\\section{Introduction}\n'
                '\\begin{theorem}\\label{thm:first}A theorem.\\end{theorem}\n'
                'By \\cite{sample}, see Theorem~\\ref{thm:first}.\n'
                '\\bibliographystyle{plain}\n\\bibliography{refs}\n'
                '\\end{document}\n'
            )
            (paper / 'refs.bib').write_text(
                '@article{sample,author={Doe, Jane},title={A paper},journal={Journal},year={2020}}\n'
            )
            result = subprocess.run(
                ['just', '--justfile', str(REPO / 'justfile'), 'extract-ref', 'paper', 'main'],
                cwd=root, capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            output = (root / 'knowledge/papers/paper.md').read_text()
            for expected in ('Introduction', 'Theorem', 'A theorem.', 'Jane Doe', '[1](#Xsample)', '[1.1](#theorem.1.1)'):
                self.assertIn(expected, output)

    def test_missing_source_is_fatal_and_does_not_publish(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'paper').mkdir()
            result = subprocess.run(
                ['just', '--justfile', str(REPO / 'justfile'), 'extract-ref', 'paper', 'main'],
                cwd=root, capture_output=True, text=True,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Missing source', result.stderr + result.stdout)
            self.assertFalse((root / 'knowledge/papers/paper.md').exists())

    def test_tikz_svg_asset_is_published_and_nested_macro_expanded(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paper = root / 'paper'
            paper.mkdir()
            (paper / 'main.tex').write_text(
                '\\documentclass{article}\n'
                '\\usepackage{tikz-cd}\n'
                '\\newcommand{\\pair}[2]{(#1,#2)}\n'
                '\\begin{document}\n\\section{Diagrams}\n'
                '\\pair{\\pair{a}{b}}{c}\n'
                '\\begin{tikzcd} A \\arrow[r] & B \\end{tikzcd}\n'
                '\\end{document}\n'
            )
            result = subprocess.run(
                ['just', '--justfile', str(REPO / 'justfile'), 'extract-ref', 'paper', 'main'],
                cwd=root, capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            output = (root / 'knowledge/papers/paper.md').read_text()
            self.assertIn('((a,b),c)', output)
            self.assertIn('paper.assets/main0x.svg', output)
            self.assertIn('<svg', (root / 'knowledge/papers/paper.assets/main0x.svg').read_text())
