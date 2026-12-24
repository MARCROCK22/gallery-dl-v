#!/usr/bin/env python3
"""gen-nix.py: write docs/*.nix, the configuration files in docs/ in the Nix language

These are attribute sets for the option `programs.gallery-dl.settings` of Home Manager. The values of the
keys "#" become comments.
"""

import json
import os
import re

docs = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs")
KEYWORDS = {"assert", "else", "if", "in", "inherit", "let", "or", "rec", "then", "with"}
TOKEN = re.compile(r'\s*("(?:[^"\\]|\\.)*"|[{}\[\],:]|[^\s{}\[\],:"]+)')


def string(s):
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("${", "\\${")
    s = s.replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t").replace("\x1b", "${esc}")
    if not s.isprintable():
        raise ValueError(f"The Nix language has no escape sequence for a character in {s!r}")
    return f'"{s}"'


class Converter:

    def __init__(self, text):
        self.text = text
        self.pos = 0

    def next(self):
        match = TOKEN.match(self.text, self.pos)
        self.blank = match[0].count("\n") > 1
        self.pos = match.end()
        return match[1]

    def peek(self):
        return TOKEN.match(self.text, self.pos)[1]

    def value(self, indent):
        token = self.next()
        if token == "{":
            return self.object(indent)
        if token == "[":
            return self.array(indent)
        value = json.loads(token)
        return string(value) if isinstance(value, str) else token

    def object(self, indent):
        lines = []
        while (token := self.next()) != "}":
            if token == ",":
                continue
            if self.blank and lines:
                lines.append("")
            key = json.loads(token)
            assert self.next() == ":"
            if key == "#":
                lines.append(f"{indent}  # {json.loads(self.next())}".rstrip())
                continue
            name = key if re.fullmatch(r"[A-Za-z_][\w'-]*", key) and key not in KEYWORDS else string(key)
            lines.append(f"{indent}  {name} = {self.value(indent + '  ')};")
        return "\n".join(["{", *lines, indent + "}"]) if lines else "{ }"

    def array(self, indent):
        start = self.pos
        items = []
        while self.peek() != "]":
            if self.peek() == ",":
                self.next()
                continue
            item = self.value(indent + "  ")
            items.append(f"({item})" if item.startswith("-") else item)
        self.next()
        if not items:
            return "[ ]"
        if "\n" not in self.text[start:self.pos]:
            return f"[ {' '.join(items)} ]"
        return "\n".join(["[", *(f"{indent}  {item}" for item in items), indent + "]"])


for name in ("gallery-dl", "gallery-dl-example"):
    with open(os.path.join(docs, name + ".conf"), encoding="utf-8") as fp:
        result = Converter(fp.read()).value("")
    with open(os.path.join(docs, name + ".nix"), "w", encoding="utf-8") as fp:
        fp.write(f"# {name}.conf in the Nix language. Made by tools/gen-nix.py.\n")
        if "${esc}" in result:
            fp.write("let\n  esc = builtins.fromJSON ''\"\\u001b\"'';\nin\n")
        fp.write(result + "\n")
