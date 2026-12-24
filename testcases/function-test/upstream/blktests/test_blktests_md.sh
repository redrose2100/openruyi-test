#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'md': software RAID on loop devices
# @TC     : TC-FT-UPSTREAM-BLKTESTS-MD

EXECUTE_T="25m"
BLKTESTS_GROUP="md"
BLKTESTS_MODULES="md-mod"
BLKTESTS_REQUIRED_CMDS="mdadm"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
