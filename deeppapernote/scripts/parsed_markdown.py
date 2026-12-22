#!/usr/bin/env python3
"""Reuse an archived full-text Markdown parse (ParsedPapers/) instead of raw PDF text."""

from __future__ import annotations

import hashlib
import re
from pathlib import Path
from typing import Any

PARSED_DIR = "ParsedPapers"
ACCEPTED_TIERS = {"standard", "advanced"}
PAGE_MARKER_RE = re.compile(r"^<!-- page (\d+) of (\d+) -->[ \t]*$", re.MULTILINE)
DISPLAY_MATH_RE = re.compile(r"^\$\$[ \t]*\n(.*?)\n\$\$[ \t]*$", re.MULTILINE | re.DOTALL)
IMAGE_LINE_RE = re.compile(r"^!\[[^\]]*\]\([^)]*\)$")
ABSTRACT_RE = re.compile(r"^(abstract|摘要)\s*[:：.—–-]+\s*(\S.*)$", re.IGNORECASE)


def read_frontmatter(text: str) -> tuple[dict[str, str], str]:
    match = re.match(r"---\n(.*?)\n---\n", text, re.DOTALL)
    if not match:
        return {}, text
    meta: dict[str, str] = {}
    for line in match.group(1).splitlines():
        key, sep, value = line.partition(":")
        if sep:
            meta[key.strip()] = value.split(" #", 1)[0].strip().strip("\"'")
    return meta, text[match.end() :]


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def library_roots(pdf_path: Path, cwd: Path) -> list[Path]:
    """Directories that hold a ParsedPapers/ archive, nearest first."""
    roots: list[Path] = []
    for start in (pdf_path.parent, cwd):
        for folder in (start, *start.parents):
            if folder not in roots and (folder / PARSED_DIR).is_dir():
                roots.append(folder)
    return roots


def find_candidates(pdf_path: Path, cwd: Path) -> list[Path]:
    """Mirrored path first, then archives whose source PDF is byte-identical."""
    roots = library_roots(pdf_path, cwd)
    found: list[Path] = []
    for root in roots:
        if pdf_path.is_relative_to(root):
            mirrored = (root / PARSED_DIR / pdf_path.relative_to(root)).with_suffix(".md")
            if mirrored.is_file():
                found.append(mirrored)
    if found:
        return found

    size = pdf_path.stat().st_size
    digest = ""
    for root in roots:
        for markdown in sorted((root / PARSED_DIR).rglob("*.md")):
            try:
                with markdown.open(encoding="utf-8") as handle:
                    meta, _ = read_frontmatter(handle.read(4096))
                source = root / meta.get("source_pdf", "")
                if not source.is_file() or source.stat().st_size != size:
                    continue
                digest = digest or file_sha256(pdf_path)
                if file_sha256(source) == digest:
                    found.append(markdown)
            except (OSError, UnicodeDecodeError):
                continue
    return found


def clean_page(text: str) -> str:
    """Turn MinerU Markdown into the plain line format the section splitter expects."""
    # 行间公式合并成一行，否则单独的 $$ 会被逐行清洗当作噪声丢掉
    text = DISPLAY_MATH_RE.sub(lambda m: f"$$ {' '.join(m.group(1).split())} $$", text)
    lines: list[str] = []
    for raw in text.splitlines():
        line = raw.strip()
        if IMAGE_LINE_RE.match(line):
            continue
        line = re.sub(r"^#{1,6}\s+", "", line)
        # 去掉行首加粗，使 **Figure 1.** 与 **Abstract** 能被题注和章节规则识别
        line = re.sub(r"^\*\*(.+?)\*\*", r"\1", line)
        abstract = ABSTRACT_RE.match(line)
        if abstract:
            lines.extend([abstract.group(1), abstract.group(2)])
            continue
        lines.append(line)
    return "\n".join(lines)


def load_pages(markdown: Path, total_pages: int) -> tuple[list[dict[str, Any]], dict[str, str]]:
    """Return per-page text, or raise ValueError when the archive is not a complete parse."""
    meta, body = read_frontmatter(markdown.read_text(encoding="utf-8-sig"))
    if meta.get("tier") not in ACCEPTED_TIERS or meta.get("pages") != "all":
        raise ValueError("frontmatter is not tier standard/advanced with pages: all")
    if "<!-- Next:" in body:
        raise ValueError("archive contains a truncation marker")
    parts = PAGE_MARKER_RE.split(body)
    numbers = [int(value) for value in parts[1::3]]
    if numbers != list(range(1, total_pages + 1)):
        raise ValueError(f"page markers do not cover all {total_pages} PDF pages")
    pages = [
        {"page": number, "text": clean_page(text)}
        for number, text in zip(numbers, parts[3::3], strict=True)
    ]
    if not any(page["text"].strip() for page in pages):
        raise ValueError("archive has no text")
    return pages, meta


def load_parsed_pages(
    pdf_path: Path,
    total_pages: int,
    cwd: Path | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]] | tuple[None, dict[str, Any]]:
    """Find and load an archived parse; the info dict records what was used or rejected."""
    rejected: list[str] = []
    for markdown in find_candidates(pdf_path.resolve(), (cwd or Path.cwd()).resolve()):
        try:
            pages, meta = load_pages(markdown, total_pages)
        except (OSError, UnicodeDecodeError, ValueError) as exc:
            rejected.append(f"{markdown}: {exc}")
            continue
        return pages, {
            "kind": "parsed_markdown",
            "path": str(markdown),
            "parser": meta.get("parser", ""),
            "tier": meta.get("tier", ""),
            "rejected": rejected,
        }
    return None, {"kind": "pdf_text", "path": str(pdf_path), "rejected": rejected}
