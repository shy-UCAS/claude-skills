---
name: activate-conda-env
description: 检测并激活本机 conda 虚拟环境，供 Claude 运行 Python 代码时使用。
user-invocable: true
---

# Conda 环境激活

## 第一步：检查是否已有保存的环境配置

读取本项目的 `.conda-env` 文件（位于项目根目录）。

- **如果文件存在**，直接使用其中记录的环境名称，跳到第三步。
- **如果文件不存在**，进入第二步进行环境检测与选择。

## 第二步：检测本机 conda 环境并让用户选择

### 2.1 列出所有 conda 环境

运行以下命令获取本机所有 conda 虚拟环境：

```powershell
conda env list
```

解析输出，提取所有环境的名称和路径。

### 2.2 让用户选择环境

将检测到的环境列表展示给用户，使用 AskUserQuestion 工具让用户选择一个环境。

展示格式示例：
- `base` — C:\Users\xxx\anaconda3
- `llm` — C:\Users\xxx\anaconda3\envs\llm
- `torch` — C:\Users\xxx\anaconda3\envs\torch

如果列表中没有用户想要的环境，提供"其他"选项让用户手动输入环境名称或路径。

### 2.3 保存选择

用户选定后，将环境名称写入项目根目录的 `.conda-env` 文件（纯文本，仅包含环境名，无多余内容）。

同时在 `.gitignore` 中确保包含 `.conda-env`（避免将个人环境配置提交到仓库）。

## 第三步：输出环境规范

根据选定的环境名称，输出以下规范供后续 Python 操作遵循：

---

### Conda 环境规范

本项目所有 Python 相关操作必须在 **`{选定的环境名}`** conda 虚拟环境中执行。

#### 推荐方式（无需 conda init）

`conda run` 不依赖 `conda init`，可直接在任何 shell 中使用：

1. 运行 Python 脚本：

   ```powershell
   conda run -n {选定的环境名} --no-capture-output python <script>
   ```

2. 运行模块：

   ```powershell
   conda run -n {选定的环境名} --no-capture-output python -m <module>
   ```

3. 安装包：

   ```powershell
   conda run -n {选定的环境名} --no-capture-output pip install <package>
   ```

4. 或者直接使用完整路径（同样无需 init）：

   ```powershell
   & "{环境完整路径}\python.exe" <script>
   ```

#### 关于 conda activate

`conda activate {选定的环境名}` 需要先在当前 shell 中执行 `conda init powershell`（且重启 shell 生效）。
如果 shell 未经 init，`conda activate` 会报错。因此推荐使用上述 `conda run` 方式。

如果确实需要 activate，先执行：

```powershell
conda init powershell
# 重启 shell 后
conda activate {选定的环境名}
```

#### 禁止

- 禁止使用裸 `python` 或 `python3` 命令
- 禁止使用裸 `pip` 或 `pip3` 命令
- 禁止激活或使用其他 conda 环境运行本项目代码

#### 环境信息

- 环境名称: `{选定的环境名}`
- 路径: `{环境完整路径}`

---

## 重新选择环境

如果用户需要切换环境，删除项目根目录的 `.conda-env` 文件后重新运行此 skill 即可。
