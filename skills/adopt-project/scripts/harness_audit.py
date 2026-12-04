#!/usr/bin/env python3
import json
import shutil
import subprocess
import sys
from collections import Counter
from pathlib import PurePosixPath

MIN_FILES_FOR_LSP = 10

LSP_BY_EXTENSION = {
    ".ts": ("typescript-lsp", "typescript-language-server"),
    ".tsx": ("typescript-lsp", "typescript-language-server"),
    ".js": ("typescript-lsp", "typescript-language-server"),
    ".jsx": ("typescript-lsp", "typescript-language-server"),
    ".mts": ("typescript-lsp", "typescript-language-server"),
    ".cts": ("typescript-lsp", "typescript-language-server"),
    ".mjs": ("typescript-lsp", "typescript-language-server"),
    ".cjs": ("typescript-lsp", "typescript-language-server"),
    ".py": ("pyright-lsp", "pyright-langserver"),
    ".pyi": ("pyright-lsp", "pyright-langserver"),
    ".cs": ("csharp-lsp", "csharp-ls"),
    ".c": ("clangd-lsp", "clangd"),
    ".h": ("clangd-lsp", "clangd"),
    ".cpp": ("clangd-lsp", "clangd"),
    ".cc": ("clangd-lsp", "clangd"),
    ".cxx": ("clangd-lsp", "clangd"),
    ".hpp": ("clangd-lsp", "clangd"),
    ".go": ("gopls-lsp", "gopls"),
    ".rs": ("rust-analyzer-lsp", "rust-analyzer"),
    ".java": ("jdtls-lsp", "jdtls"),
    ".kt": ("kotlin-lsp", "kotlin-lsp"),
    ".kts": ("kotlin-lsp", "kotlin-lsp"),
    ".swift": ("swift-lsp", "sourcekit-lsp"),
    ".php": ("php-lsp", "intelephense"),
    ".rb": ("ruby-lsp", "ruby-lsp"),
    ".lua": ("lua-lsp", "lua-language-server"),
}

GENERATED_DIR_NAMES = frozenset(
    {
        "dist",
        "build",
        ".next",
        ".nuxt",
        "coverage",
        "node_modules",
        "vendor",
        "third_party",
        "__generated__",
        "site-packages",
        ".venv",
    }
)

GENERATED_SUFFIXES = (
    ".min.js",
    ".min.css",
    ".js.map",
    ".css.map",
    "_pb2.py",
    "_pb2.pyi",
    ".pb.go",
    ".g.dart",
    ".meta",
)


def tracked_files(repo):
    result = subprocess.run(
        ["git", "-C", repo, "ls-files", "-z"],
        capture_output=True,
        check=False,
    )
    if result.returncode != 0:
        sys.stderr.write(f"harness_audit: {repo} is not a git work tree\n")
        sys.exit(1)
    return [p for p in result.stdout.decode("utf-8", "replace").split("\0") if p]


def generated_dir_prefix(parts):
    for index, part in enumerate(parts[:-1]):
        if part in GENERATED_DIR_NAMES:
            return "/".join(parts[: index + 1])
    return None


def generated_suffix(name):
    return next((s for s in GENERATED_SUFFIXES if name.endswith(s)), None)


def classify(paths):
    dir_hits = Counter()
    suffix_hits = Counter()
    source = []
    for path in paths:
        parts = PurePosixPath(path).parts
        prefix = generated_dir_prefix(parts)
        if prefix:
            dir_hits[prefix] += 1
            continue
        suffix = generated_suffix(parts[-1])
        if suffix:
            suffix_hits[suffix] += 1
            continue
        source.append(path)
    return dir_hits, suffix_hits, source


def deny_proposals(dir_hits, suffix_hits):
    rules = [
        {"rule": f"Read(/{prefix}/**)", "files": count, "kind": "generated-directory"}
        for prefix, count in dir_hits.items()
    ]
    rules += [
        {"rule": f"Read(/**/*{suffix})", "files": count, "kind": "generated-suffix"}
        for suffix, count in suffix_hits.items()
    ]
    return sorted(rules, key=lambda r: (-r["files"], r["rule"]))


def lsp_proposals(source):
    counts = Counter()
    binaries = {}
    for path in source:
        entry = LSP_BY_EXTENSION.get(PurePosixPath(path).suffix)
        if entry:
            counts[entry[0]] += 1
            binaries[entry[0]] = entry[1]
    return [
        {
            "plugin": plugin,
            "files": count,
            "binary": binaries[plugin],
            "binary_on_path": shutil.which(binaries[plugin]) is not None,
        }
        for plugin, count in counts.most_common()
        if count >= MIN_FILES_FOR_LSP
    ]


def main(argv):
    repo = argv[1] if len(argv) > 1 else "."
    dir_hits, suffix_hits, source = classify(tracked_files(repo))
    report = {
        "languages": lsp_proposals(source),
        "deny": deny_proposals(dir_hits, suffix_hits),
    }
    json.dump(report, sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
