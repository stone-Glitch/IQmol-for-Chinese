#!/usr/bin/env bash
# IQmol Windows 自动构建脚本（在 MINGW64 终端运行）
# 用法:
#   bash build_windows.sh            # 增量构建（默认，推荐）
#   bash build_windows.sh --clean    # 删掉 build/ 从零重来（慢，仅在换配置时用）
#   bash build_windows.sh --recreate-generator  # 若 build/ 由其它 generator 创建，自动清理重建
#   JOBS=8 bash build_windows.sh     # 手动指定并行度（默认自动取核数，上限 8）
#   CMAKE_BIN="D:/cmake-3.31/bin/cmake.exe" bash build_windows.sh   # 用已有 3.31
#
# 脚本请放在 IQmol-src/ 根目录，或 IQmol-src/scripts/ 下。
# 把交付的 modules_CMakeLists.txt 放在同一目录可离线补全缺失文件。
#
# 重要：默认【增量】。configure 成功后不要删 build/，重跑本脚本只会编译
# 改动过的部分；编译中断后直接重跑即可续上，不会从头开始。
set -u

# ===== 可调参数（可用环境变量覆盖）=====
CMAKE_BIN="${CMAKE_BIN:-cmake}"
# MSYS2 的 MinGW 根目录取决于所用终端：UCRT64 为 /ucrt64（推荐，MINGW64 已弃用），
# MINGW64 为 /mingw64。不要写成 /c/msys64/ucrt64 或 /d/msys64/ucrt64 —— 那是错的，
# 会让 CMake 找不到 Qt / Boost，Generate 阶段直接失败。可用 MINGW_PREFIX 覆盖。
MINGW_PREFIX="${MINGW_PREFIX:-/ucrt64}"
if [ ! -d "$MINGW_PREFIX" ]; then
  for _p in /ucrt64 /mingw64 \
            /c/msys64/ucrt64 /d/msys64/ucrt64 /c/msys2/ucrt64 \
            /c/msys64/mingw64 /d/msys64/mingw64 /c/msys2/mingw64; do
    if [ -d "$_p" ]; then MINGW_PREFIX="$_p"; break; fi
  done
fi
echo "==> MinGW 前缀: $MINGW_PREFIX"
# 并行度自动取 CPU 核数，但上限 8：OpenBabel / QGLViewer 部分编译单元峰值
# 内存可达 1~2GB，核数多的机器开满容易 OOM，反而更慢。
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
if [ "$JOBS" -gt 8 ] 2>/dev/null; then JOBS=8; fi

# 推导源码根：脚本在 scripts/ 下则取上一级，否则取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$(basename "$SCRIPT_DIR")" = "scripts" ]; then
  SRC_DIR="$(dirname "$SCRIPT_DIR")"
else
  SRC_DIR="$SCRIPT_DIR"
fi
MODULES_DIR="$SRC_DIR/modules"

echo "==> 源码根: $SRC_DIR"

# ===== 0. 通用下载函数：优先 ghfast.top 镜像，失败再直连 =====
# raw.githubusercontent.com / github.com 在墙内直连基本必挂（Connection reset），
# 所以任何联网下载都必须先走 ghfast.top 镜像。
fetch_from_github() {
  # 用法: fetch_from_github <输出路径> <原始URL>
  local OUT="$1"; local URL="$2"; local U
  for U in "https://ghfast.top/$URL" "$URL"; do
    echo "    尝试 $U"
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL --connect-timeout 15 "$U" -o "$OUT" && return 0
    elif command -v wget >/dev/null 2>&1; then
      wget -qO "$OUT" "$U" && return 0
    fi
  done
  return 1
}

# ===== 0b. 下载完整性校验（SHA256）=====
# 用法: verify_sha256 <文件> <期望SHA256> [名称] [strict]
#   · 期望值为空且非 strict → 跳过（不阻断弱网用户），仅提示
#   · 期望值为空且 strict    → 返回 1（按安全策略拒绝未校验文件，审计报告 §5.3）
#   · 不匹配（无论 strict）  → 返回 1，由调用方决定是否删除并重试
# 校验值来源：submodules-package/SHA256SUMS.txt（随包提供）或环境变量
verify_sha256() {
  local FILE="$1"; local EXPECT="$2"; local NAME="${3:-$(basename "$1")}"
  [ -f "$FILE" ] || { echo "    校验跳过：文件不存在"; return 1; }
  if [ -z "$EXPECT" ]; then
    if [ "${4:-}" = "strict" ]; then
      echo "    ✗ 无 $NAME 的校验值，按安全策略拒绝（请提供 SHA256 或随包 SHA256SUMS.txt）"
      return 1
    fi
    echo "    ⚠ 无 $NAME 的校验值，跳过完整性校验（建议随包提供 SHA256SUMS.txt）"
    return 0
  fi
  local ACTUAL
  if command -v sha256sum >/dev/null 2>&1; then
    ACTUAL=$(sha256sum "$FILE" | awk '{print $1}')
  elif command -v shasum >/dev/null 2>&1; then
    ACTUAL=$(shasum -a 256 "$FILE" | awk '{print $1}')
  else
    echo "    ⚠ 未找到 sha256sum/shasum，跳过校验"
    return 0
  fi
  if [ "$ACTUAL" = "$EXPECT" ]; then
    echo "    ✓ $NAME SHA256 校验通过"
    return 0
  else
    echo "    ✗ $NAME SHA256 不匹配！"
    echo "      期望: $EXPECT"
    echo "      实际: $ACTUAL"
    return 1
  fi
}

