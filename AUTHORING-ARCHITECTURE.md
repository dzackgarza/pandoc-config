# Who owns the authoring language?

Change a convention in Pandoc. Research supplies manuscript data and book
structure. Zettlr supplies the open buffers and handles editing. Flowmark
checks the text. Quarto assembles the book.

## Theorem families and labels

Edit [authoring.json](filters/authoring.json) for classes, prefixes, aliases,
display names and numbering capabilities. Check the counters in both
[TeX styles](styles/macros/README.md). A note has a number but no theorem
reference. Proofs, sketches and solutions take no theorem label.

[The Lua reader](filters/authoring.lua) translates references for the
article and the book. In `[@thm:a; @lem:b]` the article groups the targets
in one cleveref command. The book emits a separate command for each target.
Keep the order, locators and label suppression in mixed clusters.
See the [article examples](README.md#convert_amsthm_envslua).

[The Python reader](filters/authoring.py) supplies Research and Flowmark.
It generates Zettlr's vocabulary for help, completion and reference lookup.
A fresh desktop launch updates the projection before checking the package.
To check it from the Zettlr checkout, run

```sh
uv run --no-project --offline ~/.pandoc/filters/authoring.py --check \
  --editor source/common/util/authoring.generated.ts
```

## Citations and terms

[The citation catalog](filters/citation-forms.json) maps each authored form
to a work and a destination. Follow the [pattern rules](README.md#citation-forms).
For example, `[@stacks-04WM; @stacks-02LS]` needs two tag links and one
bibliography entry. Treat `@stacks-04Wm` and `@stacks-04WMX` as literal
keys. Check the work in the selected bibliography. Research checks the
external destination separately.

The manuscript declares terms in the `defines` attribute of a defining
block. For example, `defines="Bird; many|Birds"` on `#def:a` gives
`@{term:def:a/many}` the display “Birds”. A term must stand alone.
Zettlr supplies unsaved declarations to Flowmark. The book builds its own
registry with chapter destinations before rendering.

For standalone lint, run these commands from Research with `chapter` set
to the chapter path and `context` set to a temporary JSON path.

```sh
uv run --script scripts/docs_terms.py --project writing/.book \
  --lint-context "$context" --buffer "$chapter"
flowmark-lint --context "$context" "$chapter"
```

## TikZ files

[The filter](filters/tikzcd.lua) resolves each input using the document
directory and the configured figures directory. Zettlr requests the current
path again at edit time with `TIKZ_EDIT_INPUT`. The visual editor opens
that file with its parent directory as the resource base. Preview watches
cover nested inputs and missing candidates so that a nearer file or a
corrected save can change the figure without an edit to the Markdown.
See the [figure conventions](POLICY_INDEX.md).

## Live libraries and publication

A document bibliography takes precedence. In a Quarto book,
`live-library-snapshot` names the entry that Zettlr replaces with the main
library at the same position. Hover over a citation to inspect the selected
source and other loaded records for the key. Quarto reads the pinned files.

[Publication assets](bin/publication-assets.py) checks the bibliography
and MathJax export against `writing/.assets/pandoc-pins.json` in Research.
Verification reports changes in the live files, rejects a modified copy and
can restore a missing copy only from matching bytes. An explicit refresh
regenerates MathJax in a temporary directory to check the export, records
the generator, manifest and macro sources, and archives replaced files in
`~/.local/state/pandoc/publication-assets/`.

## Cross-repository checks

Run these from the Zettlr checkout. The first check exercises the writers,
editor vocabulary, citation mapping and choice of editable figure. The
second checks publication updates in isolation. The last compares the
installed linter with the editor's context after an unsaved change.

```sh
TMPDIR="$HOME/.cache" uv run --offline --no-project ~/.pandoc/tests/check-authoring.py \
  ~/research/writing/.book "$PWD"
uv run --offline --no-project ~/.pandoc/tests/check-publication-assets.py
just test-flowmark-integration
```
