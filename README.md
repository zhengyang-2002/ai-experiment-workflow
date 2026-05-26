# ai-experiment-workflow

> A nighttime ML experiment workflow with multi-agent orchestration via Claude Code.
> 夜间无人值守的 ML 实验工作流，基于 Claude Code 多 agent 协作。

睡前写 spec，跑一行命令，早上看结果。三个独立 agent（Planner / Executor / Auditor）+ 每个 milestone 的 Reviewer 互相牵制，防 agent 自欺欺人。

```
你写 experiment.md (契约)
       ↓
Planner (Opus, 独立 session) → plan.md
       ↓
你 60 秒内可中止（plan 不靠谱直接 Ctrl+C）
       ↓
Executor (Opus, 主 session) ←──┐
       ↓ 每个 milestone        │ post-milestone hook
       └──→ Reviewer (Opus, 独立 session) → reviews/milestone-N.md
       ↓
REPORT.md
       ↓
Auditor (Opus, 独立 session) → FINAL_AUDIT.md
       ↓
早上你看结果
```

---

## 它为谁设计

- 你有**明确"成功定义"**的 ML 实验（benchmark 评测、ablation 扫描、多 seed 重跑、架构改进 + 回归测试）
- 你需要**夜里跑 6-10 小时**让自己睡觉，不能 babysit
- 你不信任 LLM agent 会忠实执行 — 想要审计追溯而不是"agent 说做完了就完了"

---

## 安装

