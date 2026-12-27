#!/usr/bin/env python3
"""控制通道契约测试（ctest 门禁）。

校验控制通道的 13 个命令在四处保持一致，防止只改一处导致协议漂移：
  1. src/Main/ControlServer.C 的命令白名单
  2. src/Main/IQmolApplication.C 的命令实现分派
  3. scripts/iqmol_control_smoke.py 的冒烟覆盖（且脚本语法可编译）
  4. docs/控制通道/控制通道集成说明.md 的文档说明

用法: python3 tests/test_control_channel_contract.py <repo_root>
退出码: 0 通过, 1 失败
"""

import os
import py_compile
import re
import sys
import tempfile

EXPECTED_COMMANDS = {
    "ping",
    "load",
    "state",
    "play",
    "pause",
    "stop",
    "frame",
    "surface",
    "listSurfaces",
    "snapshot",
    "clear",
    "render",
    "movie",
}


def fail(msg, problems):
    print("FAIL: " + msg)
    for p in problems[:30]:
        print("  - " + str(p))
    sys.exit(1)


def read_text(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read()


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    )
    server_c = os.path.join(root, "src", "Main", "ControlServer.C")
    app_c = os.path.join(root, "src", "Main", "IQmolApplication.C")
    smoke_py = os.path.join(root, "scripts", "iqmol_control_smoke.py")
    doc_md = os.path.join(root, "docs", "控制通道", "控制通道集成说明.md")

    for path in (server_c, app_c, smoke_py, doc_md):
        if not os.path.isfile(path):
            fail("缺少文件", [path])

    server_text = read_text(server_c)
    # 白名单块以 return cmds; 结束；块内注释含分号（如 `{n: int, track: int};`），
    # 故先剥离行注释再做提取，避免被注释里的分号截断。
    match = re.search(
        r"static const QSet<QString> cmds\s*=\s*QSet<QString>\(\)(.*?)return cmds;",
        server_text,
        re.S,
    )
    if not match:
        fail("无法在 ControlServer.C 定位命令白名单", [])

    block = re.sub(r"//[^\n]*", "", match.group(1))
    whitelist = set(re.findall(r'<<\s*"([^"]+)"', block))
    problems = []
    if whitelist != EXPECTED_COMMANDS:
        problems.append(
            "白名单与契约不一致：缺 %s / 多 %s"
            % (sorted(EXPECTED_COMMANDS - whitelist), sorted(whitelist - EXPECTED_COMMANDS))
        )

    app_text = read_text(app_c)
    implemented = set(re.findall(r'cmd\s*==\s*"([^"]+)"', app_text))
    missing_impl = sorted(whitelist - implemented)
    if missing_impl:
        problems.append("命令白名单中有未在 IQmolApplication.C 实现的命令：%s" % missing_impl)

    smoke_text = read_text(smoke_py)
    missing_smoke = sorted(c for c in whitelist if '"%s"' % c not in smoke_text)
    if missing_smoke:
        problems.append("冒烟脚本未覆盖命令：%s" % missing_smoke)

    try:
        with tempfile.TemporaryDirectory() as tmp:
            py_compile.compile(smoke_py, cfile=os.path.join(tmp, "smoke.pyc"), doraise=True)
    except py_compile.PyCompileError as exc:
        problems.append("冒烟脚本语法错误：%s" % exc)

    doc_text = read_text(doc_md)
    missing_doc = sorted(c for c in whitelist if c not in doc_text)
    if missing_doc:
        problems.append("文档未记录命令：%s" % missing_doc)

    if problems:
        fail("控制通道契约检查未通过", problems)

    print(
        "PASS: control_channel_contract — %d 个命令在源码/白名单/冒烟/文档四处一致"
        % len(whitelist)
    )


if __name__ == "__main__":
    main()
