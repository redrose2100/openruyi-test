#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : storage-multi: a failed RAID1 member re-adds and the array rebuilds to healthy
# @TC     : TC-FT-STOM-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_04_raid1_rebuild"
RROOT="/tmp/ft_stom_04_remote"
MD="oeft_m04"

function md_sys() {
    local real
    real=$(readlink -f "$1" 2>/dev/null)
    printf '/sys/block/%s' "${real##*/}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mdadm losetup truncate
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "true" >"${TEST_DIR}.reach" 2>&1 || {
        LOG_ERROR "Precondition failed: node2 unreachable: $(tr '\n' ' ' <"${TEST_DIR}.reach")"
        exit 1
    }
    rm -f "${TEST_DIR}.reach"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    DNF_INSTALL mdadm >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm"; exit 1; }
    DNF_INSTALL mdadm 2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm on node 2"; exit 1; }
    tmp_disk 64M m04a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m04b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    P_SSH_CMD --node 2 --cmd "mkdir -p ${RROOT}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=1 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >/dev/null 2>&1
    create_rc=$?
    mdadm "/dev/md/${MD}" --fail "${L2}" --remove "${L2}" >/dev/null 2>&1
    degraded=$(cat "$(md_sys "/dev/md/${MD}")/md/degraded" 2>/dev/null)
    mdadm --add "/dev/md/${MD}" "${L2}" >"${TEST_DIR}/readd.log" 2>&1
    add_rc=$?
    # 64M 阵列重建是秒级；给 90s 上限，超时即判失败而不是无限等。
    recovered="no"
    for _try in $(seq 1 90); do
        state=$(cat "$(md_sys "/dev/md/${MD}")/md/degraded" 2>/dev/null)
        if [ "${state}" = "0" ] && [ "${degraded}" = "1" ]; then
            recovered="yes"
            break
        fi
        sleep 1
    done
    LOG_INFO "create=${create_rc} degraded_after_fail=${degraded} add=${add_rc} recovered=${recovered}"

    assert_eq "create=${create_rc} failed_member=${degraded} add=${add_rc} rebuilt=${recovered}" \
        "create=0 failed_member=1 add=0 rebuilt=yes" \
        "re-adding ${L2} must bring the RAID1 back to degraded=0 within 90s"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
