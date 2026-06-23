---
name: pdf-reader-fallback
description: |
  当 Read 工具读取 PDF 失败时（报 password-protected、乱码、空白等），
  自动通过 pymupdf (fitz) 库读取 PDF 文件。同时提供 PreToolUse hook 拦截
  和 CLAUDE.md 兜底配置的一键安装。

  触发词: "PDF读不了", "PDF打不开", "Read PDF failed", "设置PDF阅读",
  "安装pdf hook", "pdf-reader-fallback"
user-invocable: true
---

# PDF 阅读兜底方案：pymupdf 替代 Read 工具

## 背景

Claude Code 的 Read 工具在读取 PDF 文件时存在已知问题：
- 部分 PDF 会被误判为 "password-protected"（实际并未加密）
- 某些 PDF 编码格式导致解析失败或返回空白
- 学术论文 PDF 尤其容易触发此问题

**解决方案**：使用 pymupdf (fitz) 库直接读取 PDF，绕过 Read 工具的限制。

## 三层防御架构

本 skill 采用三层防御，确保 PDF 读取永不失败：

| 层级 | 机制 | 作用 | 触发方式 |
|------|------|------|----------|
| **第一层** | PreToolUse Hook | 拦截 Read 对 .pdf 的调用，阻止失败发生 | 自动（Read .pdf 时触发） |
| **第二层** | CLAUDE.md 指令 | 告知 AI 始终用 pymupdf 读 PDF | 自动（每次会话加载） |
| **第三层** | 本 Skill | 手动调用 `/pdf-reader-fallback` 读取 PDF | 手动 |

### 为什么需要三层？

- **Hook 不能独立存在**：Hook 在 settings.json 中注册，如果用户换机器或 settings 未同步，hook 就失效了
- **CLAUDE.md 不能独立存在**：CLAUDE.md 只是"建议"，AI 可能仍然先尝试 Read 工具（浪费一轮交互），直到失败后才回退
- **Skill 不能独立存在**：Skill 无法在 Read 失败时自动触发——它只响应用户的显式调用或意图匹配
- **三者互补**：Hook 主动拦截（防患于未然）-> CLAUDE.md 持续提醒（兜底）-> Skill 提供手动入口（最后防线）

---

## 第零步：设备级自检与自动安装（每次执行必须运行）

> **核心逻辑**：skill 文件（SKILL.md、read_pdf.py、intercept-pdf-read.ps1）通过 git 同步到所有设备，
> 但 `~/.claude/settings.json`（hook 注册）和 `~/.claude/CLAUDE.md`（兜底指令）是设备本地文件，不会同步。
> 所以每次执行本 skill 时，必须先检查当前设备是否已完成本地配置，缺什么补什么。

### 0.1 获取当前设备的用户主目录

```bash
echo $HOME
```

或 PowerShell：`$env:USERPROFILE`

将结果记为 `<USER_HOME>`，后续所有路径替换使用。

### 0.2 检查 hook 是否已注册

读取 `<USER_HOME>/.claude/settings.json`，检查是否包含以下条件：

- `hooks.PreToolUse` 数组中存在 `matcher: "Read"` 的条目
- 该条目的 `command` 指向 `intercept-pdf-read.ps1`

**如果已存在** -> 跳过，输出 "Hook already registered on this device."

**如果不存在** -> 在 `settings.json` 中**合并**添加以下配置（保留已有内容不覆盖）：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -ExecutionPolicy Bypass -File \"<USER_HOME>\\.claude\\skills\\pdf-reader-fallback\\hooks\\intercept-pdf-read.ps1\""
          }
        ]
      }
    ]
  }
}
```

**合并规则**：
- 如果 `settings.json` 中已有 `hooks` 字段，将新的 PreToolUse 条目追加到现有数组
- 如果已有 `hooks.PreToolUse` 但没有 `matcher: "Read"` 的条目，追加到数组末尾
- 不要覆盖其他 matcher（如 `Bash`）的 hook 配置
- `<USER_HOME>` 必须替换为实际绝对路径（如 `C:\\Users\\ROG`），路径分隔符用双反斜杠

### 0.3 检查全局 CLAUDE.md 是否存在

读取 `<USER_HOME>/.claude/CLAUDE.md`。

**如果已存在且包含 "PDF Reading Fallback" 章节** -> 跳过

**如果不存在或缺少该章节** -> 创建或追加以下内容（`<USER_HOME>` 替换为实际路径）：

```markdown
## PDF Reading Fallback

**Read 工具对 PDF 文件存在已知兼容性问题**（误报 password-protected、解析失败等）。
读取 PDF 文件时，**始终使用 pymupdf** 而非 Read 工具：

1. 读取完整 PDF：
   ```bash
   python "<USER_HOME>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>"
   ```
2. 读取指定页码范围（1-indexed）：
   ```bash
   python "<USER_HOME>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>" 1 5
   ```
3. 仅查看 PDF 元信息：
   ```bash
   python "<USER_HOME>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>" --info
   ```

如果项目使用 conda 环境（存在 `.conda-env` 文件），用 `conda run -n <env> --no-capture-output` 前缀包裹上述命令。

