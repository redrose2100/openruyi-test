#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'crypto': kernel crypto API and AF_ALG behavior
# @TC     : TC-FT-UPSTREAM-LTP-CRYPTO

EXECUTE_T="15m"
LTP_GROUP="crypto"
LTP_SUITE_TIMEOUT="10m"
LTP_REQUIRED_CMDS=""

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
