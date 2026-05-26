# 实验：<EXPERIMENT_NAME>

> 填写这份文档 = 你和 agent 之间的契约。Planner 据此生成执行计划，Executor 据此执行，Reviewer / Auditor 据此审查。
> 凡是没在这里写明的事情，agent 都不能"自由发挥"。

---

## 1. 目标（一句话）

例：在 `<benchmark_name>` 上评测 `<model_A>` 与 `<model_B>` 的性能差距。

## 2. 假设（你预期看到什么）

例：model A 在 `<某类目>` 低 5-10pp，在 `<另一类目>` 持平，总分低 3-5pp。

> 这一项非常重要：agent 早上 review 时会对照你的预期。

## 3. 实验配置

### 模型
- Model A (baseline): `<HF repo 或本地路径>`
- Model B (treatment): `<HF repo 或本地路径>`
- 推理框架: vLLM / transformers / 其他

### Benchmark / 数据集
- 名称: `<benchmark_name>`
- 数据路径: `$WORKSPACE/datasets/raw/<dataset>/`
- 评测脚本: `eval/run_<dataset>.py`

### 硬件
- 机器：`<本机硬件，例如：单卡 RTX 4090 24GB / 8×A100>`
- 显存预算：`<例如 24GB>`
- Wall clock 预算：`<例如 6 小时>`

## 4. 成功标准

- [ ] 两个模型都成功跑完全部样本
- [ ] 每条样本输出落盘到 `results/{model}/raw_outputs.jsonl`
- [ ] metrics.json 包含完整 schema
- [ ] sample_id 对齐
- [ ] 同一份 evaluator 计算两个模型

## 5. 禁止修改项

- ❌ 不允许减少评测样本数量
- ❌ 不允许修改 evaluator 逻辑
- ❌ 不允许对两个模型用不同 generation config
- ❌ 不允许跳过任何 category
- ✅ 允许调整 batch_size、num_workers 等性能参数

## 6. 交付物

1. `BLOCKED.md` — 如果存在
2. `REPORT.md`
3. `ANOMALIES.md`
4. `results/<model>/metrics.json`
5. `results/<model>/raw_outputs.jsonl`
6. `logs/execution.log`

## 7. 预算约束

- Wall clock: `<例如 6h>` 硬上限
- Token: `<例如 800K>`
- 显存: `<例如 24GB>`

## 8. 扩展字段（涉及代码改动时填写）

### 主项目
> 这个实验主要动哪个 repo。如果只是评测、不改任何业务代码，写 `none`。

- 主项目: `<your-project-name / none>`

### 允许修改的文件
> 在主项目内，agent 可以修改的具体路径。白名单制。

- `<path/to/file>`

### 禁止修改的文件

- `tests/`
- `README.md`
- `<其它关键路径>`

### 数据集写权限
> 默认 datasets/ 只读。需要预处理落盘的话明确指定。

- 可写: `$WORKSPACE/datasets/processed/<this-exp-name>/`
- 只读: 其他所有 datasets 路径

### 向后兼容性检查

- 必须通过: `<test command>`

### 验证实验

- Sanity: `<sanity check>`
- Regression: `<regression bound>`
- Improvement: `<improvement target>`
