#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'zbd': zoned block devices via null_blk
# @TC     : TC-FT-UPSTREAM-BLKTESTS-ZBD

EXECUTE_T="30m"
BLKTESTS_GROUP="zbd"
BLKTESTS_MODULES="null_blk"
BLKTESTS_REQUIRED_CMDS="blkzone"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