# 从 SHA256SUMS.txt 查某个文件名对应的期望校验值（找不到则输出空）
# 剥 \r：Windows 上若文件被 CRLF 检出，行尾 \r 会混进期望值导致误判不匹配
lookup_sha256() {
  local SUMS="$1"; local NAME="$2"
  [ -f "$SUMS" ] || { echo ""; return; }
  tr -d '\r' < "$SUMS" | awk -v n="$NAME" '$2==n || $2=="*"n {print $1}' | head -1
}

# ===== 1. 检查/补全 modules/CMakeLists.txt（构建 libQGLViewer 的聚合脚本）=====
if [ ! -f "$MODULES_DIR/CMakeLists.txt" ]; then
  echo "==> 缺失 modules/CMakeLists.txt，尝试恢复..."
  # 兼容脚本放源码根 / 放 scripts/ 两种位置
  LOCAL_FIX=""
  for CAND in "$SCRIPT_DIR/modules_CMakeLists.txt" "$SCRIPT_DIR/scripts/modules_CMakeLists.txt"; do
    [ -f "$CAND" ] && LOCAL_FIX="$CAND" && break
  done
  if [ -n "$LOCAL_FIX" ]; then
    cp "$LOCAL_FIX" "$MODULES_DIR/CMakeLists.txt"
    echo "    已从本地 $LOCAL_FIX 复制"
  else
    URL="https://raw.githubusercontent.com/stone-Glitch/IQmol-for-Chinese/main/modules/CMakeLists.txt"
    echo "    ⚠ 将从仓库 raw 下载 modules/CMakeLists.txt 并覆盖本地（未做签名/哈希校验）"
    echo "    下载补全文件..."
    fetch_from_github "$MODULES_DIR/CMakeLists.txt" "$URL" || {
      echo "ERROR: 下载失败。请手动放置 modules_CMakeLists.txt 到 $SCRIPT_DIR/"
      exit 1
    }
  fi
  if [ ! -f "$MODULES_DIR/CMakeLists.txt" ]; then
    echo "ERROR: 仍无法获取 modules/CMakeLists.txt，请手动放置后重试"
    exit 1
  fi
  echo "    已补全 $MODULES_DIR/CMakeLists.txt"
fi

# ===== 自动获取 CMake 3.31（portable，Windows x86_64）=====
# 固定版本官方发布包 SHA256 表（与 Kitware 官方 cmake-3.31.6-SHA-256.txt 核对，
# 2026-10-18 下载自 github.com/Kitware/CMake/releases）。
# strict 校验的期望值优先级：环境变量 CMAKE_ZIP_SHA256 > 本表 > 空（拒绝构建）。
# 升级下面 VER 时必须同步更新本表——否则 strict 会以"无校验值"拒绝下载，
# 把正常的版本升级误报成"下载被劫持"（CI 上曾因此空转过）。
declare -A CMAKE_ZIP_SHA256_KNOWN=(
  ["3.31.6"]="d163cd3ab4959b0a53fa8988f2ddbd2e6c501658201e6a154386bad9dbe4f836"
)

auto_get_cmake_3_31() {
  local VER="3.31.6"
  local DEST="$SRC_DIR/.tools/cmake-$VER"
  local BIN="$DEST/bin/cmake.exe"
  if [ -x "$BIN" ]; then CMAKE_BIN="$BIN"; return 0; fi
  echo "==> 自动下载 CMake $VER (portable)..."
  mkdir -p "$SRC_DIR/.tools"
  local ZIP="$SRC_DIR/.tools/cmake-$VER-windows-x86_64.zip"
  local BASE="https://github.com/Kitware/CMake/releases/download/v$VER/cmake-$VER-windows-x86_64.zip"
  local OK=0
  for U in "https://ghfast.top/$BASE" "$BASE"; do
    echo "    尝试 $U"
    if command -v curl >/dev/null 2>&1; then
      curl -fL "$U" -o "$ZIP" && OK=1 && break
    elif command -v wget >/dev/null 2>&1; then
      wget -O "$ZIP" "$U" && OK=1 && break
    fi
  done
  if [ "$OK" -ne 1 ]; then
    echo "ERROR: 自动下载失败（可能被墙）。请手动下载:"
    echo "       $BASE"
    echo "       解压后运行: CMAKE_BIN=\"解压目录/bin/cmake.exe\" bash build_windows.sh"
    return 1
  fi
  # 完整性校验（strict）：期望值来自环境变量 CMAKE_ZIP_SHA256，缺省用上方
  # CMAKE_ZIP_SHA256_KNOWN 固定表；两者皆无则拒绝（失败关闭，审计报告 §5.3）
  local ZIP_SHA="${CMAKE_ZIP_SHA256:-${CMAKE_ZIP_SHA256_KNOWN[$VER]:-}}"
  verify_sha256 "$ZIP" "$ZIP_SHA" "cmake-$VER-windows-x86_64.zip" strict || {
    echo "ERROR: CMake 压缩包完整性校验失败（可能下载被劫持/损坏），已删除，请重试。"
    rm -f "$ZIP"; return 1
  }
  echo "    解压中..."
  ( cd "$SRC_DIR/.tools" && cmake -E tar xf "$ZIP" ) || { echo "ERROR: 解压失败"; return 1; }
  if [ -d "$SRC_DIR/.tools/cmake-$VER-windows-x86_64" ]; then
    mv "$SRC_DIR/.tools/cmake-$VER-windows-x86_64" "$DEST"
  fi
  if [ ! -x "$BIN" ]; then echo "ERROR: 解压后未找到 $BIN"; return 1; fi
  CMAKE_BIN="$BIN"
  return 0
}

