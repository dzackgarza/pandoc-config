# pandoc-config Constitution

Version 1.0.0. Ratified 2026-12-12. Last amended 2026-12-12.

`pandoc-config` is the author's single source of LaTeX macros, styles, the TikZ figure library,
pandoc filters and templates, installed as `~/.pandoc`. Papers, the dissertation, pandoc-ssg
sites, the zettlr-pandoc editor, Obsidian notes and previews consume it. The principles below
restate the binding rules of README.md ("Principles": "These principles govern all work in this
subtree. They are not suggestions.") and AGENTS.md. Those files keep the detailed contracts;
[specs/001-publishing-pipeline](../../specs/001-publishing-pipeline/spec.md) states them as
requirements with acceptance criteria.

Global defaults in the `dzackgarza/ai` constitution defaults (test tiers, test design,
contribution lessons, feedback loop, cadence, order of development, logging and timing
history) apply here and are not repeated.

## Principles

### P1. Personal macros are absolute

A personal macro is defined unconditionally and means the same thing everywhere. No
`\@ifundefined`, `\ifdefined` or other availability guard, no fallback, no best-effort
definition. A macro that overrides a native command of LaTeX or a loaded package is declared
in the "Overrides" table of `styles/macros/README.md`.

Source: README "Personal macros are absolute, never conditional"; tests/README "Command
Conflicts".

### P2. Macros are a semantic authoring language

A macro that names a mathematical construction takes the construction's data as arguments and
expands to the whole object (`\fiberprod{X}{S}{Y}`, not a decorated `\times_S`). Each meaning
has exactly one macro; short spellings belong in `styles/shortcuts.json`, never in
`styles/macros/`. Different meanings that share notation keep separate macros. Delimiters grow
with their content (`\left`/`\right`); `\DeclarePairedDelimiter` is refused. A change of arity
or argument order is preceded by a search of authored call sites and the ledger
`MACRO-SEMANTICS-AUDIT.md`, and followed by a regression test.

Source: AGENTS "Macro Semantics", "Macro Vocabulary", "Delimiters grow with their content".

### P3. Centralize, never duplicate

Every macro, style, filter, template and figure has one home in this repository. Consumers
read it live or through generated projections; no consumer keeps a hand-maintained copy.
Generated files (MathJax projections under `templates/css`, `templates/mathjax-config.html`,
the reveal.js template, `templates/css/math-macros.md`, the README reference) are written only
by their generators, and a hand edit fails the commit check.

Source: README "Centralize, never duplicate"; AGENTS "Macro Semantics" item 4; justfile
`_check-generated-macros`.

### P4. One macro language for every target, split by capability

Macros are organized in tiers so that a MathJax-safe subset (tiers 1 and 2) is extracted
mechanically for HTML targets, while tiers 3 and 4 stay LaTeX-only. The list of files that feed
MathJax is `styles/macros/mathjax-sources.txt`; every consumer (pandoc-ssg, previews, the
editor) reads that same manifest.

Source: README "Macro breakouts serve multiple rendering targets"; AGENTS "Macro Tier System".

### P5. Single source, multiple outputs

One markdown source produces a LaTeX draft, a PDF, HTML with MathJax, a preview and an Obsidian
note. TikZ figures compile once to cached SVG and PDF through the minimal standalone template
and are included in every output.

Source: README "Single source, multiple outputs".

### P6. One figure library

Figures live in `figures/` and load only `dzg-tikz`; a figure file that loads another TikZ
library or package fails the commit check. Libraries are surveyed before drawing and added to
the preamble, not to a figure.

Source: README "Centralized figure library"; AGENTS "Figures"; justfile
`_check-figure-preambles`.

### P7. Interfaces with other repositories are versioned contracts

The `tikzcd.lua` filter protocol (`ZETTLR_TIKZ_RENDER_PROTOCOL`), the export templates named by
zettlr-pandoc, the MathJax macro manifest read by pandoc-ssg, and the `pandoc-config.known-good`
markers of downstream sites are interfaces. A change to one is made here first, raises the
protocol number where one exists, and is released with a conventional-commit version.

Source: AGENTS "The tikzcd.lua filter contract", "Templates that zettlr-pandoc exports with",
"Releases and downstream sites".

### P8. Zotero owns the bibliography

`bib/references.bib` is Better BibTeX's export. It is never edited here by any means; changes
are made in Zotero, and the file is committed whenever it differs from `HEAD`.

Source: AGENTS "`bib/references.bib` is generated: never edit it".

### P9. Escape hatches produce self-contained artifacts

A document that leaves the ecosystem gets its macros inlined (`bin/pandoc_stripmacros.sh`,
`bin/xpandlatex`) and, optionally, its diagrams rendered to macro-free files.

Source: README "Escape hatches for collaboration".

### P10. Stable pipeline, additive changes

The pipeline is meant to work unchanged for years. New macros are additive; structural changes
to the pipeline are rare and go through an issue.

Source: README "The rebuild recipe".

## Engineering defaults particular to this repository

- **Fail on every TeX error.** Compile tests run with `-halt-on-error` or scan the log for each
  `!` error; a test that passes with an error in its log is a defect.
- **Tier 1** is the set of tests named in the Independent Test of each P1 story in specs/001.
- **Feedback loop.** [specs/000-feedback-loop](../../specs/000-feedback-loop/spec.md) states
  the focused loop, its bound and how runs record timing, and records where the repository
  does not yet meet the global defaults.
- **Releases** are cut only with `just release`; tags are never moved or deleted.

## Work order

1. Find the owning issue and the requirement in specs/001.
2. For a macro change, read `MACRO-SEMANTICS-AUDIT.md` and search authored call sites.
3. Change the canonical source, regenerate derived files with their generator, and add or
   update the regression test.
4. Update README or AGENTS where a contract changed; raise the tikz protocol number when the
   filter contract changed.

## Governance

Amendments change the version: major for removing or redefining a principle, minor for adding
one, patch for wording. Each amendment records its source.
