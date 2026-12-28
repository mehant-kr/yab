#!/usr/bin/env python3
"""Makes Resources/Syntax from an unpacked prismjs package (CodeInk.swift).

    npm pack prismjs@1.30.0 && tar xzf prismjs-1.30.0.tgz
    python3 -I scripts/syntax-bundle.py package

prism.js is Prism's core and every language it has, each after the ones it
needs. languages.json is each name a code block may go by, with the grammar
it is read by and the name shown.
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "Resources" / "Syntax"
# Names agents write that Prism has none for, by a grammar that reads them.
MORE = {
    "c++": ("cpp", "C++"), "cc": ("cpp", "C++"), "hpp": ("cpp", "C++"), "h": ("c", "C"), "c#": ("csharp", "C#"),
    "f#": ("fsharp", "F#"), "fs": ("fsharp", "F#"), "golang": ("go", "Go"), "rs": ("rust", "Rust"),
    "objective-c": ("objectivec", "Objective-C"), "obj-c": ("objectivec", "Objective-C"),
    "mm": ("objectivec", "Objective-C"), "zsh": ("bash", "Zsh"), "fish": ("bash", "Fish"),
    "console": ("shell-session", "Console"), "terminal": ("bash", "Terminal"), "cmd": ("batch", "Batch"),
    "bat": ("batch", "Batch"), "ps1": ("powershell", "PowerShell"), "pwsh": ("powershell", "PowerShell"),
    "mjs": ("javascript", "JavaScript"), "cjs": ("javascript", "JavaScript"), "node": ("javascript", "JavaScript"),
    "mts": ("typescript", "TypeScript"), "cts": ("typescript", "TypeScript"), "python3": ("python", "Python"),
    "jsonc": ("json5", "JSON with Comments"), "ndjson": ("json", "NDJSON"), "jsonl": ("json", "JSON Lines"),
    "vue": ("markup", "Vue"), "svelte": ("markup", "Svelte"), "astro": ("markup", "Astro"), "xhtml": ("markup", "XHTML"),
    "plist": ("markup", "Property List"), "terraform": ("hcl", "Terraform"), "tf": ("hcl", "Terraform"),
    "make": ("makefile", "Makefile"), "patch": ("diff", "Diff"), "postgresql": ("sql", "PostgreSQL"),
    "postgres": ("sql", "PostgreSQL"), "psql": ("sql", "PostgreSQL"), "mysql": ("sql", "MySQL"), "sqlite": ("sql", "SQLite"),
    "tsql": ("sql", "T-SQL"), "ex": ("elixir", "Elixir"), "exs": ("elixir", "Elixir"), "erl": ("erlang", "Erlang"),
    "jl": ("julia", "Julia"), "pl": ("perl", "Perl"), "ml": ("ocaml", "OCaml"), "clj": ("clojure", "Clojure"),
    "asm": ("nasm", "Assembly"), "assembly": ("nasm", "Assembly"), "proto": ("protobuf", "Protocol Buffers"),
    "metal": ("cpp", "Metal"), "cuda": ("cpp", "CUDA"), "env": ("bash", "Env"), "dotenv": ("bash", "Env"), "conf": ("ini", "Config"),
}
TITLES = {"solidity": "Solidity", "sol": "Solidity", "docker": "Dockerfile", "dockerfile": "Dockerfile", "markup": "HTML",
          "jsx": "JSX", "tsx": "TSX", "bash": "Bash", "shell": "Shell", "sh": "Shell", "hbs": "Handlebars"}
# More rules for other languages, none of their own.
EXTRAS = ("css-extras", "js-extras", "js-templates", "php-extras", "xml-doc")
# Marks of no language: shown as plain text.
PLAIN = ("plain", "plaintext", "text", "txt")


def many(value):
    return [value] if isinstance(value, str) else list(value or [])


def main(package):
    parts = package / "components"
    languages = json.loads((package / "components.json").read_text())["languages"]
    languages.pop("meta", None)
    order = []

    def visit(name):
        if name in order or name not in languages:
            return
        needs = languages[name]
        for other in many(needs.get("require")) + many(needs.get("optional")) + many(needs.get("modify")):
            visit(other)
        if name not in order:
            order.append(name)

    for name in sorted(languages):
        visit(name)
    version = json.loads((package / "package.json").read_text())["version"]
    out = [f"/* Prism {version}, MIT license (prism-LICENSE). Made by scripts/syntax-bundle.py. */",
           (parts / "prism-core.min.js").read_text().strip()]
    out += [(parts / f"prism-{name}.min.js").read_text().strip() for name in order]
    names = {}
    for name in order:
        if name in EXTRAS:
            continue
        about = languages[name]
        titles = about.get("aliasTitles", {})
        for known in [name] + many(about.get("alias")):
            names[known.lower()] = [name, TITLES.get(known) or titles.get(known) or TITLES.get(name) or about["title"]]
    for known, (name, title) in MORE.items():
        assert name in languages, name
        names.setdefault(known, [name, title])
    for known in PLAIN:
        names[known] = ["", "Text"]
    ROOT.mkdir(parents=True, exist_ok=True)
    (ROOT / "prism.js").write_text(";\n".join(out) + "\n")
    (ROOT / "languages.json").write_text(json.dumps(names, ensure_ascii=False, sort_keys=True, indent=0) + "\n")
    (ROOT / "prism-LICENSE").write_text((package / "LICENSE").read_text())
    print(len(order), "languages,", len(names), "names")


main(pathlib.Path(sys.argv[1]))
