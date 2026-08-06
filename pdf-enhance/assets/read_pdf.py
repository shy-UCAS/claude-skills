"""PDF Reader using pymupdf (fitz) — fallback for Claude Code Read tool.

Usage:
    python read_pdf.py <pdf_path> [start_page] [end_page]
    python read_pdf.py <pdf_path> --info

Pages are 1-indexed. Omit pages to read all.
--info prints metadata only (page count, title, author, etc).
"""
import sys
import os

try:
    import fitz
except ImportError:
    try:
        import pymupdf as fitz
    except ImportError:
        print("ERROR: pymupdf is not installed.", file=sys.stderr)
        print("Install: pip install pymupdf", file=sys.stderr)
        sys.exit(1)


def print_metadata(doc, path):
    meta = doc.metadata or {}
    print(f"File:      {os.path.basename(path)}")
    print(f"Pages:     {len(doc)}")
    print(f"Encrypted: {doc.is_encrypted}")
    if meta.get("title"):
        print(f"Title:     {meta['title']}")
    if meta.get("author"):
        print(f"Author:    {meta['author']}")
    if meta.get("subject"):
        print(f"Subject:   {meta['subject']}")
    if meta.get("creationDate"):
        print(f"Created:   {meta['creationDate']}")


def read_pdf(path, start=None, end=None, info_only=False):
    if not os.path.exists(path):
        print(f"ERROR: File not found: {path}", file=sys.stderr)
        sys.exit(1)

    doc = fitz.open(path)
    total = len(doc)

    if info_only:
        print_metadata(doc, path)
        return

    start = max(1, start or 1)
    end = min(total, end or total)

    print_metadata(doc, path)
    print(f"Reading:   pages {start}-{end}")
    print("=" * 72)

    for i in range(start - 1, end):
        text = doc[i].get_text()
        print(f"\n--- Page {i + 1} ---\n")
        print(text)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    pdf_path = sys.argv[1]

    if "--info" in sys.argv:
        read_pdf(pdf_path, info_only=True)
    else:
        sp = int(sys.argv[2]) if len(sys.argv) > 2 else None
        ep = int(sys.argv[3]) if len(sys.argv) > 3 else None
        read_pdf(pdf_path, sp, ep)
