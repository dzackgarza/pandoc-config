#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH="$(mktemp -d -t pandoc-compile-html-XXXXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT
cd "$SCRATCH"
export SVG_DIR="$SCRATCH/svg"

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
compile_html() {
  just --justfile "$REPO/justfile" compile-html "$@"
}
export -f compile_html

path_without() {
  local tool="$1" dir entry result="" shadow
  local -a dirs
  IFS=':' read -r -a dirs <<< "$PATH"
  for dir in "${dirs[@]}"; do
    if [ -e "$dir/$tool" ]; then
      shadow="$(mktemp -d -p "$SCRATCH" path-XXXXXX)"
      for entry in "$dir"/*; do
        [ "$(basename "$entry")" = "$tool" ] || ln -s "$entry" "$shadow/"
      done
      dir="$shadow"
    fi
    result="${result:+$result:}$dir"
  done
  printf '%s' "$result"
}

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

cat > note.md <<'EOF'
---
title: "A Note On Points"
---


The set $\theset{x \in X \st x^2 = 1}$ is finite, following [@FS86] and [@stacks-04WM].
The bound is in [@FS86, Section 5, the second proof].

\begin{tikzcd}
A \arrow[r, "f"] & B
\end{tikzcd}

A display of the notes is the body of an alignment:
\[
A &\to B \\
C &\to D
\]
EOF

echo "[1/8] a note becomes standalone HTML"
check "build succeeds" bash -c "compile_html note.md note.html refs.bib > build.log 2>&1"
check "the output is an HTML document" bash -c "head -c 200 note.html | grep -qi '<!DOCTYPE html>'"
check "the output holds the text of the note" grep -q 'is finite' note.html
check "the title is the title of the note" grep -q '<h1 class="title">A Note On Points</h1>' note.html
check "the math is MathJax math" \
  bash -c "command tr '\n' ' ' < note.html | grep -qF 'class=\"math inline\">\(\theset{x \in X \st x^2 = 1}\)'"
check "MathJax gets the central macros" grep -qE '"?theset"?:' note.html
check "a display with & is an align* environment" \
  bash -c "command tr '\n' ' ' < note.html | grep -qE 'class=\"math display\">[[:space:]]*\\\\begin\{align\*\}[[:space:]]*A &amp;\\\\to B'"
check "the figure is an inline SVG" bash -c "grep -A2 'class=\"tikzcd' note.html | grep -q '<svg'"
check "the citation is resolved" grep -q 'Friedman' note.html
check "the citation prints its locator" bash -c "command tr '\n' ' ' < note.html | sed 's/<[^>]*>//g' | grep -qF '86, §5, the second proof]'"
check "a citation form links to its tag" grep -q 'href="https://stacks.math.columbia.edu/tag/04WM"' note.html
check "no temporary output is left beside the target" bash -c "! ls -A | grep -q '^\.note\.html\.'"

cp note.html previous.html

echo "[2/8] a missing pdf2svg stops the build before it writes"
check "build fails" bash -c "! PATH='$(path_without pdf2svg)' compile_html note.md note.html refs.bib > nosvg.log 2>&1"
check "the failure names the tool" grep -q 'pdf2svg' nosvg.log
check "the previous HTML is unchanged" cmp -s previous.html note.html

echo "[3/8] a missing pandoc-crossref stops the build before it writes"
check "build fails" bash -c "! PATH='$(path_without pandoc-crossref)' compile_html note.md note.html refs.bib > nocrossref.log 2>&1"
check "the failure names the tool" grep -q 'pandoc-crossref' nocrossref.log
check "the previous HTML is unchanged" cmp -s previous.html note.html

echo "[4/8] a figure that does not compile fails the build"
cat > broken.md <<'EOF'

\begin{tikzcd}
A \arrow[r, "\nosuchcommandanywhere"] & B
\end{tikzcd}
EOF
check "build fails" bash -c "! compile_html broken.md note.html '' > broken.log 2>&1"
check "the failure names the figure error" grep -q 'nosuchcommandanywhere' broken.log
check "the previous HTML is unchanged" cmp -s previous.html note.html
check "no temporary output is left beside the target" bash -c "! ls -A | grep -q '^\.note\.html\.'"

echo "[5/8] a figure whose imported part does not compile fails the build"
mkdir -p figures
printf '%s\n' '\begin{picture}(1,1)\put(0,0){$\nosuchcommandinimport$}\end{picture}' > figures/part.pdf_tex
cat > imported.md <<'EOF'
# Points

\begin{tikzpicture}
\node (node_one) at (0,0) { \import{figures/}{part.pdf_tex} };
\end{tikzpicture}
EOF
check "build fails" bash -c "! compile_html imported.md note.html '' > imported.log 2>&1"
check "the failure names the figure error" grep -q 'nosuchcommandinimport' imported.log
check "the previous HTML is unchanged" cmp -s previous.html note.html

echo "[6/8] an unknown citation fails the build"
printf '# Points\n\nSee [@NoSuchKey2099].\n' > unknown.md
check "build fails" bash -c "! compile_html unknown.md note.html refs.bib > unknown.log 2>&1"
check "the failure names the key" grep -q 'NoSuchKey2099' unknown.log
check "the previous HTML is unchanged" cmp -s previous.html note.html

echo "[7/8] a citation has the label that biblatex prints in the PDF"
# The bibliography has each case of the rule (names, prefixes, years, labels of
# the entry, a and b), and the table has the labels that biber gives to it.
cat > labels.lua <<'EOF'
function Pandoc(doc)
  local labels = {}
  for _, work in ipairs(doc.meta.references) do
    labels[pandoc.utils.stringify(work.id)] = pandoc.utils.stringify(work["citation-label"])
  end
  io.stdout:write(pandoc.json.encode(labels))
  os.exit(0)
end
EOF
printf -- '---\nnocite: "@*"\n---\n' | pandoc --from=markdown --to=plain \
  --bibliography="$REPO/tests/fixtures/citation-labels.bib" \
  --lua-filter="$REPO/filters/citation-labels.lua" --lua-filter=labels.lua > labels.json
check "each label is the label of biber" \
  bash -c "diff <(jq -S . labels.json) <(jq -S . '$REPO/tests/fixtures/citation-labels.json')"
check "the note prints it" grep -qF '[FS86, §5' <(command tr '\n' ' ' < previous.html | sed 's/<[^>]*>//g')
check "the metadata of a document stays as it was" bash -c "
  diff <(pandoc note.md -s -t markdown --bibliography=refs.bib --citeproc) \
    <(pandoc note.md -s -t markdown --bibliography=refs.bib --lua-filter='$REPO/filters/citation-labels.lua' \
      --citeproc --lua-filter='$REPO/filters/citation-labels.lua')"

echo "[8/8] the filters of PANDOC_DEFAULTS run before those of the recipe"
cat > unlink.lua <<'EOF'
function Link(link)
  return link.title == "wikilink" and link.content or nil
end
EOF
printf 'filters:\n- %s\n' "$SCRATCH/unlink.lua" > caller.yml
printf 'See [[Another note]].\n' > link.md
check "build succeeds" bash -c "PANDOC_DEFAULTS='$SCRATCH/caller.yml' compile_html link.md link.html '' > link.log 2>&1"
check "the filter reads the wikilinks" bash -c "grep -q 'Another note' link.html && ! grep -q 'href=\"Another' link.html"
check "a missing defaults file fails the build" \
  bash -c "! PANDOC_DEFAULTS='$SCRATCH/none.yml' compile_html link.md link.html '' > none.log 2>&1 && grep -q 'none.yml' none.log"

if [ "$FAILURES" -ne 0 ]; then
  echo "❌ $FAILURES check(s) failed"
  exit 1
fi
echo "✅ compile-html checks passed"
