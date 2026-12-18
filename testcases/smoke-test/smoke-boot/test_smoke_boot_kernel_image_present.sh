#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: the running kernel has a /boot image and its module tree
# @TC        :   TC-SMOKE-BOOT-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_kernel_image_present"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    krel=$(uname -r)
    moddir="/lib/modules/${krel}"
    image=""
    for candidate in "/boot/vmlinuz-${krel}" "/boot/Image-${krel}" "/boot/Image" "/boot/vmlinuz"; do
        if [ -s "${candidate}" ]; then
            image="${candidate}"
            break
        fi
    done
    modules=$(find "${moddir}/kernel" -name '*.ko*' 2>/dev/null | wc -l)

    test -d "${moddir}" && test -n "${image}" && test "${modules}" -ge 1
    CHECK_RESULT $? 0 0 "内核 ${krel} 应有 /boot 镜像与已安装模块, 实际: image='${image:-none}' moddir=$(test -d "${moddir}" && echo present || echo absent) modules=${modules}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
