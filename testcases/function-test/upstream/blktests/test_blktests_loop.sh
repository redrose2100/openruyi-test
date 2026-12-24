#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'loop': loop driver behavior
# @TC     : TC-FT-UPSTREAM-BLKTESTS-LOOP

EXECUTE_T="20m"
BLKTESTS_GROUP="loop"
BLKTESTS_MODULES=""
BLKTESTS_REQUIRED_CMDS="losetup"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
