# Feature Specification: Feedback loop for work on pandoc-config

**Feature Branch**: `000-feedback-loop`

**Created**: 2026-12-12

**Status**: Baseline with open gaps. Describes the loop at `844cb95`. FR-002, FR-003 and FR-006
state global defaults that the repository does not yet meet; the "Current state" notes say
what exists.

**Input**: The global constitution default "Feedback-loop specification": one specification per
Spec Kit setup states what the focused loop runs, its process bound, how each run records its
timing, and the triage of a loop that gets slow. This is the only specification in this
repository that states timing.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Run the test of one area (Priority: P1)

A contributor changes a macro file, a filter, a template, a figure or a recipe and runs only the
test of that area.

**Why this priority**: Every change is checked this way before a commit.

**Independent Test**: `just _test-tikz-filter` runs `tests/test-tikz-filter.py` alone and exits
with its status.

**Acceptance Scenarios**:

1. **Given** a change to an area, **When** the contributor runs the area's recipe, **Then**
   only that area's test runs. The areas and recipes are: macro compilation
   (`_test-macros`), MathJax generator and projections (`_test-mathjax-generator`), MathJax
   typesetting of every generated macro (`_test-mathjax-macros`), standalone templates
   (`_test-templates`), TikZ vocabulary and figure objects (`_test-tikz`), the tikzcd filter
   and cache paths with spaces (`_test-tikz-filter`), the Lamport-proof
   filter (`_test-lamport-proof`), wikilinks (`_test-wikilinks`), math delimiters
   (`_test-math-delimiters`), poset layout (`_test-posets`), the `compile-pandoc` recipe
   (`_test-compile-pandoc`), `compile-html` (`_test-compile-html`), citation labels
   (`_test-citation-labels`), solution hiding
   (`_test-hide-solutions`), `pandoc_stripmacros.sh` (`_test-stripmacros`), theorem tables
   (`_test-theorem-tables`), a plain clone without git-lfs (`_test-plain-clone`), the staleness
   report (`_test-staleness-report`), and theorem references (`test-references`).
2. **Given** a change to a generated MathJax file or a figure preamble, **When** the
   contributor commits, **Then** `just test-commit` runs `_check-generated-macros` and
   `_check-figure-preambles` and the shared syntax check, and fails on a hand-edited
   generated file or a figure that loads a library other than `dzg-tikz`.

### User Story 2 - Bound and time a focused run (Priority: P1)

A contributor's focused run ends within a known bound and leaves a record of its duration.

**Why this priority**: Global defaults "Test tiers" (focused runs bounded at 60 seconds) and
"Timing history".

**Independent Test**: A focused run of one area that exceeds 60 seconds is killed, and its
elapsed time can be read afterwards without rerunning it.

**Acceptance Scenarios**:

1. **Given** a focused run, **When** 60 seconds pass, **Then** the run is killed with a
   distinct status.
2. **Given** any focused or full run, **When** it ends, **Then** its elapsed time is recorded
   outside Git, following the decision of
   [dzackgarza/ai#84](https://github.com/dzackgarza/ai/issues/84).

**Current state**: The `_test-*` recipes have no bound and record no timing. The justfile has
no `test-file` recipe and no `ai_review_ci_profile`; the commit "Reserve public Just recipes
for focused tests" (`56487a0`) made the test recipes private in preparation for one.

### User Story 3 - Triage a slow loop (Priority: P2)

A contributor whose focused run gets slow measures before changing anything.

**Independent Test**: The triage table of FR-006 exists in the owning issue before any
optimization commit.

**Acceptance Scenarios**:

1. **Given** a slow area test, **When** the contributor investigates, **Then** TeX engine runs
   (pdflatex for `_test-macros` and `_test-tikz`, lualatex for figures and posets, latexmk in
   the compile recipes), pandoc runs, `uv run` start-up, `bun install` or `bun update`, and the
   figure cache state are measured separately before a remedy is chosen.

### Edge Cases

- `_test-mathjax-macros` runs `bun update` and `_test-mathjax-generator` runs `bun install`, so
  a focused run can change dependencies and its time includes network access. The global
  default for focused runs uses prepared dependencies and installs nothing.
- `_test-tikz` writes `/tmp/tikz-test.log` and `_test-posets` writes `/tmp/posets-test.log`, so
  two concurrent runs overwrite each other's logs.
- A TikZ figure compiled for the first time pays the uncached lualatex cost; a warm cache under
  `FIGURES_DIR/rendered` is much faster. Cold and warm timings are not compared.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Each area MUST have a recipe that runs only that area's test (User Story 1).
- **FR-002**: A focused run MUST be bounded at 60 seconds of wall time unless the owning issue
  records a reason for a longer bound. *Current state: not met.*
- **FR-003**: Each run MUST record its command, exit status and elapsed time outside Git.
  *Current state: not met.*
- **FR-004**: `just test` MUST regenerate the README reference and run every area test;
  `just test-ci` MUST run the same area tests as `just test`, side by side, with the output
  of each test kept together.
- **FR-005**: `just test-commit` MUST run `_check-generated-macros`, `_check-figure-preambles`
  and the shared Python-profile syntax check; `just test-push` MUST run the shared syntax check
  of outgoing commits. Neither runs the area tests.
- **FR-006**: Triage of a slow loop MUST record, in the owning issue, a table with one row per
  measured phase (phase, command, elapsed time, cache state) before any optimization is
  committed.
- **FR-007**: A focused run MUST NOT install or update dependencies. *Current state: not met by
  `_test-mathjax-macros` and `_test-mathjax-generator`.*

## Success Criteria *(mandatory)*

- **SC-001**: Every test file under `tests/` is reachable through exactly one area recipe.
  *Current state: not met.* The pytest files `tests/test_expand_macros_cli.py`,
  `tests/test_run_code.py` and `tests/test_semantic_scripts.py` are run by no recipe, so
  `just test` does not run them (`mathjax-pages.ts`, `mathjax-native-commands.ts`,
  `preview-mathjax.ts` and `mathjax.d.ts` are helpers imported by other tests).
- **SC-002**: The elapsed time of any run can be read afterwards without rerunning it.

## Assumptions

- No GitHub Actions workflow exists in this repository at `844cb95`; `test-ci` is run locally.
- pdflatex, lualatex, latexmk, pdf2svg, pandoc, pandoc-crossref, uv and bun are installed where
  the tests run.
