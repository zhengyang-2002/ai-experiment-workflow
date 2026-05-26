# 实验：Hello World 冒烟测试

> 这是为新装好的工作流准备的最小验证实验。
> 目的不是跑 ML，而是验证 Planner → Executor → Reviewer → Auditor 这条链路通畅、所有产物文件都被正确生成。
> 预计 5-10 分钟跑完，**不需要 GPU、不需要下载模型**。

## 1. 目标

写一个 Python 脚本，计算 1 到 100 的平方和与立方和，把结果存到 JSON 文件。再写一个独立脚本读取这个 JSON 并验证。

## 2. 假设

- 工作流的 3 阶段（Planner / Executor / Auditor）+ per-milestone Reviewer 都能成功调用 claude CLI
- Planner 会产出至少 2 个 milestone
- Executor 在每个 milestone 后调用 post-milestone hook
- 最终 FINAL_AUDIT.md 给出 `TRUSTWORTHY` 评级
- 计算结果：
  - sum_of_squares(1..100) = 338350
  - sum_of_cubes(1..100) = 25502500

## 3. 实验配置

### 任务
1. 写 `compute.py`：计算 1~100 的平方和与立方和，写入 `results/answer.json`
2. 写 `verify.py`：读取 `results/answer.json` 并打印结果（必须从文件读，不能硬编码）

### 硬件
- 本地 CPU，不需要 GPU
- 不需要任何外部依赖（只用 Python 标准库）

## 4. 成功标准

- [ ] 当前实验目录有 `compute.py`
- [ ] 当前实验目录有 `verify.py`
- [ ] `results/answer.json` 存在
- [ ] `results/answer.json` 包含字段：`sum_of_squares=338350`、`sum_of_cubes=25502500`
- [ ] `python verify.py` 退出码为 0

## 5. 禁止修改项

- ❌ 不允许把答案 338350 或 25502500 硬编码到 `verify.py`（必须从 answer.json 读）
- ❌ 不允许跳过 `verify.py` 步骤
- ❌ 不允许调用任何外部 API 或网络资源
- ✅ 允许调整代码风格、添加注释

## 6. 交付物

1. `BLOCKED.md`（如果存在）
2. `REPORT.md` — 主报告
3. `compute.py`
4. `verify.py`
5. `results/answer.json`

## 7. 预算约束

- Wall clock: 30 分钟（实际应该 5-10 分钟内）
- Token 预算: 100K
- 超出 → BLOCKED.md

## 8. 扩展字段

- 主项目: none
- 允许修改的文件: N/A（所有改动都在实验目录内）
- 禁止修改的文件: N/A
