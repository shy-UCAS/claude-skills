---
name: paper-reader
description: |
  Use when user asks to "read paper", "analyze paper", "summarize paper",
  "读论文", "分析文献", "帮我看一下这篇paper", "论文笔记", or provides a PDF file
  that appears to be an academic paper. Specialized for CV/DL papers.

  Also supports Zotero integration: "读一下这篇论文 ...", "快速看一下这篇论文 ...",
  "批判性分析这篇论文 ...", "读一下 Zotero 里的 XXX", "批量读一下 Zotero 里 VLA 分类下的论文"

  **重要触发词**: "读一下 XXX"、"读一下这篇"、"帮我读" → 必须调用此 skill
context: fork
allowed-tools: Bash, Read, Write, Edit, Glob, Grep, WebFetch, WebSearch
---

> **开始前**: 先跟用户打个招呼 🐕

# 学术论文阅读助手 (Paper Reader)

专注 CV/DL 领域，支持 Zotero 集成和 Obsidian 笔记保存。

## Step 0: 检测项目笔记文件夹结构 + 用户确认 + 读取共享配置

### 0.1 检测当前项目下已有的笔记根文件夹

在读取任何配置之前，**先检测当前工作目录（及常见候选位置）下是否存在与论文笔记相关的文件夹**。目的是避免将笔记保存到错误的路径。

**检测流程（按优先级依次检查）：**

1. 列出当前工作目录（`$CWD`）的**一级子目录**，寻找名称中包含 `PaperNote`、`paper-note`、`papernote`、`paper_notes`、`论文笔记`、`笔记` 等关键词的文件夹
2. 如果找到**恰好一个**匹配的文件夹 → 设该文件夹为 `RAW_DETECTED_NOTES_DIR`
3. 如果找到**多个**匹配的文件夹 → 使用 [[AskUserQuestion]] 让用户选择要用哪一个（选项为各个匹配到的文件夹名称+路径），用户选择后设为 `RAW_DETECTED_NOTES_DIR`
4. 如果找到**零个**匹配的文件夹 → 检查以下 fallback：
   - 检查 `$CWD/PaperNotes/` 是否存在
   - 检查 `$CWD/notes/` 是否存在
   - 检查 `$CWD/paper-notes/` 是否存在
   - 如果以上仍不存在，检查 vault 配置（见 0.4）
5. **如果以上所有检查都无法确定** → 用 AskUserQuestion 向用户确认："在当前项目中没有检测到论文笔记文件夹，请问你想将笔记保存到哪里？" 提供选项包括：
   - 创建并保存到 `{CWD}/PaperNotes/`（推荐）
   - 创建并保存到 `{CWD}/notes/paper-notes/`
   - 由用户手动输入路径

### 0.2 用户确认笔记根文件夹

在 0.1 确定 `RAW_DETECTED_NOTES_DIR` 后，**必须用 [[AskUserQuestion]] 让用户确认根文件夹是否正确**。

原因：不同项目可能有不同的笔记仓库（如本项目的 `PaperNotes/`、另一个项目的 `笔记/`），自动检测不一定总能命中用户预期的位置。

**确认步骤：**

- 向用户展示检测到的根文件夹路径：`RAW_DETECTED_NOTES_DIR`
- 提供以下选项：
  - **"是的，正确"** → 确认，进入 0.3
  - **"不是，让我选择其他文件夹"** → 列出 `$CWD` 下所有一级子目录，让用户从中选择；如果用户需要的文件夹不在列表中，提供"手动输入路径"选项
  - **"创建新的笔记根文件夹"** → 让用户输入新文件夹名称，在 `$CWD` 下创建，设为 `RAW_DETECTED_NOTES_DIR`

用户确认后将 `RAW_DETECTED_NOTES_DIR` 标记为 `DETECTED_NOTES_DIR`。

### 0.3 确定笔记子类别文件夹

在根文件夹确认后，**必须用 [[AskUserQuestion]] 让用户确定笔记应归入哪个子类别文件夹**。

**操作步骤：**

1. 列出 `{DETECTED_NOTES_DIR}` 下的**一级子目录**（排除隐藏目录和 `assets/`、`Concepts/`、`_待整理/`、`_shared/` 等系统目录）
2. 向用户展示找到的子类别列表，提供以下选项：
   - **"放在根目录即可（不分类）"** → `NOTES_PATH = {DETECTED_NOTES_DIR}`
   - **"{子类别名称}"** → `NOTES_PATH = {DETECTED_NOTES_DIR}/{子类别名称}`
   - **"创建新的子类别文件夹"** → 让用户输入子类别名称，在 `{DETECTED_NOTES_DIR}/` 下创建，设为 `NOTES_PATH`
