# PDF 工具冲突修复方案

## 当前问题总结

1. **致命依赖**: pdf-enhance 的 hook 指向 pdf-reader-fallback 的资产（删任何一个都会坏）
2. **触发词重叠**: 两个 skill 抢同一个用户请求
3. **conda 检测失效**: hook 建议的命令在裸 python 环境下必失败（无 pymupdf）
4. **硬编码错误**: SKILL.md 写死 `C:\Users\shy\` 而非实际的 `C:\Users\ROG\`
5. **hook 未安装**: 第一层防御实际不存在（settings.json 里没有配置）
6. **MCP 无降级**: paper-reader/paper-translator 依赖 MCP，一旦挂掉无备选方案

---

## 修复方案（4 步）

### Step 1: 删除重复的 pdf-reader-fallback

**原因**: 已被 pdf-enhance 完全吸收，保留只会造成触发词冲突和维护负担。

```bash
# 备份（可选）
git mv pdf-reader-fallback pdf-reader-fallback.bak

# 或直接删除
rm -rf pdf-reader-fallback
```

### Step 2: 修复 pdf-enhance 的自身依赖

**文件**: `pdf-enhance/hooks/intercept-pdf-read.ps1`

**第 22 行改为**:
```powershell
# 修改前（错误 - 指向已删除的 pdf-reader-fallback）
$scriptPath = Join-Path $env:USERPROFILE ".claude\skills\pdf-reader-fallback\assets\read_pdf.py"

# 修改后（正确 - 指向自己）
$scriptPath = Join-Path $env:USERPROFILE ".claude\skills\pdf-enhance\assets\read_pdf.py"
```

**第 30-33 行改为**（修复 conda 检测）:
```powershell
# 修改前（只检测当前工作目录的 .conda-env）
$pythonCmd = "python"
if (Test-Path ".conda-env") {
    $envName = (Get-Content ".conda-env" -Raw).Trim()
    $pythonCmd = "conda run -n $envName --no-capture-output python"
}

# 修改后（检测全局 conda + skills 仓库 + 当前工作目录）
$pythonCmd = "python"
$condaEnvFile = $null

# 优先级: 当前工作目录 > skills 仓库 > 全局 study 环境
if (Test-Path ".conda-env") {
    $condaEnvFile = ".conda-env"
} elseif (Test-Path "$env:USERPROFILE\.claude\skills\.conda-env") {
    $condaEnvFile = "$env:USERPROFILE\.claude\skills\.conda-env"
}

if ($condaEnvFile) {
    $envName = (Get-Content $condaEnvFile -Raw).Trim()
    $pythonCmd = "conda run -n $envName --no-capture-output python"
} else {
    # 检测裸 python 是否有 pymupdf，没有则回退到 study 环境
    $hasFitz = (python -c "import fitz" 2>&1 | Select-String -Pattern "ModuleNotFoundError|ImportError") -eq $null
    if (-not $hasFitz) {
        $hasStudyEnv = (conda env list 2>$null | Select-String -Pattern "^study\s") -ne $null
        if ($hasStudyEnv) {
            $pythonCmd = "conda run -n study --no-capture-output python"
        }
    }
}
```

### Step 3: 修复 SKILL.md 硬编码路径

**文件**: `pdf-enhance/SKILL.md`

**第 75 行改为**:
```markdown
# 修改前
将 `<skill>` 替换为 `C:\Users\shy\.claude\skills\pdf-enhance`。

# 修改后
将 `<skill>` 替换为 `%USERPROFILE%\.claude\skills\pdf-enhance`（Windows）或 `~/.claude/skills/pdf-enhance`（Linux/Mac）。
```

### Step 4: 给 paper-reader/paper-translator 增加 MCP 降级路径

**文件**: `paper-reader/SKILL.md` 在第 358 行后增加：

```markdown
1. **读取该 Section 的完整 PDF 页**：
   - **首选**: 使用 pdf-reader MCP 的 `mcp__pdf-reader__read_pdf`，指定 pages 参数
   - **降级**: MCP 不可用时，使用 `python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" "<pdf_path>" <start_page> <end_page>`
```

**文件**: `paper-translator/SKILL.md` 在第 348 行后增加：

```markdown
使用 `pdf-reader` MCP 工具的 `read_pdf` 方法读取页面。若 MCP 不可用，降级为：

```bash
python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" "<pdf_path>" <start_page> <end_page>
```
```

---

## （可选）Step 5: 安装 hook 到全局配置

**目的**: 让 hook 真正生效（第一层防御）

**文件**: `~/.claude/settings.json`

在 JSON 根对象中添加（如果已有 `hooks` 字段则合并）：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -ExecutionPolicy Bypass -File \"C:\\Users\\ROG\\.claude\\skills\\pdf-enhance\\hooks\\intercept-pdf-read.ps1\""
          }
        ]
      }
    ]
  }
}
```

**验证**:
```bash
# 任意 PDF 文件测试
# 如果 hook 生效，Read 会被拦截并打印使用建议
```

---

## 修复后的防御层级

| 层级 | 机制 | 状态 | 备注 |
|:---|:---|:---|:---|
| **第一层** | PreToolUse Hook | ✅ 可选安装 | 拦截 Read 对 .pdf 调用 |
| **第二层** | CLAUDE.md 指令 | ✅ 已生效 | 每次会话加载 |
| **第三层** | pdf-enhance skill | ✅ 正常 | 手动调用兜底 |
| **第四层** | MCP pdf-reader | ✅ 正常 | paper-reader/translator 首选 |

---

## 预期效果

- ✅ 删除冗余 skill（pdf-reader-fallback）
- ✅ 修复交叉依赖（pdf-enhance 自给自足）
- ✅ conda 检测智能化（skills 仓库 .conda-env + 全局兜底）
- ✅ 路径通用化（不再硬编码用户名）
- ✅ MCP 有降级（paper-reader/translator 不再单点故障）
- ✅ hook 可选安装（需要时随时启用）

---

## 回滚方案

如果修复后出问题：

```bash
# 恢复 pdf-reader-fallback
git checkout pdf-reader-fallback

# 恢复 hook
git checkout pdf-enhance/hooks/intercept-pdf-read.ps1

# 恢复 SKILL.md
git checkout pdf-enhance/SKILL.md
```
