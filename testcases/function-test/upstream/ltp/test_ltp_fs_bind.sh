#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'fs_bind': bind mount and mount namespace behavior
# @TC     : TC-FT-UPSTREAM-LTP-FS-BIND

EXECUTE_T="30m"
LTP_GROUP="fs_bind"
LTP_SUITE_TIMEOUT="25m"
LTP_REQUIRED_CMDS="mount unshare"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
