# PDF 工具调用流程图（修复后）

## 工具全景

| 工具 | 类型 | 技术栈 | 使用者 | 状态 |
|:---|:---|:---|:---|:---|
| **pdf-enhance** | Skill | pymupdf (read_pdf.py) | 通用 PDF 处理 | ✅ 主力 |
| **MCP pdf-reader** | MCP Server | Rust (`@sylphx/pdf-reader-mcp`) | paper-reader, paper-translator | ✅ 首选 |
| **deeppapernote 内置** | Python 脚本 | pymupdf (common.py) | deeppapernote | ✅ 独立 |
| **~~pdf-reader-fallback~~** | ~~Skill~~ | ~~pymupdf~~ | ~~已删除~~ | ❌ 已合并到 pdf-enhance |

---

## 调用流程

### 1. 通用场景（用户说"读取 PDF"）

```
用户请求: "读这个 PDF"
    ↓
触发词匹配: pdf-enhance (trigger_words: ["pdf", "read pdf", "pdf读不了"])
    ↓
┌─────────────────────────────────────────────────────────┐
│  第一层防御：PreToolUse Hook（需手动安装）              │
│  拦截 Read 工具对 .pdf 的调用                           │
│  → 输出建议命令，阻止 Read 工具执行                     │
└─────────────────────────────────────────────────────────┘
    ↓ (hook 未安装或用户直接使用脚本)
┌─────────────────────────────────────────────────────────┐
│  第二层防御：CLAUDE.md 全局指令                         │
│  "Read 工具对 PDF 文件存在已知兼容性问题"               │
│  → AI 被告知始终使用 pymupdf 而非 Read 工具             │
└─────────────────────────────────────────────────────────┘
    ↓
执行命令:
    conda run -n study --no-capture-output \
    python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" \
    "file.pdf" [start_page] [end_page]
```

**Conda 环境检测逻辑**（修复后）：
1. 检测当前工作目录的 `.conda-env` → 使用指定环境
2. 检测 `~/.claude/skills/.conda-env` → 使用 skills 仓库环境
3. 检测裸 python 是否有 `fitz` → 有则直接用 `python`
4. 兜底：检测 conda `study` 环境 → 使用 `conda run -n study`

---

### 2. paper-reader (教材/论文笔记生成)

```
用户请求: "/paper-reader 生成笔记"
    ↓
paper-reader/SKILL.md 指令触发
    ↓
需要读取 PDF Section 内容
    ↓
┌─────────────────────────────────────────────────────────┐
│  首选路径：MCP pdf-reader                                │
│  mcp__pdf-reader__read_pdf(                             │
│    sources: [{path: "file.pdf", pages: "10-20"}],       │
│    include_full_text: true,                              │
│    auto: false                                           │
│  )                                                        │
└─────────────────────────────────────────────────────────┘
    ↓ (MCP 可用)
返回完整文本 → 提取 Theorem/Lemma/Algorithm/公式
    ↓ (MCP 不可用 - 修复后增加)
┌─────────────────────────────────────────────────────────┐
│  降级路径：pdf-enhance read_pdf.py                      │
│  conda run -n study --no-capture-output \               │
│  python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" \
│  "file.pdf" 10 20                                        │
└─────────────────────────────────────────────────────────┘
    ↓
返回文本 → 继续处理
```

**MCP Server 配置**（`.claude.json`）：
```json
{
  "pdf-reader": {
    "type": "stdio",
    "command": "cmd",
    "args": ["/c", "npx", "-y", "@sylphx/pdf-reader-mcp"]
  }
}
```

**可用工具**：
- `mcp__pdf-reader__read_pdf` - 读取 PDF 文本
- `mcp__pdf-reader__search_pdf` - 搜索 PDF 内容
- `mcp__pdf-reader__pdf_evidence` - 提取证据区域

---

### 3. paper-translator (论文翻译)

```
用户请求: "/paper-translator 翻译第 3 节"
    ↓
paper-translator/SKILL.md 指令触发
    ↓
需要读取指定章节 PDF
    ↓
┌─────────────────────────────────────────────────────────┐
│  首选路径：MCP pdf-reader                                │
│  mcp__pdf-reader__read_pdf(                             │
│    sources: [{path: "paper.pdf", pages: "5-10"}],       │
│    include_full_text: true,                              │
│    auto: false                                           │
│  )                                                        │
└─────────────────────────────────────────────────────────┘
    ↓ (MCP 可用)
返回章节文本 → 应用翻译规则
    ↓ (MCP 不可用 - 修复后增加)
┌─────────────────────────────────────────────────────────┐
│  降级路径：pdf-enhance read_pdf.py                      │
│  conda run -n study --no-capture-output \               │
│  python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" \
│  "paper.pdf" 5 10                                        │
└─────────────────────────────────────────────────────────┘
    ↓
返回文本 → 继续翻译
```

