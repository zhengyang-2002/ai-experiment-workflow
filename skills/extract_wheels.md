# 任务：从历史实验中提取通用轮子到 project（增量模式）

## 项目结构（背景）

- `~/workspace/experiments/<timestamp>_<name>/` — 一次实验的**不可变快照**。每个目录里有 `experiment.md`（科学问题）、`REPORT.md`（实际结果）、以及实验代码（通常在 `eval/`、`tools/`、根目录 `*.py`）
- `~/workspace/experiments/_archive/` — 已归档的失败/废弃实验，**参考价值低，默认跳过**
- `~/workspace/experiments/_extraction_state.md` — **状态档案**，记录每个实验是否已分析、抽取历史、待观察候选、已拒绝清单。每次运行必读必更新
- `~/workspace/projects/<name>/` — 长期演化的**固定资产**（轮子库），常见命名示例：
  - `<your-eval-project>/` — 评测相关（parser、metric、dataset loader 等）
  - `<your-model-project>/` — 模型/训练相关
  - `<your-tools>/` — 个人小工具

## 你的任务

**增量**扫描 `~/workspace/experiments/` 下尚未分析过的实验目录，结合历史状态，提议把新出现的共性代码抽到合适的 project 里。

## 工作流程（严格按顺序）

### Step 0: 读历史状态

读 `~/workspace/experiments/_extraction_state.md`：

- 若**不存在** → 视为首次运行，全量扫描所有非归档实验，并在 Step 5 创建状态档案
- 若**存在** → 解析出四个集合：
  - `已分析实验`：本次跳过(除非它新增了文件)
  - `已抽取轮子`：对应文件/模式不再当候选
  - `待观察候选`：单次出现的模式，本次要在新实验里找**配对**
  - `已拒绝`：永不抽取的模式

### Step 1: 找出"新实验"

列出 `experiments/` 下所有有效实验目录（排除 `_archive/`、`_specs/`、`_templates/`、`_index.md`、`_extraction_state.md`）。

对比 `已分析实验` 列表，得到 **新实验集合**。本次只读这些新实验的：
1. `experiment.md` 前 50 行 — 科学问题
2. `REPORT.md` 前 80 行（若存在）— 实际做了什么
3. 代码目录 `ls`（`eval/`、`tools/`、根目录 `*.py`）— 文件清单

**不要**逐行读代码，先抓结构。**不要**重读已分析过的旧实验。

### Step 2: 对比与配对

把新实验的代码清单与历史交叉比对，候选分三种来源：

1. **新实验之间的共性**（两个新实验都有 `parser.py`）→ 直接候选
2. **新实验匹配上"待观察候选"**（旧实验留下的单例 + 新实验里又出现了）→ 立刻配对成候选
3. **新实验单独出现的潜在通用代码**（只在 1 个新实验里出现）→ 加入"待观察候选"，本次不抽

对每个候选确认：
- **至少 2 处来源**（其中可以包含历史"待观察候选"指向的旧实验代码）
- **不依赖单个实验的特殊上下文**（数据集硬编码、特殊评测协议）
- **行为应该一致或可参数化统一**
- **不在"已抽取"或"已拒绝"列表里**

### Step 3: 产出提案（关键！不要直接动手）

写一个 `EXTRACTION_PROPOSAL.md` 到 `~/workspace/` 根目录：

```markdown
# 轮子提取提案 (生成于 <ISO 时间戳>)

## 本次新增实验
- experiments/20260601_xxx_ravdess/
- experiments/20260605_yyy_esd/

## 候选清单

### 候选 1: <模块名，如 emotion_parser>
- **来源类型**: 新实验之间共性 / 配对待观察候选 / ...
- **来源**:
  - experiments/.../eval/parser.py (162 行) [来自待观察]
  - experiments/.../eval/parser.py (180 行) [新实验]
- **共性**: ...
- **差异**: ...
- **建议目标**: projects/<your-eval-project>/src/<your_eval_pkg>/emotion_parser.py
- **建议 API**: parse(text: str) -> str
- **风险**: ...
- **推荐度**: ⭐⭐⭐ (强烈推荐 / 推荐 / 待观察)

### 候选 2: ...

## 新增"待观察候选"（本次只出现 1 次，下次配对再抽）

- `audio_sanity_check`: 仅在 experiments/.../sanity_check_audio_path.py 出现

## 跳过原因记录

- `verify_dataset.py` (新实验里出现)：已在历史"已拒绝"列表
- ...

## 下一步

人工 review 此提案，确认后告诉我"执行候选 1, 2, 4"，我再实际操作。
```

**写完提案后停下，等待人工确认。不要自己执行抽取。**

### Step 4: 收到确认后，逐个执行

对每个被批准的候选：

1. 在 `projects/<target>/src/<package_name>/` 下创建模块文件
2. 合并多个版本的代码 — **保留所有版本的功能，差异处用参数化**
3. 文件顶部加溯源注释：
   ```python
   """
   Extracted on <date> from:
   - experiments/20260525_xxx/eval/parser.py
   - experiments/20260601_yyy/eval/parser.py

   Original semantics preserved. Differences resolved by: ...
   """
   ```
4. **写单元测试** — 覆盖原代码的所有输入分支，放在 `projects/<target>/tests/test_<module>.py`
5. 如果 project 还没有 `setup.py`，创建一个（src/ 布局，包名按现有约定）
6. **不要**修改任何实验目录里的文件 — 它们是冻结的审计证据
7. 运行单测，确认通过

### Step 5: 更新状态档案 + 收尾汇报

**先更新** `experiments/_extraction_state.md`：

- `已分析实验`：追加本次所有新实验目录名 + 分析日期
- `已抽取的轮子`：把这次实际抽取成功的写进去，记录来源实验
- `待观察候选`：追加本次仅 1 次出现的模式；移除本次已配对抽取的
- `已拒绝`：若 review 时你判断某些模式永不抽，记到这里

状态档案模板（若首次创建）：

```markdown
# 轮子提取状态

最后更新: <ISO 时间戳>

## 已分析实验

| 实验目录 | 分析日期 | 备注 |
|---|---|---|
| 20260525_xxx | 2026-05-26 | |

## 已抽取的轮子

| 模块 | 目标 path | 抽取日期 | 来源实验 |
|---|---|---|---|

## 待观察候选（出现 1 次，等下次出现就抽）

- (空)

## 已拒绝（永不考虑）

- (空)
```

**然后**输出一份 `EXTRACTION_REPORT.md`：
- 实际抽取了哪些模块，放到哪个 project
- 每个模块的单测通过情况
- project 是否新建 setup.py / 是否需要 `pip install -e .`
- 下次新实验如何 import 这些模块（给一段示例 import）
- 状态档案的差异摘要（新增了 N 个已分析实验、M 个抽取、K 个待观察）

## 硬约束

- **绝对不修改 experiments/ 下任何实验目录里的文件**（快照不可变；但 `_extraction_state.md` 是状态档案，必须更新）
- **不抽只出现 1 次的代码**（加入待观察，不抽）
- **不抽 FINAL_AUDIT.md 评为 SUSPICIOUS / FAILED 的实验里的代码**
- **不重读已分析过的旧实验**（除非它的代码文件清单和历史记录不一致，说明新增了文件）
- **Step 3 必须停下等确认**
- **看不懂的代码不抽** — 加入"待观察"或主动列入"已拒绝"

开始吧。先做 Step 0+1+2+3，完成后停下等我。
