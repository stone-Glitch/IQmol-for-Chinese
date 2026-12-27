# Windows r4 分发包 Wine 运行期验证（2026-12-27）

> 目的：补齐 `SUPPORTED_PLATFORMS.md` 中 Windows 包「仅构建/打包证据、无运行期证据」的缺口。
> 被测对象：GitHub Release `v3.2.4.1-zh_CN-r4` 资产 `IQmol-win64-3.2.4.1-zh_CN.zip`
> （57,610,914 B，SHA256 `b13de692f514615bbc5d1a200427e1baffbb798bd0c4043f73bb1fb6120b0cfc`，
> 与 Release 摘要及 `SHA256SUMS-windows.txt` 一致）。

## 一、环境

| 项 | 值 |
|---|---|
| 宿主 | Ubuntu 24.04 x86_64（无显卡沙箱） |
| 兼容层 | Wine 9.0（Ubuntu `9.0~repack-4build3`），既有 prefix `/root/.wine` |
| 显示 | Xvfb `:98 -screen 0 1400x900x24` |
| 图形栈 | Mesa 25.2.8 + llvmpipe（OpenGL 4.5 Compatibility，GLSL 4.50） |
| 环境变量 | `LIBGL_ALWAYS_SOFTWARE=1`、`WINEDEBUG=-all`、`WINEDLLOVERRIDES=mscoree,mshtml=` |
| 解压方式 | Python `zipfile`（原因见第五节：zip 条目为反斜杠路径） |

## 二、验证步骤与原始证据

### 2.1 启动与中文界面

```bash
cd /tmp/win64verify/IQmol/bin
wine IQmol.exe
```

`~/.iqmol.log`（Wine 用户目录 `drive_c/users/root/.iqmol.log`）实测输出：

```
INFO  2026-12-27T08:46:12.264 ---------- Session Started ----------
INFO  2026-12-27T08:46:12.265 IQmol Version:  v3.2.4.1-zh_CN-r4 (package 3.2.4.1 )
INFO  2026-12-27T08:46:12.265 Tag:            v3.2.4.1-zh_CN-r4-dirty
INFO  2026-12-27T08:46:12.268 Setting BABEL_LIBDIR =  "Z:/tmp/win64verify/IQmol/lib/openbabel"
INFO  2026-12-27T08:46:12.268 Setting BABEL_DATADIR =  "Z:/tmp/win64verify/IQmol/share/openbabel"
INFO  2026-12-27T08:46:14.638 OpenGL version  "4.5 (Compatibility Profile) Mesa 25.2.8-0ubuntu0.24.04.4"
INFO  2026-12-27T08:46:14.638 Renderer  "llvmpipe (LLVM 20.1.2, 256 bits)"
DEBUG 2026-12-27T08:46:14.643 Shader compilation successful: "Cel"
DEBUG 2026-12-27T08:46:14.643 Shader compilation successful: "Gooch"
DEBUG 2026-12-27T08:46:14.643 Shader compilation successful: "Gouraud"
DEBUG 2026-12-27T08:46:14.643 Shader compilation successful: "Phong"
DEBUG 2026-12-27T08:46:14.643 Shader compilation successful: "Plastic"
INFO  2026-12-27T08:46:14.657 OpenGL framebuffers are active
```

界面截图（`证据-Wine-r4-启动.png`）：菜单栏「文件 编辑 显示 构建 计算 帮助」、
面板「模型视图」（全局 / 未命名）、「历史记录」、底部「欢迎使用 IQmol」全部为中文。

### 2.2 加载 `.fchk` 样本

```bash
wine IQmol.exe 'Z:\root\IQmol-for-Chinese\samples\Dyson.fchk'
```

日志实测：

```
INFO  2026-12-27T08:46:36.938 Parsing file:  "Z:\\root\\IQmol-for-Chinese\\samples\\Dyson.fchk"
WARN  2026-12-27T08:46:36.961 Element ( 1 , 1 ) = 1.00007 deviation exceeds threshold 1e-08
INFO  2026-12-27T08:46:36.961 File parsed successfully:  "Z:\\root\\IQmol-for-Chinese\\samples\\Dyson.fchk"
INFO  2026-12-27T08:46:36.961 File parsed in 0.022 s
INFO  2026-12-27T08:46:37.135 Adding  "Dyson" IQmol::Layer::Molecule(...)
```

界面截图（`证据-Wine-r4-Dyson.png`）：模型视图出现 `Dyson` 条目、历史记录显示「新建分子」、
3D 视图正常渲染分子，无报错对话框。

## 三、结论

| 检查项 | 结果 | 证据 |
|---|---|---|
| 分发包解压后自包含启动（DLL / Qt 插件 / 资源） | ✅ 通过 | 启动日志 + 进程存活 25s+ |
| 中文界面（主菜单 / 模型视图 / 历史记录 / 状态栏） | ✅ 通过 | 两张截图 |
| OpenGL 渲染管线初始化（着色器编译） | ✅ 通过 | 日志 5 个 shader 成功 |
| 打开 `.fchk` 分子文件并渲染 | ✅ 通过 | 日志 "File parsed successfully" + 截图 |
| 主窗口启动无崩溃、无错误弹窗 | ✅ 通过 | 截图无模态错误框 |

## 四、仍未覆盖

- **物理 Windows 10/11 真机**：本验证为 Wine 9.0 兼容层，不等于真机验证；`SUPPORTED_PLATFORMS.md`
  仍保持「实验性」口径，须真机复测后方可升级。
- **控制通道在 Windows 命名管道（`\\.\pipe\iqmol-ctrl`）**：本次未验证。
- Q-Chem 作业提交、轨道/密度面生成、振动动画、导出等完整任务链未逐项验证。
- 包未做代码签名。

## 五、附带发现与修复

1. **ZIP 条目使用反斜杠路径分隔符**（已修）：`package_windows.sh` 用 PowerShell
   `Compress-Archive` 生成 zip，条目名形如 `IQmol\bin\IQmol.exe`（935 个文件 / 939 条目）。
   Linux/macOS 的 `unzip` 会报 `appears to use backslashes as path separators` 并把所有文件平铺；
   7z 在 Linux 上也按字面反斜杠解成单层文件名。已在 `package_windows.sh` 增加「用 Python 标准库
   把条目名重写为正斜杠 + 自检条目不含反斜杠」步骤（下个版本起生效）。
2. **`platforms/` 仅含 `qwindows.dll`**：未随带 `qoffscreen.dll` / `qminimal.dll`，因此 CI 冒烟
   使用默认平台启动，不能加 `-platform offscreen`。
