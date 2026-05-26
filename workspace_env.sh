# ai-experiment-workflow — shell functions & aliases
#
# This file is sourced by ~/.config/aiwf/env.sh after the following env vars
# are exported:
#   WORKSPACE, AIWF_HOME, AIWF_EXPERIMENTS, AIWF_SPECS
#
# Do not put env vars here — they belong in ~/.config/aiwf/env.sh so users
# can customize without editing the repo.

# ─── 目录跳转别名 ─────────────────────────────────────────
alias ws='cd "$WORKSPACE"'
alias wsexp='cd "$WORKSPACE/experiments"'
alias wsproj='cd "$WORKSPACE/projects"'
alias aiwf='cd "$AIWF_HOME"'

# ─── 启动实验 ─────────────────────────────────────────────
runexp() {
    if [ -z "$1" ]; then
        echo "用法: runexp <spec-name-without-.md>"
        echo "例: runexp 20260526-mmbench-baseline"
        echo ""
        echo "可用 specs:"
        ls "$AIWF_SPECS" 2>/dev/null | sed 's/^/  /'
        return 1
    fi
    cd "$AIWF_HOME"
    bash run_experiment.sh "$AIWF_SPECS/$1.md"
}

# ─── 实验进度监控 ─────────────────────────────────────────
_exp_latest() {
    ls -t "$AIWF_EXPERIMENTS" 2>/dev/null | grep -v '^_' | head -1
}

# 一次性看完最新实验全貌
exp-summary() {
    local exp
    exp=$(_exp_latest)
    [ -z "$exp" ] && echo "没有实验" && return
    local dir="$AIWF_EXPERIMENTS/$exp"
    echo "═══ $exp ═══"
    echo ""
    echo "--- META ---"
    python3 -c "
import json
try:
    m = json.load(open('$dir/META.json'))
    print(f\"  开始: {m.get('started_at','?')}\")
    print(f\"  GPU:  {m.get('gpu','?')}\")
    print(f\"  主项目: {m.get('primary_project','?')}\")
except Exception as e:
    print(f\"  (META.json unreadable: {e})\")
" 2>/dev/null
    echo ""
    echo "--- 状态 ---"
    if [ -f "$dir/FINAL_AUDIT.md" ]; then
        local verdict
        verdict=$(grep -oP "总评.*\K(TRUSTWORTHY|SUSPICIOUS|FAILED)" "$dir/FINAL_AUDIT.md" | head -1)
        echo "  ✓ 实验完成: $verdict"
    elif [ -f "$dir/BLOCKED.md" ]; then
        echo "  ❌ 阻塞:"
        head -5 "$dir/BLOCKED.md" | sed 's/^/    /'
    else
        echo "  🔄 进行中"
    fi
    echo ""
    echo "--- 最近 milestone ---"
    grep -E "^## Milestone" "$dir/PROGRESS.md" 2>/dev/null | tail -3 | sed 's/^/  /'
    echo ""
    if [ -f "$dir/HEARTBEAT.log" ]; then
        echo "--- 最后心跳 ---"
        tail -1 "$dir/HEARTBEAT.log" | sed 's/^/  /'
        local last_beat last_ts now_ts idle
        last_beat=$(tail -1 "$dir/HEARTBEAT.log" | grep -oP '^\S+')
        last_ts=$(date -d "$last_beat" +%s 2>/dev/null)
        now_ts=$(date +%s)
        if [ -n "$last_ts" ]; then
            idle=$((now_ts - last_ts))
            if [ $idle -gt 300 ]; then
                echo "  ⚠️  最后心跳是 $((idle / 60)) 分钟前——可能卡死"
            else
                echo "  ✓ 心跳活跃（$idle 秒前）"
            fi
        fi
    fi
}

# 短查：只看心跳 + 最近 PROGRESS
exp-status() {
    local exp
    exp=$(_exp_latest)
    [ -z "$exp" ] && echo "没有实验" && return
    local dir="$AIWF_EXPERIMENTS/$exp"
    echo "═══ $exp ═══"
    echo "--- Heartbeat (最新 5 条) ---"
    tail -5 "$dir/HEARTBEAT.log" 2>/dev/null || echo "  (还没有心跳)"
    echo ""
    echo "--- PROGRESS.md (最后 15 行) ---"
    tail -15 "$dir/PROGRESS.md" 2>/dev/null || echo "  (无)"
}

# 实时盯：watch 模式
exp-watch() {
    local exp
    exp=$(_exp_latest)
    [ -z "$exp" ] && echo "没有实验" && return
    watch -n 30 -c "tail -10 $AIWF_EXPERIMENTS/$exp/HEARTBEAT.log 2>/dev/null && echo && tail -5 $AIWF_EXPERIMENTS/$exp/PROGRESS.md 2>/dev/null"
}

# 归档实验
exp-archive() {
    if [ -z "$1" ]; then
        echo "用法: exp-archive <实验目录名>"
        return 1
    fi
    mkdir -p "$AIWF_EXPERIMENTS/_archive"
    mv "$AIWF_EXPERIMENTS/$1" "$AIWF_EXPERIMENTS/_archive/"
    echo "已归档: $1"
}