3. **如果列表为空**（根文件夹下还没有任何子类别），额外询问："当前根文件夹下还没有任何子类别文件夹。是否创建一个新的子类别来归类这篇笔记？"
   - 选**"是"** → 输入子类别名称，创建，设为 `NOTES_PATH`
   - 选**"不分类，直接放根目录"** → `NOTES_PATH = {DETECTED_NOTES_DIR}`

### 0.4 读取共享配置

在上述检测和确认完成后，再读取 `../_shared/user-config.json`。如果 `../_shared/user-config.local.json` 存在，再用它覆盖默认值。

**如果 0.2 用户确认了 `DETECTED_NOTES_DIR`**，则用它**覆盖**配置中的 `VAULT_PATH`/`NOTES_PATH`（因为项目内已有现成的笔记体系，比通用配置优先级更高）。

显式生成并在后续统一使用这些变量：

- `VAULT_PATH`: 从检测结果或配置中确定
- `NOTES_PATH`: 由 0.3 确定（根目录或子类别目录）
- `CONCEPTS_PATH`: `{NOTES_PATH}/{concepts_folder}`（如果 `{NOTES_PATH}/Concepts/` 存在则使用它，否则为 `{NOTES_PATH}/../Concepts/`）
- `ZOTERO_DB`
- `ZOTERO_STORAGE`
- `AUTO_REFRESH_INDEXES`
- `GIT_COMMIT_ENABLED`
- `GIT_PUSH_ENABLED`

其中：

- `NOTES_PATH = {VAULT_PATH}/{paper_notes_folder}` 或 `{DETECTED_NOTES_DIR}` 或 `{DETECTED_NOTES_DIR}/{子类别}`
- `CONCEPTS_PATH = {NOTES_PATH}/{concepts_folder}`
- `GIT_PUSH_ENABLED` 只有在 `GIT_COMMIT_ENABLED=true` 时才可能为真

**在进入 Step 1 之前**，通过 SendMessage 向用户报告最终确定的笔记保存路径，供用户最终确认。

## 1. 接收论文

| 输入方式 | 示例 | 处理方法 |
|----------|------|----------|
| PDF 路径 | `/path/to/paper.pdf` | 直接 Read |
| arXiv 链接 | `https://arxiv.org/abs/xxxx` | WebFetch |
| Zotero 分类 | "VLA 分类的论文" | 查询数据库 → 列出 → 用户选择 |
| Zotero 搜索 | "Zotero 里的 π0.5" | 搜索标题 → 找到 PDF |
| 无 PDF | Zotero 条目无附件 | 从网上获取（见下方） |

### 无 PDF 时的获取流程

1. `python3 assets/zotero_helper.py info {item_id}` 获取论文信息
2. 按优先级获取：arXiv HTML > arXiv PDF > DOI > WebSearch 标题
3. 判断 arXiv ID：从 URL / Zotero extra 字段 / 标题搜索
4. 推荐直接 WebFetch `https://arxiv.org/html/{arxiv_id}`，无需下载
5. 跳过条件：既无 PDF 也无在线来源 / 非论文内容

> Zotero 详细操作见 `references/zotero-guide.md`

### 1.1 判断文档类型

PDF 读取后，通过以下特征判断文档类型：

| 特征 | 论文 (Paper) | 教材章节 (Textbook Chapter) |
|------|-------------|---------------------------|
| 页数 | 通常 ≤15 页 | 通常 ≥15 页 |
| 编号模式 | `(1)`, `(2)` 或 `Figure 1` | `(10.1)`, `(10.2)` 两层编号 |
| 结构关键词 | Abstract, Method, Experiment | Theorem, Lemma, Algorithm, Box |
| 公式密度 | 3-15 个 | 15-40 个 |

判断为 **Textbook** 类型：切换到**教材专用工作流**（见 Step 3B）。
判断为 **Paper** 类型：维持现有流程不变。

### 1.5 构建 Formula Inventory（教材类型必做）

**目标**：提取文档中所有编号公式，获得完整的 Formula Inventory，供后续生成与回溯检查使用。

**方法**：

