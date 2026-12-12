> 🏠 [项目首页](../../README.md) › [文档中心](../../docs/README.md)

---

# 汉化工具脚本集（`scripts/i18n/`）

本目录存放 IQmol 中文本地化过程中使用的**辅助工具脚本**。它们不是构建必需的
组件，而是用于加速 `tr()` 改造、译文填充、手册生成与翻译校验的一次性/可复用工具。

> 项目规范：所有产出应使用结构化 Markdown，并清晰包含原文、译文、修改理由、责任人。
> 这些脚本正是为把上述人工流程半自动化而编写。

---

## 工具清单

### 翻译包裹重放（第三层方案 A 项，推荐）

| 脚本 | 语言 | 用途 | 关键说明 |
|---|---|---|---|
| `extract_tr_rules.py` | Python | 从 `git diff <base>..HEAD` **反向提取** `tr()` 包裹规则 | 产出内容驱动规则表；`--verify` 校验覆盖率（当前 250 条 / 36 文件 / 100%） |
| `replay_tr.py` | Python | 按规则表**幂等重放**翻译包裹 | 支持 `tr()` / `QCoreApplication::translate()` 三种形态；默认 dry-run，`--apply` 才落盘 |
| `wrap_tr.rules` | TSV | 规则表本体（自动生成，勿手改） | 格式 `<路径>\t<字面量>\t<形态>\t<出现次数>` |

> 上游升级后，用这两个脚本一键重建 29+ 个文件的翻译包裹，不必人工逐行核对。
> 详见 [`docs/第三层-重放机制说明.md`](../../docs/汉化工程/第三层-重放机制说明.md)。

### 其他翻译工具

| 脚本 | 语言 | 用途 | 关键说明 |
|---|---|---|---|
| `wrap_tr.py` | Python | **【已弃用】** 行号驱动的 `MainWindow.C` `tr()` 包裹 | 行号随上游改动即失效，已由 `replay_tr.py` 取代，仅作归档 |
| `translate_iqmol.py` | Python | 全量 UI 字符串中译（V2） | 匹配优先级：已知译文 > 短语 > 单词组合 > 排除/保留；特殊处理全大写缩写、HTML 富文本、元素/同位素/溶剂名；未命中转 `unfinished` 供人工复核 |
| `fill_translations.py` | Python | 按 `source` 原文匹配填充 `zh_CN.ts` 译文 | 与 `translate_iqmol.py` 互补，用于把已审定译文落盘到 `.ts` |
| `build_manual.py` | Python | 由 `.tex` 生成自包含中文用户手册 HTML | 图片以 base64 内嵌，单文件可直接分发 |
| `verify_qm.cpp` | C++/Qt | 验证 `zh_CN.qm` 能否被 `QTranslator` 正确加载 | 复现应用加载逻辑（非 zh 区域强制 zh_CN），输出加载结果 |
| `verify_ext.cpp` | C++/Qt | 全量核对译文 | 读取 `zh_CN.ts` 真实 `(context, source)`，用 `.qm` 加载后逐条比对译文 |
| `known_translations.json` | JSON | `translate_iqmol.py` 使用的已知译文词典 | 术语统一的核心数据源，新增译法优先在此登记 |

---

## 重要：硬编码路径需调整

为便于在本环境直接运行，下列脚本内写死了绝对路径（基于本机检出位置）：

| 脚本 | 硬编码路径示例 | 需改为 |
|---|---|---|
| `wrap_tr.py` | `/workspace/IQmol3/src/Main/MainWindow.C` | 你的 `MainWindow.C` 实际路径 |
| `translate_iqmol.py` | `/workspace/IQmol3/translations/zh_CN_full.ts`、`/workspace/IQmol3/translations/zh_CN_new.ts`、`/workspace/scripts/known_translations.json` | 对应 `.ts` 与词典路径 |
| `fill_translations.py` | `/workspace/IQmol3/translations/zh_CN.ts` | 目标 `.ts` 路径 |
| `build_manual.py` | ✅ 已改为开箱即用：基于脚本自身位置推导仓库根（`doc/` 源、`docs/IQmol用户手册.html` 输出） | 无需修改；可用环境变量覆盖（见下） |

> **建议**：其余脚本（`wrap_tr.py` / `translate_iqmol.py` / `fill_translations.py`）运行前用编辑器把顶部的 `FILE` / `TS` 常量改为你的检出路径。
>
> `build_manual.py` 支持以下环境变量覆盖默认路径：
>
> | 变量 | 默认 | 说明 |
> |---|---|---|
> | `IQMOL_REPO_ROOT` | 脚本上溯两级（仓库根） | 仓库根目录 |
> | `IQMOL_DOC_DIR` | `$IQMOL_REPO_ROOT/doc` | 手册源码与图片目录 |
> | `IQMOL_MANUAL_OUT` | `$IQMOL_REPO_ROOT/docs/IQmol用户手册.html` | 输出 HTML 路径 |

---

## 典型用法

### 1. 校验已生成的翻译（无需重新编译源码）

```bash
# 编译校验程序（需 Qt5 开发包）
g++ verify_qm.cpp  -o verify_qm  $(pkg-config --cflags --libs Qt5Widgets)
g++ verify_ext.cpp -o verify_ext $(pkg-config --cflags --libs Qt5Widgets)

# 验证 qm 可被加载
./verify_qm  /path/to/build/bin/translations

# 逐条核对译文（对照 zh_CN.ts）
./verify_ext /path/to/build/bin/translations /path/to/IQmol3/translations/zh_CN.ts
```

### 2. 重新生成自包含中文手册

```bash
python3 build_manual.py     # 读取 doc/ 下的中文译文与 doc/figures/ 截图，输出自包含中文手册 HTML
# 自定义输出位置：IQMOL_MANUAL_OUT=/path/to/手册.html python3 build_manual.py
```

### 3. 重新跑全量翻译（仅在更新源串后）

```bash
python3 translate_iqmol.py  # 产出 zh_CN_new.ts
python3 fill_translations.py
```

### 4. 上游升级后重建翻译包裹

```bash
# 从当前成果重新提取规则表（吸收后续新增的包裹）
python3 extract_tr_rules.py --base af7ff60 --verify

# 合并上游后，先 dry-run 审阅，再落盘
python3 replay_tr.py
python3 replay_tr.py --apply
```

---

## 责任人

| 工具 | 责任人 |
|---|---|
| 全部脚本 | WorkBuddy（汉化工程） |

> 译法争议时，先更新 `known_translations.json` 并同步 `doc/汉化对照表/` 中的对照表，
> 再重跑脚本，确保术语全局一致。

---

> 维护者：@stone-Glitch ｜ 最后整理：2026-10-01
