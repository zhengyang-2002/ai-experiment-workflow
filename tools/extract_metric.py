#!/usr/bin/env python3
"""
extract_metric.py —— 从结果 JSON 文件中逐字读取一个 metric 值。

设计目的：CC 写 REPORT.md 时调用此脚本，让它无法编造或记错数字。

用法:
    python tools/extract_metric.py results/qwen2vl/metrics.json overall
    python tools/extract_metric.py results/qwen2vl/metrics.json categories.OCR
"""
import json
import sys
from pathlib import Path


def get_nested(d, key_path):
    """对 key_path='a.b.c' 返回 d['a']['b']['c']。"""
    keys = key_path.split(".")
    for k in keys:
        if isinstance(d, dict):
            if k not in d:
                return None, f"key '{k}' not found in {list(d.keys())}"
            d = d[k]
        else:
            return None, f"cannot index '{k}' into non-dict {type(d).__name__}"
    return d, None


def main():
    if len(sys.argv) < 3:
        print("用法: extract_metric.py <json_path> <key_path>", file=sys.stderr)
        print("例: extract_metric.py results/x/metrics.json categories.OCR", file=sys.stderr)
        sys.exit(2)

    path = Path(sys.argv[1])
    key_path = sys.argv[2]

    if not path.exists():
        print(f"错误: 文件不存在: {path}", file=sys.stderr)
        print("如果你预期这里有 metric，那说明你还没算它。", file=sys.stderr)
        sys.exit(1)

    with open(path) as f:
        data = json.load(f)

    value, err = get_nested(data, key_path)
    if err:
        print(f"错误: {err}", file=sys.stderr)
        print(f"顶层可用 key: {list(data.keys())}", file=sys.stderr)
        sys.exit(1)

    # 逐字打印，让 CC 复制精确的值
    if isinstance(value, float):
        print(f"{value:.6f}")
    else:
        print(json.dumps(value))


if __name__ == "__main__":
    main()