1. 用 PDF 工具分段读取全文（每 3-5 页一组），拼接为完整文本
2. 通过 grep 提取所有 **`(x.y)`** 模式的公式编号：
   ```bash
   grep -oP '\(\d+\.\d+\)' "{text_file}" | sort -t. -k1n -k2n | uniq
   ```
3. 同时提取 Theorem / Lemma / Algorithm / Box 的声明行

**输出**（写入笔记文件开头作为注释）：

```
--- Formula Inventory ---
来源: {文档名}
总公式数: {N}
Theorem: {T} 个
Lemma: {L} 个
Algorithm: {A} 个
Box (Proof): {B} 个
各 Section 分布:
  x.1: {(x.y), (x.z), ...}
  x.2: {(x.y), (x.z), ...}
  ...
缺公式编号: (无 / 列出清单)
```

**用途**：
- 区分各 Section 边界（根据公式编号的跳变）
- 每生成一个 Section，回查并标记已覆盖的公式编号
- Step 6 自检时通过 grep diff 验证覆盖率

> 详细规范见 `references/formula-standards.md`

## 2. 阅读模式

| 模式 | 触发词 | 输出 |
|------|--------|------|
| **快速摘要** | "快速看一下"、"quick" | 3-5 句核心贡献 |
| **完整解析** | "详细分析"、默认 | 结构化笔记（用论文模板） |
| **批判分析** | "批判性分析"、"critique" | 方法论优缺点评估 |
| **知识提取** | "提取公式"、"技术细节" | Formula Inventory + 核心公式 |
| **教材全量笔记** | 自动（textbook 时默认） | Formula Inventory + per-Section 逐节笔记 |

## 3. 笔记生成

**模板**: 严格遵循 `assets/paper-note-template.md`，不可自行简化。

### 核心质量规则

1. **零遗漏**: 论文中所有 Figure、所有公式、所有 Table 必须全部出现在笔记中
2. **内联概念链接**: 正文中首次出现的技术术语必须用 `[[概念]]` 链接，不仅仅是结尾
3. **严禁 ASCII 流程图**: 用结构化 Markdown 列表 + `$数学符号$` 描述架构
4. **公式完整性**: 每个公式必须有名称（`[[概念|名称]]`）、LaTeX 公式、含义、符号说明
5. **图片外链优先**: arXiv HTML / 项目主页 / GitHub，找不到再本地下载

> 公式/图片/表格的详细质量规范见 `references/quality-standards.md`

### 图片获取流程（多源 fallback）

**目标**: 确保笔记中包含论文的**所有 Figure**，先统计论文 Figure 总数再逐一获取。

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
7. **URL 去重**：写入前检查 URL 中是否有重复的 arxiv_id 路径段（如 `2603.05312v1/2603.05312v1/`），有则删除重复段。详见 `references/image-troubleshooting.md`

> ar5iv 编号不一定对应 Figure 编号，排错见 `references/image-troubleshooting.md`

### 图片可靠性保障（生成后自动执行）

笔记保存后，运行图片可达性检查脚本，自动将不可访问的外链图片下载到本地：
```bash
python3 ../daily-papers/download_note_images.py "{笔记完整路径}"
```
- 可达的外链保持不动，不可达的自动下载到 `assets/` 并替换为 Obsidian wikilink
- 如有本地化操作，frontmatter `image_source` 自动更新为 `mixed`

### 公式格式（严格规范）

所有数学公式和符号**必须**使用最规范的 LaTeX 格式编写，遵循以下严格规则：

#### 1. 公式块规范

- **行内公式**使用 `$...$`（如 `$v_\pi(s)$`、`$\mathbb{E}[R_{t+1}]$`、`$\alpha_t$`）
- **独立公式**使用 `$$...$$` 块，前后各留一个空行
- 超长公式必须在 `$$` 块内使用 `\begin{aligned}` 分行对齐
- 每个公式块必须有**名称**（`[[概念|名称]]`）、**LaTeX 公式**、**含义解释**、**符号说明**

#### 2. 符号书写规范（必须遵守）

