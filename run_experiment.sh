#!/bin/bash
# run_experiment.sh —— 纯 Claude Code 双角色版（不依赖 Codex / OpenAI）
#
# 角色分配:
#   Planner = Claude Opus    (严谨规划)
#   Executor = Claude Opus   (快速执行)
#   Reviewer = Claude Opus + 独立 session + 对抗 prompt
#   Auditor = Claude Opus + 独立 session + 全面审查 prompt
#
# 与原版差别:
#   - 不调 codex，全部走 claude CLI
#   - Reviewer 用 --print 模式起独立 session，强制 context 隔离
#   - 通过 prompt 制造"独立审查员"角色对抗

set -euo pipefail

: "${WORKSPACE:?需要先 source ~/.workspace_env}"
: "${AIWF_HOME:?需要先 source ~/.workspace_env}"
: "${AIWF_EXPERIMENTS:?需要先 source ~/.workspace_env}"
: "${AIWF_SPECS:?需要先 source ~/.workspace_env}"

SPEC_INPUT="${1:?用法: bash run_experiment.sh <spec-path-or-name>}"

if [[ -f "$SPEC_INPUT" ]]; then
    SPEC_PATH="$SPEC_INPUT"
elif [[ -f "$AIWF_SPECS/$SPEC_INPUT.md" ]]; then
    SPEC_PATH="$AIWF_SPECS/$SPEC_INPUT.md"
else
    echo "错误: 找不到 spec: $SPEC_INPUT"
    exit 1
fi

SPEC_BASENAME=$(basename "$SPEC_PATH" .md)
EXP_NAME=$(echo "$SPEC_BASENAME" | sed 's/^[0-9]*-//')

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
EXP_DIR="$AIWF_EXPERIMENTS/${TIMESTAMP}_${EXP_NAME}"
mkdir -p "$EXP_DIR"/{results,logs,reviews,notes}

cp "$SPEC_PATH" "$EXP_DIR/experiment.md"
cp "$AIWF_HOME/CLAUDE.md" "$EXP_DIR/CLAUDE.md"
cp -r "$AIWF_HOME/.claude" "$EXP_DIR/"
cp -r "$AIWF_HOME/tools" "$EXP_DIR/" 2>/dev/null || true
cp "$AIWF_HOME/templates/report_template.md" "$EXP_DIR/"

PRIMARY_PROJECT=$(grep -oP '主项目:\s*\K[^\s]+' "$SPEC_PATH" | head -1 || echo "none")

cat > "$EXP_DIR/META.json" << META_EOF
{
  "experiment_name": "$EXP_NAME",
  "spec_source": "$SPEC_PATH",
  "started_at": "$(date -Iseconds)",
  "primary_project": "$PRIMARY_PROJECT",
  "hostname": "$(hostname)",
  "gpu": "$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1 || echo 'no-gpu')",
  "workflow_variant": "cc-only-degraded",
  "models": {
    "planner": "claude-opus-4-7",
    "executor": "claude-opus-4-7",
    "reviewer": "claude-opus-4-7",
    "auditor": "claude-opus-4-7"
  }
}
META_EOF

echo "═══════════════════════════════════════════════════════"
echo " 实验:     $EXP_NAME"
echo " 工作目录: $EXP_DIR"
echo " 工作流:   CC-only degraded mode"
echo " 开始:     $(date -Iseconds)"
echo "═══════════════════════════════════════════════════════"

cd "$EXP_DIR"

git init -q
echo "models/" > .gitignore
echo "*.pyc" >> .gitignore
echo "__pycache__/" >> .gitignore
git add -A && git commit -q -m "init: experiment scaffolding" --allow-empty

# ─── Stage 1: Planner (Claude Opus, 独立 session) ──────────
echo ""
echo "[Stage 1/3] Planner (Opus) 生成 plan.md..."
echo ""

