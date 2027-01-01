#!/usr/bin/env bash
# test-compile-pandoc.sh — the single-file compile-pandoc recipe end to end:
# cross-references resolve, each file of PANDOC_BIB_SOURCE is a bibliography,
# and an export with an unresolved citation or a
# missing bibliography fails instead of writing a PDF.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH="$(mktemp -d -t pandoc-compile-XXXXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT
cd "$SCRATCH"

FAILURES=0
check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "  ✅ $desc"
  else
    echo "  ❌ $desc"
    FAILURES=$((FAILURES + 1))
  fi
}
export REPO
compile() {
  ZOTERO_GLOBAL_BIB="$1" just --justfile "$REPO/justfile" compile-pandoc "$2" "$3" >"$3.log" 2>&1
}

export -f compile

cat > refs.bib <<'EOF'
@article{FS86,
  author = {Friedman, Robert and Scattone, Francesco},
  title = {Type {III} degenerations of {K3} surfaces},
  journal = {Inventiones Mathematicae},
  volume = {83},
  year = {1986},
  pages = {1--39}
}

@misc{The25,
  title = {The {Stacks Project}},
  author = {{The Stacks project authors}},
  year = {2025}
}
EOF

cat > references.md <<'EOF'
| $n$ | rank |
|----:|-----:|
|   1 |   10 |

