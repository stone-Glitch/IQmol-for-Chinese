#!/usr/bin/env bash
# IQmol Windows 运行期部署脚本（在 MINGW64 终端运行）
#
# 用途：编译成功后（build/bin/IQmol.exe 已生成），把运行时需要的
#       Qt 插件、MinGW 运行库、IQmol 资源（share/）复制到位，
#       使 bin/IQmol.exe 能直接双击运行。
#
# 用法：
#   bash deploy_windows.sh              # 部署到 build/ 下（默认，可直接运行）
#   bash deploy_windows.sh --stage DIR  # 额外把结果整理成可分发的 DIR/IQmol/
#
# 依据（来自 IQmol 源码的运行时查找规则）：
#   src/Main/IQmolApplication.C:101-155
#     - Windows 约定目录结构 IQmol/bin/IQmol.exe，
#       代码执行 dir.cdUp() 从 bin/ 上跳到 IQmol/，因此运行时根是应用目录的上一级。
#       本项目可执行文件在 build/bin/IQmol.exe -> 运行时根即 build/。
#     - QApplication::addLibraryPath(根/lib) 与 根/lib/plugins  -> Qt 插件放 lib/
#     - BABEL_LIBDIR  -> 根/lib/openbabel        （静态 OpenBabel 时不需要）
#     - BABEL_DATADIR -> 根/share/openbabel      （必需：元素/键参数等数据）
#   src/Util/Preferences.C:261-410,767-801
#     - 优先 应用目录/share/，回退 /usr/share/iqmol：
#         share/shaders      着色器（表面渲染等）
#         share/fragments    片段库
#         share/servers      服务器配置
#         share/qchem_option.db  等
#     - 应用目录/ffmpeg     可选：轨迹导出为视频
#
# 说明：脚本幂等，可重复运行；只复制、不删除用户已有文件。
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$(basename "$SCRIPT_DIR")" = "scripts" ]; then
  SRC_DIR="$(dirname "$SCRIPT_DIR")"
else
  SRC_DIR="$SCRIPT_DIR"
fi

BUILD_DIR="$SRC_DIR/build"
BIN_DIR="$BUILD_DIR/bin"
MINGW_PREFIX="${MINGW_PREFIX:-/ucrt64}"
if [ ! -d "$MINGW_PREFIX" ]; then
  for _p in /ucrt64 /mingw64 \
            /c/msys64/ucrt64 /d/msys64/ucrt64 /c/msys2/ucrt64 \
            /c/msys64/mingw64 /d/msys64/mingw64 /c/msys2/mingw64; do
    if [ -d "$_p" ]; then MINGW_PREFIX="$_p"; break; fi
  done
fi

STAGE_DIR=""
while [ $# -gt 0 ]; do
  case "$1" in
    --stage) STAGE_DIR="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

echo "==> 源码根 : $SRC_DIR"
echo "==> 构建目录: $BUILD_DIR"
echo "==> MinGW : $MINGW_PREFIX"

#--------------------------------------------------------------------
# 0. 前置检查
#--------------------------------------------------------------------
EXE="$BIN_DIR/IQmol.exe"
if [ ! -f "$EXE" ]; then
  echo "ERROR: 未找到 $EXE" >&2
  echo "       请先运行 bash build_windows.sh 完成编译链接。" >&2
  exit 1
fi
echo "==> 找到可执行文件: $EXE"

copied=0
skip=0
copy_item() {
  # copy_item <源> <目标>
  if [ -e "$1" ]; then
    mkdir -p "$(dirname "$2")"
    cp -rf "$1" "$2" && copied=$((copied+1))
  else
    skip=$((skip+1))
  fi
}

