#!/usr/bin/env bash
#=============================================================================
# gen_control_channel_patch.sh —— 重新生成「功能补丁-控制通道.patch」
#
# 为什么要这个脚本
#   控制通道是本项目在汉化之后新增的自研功能，对 IQmolApplication.C/.h 等
#   上游文件做了增量修改。它一度不在任何迁移补丁里，导致「干净上游树重放」
#   路线会静默丢失整个控制通道，而 selfcheck 因为基线取自补丁清单也照样
#   报 100%——两个盲区叠加。现在控制通道有独立补丁，本脚本负责在控制代码
#   变更后刷新它。
#
# 基线
#   10c3398^（= efafef4）是「已完成汉化、尚无控制通道」的本地历史状态。
#   该 commit 之前这 6 个文件只有汉化改动；之后对它们的改动全部是控制通道
#   相关（feat(control)/fix(control)/perf(control)）。因此
#     git diff 10c3398^ HEAD -- <6 files>
#   就是一份纯净的、可独立重放的最新控制通道补丁。
#
# 用法
#   bash scripts/gen_control_channel_patch.sh           # 生成 + 自检
#   BASE=efafef4 bash scripts/gen_control_channel_patch.sh  # 显式指定基线
#=============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_DIR"

BASE="${BASE:-10c3398^}"
OUT="patches/功能补丁-控制通道.patch"

# 控制通道涉及的 6 个文件：4 个改动 + 2 个纯新增。
# 根 CMakeLists.txt 不在其中——它的改动属于构建层补丁（含 macOS 构建修复）。
FILES=(
  src/Main/CMakeLists.txt
  src/Main/ControlServer.C
  src/Main/ControlServer.h
  src/Main/IQmolApplication.C
  src/Main/IQmolApplication.h
  src/Main/MainWindow.h
)

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# 0. 前置检查：基线对象要存在
if ! git cat-file -e "${BASE}^{commit}" 2>/dev/null; then
  die "基线 commit $BASE 不存在（历史改写可能删除了它）；请设 BASE=<可用基线> 重跑。"
fi

# 1. 生成补丁
git diff "$BASE" HEAD -- "${FILES[@]}" > "$OUT"
echo "已生成 $OUT ($(wc -l < "$OUT") 行, $(grep -c '^diff --git' "$OUT") 个文件)"

# 2. 自检：确认补丁终点 blob 与 HEAD 一致（防止漏文件或混入无关改动）
echo "校验补丁终点与 HEAD blob："
ok=1
for f in "${FILES[@]}"; do
  head_blob="$(git rev-parse "HEAD:$f" | cut -c1-7)"
  # 补丁里该文件最后一个 index 行的终点 hash
  patch_blob="$(awk -v p="$f" '
     $0 == "diff --git a/"p" b/"p {inf=1; next}
     inf && /^index / {split($2,a,/\.\./); print substr(a[2],1,7); exit}
  ' "$OUT")"
  if [ "$head_blob" = "$patch_blob" ]; then
    echo "  OK   $f  $head_blob"
  else
    echo "  FAIL $f  HEAD=$head_blob patch=$patch_blob"
    ok=0
  fi
done
[ "$ok" = "1" ] || die "补丁终点与 HEAD 不一致，请检查。"

# 3. 自检：在临时树上验证 git apply 可干净应用且结果与 HEAD 逐文件一致
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for f in "${FILES[@]}"; do
  if git cat-file -e "$BASE:$f" 2>/dev/null; then
    mkdir -p "$TMP/$(dirname "$f")"
    git show "$BASE:$f" > "$TMP/$f"
  fi
done
( cd "$TMP" && git init -q && git apply --check "$OLDPWD/$OUT" ) \
  || die "git apply --check 失败：补丁与基线不吻合。"
( cd "$TMP" && git apply "$OLDPWD/$OUT" ) \
  || die "git apply 失败。"
for f in "${FILES[@]}"; do
  diff -q <(git show "HEAD:$f") "$TMP/$f" >/dev/null 2>&1 \
    || die "apply 结果与 HEAD 不一致：$f"
done
echo "自检通过：补丁可干净应用，结果与 HEAD 逐文件一致。"
echo "记得把重新生成的补丁与 meta.json 一并提交。"
