---
name: activate-conda-env
description: 检测本地 conda 环境、让用户选择、保存配置并自动生成 PreToolUse hook 强制使用指定环境
user-invocable: true
---

# Conda 环境激活 + Hook 自动生成 + CLAUDE.md 兜底

## 第一步：检查是否已有保存的环境配置

读取本项目的 `.conda-env` 文件（位于项目根目录）。

- **如果文件存在**，读取环境名，直接跳到第三步（生成 hook）。
- **如果文件不存在**，进入第二步。

## 第二步：检测并让用户选择环境

### 2.1 列出所有 conda 环境

```powershell
conda env list
```

解析输出，提取所有环境的名称和路径。

### 2.2 让用户选择环境

将检测到的环境列表展示给用户，使用 AskUserQuestion 工具让用户选择。

展示格式示例：
- `base` — C:\Users\xxx\anaconda3
- `llm` — C:\Users\xxx\anaconda3\envs\llm
- `torch` — C:\Users\xxx\anaconda3\envs\torch

如果列表中没有用户想要的环境，提供"其他"选项让用户手动输入环境名称。

### 2.3 保存选择

用户选定后：
1. 将环境名称写入项目根目录的 `.conda-env` 文件（纯文本，仅包含环境名）。
2. 在 `.gitignore` 中确保包含 `.conda-env`。

## 第三步：生成 PreToolUse hook + CLAUDE.md 兜底（核心步骤）

读取 `.conda-env` 中的环境名称，然后**同时创建 hook 脚本、注册 hook、写入 CLAUDE.md 兜底配置**。

### 3.1 创建 hook 脚本

在项目 `.claude/hooks/` 目录下创建 `enforce-conda-env.ps1` 文件，内容如下（**环境名必须替换为 `.conda-env` 中的实际值**）：

```powershell
# PreToolUse hook: enforce Python commands run in conda env
# IMPORTANT: All comments and messages must be ASCII-only.
# PowerShell 5.1 on Windows requires UTF-8 BOM; non-ASCII chars
# (Chinese, box-drawing) cause ParserError even in comments.
$in = [Console]::In.ReadToEnd() | ConvertFrom-Json

# Only intercept Bash tool
if ($in.tool_name -ne "Bash") {
    exit 0
}

$command = $in.tool_input.command

# Allow conda management commands
if ($command -match "conda\s+(run|activate|env|info|config)") {
    exit 0
}

# Detect bare python/python3/pip/pip3 calls
$barePython = '(?<![\\/\w\-])python3?(?:\.exe)?(?:\s|$|")'
$barePip   = '(?<![\\/\w\-])pip3?(?:\.exe)?(?:\s|$|")'

$isBlocked = $false
$blockedTool = ""

if ($command -match $barePython) {
    $isBlocked = $true
    $blockedTool = "python"
}
elseif ($command -match $barePip) {
    $isBlocked = $true
    $blockedTool = "pip"
}

if (-not $isBlocked) {
    exit 0
}

# Read env name
$envName = "ENV_NAME_PLACEHOLDER"
if (Test-Path ".conda-env") {
    $envName = (Get-Content ".conda-env" -Raw).Trim()
}

# Check if using -c inline script mode
$hasInlineC = $command -match "python3?(?:\.exe)?\s+-c\s+"

Write-Host ""
Write-Host "============================================================"
Write-Host "  BLOCKED: bare $blockedTool call detected"
Write-Host "  Project requires conda env: $envName"
Write-Host "============================================================"
Write-Host ""

if ($hasInlineC) {
    Write-Host "ERROR: python -c with multi-line script detected."
    Write-Host "conda run does NOT support multi-line -c arguments."
    Write-Host ""
    Write-Host "FIX: Write Python code to a .py file first, then:"
    Write-Host "  conda run -n $envName --no-capture-output python script.py"
}
else {
    Write-Host "FIX: Replace bare $blockedTool with:"
    Write-Host "  conda run -n $envName --no-capture-output $blockedTool ..."
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  conda run -n $envName --no-capture-output pip install PKG"
    Write-Host "  conda run -n $envName --no-capture-output python script.py"
}
Write-Host ""

exit 1
```

**关键**：将 `ENV_NAME_PLACEHOLDER` 替换为用户选定的实际环境名（如 `study`、`llm`）。

### 3.2 创建 hooks 配置

在 `.claude/hooks.json` 中注册这个 hook（如果文件已存在则合并，不要覆盖已有 hooks）：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -ExecutionPolicy Bypass -File .claude/hooks/enforce-conda-env.ps1"
          }
        ]
      }
    ]
  }
}
```

### 3.3 验证 hook 已生效

确认以下文件已正确创建：
- `.conda-env` — 包含环境名
- `.claude/hooks/enforce-conda-env.ps1` — hook 脚本，环境名已替换
- `.claude/hooks.json` — hook 注册配置

### 3.4 写入 CLAUDE.md 兜底配置

Hook 是主要防线，但还需要 CLAUDE.md 作为兜底——每次会话启动时 AI 都会读到 CLAUDE.md，这样即使 hook 因未知原因失效，AI 仍知悉正确的调用方式。

**操作步骤：**

1. 检查项目根目录是否存在 `CLAUDE.md`
2. 在 `CLAUDE.md` 中添加（或更新）以下章节，**将 `<env_name>` 替换为实际环境名**：

```markdown
## Conda Python Environment

