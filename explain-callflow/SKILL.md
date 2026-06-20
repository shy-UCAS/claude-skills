---
name: explain-callflow
description: 生成代码调用流程分析文档——按内部调用顺序梳理一个代码文件或函数的完整函数调用链，递归解释被调用的子函数，并总结关键状态、异常分支与输出结构。仅在用户显式调用 /explain-callflow 时使用，不要自动触发；日常的"解释这段代码""这是干啥的"应走 understand-code 而非本 skill。
allowed-tools: Read, Grep, Glob, Write, Bash
---

# 代码调用流程分析 (explain-callflow)

为指定的代码文件或函数生成一份**结构化调用流程分析**：按内部调用顺序梳理完整函数调用链，递归展开被调用的子函数，并总结关键状态变量、异常分支与输出结构。

产出风格对齐项目里已有的参考文档，如 `docs/exp_01c_repair_loop_call_flow.md`、`docs/exp_01f_instruction_normalization_call_flow.md`。

> 与 `understand-code` 的区别：`understand-code` 是短、交互式、聊天内输出"语法/原理/项目角色"三层；本 skill 是**完整、递归追踪调用链、可存盘**的调用流程文档。两者不要混用。

## 1. 定位目标代码

按以下优先级确定要分析的对象：

1. 用户消息中给出的明确路径 / 符号名 / 行范围
2. IDE 的 `ide_selection` 上下文中用户选中的代码
3. 上一轮对话刚刚提到的代码

若三者都没有，**先反问用户**要分析哪个文件或函数，不要凭空挑一段开始。

定位后用 Read 读完整目标文件；若只给了符号名，先用 Grep 找到定义位置再 Read。

## 2. 确认范围与深度

读取代码后，**在开始详细输出前**用 AskUserQuestion 让用户确认（除非用户的提问已隐含答案，如"整个文件""只看这个函数"）：

- **范围**：整个文件（从主入口铺开） / 单个函数（含其调用的子函数）
- **递归深度**：默认追 **2-3 层**关键函数即可；提示用户"可随时要求继续往下追"

## 3. 递归追踪调用链

从入口函数开始，按**内部调用顺序**（不是定义顺序）梳理：

- 用 ` ```text ` 代码块 + `->` 箭头表示调用树，例如：

```text
main()
  -> add_common_args(parser)
  -> run_repair_experiment(args)
  -> 写出/打印 metrics
```

- 对每个**关键**被调函数，用 Grep/Read 找到定义，递归展开其内部调用树。
- 跨文件追踪时标注函数所在文件路径（如"位于 `agents/repair_agent.py`"）。
- 递归在以下任一条件停止：
  - (a) 到达项目边界（标准库 / 第三方库）
  - (b) 达到默认 2-3 层深度
  - (c) 函数过于琐碎（纯格式化 / 日志 / 简单 getter）

不要无限递归——守住默认深度，需要更深时让用户开口。

## 4. 输出文档结构

按以下章节组织（参考已有文档的风格）。其中**第 2–5 节按目标代码的实际情况裁剪**，没有的节直接省略、不要硬凑；而**第 1、6、7 节是必出的骨架**，任何分析都要给出：

1. **总体入口**（必出）—— main / 主流程的调用树 + 它完成了哪几件事
2. **各阶段函数流程** —— 每个主要函数一节，含 `text` 调用树 + 文字解释
3. **关键状态变量** —— 闭环 / 循环里被反复更新的状态，说明它们如何流动
4. **异常与失败分支** —— 主要的错误路径与各自的处理
5. **输出文件 / 数据结构** —— 产出落到哪里、结构是什么（若有）
6. **总结调用链**（必出）—— 把整条链路压缩成一条端到端、带缩进层级的 `text` 调用链，写法见 §4.1
7. **一句话概括**（必出）—— 这段代码本质上在做什么

### 4.1 "总结调用链" 怎么写

这是整篇文档的收口，**每次输出都必须有**。它不是把第 2 节里某一棵子树复制过来，而是把前面**各阶段拆开讲的调用树重新合并成一棵**——从最外层入口一路缩进下钻到最里层关键调用，让读者一眼看到端到端的完整路径。

构造规则：

- **一棵树到底**：从主入口（如 `main()`）开始，用缩进逐层下钻到最深的关键调用，中间不断节、不留空行。
- **保留层级**：用缩进 + `->` 体现父子关系，同一层的兄弟调用对齐缩进。
- **循环标 `[循环]`**：会多轮迭代的调用，在前面标 `[循环]`。
- **分支用 `或`**：互斥分支写成 `a() 或 b()`，不展开成两棵树。
- **只留关键节点**：纯格式化 / 日志 / getter 不进总结链；保留能体现主干逻辑的调用。
- **可落到非函数步骤**：最里层可以是 `compile() -> exec() -> 提取 built` 这种动作串，或 `Layer1: 代码执行验证` 这种阶段说明，不必强行都写成函数名。

示例（取自 `docs/exp_01c_repair_loop_call_flow.md` §6）：

```text
main()
  -> run_repair_experiment(args)
       -> _load_cases(args)
            -> load_failed_source_reports() 或 load_jsonl()
       -> run_cases_concurrent(cases, _worker)
            -> _worker(case)
                 -> _run_case(case, agent, prompt_template, max_repair_rounds)
                      -> evaluate_code(case, code)
                           -> execute_gcjp_code(code)
                                -> check_gcjp_code() -> compile() -> exec() -> 提取 built
                           -> VerificationPipeline.verify_gcjp_code(code)
                                -> Layer1: 代码执行验证
                                -> Layer2: 图结构验证
                                -> Layer3: Z3 约束验证
                           -> _report_matches_expected()
                      -> [循环] agent.repair_gcjp()
                           -> render_repair_prompt()
                           -> LLM.generate()
                           -> extract_gcjp_code()
                      -> evaluate_code(case, repaired_code)
       -> aggregate_metrics(records)
       -> 写出 metrics.json
```

## 5. 产出与存盘

- 先在**聊天**里完整输出分析。
- 输出结束后，用 AskUserQuestion 询问是否写入文档文件。
- 文件路径命名对齐现有约定：`docs/<去掉扩展名的模块名>_call_flow.md`
  （例如 `experiments/exp_01c_repair_loop.py` → `docs/exp_01c_repair_loop_call_flow.md`）。
- **只有用户同意后**才用 Write 写文件。

## 6. 输出风格

- **语言**：跟随用户语言（默认中文）
- **调用树**：统一用 ` ```text ` 代码块 + `->` 箭头，用缩进表达层级
- **代码引用**：用 `[file.py:42](file.py#L42)` 或 `[file.py:42-58](file.py#L42-L58)` 可点击格式
- **节制**：用箭头链 + 文字解释表达调用关系，避免大段贴原码；要引用具体逻辑时只贴关键几行

## 7. 反模式（不要做）

- 不要在用户没显式 `/explain-callflow` 时自动触发本 skill
- 不要无限递归追索依赖——守住默认 2-3 层深度
- 不要编造代码的"设计意图"——不确定时说"看起来是为了 X，但需确认"
- 不要未经允许就把分析结果写入文件
- 不要按定义顺序罗列函数——要按**实际调用顺序**梳理
- 不要省略「总结调用链」——它是收口必出节，哪怕只分析单个函数也要给出一条端到端链
- 不要把「总结调用链」写成第 2 节某棵子树的复制——它要合并各阶段、贯通入口到最深层
