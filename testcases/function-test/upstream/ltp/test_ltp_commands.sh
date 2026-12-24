#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : upstream LTP group 'commands': tar, gzip, mkfs and other CLI behavior
# @TC     : TC-FT-UPSTREAM-LTP-COMMANDS

EXECUTE_T="30m"
LTP_GROUP="commands"
LTP_SUITE_TIMEOUT="25m"
LTP_REQUIRED_CMDS="ar ld nm file tar cpio unzip gzip which mkfs.minix mkfs.vfat mkfs.ntfs gdb"

source "${OET_PATH}/testcases/function-test/upstream/lib/ltp_case.sh"

main "$@"
