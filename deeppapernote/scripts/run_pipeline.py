#!/usr/bin/env python3
"""Run the deterministic DeepPaperNote stages sequentially for one paper."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

# 中间产物统一放在系统临时目录，前缀用于识别本技能遗留的运行目录
RUN_PREFIX = "deeppapernote-"
RETAIN_DAYS = float(os.environ.get("DEEPPAPERNOTE_RETAIN_DAYS", "7"))


def sweep_stale_runs(retain_days: float = RETAIN_DAYS) -> int:
    """回收系统临时目录里本技能遗留的过期运行目录。

    中间产物（含模型要读的 synthesis_bundle.json）必须活过整个技能流程，
    所以不能在 run_pipeline 退出时就删。改为每次运行顺带清理超过保留期的
    旧目录：既不打断流程，也不会无限堆积。
    """
    tmp_root = Path(tempfile.gettempdir())
    cutoff = time.time() - retain_days * 86400
    removed = 0
    for entry in tmp_root.glob(f"{RUN_PREFIX}*"):
        try:
            if entry.is_symlink() or not entry.is_dir():
                continue
            if entry.stat().st_mtime >= cutoff:
                continue
            shutil.rmtree(entry, ignore_errors=True)
            removed += 1
        except OSError:
            continue
    return removed


def remove_run_dir(raw: str) -> bool:
    """删除一个由本脚本创建的运行目录。

    只接受系统临时目录下、带本脚本前缀的真实目录——避免被传入任意路径
    误删用户数据。
    """
    target = Path(raw).expanduser().resolve()
    tmp_root = Path(tempfile.gettempdir()).resolve()
    try:
        target.relative_to(tmp_root)
    except ValueError:
        raise SystemExit(f"拒绝删除系统临时目录之外的路径: {target}")
    if target.is_symlink():
        raise SystemExit(f"拒绝删除符号链接: {target}")
    if not target.name.startswith(RUN_PREFIX):
        raise SystemExit(f"拒绝删除非本脚本创建的目录: {target}")
    if not target.is_dir():
        return False
    shutil.rmtree(target, ignore_errors=True)
    return True


def parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description=__doc__ or "run pipeline")
    p.add_argument(
        "--input",
        help="Paper title, DOI, URL, arXiv id, local PDF path, or JSON artifact.",
    )
    p.add_argument(
        "--workdir",
        default=None,
        help="Directory for intermediate artifacts. "
             "Defaults to a fresh directory under the system temp dir.",
    )
    p.add_argument("--prefix", default="run", help="Filename prefix for artifacts.")
    p.add_argument(
        "--zotero-mode",
        choices=("auto", "off", "required"),
        default="auto",
        help="Local Zotero lookup policy used by the resolve stage.",
    )
    p.add_argument(
        "--text-source",
        choices=("auto", "pdf"),
        default="auto",
        help="auto reuses a complete ParsedPapers/ Markdown archive; pdf always reads the PDF.",
    )
    p.add_argument(
        "--cleanup",
        metavar="DIR",
        help="Remove a run directory created by this script and exit.",
    )
    return p


def run_step(cmd: list[str]) -> None:
    subprocess.run(cmd, check=True)


def main() -> None:
    args = parser().parse_args()

    if args.cleanup:
        if remove_run_dir(args.cleanup):
            print(f"已删除运行目录: {args.cleanup}")
        else:
            print(f"运行目录不存在，无需删除: {args.cleanup}")
        return

    if not args.input:
        raise SystemExit("缺少 --input（或使用 --cleanup 清理运行目录）")

    scripts_dir = Path(__file__).resolve().parent
    if args.workdir:
        workdir = Path(args.workdir).expanduser().resolve()
        workdir.mkdir(parents=True, exist_ok=True)
    else:
        swept = sweep_stale_runs()
        if swept:
            print(f"已回收 {swept} 个过期运行目录（保留 {RETAIN_DAYS:g} 天）")
        workdir = Path(tempfile.mkdtemp(prefix=RUN_PREFIX))

    resolve_json = workdir / f"{args.prefix}_resolve.json"
    metadata_json = workdir / f"{args.prefix}_metadata.json"
    identity_json = workdir / f"{args.prefix}_identity.json"
    identity_trace_json = workdir / f"{args.prefix}_identity_repair_trace.json"
    fetch_json = workdir / f"{args.prefix}_fetch.json"
    source_manifest_json = workdir / f"{args.prefix}_source_manifest.json"
    raw_sections_jsonl = workdir / f"{args.prefix}_raw_sections.jsonl"
    full_text_md = workdir / f"{args.prefix}_full_text.md"
    evidence_json = workdir / f"{args.prefix}_evidence.json"
    assets_json = workdir / f"{args.prefix}_assets.json"
    figures_json = workdir / f"{args.prefix}_figures.json"
    figure_decisions_json = workdir / f"{args.prefix}_figure_table_decisions.json"
    bundle_json = workdir / f"{args.prefix}_bundle.json"
    py = sys.executable
    run_step(
        [
            py,
            str(scripts_dir / "resolve_paper.py"),
            "--input",
            args.input,
            "--zotero-mode",
            args.zotero_mode,
            "--output",
            str(resolve_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "collect_metadata.py"),
            "--input",
            str(resolve_json),
            "--output",
            str(metadata_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "build_identity_contract.py"),
            "--input",
            str(metadata_json),
            "--resolve",
            str(resolve_json),
            "--trace-output",
            str(identity_trace_json),
            "--output",
            str(identity_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "fetch_pdf.py"),
            "--input",
            str(metadata_json),
            "--identity",
            str(identity_json),
            "--output",
            str(fetch_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "extract_source_text.py"),
            "--input",
            str(fetch_json),
            "--output",
            str(source_manifest_json),
            "--raw-sections-output",
            str(raw_sections_jsonl),
            "--full-text-output",
            str(full_text_md),
            "--text-source",
            args.text_source,
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "extract_evidence.py"),
            "--input",
            str(fetch_json),
            "--source-manifest",
            str(source_manifest_json),
            "--output",
            str(evidence_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "extract_pdf_assets.py"),
            "--input",
            str(fetch_json),
            "--output",
            str(assets_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "plan_figures.py"),
            "--evidence",
            str(evidence_json),
            "--assets",
            str(assets_json),
            "--output",
            str(figures_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "plan_figure_table_decisions.py"),
            "--source-manifest",
            str(source_manifest_json),
            "--figures",
            str(figures_json),
            "--assets",
            str(assets_json),
            "--output",
            str(figure_decisions_json),
        ]
    )
    run_step(
        [
            py,
            str(scripts_dir / "build_synthesis_bundle.py"),
            "--metadata",
            str(metadata_json),
            "--evidence",
            str(evidence_json),
            "--figures",
            str(figures_json),
            "--assets",
            str(assets_json),
            "--source-manifest",
            str(source_manifest_json),
            "--figure-decisions",
            str(figure_decisions_json),
            "--output",
            str(bundle_json),
        ]
    )

    print(
        "\n".join(
            [
                f"resolve={resolve_json}",
                f"metadata={metadata_json}",
                f"identity={identity_json}",
                f"identity_repair_trace={identity_trace_json}",
                f"fetch={fetch_json}",
                f"source_manifest={source_manifest_json}",
                f"raw_sections={raw_sections_jsonl}",
                f"full_text_md={full_text_md}",
                f"evidence={evidence_json}",
                f"assets={assets_json}",
                f"figures={figures_json}",
                f"figure_table_decisions={figure_decisions_json}",
                f"bundle={bundle_json}",
                f"workdir={workdir}",
            ]
        )
    )
    print(
        "\n中间产物位于系统临时目录，写完笔记后请清理：\n"
        f'  python {Path(__file__).name} --cleanup "{workdir}"',
        file=sys.stderr,
    )


if __name__ == "__main__":
    main()
