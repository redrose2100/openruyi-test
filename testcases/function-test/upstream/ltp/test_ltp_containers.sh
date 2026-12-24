#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'containers': namespace and container isolation
# @TC     : TC-FT-UPSTREAM-LTP-CONTAINERS

EXECUTE_T="45m"
LTP_GROUP="containers"
LTP_SUITE_TIMEOUT="40m"
LTP_REQUIRED_CMDS="unshare mount"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
