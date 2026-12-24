#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'fs': filesystem syscall and stress behavior
# @TC     : TC-FT-UPSTREAM-LTP-FS

EXECUTE_T="60m"
LTP_GROUP="fs"
LTP_SUITE_TIMEOUT="55m"
LTP_REQUIRED_CMDS="mkfs.ext4 mkfs.xfs mkfs.btrfs mksquashfs xorrisofs losetup"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
