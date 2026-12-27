# 真实测试注册（2026-12-27 替换原占位文件）
#
# 背景：原文件仅有一行注释占位，导致 tests/ 下 0 个 add_test() 注册，
# Ubuntu CI 的 `ctest` 在「Total Tests: 0」时仍返回 0——门禁空跑通过。
# 现注册三个确定性测试（纯 Python 标准库，跨 Linux/macOS/Windows）：
#   - i18n_ts_integrity        翻译文件完整性（未译/空译文/占位符/qm 产物）
#   - control_channel_contract 控制通道 13 命令白名单与实现、冒烟、文档一致
#   - repo_metadata_integrity  子模块清单、补丁元数据、离线包校验和与脚本语法
#
# 注意：ctest 在 build/ 目录运行，故源码根以参数传入。

find_package(Python3 COMPONENTS Interpreter REQUIRED)

set(IQMOL_TEST_ROOT "${CMAKE_SOURCE_DIR}")

add_test(
  NAME i18n_ts_integrity
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/test_i18n_integrity.py" "${IQMOL_TEST_ROOT}"
)

add_test(
  NAME control_channel_contract
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/test_control_channel_contract.py" "${IQMOL_TEST_ROOT}"
)

add_test(
  NAME repo_metadata_integrity
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/test_repo_metadata_integrity.py" "${IQMOL_TEST_ROOT}"
)
