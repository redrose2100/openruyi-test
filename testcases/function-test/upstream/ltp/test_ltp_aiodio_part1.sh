#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'ltp-aiodio.part1': async and direct I/O, part 1
# @TC     : TC-FT-UPSTREAM-LTP-AIODIO1

EXECUTE_T="40m"
LTP_GROUP="ltp-aiodio.part1"
LTP_SUITE_TIMEOUT="35m"
LTP_REQUIRED_CMDS="mount"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