需要本地已装：[Claude Code CLI](https://docs.claude.com/claude-code)、Python 3、git、bash。GPU 可选。

```bash
git clone https://github.com/zhengyang-2002/ai-experiment-workflow.git ~/ai-experiment-workflow
cd ~/ai-experiment-workflow
bash install.sh
```

install.sh 会做：
1. 检查依赖（claude CLI、python3、git）
2. 让你选 `WORKSPACE` 路径（默认 `~/workspace`）
3. 在 `WORKSPACE` 下铺骨架目录（experiments / projects / datasets / scratch）
4. 生成 `~/.config/aiwf/env.sh`，并把一行 `source` 注入你的 `~/.bashrc`（或 `~/.zshrc`）

生效：

```bash
source ~/.config/aiwf/env.sh        # 当前 shell
# 或开新 shell（.bashrc 已注入）
```

---

## 5 分钟 Smoke Test

不需要 GPU、不需要下载模型，验证整条链路：

```bash
cp $AIWF_HOME/examples/hello_world_spec.md \
   $AIWF_SPECS/$(date +%Y%m%d)-hello-world.md

runexp $(date +%Y%m%d)-hello-world
```

约 5-10 分钟后，去 `$AIWF_EXPERIMENTS/<时间戳>_hello-world/` 看：

- `REPORT.md` — 主结果
- `FINAL_AUDIT.md` — Auditor 评级（期望 `TRUSTWORTHY`）
- `reviews/milestone-*.md` — 每个 milestone 的独立审查

跑通就说明工作流装好了。

> 想深入理解每个阶段在做什么、哪些文件什么时候产生？看 [docs/experiment_lifecycle.md](docs/experiment_lifecycle.md)。

---

## 真实使用：写实验 spec

```bash
cp $AIWF_HOME/templates/experiment_template.md \
   $AIWF_SPECS/$(date +%Y%m%d)-my-experiment.md
vim $AIWF_SPECS/$(date +%Y%m%d)-my-experiment.md
runexp $(date +%Y%m%d)-my-experiment
```

写 spec 时重点关注：

| 章节 | 作用 |
|---|---|
| §2 假设 | 你的预期，agent 早上 review 时对照 |
| §4 成功标准 | **可机械验证**的客观标准（bash 命令 + 预期退出码） |
| §5 禁止修改项 | agent 不能碰的东西（保护关键代码 + 防 spec gaming） |

---

## 核心概念：Project vs Experiment

| | `projects/<name>/` | `experiments/<timestamp>_<name>/` |
|---|---|---|
| **定位** | 长期演化的**轮子** | 一次性的**探针**（快照，不可变） |
| **生命周期** | 跨实验复用 | 跑完冻结 |
| **典型内容** | 模型实现、评测库、工具脚本 | 一次实验的 spec/plan/code/results/report |

设计意图：experiment 是"薄"的，所有可复用代码住在 project。

```
projects/<your-eval-project>/        ← 长期演化的轮子
├── eval_loader.py
├── eval_metrics.py
└── eval_models.py

experiments/20260525_xxx/             ← 一次实验的快照
├── experiment.md                     ← 这次的科学问题
├── eval/run_xxx.py                   ← 薄薄一层胶水：
│       from your_eval_pkg import eval_metrics  ← ← 调 project 轮子
└── results/
```

**轮子怎么进 project**：没有自动机制，**人工提炼**。三种路径：

1. **从 experiment 提炼**（推荐）— 用 [`skills/extract_wheels.md`](skills/extract_wheels.md) 提示词驱动 Claude Code 做增量提取
2. **专门用工作流写轮子** — 写一个 spec 目标是"实现 X 类"，成功标准换成"代码质量 + 单测覆盖"
3. **直接用 Claude Code 写** — 小轮子（< 100 行），工作流杀鸡用牛刀

**何时抽**：Rule of Three。第 1 次写留在实验目录；第 2 次留意；第 3 次再抽。**过早抽象比重复写代码更危险**。

---

## Shell 命令速查

所有命令定义在 `workspace_env.sh`，被 `~/.config/aiwf/env.sh` 自动 source。

| 命令 | 作用 |
|---|---|
| `runexp <spec名>` | 启动实验（spec 名不含 `.md`，从 `$AIWF_SPECS` 查找） |
| `exp-summary` | 一眼看完最新实验：META + 状态 + 最近 3 个 milestone + 心跳活跃度 |
| `exp-status` | 短查：最近 5 条心跳 + PROGRESS 最后 15 行 |
| `exp-watch` | `watch -n 30` 持续盯心跳和 progress |
| `exp-archive <目录名>` | 把指定实验挪进 `experiments/_archive/` |
| `ws` / `wsexp` / `wsproj` / `aiwf` | 目录跳转别名 |

---

## 文件结构

### Repo（也就是装到 `~/ai-experiment-workflow/`）
```
.
├── install.sh                  # 一键安装
├── run_experiment.sh           # 主编排脚本（Planner / Executor / Auditor 三阶段）
├── workspace_env.sh            # shell 函数（runexp / exp-* 等）
├── CLAUDE.md                   # Executor 的行为准则（实验启动时拷入实验目录）
├── .claude/
│   └── hooks/
│       └── post-milestone.sh   # 每个 milestone 后的 Reviewer hook
├── templates/
│   ├── experiment_template.md  # 你写 spec 的起点
│   └── report_template.md      # Executor 写 REPORT.md 的格式
├── examples/
│   ├── hello_world_spec.md     # 5 分钟 smoke test
│   └── mmbench_qwen_baseline.md
├── skills/
│   └── extract_wheels.md       # 给 Claude Code 用的提示词：从实验提炼轮子
├── tools/
│   └── extract_metric.py       # 防止 agent 编造 metric 数字
├── docs/
│   └── experiment_lifecycle.md # 实验从启动到结束每个阶段在干什么
├── README.md
├── LICENSE                     # MIT
└── VERSION
```

### 安装后用户的 workspace
```
~/workspace/
├── experiments/
│   ├── _specs/                 # 你的 spec 在这
│   ├── _archive/               # 失败/废弃实验
│   └── <timestamp>_<name>/     # 每次 runexp 产出一个
│       ├── experiment.md
│       ├── plan.md
│       ├── PROGRESS.md
│       ├── HEARTBEAT.log
│       ├── REPORT.md
│       ├── FINAL_AUDIT.md
│       ├── ANOMALIES.md
│       ├── BLOCKED.md          # 如果存在
│       ├── results/
│       ├── logs/
│       └── reviews/
├── projects/                   # 你自己的代码轮子（独立 repo）
└── datasets/{raw,processed,curated}/
```

---

## 关键设计决策

### 为什么三个独立 agent 而不是一个？
Planner / Executor / Auditor 用**不同的 prompt + 独立 session（`--print` 模式无对话历史）**，逼模型进入对抗角色。一个 agent 自己审自己会失败 —— 它有动机让自己看起来做对了。

### 为什么权限隔离？
- Planner：`--allowedTools "Read,Write"` 只能读 spec、写 plan
- Executor：`--dangerously-skip-permissions` 实际执行需要全权限
- Auditor：`--allowedTools "Read,Bash,Write"` 能 `cat metrics.json` 核数字，但 Bash 受限

Executor 是唯一高权限角色，Auditor 独立 session 兜底审查它。

### 为什么强制 metric 从文件读？
LLM 写 summary 时倾向 hallucinate 数字。`tools/extract_metric.py` 让数字必须从 `results/*.json` 提取，Auditor 终审会逐字核对。

### 为什么 60 秒 plan review？
plan 离谱的话，60 秒倒计时让你 Ctrl+C 还来得及。睡得太累让它继续跑也不会更糟（顶多浪费 token）。

### 为什么 hook 用 bash 不用 framework？
research 代码本来脆弱，夜里挂了你要能直接看 bash 哪行错了，而不是调试 framework。

---

## 适用 / 不适用

✅ **好用**：
- Benchmark 评测、ablation 扫描、多 seed 重复、数据预处理 pipeline
- 你给定明确"成功定义"的架构改进

❌ **不要用**：
- 探索性实验（"我也不知道想看什么"，先白天交互式调）
- < 30 分钟的小任务（杀鸡用牛刀）
- 需要人类审美判断的（生成质量评估等）

---

## 定制：硬件 / 依赖 / 个人风格

`CLAUDE.md` 里有一节"硬件背景"留了占位，安装后**改这一节**告诉 agent 你的机器配置（GPU 型号、CUDA 版本）。

`templates/experiment_template.md` 也有占位字段（`<your-project-name>` 等），写新 spec 时填具体值。

---

## 轮子提炼工具

`skills/extract_wheels.md` 是一份给 Claude Code 用的提示词，**增量模式**扫描历史实验、找共性、产出抽取提案。

用法：
```bash
cat $AIWF_HOME/skills/extract_wheels.md   # 复制内容粘到 Claude Code session
```

流程：
1. Claude Code 读状态档案 `experiments/_extraction_state.md` → 只分析新实验
2. 产出 `~/workspace/EXTRACTION_PROPOSAL.md` 后**停下**等你确认
3. 确认后执行抽取（含强制单测），更新状态档案

---

## 升级 / 卸载

```bash
cd ~/ai-experiment-workflow && git pull   # 拉新版
bash install.sh --upgrade                 # 重新检查依赖、补 workspace 新增目录
bash install.sh --uninstall               # 移除 env.sh + .bashrc 注入（数据不动）
```

---

## License

MIT — see [LICENSE](LICENSE).
