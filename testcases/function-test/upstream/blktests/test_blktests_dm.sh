#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'dm': device mapper on loop devices
# @TC     : TC-FT-UPSTREAM-BLKTESTS-DM

EXECUTE_T="15m"
BLKTESTS_GROUP="dm"
BLKTESTS_MODULES="dm-mod"
BLKTESTS_REQUIRED_CMDS="dmsetup"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
