#!/usr/bin/env bash
# The label of a citation in HTML and Word is the one that biblatex and biber
# print in the PDF, also after a change of the biblatex options in styles/.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH="$(mktemp -d -t citation-labels-XXXXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT
cd "$SCRATCH"
export XDG_CACHE_HOME="$SCRATCH/cache"

cat > works.bib <<'EOF'
@article{geer, author={van der Geer, Gerard and Katsura, T.}, title={A}, journal={J}, date={1998}}
@book{sga, author={Short, A.}, shorthand={SGA1}, title={B}, date={1971}}
@article{four, author={Bach, A. and Cohn, B. and Dold, C. and Eells, D.}, title={C}, journal={J}, date={2001-05}}
@article{zeta, author={Dup, A.}, title={Zeta}, journal={J}, date={2010}}
@article{alpha, author={Dup, A.}, title={Alpha}, journal={J}, date={2010}}
EOF
echo '[@geer] [@sga] [@four] [@zeta] [@alpha]' > works.md
cat > works.tex <<'EOF'
\documentclass{article}
\usepackage{dzg-unified}
\addbibresource{works.bib}
\begin{document}
\cite{geer} \cite{sga} \cite{four} \cite{zeta} \cite{alpha}
\end{document}
EOF

labels() { tr '\n' ' ' | grep -oE '\[[^][ ]+\]' | head -5 | tr '\n' ' '; }

# The labels of the three outputs with the setup of the tree $1.
outputs() {
  local styles="$1/styles" filter="$1/filters/citation-labels.lua"
  local export=(pandoc works.md --bibliography=works.bib --csl="$1/csl/alpha-preview.csl"
    --lua-filter="$filter" --citeproc)
  rm -rf pdf
  TEXINPUTS=".:$styles//:$1//:" latexmk -norc -pdf -interaction=nonstopmode -halt-on-error \
    -outdir=pdf works.tex > latexmk.log 2>&1 || { cat latexmk.log >&2; exit 1; }
  PDF="$(pdftotext -layout pdf/works.pdf - | labels)"
  HTML="$("${export[@]}" --to=html | sed 's/<[^>]*>//g' | labels)"
  "${export[@]}" --output=works.docx
  WORD="$(pandoc works.docx --to=plain --wrap=none | labels)"
}

FAILURES=0
check() {
  if [ "$2" = "$3" ]; then
    echo "  ✅ $1: $3"
  else
    echo "  ❌ $1: $3 (expected $2)"
    FAILURES=$((FAILURES + 1))
  fi
}

echo "[1/2] the options of the repository"
outputs "$REPO"
check "PDF" "[GK98] [SGA1] [Bac+01] [Dup10b] [Dup10a] " "$PDF"
check "HTML" "$PDF" "$HTML"
check "Word" "$PDF" "$WORD"

echo "[2/2] another number of names in a label"
mkdir changed
cp -r "$REPO"/{styles,filters,csl} changed/
sed -i 's/style=alphabetic/style=alphabetic,maxalphanames=4/' $(grep -rl 'style=alphabetic' changed/styles)
outputs "$SCRATCH/changed"
check "PDF" "[GK98] [SGA1] [BCDE01] [Dup10b] [Dup10a] " "$PDF"
check "HTML" "$PDF" "$HTML"
check "Word" "$PDF" "$WORD"

exit "$FAILURES"
