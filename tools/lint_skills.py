"""检查技能目录的 SKILL.md 是否符合跨工具（Claude Code / Codex / Antigravity）通用规范。

用法: python -I tools/lint_skills.py <skills 根目录> [--skip <技能名> ...]

检查项:
  - 存在可解析的 YAML frontmatter
  - name 与目录名一致（Agent Skills 规范要求；否则 Codex 会以 frontmatter 名称加载）
  - description 存在、不是一句标题（>= 30 字符）、不超过 1024 字符
  - Markdown 中的 ../<目录>/ 相对引用能解析到真实存在的目录

退出码: 0 通过 / 1 有错误 / 3 检查器本身不可用（缺 PyYAML）
"""
import re
import sys
import pathlib

try:
    import yaml
except ImportError:
    print("缺少 PyYAML（pip install pyyaml），无法检查 frontmatter")
    sys.exit(3)

FRONTMATTER = re.compile(r"^---\r?\n(.*?)\r?\n---\r?\n", re.S)
RELATIVE_DIR = re.compile(r"\.\./([A-Za-z0-9_-]+)/")


def lint_skill(name: str, skill_md: pathlib.Path, root: pathlib.Path) -> list[str]:
    probs = []
    m = FRONTMATTER.match(skill_md.read_text(encoding="utf-8"))
    if not m:
        return ["缺少 YAML frontmatter"]
    try:
        fm = yaml.safe_load(m.group(1))
    except yaml.YAMLError as e:
        return [f"frontmatter 无法解析: {str(e).splitlines()[0]}"]
    if not isinstance(fm, dict):
        return ["frontmatter 不是键值映射（常见原因：冒号后缺空格）"]
    if fm.get("name") != name:
        probs.append(f"name {fm.get('name')!r} 与目录名 {name!r} 不一致")
    desc = fm.get("description")
    if not isinstance(desc, str) or len(desc.strip()) < 30:
        probs.append(f"description 缺失或过短，难以被正确触发: {desc!r}")
    elif len(desc) > 1024:
        probs.append(f"description 超过 1024 字符（{len(desc)}）")
    for md in skill_md.parent.rglob("*.md"):
        if ".git" in md.parts:
            continue
        text = md.read_text(encoding="utf-8", errors="replace")
        for ref in sorted(set(RELATIVE_DIR.findall(text))):
            if not (md.parent.parent / ref).is_dir():
                probs.append(f"断链引用 ../{ref}/（{md.relative_to(root)}）")
    return probs


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 3
    root = pathlib.Path(sys.argv[1]).resolve()
    rest = sys.argv[2:]
    skip = {rest[i + 1] for i in range(len(rest) - 1) if rest[i] == "--skip"}
    errors = 0
    for skill_md in sorted(root.glob("*/SKILL.md")):
        name = skill_md.parent.name
        if name in skip:
            continue
        probs = lint_skill(name, skill_md, root)
        if probs:
            errors += 1
            print(f"[ERR] {name}")
            for p in probs:
                print(f"      {p}")
    if errors:
        print(f"{errors} 个技能未通过检查")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