**ALL Python/pip commands MUST run inside the conda environment `<env_name>`:**

- Install packages:   `conda run -n <env_name> --no-capture-output pip install <pkg>`
- Run Python scripts: `conda run -n <env_name> --no-capture-output python script.py`

**`conda run` does NOT support multi-line `-c` inline scripts.**
When you need to run Python code, first Write it to a `.py` file, then execute the file.

A PreToolUse hook at `.claude/hooks/enforce-conda-env.ps1` blocks bare `python`/`pip` calls.
If you see a "BLOCKED" error, correct your command to the `conda run` form above.
```

3. 如果 `CLAUDE.md` 已存在，将上述内容追加（或替换已有的 Conda 相关章节）
4. 如果 `CLAUDE.md` 不存在，用上述内容新建

**为什么需要这个兜底：** Hook 可能因以下原因失效：
- 新机器上 `.claude/hooks/` 目录未同步（在 `.gitignore` 中）
- 用户未运行过 `/activate-conda-env`，hook 从未生成
- PowerShell 版本差异导致脚本解析失败
- CLAUDE.md 会被 git 同步到所有机器，作为可靠的基础保障

## 第四步：输出完成信息

告知用户：
1. 已选定的 conda 环境
2. hook 已自动生成，从此裸 `python`/`pip` 调用会被自动拦截
3. `CLAUDE.md` 已写入 conda 环境配置作为兜底保障（会被 git 同步到所有机器）
4. hook 文件位于 `.claude/hooks/`（不需要同步到 GitHub）
5. skill 文件位于 `.claude/skills/activate-conda-env/`（可同步到 GitHub）
6. 如需切换环境，删除 `.conda-env` 后重新运行 `/activate-conda-env`

## 重新选择环境

删除 `.conda-env` 文件后重新运行此 skill 即可。hook 脚本会自动读取 `.conda-env` 的最新值。

## AI Agent 必须遵守的调用规范

### ⚠️ 核心规则

本项目通过 PreToolUse hook 强制：**所有 `python`、`pip` 调用必须通过 `conda run` 执行**。

裸 `python` / `pip` 调用会被 hook 拦截并返回 exit 1，强制 AI 修正。

### 正确的调用模式

#### 1. 安装 Python 包

```bash
conda run -n <env_name> --no-capture-output pip install <package>
```

#### 2. 执行 Python 脚本文件

```bash
conda run -n <env_name> --no-capture-output python path/to/script.py
```

#### 3. ❌ 禁止：python -c 内联多行脚本

**conda run 不支持多行 `-c` 参数**，会报 `AssertionError: arguments contain newlines`。

当你需要运行多行 Python 代码时，正确的做法是：
1. 先用 **Write 工具**将代码写入一个临时 `.py` 文件
2. 再用 Bash 工具执行该文件：
   ```bash
   conda run -n <env_name> --no-capture-output python path/to/script.py
   ```
3. 执行完成后删除临时文件

#### 4. ❌ 禁止：绕过方式

不要尝试以下绕过方式，它们都会破坏环境一致性：
- `python -c "..."`  ← 裸 python 被 hook 拦截
- `"C:/Users/xxx/anaconda3/envs/study/python.exe" ...`  ← 绕过 hook 检测，且不会激活 conda 环境
- `pip install ...`  ← 裸 pip 被 hook 拦截
- `which python` + 直接调用  ← 绕过 hook

### hook 拦截示例

当 AI 发送裸 `python` 命令时，hook 会输出清晰的结构化错误信息：

```
============================================================
  BLOCKED: bare python call detected
  Project requires conda env: study
============================================================

ERROR: python -c with multi-line script detected.
conda run does NOT support multi-line -c arguments.

FIX: Write Python code to a .py file first, then:
  conda run -n study --no-capture-output python script.py
```

收到此拦截后，AI 应按提示修正，不要尝试其他绕过方式。

**关于编码注意事项**：hook 脚本必须使用纯 ASCII 字符。PowerShell 5.1 在解析 UTF-8 without BOM 文件时，中文注释和 box-drawing 字符会导致 `ParserError: UnexpectedToken`，使 hook 静默失败（exit 0，命令被放行）。生成 hook 时务必只使用 ASCII 字符。

## 文件说明

| 文件 | 用途 | 是否同步 |
|------|------|----------|
| `.conda-env` | 保存选定的环境名 | ❌ 不同步 |
| `CLAUDE.md` | 项目级 AI 指令（含 conda 兜底配置） | ✅ GitHub 同步 |
| `.claude/skills/activate-conda-env/SKILL.md` | skill 定义 | ✅ GitHub 同步 |
| `.claude/hooks/enforce-conda-env.ps1` | hook 脚本（主防线） | ❌ 不同步 |
| `.claude/hooks.json` | hook 注册配置 | ❌ 不同步 |
