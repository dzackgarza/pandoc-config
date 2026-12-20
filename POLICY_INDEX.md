# Pandoc authoring policy index

## TikZ figures

| Markdown or TeX source | Compilation rule |
| --- | --- |
| `tikzcd` fence | Write the matrix rows and arrows. The filter supplies the enclosing `tikzcd` environment. |
| `tikz` fence | Write a complete picture environment or a complete standalone TeX document. |
| Raw Markdown block | Write a complete `tikzpicture` or `tikzcd` environment on its own. Use a raw environment when the diagram needs environment options. |
| Fence with metadata | Use Pandoc attribute syntax, such as `{#square .tikzcd}`. The identifier and other attributes belong to the rendered block. |
| Included figure | Use `\input{figures/example.tikz}` or a `.tikzcd` file. The file contains TeX, including its environment. |

A diagram fence is already a block. Place a standalone diagram outside Markdown math delimiters.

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