# ===== 2. 检查 CMake 版本（IQmol 在 Windows 不兼容 CMake 4.x）=====
CMAKE_VER="$("$CMAKE_BIN" --version 2>/dev/null | head -1)"
echo "==> CMake: $CMAKE_VER"
if echo "$CMAKE_VER" | grep -qE " 4\.[0-9]"; then
  echo "    检测到 CMake 4.x，自动获取 3.31..."
  auto_get_cmake_3_31 || exit 1
  CMAKE_VER="$("$CMAKE_BIN" --version 2>/dev/null | head -1)"
  echo "==> 改用 $CMAKE_VER"
fi

# ===== 1b. 自动解压子模块离线包（弱网用户无 git submodule update）=====
# modules/ 是 git submodule，源码 zip 不含其内容；源码包自带
# submodules-package/IQmol-submodules.tar.gz（完整子模块快照：OpenBabel/libssh2/
# yaml-cpp/libxml2/libQGLViewer/libarchive 等全部源码）。若检出不到就自动解压，
# 让「下载 zip → build_windows.sh」零手动即可拿到完整 modules/。
SUB_TGZ="$SRC_DIR/submodules-package/IQmol-submodules.tar.gz"
if [ ! -f "$MODULES_DIR/openbabel/CMakeLists.txt" ] && [ -f "$SUB_TGZ" ]; then
  echo "==> 检测到 modules/ 未填充，自动解压子模块离线包（约 73M，仅解压一次）..."
  # 解压前先校验完整性：优先查 submodules-package/SHA256SUMS.txt，其次环境变量
  SUB_SUMS="$SRC_DIR/submodules-package/SHA256SUMS.txt"
  SUB_EXPECT="$(lookup_sha256 "$SUB_SUMS" "IQmol-submodules.tar.gz")"
  [ -z "$SUB_EXPECT" ] && SUB_EXPECT="${SUB_TGZ_SHA256:-}"
  # 子模块源码包强制校验（strict）：未签名/未校验的压缩包不得解压覆盖源码（审计报告 §5.3）
  verify_sha256 "$SUB_TGZ" "$SUB_EXPECT" "IQmol-submodules.tar.gz" strict || {
    echo "ERROR: 子模块离线包完整性校验失败，解压可能产出损坏源码，已中止。" >&2
    echo "       如确认包无误，可跳过校验：SUB_TGZ_SHA256= bash $(basename "$0")" >&2
    exit 1
  }
  tar -xzf "$SUB_TGZ" -C "$SRC_DIR" \
    && echo "    已完成 modules/ 填充" \
    || { echo "ERROR: 解压 $SUB_TGZ 失败，请手动执行: tar -xzf $SUB_TGZ -C $SRC_DIR" >&2; exit 1; }
elif [ ! -f "$MODULES_DIR/openbabel/CMakeLists.txt" ]; then
  echo "ERROR: modules/openbabel 源码缺失，且未找到离线包 $SUB_TGZ" >&2
  echo "       请确认源码包完整（submodules-package/IQmol-submodules.tar.gz 应随包提供），" >&2
  echo "       或执行 git submodule update --init --recursive" >&2
  exit 1
fi

# ===== 2b. 检查/修复 openbabel/CMakeLists.txt 的 uninstall 目标保护 =====
# yaml-cpp 先定义了 uninstall 目标，OpenBabel 774 行再定义就撞车（CMP0002），
# configure 报: ADD_CUSTOM_TARGET cannot create target "uninstall"。
# 修复版在 scripts/openbabel_CMakeLists.txt（与 fix 包内一致）。
# 注意：若解压过 submodules 完整包，此文件会被覆盖回未修版——本步骤自动修复。
OB_CML="$MODULES_DIR/openbabel/CMakeLists.txt"
if [ -f "$OB_CML" ] && ! grep -q "NOT TARGET uninstall" "$OB_CML"; then
  echo "==> 检测到 openbabel/CMakeLists.txt 缺 uninstall 保护，自动修复..."
  # 兼容脚本放源码根 / 放 scripts/ 两种位置
  FIX_CML=""
  for CAND in "$SCRIPT_DIR/openbabel_CMakeLists.txt" "$SCRIPT_DIR/scripts/openbabel_CMakeLists.txt"; do
    [ -f "$CAND" ] && FIX_CML="$CAND" && break
  done
  if [ -n "$FIX_CML" ]; then
    cp "$FIX_CML" "$OB_CML"
    echo "    已用 $FIX_CML 覆盖"
  else
    URL="https://raw.githubusercontent.com/stone-Glitch/IQmol-for-Chinese/main/scripts/openbabel_CMakeLists.txt"
    echo "    本地无修复文件，下载..."
    fetch_from_github "$OB_CML" "$URL" || true
  fi
  if grep -q "NOT TARGET uninstall" "$OB_CML" 2>/dev/null; then
    echo "    修复完成"
  else
    echo "ERROR: 修复失败。请手动从 IQmol-openbabel-fix.tar.gz 重新解压到 modules/openbabel/" >&2
    exit 1
  fi
fi

# ===== 2c. 检查/替换 openbabel/data 生成逻辑(Windows 无法执行 bin2hex.pl) =====
# 原版用 perl 生成 bondtyp.h 等 9 个数据头, MinGW 不认 shebang → 生成失败
# → 编译报 "'BondTypeData' was not declared"。
# 修复版改为优先复制 data/pregen/ 下的预生成头(见 IQmol-data-headers.tar.gz)。
DATA_CML="$MODULES_DIR/openbabel/data/CMakeLists.txt"
if [ -f "$DATA_CML" ] && ! grep -q "pregen" "$DATA_CML"; then
  echo "==> 检测到 data/CMakeLists.txt 为原版, 自动替换为预生成头方案..."
  FIX_DATA=""
  for CAND in "$SCRIPT_DIR/openbabel_data_CMakeLists.txt" "$SCRIPT_DIR/scripts/openbabel_data_CMakeLists.txt"; do
    [ -f "$CAND" ] && FIX_DATA="$CAND" && break
  done
  if [ -n "$FIX_DATA" ]; then
    cp "$FIX_DATA" "$DATA_CML"
    echo "    已用 $FIX_DATA 覆盖"
  else
    URL="https://raw.githubusercontent.com/stone-Glitch/IQmol-for-Chinese/main/scripts/openbabel_data_CMakeLists.txt"
    echo "    本地无修复文件, 下载..."
    fetch_from_github "$DATA_CML" "$URL" || true
  fi
