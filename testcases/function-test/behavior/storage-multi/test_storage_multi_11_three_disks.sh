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
# @Desc   : storage-multi: three independent data disks all mount and serve I/O on both nodes
# @TC     : TC-FT-STOM-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_11_three_disks"
RROOT="/tmp/ft_stom_11_remote"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup truncate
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
    local tag
    for tag in 1 2 3; do
        mkdir -p "${TEST_DIR}/m${tag}"
        tmp_disk 32M "m11${tag}" || { LOG_ERROR "Precondition failed: image ${tag}"; exit 1; }
        loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
        case "${tag}" in
        1) L1=${LOOP_DEV} ;;
        2) L2=${LOOP_DEV} ;;
        3) L3=${LOOP_DEV} ;;
        esac
    done
    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; for i in 1 2 3; do truncate -s 32M ${RROOT}/d\$i.img; losetup --show -f ${RROOT}/d\$i.img; done" \
        >"${TEST_DIR}/remote_loops.out" 2>&1
    mapfile -t remote_loops < <(grep '^/dev/loop' "${TEST_DIR}/remote_loops.out")
    if [ "${#remote_loops[@]}" -ne 3 ]; then
        LOG_ERROR "Precondition failed: expected 3 remote loops, got ${#remote_loops[@]}"
        exit 1
    fi
    R1=${remote_loops[0]}
    R2=${remote_loops[1]}
    R3=${remote_loops[2]}
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local_ok=0
    tag=0
    for dev in "${L1}" "${L2}" "${L3}"; do
        tag=$((tag + 1))
        mkfs.ext4 -q -F "${dev}" >/dev/null 2>&1 || continue
        mount "${dev}" "${TEST_DIR}/m${tag}" >/dev/null 2>&1 || continue
        printf 'disk-%s\n' "${tag}" >"${TEST_DIR}/m${tag}/id.txt" || continue
        local_ok=$((local_ok + 1))
    done
    local_read=""
    for tag in 1 2 3; do
        content=$(head -n 1 "${TEST_DIR}/m${tag}/id.txt" 2>/dev/null)
        local_read="${local_read}${content:-none},"
    done

    P_SSH_CMD --node 2 --cmd "set -e; ok=0; i=0; for d in ${R1} ${R2} ${R3}; do i=\$((i+1)); mkfs.ext4 -q -F \$d; mkdir -p ${RROOT}/m\$i; mount \$d ${RROOT}/m\$i; printf 'disk-%s\\n' \$i > ${RROOT}/m\$i/id.txt; cat ${RROOT}/m\$i/id.txt; umount ${RROOT}/m\$i; done" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_count=$(grep -c '^disk-[123]$' "${TEST_DIR}/remote.out")

    for tag in 1 2 3; do
        umount "${TEST_DIR}/m${tag}" >/dev/null 2>&1
    done
    LOG_INFO "local_ok=${local_ok} local_read='${local_read}' remote_rc=${remote_rc} remote_count=${remote_count}"

    if [ "${local_ok}" -eq 3 ] && [ "${local_read}" = "disk-1,disk-2,disk-3," ] &&
        [ "${remote_rc}" -eq 0 ] && [ "${remote_count}" -eq 3 ]; then
        actual="local=3/3 remote=3/3"
    else
        actual="local=${local_ok}/3 local_read=${local_read} remote_rc=${remote_rc} remote=${remote_count}/3"
    fi
    assert_eq "${actual}" "local=3/3 remote=3/3" \
        "all three data disks must mount and serve I/O on node1 and node2"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    local tag
    for tag in 1 2 3; do
        umount "${TEST_DIR}/m${tag}" >/dev/null 2>&1
    done
    P_SSH_CMD --node 2 --cmd "for i in 1 2 3; do umount ${RROOT}/m\$i >/dev/null 2>&1; done; for d in ${R1} ${R2} ${R3}; do losetup -d \$d >/dev/null 2>&1; done; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
