#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'ltp-aiodio.part2': async and direct I/O, part 2
# @TC     : TC-FT-UPSTREAM-LTP-AIODIO2

EXECUTE_T="30m"
LTP_GROUP="ltp-aiodio.part2"
LTP_SUITE_TIMEOUT="25m"
LTP_REQUIRED_CMDS="mount"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
