# Claude Code Skills

个人 Claude Code 常用 skills 集合，通过 Git 在多台设备间同步，挂载到 `~/.claude/skills/` 目录下使用。

## 目录结构

```
skills/
├── paper-reader/user_config.py   # 项目配置检测和加载工具（配置文件随论文项目保存）
├── activate-conda-env/           # Conda 环境激活
├── document-changes/             # 变更文档自动生成
├── explain-callflow/             # 调用链分析
├── find-skills/                  # 技能发现与安装
├── git-commit-message/           # Git 提交信息规范
├── graphify/                     # 知识图谱构建
├── paper-reader/                 # 论文阅读与分析
├── paper-translator/             # 论文中英对照翻译与深度分析
├── save-and-restore-progress/    # 进度保存与恢复
└── understand-code/              # 代码深度理解
```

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

在目标设备上克隆此仓库到 `~/.claude/skills/`：

```bash
git clone <repo-url> ~/.claude/skills/
```

首次在论文项目使用时检测并选择笔记目录，配置写入该项目的 `.paper-reader/user-config.json`；复制项目到新电脑时一并携带此文件。
