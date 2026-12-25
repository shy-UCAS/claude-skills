---
name: paper-reader
description: |
  Use when user asks to "read paper", "analyze paper", "summarize paper",
  "读论文", "分析文献", "帮我看一下这篇paper", "论文笔记", when the task is ordinary paper reading or analysis.
  Specialized for CV/DL papers.

  Also supports Zotero integration: "读一下这篇论文 ...", "快速看一下这篇论文 ...",
  "批判性分析这篇论文 ...", "读一下 Zotero 里的 XXX", "批量读一下 Zotero 里 VLA 分类下的论文"

  Trigger on paper reading requests. For explicit bilingual translation, citation lineage,
  or DeepPaperNote output, use the corresponding specialized skill instead.
  A PDF attachment alone does not trigger this skill unless paper analysis is requested.
context: fork
allowed-tools: Bash, Read, Write, Edit, Glob, Grep, WebFetch, WebSearch
---

> **开始前**: 先跟用户打个招呼 🐕

# 学术论文阅读助手 (Paper Reader)

专注 CV/DL 领域，使用项目级配置保存普通 Markdown 笔记；Zotero、Obsidian 为默认关闭的可选集成。

## Step 0: 定位论文项目与项目配置

配置保存在论文项目的 `.paper-reader/user-config.json`，不读取全局 skills 仓库的 `_shared`。使用当前技能自带的 `user_config.py`；它只用 Python 标准库。

1. 用户明确给出论文项目目录时优先使用；否则从当前任务工作目录向上查找最近的 `.paper-reader/user-config.json`，遇到 Git 项目边界停止。不要把技能安装目录作为论文项目。若当前任务不在论文项目中，用用户给定的论文目录定位，不能确定时询问。
2. 运行 `python "<skill>/user_config.py" discover --project "<project>"`。这个命令只检测，不创建文件。已有配置且目录有效时直接沿用；只检测项目内旧 `user-config.json` 的 `vault_path`、已有 PaperNotes/notes/论文笔记等目录，不扫描全盘或恢复旧全局配置。
3. 只有一个明确已有目录时直接沿用。多个候选时给出推荐并让用户选择；没有候选时推荐 `<project>/PaperNotes`，也允许用户指定其他目录。已有配置的路径失效时同样让用户选择，不自动创建旧电脑的绝对路径。用户已指定目录即视为选择，不重复确认。
4. 首次选择后执行 `python "<skill>/user_config.py" init --project "<project>" --notes-dir "<chosen-directory>"`，将配置写入项目。命令拒绝覆盖现有配置；修改现有目录时只更新相关字段并运行 `show` 验证。不要只在当前会话记住选择。
5. 后续运行 `python "<skill>/user_config.py" show --project "<project>"`。辅助脚本必须从该项目运行，或设置 `PAPER_READER_PROJECT` 指向项目，不能切换到技能目录导致配置定位丢失。

`vault_path` 是兼容字段，表示普通论文项目输出根目录，不要求安装 Obsidian。默认 `vault_path: "."`，`paper_notes_folder: "PaperNotes"`；路径相对项目解析，迁移电脑时复制整个项目即可。外部目录只能由用户明确选择，使用绝对路径时提醒该路径需要在新电脑重新选择。

从项目配置计算 `VAULT_PATH`、`NOTES_PATH`、`CONCEPTS_PATH`。默认关闭 `zotero_enabled`、`obsidian_enabled`、`concepts_enabled`、`auto_refresh_indexes`、`git_commit_enabled`、`git_push_enabled`。关闭 Zotero 时不探测、不查询、不执行分类或批量 Zotero 脚本；本地 PDF、标题、DOI/arXiv 获取与论文分析继续正常执行。

当前项目配置优先于下文模板中的集成示例：`obsidian_enabled=false` 时输出普通 Markdown，将 `[[概念|名称]]` 写为普通名称或实际 Markdown 链接，图片用 `![说明](相对路径)`；`concepts_enabled=false` 时跳过概念库创建及相关自检，不降低论文分析和公式解释要求。行内公式用 `$...$`，独立公式用 `$$...$$`；不要用 `\(...\)` 或 `\[...\]`（Claude 桌面 App、Obsidian 等不渲染）。Claude 桌面 App 会先按 Markdown 解析下划线，同一行（段落、列表项、表格行）里行内公式的 `_` 合计超过 1 个时，可能被当成斜体导致公式显示为原文。因此：同一行的行内公式合计最多 1 个 `_`；更多下标的公式改为顶格独立的 `$$...$$` 块（不缩进进列表），或用 Unicode 写简单符号（如 ω₁、Aₛ）。表格单元格不能放块公式，只用 Unicode 或无下标公式。

配置随项目保存，可跟随项目版本管理；不要自动提交配置或笔记。发现需要确认输出目录时可继续阅读分析原文，依赖目录的保存操作等待用户选择。