PreToolUse hook 会自动拦截 Read 对 .pdf 的调用并提示正确命令。
如果 hook 未安装或失效，请按上述方式手动调用。
```

### 0.4 检查 pymupdf 是否已安装

```bash
python -c "import fitz; print(fitz.__version__)" 2>&1 || python -c "import pymupdf; print(pymupdf.__version__)" 2>&1
```

如果项目有 `.conda-env`，用 `conda run -n <env> --no-capture-output` 前缀。

**如果未安装** -> 提示用户安装：`pip install pymupdf`

### 0.5 输出自检结果

汇总报告当前设备的配置状态：

```
=== PDF Reader Fallback - Device Setup ===
Hook registration:    [installed] / [just installed] / [FAILED]
Global CLAUDE.md:     [exists] / [just created] / [FAILED]  
pymupdf:              [v1.27.2] / [NOT INSTALLED]
Hook script:          [found] / [MISSING - git sync issue?]
```

---

## 第一步：Hook 脚本说明（随 git 同步，无需手动管理）

Hook 脚本预置在 skill 目录中，随 skills git 仓库同步到所有设备：

```
~/.claude/skills/pdf-reader-fallback/hooks/intercept-pdf-read.ps1
```

功能：
- 拦截所有 `Read` 工具对 `.pdf` 文件的调用
- 输出结构化提示信息，告知 AI 使用 pymupdf 命令
- 自动检测项目 `.conda-env` 文件，适配 conda 环境
- 如果 hook 脚本文件不存在则放行（fail-open，不影响正常使用）

> **同步关系**：hook 脚本文件通过 git 同步 -> hook 注册（settings.json）需要本 skill 在每台设备上执行一次。

## 第二步：CLAUDE.md 兜底说明

### 为什么需要 CLAUDE.md 兜底

| 场景 | Hook 状态 | CLAUDE.md 作用 |
|------|-----------|----------------|
| 新机器，未运行过本 skill | 不存在 | 提供正确方法 |
| PowerShell 版本差异导致 hook 解析失败 | 静默失效 | 提供正确方法 |
| Hook 正常工作 | 已拦截 | 双重保障 |

## 第三步：输出完成信息

告知用户：
1. 当前设备的配置状态（第零步的汇总）
2. 如需在新设备上启用，只需运行 `/pdf-reader-fallback`
3. 如需手动读取 PDF，可使用 `~/.claude/skills/pdf-reader-fallback/assets/read_pdf.py`

---

## AI Agent 读取 PDF 的规范

### 核心规则

**永远不要用 Read 工具读取 .pdf 文件。** 使用 pymupdf 脚本代替。

### 读取方法

阅读器脚本位于：`~/.claude/skills/pdf-reader-fallback/assets/read_pdf.py`

#### 1. 读取完整 PDF

```bash
python "<user_home>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>"
```

#### 2. 读取指定页码

```bash
python "<user_home>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>" 1 10
```

#### 3. 查看 PDF 元信息

```bash
python "<user_home>/.claude/skills/pdf-reader-fallback/assets/read_pdf.py" "<pdf_path>" --info
```

#### 4. 大 PDF 分批读取

对于超过 20 页的 PDF，分批读取避免输出过长：

```bash
# 先看元信息了解总页数
python "<script>" "<pdf>" --info
# 分批读取
python "<script>" "<pdf>" 1 10
python "<script>" "<pdf>" 11 20
```

### Conda 环境适配

如果项目根目录存在 `.conda-env` 文件，所有 Python 命令需用 conda run 包裹：

```bash
conda run -n <env_name> --no-capture-output python "<script>" "<pdf_path>"
```

### Hook 拦截示例

当 AI 尝试 `Read` 一个 .pdf 文件时，hook 会输出：

```
============================================================
  BLOCKED: Read tool has known issues with PDF files.
  Use pymupdf (fitz) reader instead.
============================================================

Read the full PDF:
  conda run -n study --no-capture-output python "C:\Users\ROG\.claude\skills\pdf-reader-fallback\assets\read_pdf.py" "path/to/file.pdf"

Read specific pages (e.g. pages 1-5):
  conda run -n study --no-capture-output python "C:\Users\ROG\.claude\skills\pdf-reader-fallback\assets\read_pdf.py" "path/to/file.pdf" 1 5
```

收到此拦截后，AI 应按提示使用 Bash 工具执行 pymupdf 命令。

### 编码注意事项

- hook 脚本必须使用纯 ASCII 字符（PowerShell 5.1 限制）
- read_pdf.py 脚本兼容 pymupdf v1.x (`import fitz`) 和 v2.x (`import pymupdf`)

## 文件说明

| 文件 | 用途 | 是否随 git 同步 |
|------|------|----------------|
| `SKILL.md` | Skill 定义与安装指南 | YES (skills repo) |
| `assets/read_pdf.py` | pymupdf 阅读器脚本 | YES (skills repo) |
| `hooks/intercept-pdf-read.ps1` | PreToolUse hook 脚本 | YES (skills repo) |
| `~/.claude/settings.json` | Hook 注册（设备本地） | NO - 需每台设备运行本 skill |
| `~/.claude/CLAUDE.md` | 全局 AI 指令兜底（设备本地） | NO - 需每台设备运行本 skill |
