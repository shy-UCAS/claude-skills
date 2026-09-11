---
name: activate-conda-env
description: 为当前代码项目选择和验证 Conda Python 环境，将环境名保存到该项目的 .conda-env，并写入项目级 AGENTS.md/CLAUDE.md 调用规则。适用于首次配置、切换环境或迁移电脑；不将技能安装目录的配置用作全局默认。
---

# 项目级 Conda 环境

## 先区分修改技能和配置项目

用户要求修改本 skill 时，只修改技能实现，不把当前 skills 仓库自动当成用户要配置的工程，不顺带重新选择环境。用户要求为工程启用本 skill 时，执行以下流程。

## 1. 确定调用方项目

- 用户指定的工程目录优先；否则使用调用本 skill 前的任务工作目录。从该目录向上查找最近的 `.conda-env`，在 Git 根目录停止；没有 Git 时以用户确认的工程目录为边界。
- 不以 `SKILL.md`、工具脚本、临时脚本的所在目录定位工程。必须在切换工作目录前记录项目绝对路径，后续统一传 `-Project`。
- 不读取 `~/.claude/skills/.conda-env`、`~/.codex/skills/.conda-env` 或其他工程作为备用配置。只有用户确实在维护该 skills 仓库工程时，其 `.conda-env` 才属于当前项目。
- 当前目录不能明确代表目标工程时询问项目路径；不能自行在 skills 仓库创建用户的项目配置。

```powershell
& "<skill>/scripts/project_env.ps1" -Action Inspect -Project "<project>"
```

`<skill>` 是本技能目录，`<project>` 是调用方工程。Inspect 只读，输出配置路径、环境名和状态，不代表已验证本机环境存在。

## 2. 验证或选择环境

1. 使用 `conda env list --json` 列出本机环境；Conda 不可用时报告，不自动安装或选择系统 Python。
2. 已有 `.conda-env` 且名称在本机可用时沿用，不重复询问。文件为空、名称非法或环境不存在时，展示实际可用名称及路径，请用户选择；迁移电脑也遵循此规则。
3. 没有配置时让用户选择。可以根据项目依赖推荐，但不能静默选择 `base`、`llm`、`study`，也不能借用技能仓库的环境。
4. 用户已明确指定的有效环境直接使用。环境创建、依赖安装不是选择环境的必做步骤，仅在用户任务需要时处理。

## 3. 保存到项目并建立调用规则

```powershell
& "<skill>/scripts/project_env.ps1" -Action Set -Project "<project>" -EnvironmentName "<selected-name>"
```

脚本先验证环境存在，再写入：

- `<project>/.conda-env`：纯文本，只包含环境名；保留现有文件格式，无需另加全局 JSON。
- `<project>/AGENTS.md` 和 `<project>/CLAUDE.md`：只增补或更新带 `activate-conda-env` 标记的规则，运行时读取项目 `.conda-env`，不把环境名硬编码进指令。

保留其他项目指令。如果发现旧的未标记 Conda 章节仍硬编码了不同环境，在检查全文后只更新该章节，不删除无关内容。不要自动修改全局 AGENTS.md、CLAUDE.md 或全局 settings。

配置可随项目复制；环境名称不等于环境本身，新电脑仍需存在对应 Conda 环境。默认不修改 `.gitignore`，不自动提交；已有忽略策略保持不变，需要 Git 同步时检查该文件是否被忽略并按用户选择调整。

## 4. 实际调用与验证

```powershell
conda run -n <selected-name> --no-capture-output python -c "import sys; print(sys.executable); print(sys.prefix)"
conda run -n <selected-name> --no-capture-output python script.py
conda run -n <selected-name> --no-capture-output python -m pip install <package>
```

核对解释器前缀与已选环境匹配后，才能报告验证成功。项目 Python 脚本、通过技能处理该项目文件的 Python 工具，以及依赖安装都遵循项目选择。不要因为脚本存放在 skills 目录而更换环境。

多行内联代码遇到 shell/Conda 参数兼容问题时写为临时脚本执行并清理；不要把所有 `python -c` 都判定为不支持。切换环境时重新执行 Set，不必先删除配置。

## Hook 的范围与真实性

项目级 AGENTS.md/CLAUDE.md 规则是基本机制，不能把文件存在等同于 Hook 已生效。用户需要 Hook 时仅在当前宿主支持的项目配置位置安装，并验证真实事件和拦截结果；不能把 Claude 的 Bash Hook 宣称为 Codex 所有工具的强制拦截。

维护旧 Hook 时：从 Hook 已绑定的工程根目录（例如项目 `.claude/hooks` 向上两级）读取 `.conda-env`，不从变化的进程 cwd 猜测，不嵌入某个环境作备用值。配置缺失或环境不可用时提示重新选择，不回退到全局环境。仅发现命令里包含 `conda run` 不能证明所有 Python 调用都使用了正确环境，不能因此放行整个复合命令。

本脚本只保存配置与指令，不安装 Hook；完成报告分别说明环境选择、解释器验证及 Hook 是否实际启用。