## 1. 接收论文

| 输入方式 | 示例 | 处理方法 |
|----------|------|----------|
| PDF 路径 | `/path/to/paper.pdf` | 先复用原文，缺失时按下方统一读取规则获取 |
| arXiv 链接 | `https://arxiv.org/abs/xxxx` | WebFetch |
| Zotero 分类 | "VLA 分类的论文" | 查询数据库 → 列出 → 用户选择 |
| Zotero 搜索 | "Zotero 里的 π0.5" | 搜索标题 → 找到 PDF |
| 无 PDF | Zotero 条目无附件 | 从网上获取（见下方） |

### PDF 原文获取

遵循 [统一读取规则](../pdf-enhance/references/reading.md)：先复用同一版本且覆盖充分的原文（如项目内 `ParsedPapers/` 等高精度全文 Markdown 缓存）；缺失时论文 PDF 默认使用 MinerU 本地解析（`standard`/`advanced` 按项目规范全文落盘并按需读取），MinerU 不可用或失败时再按规则回退到 PyMuPDF。通用技能不可用时可直接使用现有 PDF 工具。读取成功后继续本技能分析，不启动额外的全文提取流程。

### 无 PDF 时的获取流程

1. 从用户给出的标题、DOI 或 arXiv 链接获取论文信息；仅在项目启用 Zotero 且输入为 Zotero 条目时运行 `assets/zotero_helper.py info {item_id}`
2. 按优先级获取：arXiv HTML > arXiv PDF > DOI > WebSearch 标题
3. 判断 arXiv ID：从 URL / Zotero extra 字段 / 标题搜索
4. 推荐直接 WebFetch `https://arxiv.org/html/{arxiv_id}`，无需下载
5. 跳过条件：既无 PDF 也无在线来源 / 非论文内容

> Zotero 详细操作见 `references/zotero-guide.md`

## 2. 阅读模式

| 模式 | 触发词 | 输出 |
|------|--------|------|
| **快速摘要** | "快速看一下"、"quick" | 3-5 句核心贡献 |
| **完整解析** | "详细分析"、默认 | 结构化笔记（用模板） |
| **批判分析** | "批判性分析"、"critique" | 方法论优缺点评估 |
| **知识提取** | "提取公式"、"技术细节" | 公式 + 算法伪代码 |

## 3. 笔记生成

**模板**: 严格遵循 `assets/paper-note-template.md`，不可自行简化。

### 核心质量规则

1. **零遗漏**: 论文中所有 Figure、所有公式、所有 Table 必须全部出现在笔记中
2. **内联概念链接**: 正文中首次出现的技术术语必须用 `[[概念]]` 链接，不仅仅是结尾
3. **严禁 ASCII 流程图**: 用结构化 Markdown 列表 + `$数学符号$` 描述架构
4. **公式完整性**: 每个公式必须有名称（`[[概念|名称]]`）、LaTeX 公式、含义、符号说明
5. **图片来源**: 项目缓存裁图（`.assets/`）优先；没有缓存时外链优先（arXiv HTML / 项目主页 / GitHub），找不到再本地下载

> 公式/图片/表格的详细质量规范见 `references/quality-standards.md`

### 图片获取流程（多源 fallback）

**目标**: 确保笔记中包含论文的**所有 Figure**，先统计论文 Figure 总数再逐一获取。

0. **来源 0 — 项目缓存裁图**（有则首选）：全文缓存旁有 `<论文名>.assets/` 时，按[统一读取规则](../pdf-enhance/references/reading.md)读 `index.md`，把需要的图表复制到笔记资源目录，用本地链接嵌入。缓存已覆盖全部 Figure 就跳过下面的联网步骤，只为缺失或缺边的图走来源 A/B/C。缓存裁图以实际查看为准，不套 10KB 阈值；`image_source` 记为 `local`（混用外链时记 `mixed`）。
1. WebSearch `"{论文标题} arxiv"` 获取 arXiv ID
2. **来源 A — arXiv HTML**（首选）：
   - WebFetch `https://arxiv.org/html/{arxiv_id}` 提取所有 `<figure>` 的标题与 img src URL
   - 统计论文 Figure 总数，确认提取数量是否完整
3. **来源 B — 项目主页**（HTML 404 或图片不全时）：
   - 从摘要/HTML 中查找项目主页 URL（常见模式：`project page`、`github.io`、`our website`）
   - WebFetch 项目主页，提取展示图片（通常包含 teaser / demo 图）
4. **来源 C — PDF 提取**（前两者都失败时）：
   - `pdfimages -png` 从 PDF 中提取，筛选 >10KB 的有效图片
