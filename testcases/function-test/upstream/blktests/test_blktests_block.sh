#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'block': generic block layer on loop devices
# @TC     : TC-FT-UPSTREAM-BLKTESTS-BLOCK

EXECUTE_T="45m"
BLKTESTS_GROUP="block"
BLKTESTS_MODULES=""
BLKTESTS_REQUIRED_CMDS="losetup fio"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
