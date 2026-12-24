#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'fs_perms_simple': file permission semantics
# @TC     : TC-FT-UPSTREAM-LTP-FS-PERMS

EXECUTE_T="20m"
LTP_GROUP="fs_perms_simple"
LTP_SUITE_TIMEOUT="15m"
LTP_REQUIRED_CMDS="su"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
