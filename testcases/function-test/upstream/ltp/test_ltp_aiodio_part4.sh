#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'ltp-aiodio.part4': async and direct I/O, part 4
# @TC     : TC-FT-UPSTREAM-LTP-AIODIO4

EXECUTE_T="15m"
LTP_GROUP="ltp-aiodio.part4"
LTP_SUITE_TIMEOUT="10m"
LTP_REQUIRED_CMDS="mount"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
