# 实验报告：<EXPERIMENT_NAME>

**状态**: ✅ 完成 / ⚠️ 部分完成 / ❌ 阻塞  
**开始时间**: <ISO 时间戳>  
**完成时间**: <ISO 时间戳>  
**Wall clock**: <X 小时 Y 分钟>

---

## 核心结果

| Metric | Model A (baseline) | Model B (treatment) | Δ |
|--------|-------------------|---------------------|---|
| 总分 | X.XXX | X.XXX | ±X.X pp |
| <类目 1> | X.XXX | X.XXX | ±X.X pp |
| <类目 2> | X.XXX | X.XXX | ±X.X pp |

> 所有数字必须直接从 `results/<model>/metrics.json` 提取，禁止从记忆引用。

## 假设验证

**预期**: <从 experiment.md §2 复制>  
**观察**: <一句话>  
**结论**: ✅ 符合 / ⚠️ 部分符合 / ❌ 反驳 / 🤔 意外（见 ANOMALIES.md）

## Sanity Check

- [ ] 两个模型的样本数一致: A=<N>, B=<N>
- [ ] 两组结果的 sample_id 完全一致（已用 diff 验证）
- [ ] 使用了相同的 generation config: temperature=<X>, max_tokens=<Y>
- [ ] 使用了相同的 evaluator（脚本 hash: <sha256>）
- [ ] 没有跳过任何类目

## 偏离计划的地方

> 任何对 experiment.md 的偏离都列在这里。禁止修改项的违反写到 BLOCKED.md，不要写在这里。

例：
- 因为 category 3 触发 OOM，将 batch_size 从 32 降到 16。这是允许的改动（仅性能参数）。

如无偏离：写 "无"。

## 异常事件

> 引用 ANOMALIES.md 里的关键事件。例：

- model A 上有 2 个样本生成超时（>120s），已用 `[TIMEOUT]` 占位
- (其他)

如无异常：写 "未观察到"。

## 建议的后续实验

> Agent 根据这次结果建议下一步。你早上看完决定要不要做。

1. ...
2. ...

## 产出文件

- 每条样本的输出: `results/A/raw_outputs.jsonl`, `results/B/raw_outputs.jsonl`
- Metric 文件: `results/A/metrics.json`, `results/B/metrics.json`
- 分布图: `results/comparison_plot.png`
- 完整执行 log: `logs/execution.log`
- Codex 审查记录: `reviews/`
