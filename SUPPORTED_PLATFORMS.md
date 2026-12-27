# SUPPORTED_PLATFORMS — 平台成熟度

> 回应审计报告 §8.3/§16.6.2/§16.8。下表每一项均须写明测试人/日期/版本/环境/结果，**未验证项不得宣称可用**。

## CI 实际覆盖

| 平台 | 工作流 | 状态 |
|---|---|---|
| Linux x86_64 + arm64（Debug/Release + ctest 3 项 + Xvfb 控制通道冒烟） | `.github/workflows/ubuntu-2404.yml` | ✅ 有：2026-12-27 run [#244](https://github.com/stone-Glitch/IQmol-for-Chinese/actions/runs/52033872252) 全绿（`ubuntu-24.04` Release 的 `Test Project` 与「运行期冒烟（Xvfb + 控制通道，失败即阻断）」均 success） |
| Windows UCRT64 x64（构建 + 打包 + 启动冒烟真门禁） | `.github/workflows/windows-mingw.yml` | ✅ 有：2026-12-27 run [#69](https://github.com/stone-Glitch/IQmol-for-Chinese/actions/runs/52033872164) 全绿，新增第 15 步「启动存活 + 日志确认（Session Started / IQmol Version）」通过；ZIP 条目路径规范化自本构建起生效 |
| macOS 15 (arm64) | `.github/workflows/macos.yml` | ✅ **构建 + 打包通过**：2026-11-14 run [#43547123194](https://github.com/stone-Glitch/IQmol-for-Chinese/actions/runs/43547123194)（commit `095a049`）在 `macos-15` 上 16 步全绿，产出 `IQmol.app` 经 `macdeployqt` 捆绑 Qt 框架、`ditto` 打包为 `IQmol-macOS-zh_CN.zip`（r3 Release 资产 35.2 MB / 36.9 MB 十进制，artifact 保留 30 天）。**尚未做真机 GUI 启动验证**，也未签名/公证 |

## 平台成熟度表

| 平台 | 安装方式 | 启动验证 | 打开分子 | 轨道/密度 | 振动/路径 | 导出 | 当前建议 |
|---|---|---|---|---|---|---|---|
| Windows 10 | zip 解压即用 | Wine 9.0 验证通过（非真机） | Wine 验证通过（`Dyson.fchk`） | 未验证 | 未验证 | 未验证 | 实验性（仅 Wine 证据） |
| Windows 11 | zip 解压即用 | Wine 9.0 验证通过（非真机） | Wine 验证通过（`Dyson.fchk`） | 未验证 | 未验证 | 未验证 | 实验性（仅 Wine 证据） |
| Ubuntu 24.04 | 待验证 | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 | 实验性 |
| Debian 12 | 待验证 | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 |
| Fedora | 待验证 | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 |
| macOS 15 (arm64) | 构建产物为 `.app`（zip 分发） | 未验证 | 未验证 | 未验证 | 未验证 | 未验证 | 实验性（仅 CI 构建证据） |

> 说明：CI 仅证明「可构建/可打包」，不等于「真机可稳定启动与完成核心任务」。真机闭环（F-05）尚缺，不应提前宣传跨平台成熟。
>
> 已有运行期证据（非上表口径）：Linux 侧在无显卡/无显示器环境下经 Xvfb + llvmpipe 虚拟显示实跑过 IQmol——GL 上下文、中文翻译加载、分子渲染、录屏均验证通过（见 [`docs/验证记录/2026-10-02-无显卡虚拟窗口运行与录屏验证.md`](docs/验证记录/2026-10-02-无显卡虚拟窗口运行与录屏验证.md)）；2026-12-27 又将控制通道 25/25 冒烟与 3 项 ctest 真实测试接入 Ubuntu CI 门禁（本地与 run #244 均通过）。Windows 侧 CI 完成全量构建 + 打包五道自检（产物 54.9 MB，run #6，2026-10-18），且 r4 分发包已于 2026-12-27 在 Wine 9.0 + Xvfb（Mesa llvmpipe）下完成运行期验证：启动、中文界面、`Dyson.fchk` 加载与 3D 渲染通过（见 [`docs/验证记录/2026-12-27-Windows-r4-Wine运行期验证.md`](docs/验证记录/2026-12-27-Windows-r4-Wine运行期验证.md)）。Wine 不是物理真机，Windows 行仍标「实验性」；上表「未验证」指**物理真机**口径，两者不矛盾。
