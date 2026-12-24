#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'kernel_misc': kmsg, RTC, zram and ASLR behavior
# @TC     : TC-FT-UPSTREAM-LTP-KERNEL-MISC

EXECUTE_T="30m"
LTP_GROUP="kernel_misc"
LTP_SUITE_TIMEOUT="25m"
LTP_REQUIRED_CMDS="lsmod"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
