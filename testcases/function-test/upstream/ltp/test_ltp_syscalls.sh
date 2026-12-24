#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'syscalls': the syscall group, timer and clock tests included
# @TC     : TC-FT-UPSTREAM-LTP-SYSCALLS

EXECUTE_T="180m"
LTP_GROUP="syscalls"
LTP_SUITE_TIMEOUT="170m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
