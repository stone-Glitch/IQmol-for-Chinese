#!/usr/bin/env python3
"""翻译文件完整性测试（ctest 门禁）。

校验 translations/zh_CN.ts：
  - 可解析为 XML，根元素为 <TS>
  - 消息条目数不低于下限（防止误删导致「0 未译」假象）
  - 不存在 unfinished / vanished / 空译文
  - 每条消息的 %n / %N 占位符在原文与译文中完全一致
  - translations/zh_CN.qm 存在且非空

用法: python3 tests/test_i18n_integrity.py <repo_root>
退出码: 0 通过, 1 失败
"""

import os
import re
import sys
import xml.etree.ElementTree as ET

MIN_MESSAGES = 2000
PLACEHOLDER_RE = re.compile(r"%(n|\d+)")


def fail(msg, problems):
    print("FAIL: " + msg)
    for p in problems[:30]:
        print("  - " + str(p))
    if len(problems) > 30:
        print("  ... 共 %d 项" % len(problems))
    sys.exit(1)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    )
    ts_path = os.path.join(root, "translations", "zh_CN.ts")
    if not os.path.isfile(ts_path):
        fail("缺少 translations/zh_CN.ts", [ts_path])

    try:
        tree = ET.parse(ts_path)
    except ET.ParseError as exc:
        fail("zh_CN.ts 不是合法 XML", [str(exc)])

    root_el = tree.getroot()
    if root_el.tag != "TS":
        fail("根元素不是 <TS>", [root_el.tag])

    messages = list(root_el.iter("message"))
    if len(messages) < MIN_MESSAGES:
        fail("消息条目数低于下限", ["%d < %d" % (len(messages), MIN_MESSAGES)])

    unfinished = []
    empty = []
    vanished = []
    placeholder_mismatch = []
    malformed = []

    for msg in messages:
        src = msg.find("source")
        tr = msg.find("translation")
        if src is None or tr is None:
            malformed.append("条目缺少 source 或 translation")
            continue
        source = "".join(src.itertext())
        tr_type = tr.get("type")
        if tr_type == "unfinished":
            unfinished.append(source[:60])
            continue
        if tr_type == "vanished":
            vanished.append(source[:60])
            continue
        target = "".join(tr.itertext())
        if source.strip() and not target.strip():
            empty.append(source[:60])
            continue
        src_ph = sorted(PLACEHOLDER_RE.findall(source))
        dst_ph = sorted(PLACEHOLDER_RE.findall(target))
        if src_ph != dst_ph:
            placeholder_mismatch.append(
                "%r 占位符不一致：原文 %s / 译文 %s" % (source[:50], src_ph, dst_ph)
            )

    problems = []
    if malformed:
        problems.append("结构异常 %d 处：%s" % (len(malformed), malformed[:3]))
    if unfinished:
        problems.append("unfinished %d 条：%s" % (len(unfinished), unfinished[:5]))
    if empty:
        problems.append("空译文 %d 条：%s" % (len(empty), empty[:5]))
    if vanished:
        problems.append("vanished %d 条：%s" % (len(vanished), vanished[:5]))
    if placeholder_mismatch:
        problems.append(
            "占位符不一致 %d 条：%s" % (len(placeholder_mismatch), placeholder_mismatch[:5])
        )
    if problems:
        fail("翻译完整性检查未通过", problems)

    qm_path = os.path.join(root, "translations", "zh_CN.qm")
    if not (os.path.isfile(qm_path) and os.path.getsize(qm_path) > 0):
        fail("translations/zh_CN.qm 缺失或为空", [qm_path])

    contexts = len(list(root_el.iter("context")))
    print(
        "PASS: i18n_ts_integrity — %d 条译文 / %d 个 context，unfinished=0，"
        "空译文=0，占位符一致，zh_CN.qm=%d B"
        % (len(messages), contexts, os.path.getsize(qm_path))
    )


if __name__ == "__main__":
    main()
