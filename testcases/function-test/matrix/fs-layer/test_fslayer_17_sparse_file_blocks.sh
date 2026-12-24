#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : fs-layer 17: a sparse 64M file keeps a small block count and reports the hole
# @TC     : TC-FT-FSLAYER-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_overlay.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_fslayer_17"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools truncate du stat dd
    w5_imgfs_up fs17 64M
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sparse="${W5_FS_MNT}/sparse.bin"
    truncate -s 64M "${sparse}"
    dd if=/dev/zero of="${sparse}" bs=4096 count=1 conv=notrunc status=none
    sync
    apparent=$(du -k --apparent-size "${sparse}" 2>/dev/null | awk '{print $1}')
    blocks=$(du -k "${sparse}" 2>/dev/null | awk '{print $1}')
    seek=$(python3 -c 'import os,sys
fd = os.open(sys.argv[1], os.O_RDONLY)
try:
    print("data=%d hole=%d" % (os.lseek(fd, 0, os.SEEK_DATA), os.lseek(fd, 0, os.SEEK_HOLE)))
finally:
    os.close(fd)' "${sparse}" 2>&1)
    compact="no"
    [ -n "${blocks}" ] && [ "${blocks}" -lt 1024 ] 2>/dev/null && compact="yes"
    LOG_INFO "apparent_kb=${apparent:-<none>} alloc_kb=${blocks:-<none>} seek='${seek}'"

    assert_eq "apparent_kb=${apparent:-<none>} alloc_kb_under_1M=${compact} seek='${seek}'" \
        "apparent_kb=65536 alloc_kb_under_1M=yes seek='data=0 hole=4096'" \
        "a 64M file with 4K written must allocate under 1M and report the hole right after the data"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_fs_down
    LOG_INFO "End to restore the test environment."
}

main "$@"
