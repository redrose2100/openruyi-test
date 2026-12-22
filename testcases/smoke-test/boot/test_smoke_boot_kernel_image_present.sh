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

# A BLS loader entry names its payload relative to the ESP root, while the running
# system sees the ESP mounted at /boot/efi. A payload already spelled /boot/...
# is used as is; anything else (empty, relative) resolves to nothing.
function esp_path() {
    case "$1" in
        /boot/*) printf '%s' "$1" ;;
        /*) printf '/boot/efi%s' "$1" ;;
    esac
}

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
    # 镜像不一定平铺在 /boot 下：loader entry 才是权威指针，先按 entry 的 efi=（其次
    # linux=）解析出 ESP 上的真实路径，再连同平铺路径与统一内核镜像(UKI)一起探测。
    boot_entry=$(ls /boot/efi/loader/entries/*"${krel}"*.conf 2>/dev/null | head -n 1)
    boot_target=""
    if [ -n "${boot_entry}" ]; then
        boot_target=$(awk '{sub(/^[[:space:]]+/, "")} $1 == "efi" {print $2; exit}' "${boot_entry}")
        if [ -z "${boot_target}" ]; then
            boot_target=$(awk '{sub(/^[[:space:]]+/, "")} $1 == "linux" {print $2; exit}' "${boot_entry}")
        fi
    fi
    boot_image=$(esp_path "${boot_target}")
    candidates=("/boot/vmlinuz-${krel}" "/boot/Image-${krel}" "/boot/Image" "/boot/vmlinuz")
    if [ -n "${boot_target}" ]; then
        candidates+=("${boot_image}" "/boot/efi${boot_target}" "/boot${boot_target}")
    fi
    shopt -s nullglob
    candidates+=(/boot/efi/EFI/Linux/*"${krel}"*.efi)
    shopt -u nullglob
    image=""
    for candidate in "${candidates[@]}"; do
        if [ -s "${candidate}" ]; then
            image="${candidate}"
            break
        fi
    done
    modules=$(find "${moddir}/kernel" -name '*.ko*' 2>/dev/null | wc -l)

    test -d "${moddir}" && test -n "${image}" && test "${modules}" -ge 1
    CHECK_RESULT $? 0 0 "内核 ${krel} 应有 boot 镜像与已安装模块, 实际: image='${image:-none}' entry='${boot_entry}' target='${boot_target}' candidates=[$(printf '%s ' "${candidates[@]}")] moddir=$(test -d "${moddir}" && echo present || echo absent) modules=${modules}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
