# IQmol3
IQmol version 3

> **English:** Simplified Chinese localization of [IQmol3](https://github.com/nutjunkie/IQmol3) — a free, open-source molecular visualization and quantum-chemistry front end. This fork ships a complete `zh_CN` UI translation (2110 strings, 0 unfinished), a 34-page Chinese user manual, and a verified toolchain to re-apply the localization onto clean upstream trees.

> 📌 **本仓库 = IQmol3 官方版 + 简体中文全面本地化**
> 上游原版：[nutjunkie/IQmol3](https://github.com/nutjunkie/IQmol3)
> **当前版本：3.2.4.1**（`CMakeLists.txt` 的 `PROJECT_VERSION` 是唯一权威口径；运行时版本由 CMake 在配置时 `git describe` 生成，见 [`docs/仓库结构.md`](docs/仓库结构.md)）。
> **最新发布：[v3.2.4.1-zh_CN-r4](https://github.com/stone-Glitch/IQmol-for-Chinese/releases/tag/v3.2.4.1-zh_CN-r4)**（2026-12-06，维护增强版：控制通道安全加固 + 迁移体系补齐 + 翻译门禁升级 + `state` 能力探测；**Linux deb / tar.gz + Windows zip + macOS .app**，三平台各附独立校验和）。上一版 [r3](https://github.com/stone-Glitch/IQmol-for-Chinese/releases/tag/v3.2.4.1-zh_CN-r3) 为三平台首次齐备版（2026-11-14）。
>
> **文档导航**
>
> | 你想做什么 | 看这里 |
> |---|---|
> | 编译（Windows / Linux / macOS）、离线包、部署、排错 | [docs/构建与打包/构建与部署指南.md](docs/构建与打包/构建与部署指南.md) |
> | 了解目录结构、代码模块、汉化文件在哪 | [docs/仓库结构.md](docs/仓库结构.md) |
> | 找其它文档（汉化 / 审校 / 验证记录） | [docs/README.md](docs/README.md) |
> | Linux 解压即用分发包 | [docs/构建与打包/Linux分发包.md](docs/构建与打包/Linux分发包.md) |
> | 用外部程序控制 IQmol（本地控制通道 10 命令） | [docs/控制通道/控制通道集成说明.md](docs/控制通道/控制通道集成说明.md) |
> | 查看最新发布说明 / 校验和 | [docs/构建与打包/release_notes.md](docs/构建与打包/release_notes.md) |
> | 子模块下载不动（国内网络） | 本文「子模块离线包」章节 |
> | 学会用这个软件 | [中文用户手册](doc/IQmolUserGuide.pdf)（34 页） |
> | 维护/更新翻译 | 本文「简体中文本地化」章节 + `scripts/update_translations.sh` |
> | 上游发新版了，怎么升级合并（★ 一键迁移） | [docs/汉化工程/上游升级迁移指南.md](docs/汉化工程/上游升级迁移指南.md) |
> | 想彻底降低升级冲突（长期治理方案） | [docs/汉化工程/改动面最小化方案（第三层）.md](docs/汉化工程/改动面最小化方案（第三层）.md) |
> | 翻译包裹怎么在上游升级后一键重建 | [docs/汉化工程/第三层-重放机制说明.md](docs/汉化工程/第三层-重放机制说明.md) |
> | 想参与贡献 / 报告翻译问题 | [CONTRIBUTING.md](CONTRIBUTING.md) |
> | 报告安全漏洞（请勿公开） | [SECURITY.md](SECURITY.md) |
> | 了解版本变更 | [CHANGELOG.md](CHANGELOG.md) |
> | 汉化质量怎么量化评估（TQA 六维指标） | [docs/汉化工程/翻译质量量化评估方案.md](docs/汉化工程/翻译质量量化评估方案.md) |
>
> **上游升级迁移**：本仓库已实现**两条可验证的迁移路线**，实测在干净上游树上
> **迁移覆盖 95 项对象 100% 复现**（69 源码文件 + 22 界面资源 + 4 构建层文件；为迁移脚本覆盖范围，非全仓汉化率或功能完成度）：
>
> ```bash
> # 路线 B（推荐，一条命令）：在干净上游检出上重放全部汉化
> bash scripts/migrate_to_upstream.sh --check --target /path/to/upstream   # 预检
> bash scripts/migrate_to_upstream.sh --apply --target /path/to/upstream   # 执行
>
> # 路线 A：在本仓库内用 git merge 吸收上游更新
> bash scripts/sync_upstream.sh --status   # 看差距
> bash scripts/sync_upstream.sh --merge    # 合并
> ```

---

### 🎬 汉化成果速览

| | |
|---|---|
| **译文** | 2110 条（158 个界面模块，0 未译） |
| **中文手册** | 34 页（PDF，随包提供） |
| **平台** | Windows / Linux（x86_64 已实测；macOS 暂无预编译包） |
| **宣传视频** | 90 秒实机录屏（成片与投稿物料就绪，见 [`docs/推广视频/`](docs/推广视频/README.md)） |

👉 **[打开汉化成果速览网页面板 →](docs/汉化成果速览.html)**（模拟 IQmol 界面，菜单可点开）
👉 **[文字版：汉化展示主页 →](docs/汉化展示主页.md)** ｜ [下载 Releases](https://github.com/stone-Glitch/IQmol-for-Chinese/releases)

> 网页面板里的界面截图与菜单文案，全部取自**编译完成版本的实机运行画面**（`[i18n] Loaded translation: "zh_CN"`），
> 不是静态渲染的 `.ui` 文件，也不是效果图。

---

### 🧭 适用边界（什么场景更适合别的工具）

IQmol 是面向 **Q-Chem** 的图形前端，不是通用分子编辑器。以下场景它有更合适的选择：

| 你的需求 | 更合适的工具 |
|---|---|
| 建好结构交给别的量化程序（Gaussian / ORCA / GAMESS） | [Gabedit](https://gabedit.sourceforge.net/)（覆盖九个量化程序） |
| 以建模 / 力场 / 插件生态为主 | [Avogadro2](https://avogadro.cc/) |
| 大分子 MD 轨迹、生物体系 | [VMD](https://www.ks.uiuc.edu/Research/vmd/) |
| 波函数深度分析（AIM、ELF、NCI 等） | [Multiwfn](http://sobereva.com/multiwfn/) |
| 发表级出图、批量脚本 | [PyMOL](https://pymol.org/)（Python API 与渲染更成熟） |
| 网页嵌入、教学演示 | [Jmol/JSmol](https://jmol.sourceforge.net/) |

一句话类比：Gaussian 用户手里的 GaussView，在 Q-Chem 生态里对应的就是 IQmol。

---

### 📂 仓库布局速览

顶层目录分四类，避免混淆：

| 类别 | 目录 | 用途 |
|---|---|---|
| **软件源码（上游）** | `src/` `modules/`(子模块) `resources/` `share/` `samples/` `cmake/` `installer/` | IQmol 本体与第三方库，来自上游 fork，请勿改名（破坏 `sync_upstream`） |
| **汉化资产** | `translations/`(zh_CN.ts) `dialog_screenshots/`(对话框截图素材) `patches/`(仅供上游迁移) | 中文翻译与迁移补丁 |
| **文档** | `doc/`(上游英文手册 LaTeX/PDF 源) · `docs/`(**本仓库汉化中文文档**，含 `汉化成果速览.html` 网页面板) | ⚠️ 两者只差一个字母：`doc` 是上游英文手册源，`docs` 是我们写的中文文档，别下错 |
| **构建/工程** | `scripts/` `submodules-package/`(CI 离线依赖，须跟踪) `build-video/`(视频工程，已 gitignore) `.github/` | 编译脚本、CI 离线包、推广视频工程 |

> 更细的目录说明见 [docs/仓库结构.md](docs/仓库结构.md)；文档总入口见 [docs/README.md](docs/README.md)。

This is IQmol, a molecular builder and visualization package written by Andrew
Gilbert.  IQmol is able to build molecules, set up and submit input for Q-Chem
calculations, and analyse the output.  Analyses include display of molecular
surfaces (densites, molecular orbitals) and animations of frequencies and 
reaction pathways.  A user guide can be found in the doc directory.

For an up-to-date list of features and pre-compiled binaries, please visit the 
website:  http://iqmol.org

This is a rebase of the original code that migrates to CMake and updates several
of the external libraries, including them as submodules in an attempt to ease the
build process.

The source relies on submodules, so to checkout the code use the recursive flag:

```bash
git clone --recursive https://github.com/nutjunkie/IQmol3.git
```

To compile, make sure that you QT installation can be found by cmake.  This
means that the CMAKE\_PREFIX\_PATH environment variable should include the
directory containing the Qt5Config.cmake file
```bash
export CMAKE_PREFIX_PATH=/directory/containing_Qt5Config.cmake
./configure
cd build
make
```

## 简体中文本地化（Simplified Chinese Localization）

本仓库在原版 IQmol3 基础上完成了面向简体中文用户的全面本地化：

- **界面翻译**：`translations/zh_CN.ts`（2110 条翻译，158 个 context，全部完成，0 未译），
  构建时由 CMake 自动调用 lrelease 生成 `zh_CN.qm` 并随可执行文件输出到
  `translations/` 目录。系统需安装 Qt5 Linguist 工具（lupdate/lrelease，
  如 `qtbase5-dev-tools`、`qttools5-dev-tools`），缺失时构建仍可继续，但界面回退英文。
- **源码国际化**：对约 20 个源文件补充了 `tr()` 包裹与可翻译上下文，使菜单、
  对话框、图层名称等运行期字符串可被翻译体系识别。
- **中文用户手册**：`doc/IQmolUserGuide.tex` 已翻译为中文（34 页，含反应路径、
  制作电影、配置三个补全章节），使用 `xelatex` 编译：
  ```
  ./scripts/build_docs.sh          # 编译 doc/IQmolUserGuide.pdf
  ./scripts/build_docs.sh --clean  # 编译后清理 LaTeX 中间文件
  ```
  手册配图位于 `doc/figures/`，其中对话框截图为中文界面实拍。
- **Linux 分发包**：`scripts/package_linux.sh` 一键收集可执行文件、Qt 运行库与插件、
  OpenBabel 数据与运行期插件、着色器/片段库及精选示例分子（`samples/` 单文件
  ≤ 1 MB，含说明），产出 `dist/IQmol-linux-x86_64.tar.gz`，解压后 `./run.sh` 即用。
  翻译文件同时放置于包根 `translations/` 与 `bin/translations/`（双保险，修复
  旧包"仅从包根启动才加载翻译"的缺陷，详见脚本头注释 reA22A）。
- **翻译维护**：源码变更后运行以下命令更新翻译并生成 qm（脚本会自动修复
  lupdate 因 GLObject.h 解析错误而误标的 vanished 条目）：
  ```
  ./scripts/update_translations.sh          # lupdate + 防退化 + lrelease
  ./scripts/update_translations.sh --sync   # 并同步 qm 到 build 目录
  ```
  > `lupdate` 已加 `-extensions C,ui`：IQmol 源码多为大写 `.C`，默认 `lupdate` 只认
  > 小写 `.c`，不加该参数会导致 292 个 `.C` 源文件的 `tr()` 零提取。
- **翻译质量检查**：提交前可用 `scripts/check_translations.sh` 自动查条目数 / unfinished / 占位符 / 术语一致性（秒级、不需要编译）；发布前用 `scripts/verify_replay.sh` 验证汉化改动能在干净上游树上完整重放，产出 `verify-reports/` 可复查报告（审校步骤见 [翻译审校清单.md](翻译审校清单.md)）。
- **界面语言切换**：偏好设置中可切换「中文 / English / 跟随系统」（默认中文）。
  切回英文便于与上游比对、排查误译；切换为静态生效（重启后应用）。
- **界面截图**：`dialog_screenshots/` 保存了中文界面下各对话框的运行时截图，
  可用于文档配图与翻译效果验证。

## 子模块离线包（国内网络适用）

`modules/` 下的 9 个第三方库是 Git 子模块，上游仓库体积较大，国内网络克隆时常断连、
卡在 6% 或直接 `Failed to connect to github.com:443`。为此本仓库在
**`submodules-package/` 目录**提供了打包好的完整子模块源码（共 49,335 个文件），
版本与 `.gitmodules` 记录的 commit 完全一致，单文件 73 MB，无需合并：

下载这两个文件放到同一目录：

| 文件 | 大小 |
|---|---|
| [`IQmol-submodules.tar.gz`](https://github.com/stone-Glitch/IQmol-for-Chinese/raw/refs/heads/main/submodules-package/IQmol-submodules.tar.gz) | 73 MB |
| [`extract_submodules.bat`](https://github.com/stone-Glitch/IQmol-for-Chinese/raw/refs/heads/main/submodules-package/extract_submodules.bat) | 3.5 KB |

在 **cmd** 里带仓库路径运行（不是 PowerShell）：

```bat
cd /d D:\Downloads
extract_submodules.bat "D:\IQmol"
```

脚本会自动校验大小（`75,759,260` 字节）和 MD5（`9c0ed6e3527cf0dd1c8d5628cc31538f`），
然后解压到仓库根目录。也可以手动：

```bash
tar -xzf IQmol-submodules.tar.gz    # 在仓库根目录执行；MSYS2 终端最稳
```

> 选 tar.gz 而不是 zip：tar.gz 把文件打包成一个流再整体压缩，对 4.9 万个小文件
> 效率高得多——同样内容 tar.gz 只要 73 MB，zip 要 108 MB。

### OpenBabel 额外依赖（必看）

子模块解压后，OpenBabel 在编译期还会联网拉取 3 个依赖（maeparser / coordgenlibs / rapidjson），
国内网络拉不到会直接 `FATAL_ERROR`。本仓库另提供一个预置包（已按 `external/` 布局摆好），
解压到 **`modules/openbabel/`** 即可离线构建：

| 文件 | 大小 |
|---|---|
| `IQmol-openbabel-deps.tar.gz` | 1.2 MB |

```bat
cd /d D:\IQmol\modules\openbabel
tar -xzf D:\Downloads\IQmol-openbabel-deps.tar.gz
```

### OpenBabel 构建补丁（旧版兼容，通常无需）

> **基础包已完整**：当前 `IQmol-submodules.tar.gz` 已含 OpenBabel 全部源码
> （含 `libinchi/`、`test/`、`src/formats/`），下面两个补丁包属于**旧版冗余包，通常无需下载**。
> 仅当你使用旧版基础包、或从 `submodules-package/` 目录单独下载的老包时才需要补打。

历史上 OpenBabel 在 CMake 3.x 下曾因两类问题 configure 失败：

1. **文件缺失**：`src/formats/libinchi/`、`test/` 目录，以及 `src/formats/xml/`、
   `src/formats/json/` 下的部分源文件（报 `not an existing directory` 或
   `No SOURCES given to target: pubchem / xmlformat / ...`）；
2. **目标重名**：OpenBabel 的 `ADD_CUSTOM_TARGET(uninstall)` 与 yaml-cpp 同名目标冲突（CMP0002）。

若确需补打，两个包**都解压到 `modules/openbabel/`**：

| 文件 | 大小 | 说明 |
|---|---|---|
| `IQmol-openbabel-fix.tar.gz` | 32 MB | 补全 `libinchi/`、`test/` + 给 uninstall 加重名保护 |
| `IQmol-openbabel-formats-fix.tar.gz` | 1.3 MB | 补全 `src/formats/` 全部格式源文件（xml / json 等 128 个 `.cpp`） |

```bash
# 注意：这两个包顶层是 modules/openbabel/，必须在【源码根】解压！
cd /d/IQmol/IQmol-src
tar -xzf /d/IQmol/IQmol-openbabel-fix.tar.gz
tar -xzf /d/IQmol/IQmol-openbabel-formats-fix.tar.gz
```

> ⚠️ **务必用 MSYS2 终端（UCRT64 / MINGW64）的 `tar` 解压，不要用 360 压缩 / 7-Zip 图形工具**——
> 后者解 `.tar.gz` 会**静默丢文件**（本项目已连续两轮因此缺文件），且常只解出中间层 `.tar`。
> 若不想补全 `test/` 单测目录，可加 `-DENABLE_TESTS=OFF`，但 `test/` 目录仍需存在。

> ⚠️ **顺序陷阱（仅旧版包适用）**：重新解压旧版完整子模块包会把 `openbabel/CMakeLists.txt`
> 覆盖回**未修版**，uninstall 保护随之丢失、174 行冲突会复现。顺序必须是：
> **先完整包 → 再打上面两个补丁包**。当前基础包已内置修复，无需此步。

基础包（子模块 / OpenBabel deps）解压到位后，推荐用
`scripts/build_windows.sh` 一键构建——默认**增量**：首次 configure + 编译，之后只要 `build/`
目录还在，重跑脚本会跳过 configure 直接续编，不会从头再来。脚本会自动下载 CMake 3.31、补全
缺失的 `modules/CMakeLists.txt`、检查 OpenBabel 依赖。具体命令见 `docs/构建与打包/构建与部署指南.md`。

编译成功后，**运行前还要执行一次部署**（复制 Qt 插件、运行库与资源）：

```bash
cd /d/IQmol/IQmol-src
bash ./scripts/deploy_windows.sh
cd build/bin && ./IQmol.exe
```

> 只编译不部署的话，程序会因缺少 Qt 平台插件或 OpenBabel 数据而无法启动或功能异常。

### 注意事项

- 下载慢时，把链接中的 `https://github.com/` 换成 `https://ghfast.top/https://github.com/` 走国内镜像
  （实测约 1.4 MB/s，支持断点续传）。
- **解压到仓库根目录**，不是 `modules` 里面——压缩包顶层就是 `modules/`。
- **仓库放短路径**（如 `D:\IQmol`），Windows 260 字符路径上限会导致深层目录解压失败。
- 解压后**不要**再运行 `git submodule update --init --recursive`，否则会重新联网克隆覆盖。
- **CMake 必须用 3.x（3.31）**，不要用 4.x（详见 `docs/构建与打包/构建与部署指南.md`）。

完整步骤见仓库 `submodules-package/使用说明.md`。

## 已知问题（源自上游）

> 本节所列问题**源自 IQmol 上游本身**，并非本汉化引入；汉化仅覆盖界面 / 帮助 / Q-Chem 关键词文案。
> 遇到疑似 bug 时，请先对照本节判断是否上游固有。

- **部分运行期字符串仍为英文**：上游源码中未被 `tr()` 包裹的字符串（尤其较新上游版本新增的 UI 文本）无法被翻译体系识别，会保持英文显示。本版已覆盖 `translations/zh_CN.ts` 中 **2110 条**翻译；若发现未译项，多属上游未暴露该字符串，可在本仓库提 Issue 由维护者补充 `tr()` 包裹。
- **OpenBabel 力场插件自注册**：静态构建下若 OpenBabel 的力场 / 格式插件未被整体保留，运行期会报 `Failed to load force field: UFF`。本仓库 `CMakeLists.txt` 已用 `$<LINK_LIBRARY:WHOLE_ARCHIVE,openbabel>` 修复；手工构建或旧包若未启用该修复则可能遇到。
- **帮助文档内嵌截图为英文**：`doc/IQmolUserGuide.*` 中的部分配图为上游英文截图，汉化尚未重渲染（计划见待办：帮助文档截图汉化，下个版本处理）。
- **MinGW-w64 为唯一验证工具链**：Windows 构建仅验证 MinGW-w64（Qt5 + MinGW），MSVC 路径未验证、未支持。
- **Qt 许可（LGPL-3.0-only）**：Windows / Linux 包采用**动态链接并随包附 Qt 运行库**（用户可直接替换包内 Qt DLL/so，已满足 LGPL 重链接要求）；如未来改为静态链接分发，将随包提供目标文件。详见 [`RELINKING-NOTICE.md`](RELINKING-NOTICE.md) 与 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。
- **未提供官方 Release 资产签名**：Windows / Linux 预编译包经 GitHub Releases 分发（附 `SHA256SUMS.txt`），未做 GPG 签名；校验请使用发布说明中的 SHA256。

---

## 项目元数据建议（GitHub 仓库设置）

以下为提升仓库可发现性的建议项，需在本仓库 **GitHub Settings** 中手动配置
（无法仅靠提交文件自动生效）：

- **Topics**：`iqmol`、`chemistry`、`molecular-visualization`、`qt5`、
  `chinese-localization`、`i18n`、`qchem`、`simplified-chinese`
- **Homepage**：`https://www.iqmol.org`（或本仓库文档首页
  `https://stone-glitch.github.io/IQmol-for-Chinese/`，若已开启 GitHub Pages）
- **About 描述**：建议中英双语，例如
  `IQmol3 简体中文本地化 · Simplified Chinese localization of IQmol3 (2110 translated UI strings, 34-page Chinese manual)`
- **向上游反哺**：向 `nutjunkie/IQmol3` 提交 Issue / PR，贡献本仓库发现的 `tr()` 包裹、
  `-extensions C,ui` 踩坑、GLObject.h 导致 lupdate 误标 vanished 等经验——
  这是对本项目最持久的自然引流。

---

> 维护者：@stone-Glitch ｜ 最后整理：2026-10-18
