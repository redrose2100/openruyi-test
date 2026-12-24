#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'numa': NUMA policy and memory placement
# @TC     : TC-FT-UPSTREAM-LTP-NUMA

EXECUTE_T="20m"
LTP_GROUP="numa"
LTP_SUITE_TIMEOUT="15m"
LTP_REQUIRED_CMDS="numactl"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
