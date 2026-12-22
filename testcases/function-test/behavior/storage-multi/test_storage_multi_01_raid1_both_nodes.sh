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
# @Desc   : storage-multi: RAID1 over two loops assembles on both nodes (two machines)
# @TC     : TC-FT-STOM-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_stom_01_raid1_both"
RROOT="/tmp/ft_stom_01_remote"
MD="oeft_m01"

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
        LOG_ERROR "Precondition failed: NODE2_IPV4=${NODE2_IPV4} configured but P_SSH_CMD --node 2 failed: $(tr '\n' ' ' <"${TEST_DIR}.reach")"
        exit 1
    }
    rm -f "${TEST_DIR}.reach"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    DNF_INSTALL mdadm >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm locally"; exit 1; }
    DNF_INSTALL mdadm 2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm on node 2"; exit 1; }

    tmp_disk 64M m01a || { LOG_ERROR "Precondition failed: cannot create image 1"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f returned empty locally"
    fi
    L1=${LOOP_DEV}
    tmp_disk 64M m01b || { LOG_ERROR "Precondition failed: cannot create image 2"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "second losetup -f returned empty locally"
    fi
    L2=${LOOP_DEV}

    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; truncate -s 64M ${RROOT}/d1.img; losetup --show -f ${RROOT}/d1.img" \
        >"${TEST_DIR}/r1.out" 2>&1
    P_SSH_CMD --node 2 --cmd "set -e; truncate -s 64M ${RROOT}/d2.img; losetup --show -f ${RROOT}/d2.img" \
        >"${TEST_DIR}/r2.out" 2>&1
    R1=$(tail -n 1 "${TEST_DIR}/r1.out")
    R2=$(tail -n 1 "${TEST_DIR}/r2.out")
    case "${R1}:${R2}" in
    /dev/loop*:/dev/loop*) ;;
    *)
        LOG_ERROR "Precondition failed: remote loop setup failed (r1='${R1}' r2='${R2}') out=$(tr '\n' ' ' <"${TEST_DIR}/r1.out")"
        exit 1
        ;;
    esac
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=1 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >"${TEST_DIR}/local_md.log" 2>&1
    local_rc=$?
    local_degraded=$(cat "$(md_sys "/dev/md/${MD}")/md/degraded" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "set -e; mdadm --create /dev/md/${MD} --run --name=${MD} --level=1 --raid-devices=2 --assume-clean ${R1} ${R2} >/dev/null 2>&1; cat /sys/block/\$(basename \$(readlink -f /dev/md/${MD}))/md/degraded" \
        >"${TEST_DIR}/remote_md.out" 2>&1
    remote_rc=$?
    remote_degraded=$(tail -n 1 "${TEST_DIR}/remote_md.out")

    assert_eq "local_rc=${local_rc} local_degraded=${local_degraded:-<none>} remote_rc=${remote_rc} remote_degraded=${remote_degraded:-<none>}" \
        "local_rc=0 local_degraded=0 remote_rc=0 remote_degraded=0" \
        "RAID1 over two loop disks must assemble healthy on node1 and node2"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "mdadm --stop /dev/md/${MD} >/dev/null 2>&1; losetup -d ${R1} >/dev/null 2>&1; losetup -d ${R2} >/dev/null 2>&1; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
