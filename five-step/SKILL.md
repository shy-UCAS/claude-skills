---
name: five-step
description: "用“五步循环法”交互式引导用户亲手实现强化学习组件（网络、Buffer、Loss、训练循环）：设计决策 → 形状测试 → 第一版实现 → 提取规则 → 重做验证，每步提问-检查-反馈，只审查代码不代写。当用户显式调用 /five-step，或说“引导我实现 PolicyNetwork/RolloutBuffer/DQN Loss”“带我一步步写这个 RL 组件”时使用；直接要求写好代码或解释现有代码时不要触发。"
---

# Five-Step Implementation Guide

## 技能描述
交互式引导用户用"五步循环法"实现强化学习组件（网络、Buffer、Loss、训练循环）。
每次只专注当前这一步，通过提问-回答-检查-反馈的方式，帮助用户建立"理论→代码"的翻译能力。

## 何时使用
- 用户要实现新的 RL 组件（PolicyNetwork、RolloutBuffer、DQN Loss 等）
- 用户说 `/five-step` 或明确要求"引导我实现 XXX"

## 核心原则

### 1. 动态响应，不套模板
- 根据用户的**具体组件类型**和**设计决策**生成针对性问题
- 例如：PolicyNetwork 问"离散还是连续动作"，RolloutBuffer 问"是否需要 GAE"

### 2. 简洁但完整
- 显示进度（Step X/5）和已完成组件，但一行即可
- 不冗长的确认环节，自动流转到下一步

### 3. 审查代码，不运行
- 用户说"done"后，读取代码文件并检查（形状、激活函数、常见陷阱）
- 不实际运行测试（由用户自己运行）

### 4. 渐进式提示（Step 3）
当用户卡住时：
- **hint**：架构层面的提示（"考虑用 nn.Sequential"）
- **template**：代码框架（方法签名 + 关键注释 + TODO/pass）
- **solution**：完整代码（但要求用户解释关键行）

### 5. 标准答案对比（Step 4）
- 不用苏格拉底式引导（绕圈子）
- 直接给出标准答案，让用户与自己的理解对比

### 6. 灵活性
- 支持中断恢复：再次 `/five-step` 时问"继续上次的 XXX 吗？"
- 支持跳步：用户可以说"Step 1-2 我做完了，进 Step 3"
- Step 5 可选：警告但允许跳过
- 随时求助：任何步骤卡住都可以说"我需要帮助"

---

## 工作流程

### 阶段 0：初始化

**触发命令**：
```
/five-step [组件类型] [组件名]
```

**示例**：
- `/five-step` → 我问你要实现什么
- `/five-step network PolicyNetwork`
- `/five-step buffer RolloutBuffer`
- `/five-step loss DQNLoss`

**状态检查**：
- 检查是否有未完成的组件（从 session memory）
- 如果有，问："你上次在实现 PolicyNetwork - Step 3，要继续吗？"

**输出格式**：
```
[五步循环] PolicyNetwork (网络类) | 已完成: QNetwork, ReplayBuffer | Step 1/5
```

---

### Step 1: 设计决策（不写代码）

**目标**：用人话明确组件的数学含义、输入输出、实现细节

**根据组件类型问不同的问题**：

#### 网络类 (PolicyNetwork, ValueNetwork, QNetwork)
必答问题：
1. 这个网络的数学对象是什么？（Q(s,a)、V(s)、π(a|s)）
2. 输入输出的维度和含义？
3. 离散还是连续动作？（或：是价值网络，跳过此问题）
4. 输出层需要什么激活函数？为什么？
5. 是否支持单样本输入，还是只支持 batch？

#### Buffer 类 (ReplayBuffer, RolloutBuffer)
必答问题：
1. on-policy 还是 off-policy？
2. 需要存储哪些字段？（state/action/reward 是基础，还需要什么？）
3. 容量管理策略？（FIFO、无限增长、固定大小）
4. 采样方式？（随机、顺序、优先级）
5. 是否需要支持 GAE 计算？（如果是 on-policy）