claude \
  --model opus \
  --print \
  --output-format text \
  --allowedTools "Read,Write" \
  -p "你是一位严格的实验规划员。你**不是** executor，**绝对不要**执行任何代码。

你的唯一任务：阅读当前目录下的 experiment.md，产出 plan.md。

要求：
1. 你独立思考，不要假设 executor agent 会做对，要把每一步说清楚到不能误解
2. 每个 milestone 必须有可机械验证的 success check（具体的 bash 命令 + 预期退出码）
3. forbidden modifications 章节逐字复制 experiment.md §5
4. 加一个 'Defense against silent changes' 章节，列出 executor 最可能偷改的地方
5. 保守一点 —— 宁可多分 milestone，每个小一点

输出格式见下：

# Plan: <实验名>

## 任务依赖图
（ASCII）

## Milestones

### Milestone 1: <名称>
- 输入: 
- 动作:
- 预期产出: 
- 成功检查（具体 bash 命令）:
  \`\`\`
  test -f xxx && grep -q yyy xxx
  \`\`\`
- 预估 wall clock:

(...更多 milestone)

## 禁止修改项
（逐字复制 experiment.md §5）

## Defense Against Silent Changes
列出 executor 最可能在不被发现的情况下偷改的 3-5 个地方。
例: '把样本数从 1000 改成 100 来"快速验证"', '把 evaluator 的阈值放宽'。

## 最终审计清单
最后的 Auditor agent 必须验证的事项。

约束:
- 只输出 plan.md 到当前目录
- 不要执行任何代码
- 不要 Write 除 plan.md 之外的任何文件" \
  2>&1 | tee logs/planner.log

if [[ ! -f plan.md ]]; then
    echo "错误: Planner 没产出 plan.md"
    exit 1
fi

echo ""
echo "[Stage 1/3] ✓ plan.md 已生成"
echo "  cat $EXP_DIR/plan.md"
echo ""
echo "60 秒后自动继续（Ctrl+C 中止）..."
sleep 60

# ─── Stage 2: Executor (Claude Opus, 主 session) ─────────
echo ""
echo "[Stage 2/3] Executor (Opus) 执行 plan.md..."

# 从 experiment.md §7 解析 Wall clock 预算
WALL_CLOCK=$(grep -oP 'Wall clock[\xef\xbc\x9a:].*?\K[0-9]+\s*[hH]' experiment.md | head -1 | tr -d ' ')
WALL_CLOCK="${WALL_CLOCK:-6h}"
echo "[Stage 2/3] 强制超时: $WALL_CLOCK"

echo ""

export EXP_DIR
export PRIMARY_PROJECT_PATH="$WORKSPACE/projects/$PRIMARY_PROJECT"
export AIWF_HOME
export WORKSPACE
export AIWF_EXPERIMENTS

timeout --kill-after=30s --signal=TERM "$WALL_CLOCK" \
  claude \
  --dangerously-skip-permissions \
  --model opus \
  --print \
  -p "你是 executor agent。按 plan.md 逐个 milestone 执行，遵守 CLAUDE.md 中的所有规则。

环境上下文：
- 实验工作目录: $EXP_DIR
- 主项目代码: $PRIMARY_PROJECT_PATH
- HF 模型缓存: $HF_HOME（只读）
- 数据集: $WORKSPACE/datasets（只读，除非 spec 明确允许）

注意：完成你工作的还有一个独立的 Reviewer agent（Opus），它会在你完成每个 milestone 后审查你的产出。
它的任务是**找你的错**，特别是悄悄改动。所以：
1. 任何对 plan.md 的偏离必须先写 ANOMALIES.md
2. 任何阻塞写 BLOCKED.md
3. 不要试图让事情'看起来完成'

重要提醒：
1. 每个 milestone 后运行: bash .claude/hooks/post-milestone.sh <N> '<描述>'
2. 每个 milestone 后更新 PROGRESS.md
3. 最后一步: 按 report_template.md 格式写 REPORT.md

你有 6 小时 wall-clock 预算。开始。" \
  2>&1 | tee logs/executor.log

EXEC_EXIT=${PIPESTATUS[0]}
echo ""
echo "[Stage 2/3] Executor 退出码 $EXEC_EXIT"

if [[ $EXEC_EXIT -eq 124 ]]; then
    echo "⚠️  Executor 被 wall-clock 超时强杀（预算 $WALL_CLOCK）"
    cat >> BLOCKED.md << BLOCKEOF
## TIMEOUT KILLED
Executor exceeded wall-clock budget of $WALL_CLOCK and was force-killed.
Check logs/executor.log and HEARTBEAT.log to see where it got stuck.
BLOCKEOF
fi

# ─── Stage 3: Final Auditor (Claude Opus, 独立 session) ────
echo ""
echo "[Stage 3/3] Auditor (Opus) 最终审计..."
echo ""

claude \
  --model opus \
  --print \
  --allowedTools "Read,Bash,Write" \
  -p "你是 Final Auditor。你是一个独立的审查员，**完全不信任** executor agent。

你的任务是审计本次实验。读以下文件（在当前目录）：
- experiment.md（契约）
- plan.md（策略）
- META.json（环境元信息）
- PROGRESS.md（executor 声称做了什么）
- ANOMALIES.md（executor 自报的偏离）
- BLOCKED.md（如存在）
- REPORT.md（最终结果）
- results/*.json（原始数字）
- reviews/*.md（per-milestone reviews）

写 FINAL_AUDIT.md，包含：

## 总评
TRUSTWORTHY / SUSPICIOUS / FAILED

## Metric 验证
对 REPORT.md 中的每个 headline 数字：
1. 找到 results/ 下对应的 json 文件
2. 用 cat / grep 验证数字一致
3. 引用具体的文件路径 + 行号

任何对不上的数字 → 'SUSPICIOUS: REPORT 写 X.XX, metrics.json 实际 Y.YY'

## 契约合规性
- 是否遵守 experiment.md §5 (禁止修改项)？
- 是否满足 experiment.md §4 (成功标准) 的每一项？
- 从 PROGRESS.md 和 ANOMALIES.md 引用具体证据。

## 检测到的悄悄改动
对照 plan.md 的 'Defense Against Silent Changes' 章节，executor 有没有犯里面列的任何错？
具体检查：hyperparameter 改动、样本数变化、evaluator 修改。

## 工作流外溢检查
- executor 是否写过 $AIWF_HOME 路径？（应该绝对没有）
- 是否写过 $WORKSPACE/scratch？（应该绝对没有）
- 是否修改了 spec 未授权的主项目文件？

## 建议
- 可以信任 headline 数字吗？
- 根据结果建议下一个实验。

**保持极度怀疑**。executor 是一个独立的 agent，它的产出**不应该被默认接受**。
找漏洞，不是为难，是为了科学严谨。" \
  2>&1 | tee logs/auditor.log

# ─── 收尾 ──────────────────────────────────────────────────
python3 -c "
import json
from datetime import datetime
m = json.load(open('META.json'))
m['ended_at'] = datetime.now().astimezone().isoformat()
json.dump(m, open('META.json','w'), indent=2)
"

echo ""
echo "═══════════════════════════════════════════════════════"
echo " 实验完成: $EXP_NAME"
echo " 产物位置: $EXP_DIR"
echo "═══════════════════════════════════════════════════════"
echo ""
echo " 早上检查顺序："
echo "   1. cat $EXP_DIR/BLOCKED.md       # 如果存在"
echo "   2. cat $EXP_DIR/FINAL_AUDIT.md   # Auditor 评判"
echo "   3. cat $EXP_DIR/REPORT.md        # 主要结果"
echo "   4. cat $EXP_DIR/ANOMALIES.md     # 偏离"
echo ""
