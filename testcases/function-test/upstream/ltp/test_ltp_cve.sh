#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'cve': regression tests for published kernel CVEs
# @TC     : TC-FT-UPSTREAM-LTP-CVE

EXECUTE_T="45m"
LTP_GROUP="cve"
LTP_SUITE_TIMEOUT="40m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