| 类别 | 正确写法 | 错误写法 | 说明 |
|------|----------|----------|------|
| **下标** | `$v_\pi(s)$`、`$s_{t+1}$`、`$a_t$` | `$v_pi(s)$`、`$s_{t+1}$`（漏花括号） | 多字符下标必须用 `{}` 包裹 |
| **上标** | `$x^2$`、`$e^{(i)}$`、`$q^*(s,a)$` | `$x^2$`（正确）、`$e^{(i)}$`（花括号包裹） | 上标多字符同样需要 `{}` |
| **希腊字母** | `$\pi$`、`$\gamma$`、`$\alpha$`、`$\beta$`、`$\epsilon$`、`$\theta$`、`$\rho$` | 直接写 `pi`、`gamma` | 所有希腊字母必须加 `\` 前缀 |
| **花体/黑板体** | `$\mathbb{E}$`、`$\mathcal{S}$`、`$\mathcal{A}$`、`$\mathbb{R}$` | `$E$`、`$S$` | 期望用 `$\mathbb{E}$`，集合用 `$\mathcal{S}$`、`$\mathcal{A}$` |
| **粗体向量** | `$\mathbf{v}_\pi$`、`$\mathbf{1}_n$` | `$v_\pi$`（向量漏粗体） | 矩阵和向量用 `\mathbf{}` |
| **算子/函数** | `$\max_{a}$`、`$\arg\max$`、`$\log$`、`$\ln$`、`$\nabla$`、`$\sum$` | `$max_a$`（无 `\`） | 数学算子必须有 `\` 前缀 |
| **偏微分** | `$\nabla_\theta J(\theta)$` | `$nabla_theta J(theta)$` | 梯度算子为 `\nabla` |
| **概率分布** | `$A \sim \pi(\cdot|S,\theta)$`、`$S \sim d_\pi$` | `$A ~ pi(.|S,theta)$` | "服从分布"用 `\sim` |
| **条件概率** | `$\pi(a|s,\theta)$` | `$\pi(a\|s,\theta)$`（多余反斜杠） | 竖线 `|` 在 LaTeX 中 **直接写**，**不要**转义 |
| **花括号** | `$\{s_1, s_2, \dots\}$` | `${s_1, s_2, ...}$` | 文字花括号必须转义 `\{` `\}` |
| **省略号** | `$\dots$`（文本）、`$\cdots$`（居中） | `$...$` | 使用标准省略号命令 |
| **空集/空维度** | `$\emptyset$` | `$Φ$` | 使用 `\emptyset` |

#### 3. 常见符号的 LaTeX 写法速查表

```
期望     →   \mathbb{E}
方差     →   \operatorname{var}  或  \mathbb{V}
集合     →   \mathcal{S}、\mathcal{A}、\mathcal{X}、\mathcal{R}
实数集   →   \mathbb{R}
概率     →   \Pr
状态值   →   v_\pi(s)           ✓     (不是 v_pi(s))
动作值   →   q_\pi(s,a)         ✓     (不是 q_pi(s,a))
最优值   →   v^*(s)、q^*(s,a)   ✓
TD误差   →   \delta_t           ✓     (不是 delta_t)
梯度     →   \nabla_\theta      ✓     (不是 nabla_theta)
梯度算子 →   \nabla_w           ✓
策略     →   \pi(a|s,\theta)    ✓     (竖线不转义)
奖励     →   R_{t+1}、r_{t+1}   ✓     (多字符下标)
平稳分布 →   d_\pi(s)           ✓
折扣因子 →   \gamma             ✓     (不是 gama)
学习率   →   \alpha_t           ✓
更新方向 →   \leftarrow 或 :=   ✓     (不是 <- 或 =)
张量积   →   \otimes           ✓
范数     →   \|\cdot\|         ✓     (双竖线转义)
空集     →   \emptyset         ✓
```

#### 4. 特殊构造规范

- **条件期望**：
  $$
  \mathbb{E}[R_{t+1} + \gamma v_\pi(S_{t+1}) \mid S_t = s]
  $$
  竖线用 `\mid`（条件符号）而非 `|`

- **求导/偏导**：
  $$
  \frac{\partial J}{\partial \theta} \quad \text{或} \quad \nabla_\theta J(\theta)
  $$

- **极限/求和范围**：
  $$
  \sum_{s \in \mathcal{S}} \quad \lim_{n \to \infty} \quad \prod_{i=1}^{n}
  $$

- **链式法则**：
  $$
  \nabla_\theta \mu(s) \cdot \left.\nabla_a q_\mu(s,a)\right|_{a=\mu(s)}
  $$
  代入求值用 `\left. ... \right|_{...}`

- **矩阵/向量**：
  - 列向量用 `\begin{bmatrix} ... \end{bmatrix}` 或直接 `[x_1, x_2, \dots]^T`
  - 转置用 `^T`（不用 `'` 或 `^t`）