: Ranks. {#tbl:ranks}

$$ x = 1 $$ {#eq:one}

See @tbl:ranks and @eq:one, following [@FS86] and [@stacks-04WM].
EOF

echo "[1/8] cross-references and citations resolve"
check "export succeeds" compile "$SCRATCH/refs.bib" references.md resolved
check "table reference is numbered" \
  bash -c "pdftotext resolved-*.pdf - | grep -q 'See tbl. 1 and eq. (1)'"
check "citation is resolved" bash -c "pdftotext resolved-*.pdf - | grep -q 'FS86'"
check "a citation form cites its work and names the tag" \
  bash -c "pdftotext resolved-*.pdf - | grep -q 'The25.*Tag 04WM'"

echo "[2/8] an unknown citation key fails the export"
printf 'See [@NoSuchKey2099].\n' > unknown.md
check "export fails" bash -c "! compile '$SCRATCH/refs.bib' unknown.md unknown"
check "no PDF is written" bash -c "! ls unknown-*.pdf"
check "the failure names the key" grep -q "Citation 'NoSuchKey2099'" unknown.log
check "an author who asked for it gets the PDF" \
  bash -c "PANDOC_UNDEFINED_REFERENCES=warn compile '$SCRATCH/refs.bib' unknown.md wanted && ls wanted-*.pdf"
check "with a warning that names the key" \
  bash -c "grep -A1 'Undefined citations or references:' wanted.log | grep -q \"Citation 'NoSuchKey2099'\""

echo "[3/8] a missing bibliography fails the export before pandoc runs"
check "export fails" bash -c "! compile /nonexistent/refs.bib references.md nobib"
check "the failure names the file" grep -q "/nonexistent/refs.bib does not exist" nobib.log

echo "[4/8] each file of PANDOC_BIB_SOURCE is a bibliography of the export"
# Keys that no library of a workstation has: the export finds them only in
# these two files.
sed "s/@article{FS86,/@article{TwoFilesDegenerations,/" refs.bib > first.bib
cat > book.bib <<'EOF'
@book{TwoFilesPackings,
  author = {Conway, John H. and Sloane, Neil J. A.},
  title = {Sphere Packings, Lattices and Groups},
  publisher = {Springer},
  year = {1988}
}
EOF
mkdir chapter
printf 'Degenerations [@TwoFilesDegenerations] and packings [@TwoFilesPackings].\n' > chapter/two.md
check "export succeeds" bash -c "cd chapter && PANDOC_BIB_SOURCE='$SCRATCH/first.bib:$SCRATCH/book.bib' \
  just --justfile '$REPO/justfile' compile-pandoc two.md two > two.log 2>&1"
check "the citation of the first file is resolved" \
  bash -c "pdftotext chapter/two-*.pdf - | grep -q 'FS86'"
check "the citation of the second file is resolved" \
  bash -c "pdftotext chapter/two-*.pdf - | grep -q 'CS88'"
check "the folder of the document gets no bibliography link" bash -c "! test -e chapter/global.bib"

echo "[5/8] an empty PANDOC_BIB_SOURCE is an export without a bibliography; backslash-delimited math is math"
mkdir plain
printf 'Inline \\(x_i^2\\) and display\n\n\\[\n\\sum_{n \\ge 1} a_n\n\\]\n' > plain/plain.md
check "export succeeds" bash -c "cd plain && PANDOC_BIB_SOURCE='' \
  just --justfile '$REPO/justfile' compile-pandoc plain.md plain > plain.log 2>&1"
check "the tex source names no bibliography" bash -c "! grep -q addbibresource plain/.build_pandoc/output.tex"
check "inline math is typeset, not printed as (x_i^2)" \
  bash -c "pdftotext plain/plain-*.pdf - | grep -q Inline && ! pdftotext plain/plain-*.pdf - | grep -qF '(x_i^2)'"
check "the tex source holds math, not escaped parentheses" \
  grep -qF '\(x_i^2\)' plain/.build_pandoc/output.tex

echo "[6/8] what Pandoc writes for code, tables and marked text is defined in the template"
mkdir body
cat > body/body.md <<'EOF'
# Code

A ~~struck~~ and [underlined]{.underline} word, `print()`{.python}, $\{x \st y\}$
and a note.[^1]

[^1]: The note holds code.

    ```python
    in_a_note = 1
    ```

```python
plain = 1
```

```{#lst:code .python caption="Some code"}
def captioned(x):
    return x
```

See @lst:code.

+---------+-------+
| A       | B     |
+=========+=======+
| joined  | one   |
|         +-------+
|         | two   |
+---------+-------+
EOF
for template in research_draft.tex research_paper.tex koma-article.tex; do
  check "$template: export succeeds" bash -c "cd body && PANDOC_BIB_SOURCE='' \
    just --justfile '$REPO/justfile' compile-pandoc body.md ${template%.tex} $template > $template.log 2>&1"
  check "$template: TeX reports no error" bash -c "! grep -a '^! ' body/$template.log"
  for text in 'plain = 1' 'def captioned(x):' 'in_a_note = 1' 'print()' 'See lst. 1'; do
    check "$template: the PDF has \"$text\"" \
      bash -c "pdftotext -layout body/${template%.tex}-*.pdf - | sed 's/  */ /g' | grep -qF '$text'"
  done
  check "$template: code is in a typewriter font" bash -c "pdffonts body/${template%.tex}-*.pdf | grep -qiE 'mono|tt|courier|typewriter|cursor'"
done
printf 'See [@FS86].\n' > body/cited.md
check "the references of citeproc are typeset" bash -c "cd body && \
  TEXINPUTS='.:$REPO/styles//:$REPO/config//:$REPO/figures//:' pandoc cited.md --citeproc \
    --bibliography=../refs.bib --template='$REPO/templates/research_draft.tex' -o cited.pdf && \
  pdftotext cited.pdf - | grep -q 'Inventiones'"

echo "[7/8] the contents have one line for an unnumbered heading, and none for an unlisted one"
mkdir contents
cat > contents/contents.md <<'EOF'
# Conventions {.unnumbered}

Every lattice is even [@FS86].

# Acknowledgements {.unnumbered .unlisted}

We thank the referee.

# Periods

The period map.
EOF
# The lines of the contents on the first page, without numbers and pages.
contents() {
  pdftotext -layout -l 1 "$1" - | grep -oE 'Conventions|Acknowledgements|Periods|References|Bibliography' | tr '\n' ' '
}
export -f contents
for template in research_draft.tex research_paper.tex; do
  check "$template: export succeeds" bash -c "cd contents && PANDOC_BIB_SOURCE='$SCRATCH/refs.bib' \
    just --justfile '$REPO/justfile' compile-pandoc contents.md ${template%.tex} $template > $template.log 2>&1"
  check "$template: each listed heading has one line" \
    bash -c "test \"\$(contents contents/${template%.tex}-*.pdf)\" = 'Conventions Periods References '"
done

echo "[8/8] the filters of PANDOC_DEFAULTS run before those of the recipe"
mkdir caller
printf 'function Link(link)\n  return link.title == "wikilink" and link.content or nil\nend\n' > caller/unlink.lua
printf 'filters:\n- %s\n' "$SCRATCH/caller/unlink.lua" > caller/caller.yml
printf 'See [[Another note]].\n' > caller/link.md
check "export succeeds" bash -c "cd caller && PANDOC_BIB_SOURCE='' PANDOC_DEFAULTS='$SCRATCH/caller/caller.yml' \
  just --justfile '$REPO/justfile' compile-pandoc link.md link > link.log 2>&1"
check "the filter reads the wikilinks" \
  bash -c "grep -q 'Another note' caller/.build_pandoc/output.tex && ! grep -q '{Another note}' caller/.build_pandoc/output.tex"

if [ "$FAILURES" -ne 0 ]; then
  echo "❌ $FAILURES check(s) failed"
  exit 1
fi
echo "✅ compile-pandoc checks passed"