fi
if [ -f "$DATA_CML" ] && grep -q "pregen" "$DATA_CML" && [ ! -d "$MODULES_DIR/openbabel/data/pregen" ]; then
  # 自动从 submodules-package/ 取离线包（源码 zip 自带，弱网无需重新下载）
  PKG="$SRC_DIR/submodules-package/IQmol-data-headers.tar.gz"
  if [ -f "$PKG" ]; then
    echo "==> 自动从 submodules-package/ 解压预生成数据头..."
    tar -xzf "$PKG" -C "$SRC_DIR"
  fi
  if [ ! -d "$MODULES_DIR/openbabel/data/pregen" ]; then
    echo "ERROR: 缺少预生成数据头目录 modules/openbabel/data/pregen/" >&2
    echo "       请下载 IQmol-data-headers.tar.gz 并在源码根解压:" >&2
    echo "       cd $SRC_DIR && tar -xzf /d/IQmol/IQmol-data-headers.tar.gz" >&2
    exit 1
  fi
fi

# ===== 2d. 修复 openbabel/src/CMakeLists.txt 的 additional_sources 漏加 =====
# 上游静态构建分支(BUILD_SHARED=OFF)收集源文件时只加 formats/${format}.cpp,
# 漏掉 ${format}_additional_sources, 导致这些文件从未编入 libopenbabel.a:
#   asciipainter.cpp   (asciiformat)  → OpenBabel::ASCIIPainter
#   commandpainter.cpp (painterformat) → OpenBabel::CommandPainter
#   wln-nextmove.cpp   (wlnformat)     → NMReadWLN
# 链接期即报 undefined reference。共享构建不受影响(走 formats/CMakeLists.txt)。
# 修复版在 scripts/openbabel_src_CMakeLists.txt（第 184-199 行附近）。
OB_SRC_CML="$MODULES_DIR/openbabel/src/CMakeLists.txt"
if [ -f "$OB_SRC_CML" ] && ! grep -q "format}_additional_sources" "$OB_SRC_CML"; then
  echo "==> 检测到 openbabel/src/CMakeLists.txt 静态分支漏加 additional_sources，自动修复..."
  FIX_SRC_CML=""
  for CAND in "$SCRIPT_DIR/openbabel_src_CMakeLists.txt" "$SCRIPT_DIR/scripts/openbabel_src_CMakeLists.txt"; do
    [ -f "$CAND" ] && FIX_SRC_CML="$CAND" && break
  done
  if [ -n "$FIX_SRC_CML" ]; then
    cp "$FIX_SRC_CML" "$OB_SRC_CML"
    echo "    已用 $FIX_SRC_CML 覆盖"
  else
    URL="https://raw.githubusercontent.com/stone-Glitch/IQmol-for-Chinese/master/scripts/openbabel_src_CMakeLists.txt"
    echo "    本地无修复文件，下载..."
    fetch_from_github "$OB_SRC_CML" "$URL" || true
  fi
  if grep -q "format}_additional_sources" "$OB_SRC_CML" 2>/dev/null; then
    echo "    修复完成"
  else
    echo "ERROR: 修复失败。请手动从 IQmol-openbabel-fix.tar.gz 重新解压到 modules/openbabel/" >&2
    exit 1
  fi
fi

# ===== 3. 检查 OpenBabel external 依赖（缺了 configure 必崩，直接拦截）=====
# OpenBabel 缺这三个包时不会跳过，而是尝试联网从 GitHub 下载；
# 墙内下载失败 → FATAL_ERROR "Failed getting or unpacking Maeparser/coordgen"
# → 整个 configure 白跑。所以这里提前拦截，省得等几分钟才崩。
OB_EXT="$MODULES_DIR/openbabel/external"
MISSING=""
for d in maeparser-v1.2.3 coordgen-master rapidjson-1.1.0; do
  [ -d "$OB_EXT/$d" ] || MISSING="$MISSING $d"
done
if [ -n "$MISSING" ]; then
  # 自动从 submodules-package/ 取离线包（源码 zip 自带，弱网无需重新下载）
  PKG="$SRC_DIR/submodules-package/IQmol-openbabel-deps.tar.gz"
  if [ -f "$PKG" ]; then
    echo "==> 自动从 submodules-package/ 解压 OpenBabel external 依赖..."
    tar -xzf "$PKG" -C "$MODULES_DIR/openbabel"
    MISSING=""
    for d in maeparser-v1.2.3 coordgen-master rapidjson-1.1.0; do
      [ -d "$OB_EXT/$d" ] || MISSING="$MISSING $d"
    done
  fi
  if [ -n "$MISSING" ]; then
    echo "ERROR: OpenBabel external 依赖缺失:$MISSING" >&2
    echo "" >&2
    echo "  处理：把 IQmol-openbabel-deps.tar.gz 解压到 modules/openbabel/ 下，" >&2
    echo "        解压后会生成 external/ 目录。命令示例（MINGW64）：" >&2
    echo "        cd $MODULES_DIR/openbabel && tar -xzf /d/IQmol/IQmol-openbabel-deps.tar.gz" >&2
    echo "" >&2
    echo "  包的位置：GitHub submodules-package 分支 / 对话文件卡片均可下载。" >&2
    exit 1
  fi
