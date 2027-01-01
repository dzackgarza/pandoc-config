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

# A part of a document goes on with the counts of the document, and its
# references have the numbers that the document gives their targets.
CONTEXT='{"sections": [2, 1, 0, 0, 0], "counts": {"theorem": 3, "fig": 4},
  "scopes": {"theorem": "2.1", "fig": ""},
  "lastSection": {"kind": "subsec", "number": "2A", "count": 1, "scope": "2 2"},
  "targets": {"thm:before": {"kind": "theorem", "number": "1.7", "count": 7, "scope": "1", "place": 1}}}'
PART="$(printf '%s\n' 'See @thm:before and @lem:here.' '' '::: {.lemma #lem:here}' 'Statement.' ':::' '' '## Next {#sec:next}' '' 'See @sec:next.' \
  | pandoc --to=plain --wrap=none -M numbering-context="$CONTEXT" --lua-filter="$REPO/filters/cross-references.lua" \
  | tr '\302\240' ' ' | tr -s ' ' | grep See)"
if [ "$PART" = "See theorem 1.7 and lemma 2A.4.
See sec. 2B." ]; then
  echo "  ✅ a part of a document goes on with the numbers of the document"
else
  echo "  ❌ the numbers of a part of a document are: $PART"
  FAILURES=$((FAILURES + 1))
fi

# The paragraphs with nothing to number do not go through pandoc-crossref. The
# ones that it reads do: the caption beside a code block, a labelled formula
# after a note, and the text that the head of a theorem comes before.
EDGES="$(pandoc --to=plain --wrap=none --lua-filter="$REPO/filters/cross-references.lua" <<'MD' | tr '\302\240' ' ' | tr -s ' '
---
codeBlockCaptions: true
---

Listing: Before

```{#lst:before}
one
```

Text between.

```
two
```

: After {#lst:after}

Text^[A note.] and $$a$$ {#eq:late} a formula.

::: {.theorem #thm:text title="Title"}
Text alone.
:::

See @lst:before, @eq:late and @thm:text.
MD
)"
EDGES_MISSING=0
for line in "Listing 1: Before" "Listing 2: After" "Text between." "Theorem 0.1 (Title). Text alone." \
  "See lst. 1, eq. (1) and theorem 0.1."; do
  grep -qF -- "$line" <<<"$EDGES" || { echo "     no line: $line"; EDGES_MISSING=1; }
done
if [ "$EDGES_MISSING" -eq 0 ]; then
  echo "  ✅ each paragraph that pandoc-crossref reads goes through it"
else
  echo "  ❌ a paragraph that pandoc-crossref reads did not go through it:"
  echo "$EDGES"
  FAILURES=$((FAILURES + 1))
fi

if [ "$FAILURES" -gt 0 ]; then
  echo "❌ $FAILURES check(s) failed"
  exit 1
fi
echo "✅ cross references"
