# 实验生命周期：从你按下回车到结果落盘

按时间线拆解 —— 每个阶段发生了什么、谁在写哪些文件。这份文档帮你回答：

- 我按下 `runexp` 之后到底发生了什么？
- 哪些文件是什么时候产生的、由谁写的？
- 夜里我能看哪些文件判断进度？
- 早上起来按什么顺序读结果？

---

## T0 · 启动瞬间（脚本几秒内完成）

`runexp my-spec`（或 `bash run_experiment.sh ...`）一执行，[run_experiment.sh:24-79](../run_experiment.sh#L24-L79) 这段会**同步**创建一整个新实验目录：

```
experiments/20260601_HHMMSS_my-spec/        ← 时间戳来自启动那一刻
├── experiment.md                ← 你 spec 的副本（契约）
├── CLAUDE.md                    ← 从 AIWF_HOME 拷过来，告诉 executor 规则
├── report_template.md           ← REPORT.md 要长成的样子
├── META.json                    ← 实验名 / spec 来源 / 开始时间 / 主项目 / GPU / 各角色模型
├── .gitignore                   ← models/  *.pyc  __pycache__/
├── .git/                        ← git init -q，首个空 commit "init: experiment scaffolding"
├── .claude/hooks/post-milestone.sh   ← Reviewer hook 副本（executor 待会会调它）
├── tools/extract_metric.py      ← 提取 metric 的工具
├── results/                     ← 空，等 executor 填
├── logs/                        ← 空，马上要写
├── reviews/                     ← 空，reviewer hook 会写
└── notes/                       ← 空，executor 自由记笔记用
```

> 这一步**纯 bash，没调 Claude，所以很快**。终端会打印一个分隔条，显示实验名、目录、开始时间。

---

## T1 · Stage 1 — Planner 起飞（约 1-3 分钟）

[run_experiment.sh:86-137](../run_experiment.sh#L86-L137)：一个**新的、独立的 Claude Opus session**，只有 `Read` / `Write` 权限，prompt 强制它"我是规划员，绝不执行"。它读 `experiment.md`，产出：

```
+ plan.md                ← 这次实验的逐 milestone 计划，每个 milestone 带可机械验证的 bash 检查
+ logs/planner.log       ← Planner 的完整 stdout（tee 进去的）
```

如果 60 秒内 `plan.md` 没出现，脚本会用 `echo "错误: Planner 没产出 plan.md"` 直接退出（[L139-142](../run_experiment.sh#L139-L142)）。

然后脚本会**故意 `sleep 60`**（[L149](../run_experiment.sh#L149)）—— 这是给你一个**人工质检窗口**。你在 tmux 里看到提示后，如果 `cat plan.md` 发现计划离谱，这 60 秒里 Ctrl+C 可以让你不浪费后面几小时算力。

---

## T2 · Stage 2 — Executor 干活（主体阶段，wall clock 1-6h）

[run_experiment.sh:151-206](../run_experiment.sh#L151-L206)：另一个**独立 Claude Opus session**，这次开 `--dangerously-skip-permissions`。它按 `plan.md` 一步步推进。

外层套了 `timeout`（[L168](../run_experiment.sh#L168)），超出 wall clock 预算会被强杀（信号 TERM，30s 后还没退就 KILL）。

这一阶段的文件几乎全是 **executor 自己创造的**，大致会陆续出现：

```
+ HEARTBEAT.log              ← 每次工具调用追加一行（CLAUDE.md §8 强制要求）
+ PROGRESS.md                ← 每完成一个 milestone 追加一段（开始/完成时间/状态/产出）
+ ANOMALIES.md               ← （若有偏离 plan.md）必须先写这里再继续
+ BLOCKED.md                 ← （若卡死/超时）优雅退出前的求救信
+ logs/executor.log          ← Executor 的完整 stdout (tee)

+ results/<model>/metrics.json       ← 真实评测数字，REPORT.md 要从这里逐字复制
+ results/<model>/raw_outputs.jsonl  ← 每个样本的原始模型输出
+ results/comparison.json            ← 多模型对照（如适用）
+ results/*.png                      ← 混淆矩阵等图（如 plan 要求）

+ notes/*.json / *.jsonl             ← executor 中间产物：dataset_schema、parser_unit_test、sanity check 等

+ <project_specific>.py              ← executor 写的评测/数据处理代码（eval/、compute.py 等，看实验性质）

+ REPORT.md                          ← 最后一个 milestone 后写，按 report_template.md 的格式
```

**关键：每完成一个 milestone，executor 会自己调一次 hook**：

```bash
bash .claude/hooks/post-milestone.sh <N> "<描述>"
```

而 hook（[.claude/hooks/post-milestone.sh](../.claude/hooks/post-milestone.sh)）做的事情：

1. `git add -A` 把这个 milestone 的改动收集起来，生成 diff stat → 自动 commit `milestone-N: <描述>`
2. 起**又一个独立 Claude Opus session**（Reviewer）做对抗审查
3. 写两个文件：
   ```
   + reviews/milestone-<N>.md   ← Reviewer 的完整审查（Q1/Q2/Q3 + VERDICT）
   + reviews/raw_<N>.log        ← Reviewer 的原始 stdout
   ```
4. 根据 verdict：
   - `VERDICT: PASS` → hook 退出 0，executor 继续
   - `VERDICT: PASS_WITH_NOTES` → 退出 0，但带警告
   - `VERDICT: BLOCK` → 退出 1，**同时往 BLOCKED.md 追加阻塞原因**，executor 必须停手

所以 `reviews/` 目录会随时间持续填充。**这是你夜里能远程看进度的最直观信号**：`watch -n 60 ls -lt reviews/` 就能看到推进节奏。

---

## T3 · Stage 3 — Auditor 终审（10-30 分钟）

[run_experiment.sh:213-263](../run_experiment.sh#L213-L263)：**第 N 个独立 Claude Opus session**，有 `Read,Bash,Write`，角色是"完全不信任 executor 的终审员"。

它会：`cat experiment.md plan.md PROGRESS.md ANOMALIES.md REPORT.md results/*.json reviews/*.md` 全读一遍，然后**逐字核对** REPORT 的每个数字是否能在 `metrics.json` 里找到对应。

产物：

```
+ FINAL_AUDIT.md             ← 总评 TRUSTWORTHY / SUSPICIOUS / FAILED
                               + Metric 一致性核验（REPORT 写 X，实际 Y）
                               + 契约合规性检查
                               + 悄悄改动检测
                               + 工作流外溢检查
+ logs/auditor.log           ← Auditor 的完整 stdout (tee)
```

---

## T4 · 收尾（1 秒）

[run_experiment.sh:266-285](../run_experiment.sh#L266-L285)：用 inline Python 给 `META.json` 补一个 `ended_at` 字段，然后打印你早上的检查清单。

---

## 最终目录全景（成功完成时）

```
experiments/20260601_HHMMSS_my-spec/
├── experiment.md          ← T0 你给的契约
├── plan.md                ← T1 Planner 产出
├── PROGRESS.md            ← T2 Executor 一路追加
├── HEARTBEAT.log          ← T2 Executor 每次工具调用一行
├── ANOMALIES.md           ← T2 （若有偏离）
├── BLOCKED.md             ← T2 （若卡死）
├── REPORT.md              ← T2 最后产出
├── FINAL_AUDIT.md         ← T3 Auditor 终审
├── META.json              ← T0 创建，T4 补 ended_at
├── CLAUDE.md / report_template.md / .gitignore  ← T0 拷贝
│
├── logs/
│   ├── planner.log        ← T1
│   ├── executor.log       ← T2
│   └── auditor.log        ← T3
│
├── reviews/
│   ├── milestone-1.md / raw_1.log   ← 每个 milestone 一对，T2 hook 写
│   ├── milestone-2.md / raw_2.log
│   └── ...
│
├── results/               ← T2 评测产物（具体什么文件取决于 spec）
├── notes/                 ← T2 中间笔记
├── tools/extract_metric.py
├── .claude/hooks/post-milestone.sh
└── .git/                  ← 每个 milestone 一个 commit
```

---

## 你晚上能做什么 / 早上看什么

**夜里**（可选）：

```bash
tail -f experiments/<最新目录>/HEARTBEAT.log     # 心跳，5 分钟没动就是卡了
ls -lt experiments/<最新目录>/reviews/           # 看进度推到第几个 milestone

# 或者直接用 shell helper（见 README 的 Shell 命令速查）：
exp-summary   # 一眼看完最新实验
exp-status    # 短查
exp-watch     # 持续盯
```

**早上**（脚本结束时打印的优先级）：

1. `cat BLOCKED.md` — 存在就是夜里出事了
2. `cat FINAL_AUDIT.md` — Auditor 怎么评的
3. `cat REPORT.md` — 主结果
4. `cat ANOMALIES.md` — executor 自报的偏离

按这个顺序读，你能在 5 分钟内判断这次实验是真正可信、需要重跑、还是中途阻塞了。
