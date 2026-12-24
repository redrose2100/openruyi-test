#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'sched': scheduler and priority behavior
# @TC     : TC-FT-UPSTREAM-LTP-SCHED

EXECUTE_T="25m"
LTP_GROUP="sched"
LTP_SUITE_TIMEOUT="20m"
LTP_REQUIRED_CMDS="awk"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
