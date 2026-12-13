# PDF 技能分工

通用 PDF 技能只保留 `pdf-enhance`。旧 `pdf` 和 `pdf-reader-fallback` 的基础能力已整合，其独立目录及本次迁移备份均已删除。

| 用户任务 | 主流程 |
| --- | --- |
| PDF 读取、提取、编辑、创建、表单、OCR | pdf-enhance |
| 普通论文阅读和分析 | paper-reader |
| 章节翻译和分析 | paper-translator |
| 深度笔记和证据整理 | deeppapernote 自有流水线 |
| 论文溯源 | ljg-paper-river |

按 [统一读取规则](pdf-enhance/references/reading.md) 复用合格原文；缺失才提取，具体质量问题才换工具。论文 PDF 默认用 MinerU（conda 环境 `mineru`）本地解析，失败回退 PyMuPDF；其他 PDF 默认 PyMuPDF。MCP 为可选工具，Hook 为旧安装兼容资源，不是自动运行的前置步骤。

本仓库 `pdf-enhance/` 作为维护源，Codex 的同名副本本次同步。论文技能只改读取入口和必要触发边界，各副本原有分析功能分别保留；DeepPaperNote 的版本合并另行处理。
