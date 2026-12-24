#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'mm': memory management syscall behavior
# @TC     : TC-FT-UPSTREAM-LTP-MM

EXECUTE_T="60m"
LTP_GROUP="mm"
LTP_SUITE_TIMEOUT="55m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
