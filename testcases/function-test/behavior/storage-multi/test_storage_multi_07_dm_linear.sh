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
# @Desc   : storage-multi: dm-linear concatenates two disks on both nodes with summed capacity
# @TC     : TC-FT-STOM-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_stom_07_dm_linear"
RROOT="/tmp/ft_stom_07_remote"
DM="oeft_lin"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dmsetup blockdev losetup truncate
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
    dmsetup remove "${DM}" >/dev/null 2>&1
    tmp_disk 64M lin1 || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M lin2 || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; dmsetup remove ${DM} >/dev/null 2>&1 || true; truncate -s 64M ${RROOT}/d1.img; losetup --show -f ${RROOT}/d1.img" >"${TEST_DIR}/r1.out" 2>&1
    P_SSH_CMD --node 2 --cmd "set -e; truncate -s 64M ${RROOT}/d2.img; losetup --show -f ${RROOT}/d2.img" >"${TEST_DIR}/r2.out" 2>&1
    R1=$(tail -n 1 "${TEST_DIR}/r1.out")
    R2=$(tail -n 1 "${TEST_DIR}/r2.out")
    case "${R1}:${R2}" in
    /dev/loop*:/dev/loop*) ;;
    *) LOG_ERROR "Precondition failed: remote loops (r1='${R1}' r2='${R2}')"; exit 1 ;;
    esac
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    s1=$(blockdev --getsz "${L1}")
    s2=$(blockdev --getsz "${L2}")
    printf '0 %s linear %s 0\n%s %s linear %s 0\n' "${s1}" "${L1}" "${s1}" "${s2}" "${L2}" \
        >"${TEST_DIR}/table"
    dmsetup create "${DM}" "${TEST_DIR}/table" >"${TEST_DIR}/local.log" 2>&1
    local_rc=$?
    local_bytes=$(blockdev --getsize64 "/dev/mapper/${DM}" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "set -e; a=\$(blockdev --getsz ${R1}); b=\$(blockdev --getsz ${R2}); printf '0 %s linear %s 0\\n%s %s linear %s 0\\n' \$a ${R1} \$a ${R2} | dmsetup create ${DM}; blockdev --getsize64 /dev/mapper/${DM}" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_bytes=$(tail -n 1 "${TEST_DIR}/remote.out")
    expected=$((s1 * 512 + s2 * 512))
    LOG_INFO "local rc=${local_rc} bytes=${local_bytes} remote rc=${remote_rc} bytes=${remote_bytes} expected=${expected}"

    local_state="mismatch"
    [ "${local_bytes}" = "${expected}" ] && local_state="summed"
    remote_state="mismatch"
    [ "${remote_bytes}" = "${expected}" ] && remote_state="summed"
    assert_eq "local=${local_state} remote=${remote_state}" \
        "local=summed remote=summed" \
        "dm-linear capacity must equal the sum of both backing devices on node1 and node2"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dmsetup remove "${DM}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "dmsetup remove ${DM} >/dev/null 2>&1; losetup -d ${R1} >/dev/null 2>&1; losetup -d ${R2} >/dev/null 2>&1; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
