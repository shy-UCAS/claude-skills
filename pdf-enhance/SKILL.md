---
name: pdf-enhance
description: |
  Unified PDF processing skill — read PDFs reliably with pymupdf, extract
  text/tables, merge/split/rotate, create new PDFs, fill forms, OCR scanned
  documents, add watermarks, and encrypt/decrypt.
  Merged from: pdf + pdf-reader-fallback.
trigger_words: ["pdf", "pdf-enhance", "read pdf", "merge pdf", "split pdf", "extract table", "create pdf", "fill pdf form", "ocr pdf", "watermark pdf", "encrypt pdf", "pdf读不了", "pdf打不开", "Read PDF failed"]
user-invocable: true
---

# pdf-enhance: 统一 PDF 处理工具

## 能力概览

| 能力 | 使用方式 | 来源 |
|:---|:---|---:|
| **读取文字内容** | `read_pdf.py` (pymupdf) — 即用脚本 | pdf-reader-fallback |
| **提取表格** | pdfplumber 代码片段 | pdf |
| **合并/拆分/旋转/元信息** | pypdf 代码片段 | pdf |
| **创建 PDF** | reportlab 代码片段 | pdf |
| **OCR 扫描件** | pytesseract + pdf2image 代码片段 | pdf |
| **水印/加密/解密** | pypdf / qpdf 代码片段 | pdf |
| **填写表单** | 见 `forms.md` + `scripts/` | pdf |

---

## 文件结构

```
~/.claude/skills/pdf-enhance/
├── SKILL.md                  ← 本指南
├── assets/
│   └── read_pdf.py           ← 文本读取脚本 (pymupdf)
├── hooks/
│   └── intercept-pdf-read.ps1 ← PreToolUse Hook
├── forms.md                  ← 表单填写指南
├── reference.md              ← 高级用法参考
├── LICENSE.txt               ← 许可
└── scripts/                  ← 表单处理脚本
    ├── check_bounding_boxes.py
    ├── check_fillable_fields.py
    ├── convert_pdf_to_images.py
    ├── create_validation_image.py
    ├── extract_form_field_info.py
    ├── extract_form_structure.py
    ├── fill_fillable_fields.py
    └── fill_pdf_form_with_annotations.py
```

---

## PDF 读取（pymupdf）

**不要用 Read 工具读取 .pdf 文件。** 使用 `read_pdf.py` 脚本代替。

### 快速使用

```bash
# 读全文
python "<skill>/assets/read_pdf.py" "paper.pdf"

# 读指定页码范围 (1-indexed)
python "<skill>/assets/read_pdf.py" "paper.pdf" 1 10

# 只看元信息
python "<skill>/assets/read_pdf.py" "paper.pdf" --info

# 大 PDF 分批读
python "<skill>/assets/read_pdf.py" "paper.pdf" --info   # 先看总页数
python "<skill>/assets/read_pdf.py" "paper.pdf" 1 10
python "<skill>/assets/read_pdf.py" "paper.pdf" 11 20
```

将 `<skill>` 替换为 `%USERPROFILE%\.claude\skills\pdf-enhance`（Windows）或 `~/.claude/skills/pdf-enhance`（Linux/Mac）。

### Conda 环境适配

如果项目根目录存在 `.conda-env` 文件：

```bash
conda run -n <env_name> --no-capture-output python "<skill>/assets/read_pdf.py" "paper.pdf"
```

### 三层防御架构

本 skill 通过三层机制确保 PDF 读取永不失败：

| 层级 | 机制 | 作用 | 触发方式 |
|:---|:---|---:|:---|
| **第一层** | PreToolUse Hook | 拦截 Read 对 .pdf 调用，阻止失败发生 | 自动（Read .pdf 时触发） |
| **第二层** | CLAUDE.md 指令 | 告知 AI 始终用 pymupdf 读 PDF | 自动（每次会话加载） |
| **第三层** | 本 Skill | 手动调用 `/pdf-enhance` 读取 | 手动 |

#### Hook 安装（每台新设备执行一次）

Hook 脚本位于 `hooks/intercept-pdf-read.ps1`，通过 git 同步。设备本地配置需要手动检查：

**1. 检查 Hook 注册：**

读取 `~/.claude/settings.json`，确认 `hooks.PreToolUse` 中已有指向 `intercept-pdf-read.ps1` 的条目。如果不存在，合并添加：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -ExecutionPolicy Bypass -File \"<USER_HOME>\\.claude\\skills\\pdf-enhance\\hooks\\intercept-pdf-read.ps1\""
          }
        ]
      }
    ]
  }
}
```

**2. 检查全局 CLAUDE.md：**

读取 `~/.claude/CLAUDE.md`，确认包含 "PDF Reading Fallback" 章节。如果不存在，追加以下内容（路径替换为实际值）：

```markdown
## PDF Reading Fallback

**Read 工具对 PDF 文件存在已知兼容性问题。**
读取 PDF 文件时，**始终使用 pymupdf** 而非 Read 工具：

