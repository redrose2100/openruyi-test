#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'dio': direct I/O behavior on filesystems
# @TC     : TC-FT-UPSTREAM-LTP-DIO

EXECUTE_T="30m"
LTP_GROUP="dio"
LTP_SUITE_TIMEOUT="25m"
LTP_REQUIRED_CMDS="mount"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
