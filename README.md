# Claude Code Skills

个人 Claude Code 常用 skills 集合，通过 Git 在多台设备间同步，挂载到 `~/.claude/skills/` 目录下使用，并单向分发给 Codex 与 Antigravity。

## 目录结构

```
skills/
├── tools/sync-skills.ps1         # 单向分发到 Codex / Antigravity（见「多工具同步」）
├── tools/lint_skills.py          # SKILL.md 跨工具规范检查（同步前自动运行）
├── sync.json                     # 分发规则：目标目录、路由、外部大仓
├── overrides/                    # 外部技能的本地补丁（同步时注入为 LOCAL_OVERRIDES.md）
├── .githooks/                    # commit / pull 后自动同步
├── paper-reader/                 # 论文阅读与分析（user_config.py 管理项目配置）
├── paper-translator/             # 论文中英对照翻译与深度分析
├── ljg-paper-river/              # 论文溯源与问题演化
├── deeppapernote/                # 单篇论文深度笔记
├── pdf-enhance/                  # PDF 读取与处理（论文技能共用）
├── mineru/  officecli/           # 第三方 CLI 说明书（文档解析 / Office 文件）
├── guizang-ppt-skill/            # 网页 PPT（git submodule）
├── activate-conda-env/           # Conda 环境激活
├── document-changes/             # 变更文档自动生成
├── explain-callflow/             # 调用链分析
├── find-skills/                  # 技能发现与安装
├── five-step/                    # RL 组件五步引导实现
├── git-commit-message/           # Git 提交信息规范
├── graphify/                     # 知识图谱构建
├── save-and-restore-progress/    # 进度保存与恢复
└── understand-code/              # 代码深度理解
```

以下目录只在本机、不入库：`apifox-*/`（仅本机使用）、`ppt-master/`（外部大仓镜像）。

## 多工具同步

只在本仓库编辑技能，不要直接修改 `~/.agents/skills` 或 `~/.codex/skills` 里的副本。

| 目录 | 谁读取 | 放什么 |
| :--- | :--- | :--- |
| `~/.claude/skills` | Claude Code | 唯一编辑源（本仓库） |
| `~/.agents/skills` | Codex + Antigravity | 默认分发目标 |
| `~/.codex/skills` | 仅 Codex | 只给 Codex 的技能（`apifox-*`）与 Codex 自带的 `.system` |

Codex 同时扫描后两个目录，所以同一技能只放其中一处，否则会重复加载。

- **日常**：改完技能直接 `git commit`，`post-commit` hook 自动运行 `tools/sync-skills.ps1`；`git pull` 后同样自动同步。手动运行：`.\tools\sync-skills.ps1`（加 `-DryRun` 只看不写）。
- **路由**：默认发往 `default_targets`；在 `sync.json` 的 `routes` 里按通配名指定例外。技能 Markdown 里 `../<其他技能>/` 的引用视为依赖，脚本会检查两者是否发往同一目标。
- **外部大仓**（`external`）：上游独立克隆在 `~/external-skills/<name>`，只镜像其 skill 子目录；HEAD 和补丁都没变时秒级跳过。升级：在上游目录 `git pull` 后运行同步脚本。本地补丁写在 `overrides/<name>.md`，不要改上游仓库。
- **安全**：脚本只管理自己登记过的目录（记录在各目标的 `.sync-state.json`）。副本被改过会报 `DRIFT` 并跳过，`-Force` 才覆盖；目标已有未登记的同名目录报 `CONFLICT`，`-Adopt` 才接管。删除一律移入回收站，Junction 和含 `.git` 的目录不碰。

## Skills 列表

### 📄 paper-reader

论文阅读与笔记工具。支持 PDF 直接阅读和 Zotero 集成，自动生成结构化笔记，存入 Obsidian 知识库。专长于 CV/DL 领域论文。

触发词：`读论文`、`帮我读这篇`、`分析文献`

### 🌐 paper-translator

学术论文中英对照翻译与深度分析工具。按章节进行段落级双语翻译，附带公式拆解、关键洞察分析和术语速查。翻译开头部分时附带 Abstract 分析，翻译结论部分时回顾全文逻辑链。

触发词：`翻译分析这篇论文`、`翻译第X节`、`中英对照翻译`、`对照翻译`

### 🧠 graphify

将任意输入（代码、文档、论文、图片、视频）转化为持久化知识图谱，支持共同体检测、路径查询和图谱解释。输出为 Obsidian vault 兼容格式。

触发词：`/graphify`

### 📝 understand-code

深度代码理解工具，拆解语法、说明实现原理、阐明在当前项目中的作用与上下文。适用于阅读 vibe coding 产物或复盘陌生代码段。

触发词：`解释这段代码`、`这个函数是做什么的`

### 🔄 save-and-restore-progress

在对话上下文过长或中断时，将任务执行进度保存到本地文件，在新对话中恢复继续工作。

触发词：`保存进度`、`恢复进度`

### 📚 git-commit-message

结构化 Git 提交信息生成，遵循 Conventional Commits 规范，Markdown 分节格式，中文书写。自动按变更意图分批。

触发词：`/git-commit-message`

### 📋 document-changes

代码改动完成后，根据对话讨论上下文自动生成文档：完整模式输出使用手册 + 架构说明 + 设计决策，简洁模式输出合并文档。

触发词：`记录这些变更`、`生成变更文档`

### 🔗 explain-callflow

生成代码调用流程分析文档，递归梳理函数调用链，总结关键状态、异常分支与输出结构。

触发词：`分析调用链`、`梳理调用流程`

### 🔍 find-skills

帮助发现和安装社区 skills，在技能生态中搜索符合需求的扩展。

触发词：`有没有一个 skill 可以…`、`找一个 skill`

### 🐍 activate-conda-env

为调用方工程选择 Conda 环境，保存到该项目的 `.conda-env`，并维护项目 AGENTS.md/CLAUDE.md 规则；不读取技能仓库配置作为全局默认。

触发：为当前项目配置或切换 Conda 环境；后续 Python 调用遵循项目已保存的选择。

## 论文项目配置

`paper-reader` 在论文项目的 `.paper-reader/user-config.json` 保存设置，不依赖全局 `_shared`。在项目中运行 `python <skill>/user_config.py discover`：优先复用有效配置和唯一已有笔记目录，缺失或有歧义时让用户选择，再运行 `init --notes-dir <目录>` 保存。

默认 `vault_path` 为 `.`、`paper_notes_folder` 为 `PaperNotes`，使用相对路径随项目迁移。Zotero、Obsidian、概念库、索引刷新和自动 Git 操作默认关闭；普通 Markdown 笔记不需要安装这些软件。不要在 skills 仓库创建用户的论文项目配置。

## 安装

在目标设备上克隆此仓库到 `~/.claude/skills/`（含 submodule），再运行一次同步：

```powershell
git clone --recurse-submodules git@github.com:shy-UCAS/claude-skills.git ~/.claude/skills
~/.claude/skills/tools/sync-skills.ps1 -DryRun   # 先看会做什么
~/.claude/skills/tools/sync-skills.ps1           # 分发到 Codex / Antigravity、克隆外部大仓、启用 git hooks
```

目标目录里若已有旧副本，脚本会报 `CONFLICT` / `STALE`，核对后加 `-Adopt` 接管或清理。

首次在论文项目使用时检测并选择笔记目录，配置写入该项目的 `.paper-reader/user-config.json`；复制项目到新电脑时一并携带此文件。
