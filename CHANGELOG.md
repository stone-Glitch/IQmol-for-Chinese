> 🏠 [项目首页](README.md)

---

# 变更日志

本项目所有值得记录的变更都会写入本文件，格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循[语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### 发布：v3.2.4.1-zh_CN-r4 — 安全加固 + 迁移体系 + 门禁升级（2026-12-06）

在 r3 之后 17 个提交的基础上发布 `v3.2.4.1-zh_CN-r4`。本版为**维护增强版**，
软件版本仍为 3.2.4.1（上游 IQmol3 基线 `af7ff60` 未变），不新增汉化词条，
重点是底层安全、可持续迁移与质量门禁：

- **底层安全加固**：控制通道发现文件发布改用 `QTemporaryFile`（随机名 + 创建即
  0600 + 同目录原子 rename），堵住「预置 `.tmp` 符号链接劫持」与「token 写入瞬间
  默认 0644 全局可读」两个隐患；发布失败分支全部 `stop()` 回滚。
- **热路径性能**：`allowedCommands()` 改函数内静态常量；`state` 不再为取表面数而
  构造完整 JSON。
- **功能补齐**：`state.scene` 新增 `orbitals` / `grids` 计数，批量客户端可先判断
  当前场景是否具备生成 orbital / 电子密度面的条件，避免盲目请求得到静默空结果。
- **迁移体系**：补齐控制通道此前的覆盖缺口——新增 ③.6 控制通道补丁（6 文件）+
  一键生成器 + selfcheck 清单（95→109 项），修正 `sync_upstream.sh` 上游默认值
  （`origin`→`upstream`）。
- **上游口径纠正**：`upstream` remote 从 2022 年停更的旧仓库 `nutjunkie/IQmol`
  修正为真正的基线来源 `nutjunkie/IQmol3`，deb 版权 Source 同步。
- **质量门禁**：修正 `check_translations.sh` 的尖括号 / UI 短词误报（21→0），
  接入 `i18n-tqa.yml` 硬门禁（`set -o pipefail`）；翻译 2110 条 / 0 unfinished
  未变，端到端冒烟 25/25。

发布资产清单与校验和口径见 [`release_notes.md`](docs/构建与打包/release_notes.md)。

### 发布：v3.2.4.1-zh_CN-r3 — 三平台首次齐备（2026-11-14）

在 r2 之后 20 个提交的基础上发布 `v3.2.4.1-zh_CN-r3`，GitHub 标记为 Latest：

- **三平台首次同时提供可分发包**：Linux deb / tar.gz（40.6 / 53.5 MB）、
  Windows zip（55.3 MB）、macOS `.app` zip（35.2 MB），资产合计 184.6 MB；
- **分平台校验和实测生效**：`SHA256SUMS-linux.txt` / `-windows.txt` / `-macos.txt`
  三份全部随附件发布，且与 GitHub 记录的资产摘要逐一核对一致——彻底解决 r2 及更早
  版本「同名 `SHA256SUMS.txt` 被 Windows 覆盖、Linux 校验和丢失」的缺陷；
- 三条 tag 工作流（release / windows-mingw / macos）一次全绿，无重试；
- 仓库内 `docs/构建与打包/SHA256SUMS.txt` 更新为四资产汇总副本，摘要直接从
  Release API 取，非手工抄录；根 README / 文档索引 / 仓库结构 / Wiki 口径同步到 r3。

发布资产清单与校验和口径见 [`release_notes.md`](docs/构建与打包/release_notes.md)。

### CI：macOS 构建打通（2026-11-14）

三平台证据补齐的最后一块：`.github/workflows/macos.yml` 从「草案」走到「16 步全绿」，
[run #43547123194](https://github.com/stone-Glitch/IQmol-for-Chinese/actions/runs/43547123194)
（commit `095a049`，`macos-15` / arm64，8m 6s）产出 `IQmol.app` → `macdeployqt` 捆绑 Qt 框架
→ `IQmol-macOS-zh_CN.zip`（34.9 MB）。12 轮排障的关键根因：

- **runner 退役**：`macos-14` 托管镜像 2026-11-02 停供，pinned job 在调度阶段被拒 → 改 `macos-15`；
- **CMake 4 不兼容**：内嵌 OpenBabel 3.1.1 写死 `cmake_policy(SET CMP0042 OLD)`（CMake 4 已移除）
  且 `uninstall` target 与 yaml-cpp 撞名 → 固定 CMake 3.31.6 + 复用 `scripts/openbabel_CMakeLists.txt` 补丁；
- **libc++ 严格执行 C++17**：`std::binary_function`（3 处）与 `bind1st/bind2nd/binder1st`（12 处）
  在 libstdc++ 下只是 deprecated、在 libc++ 下直接报错，这正是「Windows/Linux 能过、只有 macOS 失败」的
  根本原因 → 全部替换为语义等价的 C++11 lambda；
- **`conio.h`**：`HAVE_CONIO_H` 此前在 `else()` 分支（含 APPLE）无条件置 1 → 改为仅 `WIN32`；
- **`_gfortran_*`**：`${FORTRAN_LIBRARIES}` 属于早已废弃的 `FindFortranLibs` 模块、本项目从未 `include`，
  故恒为空（Linux 上侥幸由 CMake language-runtime 机制另补了 `-lgfortran`）→ 改用
  `CMAKE_Fortran_IMPLICIT_LINK_LIBRARIES` 定位 libgfortran；
- **`CairoPainter::*`**：静态构建分支忽略 `formats.cmake` 的 `_additional_sources`，
  `cairopainter.cpp` 从未编入；macOS 只因镜像预装 cairo 才暴露 → `-DCMAKE_DISABLE_FIND_PACKAGE_Cairo=TRUE`，与 Linux/Windows 对齐；
- **`_libiconv*`**：`modules/openbabel/include/iconv.h` 是 GNU 版，未定义 `LIBICONV_PLUG` 时把符号
  重命名为 `libiconv_*`，而 Darwin 只导出 `iconv_*` → APPLE 分支 `add_compile_definitions(LIBICONV_PLUG)` + 补链。

配套改动：`macos.yml` 补 `SHA256SUMS-macos.txt`（与 Linux/Windows 分平台命名对齐，避免同名覆盖），
`paths-ignore` 对齐 `windows-mingw.yml`；文档口径同步（`SUPPORTED_PLATFORMS.md`、`docs/构建与打包/README.md`、
`docs/仓库结构.md`、`release_notes.md`、Wiki `Build.md`），新增
[`docs/验证记录/2026-11-14-macOS构建打通.md`](docs/验证记录/2026-11-14-macOS构建打通.md) 归档全过程。

**仍未覆盖**：Apple 签名与公证（需证书）、真机 GUI 启动验证，故 macOS 成熟度仍记「实验性」。

### 参考文档改进（2026-10-24）

基于 IQmol 汉化交付包（2026-10-22）的参考文档体系，对仓库贡献/翻译参考做整体升级（先交叉核对、后挑拣并入，避免死链与重复 CI）：

- **CONTRIBUTING 整体替换**：采用交付包版（252 行，覆盖四层工作树判定流程、翻译规范、CI 说明、Release 流程、上手建议），并订正两处与仓库现状不符的描述——§6 原称「当前仓库 CI 是失败状态，先建立 `check-translations.yml` 稳定门禁」**与事实相反**（仓库已有 `i18n-tqa.yml` 翻译门禁且在工作），已改为如实描述 `i18n-tqa.yml`（阻断门禁）+ `verify-replay.yml`（发布门）；同时订正 FAQ 相对路径
- **新增术语参考**：根目录新增 `术语表.md`（9 节，含消歧注释规范与标点排版）、`翻译审校清单.md`（6 步人工审校 + 常见错误速记），CONTRIBUTING 已引用
- **补缺失脚本**：新增 `scripts/check_translations.sh`、`scripts/verify_replay.sh`（README / CONTRIBUTING 长期引用但仓库一直缺失，现已补齐），并在 `docs/验证记录/` 补 `verify_replay-示例输出.md`
- **补 FAQ**：根目录新增 `FAQ与故障速查.md`（README 顶部引用，症状→原因→解法直连）
- **`.github` 模板升级与合并**：ISSUE 模板采用交付包版 `bug_report.yml`（问题类型下拉 + 环境 + 自查清单）、`translation.yml`（替换旧 `translation_issue.yml`，统一命名避免双翻译模板）、新增 `feature_request.yml`；保留 `build_issue.yml`；PR 模板采用交付包版（分层勾选 + 验证矩阵 + 自查）；`config.yml` 合并两份链接集（保留安全漏洞私密上报、文档中心，补入「上游功能缺陷→nutjunkie/IQmol3」「Q-Chem 论坛」重定向）
- **仅新增 `verify-replay.yml` workflow**：交付包另含 `check-translations.yml`，但与现有 `i18n-tqa.yml` 功能重复，故**不新增**，改以 `check_translations.sh` 作为本地等价工具接入
- **README 增量**：吸收交付包「适用边界」对照表（什么场景更适合别的工具），并在「翻译维护」处补 `check_translations.sh` / `verify_replay.sh` 指针；翻译条目数维持实测 2110（交付包 README 的 2112 为过时数字，以仓库实测为准）
- 复验：两脚本 `bash -n` 通过；6 个 `.github` YAML 全部解析通过；CONTRIBUTING / FAQ / 术语表 / 审校清单相对链接在本仓根目录自洽

### 仓库整理（2026-10-18 第二轮）

- **删除整合漏网文件**：`docs/验证记录/2026-09-24-Linux分发包中文翻译加载失败定位.md`——2026-09-25「16 篇压成 3 篇」整合时的幸存遗漏。删除前将合并版遗漏的「防回退」章节（`check_translation_deploy.py` 只读校验、11/11 CI 卡点）补入 `翻译与仓库核查.md` §3.6，信息零丢失后移除原件；相关 3 处活引用（tooltip 说明、量化评估方案、重放机制说明）改指合并文档
- **验证记录索引补录**：`改动面基线.md`（`change_surface.sh` 生成物）此前被 3 个现行文档引用却未入索引——补录并标注「生成物，升级后重跑脚本即更新，勿手改」
- **失效引用修正 3 处**：`.gitignore` 中 `windows-msvc.yml 第 111–138 行`（工作流早已改名）改为按步骤名引用 `windows-mingw.yml`「解包子模块源码」——行号会漂移，步骤名不会；`第三层-重放机制说明.md` 的基线链接标签（文字指向不存在的文件名）改为双入口（09-18 历史基线 §五 + 当前生成基线）
- **脚本卫生**：`scripts/video/compose_main.sh`、`prepare_assets.sh` 补可执行位——同目录 12 个视频脚本均为 755，仅两个主管线脚本例外
- **`.git` 对象库截断损伤修复**：清除沙箱初始化中断残留的 4 团 `tmp_pack` 垃圾（约 273MB，其中一团 252MB 为失败 gc 的半成品）；从一个截断包中打救 763 个唯一可达对象（全部校验可读后入库，再删旧包）。全量诊断继而实证：对象库源自一次被网络中断的克隆（pack 尾部截断），409 个提交中 339 个缺失根树、合计 **341 个对象缺失**（334 棵树 + 7 个 blob/子树），且损伤**不限于不可达历史**——浅边界提交 `7eb98b5` 自身的快照就缺 7 个子对象，`git blame` / `git log -p` / `git gc` 均直接报错（HEAD 快照完好，故日常提交推送无感；早前「341 个缺失对象均为不可达悬空、可达历史完好」的判断系漏检子对象，已作废）。修复路径：撤下 3 个版本 tag 并过期 reflog（防止把破损提交广告为 haves）→ 以 graft 将浅边界置于完好/破损交界 → 全快照遍历定位到唯一不完整的可见提交后，将 graft 上移一位使其退出 haves 闭包（否则远端会以本地缺失对象作 delta 基，fetch 必现 `unresolved deltas`）→ 小步长 `fetch --deepen` 分块补全（自适应步长 15–55、SSH keepalive、单步 40 分钟上限、失败原子重试；重区为打包产物多个旧版本大包，单步峰值 85MB/34 分钟）。修复后：409 个提交全部可见、341 个缺失对象全部到位、`git fsck --full` 零输出、对象库重整为单包 425MB（7267 对象，0 松散 0 悬空）、3 个 tag 自然对齐远程权威版本
- 复验：数字门禁 exit=0；相对链接 464 处扫描，本仓文档 0 死链（10 处全在上游 `modules/hdf5/` 子模块自带文档）

### 文档整理（2026-10-18 全库一致性扫描）

- **数字漂移修复 2 处**：`推广视频制作计划.md`（`context = 156`→158）与 `B站投稿单.md`（`# → 156`→158）。两处均为门禁盲区——原匹配模式只认「数字在后」（`156 条翻译`），漏掉「词在数字前」（`context = 156`）与代码块箭头式期望输出（`# → 156`）两种写法
- **数字门禁加固**：`verify_doc_numbers.py` 补齐五类紧邻用法（数字在后 / 词在前含等号冒号 / 三数连写 / 等号+括号 / 箭头期望输出），回溯叙述行仍只提示不判失败；负向注入测试通过（重新注入两种 stale 写法均被抓获）
- **索引同步**：`推广视频/README.md` 补录孤儿文件 `B站投稿单.md`；`审校与排查/README.md` 外部评审节补列 02/03 号回应并将进度快照更新为「已整改 10 / 未整改 2」（P0-1、P3-12）；`工程待办与现状登记.md` 纳管节同步 3 份归档、P2-10 行更新为已整改、2.1 节补 Windows CI 全绿实证；`验证记录/README.md` 补 2026-10-17 行并将名不副实的「三篇合并记录」节标题改为「诊断与核查记录」；`docs/README.md` 三条行文刷新（工程待办去已清零的「71 处」、验证记录去过时「新增」框定、推广视频补投稿单/外播文案包）
- **口径修正**：根 README 速览表平台行去掉 macOS（与「汉化成果速览」html「仅实测 Windows x64 与 Linux x86_64」对齐，遵守外播红线）；宣传视频行移除无法核验的「已发布 B 站」表述；Release 分发口径由「git LFS/Commit 形式」改为「GitHub Releases 分发（附 SHA256SUMS）」；`界面英文残留清单.md` 状态行更新（G 组已定案、H 组已实质完成、P2-10 已清零）；`汉化工程/README.md`「四组」→「三组」（专项审查节已并入）；`整改对照表.md` 第七节结论标注为 2026-10-11 时点口径并补 2026-10-18 现状，消除与总览表的内部矛盾
- 全仓相对链接复扫：**234 处 0 死链**；各目录索引页脚日期批量更新

### 文档清理

- **移除 7 篇已完结的一次性过程文档**（结论均已由在役文档接管）：`P6-审校工单.md`（`semantic_audit.py` 的生成物，审校已结论、记录表为收敛视图；改入 `.gitignore` 防重跑污染）、`未汉化字符串排查报告.md` 与 `工程审查核查报告-实证版.md`（由外部评审整改对照表 + P2-10 清单接管）、`文档整理报告.md`、`审查技术订正说明.md`、`菜单中文化穷举审查.md`、`发布与上传.md`（沙箱受限网络场景已过时）
- 同步更新 4 个索引与 `仓库结构.md`；`check_wiki_sync.sh` 移除已删文档的映射；`界面英文残留清单.md` 内对已删文档的引用改为本地结论记载。全仓相对链接复扫：**0 死链**（仅剩上游 vendored hdf5 文档自带的 7 处，非本仓内容）
- P2-10 清单（`源码侧未tr字符串清单.md`）补登 `汉化工程` 索引——此前漏登记

### 推广物料与门禁

- **主视觉去敏感化**：`docs/assets/ui/view3d_viagra_demo.png`（西地那非分子）→ `view3d_porphyrin.png`（卟啉分子，离屏渲染 1620×910），同步更新展示主页、成果速览 HTML、素材清单等 4 处引用；录屏文档标注 viagra 素材禁作公开主视觉
- **数字核验门禁升级并接入 CI**：`verify_doc_numbers.py` 扫描范围从推广视频扩展到 README、汉化展示主页等全部公开面（11 个文档）；纳入新陈旧值（2126/156）；回溯叙述（"原写…修正为…"）不再误报；清除死代码。i18n-tqa.yml 新增「宣传数字核验门禁」step——README 与文案数字再打架，CI 直接红
- **新增外播文案包**（`docs/推广视频/外播文案包-2026-10-18.md`）：对外口径卡（2110 条 / 158 context / 34 页 / v3.2.4.1-zh_CN，唯一事实源）+ B 站置顶评论 + 3 秒口播（3 变体）+ 知乎文章大纲 + 教师傻瓜包 + 发布检查单；附外部依赖登记（Pages/Gitee/网盘待授权）
- `docs/.nojekyll` 就位（GitHub Pages 开启 toggle 后即可用）；视频简介过时版本号 3.2.3 → 3.2.4.1

### 工程与发布

- **Windows CI 三连败根因修复**（run #3/#4/#5）：`check_submodules_drift.sh` 在 Windows runner 上从未通过——连续误报「modules/hdf5 版本漂移」而 Linux 全绿。根因双重叠加：① Windows 原生 Python（hostedtoolcache）stdout 文本模式把 `\n` 写成 `\r\n`，清单侧每个 sha 带尾随 `\r`，与 gitlink 侧永远失配（错误消息里的 `\r` 还会让 CI 注释渲染到该处截断，只剩半句）；② `en_US.UTF-8` locale 下 `sort` 把 `modules/hdf5` 排到 HighFive 之前，第一个被比对的条目随环境变化。修复：固定 `LC_ALL=C`、gitlink/清单双侧剥 `\r`、Python 改走 `sys.stdout.buffer` 写字节、漂移详情先于 `fail()` 打印（原 `fail()` 内 `exit 1` 使详情 echo 成为死代码）。已做三重回归：CRLF 模拟环境下旧脚本复现失败 / 新脚本通过、篡改清单仍能抓出、还原后归绿
- **build_windows.sh**：CMake 3.31.6 官方发布包 SHA256 钉入脚本（`d163cd3a…4f836`，与 Kitware 官方 `cmake-3.31.6-SHA-256.txt` 核对）——strict 完整性校验此前在 CI 上因未设 `CMAKE_ZIP_SHA256` 环境变量而空转，遇 MSYS2 CMake 4.x 触发自动下载时会误报「下载被劫持」；期望值优先级：环境变量 > 内置表 > 空（拒绝，失败关闭）。`lookup_sha256` 增加 CRLF 防护
- **版本口径统一为 `3.2.4.1-zh_CN`**：`CMakeLists.txt` 定为 3.2.4.1；发布脚本 `publish_release.sh` 改为从 CMakeLists 动态派生版本与资产名（消除 `v3.2.3` 硬编码，以及"两个 Release 同文件名不同哈希"的治理问题）；同名资产改为拒绝静默覆盖
- **供应链 P0 止血**：`build_windows.sh` 的 SHA256 校验改为失败关闭（CMake 压缩包、子模块离线包强制校验，缺失即拒绝）；新增 `dependencies.lock`（9 子模块 gitlink commit + 许可证清单）；`LICENSE` 补 `SPDX-License-Identifier: GPL-3.0-or-later`
- **治理文件**：新增 `GOVERNANCE.md` / `RELEASING.md` / `SUPPORTED_PLATFORMS.md` / `THIRD_PARTY_ASSETS.md`；`.gitignore` 补 `.token`（发布凭证勿提交）
- **源码侧漏翻清零**：P2-10 将 49 处未 `tr()` 的界面字符串全部包裹，新增 61 条译文并剔除陈旧/错 context 条目；源码侧 `tr` 覆盖门禁收紧为硬上限 0（此前负向有效于 `--baseline 48`）

### CI 构建触发优化（2026-10-18）

- **两个构建工作流加 `paths-ignore`（`**.md` / `docs/**`）**：此前纯文档推送会白烧 Ubuntu 4 个矩阵 job 与 Windows 约 20 分钟全量构建；`windows-mingw.yml` 的 `concurrency: cancel-in-progress: true` 还会使连续推送互相取消（run #7–#10 连续 cancelled 的 churn）。源码 / 脚本 / CI 配置 / 译文改动仍照常触发。实证矩阵（2026-10-18）：纯文档提交 3ab5431（仅 `CHANGELOG.md`）在两个工作流均被过滤、无 run；工作流配置提交 f55de11 / de54391 与脚本提交 f530b97 均正常触发——Windows #13 全绿 20m19s 并产出 54.9 MB 分发包（`IQmol-windows-x64-zh_CN`），Ubuntu #182/#183/#184 全绿（约 6 分钟/次）。Windows #12 于构建中被 #13 按 concurrency 设计取消，属预期的在跑构建让位、非失败
- **tag 发布语义说明**（已写入 `windows-mingw.yml` 注释）：`paths-ignore` 对 tag 推送同样生效；正常发版 tag 前必有代码改动不会被误跳过，唯一漏网场景「对旧 commit 重打 tag 且累计 diff 仅文档」用 workflow_dispatch 手动补跑
- **修复 wiki 同步钩子的 `set -u` 空数组 bug**（`scripts/check_wiki_sync.sh`）：空判写作 `"${#page_files[@]}" -eq 0` 在 bash 5.1 下触发 `unbound variable` 并使 `[` 命令中止、if 误入 else 打印无内容提醒框（每次无 Wiki 映射改动的提交都刷一条错误）；改用 nounset 安全写法 `${page_files[@]+x}`。双分支回归：无映射改动静默退出 / 有映射改动正确列项。钩子以软链方式安装（`.git/hooks/pre-commit -> ../../scripts/check_wiki_sync.sh`），源脚本修改即生效

### 文档

- 整理仓库文档一致性：修复指向已删除 `submodules-package` 分支的死链（统一改为 `main` 分支）
- 统一翻译条数口径为 **2110 条 / 158 context**（P2-10 清零后；此前 README 记 2035、部分文档记 2111，再早 2112 → 2125 → 2126）
- 消解 OpenBabel 补丁包定性冲突（标注为「旧版冗余包」）
- `docs/仓库结构.md` 补列根目录分发包、许可证清单、SBOM、审校数据等顶层条目
- 新增供应链/安全/可复现性审计的本地核验回应（`docs/审校与排查/外部评审/03-供应链安全审计-本地核验回应-2026-10-18.md`）

### 新增

- 治理文件：Issue 模板（Bug / 翻译 / 构建）、PR 模板、`SECURITY.md`、`CONTRIBUTING.md`、`CHANGELOG.md`

---

## [3.2.4.1-zh_CN] - 2026-10-03

> 相对 `3.2.3-zh_CN` 的累积更新（含 `v3.2.4-zh_CN` 与 `v3.2.4.1-zh_CN` 两个 tag；其中 `v3.2.4-zh_CN` 仅打标签、未发 Release，实际最新发布为 `v3.2.4.1-zh_CN`）。

### 修复

- **F1 缺陷修复**：修正历史记录面板 / 撤销栈中 9 处未翻译的操作命令名（硬编码英文 → 中文）（`9b66b37`）
- **Windows 构建/打包链路打通**：补装 `qt5-translations`、修正 MSYS2 包名、去掉 `setup-msys2` 的 `update:true`、根因修复符号链接、解包子模块加 7z 回退（`dce7b42` 起系列修复）
- **TQA 翻译质量门禁**：修复 F1 引入的门禁红灯与 ARM runner 的 Setup Fortran 失败（`33c03b0`）
- **Release 自动化**：声明 `contents: write` 修复 Release 上传 403，封面数字改为脚本化实测（`63f018a`）

### 文档与工程

- 上游迁移链路补齐三类缺口，selfcheck 基线 69→95（`1c03107`）
- 增量构建指纹漏报修复、跨链接器兼容性加固（`92a97da`）
- 多卡片界面逐卡片截图、全套界面无头重渲染（`5888c06`、`7eb98b5`）
- 仓库结构整理：移除误提交发行包、分散目录归位（`493e1c7` 等）
- 推广视频全流程产出、44 篇文档全面整理

### 说明

- 翻译口径维持 **2125 条 / 155 context / 0 unfinished**（本批未改动翻译条目总量）
- 已知问题（帮助文档部分英文截图、运行期未 `tr()` 字符串）仍见 [README](README.md#已知问题源自上游)

---

## [3.2.3-zh_CN] - 2026-09-26

首个面向简体中文用户的预编译发布版本，基于上游 [nutjunkie/IQmol3](https://github.com/nutjunkie/IQmol3) v3.2.3（commit `94356ab`）。

### 新增

- **界面全量汉化**：`translations/zh_CN.ts` 共 **2112 条**翻译、153 个 context，`0 unfinished`；构建时由 CMake 自动调用 `lrelease` 生成 `zh_CN.qm`
- **Windows 预编译分发包**：`IQmol-win64-3.2.3-zh_CN.zip`（含 `IQmol.exe`、`README_zh_CN.txt`、Qt 运行库与 900+ 依赖 DLL）—— 经 **GitHub Release** 分发，不入仓库
- **子模块离线包**：`submodules-package/` 提供完整第三方库源码打包（49,335 个文件），供国内网络跳过联网克隆
- **中文界面截图集**：`dialog_screenshots/`（顶层核心对话框 + `all/` 全量 81 个 `.ui` + `cards/` 多卡片界面）
- **翻译审校数据**：`docs/审校与排查/`（P6 审校工单 CSV 与结果 JSON）与 `docs/汉化工程/`（术语词典、质量评估方案等）
- **构建与打包文档**：`docs/构建与打包/`（三平台编译、Linux 分发包、发布与上传、零补丁打包）
- **第三方许可证清单**：`THIRD_PARTY_LICENSES.md`
- **软件物料清单**：`sbom.json`（CycloneDX 格式）
- **CI 工作流**：`.github/workflows/`（Ubuntu 24.04 构建、Windows MinGW 构建、i18n 质量检查）

### 说明

- 汉化仅覆盖界面 / 帮助 / Q-Chem 关键词文案；上游计算功能、SSH 实现、文件解析未做改动
- 已知问题（源自上游）见 [README](README.md#已知问题源自上游)

---

> 维护者：@stone-Glitch ｜ 最后整理：2026-10-01
