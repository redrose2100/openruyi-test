#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'blktrace': block tracepoints and blktrace CLI
# @TC     : TC-FT-UPSTREAM-BLKTESTS-BLKTRACE

EXECUTE_T="15m"
BLKTESTS_GROUP="blktrace"
BLKTESTS_MODULES=""
BLKTESTS_REQUIRED_CMDS="blktrace blkparse"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
