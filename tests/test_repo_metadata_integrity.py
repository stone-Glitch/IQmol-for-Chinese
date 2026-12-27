#!/usr/bin/env python3
"""仓库元数据完整性测试（ctest 门禁）。

校验：
  - submodules-package/MANIFEST.json 合法，9 个子模块 commit 为 40 位十六进制，
    且与 git ls-tree 的 gitlink 一致（git 不可用或非仓库时跳过该比对并提示）
  - patches/*.meta.json 全部为合法 JSON
  - submodules-package/SHA256SUMS.txt 每行格式合法且对应文件存在
  - 关键发布/构建脚本存在且非空
  - scripts/*.sh 通过 bash -n 语法检查（bash 不可用时跳过并提示）

用法: python3 tests/test_repo_metadata_integrity.py <repo_root>
退出码: 0 通过, 1 失败
"""

import glob
import json
import os
import re
import shutil
import subprocess
import sys

SUMS_LINE_RE = re.compile(r"^[0-9a-f]{64}  \S+$")
COMMIT_RE = re.compile(r"^[0-9a-f]{40}$")
REQUIRED_SCRIPTS = [
    "scripts/build_windows.sh",
    "scripts/deploy_windows.sh",
    "scripts/package_windows.sh",
    "scripts/package_linux.sh",
    "scripts/package_linux_deb.sh",
    "scripts/migrate_to_upstream.sh",
    "scripts/iqmol_control_smoke.py",
]


def fail(msg, problems):
    print("FAIL: " + msg)
    for p in problems[:30]:
        print("  - " + str(p))
    sys.exit(1)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    )
    problems = []
    notes = []

    # 1. MANIFEST.json 与 gitlink
    manifest_path = os.path.join(root, "submodules-package", "MANIFEST.json")
    if not os.path.isfile(manifest_path):
        fail("缺少 submodules-package/MANIFEST.json", [manifest_path])
    try:
        with open(manifest_path, "r", encoding="utf-8") as fh:
            manifest = json.load(fh)
    except json.JSONDecodeError as exc:
        fail("MANIFEST.json 不是合法 JSON", [str(exc)])

    entries = manifest.get("submodules", [])
    if len(entries) != 9:
        problems.append("MANIFEST.json 子模块数量为 %d，期望 9" % len(entries))
    manifest_map = {}
    for item in entries:
        path = item.get("path", "")
        commit = item.get("commit", "")
        if not path.startswith("modules/"):
            problems.append("MANIFEST 条目 path 不合法：%r" % path)
        if not COMMIT_RE.match(commit):
            problems.append("MANIFEST 条目 commit 不合法：%s -> %r" % (path, commit))
        manifest_map[path] = commit

    if shutil.which("git") and os.path.isdir(os.path.join(root, ".git")):
        proc = subprocess.run(
            ["git", "-C", root, "ls-tree", "HEAD", "modules/"],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            problems.append("git ls-tree 执行失败：%s" % proc.stderr.strip()[:200])
        else:
            gitlinks = {}
            for line in proc.stdout.splitlines():
                parts = line.split("\t", 1)
                if len(parts) != 2:
                    continue
                meta = parts[0].split()
                if len(meta) >= 3 and meta[0] == "160000":
                    gitlinks[parts[1]] = meta[2]
            if gitlinks != manifest_map:
                only_git = sorted(set(gitlinks) - set(manifest_map))
                only_manifest = sorted(set(manifest_map) - set(gitlinks))
                diff = sorted(
                    p for p in set(gitlinks) & set(manifest_map) if gitlinks[p] != manifest_map[p]
                )
                problems.append(
                    "gitlink 与 MANIFEST 不一致：仅 git %s / 仅 manifest %s / commit 不同 %s"
                    % (only_git, only_manifest, diff)
                )
    else:
        notes.append("git 不可用或非仓库，跳过 gitlink 比对")

    # 2. patches/*.meta.json
    for meta_path in sorted(glob.glob(os.path.join(root, "patches", "*.meta.json"))):
        try:
            with open(meta_path, "r", encoding="utf-8") as fh:
                json.load(fh)
        except json.JSONDecodeError as exc:
            problems.append("%s 不是合法 JSON：%s" % (os.path.basename(meta_path), exc))

    # 3. 离线包校验和格式与文件存在性
    sums_path = os.path.join(root, "submodules-package", "SHA256SUMS.txt")
    if not os.path.isfile(sums_path):
        problems.append("缺少 submodules-package/SHA256SUMS.txt")
    else:
        with open(sums_path, "r", encoding="utf-8") as fh:
            lines = [ln.rstrip("\n") for ln in fh if ln.strip()]
        if len(lines) < 5:
            problems.append("SHA256SUMS.txt 条目过少：%d" % len(lines))
        for ln in lines:
            if not SUMS_LINE_RE.match(ln):
                problems.append("SHA256SUMS.txt 行格式不合法：%r" % ln)
                continue
            name = ln.split("  ", 1)[1]
            if not os.path.isfile(os.path.join(root, "submodules-package", name)):
                problems.append("SHA256SUMS.txt 指向的离线包不存在：%s" % name)

    # 4. 关键脚本存在且非空
    for rel in REQUIRED_SCRIPTS:
        full = os.path.join(root, rel)
        if not (os.path.isfile(full) and os.path.getsize(full) > 0):
            problems.append("关键脚本缺失或为空：%s" % rel)

    # 5. shell 脚本语法
    bash = shutil.which("bash")
    if bash:
        for sh_path in sorted(glob.glob(os.path.join(root, "scripts", "*.sh"))):
            proc = subprocess.run([bash, "-n", sh_path], capture_output=True, text=True)
            if proc.returncode != 0:
                problems.append(
                    "bash -n 失败：%s — %s"
                    % (os.path.basename(sh_path), proc.stderr.strip()[:200])
                )
    else:
        notes.append("bash 不可用，跳过脚本语法检查")

    if problems:
        fail("仓库元数据检查未通过", problems)

    print(
        "PASS: repo_metadata_integrity — MANIFEST/补丁元数据/离线包校验和/脚本语法均通过"
        + ("（%s）" % "；".join(notes) if notes else "")
    )


if __name__ == "__main__":
    main()
