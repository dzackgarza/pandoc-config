#!/usr/bin/env bash
# test-cross-references.sh — the numbers of a document are those of its PDF.
#
# TeX counts in the PDF, and filters/cross-references.lua counts for HTML and
# the other writers by the rules in filters/authoring.json. Each template that
# a rule names compiles the same document, and the references of the HTML must
# read as the references of the PDF do.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH="$(mktemp -d -t pandoc-cross-references-XXXXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT
cp "$REPO/tests/fixtures/cross-references/numbers.md" "$REPO/tests/fixtures/cross-references/box.png" "$SCRATCH"
cd "$SCRATCH"
touch refs.bib

FAILURES=0

# One reference to a line: "KEY: words and number".
references() {
  tr -s '[:space:]\302\240' ' ' | grep -oE 'REF [^|]*\|' | sed -E 's/ *\|$//'
}

compare() {
  local template="$1"
  ZOTERO_GLOBAL_BIB="$SCRATCH/refs.bib" just --justfile "$REPO/justfile" compile-pandoc \
    numbers.md "${template%.tex}" "$REPO/templates/$template" >"$template.log" 2>&1 \
    || { tail -n 40 "$template.log"; return 1; }
  pdftotext -layout "${template%.tex}"-*.pdf - | references >"$template.pdf.txt"
  pandoc numbers.md --to=html --mathjax --wrap=none -M numbering-template="$template" \
    --lua-filter="$REPO/filters/cross-references.lua" \
    --lua-filter="$REPO/filters/convert_amsthm_envs.lua" -o "$template.html"
  pandoc "$template.html" --from=html --to=plain --wrap=none | references >"$template.html.txt"
  test -s "$template.pdf.txt" && diff "$template.pdf.txt" "$template.html.txt"
}

for template in research_draft.tex research_paper.tex ams-article.tex uga-dissertation.tex; do
  if compare "$template"; then
    echo "  ✅ $template: the references of the HTML are those of the PDF"
  else
    echo "  ❌ $template: PDF (<) and HTML (>) differ"
    FAILURES=$((FAILURES + 1))
  fi
done

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ $FAILURES check(s) failed"
  exit 1
fi
echo "✅ cross references"