fi
echo "==> OpenBabel external 依赖齐备"

# ===== 3a. 补丁状态汇总（让"补丁是否到位"不再是黑盒）=====
# 背景：曾出现"报错与上一轮完全一致"的情况，事后查明是补丁虽被覆盖到源码树，
# 但构建系统的生成文件未重建。为便于一眼诊断，这里统一打印 4 个补丁的就位状态。
# 有 ❌ 即中止——那意味着这次构建注定复现链接错误，不必白跑一轮编译。
PATCH_FAIL=0
if [ ! -f "$MODULES_DIR/CMakeLists.txt" ]; then
  echo "    [FAIL] modules/CMakeLists.txt            不存在"; PATCH_FAIL=1
else
  echo "    [ OK ] modules/CMakeLists.txt"
fi
if [ ! -f "$MODULES_DIR/openbabel/CMakeLists.txt" ]; then
  echo "    [FAIL] openbabel/CMakeLists.txt          不存在"; PATCH_FAIL=1
elif grep -q 'NOT TARGET uninstall' "$MODULES_DIR/openbabel/CMakeLists.txt"; then
  echo "    [ OK ] openbabel/CMakeLists.txt          uninstall 保护"
else
  echo "    [FAIL] openbabel/CMakeLists.txt          缺 uninstall 保护"; PATCH_FAIL=1
fi
if [ ! -f "$MODULES_DIR/openbabel/data/CMakeLists.txt" ]; then
  echo "    [FAIL] openbabel/data/CMakeLists.txt     不存在"; PATCH_FAIL=1
elif grep -q 'pregen' "$MODULES_DIR/openbabel/data/CMakeLists.txt"; then
  echo "    [ OK ] openbabel/data/CMakeLists.txt     预生成头方案"
else
  echo "    [FAIL] openbabel/data/CMakeLists.txt     未打补丁"; PATCH_FAIL=1
fi
if [ ! -f "$MODULES_DIR/openbabel/src/CMakeLists.txt" ]; then
  echo "    [FAIL] openbabel/src/CMakeLists.txt      不存在"; PATCH_FAIL=1
elif grep -q 'format}_additional_sources' "$MODULES_DIR/openbabel/src/CMakeLists.txt"; then
  echo "    [ OK ] openbabel/src/CMakeLists.txt      additional_sources"
else
  echo "    [FAIL] openbabel/src/CMakeLists.txt      未打补丁(将导致 undefined reference)"; PATCH_FAIL=1
fi
echo "==> 补丁状态自检完成（上方 4 项应全为 [ OK ]）"
if [ "$PATCH_FAIL" = "1" ]; then
  echo "" >&2
  echo "ERROR: 存在未就位的补丁，继续构建必然复现 undefined reference。" >&2
  echo "       常见原因：解压 submodules 离线包把 modules/ 下的文件覆盖回了上游原版。" >&2
  echo "       请确认已拉取最新脚本（含步骤 2b/2c/2d 的自动修复），然后重跑。" >&2
  echo "       本次为安全起见直接中止，避免白跑一轮编译。" >&2
  exit 1
fi

# ===== 3b. 检查 libssh2 源码完整性(链接 IQmol.exe 需要 libssh2 静态库) =====
# modules/libssh2 是 git submodule, 子模块包漏解压时目录为空;
# 空目录会让 add_subdirectory 直接 configure 失败, 提前拦截给出明确指引。
# 注意: libssh2 1.11 起无 src/libssh2.c(拆分为 session.c/global.c 等),
# 完整性标志用 CMakeLists.txt + src/session.c + include/libssh2.h。
if [ ! -f "$MODULES_DIR/libssh2/CMakeLists.txt" ] || [ ! -f "$MODULES_DIR/libssh2/src/session.c" ] || [ ! -f "$MODULES_DIR/libssh2/include/libssh2.h" ]; then
  echo "ERROR: modules/libssh2 源码缺失或不完整(需要 CMakeLists.txt、src/session.c、include/libssh2.h)" >&2
  echo "       链接 IQmol.exe 需要 libssh2 静态库(SFTP 远程作业功能依赖)。" >&2
  echo "       请重新解压 IQmol-submodules.tar.gz 补全:" >&2
  echo "       cd $SRC_DIR && tar -xzf /d/IQmol/IQmol-submodules.tar.gz modules/libssh2" >&2
  exit 1
fi
echo "==> libssh2 源码完整"

# ===== 4. configure（增量：build/ 已配置过就跳过）=====
BUILD_DIR="$SRC_DIR/build"
CLEAN="${CLEAN:-0}"
RECREATE_GENERATOR="${RECREATE_GENERATOR:-0}"
case "${1:-}" in
  --clean|--reconfigure|-c) CLEAN=1 ;;
  --recreate-generator) RECREATE_GENERATOR=1 ;;
esac

if [ "$CLEAN" = "1" ] && [ -d "$BUILD_DIR" ]; then
  echo "==> 清理旧构建目录 --clean（会重新 configure，较慢）..."
  rm -rf "$BUILD_DIR"
fi
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR" || exit 1

# 判定"配置成功"必须同时有 CMakeCache.txt 和 Makefile：上次 configure 失败时
# 会留下 CMakeCache.txt 却没有 Makefile，只看前者会误判为已配好，
# 进而直接进 make 报 "No targets specified and no makefile found"。
#
# 另外：仅当顶层 CMakeLists.txt 不比 CMakeCache.txt 新时才跳过 configure。
# 之前无条件跳过，导致改了 CMakeLists（如补链接库/加编译宏）后 make 未必
# 自动重配，修复"看起来没生效"，白白多跑一轮。这里用时间戳显式判定。
NEED_CONFIG=0
if [ ! -f "$BUILD_DIR/CMakeCache.txt" ] || [ ! -f "$BUILD_DIR/Makefile" ]; then
  NEED_CONFIG=1
