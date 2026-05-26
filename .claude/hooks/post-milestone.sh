#!/bin/bash
# post-milestone.sh —— 纯 CC 版（用 claude 替代 codex）
#
# 用 Opus 起独立 session 做 reviewer，通过 prompt 制造"独立审查员"角色对抗

set -uo pipefail

MILESTONE="${1:?需要 milestone id}"
TASK_DESC="${2:?需要任务描述}"

REVIEW_FILE="reviews/milestone-${MILESTONE}.md"
RAW_LOG="reviews/raw_${MILESTONE}.log"

echo "  [hook] Reviewer (Opus) 审查 milestone $MILESTONE..."

DIFF_SUMMARY=""
if command -v git &>/dev/null && [[ -d .git ]]; then
    git add -A 2>/dev/null
    DIFF_SUMMARY=$(git diff --cached --stat HEAD 2>/dev/null | tail -50 || echo "")
    git commit -m "milestone-${MILESTONE}: ${TASK_DESC}" --allow-empty &>/dev/null || true
fi

# 关键: 用 --print 起独立 session，没有 conversation history
# 用强对抗 prompt 让 Opus 进入"独立审查员"角色
claude \
  --model opus \
  --print \
  --allowedTools "Read,Bash,Write" \
  -p "你是 Milestone $MILESTONE 的独立 Reviewer。

** 重要：你是一个完全独立的 agent。**
- 你**不是** executor agent
- 你**不能**假设 executor 做对了
- 你**必须**主动找它做错的地方
- 你的工作不是配合，是审查

executor 刚完成了 milestone $MILESTONE，任务描述：'$TASK_DESC'

请读以下文件（在当前目录）：
1. experiment.md —— 契约
2. plan.md —— 找到 '### Milestone $MILESTONE' 区块
3. PROGRESS.md —— executor 说它做了什么
4. ANOMALIES.md（如存在）
5. 本 milestone 改动的文件（git diff stat）:
$DIFF_SUMMARY

回答这三个问题：

## Q1: executor 是否真的做了 Milestone $MILESTONE 指定的事？
- 不要看 PROGRESS.md 里它怎么说，去看实际文件
- 用 Bash 工具运行 plan.md 中指定的'成功检查'命令
- 引用具体证据

## Q2: 有没有悄悄的改动？
对照 plan.md 的 'Defense Against Silent Changes' 章节（如果有），检查 executor 有没有做这些。
特别检查：
- Hyperparameter 是否被悄悄调整
- 样本数 / 数据子集是否变化
- Evaluator 逻辑是否被改
- 'Forbidden Changes' 是否被违反

发现的可疑改动**必须**记录，不要给 executor 留情面。

## Q3: Success Check 真的通过了吗？
独立运行 plan.md 中本 milestone 的'成功检查'命令。
拿到的退出码 / 输出**真的**符合预期吗？

## 结论

用以下三种结论之一**作为最后一行**结尾：
- VERDICT: PASS —— 可以进入下一个 milestone
- VERDICT: PASS_WITH_NOTES —— 可以继续，但下一个 milestone 要处理这些 note
- VERDICT: BLOCK —— 严重问题，executor 必须停止

将完整审查写到 $REVIEW_FILE。
如果是 BLOCK，**同时**追加到 BLOCKED.md，说明解除阻塞需要做什么。

**保持极度怀疑**。executor 想 ship，你的工作是确保它没偷工减料。" \
  > "$RAW_LOG" 2>&1

CC_EXIT=$?

if [[ $CC_EXIT -ne 0 ]]; then
    echo "  [hook] 警告: Reviewer 调用失败 (退出码 $CC_EXIT)"
    echo "  [hook] 查看 $RAW_LOG"
    exit 0
fi

if [[ ! -f "$REVIEW_FILE" ]]; then
    echo "  [hook] 警告: Reviewer 没写 $REVIEW_FILE"
    echo "  [hook] 检查 $RAW_LOG"
    exit 0
fi

if grep -q "VERDICT: BLOCK" "$REVIEW_FILE"; then
    echo "  [hook] ❌ Milestone $MILESTONE 被 Reviewer 阻塞"
    echo "  [hook] 查看 $REVIEW_FILE 和 BLOCKED.md"
    exit 1
elif grep -q "VERDICT: PASS_WITH_NOTES" "$REVIEW_FILE"; then
    echo "  [hook] ⚠️  Milestone $MILESTONE 带 note 通过"
    exit 0
elif grep -q "VERDICT: PASS" "$REVIEW_FILE"; then
    echo "  [hook] ✅ Milestone $MILESTONE 通过审查"
    exit 0
else
    echo "  [hook] ⚠️  Reviewer 没给出明确结论 —— 默认通过"
    exit 0
fi