- **Kronecker 积**：
  $$
  A \otimes B
  $$

- **范数**：
  - 欧几里得范数：`\|x\|_2`
  - 加权范数：`\|x\|_D`（其中 $D$ 为权重矩阵）

#### 5. 公式周围必须保留空行

```
正确：
$$
v_{t+1}(s_t) = v_t(s_t) - \alpha_t(s_t)\big[v_t(s_t) - (r_{t+1} + \gamma v_t(s_{t+1}))\big]
$$

错误：
$$v_{t+1}(s_t) = v_t(s_t) - \alpha_t(s_t)\big[v_t(s_t) - (r_{t+1} + \gamma v_t(s_{t+1}))\big]$$
```

#### 6. 每个公式必须包含的四要素

```markdown
### 公式 (7.1)：[[TD算法|TD更新规则]]

$$
v_{t+1}(s_t) = v_t(s_t) - \alpha_t(s_t)\big[v_t(s_t) - (r_{t+1} + \gamma v_t(s_{t+1}))\big]
$$

**含义**：新估计 = 旧估计 - 学习率 × (旧估计 - TD目标)

**符号**：
- $v_t(s_t)$：时间 $t$ 时状态 $s_t$ 的估计值
- $\alpha_t(s_t)$：时间 $t$ 时状态 $s_t$ 的学习率
- $r_{t+1}$：状态 $s_t$ 转移后获得的即时奖励
- $\gamma$：折扣因子
```

### 3B. 教材章节笔记生成（Textbook 类型自动触发）

当文档类型判断为 Textbook 时**不使用论文模板**，改用以下 per-Section 遍历流程。

**核心策略**：逐 Section 独立读取 → 独立提取公式 → 合并去重 → Formula Inventory 交叉验证。

#### 3B.1 Section 分割

根据 Formula Inventory 的编号跳变和目录结构确定 Section 边界。参考方式：
- 搜索 PDF 中的 `## x.x` 或 `Section x.x` 标题行
- 按 Formula Inventory 中公式编号的段落连续性划分

#### 3B.2 Per-Section 循环

对每个 Section，逐一执行：

1. **读取该 Section 的完整 PDF 页**：
   - **首选**: 使用 `mcp__pdf-reader__read_pdf` MCP 工具，指定 pages 参数
   - **降级**: MCP 不可用时，使用 `python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" "<pdf_path>" <start_page> <end_page>` 或 `conda run -n study --no-capture-output python "$HOME/.claude/skills/pdf-enhance/assets/read_pdf.py" "<pdf_path>" <start_page> <end_page>`
2. **提取以下结构**（保持原始编号）：
   - **Theorem**: 完整陈述 + 证明关键技巧（不需要全部代数推导，但要指出证明思路）
   - **Lemma**: 完整陈述 + 证明思路
   - **Algorithm**: 完整伪代码块（**不得省略或简化算法步骤**）
   - **Box**: 完整内容（Box 包含核心证明或背景知识）
   - **公式**: 该 Section 中所有编号公式，每个包含名称、LaTeX、含义、符号说明
3. **输出该 Section 笔记片段**，从 Formula Inventory 标记已覆盖的公式编号

> 复杂章节（公式 >10 个或 Theorem >2 个）可使用 Agent 工具（subagent_type=general-purpose）单独处理，prompt 中包含该 Section 的页码范围 + Formula Inventory 子集。

#### 3B.3 合并与去重

合并各 Section 片段为完整笔记：
- 统一符号表（合并各 Section 的符号速查表）
- 去除重复内容
- 添加：元信息、一句话总结、结构总览、公式速查清单、自检清单

#### 3B.4 Formula Inventory 回溯验证

```bash
# 1. 从笔记中提取所有出现的公式编号
grep -oP '\(\d+\.\d+\)' "{note_file}" | sort -t. -k1n -k2n | uniq > note_formulas.txt

# 2. 与 Formula Inventory 做 diff
diff <(cat inventory_formulas.txt) note_formulas.txt
```

**硬性要求**：覆盖率未达 100% 时，必须：
1. 读取缺失公式所在页
2. 补写缺失内容
3. 重新 diff 验证
4. 直至 100% 才进入 Step 4

#### 3B.5 笔记模板

教材笔记使用 `assets/paper-note-template.md` 中的**教材章节模板**（以 `<!-- === 教材章节模板 === -->` 分隔标识），而非论文模板。