5. 笔记中用 `![Figure X](url)` 外链嵌入
6. 验证：外链可加载 / 本地文件 >10KB
7. **URL 去重（必做）**：写入前检查每个 URL，如果 `https://arxiv.org/html/` 后出现了连续两段相同的 arxiv_id（如 `2607.04988v1/2607.04988v1/`），删除重复段。这是高频 bug，详见 `references/image-troubleshooting.md`
   - 原因：arXiv HTML 中 img src 已含 `{id}v1/` 前缀，拼接时不要再加一次
   - 正确：`https://arxiv.org/html/` + src（如 `https://arxiv.org/html/2607.04988v1/x1.png`）
   - 错误：`https://arxiv.org/html/2607.04988v1/` + src（导致路径重复，返回 404）

> ar5iv 编号不一定对应 Figure 编号，排错见 `references/image-troubleshooting.md`

### 图片可靠性保障（生成后自动执行）

笔记保存后直接验证本次写入的图片（外链可达性、本地文件存在且 >10KB），不可达的外链按 `references/image-troubleshooting.md` 的“选择性本地化”处理；不依赖也不要求安装其他 skill 的脚本。
- 默认本地图片使用普通 Markdown 链接；仅启用 Obsidian 时才允许 wikilink。
- 如有本地化操作，frontmatter `image_source` 自动更新为 `mixed`

### 公式格式

每个公式必须包含：名称（`[[概念|名称]]`）、LaTeX `$$` 块（前后留空行）、含义、符号列表。
`$$` 块前后**必须有空行**否则 Obsidian 不渲染。超长公式用 `aligned` 拆分。

## 4. 项目目录保存（普通 Markdown 为默认）

### 文件命名

只用**方法名/模型名**：`{方法名}.md`（如 `Pi05.md`，不加年份前缀）。
方法名判断：标题冒号前 / Abstract 中 "We propose XXX" / 希腊字母转 ASCII。
不确定时保存到 `_待整理/`。

### 保存路径

默认保存到 `{NOTES_PATH}/{方法名}.md`，沿用用户指定的项目内分类目录。仅启用 Zotero 且获得真实分类时才使用 `{zotero_collection_path}`；不要为了保存而查询 Zotero。

### YAML frontmatter

```yaml
---
title: "论文标题"
method_name: "MethodName"
authors: [Author1, Author2]
year: 2025
venue: arXiv
tags: [tag1, tag2]  # 小写连字符，3-8 个
# 仅在启用 Zotero 且存在真实分类时写入 zotero_collection
image_source: online
created: YYYY-MM-DD
---
```

Tags 判断：看 Related Work 小标题 + Abstract 关键词。第一个 tag 是最核心主题。

### 保存后可选操作

默认只保存本次笔记与必要图片。仅当项目启用索引刷新或 Git 功能时处理对应操作；索引脚本须在当前环境确实存在，否则说明不可用，不引用已删除的全局 `_shared` 脚本。Git 只暂存本次创建/修改的明确文件，推送还要求 `git_push_enabled=true` 且有用户授权。

## 5. 概念库维护（仅 concepts_enabled=true 时执行）

概念库位置：`{CONCEPTS_PATH}`

### 流程

1. **扫描**论文笔记中所有 `[[概念]]` 链接
2. **检查**每个链接对应的概念笔记是否存在（`ls` + `find`）
3. **创建**不存在的概念（不可跳过），自动归类到对应子目录

> 分类规则和模板见 `references/concept-categories.md`

### 自检

- [ ] 笔记中所有 `[[概念]]` 链接的概念笔记都存在？
- [ ] 概念笔记包含本论文作为"代表工作"？

## 6. 完成后自检（合并 checklist）

- [ ] 所有 Figure 都在笔记中（数量与论文一致）？
- [ ] 所有公式都在笔记中（变量一致、无冲突）？
- [ ] 所有 Table 完整保留（所有行列）？
- [ ] 仅启用 Obsidian 时检查概念双链；默认检查普通 Markdown 链接有效性。
- [ ] 仅启用概念库时检查概念笔记是否已更新。
- [ ] 图片可用（外链可加载 / 本地 >10KB）？

## 7. 交互式功能

按用户要求交付解析或保存到已确定的项目目录；不反复询问 Obsidian。仅启用概念库时报告新增概念数量。

## 8. 批量处理

仅项目启用 Zotero 且用户要求按 Zotero 分类批量处理时，执行该流程（默认递归子分类）。普通本地文件批量分析直接使用用户给定的文件列表。流程：递归获取论文 → 去重 → 跳过已有笔记 → 依次处理 → 汇总。

## 参考文件（按需查阅）

- **`references/zotero-guide.md`** — Zotero 查询、分类、PDF 路径获取、智能分类判断
- **`references/image-troubleshooting.md`** — ar5iv 图片编号对应、PDF 提取备选
- **`references/concept-categories.md`** — 概念自动归类的 16 个子目录规则 + 模板
- **`references/quality-standards.md`** — 公式/图片/表格的详细质量规范 + 自检清单
