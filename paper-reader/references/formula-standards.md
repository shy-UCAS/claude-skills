# Formula Standards — 公式提取与交叉验证规范

## 1. Formula Inventory 定义

Formula Inventory 是文档中**所有编号公式的完整清单**。每个条目包含：

- 公式编号（如 `(10.1)`）
- 公式类型（公式 / Theorem / Lemma / Algorithm / Box）
- 所属 Section
- 笔记中是否已覆盖（✅ / ❌）

## 2. 提取方法

### 方法 A：grep 自动提取（推荐，有 PDF 文本时）

```bash
# 从全量 PDF 文本中提取所有 (x.y) 编号
grep -oP '\(\d+\.\d+\)' "{full_text_file}" | sort -t. -k1n -k2n | uniq
```

### 方法 B：分段提取（被截断时的 fallback）

当 pdf-reader MCP 输出的 resultBudget 限制导致单次读取不全时：

1. 每 3-5 页一组分段读取 PDF
2. 将各段文本拼接为完整文本文件
3. 在完整文件上执行 grep

### 方法 C：手动对照（PDF 无文本层时）

逐页翻阅 PDF，记录所有 `(x.y)`、`Theorem x.y`、`Algorithm x.y` 编号。

## 3. 交叉验证流程

```
PDF 原文 ──grep──→ Formula Inventory ──diff──→ 笔记正文
                            ↑                        ↑
                    记录所有编号 (x.y)          grep 提取已覆盖编号
```

### diff 检查命令

```bash
# 1. 从 Formula Inventory 提取公式编号列表
# （假设 Formula Inventory 已经以注释形式存放在笔记文件开头）
grep -oP '\(\d+\.\d+\)' "{inventory_file}" | sort -t. -k1n -k2n | uniq > inv.txt

# 2. 从笔记正文提取公式编号列表
grep -oP '\(\d+\.\d+\)' "{note_file}" | sort -t. -k1n -k2n | uniq > note_formulas.txt

# 3. diff 检查差异
echo "=== 笔记中缺失的公式 ==="
diff inv.txt note_formulas.txt | grep '^<' | sed 's/^< //'

echo "=== Formula Inventory 中无的额外编号 ==="
diff inv.txt note_formulas.txt | grep '^>' | sed 's/^> //'

echo "=== 覆盖率 ==="
total=$(wc -l < inv.txt)
covered=$(comm -12 inv.txt note_formulas.txt | wc -l)
echo "$covered / $total ($(echo "scale=1; $covered * 100 / $total" | bc)%)"
```

## 4. 常见遗漏场景

| 场景 | 原因 | 防范 |
|------|------|------|
| 推导链中间步骤未编号 | 教材常把推导中间结果也用编号标出 | grep 全量提取，不要自行判断"哪些公式重要" |
| Box 内公式与正文编号连续 | Box 的公式是正文的一部分而非附录 | Box 必须完整保留 |
| Algorithm 伪代码中隐含更新规则 | 如 `w ← w + α·δ·∇v` 虽无编号，但却是核心公式 | Algorithm 必须用伪代码块（不能省略或改写） |
| 公式编号在文字中引用而非显式展示 | 如"根据 (10.14)"但 (10.14) 本身不在该页面 | 确保 Formula Inventory 覆盖全书 |
| 多个 subsection 共享同一组编号 | 如 (10.14)-(10.21) 横跨 10.4.1 和 10.4.2 | 跨 Section 编号全部计入，不遗漏 |

## 5. 覆盖率报告模板

```markdown
--- Formula Inventory ---
总公式数: 21
已覆盖: 21 ✅
未覆盖: 0
Theorem 覆盖率: 4/4 ✅
Lemma 覆盖率: 1/1 ✅
Algorithm 覆盖率: 3/3 ✅
Box 覆盖率: 3/3 ✅
```

覆盖率必须写入笔记 frontmatter：`formula_coverage: "21/21 (100%)"`
