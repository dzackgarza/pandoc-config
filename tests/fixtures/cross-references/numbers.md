---
title: Numbers
---

REF sec first: @sec:first |

REF sec second: @sec:second |

REF sec deep: @sec:deep |

REF sec para: @sec:para |

REF sec plain: @sec:plain |

REF eq one: @eq:one |

REF eq two: @eq:two |

REF eq row: @eq:row |

REF eq three: @eq:three |

REF fig a: @fig:a |

REF fig b: @fig:b |

REF tbl a: @tbl:a |

REF lst code: @lst:code |

REF thm one: @thm:one |

REF lem two: @lem:two |

REF clm three: @clm:three |

REF prob p: @prob:p |

REF thm other: @thm:other |

REF qst late: @qst:late |

REF theorems: [@thm:one; @thm:other] |

REF kinds: [@thm:one; @lem:two] |

REF prefix: [see @lem:two for more] |

REF number: [-@thm:one] |

REF three: [@thm:one; @lem:two; @thm:other] |

REF many: [@fig:b; @fig:a; @fig:c] |

REF skip: [@fig:a; @fig:b; @fig:d] |

REF run: [@lem:two; @lem:a; @lem:b] |

REF mixed: [@lem:two; @thm:one; @lem:a] |

REF groups: [@fig:a; @tbl:a; @eq:one] |

REF equation number: [-@eq:one] |

REF text: [see @fig:a, left] |

REF capital: @Fig:a |

REF formulas: [@eq:one; @eq:two; @eq:row] |

REF part: @fig:left |

REF parts: [@fig:left; @fig:right] |

REF sections: [@sec:first; @sec:deep] |

# First {#sec:first}

::: {.theorem #thm:one title="Named"}
Statement $x$.
:::

$$ a = b $$ {#eq:one}

## Second {#sec:second}

::: {.lemma #lem:two}
Statement.
:::

::: {.lemma #lem:a}
Statement.
:::

::: {.lemma #lem:b}
Statement.
:::

::: {.remark}
Unlabelled.
:::

::: {.claim #clm:three}
Claim text.
:::

::: {.problem #prob:p}
Problem text.
:::

$$\begin{aligned}
a &= b \\
c &= d
\end{aligned}$$ {#eq:two}

\begin{align}
a &= \begin{pmatrix} 1 \\ 2 \end{pmatrix} \\
c &= d \notag \\
e &= f \label{eq:row}
\end{align}

$$\begin{align} p &= q \\ r &= s \end{align}$$

$$ z = w $$ {#eq:three}

### Deep {#sec:deep}

::: {.theorem #thm:other}
Statement $y$.
:::

#### Paragraph {#sec:para}

## Plain {#sec:plain .unnumbered}

![Caption A](box.png){#fig:a}

![Third caption](box.png){#fig:c}

![Unlabelled caption](box.png)

![Caption B](box.png){#fig:b}

![Fourth](box.png){#fig:d}

::: {#fig:pair}
![Left](box.png){#fig:left}
![Right](box.png){#fig:right}

A pair
:::

REF pair: @fig:pair |

| a | b |
|---|---|
| 1 | 2 |

: Table caption {#tbl:a}

``` {.python #lst:code caption="Code"}
x = 1
```

# Later

::: {.question #qst:late}
Question.
:::
