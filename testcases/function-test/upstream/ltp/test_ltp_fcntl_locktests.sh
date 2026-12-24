#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'fcntl-locktests': POSIX record locking
# @TC     : TC-FT-UPSTREAM-LTP-FCNTL-LOCK

EXECUTE_T="10m"
LTP_GROUP="fcntl-locktests"
LTP_SUITE_TIMEOUT="5m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
