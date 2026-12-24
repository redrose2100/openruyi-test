#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream blktests group 'throtl': blk-throttle with null_blk and scsi_debug
# @TC     : TC-FT-UPSTREAM-BLKTESTS-THROTL

EXECUTE_T="30m"
BLKTESTS_GROUP="throtl"
BLKTESTS_MODULES="null_blk scsi_debug"
BLKTESTS_REQUIRED_CMDS="bc"

source "${OET_PATH}/testcases/function-test/upstream/lib/blktests_case.sh"

main "$@"
