# 实验：MMBench-CN 上 Qwen2-VL-7B 基线评测

## 1. 目标

在 MMBench-CN 上跑通完整评测流程，建立后续自研 VLM 评测的基线 pipeline 和参考分数。

## 2. 假设

Qwen2-VL-7B 在 MMBench-CN 上：
- 总分在 60-68% 之间
- Perception 类目 > Reasoning 类目 5-10pp
- OCR 类目接近 75%（Qwen 系列强项）

如果偏离这个范围 ±10pp，怀疑评测脚本写错了。

## 3. 实验配置

### 模型
- Model: `Qwen/Qwen2-VL-7B-Instruct`
- 推理: vLLM 0.6+ 加 `--limit-mm-per-prompt image=1`

### Benchmark
- 名称: MMBench-CN dev split
- 数据路径: `/data/benchmarks/mmbench_cn_dev.tsv`
- 评测脚本: agent 创建 `eval/run_mmbench.py`
- 类目: 来自 MMBench 分类体系的 20 个子类目

### 硬件
- 单卡 GPU（≥ 24GB 显存）
- vLLM tensor_parallel_size=1
- Wall clock 预算：4 小时（只跑一个模型的 benchmark）

## 4. 成功标准

- [ ] vLLM 服务成功拉起，能响应 health check
- [ ] 全部 N 条样本（应为约 4000+）完整跑完
- [ ] 每条样本的 raw 输出和 prediction 落盘到 `results/qwen2vl/raw_outputs.jsonl`
- [ ] 按官方 MMBench evaluator 计算 总分 + 分类目分
- [ ] 结果存到 `results/qwen2vl/metrics.json`，schema 包含:
      `{ "overall": float, "categories": {name: float}, "sample_count": int }`
- [ ] 完整执行 log 在 `logs/execution.log`

## 5. 禁止修改项

- ❌ 不允许减少样本数量
- ❌ 不允许修改 generation config 之外的 prompt / template
  （注：generation config 中 temperature=0, top_p=1, max_new_tokens=512，必须严格使用这些值）
- ❌ 不允许跳过任何 category
- ❌ 不允许用非官方 evaluator 的算分方式
- ✅ 允许调 vLLM 的 batch / kv_cache 等性能参数
- ✅ 允许 retry 失败的样本（最多 2 次）
- ✅ 允许在 sample 真的生成失败时记录为 `[GENERATION_FAILED]` 并参与统计

## 6. 交付物

1. `BLOCKED.md` — 如果存在
2. `REPORT.md`
3. `ANOMALIES.md`
4. `results/qwen2vl/metrics.json`
5. `results/qwen2vl/raw_outputs.jsonl`
6. `eval/run_mmbench.py` — 复用脚本，下次跑其他模型直接换 model_path
7. `logs/execution.log`

## 7. 预算约束

- Wall clock: 4h 硬上限
- Token 预算: 600K
- 显存: ≥ 24GB
- 超出 → BLOCKED.md

## 8. 扩展字段

- 架构改动: N/A
- 未来用途: 这次跑通后，下次只需改 `--model-path` 就能跑其他 VLM
- 向后兼容性: pipeline 设计要让 `eval/run_mmbench.py` 接受 `--model-path` 参数
