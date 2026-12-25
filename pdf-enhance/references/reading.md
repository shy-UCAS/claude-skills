# PDF 读取与结果复用

这些规则只负责获取原文和复用已缓存的图表，不改变论文技能的分析、翻译、图片检查或输出要求。

1. **先复用**：检查当前任务已有的原文、按页文本、章节文件或专用证据产物。确认它们对应同一文件/版本、覆盖所需页或章节且未被截断。摘要不能代替章节原文。覆盖充分则直接使用，不因换了技能而再提取一次全文。
   - **图表缓存**：全文缓存旁若有同名目录 `<论文名>.assets/`（`X.md` 对应 `X.assets/`），需要看图或在笔记中放图时先读其中的 `index.md`，按图号或正文占位标记 `page:N/block:M` 直接打开裁好的图表，不必重新解析、联网找图或用 `pdfimages` 提取（矢量图常提不出来）。仍须实际查看图片，不能只凭图注。没有该目录、图在 `index.md` 的“有图注但没裁出图”清单里、或裁图缺边时，再从原 PDF 渲染对应页。要写进笔记的图复制到笔记自己的资源目录，不直接链接缓存目录。裁图带图注，分辨率 150 dpi。
2. **优先现有专用流程**：DeepPaperNote 等技能拥有正文和证据流水线时，沿用该流程及其格式契约，不先调用通用阅读器。不同用途的图片提取、表格检查和页面核对可按需进行。
3. **缺失才读取**：先定位所需页面再读取；任务需要全文时覆盖全文并按输出长度分批。所有路径相对本技能目录解析。
   - **论文 PDF**（paper-reader、paper-translator、ljg-paper-river 等论文技能）：默认使用 MinerU 本地解析，公式、表格和多栏顺序更可靠。调用方式 `conda run -n mineru --no-capture-output mineru parse "<pdf>" --pages <范围> --json`（PowerShell 下也可直接用 `mineru`；Git Bash 看不到 `mineru.bat`，不能凭 `command -v` 判定未安装）。默认只解析前 10 页，全文需 `--pages all` 或按 `next_request`/`--after` 续读；后续按页读取用 `mineru read <locator>`，不重复 parse。报 `server_not_running` 或本地服务未运行时，须在同一命令会话内先运行 `mineru server start`，并解析 `mineru server status --json` 轮询至精确字段 `parse_server.local.healthy == true`（且目标 tier 位于 `parse_server.local.supported_tiers`；冷启动加载本地模型约需 20–30 秒，禁止用字符串粗匹配以免误判恒为 `true` 的 `parse_server.remote.healthy`）后再执行 `mineru parse`。不使用 `--remote`，不改 MinerU 配置。
   - **MinerU 回退**：CLI 不可用、超时或解析失败时，改用 `assets/read_pdf.py`（PyMuPDF）读取并在输出中注明；需要质量档位、隐私或下载选择的可恢复错误（如 `quality_tier_unavailable`、`remote_not_allowed`）先按 mineru 技能询问用户。
   - **其他 PDF**：默认使用本技能的 `assets/read_pdf.py`（PyMuPDF）。
4. **按具体缺陷补救**：空白页、乱码、缺页、多栏顺序或公式/表格失真时，只补读有问题的页面。文字布局问题可换 pdfplumber、pdftotext 或当前可用的 PDF MCP；扫描页再做 OCR。优先排除终端/文本文件编码问题。需要密码的文件使用用户提供的密码，不能把加密失败当扫描件做 OCR。
5. **成功即停止换工具**：首选结果满足任务后，不再运行其他解析器“保险”。需要再次读取时，说明缺失页、文件版本变化或具体质量问题；一次替代仍有问题时先诊断，不循环尝试相同输入。

只记录轻量复用信息：源文件路径和版本标识（如修改时间/大小）、已覆盖页面或章节、提取方式、产物位置与已知缺陷。不为一次短读取强制建立缓存系统。不同来源的相同标题不能自动视作同一版本。

PDF MCP 是可选替代工具，使用时查看当前工具 schema，不假设固定参数；不要求安装 MCP。若本技能不在当前环境中，论文技能可按上述规则使用已有 PyMuPDF 或可用 PDF 工具，不为继续任务强制安装新技能。

MCP 返回响应不等于读取成功：检查 JSON-RPC `error`、工具 `isError`、逐文件 `success/error`，以及目标页是否确实包含所需正文。只有页数、元信息或错误消息不能视为已获取原文。

遇到 MCP 解析错误或超时，停止对同一文件反复调用该服务，也不要改用同一服务的搜索/证据检查来绕过同一个解析故障。普通文字读取可用 PyMuPDF 补读失败页（MinerU 失败同理）；若它此前也失败，则先诊断具体原因。正常任务中不自动升级或改写 MCP 配置；需要维护时按 [维护说明](maintenance.md) 验证。