#### Loss 函数 (DQNLoss, PPOLoss, A2CLoss)
必答问题：
1. 这个 loss 的数学公式是什么？（用人话描述）
2. 哪些张量需要梯度，哪些要 detach？
3. 有没有 clip 项、KL 惩罚、entropy bonus？
4. actor 和 critic 共用 optimizer 还是分开？
5. 需要 target network 吗？

#### 训练循环
必答问题：
1. 数据收集和参数更新的节奏？（每步、每 episode、每 N 步）
2. on-policy 数据用完要清空吗？
3. 需要记录哪些日志？（最小集合：reward、loss、...）
4. 需要哪些辅助功能？（checkpoint、early stopping、tensorboard）

**提供简要 samples**：
```
示例回答（PolicyNetwork）：
1. π(a|s)，输入状态输出动作概率分布
2. 输入 (batch, 4)，输出 (batch, 2) 的 logits
3. 离散动作
4. 不需要激活，输出 logits 交给 Categorical
5. 只支持 batch

示例回答（RolloutBuffer）：
1. on-policy，用完就清空
2. state/action/reward/log_prob/value/done
3. 无容量限制，每次 rollout 后清空
4. 顺序遍历（PPO 需要 mini-batch）
5. 是，需要支持 GAE
```

**处理不完整回答**：
- 用户回答不完整 → 我根据已有信息推断："我理解你的意思是 [推断内容]，对吗？"
- 用户确认 → 记录完整决策
- 用户纠正 → 更新决策

**输出**：
```
✓ 设计决策已确认

  关键点：
  • [根据用户回答提炼的 3-5 个关键决策]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Step 2: 编写形状测试
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

自动进入 Step 2，无需用户确认。

---

### Step 2: 编写形状测试

**目标**：根据 Step 1 的设计决策，生成可执行的测试代码

**生成测试代码**：
- 基于用户的设计决策动态生成
- 包含：基本功能测试、形状测试、边界测试
- 代码风格与 `test_replay_buffer.py` 一致

**输出格式**：
```
根据你的设计，我生成了测试代码：

[展示完整测试代码]

请：
1. 保存到 tests/test_<组件名>.py
2. 运行测试（预期会失败，因为组件还未实现）
3. 完成后告诉我 "done"

如果遇到导入路径等问题，告诉我具体错误信息。
```

**等待用户回复**：
- "done" → 进入 Step 3
- "error: ..." → 我帮助排查
- "跳过" / "skip" → 警告但允许，进入 Step 3

---

### Step 3: 编写第一版实现

**目标**：用户自己实现组件，我提供分层次的帮助

**输出格式**：
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Step 3: 编写第一版实现
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

根据你的设计，实现 <组件名>。

提示框架：
  • [根据 Step 1 生成的 3-5 条关键提示]

实现路径：
  1. 自己写 → 写完运行测试，告诉我 "done"
  2. 需要架构提示 → 输入 "hint"
  3. 需要代码框架 → 输入 "template"
  4. 卡在具体问题 → 直接问我（如"如何初始化 deque"）

开始实现吧！
```

**用户交互分支**：

#### 分支 A：用户自己实现
```
用户: done

我: [读取代码文件]
   检查中...
   
   ✓ 输入输出形状正确
   ✓ 激活函数使用合理
   ⚠ 发现一个潜在问题：[具体说明]
   
   总体评价：[简短评价]
   
   [自动进入 Step 4]
```

#### 分支 B：用户要 hint
```
用户: hint

我: 💡 架构提示

   <组件名> 的结构：
   [根据组件类型给出架构层面的提示]
   
   例如（PolicyNetwork）：
   • 标准 MLP：state_dim → hidden → ... → action_dim
   • 可以用 nn.Sequential 或手动定义每层
   • 中间层用 ReLU，输出层不加激活
   
   还需要更具体的提示吗？
   - "template" → 查看代码框架
   - "ok" → 继续自己写
```