---

### 4. deeppapernote (深度论文笔记工作流)

```
用户请求: "/deeppapernote 处理论文"
    ↓
deeppapernote/SKILL.md 触发完整 pipeline
    ↓
需要提取 PDF 源文本、资产
    ↓
┌─────────────────────────────────────────────────────────┐
│  独立路径：deeppapernote 内置 pymupdf                   │
│  scripts/extract_source_text.py                          │
│  scripts/extract_pdf_assets.py                           │
│  scripts/common.py (fitz 封装函数)                       │
└─────────────────────────────────────────────────────────┘
    ↓
直接调用 fitz.open(pdf_path)
    ↓
提取文本、图表、公式、边界框
    ↓
生成 Obsidian 笔记
```

**特点**：
- 完全独立，不依赖 pdf-enhance 或 MCP
- 使用 conda 环境：`conda run -n <env> python scripts/run_pipeline.py`
- 无冲突风险（不与其他工具共享资产）

---

## 防御层级（修复后）

| 层级 | 机制 | 触发条件 | 覆盖范围 | 状态 |
|:---|:---|:---|:---|:---|
| **0 层** | MCP pdf-reader | paper-reader/translator 主动调用 | 论文处理专用 | ✅ 独立运行 |
| **1 层** | PreToolUse Hook | Read 工具调用 .pdf 文件 | 全局（需手动安装） | ⚠️ 可选安装 |
| **2 层** | CLAUDE.md 指令 | 每次会话加载 | 全局 | ✅ 已生效 |
| **3 层** | pdf-enhance skill | 手动调用 `/pdf-enhance` | 通用 PDF 处理 | ✅ 正常 |
| **4 层** | deeppapernote 内置 | deeppapernote 工作流内 | deeppapernote 专用 | ✅ 独立 |

---

## 关键路径对比

### 修复前（存在的问题）

```
pdf-enhance hook → pdf-reader-fallback/read_pdf.py  ❌ 交叉依赖
paper-reader → MCP only                               ❌ 无降级
paper-translator → MCP only                           ❌ 无降级
Hook conda 检测 → 只看当前目录 .conda-env            ❌ 失效
```

### 修复后（当前状态）

```
pdf-enhance hook → pdf-enhance/read_pdf.py           ✅ 自给自足
paper-reader → MCP → 降级 read_pdf.py                ✅ 有备选
paper-translator → MCP → 降级 read_pdf.py            ✅ 有备选
Hook conda 检测 → 当前目录 > skills 仓库 > study    ✅ 智能兜底
```

---

## 实际使用建议

### 场景 1：读取任意 PDF
```bash
# 直接使用 pdf-enhance 脚本
conda run -n study --no-capture-output \
python ~/.claude/skills/pdf-enhance/assets/read_pdf.py "file.pdf"
```

### 场景 2：生成论文笔记
```bash
# 使用 paper-reader（自动选择 MCP 或降级）
/paper-reader
# 或使用 deeppapernote（独立工作流）
/deeppapernote
```

### 场景 3：翻译论文章节
```bash
# 使用 paper-translator（自动选择 MCP 或降级）
/paper-translator
```

### 场景 4：批量 PDF 处理（合并/拆分/OCR）
```bash
# 使用 pdf-enhance 的高级功能
/pdf-enhance
# AI 会引导使用 pypdf/pdfplumber/reportlab/pytesseract 等库
```

---

## 未来优化建议

1. **安装 Hook**（可选）：
   - 编辑 `~/.claude/settings.json`
   - 添加 PreToolUse hook 配置（见 PDF_FIX_PLAN.md）
   - 效果：自动拦截 Read 对 PDF 的调用

2. **统一 conda 环境**：
   - 考虑在所有 PDF skill 中统一使用 `study` 环境
   - 或在项目根目录创建 `.conda-env` 文件

3. **MCP 健康检查**：
   - 定期验证 `npx -y @sylphx/pdf-reader-mcp` 是否可用
   - 离线环境考虑预装 MCP server

4. **监控降级触发**：
   - 记录 MCP → read_pdf.py 降级事件
   - 分析 MCP 失败原因（网络/依赖/版本）
