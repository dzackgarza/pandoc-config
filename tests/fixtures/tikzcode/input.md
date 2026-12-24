A regular code block (should pass through unchanged):

```python
def hello():
    print("world")
```

A tikz code block that is a full document and loads its own packages:

```tikz
\documentclass[tikz,border=2pt]{standalone}
\usepackage{circuitikz}
\usepackage{pgfplots}
\pgfplotsset{compat=1.18}
\usepackage{chemfig}
\begin{document}
\begin{tikzpicture}
\begin{axis}
\addplot3[surf, samples=3] {x*y};
\end{axis}
\draw (0,-2) to[R=$R_1$] (2,-2);
\node at (4,-2) {\chemfig{A-B}};
\end{tikzpicture}
\end{document}
```