elif [ "$SRC_DIR/CMakeLists.txt" -nt "$BUILD_DIR/CMakeCache.txt" ]; then
  NEED_CONFIG=1
  echo "==> 检测到 CMakeLists.txt 比上次配置新，自动重新 configure..."
fi

#--------------------------------------------------------------------
# 生成器一致性检查（防止 build/ 由其它 generator 创建导致的隐性不一致）
#
# 背景：本脚本固定用 -G "MinGW Makefiles"。若用户在同一个 build/ 目录里
# 曾用 Ninja / MSYS Makefiles / Visual Studio 等生成器 configure 过，
# CMakeCache.txt 里记录的 CMAKE_GENERATOR 会与本脚本将要使用的不同，
# 导致 cmake 直接报 "generator ... does not match the generator used
# previously" 或生成互相冲突的产物。此处提前检测并给出明确处置建议。
EXPECTED_GEN="MinGW Makefiles"
if [ -f "$BUILD_DIR/CMakeCache.txt" ]; then
  CACHED_GEN="$(sed -n 's/^CMAKE_GENERATOR:INTERNAL=//p' "$BUILD_DIR/CMakeCache.txt" 2>/dev/null | head -1)"
  if [ -n "$CACHED_GEN" ] && [ "$CACHED_GEN" != "$EXPECTED_GEN" ]; then
    if [ "${RECREATE_GENERATOR:-0}" = "1" ]; then
      echo "==> [generator] 缓存生成器 '$CACHED_GEN' 与期望的 '$EXPECTED_GEN' 不同，"
      echo "    已指定 --recreate-generator，正在清理 build/ 后重建..."
      rm -rf "$BUILD_DIR" && mkdir -p "$BUILD_DIR" && cd "$BUILD_DIR" || exit 1
      NEED_CONFIG=1
    else
      echo "!! [generator] 构建目录 build/ 由 '$CACHED_GEN' 生成，与本脚本使用的"
      echo "   '$EXPECTED_GEN' 不一致，继续将导致 CMake 报错。"
      echo "   处置方式（任选其一）："
      echo "     a) 删除 build/ 后重跑本脚本：rm -rf \"$BUILD_DIR\""
      echo "     b) 使用 --recreate-generator 让脚本自动清理重建"
      exit 1
    fi
  fi
fi

#--------------------------------------------------------------------
# 配置指纹自检（针对"改了 CMakeLists 但配置未真正更新"这类坑）
#
# 背景：曾多次出现"补丁已下载到 CMakeLists.txt，但 build/ 里的缓存仍是旧
# 配置，编译出的程序行为照旧"的情况。仅靠时间戳判断并不可靠 ——
# 用户可能手工改过文件、可能用别的方式 configure 过、也可能时间戳因
# 解压/复制而失真。
#
# 做法：把若干"必须反映到构建里"的关键配置项提取成指纹，写入
#       build/.iqmol_config_stamp。每次构建前重新计算并比对，
#       不一致就强制重新 configure。
#
# 当前纳入指纹的关键配置：
#   - OpenBabel 子模块 BUILD_SHARED 的同步结果（决定插件静态内联
#     还是动态加载；错配会导致 "Unable to find OpenBabel plugins"）
#   - openbabel 的 --whole-archive 链接处理（防止静态插件注册对象
#     被链接器丢弃；缺失会导致 "Failed to load force field: UFF"）
#--------------------------------------------------------------------
_cfg_fingerprint() {
  local _cm="$SRC_DIR/CMakeLists.txt"
  local _bs=0 _wa=0 _ms=0 _sc=0 _sm=0 _as=0
  # BUILD_SHARED 是否被同步为 OFF（静态）
  if grep -q 'set(BUILD_SHARED OFF CACHE' "$_cm" 2>/dev/null; then _bs=1; fi
  # 是否包含 WHOLE_ARCHIVE 处理（裸 --whole-archive 已改为官方封装
  # $<LINK_LIBRARY:WHOLE_ARCHIVE,...>, 字面不再出现, 故匹配 WHOLE_ARCHIVE）
  if grep -q 'WHOLE_ARCHIVE' "$_cm" 2>/dev/null; then _wa=1; fi
  # 是否定义 STATIC_MAEPARSER（消除 maeparser 的 DLL 导入 __imp_）
  # 注: 宏名是 STATIC_MAEPARSER(maeparser v1.2.3 MaeParserConfig.hpp 使用),
  #     早期误用 MAEPARSER_STATIC_DEFINE, 两者都检测以兼容旧配置。
  if grep -q 'STATIC_MAEPARSER' "$_cm" 2>/dev/null; then _ms=1; fi
  # 是否定义 STATIC_COORDGEN（coordgen 同类缺陷的预防性修复）
  # 注: 必须用独立变量 _sc, 不能复用 _ms(MAEPARSER)。复用会导致
  #     单独增删 STATIC_COORDGEN 时指纹不变 → 漏报重配。
  if grep -q 'STATIC_COORDGEN' "$_cm" 2>/dev/null; then _sc=1; fi
  # 是否已包含 additional_sources 修复（静态分支漏加 asciipainter 等）
  local _src_cml="$MODULES_DIR/openbabel/src/CMakeLists.txt"
  if grep -q 'format}_additional_sources' "$_src_cml" 2>/dev/null; then _as=1; fi
  # openbabel 源码根 CMakeLists 是否已打补丁（防 submodules 包覆盖回未修版）
  if grep -q 'NOT TARGET uninstall' "$MODULES_DIR/openbabel/CMakeLists.txt" 2>/dev/null; then _sm=1; fi
  echo "BUILD_SHARED_SYNC=$_bs WHOLE_ARCHIVE=$_wa MAEPARSER_STATIC=$_ms COORDGEN_STATIC=$_sc OB_SRC_ADDITIONAL=$_as OB_ROOT_PATCHED=$_sm"
}