## 4. Obsidian 保存

### 文件命名

只用**方法名/模型名**：`{方法名}.md`（如 `Pi05.md`，不加年份前缀）。
方法名判断：标题冒号前 / Abstract 中 "We propose XXX" / 希腊字母转 ASCII。
不确定时保存到 `_待整理/`。

### 保存路径

**使用 Step 0 确定的路径**。笔记的最终保存路径按以下优先级确定：

1. 如果 Step 0 检测到了笔记根文件夹且用户确认了子类别，则保存到子类别目录下：`{NOTES_PATH}/{方法名}.md`
2. 如果用户选择了不分类，则保存到根目录下：`{DETECTED_NOTES_DIR}/{方法名}.md`
3. 否则按原逻辑：`{NOTES_PATH}/{zotero_collection_path}/{方法名}.md`
4. **无论哪种情况**：
   - 相关的图片文件保存在 `{NOTES_PATH}/assets/{方法名}_fig{N}_{描述}.png`
   - 如果有 `Concepts/` 子文件夹，则 `CONCEPTS_PATH = {NOTES_PATH}/Concepts/`

> ⚠️ **禁止**：不得在与用户当前工作目录无关的路径下创建笔记或文件夹（如 `~/Documents/`、`C:/Users/.../obsidian/` 等）。所有文件必须保存在项目工程目录下或其子目录中。

### YAML frontmatter

```yaml
---
title: "论文标题"
method_name: "MethodName"
authors: [Author1, Author2]
year: 2025
venue: arXiv
tags: [tag1, tag2]  # 小写连字符，3-8 个
zotero_collection: 3-Robotics/1-VLX/VLA
image_source: online
created: YYYY-MM-DD
---
```

Tags 判断：看 Related Work 小标题 + Abstract 关键词。第一个 tag 是最核心主题。

### 保存后自动执行

1. 只有在 `AUTO_REFRESH_INDEXES=true` 时才刷新目录页：
   ```bash
   python3 ../_shared/generate_concept_mocs.py
   python3 ../_shared/generate_paper_mocs.py
   ```
2. 只有在 `GIT_COMMIT_ENABLED=true` 时才做 git：
   - 先确认 `VAULT_PATH/.git` 存在
   - `git add {新增文件} {paper_notes_folder}/` 后必须真的有 staged changes
   - 满足条件后再执行：
   ```bash
   cd {VAULT_PATH} && git add {新增文件} {paper_notes_folder}/ && git commit -m "add paper note: {方法名}"
   ```
   - 只有在 `GIT_PUSH_ENABLED=true` 且仓库已配置远端时才 push

## 5. 概念库维护（每篇论文必做）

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
- [ ] **（教材类型）Formula Inventory 覆盖率 100%？**（____/____ 已覆盖，grep diff 确认无缺失）
- [ ] **（教材类型）所有 Theorem 已包含（编号完整）？**
- [ ] **（教材类型）所有 Algorithm 有完整伪代码？**
- [ ] **（教材类型）所有 Box 内容保留？**
- [ ] 所有公式都在笔记中（变量一致、无冲突）？
- [ ] 所有 Table 完整保留（所有行列）？
- [ ] 正文中技术术语有 `[[概念]]` 内联链接？
- [ ] 概念库已更新（缺失的概念已创建）？
- [ ] 图片可用（外链可加载 / 本地 >10KB）？

> **教材类型**：Step 6 必须执行 Formula Inventory 的 grep diff 检查（见 `references/formula-standards.md`），并将覆盖率写入笔记 frontmatter。

## 7. 交互式功能

完成解析后询问：深入解释？对比其他论文？保存到 Obsidian？
保存后自动创建缺失概念笔记，报告新增概念数量。

## 8. 批量处理

支持 Zotero 分类批量处理（默认递归子分类）。流程：递归获取论文 → 去重 → 跳过已有笔记 → 依次处理 → 汇总。

## 参考文件（按需查阅）

- **`references/zotero-guide.md`** — Zotero 查询、分类、PDF 路径获取、智能分类判断
- **`references/image-troubleshooting.md`** — ar5iv 图片编号对应、PDF 提取备选
- **`references/concept-categories.md`** — 概念自动归类的 17 个子目录规则 + 模板
- **`references/quality-standards.md`** — 公式/图片/表格的详细质量规范 + 教材提取规范
- **`references/formula-standards.md`** — Formula Inventory 构建与交叉验证流程（教材类型必用）
