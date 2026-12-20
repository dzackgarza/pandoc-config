# Pandoc authoring policy index

## TikZ figures

Choose conventions that make figures quick to write, edit, revise, and reuse. When two forms serve the same purpose, prefer the one that takes less typing and leaves fewer decisions to remember.

- **Write where the figure is needed.** An author can start a square in the middle of a proof and declare its kind once. An inline figure needs no filename until the author wants to share it.
- **Render the whole figure on its own.** With the shared preamble and resources, every diagram must show the same labels, arrows, and surrounding formula in isolation as it does in the manuscript. The author should be able to preview a revision without building the whole document or copying setup from it.
- **Extract for reuse in one editor action.** When the square is needed in slides, the editor should let the author name a shared file, move the existing figure into it, and replace the inline source with a file input. Extraction must preserve the drawing, its placement, and references to it. Later edits to that file must reach every use.
- **Keep advice predictable.** Preview, export, and lint must agree on what each form means. A suggested edit must preserve the author's diagram and its references.

| Markdown or TeX source | Compilation rule |
| --- | --- |
| `tikzcd` fence | Write the matrix rows and arrows. The filter supplies the enclosing `tikzcd` environment. |
| `tikz` fence | Write a complete picture environment or a complete standalone TeX document. |
| Raw Markdown block | Write a complete `tikzpicture` or `tikzcd` environment on its own. Use a raw environment when the diagram needs environment options. |
| Fence with metadata | Use Pandoc attribute syntax, such as `{#square .tikzcd}`. The identifier and other attributes belong to the rendered block. |
| Included figure | Use `\input{figures/example.tikz}` or a `.tikzcd` file. The file contains TeX, including its environment. |
| Captioned occurrence | `![The universal family.](figures/family-square.tikz){#fig:family}` gives this use its caption and label. Reuse the same path with another caption or ID. |

A diagram fence is already a block. Place a standalone diagram outside Markdown math delimiters.

### One drawing, several appearances

The shared file owns what the reader sees *inside* the drawing, including object names and arrow labels. The manuscript owns each appearance of that drawing: its caption, size, placement, and optional cross-reference label. The document assigns figure numbers in context. Rendering the drawing alone requires none of that manuscript information.

For example, a chapter can show the same square when introducing a family and again in a proof. Both appearances can read `figures/family-square.tikz`. The author can label the first `fig:universal-family` and the second `fig:base-change-step`, give each its own caption, and refer to either one from the proof. A repeated square that needs no reference can stay unlabeled. Use the document's existing figure-reference syntax.

Extraction moves the drawing. It leaves the author's figure label and caption at the original location, so existing references still resolve there. Inserting the file elsewhere creates another appearance with its own optional label. The author chooses the label independently of the filename. Renaming or moving the shared file updates its input paths and preserves those labels. If two appearances claim the same label, lint should identify both locations and let the author decide which one a reference means.

For example, these two numbered figures share one drawing:

~~~markdown
![The universal family.](figures/universal-family.tikz){#fig:family}

![Base change in the proof.](figures/universal-family.tikz){#fig:base-change}
~~~

In a LaTeX export, reference either appearance with `\ref{fig:family}` or `\ref{fig:base-change}`.

If two appearances need different text *on an arrow*, changing a figure label cannot do that. Keep the common construction in the shared source and supply the varying notation at each use when the difference is intentional. A parameterized drawing needs a working default or example so it can still render on its own.

### Formulas and centered inputs

For a diagram on its own, the included file can contain a single `tikzcd` environment.
When a diagram is part of a formula, the standalone template crops the figure at the outer picture boundary.
Put the complete formula in a math-mode node of one outer `tikzpicture` so the delimiters, diagram, and any conditions render together.
For example, the contents of `figures/example.tikz` can be:

```tex
\begin{tikzpicture}
\node[inner sep=0pt] {$\displaystyle
  D = \left(
    \begin{tikzcd}[ampersand replacement=\&]
      A \arrow[r,"f"] \& B
    \end{tikzcd}
  \right)
$};
\end{tikzpicture}
```

To center the figure in the manuscript and in Zettlr's preview, wrap the single file input in the Markdown source:

```tex
\begin{center}
\input{figures/example.tikz}
\end{center}
```
