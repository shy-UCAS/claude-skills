---
name: pdf-enhance
description: Read, extract, create, or edit PDF files, including tables, forms and scanned-page OCR. Use for PDF operations or a concrete PDF extraction problem. For paper analysis, translation, deep notes or citation lineage, keep the relevant paper skill in charge; use this skill only if PDF processing is needed and usable source content is not already available.
---

# PDF 处理

通用 PDF 操作的唯一入口。论文阅读、翻译、深度笔记和溯源由对应论文技能负责；不要因为输入是 PDF 而启动第二套分析或全文提取流程。

## 读取与复用

按 [读取规则](references/reading.md) 处理：复用合格原文，缺少内容时默认使用 PyMuPDF 按需读取，只有发现具体质量问题才切换工具或 OCR。已有专用证据流水线（例如 DeepPaperNote）时，直接使用其产物。

`<skill>` 指本 SKILL.md 所在目录，脚本和参考文件都相对该目录定位，不绑定另一份 Claude/Codex 安装。

```bash
# 读取指定页面，页码从 1 开始，包含首尾页
python "<skill>/assets/read_pdf.py" "document.pdf" 1 5
# 需要了解页数等信息时使用
python "<skill>/assets/read_pdf.py" "document.pdf" --info
# 任务确实需要全文时，省略页码
python "<skill>/assets/read_pdf.py" "document.pdf"
```

沿用用户已指定的 Python/Conda 环境；项目有 `.conda-env` 时使用其中的环境，不硬编码 `study`。只在所需依赖缺失时处理该依赖，不在普通读取中安装 Hook、修改全局配置或检查所有可选工具。

## 按操作选择工具

| 操作 | 工具与参考 |
| --- | --- |
| 文字、元信息、指定页读取 | PyMuPDF，`assets/read_pdf.py` |
| 表格提取 | pdfplumber，仅处理需要的页面 |
| 合并、拆分、旋转、水印、加密/解密 | pypdf；必要时用 qpdf |
| 创建 PDF | ReportLab；中文选择包含中文字形的字体 |
| 图片提取 | PyMuPDF 或 pdfimages；整张图由多个对象构成时使用页面裁剪 |
| 扫描件 OCR | pytesseract + pdf2image，或已有可用 OCR 工具；只处理缺失文字的页面 |
| 表单填写 | 先读 [forms.md](forms.md)，使用现有 `scripts/` |

常见编辑、OCR 与创建示例见 [operations.md](references/operations.md)，仅在需要对应操作时读取。高级布局、pypdfium2、pdf-lib 等见 [reference.md](reference.md)。不要为简单任务加载全部参考文件或依次运行所有工具。

## 输出与临时文件

- 保留原始 PDF，编辑结果默认写入新文件，除非用户要求覆盖。
- 检查与任务相关的结果：页数/页序、目标表格或字段、输出页面显示。提取成功不代表公式或多栏顺序一定准确；必要时查看相关页面。
- 区分临时文件与需要复用的正文、证据文件、图片和最终产物。仅清理本次创建且已不再需要的临时文件，完成后验证；保留仍供后续分析使用的材料。
- 旧 Hook 脚本仅用于兼容已有安装。普通 PDF 任务不启用或安装它；维护时见 [maintenance.md](references/maintenance.md)。