STAMP_FILE="$BUILD_DIR/.iqmol_config_stamp"
CUR_STAMP="$(_cfg_fingerprint)"
OLD_STAMP=""
[ -f "$STAMP_FILE" ] && OLD_STAMP="$(cat "$STAMP_FILE" 2>/dev/null)"

if [ "$NEED_CONFIG" = "0" ] && [ "$CUR_STAMP" != "$OLD_STAMP" ]; then
  NEED_CONFIG=1
  echo "==> 检测到 CMakeLists.txt 关键配置发生变化，自动重新 configure..."
  echo "    上次: ${OLD_STAMP:-（无记录）}"
  echo "    本次: $CUR_STAMP"
fi

#--------------------------------------------------------------------
# 补丁指纹自检（针对"补丁改了子目录文件 → 不触发重配 → 修了等于没修"）
#
# 上面两个判定都有盲区：时间戳只比较【顶层 CMakeLists.txt】，
# 字符串指纹也只读【顶层 CMakeLists.txt】。而步骤 1 / 2b / 2c / 2d
# 改的是 modules/ 下的文件。用户只要曾 configure 成功过一次，
# 之后这些补丁就只是"文件被覆盖了，构建系统的生成文件却没更新"，
# 表现为【报错与上次一模一样，补丁看起来完全没生效】。
#
# 做法：记录【补丁文件当前是否处于已修状态】（语义标记，非动作记录）。
#   - 用语义标记而非"本次是否执行了覆盖"：后者会在
#     「执行补丁的那轮」与「不执行的那轮」之间来回抖动，
#     导致每轮都判定为变化、反复 re-configure。
#   - 语义标记下：打补丁前=0，打补丁后=1 → 恰好变化一次即触发；
#     之后每轮都是 1 → 稳定跳过，增量构建不受影响。
# 与上次记录不一致即强制重新 configure。
#----------------------------------------------------------------
_patch_fingerprint() {
  local _mods=0 _ob_root=0 _ob_data=0 _ob_src=0
  # 顶层 modules/CMakeLists.txt 是否存在（libQGLViewer 聚合脚本，缺则必崩）
  [ -f "$MODULES_DIR/CMakeLists.txt" ] && _mods=1
  # openbabel 根 CMakeLists 是否已有 uninstall 目标保护（步骤 2b）
  grep -q 'NOT TARGET uninstall' "$MODULES_DIR/openbabel/CMakeLists.txt" 2>/dev/null && _ob_root=1
  # openbabel/data 是否已改为预生成头方案（步骤 2c）
  grep -q 'pregen' "$MODULES_DIR/openbabel/data/CMakeLists.txt" 2>/dev/null && _ob_data=1
  # openbabel/src 静态分支是否已带上 additional_sources（步骤 2d）
  grep -q 'format}_additional_sources' "$MODULES_DIR/openbabel/src/CMakeLists.txt" 2>/dev/null && _ob_src=1
  printf 'PATCH_STATE MODS=%s OB_ROOT=%s OB_DATA=%s OB_SRC=%s' \
         "$_mods" "$_ob_root" "$_ob_data" "$_ob_src"
}

PATCH_STAMP_FILE="$BUILD_DIR/.iqmol_patch_stamp"
CUR_PATCH="$(_patch_fingerprint)"
OLD_PATCH=""
[ -f "$PATCH_STAMP_FILE" ] && OLD_PATCH="$(cat "$PATCH_STAMP_FILE" 2>/dev/null)"

if [ "$NEED_CONFIG" = "0" ] && [ "$CUR_PATCH" != "$OLD_PATCH" ]; then
  NEED_CONFIG=1
  echo "==> 检测到子模块补丁状态变化（补丁已应用到源码树，但尚未反映到构建配置），自动重新 configure..."
  echo "    上次: ${OLD_PATCH:-（无记录）}"
  echo "    本次: $CUR_PATCH"
fi

if [ "$NEED_CONFIG" = "0" ]; then
  # 已配置过且顶层 CMakeLists 未变：直接沿用缓存编译。
  echo "==> 检测到已有配置，跳过 configure（要重配请加 --clean）"
  # 未重配时也要把补丁指纹落盘：否则下次仍会判定为"变化"，
  # 每次都被强制重新 configure，反而拖慢增量构建。
  echo "$CUR_PATCH" > "$PATCH_STAMP_FILE"
  # 配置指纹同理：仅在缺失时补写（正常情况下它已与当前值一致）
  [ -f "$STAMP_FILE" ] || echo "$CUR_STAMP" > "$STAMP_FILE"
else
  if [ ! -f "$BUILD_DIR/CMakeCache.txt" ]; then
    echo "==> 首次 configure...（约 1~5 分钟，Windows 下 CMake 需逐个编译检查程序）"
  elif [ ! -f "$BUILD_DIR/Makefile" ]; then
    echo "==> 上次 configure 未完成（有 CMakeCache.txt 但无 Makefile），重新配置..."
  fi
  "$CMAKE_BIN" .. \
    -G "MinGW Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$MINGW_PREFIX" \
    -DCMAKE_CXX_FLAGS="-fpermissive -std=gnu++17 -Wno-deprecated -include cstdint" \
    -DCMAKE_MAKE_PROGRAM="mingw32-make" \
    -DBOOST_ROOT="$MINGW_PREFIX" 2>&1 | tee "$BUILD_DIR/cmake_config.log"
  RC=${PIPESTATUS[0]}   # 取 cmake 的退出码而非 tee 的
  if [ $RC -ne 0 ]; then
    echo ""
    echo "ERROR: cmake configure 失败（真正的错误往往被刷出屏幕，以下自动提取）"
    echo "==================== CMake Error 上下文 ===================="
    awk '/CMake Error/{c=15} c>0{print; c--}' "$BUILD_DIR/cmake_config.log" | head -80
    echo "============================================================"
    echo "把上面这段完整贴给助手即可定位。"
    exit 1
  fi
  # configure 成功后记录本次指纹，供下次比对
  echo "$CUR_STAMP" > "$STAMP_FILE"
  echo "$CUR_PATCH" > "$PATCH_STAMP_FILE"
