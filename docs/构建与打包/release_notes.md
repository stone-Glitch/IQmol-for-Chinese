# IQmol 中文版 3.2.4.1 — 控制通道完整版（三平台分发）

基于上游 IQmol 3.2.3 的简体中文本地化版本。本版在既有全界面汉化基础上，
补齐了 **三平台分发包** 与 **本地控制通道**：外部程序（例如化学可视化插件）
无需模拟鼠标，即可查询状态、加载分子、播放动画、切换帧、生成表面并抓取快照。

从 `v3.2.4.1-zh_CN-r3` 起，Linux / Windows / macOS 三个平台首次同时提供可分发包，
每个平台各有独立的校验和文件（`SHA256SUMS-linux.txt` / `-windows.txt` / `-macos.txt`）。

## 本版变化

### r4 维护增强（2026-12-06）

`v3.2.4.1-zh_CN-r4` 在 r3 基础上交付 18 个提交，软件版本仍为 3.2.4.1
（上游 IQmol3 基线 `af7ff60` 未变），不新增汉化词条，聚焦底层与工程：

- **安全**：控制通道发现文件改用 `QTemporaryFile`（随机名 + 0600 + 原子 rename），
  堵住符号链接劫持与 token 短暂全局可读；
- **功能**：`state.scene` 新增 `orbitals` / `grids` 计数，批量客户端可先探测
  orbital / 电子密度面的生成条件（详见「已知限制」）；
- **迁移**：补齐控制通道的补丁覆盖（③.6）+ 生成器 + selfcheck 109 项，
  `upstream` remote 纠正为 `nutjunkie/IQmol3`；
- **门禁**：翻译检查误报从 21 降到 0，接入 CI 硬门禁；冒烟断言 31→32；
- **验证**：本地编译全绿、端到端冒烟 32/32、翻译 2110/2110。

### 控制通道：13 个命令全部接通

通道是本机 Unix domain socket（Windows 为命名管道），每进程随机 token 写入
0600 发现文件，命令走白名单；token 错误的连接直接断开、不回任何内容。

| 类别 | 命令 | 说明 |
|---|---|---|
| 基础 | `ping` / `state` | 状态、版本、场景分子数/表面数/轨迹数/动画状态 |
| 加载 | `load` | 等 `fileOpened` 信号或 20 秒超时后再回复 |
| 清场 | `clear` | 移除场景内全部分子与表面，批量加载前清场 |
| 快照 | `snapshot` | 离屏渲染 PNG，写入受限目录，路径逃逸无效 |
| 动画 | `play` / `pause` / `stop` | 驱动 Frequencies / GeometryList 层 |
| 帧 | `frame` | 只读查询各轨迹帧数，或按 `track` 切帧 |
| 表面 | `surface` / `listSurfaces` | 生成 vdW / 原分子 / SID 伪密度面并列出中文名 |
| 渲染 | `render` / `movie` | 离屏渲染多帧 PNG 序列、合成 mp4 动画 |

协议细节与真实接口适配说明见仓库 `docs/控制通道/控制通道集成说明.md`。

### 版本与打包

- 版本号由 CMake 在配置时用 `git describe` 生成，「关于」对话框、日志、
  控制通道三处一致，不再依赖停滞的 `src/version.h` 快照；
- deb 补装 `man iqmol`；FHS 布局 `/usr/bin/iqmol`、`/usr/lib/iqmol/`、
  `/usr/share/iqmol/`；
- 包内含应用与 Qt 两套中文翻译，随包运行库自收集，不依赖系统 Qt；
- 冒烟脚本 `scripts/iqmol_control_smoke.py` 共 32 项断言。

## 下载

| 文件 | 说明 |
|---|---|
| `iqmol_3.2.4.1_amd64.deb` | Debian / Ubuntu x86_64 安装包，`sudo apt install ./...` |
| `IQmol-linux-x86_64.tar.gz` | Linux 解压即用：`tar xzf ... && ./IQmol-linux-x86_64/run.sh` |
| `IQmol-win64-3.2.4.1-zh_CN.zip` | Windows x64 解压即用（无需安装） |
| `IQmol-macOS-zh_CN.zip` | macOS 15 (arm64) `.app`，解压后拖入「应用程序」 |
| `SHA256SUMS-linux.txt` | Linux deb / tar.gz 两个包的校验和 |
| `SHA256SUMS-windows.txt` | Windows zip 的校验和 |
| `SHA256SUMS-macos.txt` | macOS zip 的校验和 |

> 三个工作流各写各的校验和文件，避免同名附件互相覆盖。
> `v3.2.4.1-zh_CN-r2` 及更早版本只有一个 `SHA256SUMS.txt`，且被后完成的
> Windows 工作流覆盖，Linux 校验和丢失。该问题在 `r3` 已实测修复：
> 三份校验和全部随附件发布，且与 GitHub 记录的资产摘要逐一核对一致。

校验：

```bash
# Linux
sha256sum -c SHA256SUMS-linux.txt
# Windows（Git Bash / WSL）
sha256sum -c SHA256SUMS-windows.txt
# macOS
shasum -a 256 -c SHA256SUMS-macos.txt
```

## 已知限制

- `surface` 只支持三种无需外部格点数据的伪密度面；轨道 / 电子密度面需要
  先加载计算结果（`.fchk` / `.out`）或 cube 数据，目前返回 `BAD_ARGS`。
  批量客户端可先读 `state.scene.orbitals` / `state.scene.grids` 计数判断
  是否已具备生成条件（0 表示当前场景无轨道 / 格点数据），避免盲目请求；
- `load` 默认仍为追加语义；批量场景请用 `clear` 或给 `load` 传
  `"replace": true`（两者都走 GUI 同一条 `RemoveMolecule` 命令）；
- 离屏（offscreen）环境下 3D 视图无法创建 GL 上下文，`snapshot` 需要真实或
  虚拟显示；软件渲染（llvmpipe）下偶见一次性几何伪影；
- 控制通道运行时行为仅在 Linux x86_64 实测；Windows x64 与 macOS 15 (arm64)
  的构建与打包链路均已打通并随 r3 分发（macOS 见
  [run #43547123194](https://github.com/stone-Glitch/IQmol-for-Chinese/actions/runs/43547123194)，
  `macos-15` / arm64，16 步全绿，r3 资产 35.2 MB），但**尚未做物理真机 GUI 启动验证**，
  也未做 Apple 签名与公证；r4 Windows 分发包已于 2026-12-27 在 Wine 9.0 + Xvfb 下
  完成运行期验证（启动、中文界面、`Dyson.fchk` 加载与渲染通过，非真机，
  见 `docs/验证记录/2026-12-27-Windows-r4-Wine运行期验证.md`）；
- Q-Chem 是独立第三方组件，其部分对话框仍为英文，不在本仓库汉化范围。

## 验证摘要

Ubuntu + Xvfb 下对 deb 安装后的版本实测：界面中文完整；冒烟脚本从最初 22 项
逐步扩展，当前 **32/32 通过**，覆盖 `clear` 清场、`load --replace` 幂等、
`render` 三帧 PNG 序列、`movie` 合成 mp4、`state` 能力探测及各类参数校验。
此前还验证了 `frame` 切帧前后两次快照 MD5 不同、`surface vdw` 生成后表面数
1→2、`play`/`pause`/`stop` 计时器 true/false/false、双开不抢占存活实例的
控制通道、`man iqmol` 命中、卸载无残留。

许可证 GPL-3.0，与上游一致。