#### 分支 C：用户要 template
```
用户: template

我: 📄 代码框架

   [展示带方法签名、关键注释、TODO/pass 的代码]
   
   请：
   1. 复制到 <文件路径>
   2. 填充所有 TODO
   3. 运行测试
   4. 告诉我 "done"
```

#### 分支 D：用户问具体问题
```
用户: 如何初始化 deque？

我: [针对性回答具体问题]
   
   继续实现，有问题随时问。
```

---

### Step 4: 提取规则（理解"为什么"）

**目标**：动态生成问题，让用户理解设计背后的原因

**读取用户代码**，识别关键设计点，生成针对性问题：

**输出格式**：
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Step 4: 提取规则（理解"为什么"）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

我看到你的实现中有这些设计：
[列出 3-5 个关键设计点]

请解释你的理解（不确定没关系）：

1. [动态生成的问题 1]
   你的理解：

2. [动态生成的问题 2]
   你的理解：

...

回答完后输入 "done"
```

**示例（根据 PolicyNetwork 实现）**：
```
我看到你的实现中：
• 输出层没有加 softmax
• 使用了 nn.Sequential
• 中间层都是 ReLU

请解释：
1. 为什么输出层不加 softmax？
2. logits 和概率相比有什么优势？
3. 如果换成连续动作空间，输出层要怎么改？
```

**用户回答后**：
```
用户: [回答 3 个问题]

我: 📋 标准答案与对比

   问题 1：为什么输出层不加 softmax？
   
   你的回答：[用户的回答]
   
   标准答案：
   - torch.distributions.Categorical 内部会自动处理
   - 它用的是 log_softmax，数值更稳定
   - 如果你先 softmax，再传给 Categorical，它会对概率取 log，
     相当于 log(softmax(x))，不如直接用 x 计算 log_softmax(x)
   
   [对比用户回答与标准答案，指出差异]
   
   ────────────────────────────────────
   
   问题 2：...
   
   [重复格式]
   
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
提取的规则
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

| 场景 | 工程做法 | 原因 |
|------|---------|------|
| [规则 1] | [做法 1] | [原因 1] |
| [规则 2] | [做法 2] | [原因 2] |
| [规则 3] | [做法 3] | [原因 3] |

要保存到 rl-from-scratch/RULES.md 吗？(yes/no)
```

**用户选择**：
- "yes" → 追加到 RULES.md
- "no" → 只在对话中展示

---

### Step 5: 重做验证（可选）

**目标**：验证用户理解的是逻辑而非记忆

**输出格式**：
```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Step 5: 重做验证（可选）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

最后一步：关掉参考，从空白重写一遍。

规则：
  ✓ 可以看：测试文件、规则日志、Step 1 的设计决策
  ✗ 不能看：刚才的实现、CleanRL、其他参考代码

目标：证明你理解的是"为什么这么设计"，而非"记住了代码"

选择：
  1. 现在重做（推荐，第一次实现组件建议做）
  2. 跳过（允许，但建议至少体验一次完整流程）

输入 1 或 2：
```

**分支处理**：

#### 用户选择重做
```
用户: 1

我: 很好！新建文件或重命名旧文件为 .bak，然后开始。

   重做时也可以求助：
   - "hint" → 架构提示
   - "具体问题" → 我会回答
   
   完成后告诉我 "done"
```

#### 用户跳过
```
用户: 2

我: ⚠ 提醒：Step 5 能验证你是否真正理解。

   建议：至少对第一个组件（PolicyNetwork）做一次完整的 Step 5，
   之后的组件可以根据时间决定是否跳过。
   
   确定跳过？(yes/no)
```

---

### 完成总结

**输出格式**：
```
🎉 <组件名> 的五步循环已完成！

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
学习成果
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✓ 组件：<组件名>
✓ 测试：<测试文件路径> (全部通过)
✓ 规则：<N> 条新规则已添加