fi

# ===== 5. 编译 =====
# 优先 mingw32-make，某些环境只装了 GNU make（不带前缀）
MAKE_BIN="mingw32-make"
if ! command -v "$MAKE_BIN" >/dev/null 2>&1; then
  MAKE_BIN="make"
  # 与 "MinGW Makefiles" 生成器配套的应是 mingw32-make。若回退到通用 make，
  # 可能因 make 版本/实现差异导致构建异常或极慢，这里显式告警并给出安装提示。
  echo "!! [make] 未找到 mingw32-make，已回退到 'make'。"
  echo "   本项目使用 -G \"MinGW Makefiles\"，建议安装配套的 mingw32-make："
  echo "     MSYS2: pacman -S mingw-w64-x86_64-make   （或 mingw-w64-ucrt-x86_64-make）"
  echo "   若 'make' 是 MSYS 的 make 而非 MinGW 版，可能构建失败。"
fi

echo "==> 开始编译（并行 -j$JOBS，首次约 20~40 分钟）..."
# 构建树自愈: 旧构建树若未包含 libssh2 子构建(早于子模块包解压时配置),
# 链接 IQmol.exe 会报 "No rule to make target 'modules/libssh2/src/libssh2.a'"。
# 判定标志: configure 生成阶段会为每个 target 写出
# modules/libssh2/CMakeFiles/libssh2_static.dir/build.make, 缺它即说明
# 构建树里没有 libssh2 target → touch 顶层 CMakeLists.txt 令 make 自动重配。
if [ -f "$BUILD_DIR/CMakeCache.txt" ] && [ -f "$BUILD_DIR/Makefile" ] \
   && [ ! -f "$BUILD_DIR/modules/libssh2/CMakeFiles/libssh2_static.dir/build.make" ]; then
  echo "==> 检测到构建树缺少 libssh2 子构建(旧配置遗留), 触发重新 configure(约 1~5 分钟)..."
  touch "$SRC_DIR/CMakeLists.txt"
fi
"$MAKE_BIN" -j"$JOBS" 2>&1 | tee "$BUILD_DIR/cmake_make.log"
RC=${PIPESTATUS[0]}
if [ $RC -ne 0 ]; then
  echo ""
  echo "ERROR: 编译失败（以下自动提取错误现场）"
  # 错误提取: 单一正则覆盖全部实测过的错误格式, 以后遇到新格式只需在此追加:
  #   error:                     gcc/g++/collect2; gfortran 的 Error: 靠 -i 大小写通吃
  #   CMake Error                构建期重配失败(CMake 的 Error 后无冒号)
  #   Configuring incomplete     重配失败汇总行
  #   No rule to make target     make 依赖缺失(子模块 target 未进构建树)
  #   process_begin/CreateProcess   MinGW make 找不到命令
  #   undefined reference|cannot find -l   链接错误
  # (make 汇总行 "Error N" 无冒号, 天然不匹配。)
  ERR_RE="error:|CMake Error|Configuring incomplete|No rule to make target|process_begin|CreateProcess|undefined reference|cannot find -l"
  MAKE_LOG="$BUILD_DIR/cmake_make.log"
  echo "==================== 错误现场(自动提取) ===================="
  grep -in "$ERR_RE" "$MAKE_LOG" | head -10
  echo "---- 失败目标链 ----"
  grep -n "recipe for target\|Error [0-9]" "$MAKE_LOG" | head -5
  echo "---- 首个错误前后文 ----"
  FIRST=$(grep -inm1 "$ERR_RE" "$MAKE_LOG" | cut -d: -f1)
  if [ -n "$FIRST" ]; then
    sed -n "$((FIRST>8?FIRST-8:1)),$((FIRST+15))p" "$MAKE_LOG"
  else
    echo "(未匹配到已知错误格式, 输出日志最后 50 行)"
    tail -50 "$MAKE_LOG"
  fi
  echo "============================================================"
  echo "把上面这段完整贴给助手即可定位。提示：直接重跑本脚本可续编（已完成的 .o 不会重编）。"
  exit 1
fi

echo "==> 构建完成"
EXE_FOUND=""
for cand in "$BUILD_DIR/bin/IQmol.exe" "$BUILD_DIR/IQmol.exe"; do
  if [ -f "$cand" ]; then EXE_FOUND="$cand"; break; fi
done
if [ -n "$EXE_FOUND" ]; then
  ls -la "$EXE_FOUND"
  echo ""
  echo "==================== 编译链接成功 ===================="
  echo "  可执行文件: $EXE_FOUND"
  echo ""
  echo "  下一步（运行前必须做一次，否则会缺 Qt 插件/资源无法启动）:"
  echo "    bash scripts/deploy_windows.sh"
  echo ""
  echo "  部署完成后启动:"
  echo "    cd \"$BUILD_DIR/bin\" && ./IQmol.exe"
  echo "======================================================"
else
  find "$BUILD_DIR" -maxdepth 3 -name "IQmol*.exe" 2>/dev/null || \
    echo "    未找到 IQmol.exe，请检查 build/ 下产物"
fi
