# Feature Specification: Shared macro, figure and pandoc publishing pipeline

**Feature Branch**: `001-publishing-pipeline`

**Created**: 2026-12-12

**Status**: Baseline. Describes the behavior at `844cb95` as README.md and AGENTS.md document it
and the tests prove it. README and AGENTS keep the detailed contracts (recipe environment,
filter order, protocol rules, generated reference); each requirement below names the section
that holds its detail. Where this specification and those sections disagree, the disagreement
is a defect to resolve in an issue.

**Input**: README "Principles"; AGENTS sections "The justfile", "Templates that zettlr-pandoc
exports with", "The `tikzcd.lua` filter contract", "Releases and downstream sites", "Macro
Semantics", "Macro Vocabulary", "Delimiters grow with their content"; ledger
[#19](https://github.com/dzackgarza/pandoc-config/issues/19).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Define a macro once and use it in LaTeX and MathJax (Priority: P1)

The author adds or changes a macro in `styles/macros/` and gets the same meaning in LaTeX
documents and in every MathJax consumer.

**Why this priority**: The repository exists to keep one macro language across targets
(constitution P1 to P4).

**Independent Test**: `just _test-macros`, `just _test-mathjax-generator` and
`just _test-mathjax-macros` compile every macro tier with pdflatex, check the generated
projections against the canonical sources, and typeset every generated macro in MathJax 4
without a TeX error.

**Acceptance Scenarios**:

1. **Given** a new tier 1 or tier 2 macro, **When** `just generate-math-macros` runs, **Then**
   the MathJax projections (`templates/css/mathjax-macros.json`,
   `templates/css/math-macros.md`, `templates/mathjax-config.html`, the reveal.js template)
   contain it, and `just test-commit` passes.
2. **Given** a hand edit of a generated projection, **When** `just test-commit` runs, **Then**
   `_check-generated-macros` fails.
3. **Given** a macro that overrides a native command without a row in the "Overrides" table of
   `styles/macros/README.md`, or a row that overrides nothing, **When**
   `_test-mathjax-generator` runs, **Then** it fails.
4. **Given** a macro written with `\DeclarePairedDelimiter`, **When** the MathJax generator
   runs, **Then** it refuses the macro.

### User Story 2 - Compile a markdown document to PDF (Priority: P1)

The author compiles one markdown file, or an ordered list of files, to a PDF with citations,
cross-references and theorem environments.

**Why this priority**: Papers and the dissertation are built this way.

**Independent Test**: `just _test-compile-pandoc`, `just _test-theorem-tables` and
`just test-references` build fixture documents end to end and fail on each TeX error, undefined
citation or undefined reference.

**Acceptance Scenarios**:

1. **Given** `PANDOC_BIB_SOURCE` naming a file that does not exist, **When** a compile recipe
   runs, **Then** the build stops before biber.
2. **Given** an undefined citation or reference in the last LaTeX pass, **When**
   `_compile-pandoc-latexmk` reads the log, **Then** the build fails naming each one and leaves
   the PDF in the build folder.
3. **Given** inputs to `compile-pandoc-project` in a given order, **When** the project builds,
   **Then** pandoc-crossref resolves targets across the files and the order is kept.

### User Story 3 - Draw TikZ figures that render in every output (Priority: P1)

The author writes `tikzcd` or `tikzpicture` blocks, or `\input`s a library figure, and gets the
same figure in LaTeX, HTML, previews and the editor.

**Why this priority**: Constitution P5 and P6; zettlr-pandoc and pandoc-ssg depend on the filter
contract.

**Independent Test**: `just _test-tikz-filter` runs the filter
through the pandoc JSON AST and the HTML DOM, including cache paths with a space; `just
_test-tikz` compiles the TikZ vocabulary and every figure object.

**Acceptance Scenarios**:

1. **Given** a TikZ block, **When** the filter runs, **Then** it writes
   `SVG_DIR/dzgtikz-<hash>.svg` and `.pdf` keyed as AGENTS "The cache key" states, and inlines
   the SVG in HTML.
2. **Given** a TeX error inside a figure body, **When** the filter runs, **Then** stderr carries
   `[tikzcd-figure-error] <body line>|<message>|<source line>` and the whole TeX log between
   the begin and end markers; LaTeX output stops, HTML output drops the figure.
3. **Given** a failed SVG conversion, **When** the filter runs, **Then** the last good SVG is
   kept.

### User Story 4 - Build a note to HTML (Priority: P2)

The author builds a note to standalone HTML with MathJax, folding or hiding solutions.

**Independent Test**: `just _test-compile-html`, `just _test-citation-labels` and
`just _test-hide-solutions`.

**Acceptance Scenarios**:

1. **Given** a build that cannot finish, **When** `compile-html` runs, **Then** the previous
   HTML file is kept unchanged.
2. **Given** proof or solution blocks, **When** the HTML or LaTeX output is built with the hide
   filters, **Then** they are folded or dropped.
3. **Given** a citation style that prints labels, **When** a document is exported to PDF, HTML or
   Word, **Then** each output shows the label that biblatex and biber make with the setup of
   `styles/`, also after a change of that setup and with no change of a filter.

### User Story 5 - Export from the editor with this repository's templates (Priority: P2)

zettlr-pandoc exports with the templates of this repository and the generated macro file.

**Independent Test**: The template table in AGENTS "Templates that zettlr-pandoc exports with"
names files that exist; `_test-mathjax-generator` checks the embedded template projections.

**Acceptance Scenarios**:

1. **Given** a writer in the AGENTS table, **When** the editor exports, **Then** it uses the
   named template; renaming or removing one stops that export.
2. **Given** any other writer, **When** the editor exports, **Then**
   `templates/css/math-macros.md` is the first input and the `latex_macros` extension expands
   the macros.

### User Story 6 - Release and see which sites lag (Priority: P2)

The author cuts a release and lists downstream sites whose `pandoc-config.known-good` marker is
behind.

**Independent Test**: `just _test-staleness-report` (`tests/test-staleness-report.py`).

**Acceptance Scenarios**:

1. **Given** conventional commits since the last tag, **When** `just release` runs, **Then**
   git-cliff computes the version, writes `CHANGELOG.md`, pushes `main`, an annotated tag and a
   GitHub release.
2. **Given** a site marker, **When** `just staleness-report` runs, **Then** it reports one of
   `stale`, `current`, `ahead`, `diverged`, `no marker` or `unresolvable`.

### User Story 7 - Hand a document to a collaborator (Priority: P2)

The author produces a self-contained document with macros expanded.

**Independent Test**: `just _test-stripmacros` expands the central macros of a markdown file
without environment variables.

### User Story 8 - Keep the bibliography current (Priority: P3)

Zotero's Better BibTeX export is published as `bib/references.bib`.

**Independent Test**: None automated. The file is committed whenever it differs from `HEAD`
and is never edited here (constitution P8).

### Edge Cases

- Environment variables of the justfile are read when just parses it; an `export` in an
  importing justfile is too late and the default is used silently (AGENTS "The justfile").
- A figure in a plain clone without git-lfs is a real file (`_test-plain-clone`).
- `\(...\)` and `\[...\]` are math in documents read by the compile recipes
  (`tex_math_single_backslash`).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** (macros): Personal macros MUST be unconditional, semantic, one per meaning, with
  growing delimiters, organized in tiers 1 to 4 and domain files (constitution P1, P2; AGENTS
  "Macro Tier System").
- **FR-002** (MathJax projection): `just generate-math-macros` MUST be the one writer of the
  MathJax projections, reading `styles/macros/mathjax-sources.txt`; `just test-commit` MUST fail
  when a projection differs from the generator output.
- **FR-003** (compile recipes): `compile-pandoc`, `compile-pandoc-project`, `compile-html` and
  `preview` MUST behave as AGENTS "The justfile" states, including the bibliography, crossref,
  top-level division, filter order and failure rules listed there.
- **FR-004** (tikzcd filter): `filters/tikzcd.lua` MUST implement the contract of AGENTS "The
  `tikzcd.lua` filter contract"; a change to any rule raises `ZETTLR_TIKZ_RENDER_PROTOCOL` here
  and `TIKZ_RENDER_PROTOCOL` in zettlr-pandoc.
- **FR-005** (figure library): Figure files MUST load only `dzg-tikz`; `just test-commit` fails
  otherwise.
- **FR-006** (editor templates): The files named in the AGENTS template table MUST exist and own
  their export's math.
- **FR-007** (releases): Releases MUST be cut with `just release` from conventional commits;
  tags are never moved or deleted.
- **FR-008** (staleness): `just staleness-report` MUST compare each site's marker with `HEAD` by
  Git ancestry, reading `downstream-sites.txt` when given no site.
- **FR-009** (bibliography): `bib/references.bib` MUST be changed only by the Zotero export.
- **FR-010** (README reference): The generated reference section of README MUST match
  `bin/generate-readme-reference.py` output; `just test` regenerates it first.

- **FR-011** (citation labels): biblatex and biber MUST make the label of a citation for every
  output, from one setup in `styles/`. A filter MUST NOT state a rule or a default of biblatex
  (constitution P3). When they cannot make the labels, the log names the cause, and
  `compile-html` fails and keeps the previous file.

### Key Entities

- **Macro source**: a file under `styles/macros/` in one tier or domain.
- **MathJax manifest**: `styles/macros/mathjax-sources.txt`, the list of macro files that feed
  every MathJax consumer.
- **Figure**: a file under `figures/` drawn with `dzg-tikz`, rendered to a cached SVG and PDF.
- **Known-good marker**: `pandoc-config.known-good` at a downstream site's root.

## Success Criteria *(mandatory)*

- **SC-001**: No consumer of the macro set keeps a hand-maintained copy of a macro (constitution
  P3).
- **SC-002**: `just test` passes on `main` before each release.

## Assumptions

- The repository is installed as `~/.pandoc`; the justfile exports `PANDOC_DIR` and
  `TEXINPUTS` for that location.

## Open decisions and tracked work

- [#33](https://github.com/dzackgarza/pandoc-config/issues/33): stop maintaining a separate
  Python TeX macro parser and expander (affects FR-002 and User Story 7).
- [#31](https://github.com/dzackgarza/pandoc-config/issues/31): one document conversion
  implementation for the pandoc entry points (affects FR-003).
- [#32](https://github.com/dzackgarza/pandoc-config/issues/32): arXiv-ready submission bundle
  (extends User Story 7).
- [#36](https://github.com/dzackgarza/pandoc-config/issues/36) and
  [#37](https://github.com/dzackgarza/pandoc-config/issues/37): the shared delimiter API and the
  unverified delimiter-growth rule (FR-001).
- `MACRO-SEMANTICS-AUDIT.md`: inherited fragment-style macro signatures and their migration
  status.
