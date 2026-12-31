"""Pandoc source conventions, for Python consumers and the editor build."""
from __future__ import annotations

import json
import re
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).parent
LANGUAGE = json.loads((ROOT / "authoring.json").read_text(encoding="utf-8"))
FORMS = json.loads((ROOT / "citation-forms.json").read_text(encoding="utf-8"))
BLOCK_PREFIX = {row["divClass"]: row["prefix"] for row in LANGUAGE["theorems"]}
ALIASES = {row["prefix"]: row["family"] for row in LANGUAGE["aliases"]}
PREFIX_CLASS = {prefix: name for name, prefix in BLOCK_PREFIX.items()}
PREFIX_CLASS.update({alias: PREFIX_CLASS[prefix] for alias, prefix in ALIASES.items()})
CLASS_NAMES = {**PREFIX_CLASS, **LANGUAGE["proofEnvironments"]}
TERMS = LANGUAGE["terms"]
DEFINING = frozenset(TERMS["classes"])
TERM_PREFIX = TERMS["prefix"]
NAMED_FORM = re.compile(TERMS["named"])
PLAIN_FORM = re.compile(TERMS["plain"])
TERM_WRAPPERS = frozenset({
    "Emph", "Strong", "Link", "Image", "Span", "Strikeout", "SmallCaps",
    "Superscript", "Subscript",
})
TERM_LITERAL = re.compile(
    r"@(?:\{(" + re.escape(TERM_PREFIX) + r"[^{}\s]*)\}|("
    + re.escape(TERM_PREFIX) + r"[\w:/.-]*[\w/-]))"
)


def term_uses(document):
    """Yield each source node, term key and syntax error before project lookup.

    Pandoc distinguishes in-text citations, clusters and locators. Only look
    for literal spellings in contexts where Pandoc cannot make a citation.
    """
    def visit(node, wrapped=False):
        if isinstance(node, (list, tuple)):
            for child in node:
                yield from visit(child, wrapped)
            return
        if not isinstance(node, dict):
            return
        kind = node.get("t")
        content = node.get("c")
        if kind == "Cite":
            citations, _ = content
            for citation in citations:
                key = citation["citationId"]
                if not key.startswith(TERM_PREFIX):
                    continue
                reason = ""
                if (len(citations) != 1 or citation["citationMode"]["t"] != "AuthorInText"
                        or citation["citationPrefix"] or citation["citationSuffix"]):
                    reason = "write one bare term citation, without a locator or citation cluster"
                elif wrapped:
                    reason = "remove the wrapper so the renderer can style and link the term"
                yield node, key, reason
            return
        if kind == "Div":
            literal = dict(content[0][2]).get("title", "")
            reason = "place the term in inline Markdown outside the title attribute"
        elif kind in ("Math", "RawInline"):
            literal = content[1]
            reason = "term citations must be outside raw TeX or HTML"
        elif kind == "Str":
            literal = content
            reason = "malformed term citation"
        else:
            literal = ""
        if TERM_PREFIX in literal:
            for match in TERM_LITERAL.finditer(literal):
                yield node, match[1] or match[2], reason
        for child in node.values():
            yield from visit(child, wrapped or kind in TERM_WRAPPERS)

    yield from visit(document)


def book_key_kind(key: str) -> str:
    if key.startswith(TERM_PREFIX):
        return "term"
    family, _, suffix = key.partition(":")
    if suffix and family in PREFIX_CLASS:
        return "theorem"
    family, _, suffix = key.partition("-")
    if suffix and family in LANGUAGE["quartoNative"]:
        return "crossref"
    return "citation"


class Form(NamedTuple):
    display: str
    selector: str | None


def forms(defines: str) -> list[Form]:
    result = []
    for raw in defines.split(";"):
        display = " ".join(raw.split())
        if not display:
            continue
        named = NAMED_FORM.fullmatch(display)
        if named:
            result.append(Form(named[2], named[1]))
        else:
            selector = display.lower().replace(" ", "-") if PLAIN_FORM.fullmatch(display) else None
            result.append(Form(display, selector))
    return result


class Citation(NamedTuple):
    work: str
    url: str | None = None
    label: str | None = None


def resolve(key: str) -> Citation:
    for form in FORMS:
        match = re.fullmatch(form["pattern"], key)
        if match:
            token = match[1]
            return Citation(form["key"], form["url"] + token, form["label"] + token)
    return Citation(key)


def authored_key(name: str, identifier: str) -> str:
    form = next(row for row in FORMS if row.get("name") == name)
    key = form["source"].format(id=identifier)
    match = re.fullmatch(form["pattern"], key)
    if not match or match[1] != identifier:
        raise ValueError(f"Invalid {name} identifier {identifier!r}")
    return key


def locator_url(work: str, label: str) -> str | None:
    for form in FORMS:
        if work == form["key"] and label.startswith(form["label"]) and "source" in form:
            try:
                key = authored_key(form["name"], label[len(form["label"]):])
            except ValueError:
                continue
            return resolve(key).url
    return None


def vocabulary():
    families = list(BLOCK_PREFIX.values())
    classes = {**BLOCK_PREFIX, **{p: p for p in families}, **ALIASES}
    return {
        "reference_families": [r["prefix"] for r in LANGUAGE["crossrefs"]] + families,
        "theorem_families": families,
        "family_aliases": ALIASES,
        "referenceable_div_classes": list(classes),
        "proof_div_classes": list(LANGUAGE["proofEnvironments"]),
        "theorem_class_to_prefix": classes,
    }


def editor_source():
    return "// Generated by ~/.pandoc/filters/authoring.py.\nexport const language = " + json.dumps(
        LANGUAGE, indent=2, ensure_ascii=False
    ) + " as const;\n"


if __name__ == "__main__":
    import argparse
    from tempfile import NamedTemporaryFile

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--editor", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = editor_source()
    if args.editor is None:
        print(output, end="")
    elif not args.editor.exists() or args.editor.read_text(encoding="utf-8") != output:
        if args.check:
            parser.error(f"Outdated Pandoc projection {args.editor}")
        if args.editor.is_symlink():
            parser.error(f"Refusing to replace symlink {args.editor}")
        with NamedTemporaryFile(dir=args.editor.parent, mode="w", encoding="utf-8", delete=False) as f:
            f.write(output)
        temporary = Path(f.name)
        temporary.chmod(0o644)
        temporary.replace(args.editor)
