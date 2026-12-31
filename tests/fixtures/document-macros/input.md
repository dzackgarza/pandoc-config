\newcommand{\figsource}{\operatorname{src}}
% \newcommand{\figtarget}{\undefinedtarget}
\newcommand{\figpair}[2][x]{\langle #1, #2 \rangle}
\DeclareMathOperator{\figop}{op}
\DeclarePairedDelimiter{\figparen}{(}{)}
\def\fignested#1{\figop[#1]}
\renewcommand{\phi}{\varphi}
\newcommand{\figunused}{\undefinedunused

}

\begin{tikzcd}
A \arrow[r, "\phi"] & \figsource f \arrow[r] & \figpair{y} \fignested{\figparen{z}}
\end{tikzcd}

``` tikz
\begin{tikzpicture}
\newcommand{\figop}{Q}
\node {$\figsource \figop$};
\end{tikzpicture}
```
