# ppt-master 本机补充

本文件由 `~/.cc-switch/skills/overrides/ppt-master.md` 维护，同步时复制为技能目录下的 `LOCAL_OVERRIDES.md`。不要在副本里修改。

- 运行本技能 `scripts/` 下的 Python 脚本、安装 `requirements.txt` 依赖时，使用 conda 环境 `llm`：
  `conda run -n llm --no-capture-output python <script.py> ...`
- `conda run` 不支持多行 `-c` 内联脚本：需要临时 Python 代码时，先写成 `.py` 文件再执行。
