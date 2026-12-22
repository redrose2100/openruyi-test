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
# @Desc   : storage-multi: RAID0 spans two disks on both nodes and exposes the summed capacity
# @TC     : TC-FT-STOM-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_stom_05_raid0_span"
RROOT="/tmp/ft_stom_05_remote"
MD="oeft_m05"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mdadm blockdev losetup truncate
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
    tmp_disk 64M m05a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m05b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; truncate -s 64M ${RROOT}/d1.img; losetup --show -f ${RROOT}/d1.img" >"${TEST_DIR}/r1.out" 2>&1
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

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=0 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >"${TEST_DIR}/local.log" 2>&1
    local_rc=$?
    local_bytes=$(blockdev --getsize64 "/dev/md/${MD}" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "set -e; mdadm --create /dev/md/${MD} --run --name=${MD} --level=0 --raid-devices=2 --assume-clean ${R1} ${R2} >/dev/null 2>&1; blockdev --getsize64 /dev/md/${MD}" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_bytes=$(tail -n 1 "${TEST_DIR}/remote.out")

    # 2×64MiB 减去每盘 1MiB 元数据后应 > 120MiB；远大于单盘容量才证明是"跨盘聚合"。
    local_state="short"
    [ -n "${local_bytes}" ] && [ "${local_bytes}" -gt 125829120 ] && local_state="summed"
    remote_state="short"
    [ -n "${remote_bytes}" ] && [ "${remote_bytes}" -gt 125829120 ] && remote_state="summed"
    LOG_INFO "local rc=${local_rc} bytes=${local_bytes} remote rc=${remote_rc} bytes=${remote_bytes}"

    assert_eq "local_rc=${local_rc} local=${local_state} remote_rc=${remote_rc} remote=${remote_state}" \
        "local_rc=0 local=summed remote_rc=0 remote=summed" \
        "RAID0 across two 64MiB loops must expose >125MiB on both nodes"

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