1. `python "<skill>/assets/read_pdf.py" "<pdf_path>"`
2. `python "<skill>/assets/read_pdf.py" "<pdf_path>" 1 5`
3. `python "<skill>/assets/read_pdf.py" "<pdf_path>" --info`
```

**3. 检查 pymupdf 已安装：**

```bash
python -c "import fitz; print(fitz.__version__)" 2>&1
```

未安装则：`pip install pymupdf`

---

## PDF 编辑操作

### pypdf — 基础操作

#### 合并
```python
from pypdf import PdfWriter, PdfReader
writer = PdfWriter()
for pdf_file in ["doc1.pdf", "doc2.pdf"]:
    reader = PdfReader(pdf_file)
    for page in reader.pages:
        writer.add_page(page)
with open("merged.pdf", "wb") as output:
    writer.write(output)
```

#### 拆分
```python
reader = PdfReader("input.pdf")
for i, page in enumerate(reader.pages):
    writer = PdfWriter()
    writer.add_page(page)
    with open(f"page_{i+1}.pdf", "wb") as output:
        writer.write(output)
```

#### 提取元信息
```python
reader = PdfReader("document.pdf")
meta = reader.metadata
print(f"Title: {meta.title}, Author: {meta.author}")
```

#### 旋转页面
```python
page = PdfReader("input.pdf").pages[0]
page.rotate(90)
writer = PdfWriter()
writer.add_page(page)
writer.write("rotated.pdf")
```

### pdfplumber — 表格提取

```python
import pdfplumber
with pdfplumber.open("document.pdf") as pdf:
    for i, page in enumerate(pdf.pages):
        tables = page.extract_tables()
        for j, table in enumerate(tables):
            print(f"Table {j+1} on page {i+1}:")
            for row in table:
                print(row)
```

高级用法（导出到 Excel）见 pdfplumber 官方文档。

### reportlab — 创建 PDF

```python
from reportlab.lib.pagesizes import letter
from reportlab.pdfgen import canvas
c = canvas.Canvas("hello.pdf", pagesize=letter)
c.drawString(100, 700, "Hello World!")
c.save()
```

**重要**：不要用 Unicode 上标/下标字符（₀₁₂₃₄₅₆₇₈₉），ReportLab 内置字体不包含这些字形。用 XML 标签替代：

```python
from reportlab.platypus import Paragraph
Paragraph("H<sub>2</sub>O", styles['Normal'])  # 下标
Paragraph("x<super>2</super>", styles['Normal'])  # 上标
```

---

## 命令行工具

### qpdf
```bash
# 合并
qpdf --empty --pages file1.pdf file2.pdf -- merged.pdf
# 拆分页
qpdf input.pdf --pages . 1-5 -- pages1-5.pdf
# 旋转
qpdf input.pdf output.pdf --rotate=+90:1
# 解密
qpdf --password=mypassword --decrypt encrypted.pdf decrypted.pdf
```

### pdftotext (poppler-utils)
```bash
pdftotext input.pdf output.txt
pdftotext -layout input.pdf output.txt     # 保留布局
pdftotext -f 1 -l 5 input.pdf output.txt  # 1-5 页
```

### pdftk（可用时）
```bash
pdftk file1.pdf file2.pdf cat output merged.pdf
pdftk input.pdf burst                    # 拆分为单页
```

---

## 常见任务

### OCR 扫描件
```python
import pytesseract
from pdf2image import convert_from_path
images = convert_from_path('scanned.pdf')
text = "".join(pytesseract.image_to_string(img) for img in images)
```

### 水印
```python
watermark = PdfReader("watermark.pdf").pages[0]
writer = PdfWriter()
for page in PdfReader("document.pdf").pages:
    page.merge_page(watermark)
    writer.add_page(page)
writer.write("watermarked.pdf")
```

### 提取图片
```bash
pdfimages -j input.pdf output_prefix
```

### 密码保护
```python
writer = PdfWriter()
for page in PdfReader("input.pdf").pages:
    writer.add_page(page)
writer.encrypt("userpassword", "ownerpassword")
writer.write("encrypted.pdf")
```

---

## Cleanup Rule

PDF 操作中如果产生了**中间脚本或临时文件**（如为了跑通脚本临时写入的 `.py` 文件、中间图片 dump 等），必须：

1. **追踪**——记录本次会话中创建的所有临时文件
2. **清理**——当前任务结束或切换到无关任务前统一删除，注意不要误删、多删除
3. **不误删**——代码仓库中的原始内容、原始 PDF、用户脚本、`~/.claude/skills/` 下的永久工具不能碰；不确定时先问用户

---

## 快速参考

| 任务 | 最佳工具 | 做法 |
|:---|---:|:---|
| 读取文字 | pymupdf | `read_pdf.py <file>` |
| 提取表格 | pdfplumber | `page.extract_tables()` |
| 合并 | pypdf / qpdf | `writer.add_page()` / `qpdf --empty --pages` |
| 拆分 | pypdf / qpdf | 单页循环 / `qpdf --pages . 1-5` |
| 创建 PDF | reportlab | Canvas 或 Platypus |
| OCR | pytesseract | 先转图像 |
| 填写表单 | — | 见 `forms.md` |
| 水印 | pypdf | `page.merge_page()` |
| 加密 | pypdf | `writer.encrypt()` |

---

## 下一步

- 表单填写 → 阅读 `forms.md`
- 高级用法（pypdfium2、pdf-lib） → 阅读 `reference.md`
