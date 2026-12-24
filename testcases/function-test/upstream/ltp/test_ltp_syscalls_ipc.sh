#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'syscalls-ipc': System V and POSIX IPC syscalls
# @TC     : TC-FT-UPSTREAM-LTP-IPC

EXECUTE_T="25m"
LTP_GROUP="syscalls-ipc"
LTP_SUITE_TIMEOUT="20m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