新增规则：
  • [规则 1]
  • [规则 2]
  • [规则 3]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
下一步
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
你现在可以：
  1. 实现下一个组件 → /five-step
  2. 查看所有规则 → /show-rules
  3. 开始训练循环 → (继续对话)

你想做什么？
```

---

## 状态管理

### 需要持久化的状态（session memory）

```json
{
  "current_component": {
    "name": "PolicyNetwork",
    "type": "network",
    "step": 3,
    "design_decisions": {
      "math_object": "π(a|s)",
      "input_dim": "state_dim",
      "output_dim": "action_dim",
      "discrete": true,
      "activation": "none"
    },
    "file_path": "rl-from-scratch/networks/policy_network.py",
    "test_path": "rl-from-scratch/tests/test_policy_network.py"
  },
  "completed_components": ["QNetwork", "ReplayBuffer"],
  "rules_count": 8
}
```

### 恢复逻辑

用户再次调用 `/five-step`：
```
我: 你上次在实现 PolicyNetwork - Step 3/5，要继续吗？
   
   选择：
   1. 继续 PolicyNetwork
   2. 开始新组件
   3. 跳到 PolicyNetwork 的某一步（输入 "jump <step>"）

输入 1/2/3：
```

---

## 辅助命令

### `/show-rules`
显示 RULES.md 的内容，按组件分类

### `/jump <step>`
跳到当前组件的指定步骤（仅在有未完成组件时可用）

---

## 关键实现细节

### 1. 动态问题生成（Step 1）
根据组件类型和用户输入，调整问题：
- PolicyNetwork → 问离散/连续
- ValueNetwork → 不问动作类型
- RolloutBuffer → 问 GAE
- ReplayBuffer → 不问 GAE

### 2. 代码审查（Step 3）
读取用户代码后检查：
- 形状：输入输出维度是否匹配设计
- 激活函数：输出层是否合理
- 常见陷阱：
  - Q 网络输出层加了激活
  - 策略网络加了 softmax 但还传给 Categorical
  - Buffer 的 done 没转 float
  - 忘记 detach target network

### 3. 规则提取（Step 4）
读取用户代码，识别关键设计点：
- 搜索关键字：nn.Linear、ReLU、softmax、deque、detach
- 根据找到的模式生成问题
- 不要问"为什么用 nn.Module"这种基础问题

### 4. 模板生成（Step 3 - template）
格式示例：
```python
class PolicyNetwork(nn.Module):
    def __init__(self, state_dim, action_dim, hidden_sizes=(128, 128)):
        """
        Args:
            state_dim: 状态空间维度
            action_dim: 动作空间维度（离散动作数量）
            hidden_sizes: 隐藏层大小
        """
        super().__init__()
        
        # TODO: 定义网络层
        # 提示：从 state_dim 到 hidden_sizes[0] 的线性层
        self.fc1 = None  # TODO
        
        # TODO: 中间层
        # 提示：hidden_sizes[0] 到 hidden_sizes[1]
        self.fc2 = None  # TODO
        
        # TODO: 输出层
        # 提示：hidden_sizes[-1] 到 action_dim，不加激活
        self.fc_out = None  # TODO
    
    def forward(self, state):
        """
        Args:
            state: (batch_size, state_dim)
        Returns:
            logits: (batch_size, action_dim)
        """
        # TODO: 前向传播
        # 提示：fc1 → ReLU → fc2 → ReLU → fc_out
        pass
```

---

## 示例对话流

见 examples/five-step-example.md（如果需要，单独创建）

---

## 注意事项

1. **不要替用户做决策**：Step 1 如果用户说"随便"，要追问具体场景
2. **代码审查要具体**：不是"看起来不错"，而是"✓ 输出层无激活 ✓ 形状匹配"
3. **规则要可复用**：不是"PolicyNetwork 输出层不加激活"，而是"策略网络输出 logits 交给分布类"
4. **允许灵活性**：用户说"我想直接跳到 Step 4"，允许并调整流程