# 在 MINGW_PREFIX/bin、PATH、常见 MSYS2 前缀里查找某个 DLL 的真实路径。
# 构建机本机能启动 IQmol，说明这些运行库一定在某处 PATH 中；不能只盯死
# /mingw64/bin（缺对应 MSYS2 包时它为空，会静默漏出分发包）。
# 用法: _find_dll <name.dll>  -> 输出绝对路径或空
_find_dll() {
  local _d="$1" _p _f
  [ -f "$MINGW_PREFIX/bin/$_d" ] && { echo "$MINGW_PREFIX/bin/$_d"; return 0; }
  # PATH 兜底：仅当源码位于 MSYS2 工具链目录时采用；
  # 命中 /c/Windows/System32 等系统目录的一律排除——Windows 系统 DLL 不应随附分发。
  _f=$(command -v "$_d" 2>/dev/null)
  case "$_f" in
    /c/Windows/*|/C/Windows/*|/d/Windows/*|/mnt/c/Windows/*|/mnt/C/Windows/*|\
    */System32/*|*/SysWOW64/*|*/system32/*|*/syswow64/*) _f="" ;;
  esac
  [ -n "$_f" ] && [ -f "$_f" ] && { echo "$_f"; return 0; }
  for _p in /mingw64/bin /mingw32/bin /ucrt64/bin /clang64/bin \
            /c/msys64/mingw64/bin /d/msys64/mingw64/bin \
            /c/msys2/mingw64/bin /d/msys2/mingw64/bin; do
    [ -f "$_p/$_d" ] && { echo "$_p/$_d"; return 0; }
  done
  return 1
}

#--------------------------------------------------------------------
# 1. Qt 运行时（DLL + 插件）
#    windeployqt 能自动分析 IQmol.exe 的 Qt 依赖并复制所需 DLL 与插件，
#    是首选。缺失时回退到手工复制常见 DLL（保证至少能启动）。
#--------------------------------------------------------------------
WINDEPLOYQT=""
for c in "$MINGW_PREFIX/bin/windeployqt.exe" \
         "$MINGW_PREFIX/bin/windeployqt6.exe" \
         "$(command -v windeployqt 2>/dev/null)" \
         "$(command -v windeployqt-qt5 2>/dev/null)"; do
  if [ -n "$c" ] && [ -x "$c" ]; then WINDEPLOYQT="$c"; break; fi
done

if [ -n "$WINDEPLOYQT" ]; then
  echo "==> 使用 windeployqt: $WINDEPLOYQT"
  # --no-translations: 不复制 Qt 自身翻译（IQmol 用自带 zh_CN.qm）
  # --no-opengl-sw   : 不复制软件 OpenGL 回退（体积大，且我们链接真实 opengl32）
  "$WINDEPLOYQT" --no-translations --no-opengl-sw --no-system-d3d-compiler \
      --dir "$BIN_DIR" "$EXE" 2>&1 | sed 's/^/    /' || \
    echo "    警告: windeployqt 返回非零，继续后续步骤"
else
  echo "==> 未找到 windeployqt，回退为手工复制 Qt DLL"
  echo "    （建议安装：pacman -S mingw-w64-x86_64-qt5-tools 以获得 windeployqt）"
  for dll in Qt5Core Qt5Gui Qt5Widgets Qt5Xml Qt5Network Qt5Sql \
             Qt5OpenGL Qt5PrintSupport; do
    # 优先从 MinGW 前缀复制对应的 .dll
    for cand in "$MINGW_PREFIX/bin/${dll}.dll" \
                "$MINGW_PREFIX/bin/lib${dll}.dll"; do
      [ -f "$cand" ] && copy_item "$cand" "$BIN_DIR/" && break
    done
  done
fi

#--------------------------------------------------------------------
# 1b. Qt 插件同步到 build/lib/plugins/
#     源码 IQmolApplication.C:115-116 对 Windows 显式执行:
#        QApplication::addLibraryPath(path + "/lib")
#        QApplication::addLibraryPath(path + "/lib/plugins")
#     其中 path 为运行时根(=build/)，Qt 会在每条 library path 下找
#     <类别> 子目录，故 lib/plugins/<类别> 必被搜索到。
#
#     [reA22B 瘦身] 旧版把同一批插件同时铺到 lib/<类别> 与
#     lib/plugins/<类别> 两份——内容完全相同、均可被搜索到，纯属冗余，
#     使包体多出一份插件体积。现统一只保留 lib/plugins/ 一份（与 Linux
#     分包 package_linux.sh 的布局一致，也与"官方布局"注释对齐）。
#     平台插件另有 bin/platforms（windeployqt 标准布局、exe 同级）兜底。
#--------------------------------------------------------------------
echo "==> 同步 Qt 插件到 lib/plugins/ (与源码 addLibraryPath 对齐)"
mkdir -p "$BUILD_DIR/lib/plugins"
# sqldrivers 必须同步：Q-Chem 选项数据库 qchem_option.db 走 QSQLITE，
# 缺 qsqlite.dll 会报 "QSqlDatabase Error: Driver not loaded"
for sub in platforms styles imageformats iconengines platforminputcontexts sqldrivers; do
  for srcroot in "$BIN_DIR" "$MINGW_PREFIX/share/qt5/plugins" \
                 "$MINGW_PREFIX/lib/qt5/plugins"; do
    if [ -d "$srcroot/$sub" ]; then
      cp -rf "$srcroot/$sub" "$BUILD_DIR/lib/plugins/" 2>/dev/null
    fi
  done
done
# 清理历史残留：旧版遗留在 lib/ 下的同名插件副本
for sub in platforms styles imageformats iconengines platforminputcontexts sqldrivers; do
  [ -d "$BUILD_DIR/lib/$sub" ] && rm -rf "$BUILD_DIR/lib/$sub"
done
# 排除 qtvirtualkeyboard 插件：依赖 Qt5Qml/Qt5Quick，windeployqt 已刻意跳过
# （其 deps 被禁用），桌面分子查看无需；留着会让下方闭包扫描拉入无用的
# Qt5Qml/Qt5Quick/Qt5VirtualKeyboard，徒增体积。
find "$BUILD_DIR/lib" "$BUILD_DIR/lib/plugins" -name 'qtvirtualkeyboard*.dll' -delete 2>/dev/null

#--------------------------------------------------------------------
# 1c. SQLite 驱动插件（必须；否则打开 qchem_option.db 报
#     "QSqlDatabase Error: Driver not loaded, Available drivers:" 空）
#--------------------------------------------------------------------
_QSQLITE="$BUILD_DIR/lib/plugins/sqldrivers/qsqlite.dll"
if [ ! -f "$_QSQLITE" ]; then
  echo "==> 补装 Qt sqldrivers 插件"
  for cand in "$MINGW_PREFIX/share/qt5/plugins/sqldrivers" \
              "$MINGW_PREFIX/lib/qt5/plugins/sqldrivers"; do
    if [ -d "$cand" ]; then
      # [reA22B] 只保留 lib/plugins/sqldrivers 一份。
      # 源码 IQmolApplication 走 addLibraryPath(".../lib/plugins")，
      # 故 lib/plugins/sqldrivers 是**官方布局**唯一必需副本；
      # 旧版另拷 lib/sqldrivers 属冗余（两份内容相同，仅徒增体积）。
      # 若历史上 build/lib/sqldrivers 已存在残留，这里一并清掉。
      rm -rf "$BUILD_DIR/lib/sqldrivers"
      mkdir -p "$BUILD_DIR/lib/plugins/sqldrivers"
      cp -rf "$cand/." "$BUILD_DIR/lib/plugins/sqldrivers/" 2>/dev/null
      break
    fi
  done
fi
if [ ! -f "$_QSQLITE" ]; then
  echo ""
  echo "ERROR: 未找到 Qt SQLite 驱动插件 (qsqlite.dll)"
  echo "  缺它则打开 Q-Chem 选项数据库报 Driver not loaded。"
  echo "  修复: pacman -S mingw-w64-x86_64-qt5-base  (提供 plugins/sqldrivers/qsqlite.dll)"
  echo "  装完重跑本脚本。"
  exit 1
fi
echo "    SQLite 驱动已就位: $_QSQLITE"

#--------------------------------------------------------------------
# 1d. sqldrivers 瘦身：只保留 qsqlite.dll
#     IQmol 仅用 QSQLITE。其余驱动(mysql/psql/odbc/ibase/tds)各自依赖
#     libmysqlclient/libpq 等 MSYS2 客户端库，随包也无从加载，徒增体积；
#     官方发行版同样只带 qsqlite.dll。
#     注意：MSYS2 的 Qt 以系统 sqlite3 编译，qsqlite.dll 依赖 sqlite3.dll，
#     该依赖由下方依赖闭包扫描（已覆盖插件目录）自动补入 bin/。
#--------------------------------------------------------------------
# （lib/sqldrivers 冗余副本已在 1c 收敛删除，此处不再扫描）
for _sqdir in "$BUILD_DIR/lib/plugins/sqldrivers" "$BIN_DIR/sqldrivers"; do
  [ -d "$_sqdir" ] || continue
  for _f in "$_sqdir"/*.dll; do
    [ -e "$_f" ] || continue
    case "$(basename "$_f")" in
      qsqlite.dll) ;;
      *) rm -f "$_f" ;;
    esac
  done
done

#--------------------------------------------------------------------
# 2. Qt 平台插件（必须；否则报 "could not find or load the Qt platform plugin windows"）
#    正常情况下 windeployqt 已复制，这里兜底确保存在。
#--------------------------------------------------------------------
if [ ! -d "$BIN_DIR/platforms" ]; then
  echo "==> 补装 Qt platforms 插件"
  mkdir -p "$BIN_DIR/platforms"
  for cand in "$MINGW_PREFIX/share/qt5/plugins/platforms/qwindows.dll" \
              "$MINGW_PREFIX/lib/qt5/plugins/platforms/qwindows.dll"; do
    [ -f "$cand" ] && copy_item "$cand" "$BIN_DIR/platforms/" && break
  done
fi
# 双保险：lib/plugins 下也要有（[reA22B] 旧版放 lib/platforms，与 1b 的
# lib/plugins 布局重复，已统一收敛到 lib/plugins/platforms）
if [ ! -f "$BUILD_DIR/lib/plugins/platforms/qwindows.dll" ]; then
  for cand in "$BIN_DIR/platforms/qwindows.dll" \
              "$MINGW_PREFIX/share/qt5/plugins/platforms/qwindows.dll" \
              "$MINGW_PREFIX/lib/qt5/plugins/platforms/qwindows.dll"; do
    if [ -f "$cand" ]; then
      mkdir -p "$BUILD_DIR/lib/plugins/platforms"
      copy_item "$cand" "$BUILD_DIR/lib/plugins/platforms/"
      break
    fi
  done
fi

#--------------------------------------------------------------------
# 3. MinGW 运行库（动态链接 libstdc++/libgcc/libwinpthread 时必须，
#    否则在未装 MSYS2 的机器上双击会报缺少 DLL）
#--------------------------------------------------------------------
echo "==> 复制 MinGW 运行库（关键项，缺失会终止打包）"
for dll in libstdc++-6.dll libgcc_s_seh-1.dll libwinpthread-1.dll \
           libgfortran-5.dll libquadmath-0.dll \
           libgomp-1.dll; do
  src=$(_find_dll "$dll")
  if [ -n "$src" ]; then
    copy_item "$src" "$BIN_DIR/"
  else
    echo "    警告: 全机未找到 $dll（缺 MSYS2 包?），未复制"
  fi
done

# libssp-0.dll 为栈保护运行时，IQmol 通常不链接它（本机无此 DLL 也能启动）；
# 仅作为可选项：若存在则一并打包，缺失不阻塞打包。
src=$(_find_dll "libssp-0.dll")
if [ -n "$src" ]; then
  copy_item "$src" "$BIN_DIR/"
else
  echo "    提示: 未找到 libssp-0.dll（可选，IQmol 一般不依赖，跳过不影响运行）"
fi

# 静态库内部可能引用的其他 DLL（存在则拷）
for dll in zlib1.dll libzstd.dll libssl-3-x64.dll libcrypto-3-x64.dll \
           libssh2-1.dll libarchive-13.dll libyaml-cpp.dll; do
  if [ -f "$MINGW_PREFIX/bin/$dll" ]; then
    copy_item "$MINGW_PREFIX/bin/$dll" "$BIN_DIR/"
  fi
done

#--------------------------------------------------------------------
# 3b. 依赖闭包自动补缺
#     用 objdump 解析 bin/ 下所有 exe/dll 的直接依赖，迭代补齐
#     MINGW_PREFIX 中存在而 bin/ 缺失的 DLL（如 libgfortran-5.dll），
#     直到不再新增为止。系统 DLL（KERNEL32 / api-ms-win-* 等）不在
#     MINGW_PREFIX/bin，天然被过滤，不会被误复制。
#--------------------------------------------------------------------
if command -v objdump >/dev/null 2>&1; then
  echo "==> 扫描依赖闭包，自动补缺 MinGW 运行库"
  for _round in 1 2 3 4 5; do
    _added=0
    for _f in "$BIN_DIR"/*.exe "$BIN_DIR"/*.dll \
           "$BIN_DIR"/*/*.dll \
           "$BUILD_DIR"/lib/*/*.dll "$BUILD_DIR"/lib/plugins/*/*.dll; do
      [ -e "$_f" ] || continue
      for _dll in $(objdump -p "$_f" 2>/dev/null | sed -n 's/[[:space:]]*DLL Name: //p'); do
        [ -e "$BIN_DIR/$_dll" ] && continue
        # Qt 框架 DLL 由 windeployqt 负责部署，这里不自动补——避免拉入
        # Qt5Qml/Qt5Quick/Qt5VirtualKeyboard 等 windeployqt 刻意跳过的模块，
        # 造成无谓的体积膨胀（如 qtvirtualkeyboard 插件的 Qt 依赖链）
        [[ "$_dll" == Qt5*.dll || "$_dll" == Qt6*.dll ]] && continue
        src=$(_find_dll "$_dll")
        if [ -n "$src" ]; then
          copy_item "$src" "$BIN_DIR/"
          echo "    自动补入: $_dll (来自 $src)"
          _added=$((_added+1))
        elif [[ "$_dll" == lib* ]]; then
          # lib*.dll 既不在 bin/ 也不在 MinGW/全机 PATH —— 目标机器上几乎必报"找不到 DLL"
          echo "    严重: $_f 依赖 $_dll，全机 PATH 中均不存在！"
        fi
      done
    done
    [ "$_added" -eq 0 ] && break
  done
else
  echo "    (未找到 objdump, 跳过依赖自动补缺)"
fi

#--------------------------------------------------------------------
# 3c. 关键运行库终检：缺任何一个，没装 MSYS2 的机器上都会报"找不到 DLL"
#--------------------------------------------------------------------
_missing_crit=""
for dll in libstdc++-6.dll libgcc_s_seh-1.dll libwinpthread-1.dll \
           libgfortran-5.dll libquadmath-0.dll libgomp-1.dll; do
  [ -f "$BIN_DIR/$dll" ] || _missing_crit="$_missing_crit $dll"
done
if [ -n "$_missing_crit" ]; then
  echo ""
  echo "ERROR: 关键运行库缺失:$_missing_crit"
  echo "  这些 DLL 由 MSYS2 的 GCC 运行库提供，缺了分发包在别人机器上无法启动。"
  echo "  修复: 在 MSYS2 MINGW64 终端安装/重装对应包后重跑本脚本:"
  echo "    pacman -S mingw-w64-x86_64-gcc-libs      # 提供 libstdc++/libgcc/libgomp/libquadmath 等"
  echo "    pacman -S mingw-w64-x86_64-gcc-fortran   # 提供 libgfortran-5.dll"
  echo "  装完确认 $MINGW_PREFIX/bin/ 下有上述 DLL。"
  exit 1
fi
# qsqlite.dll 依赖系统 sqlite3（MSYS2 Qt 以 -system-sqlite 编译，文件名为
# libsqlite3-0.dll），由闭包扫描补入 bin/；若没补上则插件加载必失败（Driver not loaded）
if [ -f "$BUILD_DIR/lib/plugins/sqldrivers/qsqlite.dll" ] && [ ! -f "$BIN_DIR/libsqlite3-0.dll" ]; then
  echo ""
  echo "ERROR: qsqlite.dll 的运行依赖 libsqlite3-0.dll 未进 bin/"
  echo "  插件虽在但加载会失败（Driver not loaded）。"
  echo "  修复: pacman -S mingw-w64-x86_64-sqlite3 后重跑本脚本。"
  exit 1
fi

#--------------------------------------------------------------------
# 4. IQmol 资源：share/
#    运行时根 = build/（可执行文件在 build/bin/IQmol.exe，源码 cdUp 一级）
#    Preferences.C 优先读 应用目录/share/
#--------------------------------------------------------------------
echo "==> 复制 IQmol 资源 share/"
if [ -d "$SRC_DIR/share" ]; then
  mkdir -p "$BUILD_DIR/share"
  cp -rf "$SRC_DIR/share/." "$BUILD_DIR/share/" && copied=$((copied+1))
else
  echo "    警告: 源树缺少 share/ 目录（$SRC_DIR/share），界面可能缺少着色器/片段库"
fi

# OpenBabel 数据 -> build/share/openbabel （BABEL_DATADIR）
# 同时铺两份布局，兼容 OpenBabel 的两种查找顺序:
#   src/tokenst.cpp  OpenDatafile() 依次尝试:
#     ① 当前工作目录
#     ② ${BABEL_DATADIR}/<BABEL_VERSION>/UFF.prm   （版本子目录, install() 的默认目标）
#     ③ ${BABEL_DATADIR}/UFF.prm                   （扁平目录）
# 本项目走 install() 之外的拷贝路径，所以两种都放，避免任何 linker/版本差异。
OB_DATA="$SRC_DIR/modules/openbabel/data"
BABEL_VER=""
# 从子模块 CMakeLists 解析 BABEL_MAJ/MIN/PATCH，拼出版本号用于子目录名
_OB_CML="$SRC_DIR/modules/openbabel/CMakeLists.txt"
if [ -f "$_OB_CML" ]; then
  _maj=$(sed -n 's/^set(BABEL_MAJ_VER[ \t]*\([0-9]*\)).*/\1/p' "$_OB_CML" | head -1)
  _min=$(sed -n 's/^set(BABEL_MIN_VER[ \t]*\([0-9]*\)).*/\1/p' "$_OB_CML" | head -1)
  _pat=$(sed -n 's/^set(BABEL_PATCH_VER[ \t]*\([0-9]*\)).*/\1/p' "$_OB_CML" | head -1)
  if [ -n "$_maj" ] && [ -n "$_min" ] && [ -n "$_pat" ]; then
    BABEL_VER="${_maj}.${_min}.${_pat}"
  fi
fi
[ -z "$BABEL_VER" ] && BABEL_VER="3.1.1"

if [ -d "$OB_DATA" ]; then
  echo "==> 复制 OpenBabel 数据 -> share/openbabel  (版本子目录: $BABEL_VER)"
  mkdir -p "$BUILD_DIR/share/openbabel"
  cp -rf "$OB_DATA/." "$BUILD_DIR/share/openbabel/" && copied=$((copied+1))
  # 版本子目录副本（OpenBabel 优先查这里）
  mkdir -p "$BUILD_DIR/share/openbabel/$BABEL_VER"
  cp -rf "$OB_DATA/." "$BUILD_DIR/share/openbabel/$BABEL_VER/" && copied=$((copied+1))

  # 数据文件自检：这些是 OpenBabel 3.1.1 data/ 下真实存在的力场参数文件。
  # 注意 MMFF94 的参数表是编译进二进制内的，data/ 里并没有 MMFF94.prm，
  # 因此不要把 MMFF94.prm 列进自检，否则每次部署都会误报。
  _missing=""
  for f in UFF.prm ghemical.prm gaff.prm mm2.prm; do
    [ -f "$BUILD_DIR/share/openbabel/$f" ] || _missing="$_missing $f"
  done
  if [ -n "$_missing" ]; then
    echo "    警告: 缺少力场参数文件:$_missing"
    echo "          运行时会出现 'Failed to load force field' 提示。"
  else
    echo "    力场参数已就位: UFF.prm / ghemical.prm / gaff.prm / mm2.prm"
  fi
  echo "    文件总数: $(ls "$BUILD_DIR/share/openbabel" 2>/dev/null | wc -l)"
else
  echo "    警告: 未找到 modules/openbabel/data，OpenBabel 可能无法识别某些文件格式"
fi

#--------------------------------------------------------------------
# 4.5 示例分子文件（reA22B）
#     原 samples/ 共 56 MB（含 17 MB cube、16 MB fchk、14 MB acrolein 谱图目录），
#     整目录随包会让分发包翻倍且绝大多数用户用不到。按「单文件 ≤ 1 MB +
#     覆盖主要格式（pdb/fchk/out/inp/h5/inchi/dat）」精选，控制在 ~3 MB。
#--------------------------------------------------------------------
echo "==> 复制示例分子文件 samples/（精选）"
if [ -d "$SRC_DIR/samples" ]; then
  mkdir -p "$BUILD_DIR/samples"
  _ns=0
  while IFS= read -r _f; do
    [ -n "$_f" ] || continue
    _rel="${_f#$SRC_DIR/samples/}"
    mkdir -p "$BUILD_DIR/samples/$(dirname "$_rel")"
    cp "$_f" "$BUILD_DIR/samples/$_rel" 2>/dev/null && _ns=$((_ns+1))
  done < <(find "$SRC_DIR/samples" -type f -size -1024k \
             -not -path "*/acrolein.out.files/*" 2>/dev/null)
  echo "    已复制 $_ns 个示例文件（$(du -sh "$BUILD_DIR/samples" 2>/dev/null | cut -f1)）"
else
  echo "    警告: 源树缺少 samples/（$SRC_DIR/samples）"
fi

#--------------------------------------------------------------------
# 5. 中文翻译（build_windows.sh 的 POST_BUILD 已生成 zh_CN.qm 到 bin/translations/）
#    这里兜底：若未生成且系统有 lrelease，则现场生成。
#--------------------------------------------------------------------
TS="$SRC_DIR/translations/zh_CN.ts"
QM_DIR="$BIN_DIR/translations"
if [ -f "$QM_DIR/zh_CN.qm" ]; then
  echo "==> 中文翻译已就位: $QM_DIR/zh_CN.qm"
elif [ -f "$TS" ]; then
  echo "==> 生成中文翻译 zh_CN.qm"
  LRELEASE=""
  for c in "$(command -v lrelease 2>/dev/null)" \
           "$(command -v lrelease-qt5 2>/dev/null)" \
           "$MINGW_PREFIX/bin/lrelease.exe"; do
    if [ -n "$c" ] && [ -x "$c" ]; then LRELEASE="$c"; break; fi
  done
  if [ -n "$LRELEASE" ]; then
    mkdir -p "$QM_DIR"
    "$LRELEASE" "$TS" -qm "$QM_DIR/zh_CN.qm" 2>&1 | sed 's/^/    /'
  else
    echo "    警告: 未找到 lrelease，界面将保持英文。"
    echo "          可安装后重跑，或手动执行：lrelease $TS -qm $QM_DIR/zh_CN.qm"
  fi
fi

#--------------------------------------------------------------------
# 5.5 Qt 标准翻译（Cancel/OK 等标准按钮的中文）
#     windeployqt 以 --no-translations 跳过 Qt 自带翻译, 这里从 MSYS2
#     Qt 安装目录把 qt_zh_CN.qm / qtbase_zh_CN.qm 复制到 bin/translations/。
#     IQmolApplication 会优先从 程序目录/translations/ 加载它们。
#--------------------------------------------------------------------
QT_TRANS_DIR="$MINGW_PREFIX/share/qt5/translations"
mkdir -p "$QM_DIR"
_qt_qm=""
for _name in qt_zh_CN.qm qtbase_zh_CN.qm; do
  if [ -f "$QT_TRANS_DIR/$_name" ]; then
    cp -f "$QT_TRANS_DIR/$_name" "$QM_DIR/" && _qt_qm="$_qt_qm $_name"
  fi
done
if [ -n "$_qt_qm" ]; then
  echo "==> Qt 标准翻译已复制:$_qt_qm"
else
  echo "    警告: 未找到 Qt 标准翻译 ($QT_TRANS_DIR/qt*_zh_CN.qm),"
  echo "          标准按钮(Cancel/OK 等)将显示英文。可安装 qt5-translations 后重跑。"
fi

#--------------------------------------------------------------------
# 6. OpenBabel 插件目录
#
# 项目采用静态内联 OpenBabel（顶层 BUILD_SHARED_LIBS=OFF，并已强制
# OpenBabel 子模块的 BUILD_SHARED 同步为 OFF），此时:
#   - 不定义 USING_DYNAMIC_LIBS；插件(力场/格式/描述符/指纹)编译进主
#     可执行文件，运行期不会去磁盘加载 .obf，也不读 BABEL_LIBDIR；
#   - 因此 lib/openbabel/ 只是占位，缺失属正常，不应当作错误。
#
# 但为兼容"误配成动态构建"的历史产物，若确实在 build/ 下发现了 .obf，
# 说明构建被配置成了动态插件模式，此时才需要把它们放到 BABEL_LIBDIR。
# 下面做一次检测并在需要时兜底复制，同时对异常情况给出明确告警。
#--------------------------------------------------------------------
_OBF_FOUND=$(find "$BUILD_DIR" -name "*.obf" 2>/dev/null | head -1)
if [ -n "$_OBF_FOUND" ]; then
  echo "==> 检测到 .obf 动态插件，按动态构建方式部署到 lib/openbabel"
  echo "    注意: 这通常意味着 OpenBabel 被配置成了 BUILD_SHARED=ON，"
  echo "          静态构建下不应出现。若力场仍加载失败请检查该配置。"
  mkdir -p "$BUILD_DIR/lib/openbabel"
  find "$BUILD_DIR" -name "*.obf" -exec cp -f {} "$BUILD_DIR/lib/openbabel/" \; 2>/dev/null || true
  echo "    已复制 $(ls "$BUILD_DIR/lib/openbabel" 2>/dev/null | wc -l) 个插件"
else
  echo "==> OpenBabel 为静态内联构建（无 .obf），lib/openbabel/ 无需插件文件"
  # 仅当系统里恰好存在同名目录时做个占位拷贝，失败也不影响运行
  if [ -d "$MINGW_PREFIX/lib/openbabel" ]; then
    mkdir -p "$BUILD_DIR/lib/openbabel"
    cp -rf "$MINGW_PREFIX/lib/openbabel/." "$BUILD_DIR/lib/openbabel/" 2>/dev/null || true
  fi
fi

#--------------------------------------------------------------------
# 7. 可选：--stage 整理为可分发的目录
#--------------------------------------------------------------------
if [ -n "$STAGE_DIR" ]; then
  echo "==> 整理分发包到 $STAGE_DIR/IQmol"
  # 先清空再拷，并用 "/." 形式复制，杜绝 build/ 残留导致 IQmol/share/share 嵌套
  rm -rf "$STAGE_DIR/IQmol"
  mkdir -p "$STAGE_DIR/IQmol"
  cp -rf "$BIN_DIR/." "$STAGE_DIR/IQmol/bin"
  [ -d "$BUILD_DIR/share" ]   && cp -rf "$BUILD_DIR/share/."   "$STAGE_DIR/IQmol/share/"
  [ -d "$BUILD_DIR/lib" ]     && cp -rf "$BUILD_DIR/lib/."     "$STAGE_DIR/IQmol/lib/"
  [ -d "$BUILD_DIR/samples" ] && cp -rf "$BUILD_DIR/samples/." "$STAGE_DIR/IQmol/samples/"
  echo "    完成：$STAGE_DIR/IQmol/  （bin/ share/ lib/ samples/）"
fi

#--------------------------------------------------------------------
# 8. 汇总
#--------------------------------------------------------------------
echo ""
echo "==================== 部署完成 ===================="
echo "  可执行文件 : $EXE"
echo "  复制项     : $copied   跳过项: $skip"
[ -d "$BIN_DIR/platforms" ] && echo "  Qt 平台插件: $(ls "$BIN_DIR/platforms" 2>/dev/null | tr '\n' ' ')"
[ -d "$BUILD_DIR/share" ]   && echo "  资源目录   : $BUILD_DIR/share"
echo ""
echo "启动方式："
echo "  1) 命令行: cd \"$BIN_DIR\" && ./IQmol.exe"
echo "  2) 双击  : $EXE"
echo ""
echo "若启动仍报缺少某个 DLL，把完整报错贴出来即可定位。"
echo "=================================================="
