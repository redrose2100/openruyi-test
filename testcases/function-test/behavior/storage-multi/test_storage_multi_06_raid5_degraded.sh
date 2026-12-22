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
# @Desc   : storage-multi: RAID5 over three loops keeps serving after one member is failed
# @TC     : TC-FT-STOM-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_06_raid5_degraded"
RROOT="/tmp/ft_stom_06_remote"
MD="oeft_m06"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mdadm mkfs.ext4 mount umount losetup truncate
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "true" >"${TEST_DIR}.reach" 2>&1 || {
        LOG_ERROR "Precondition failed: node2 unreachable: $(tr '\n' ' ' <"${TEST_DIR}.reach")"
        exit 1
    }
    rm -f "${TEST_DIR}.reach"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/mnt"
    DNF_INSTALL mdadm >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm"; exit 1; }
    DNF_INSTALL mdadm 2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm on node 2"; exit 1; }
    local tag
    for tag in a b c; do
        tmp_disk 64M "m06${tag}" || { LOG_ERROR "Precondition failed: cannot create image ${tag}"; exit 1; }
        loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
        case "${tag}" in
        a) L1=${LOOP_DEV} ;;
        b) L2=${LOOP_DEV} ;;
        c) L3=${LOOP_DEV} ;;
        esac
    done
    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; for i in 1 2 3; do truncate -s 64M ${RROOT}/d\$i.img; losetup --show -f ${RROOT}/d\$i.img; done" \
        >"${TEST_DIR}/remote_loops.out" 2>&1
    mapfile -t remote_loops < <(grep '^/dev/loop' "${TEST_DIR}/remote_loops.out")
    if [ "${#remote_loops[@]}" -ne 3 ]; then
        LOG_ERROR "Precondition failed: expected 3 remote loops, got ${#remote_loops[@]}: $(tr '\n' ' ' <"${TEST_DIR}/remote_loops.out")"
        exit 1
    fi
    R1=${remote_loops[0]}
    R2=${remote_loops[1]}
    R3=${remote_loops[2]}
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=5 --raid-devices=3 \
        --assume-clean "${L1}" "${L2}" "${L3}" >"${TEST_DIR}/local.log" 2>&1
    local_rc=$?
    mkfs.ext4 -q -F "/dev/md/${MD}" >/dev/null 2>&1
    mount "/dev/md/${MD}" "${TEST_DIR}/mnt" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    printf 'raid5-payload\n' >"${TEST_DIR}/mnt/keep.txt" 2>/dev/null
    sync
    mdadm "/dev/md/${MD}" --fail "${L3}" --remove "${L3}" >/dev/null 2>&1
    fail_rc=$?
    content=$(head -n 1 "${TEST_DIR}/mnt/keep.txt" 2>/dev/null)

    # 远端同样建 3 盘 RAID5 并降级读，证明两机行为一致。
    P_SSH_CMD --node 2 --cmd "set -e; mdadm --create /dev/md/${MD} --run --name=${MD} --level=5 --raid-devices=3 --assume-clean ${R1} ${R2} ${R3} >/dev/null 2>&1; mkfs.ext4 -q -F /dev/md/${MD}; mkdir -p ${RROOT}/mnt; mount /dev/md/${MD} ${RROOT}/mnt; printf 'remote-raid5\n' > ${RROOT}/mnt/keep.txt; sync; mdadm /dev/md/${MD} --fail ${R3} --remove ${R3} >/dev/null 2>&1; cat ${RROOT}/mnt/keep.txt; umount ${RROOT}/mnt" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_content=$(grep -x 'remote-raid5' "${TEST_DIR}/remote.out" | head -n 1)

    assert_eq "local=${local_rc} mount=${mount_rc} fail=${fail_rc} local_data=${content:-<missing>} remote=${remote_rc} remote_data=${remote_content:-<missing>}" \
        "local=0 mount=0 fail=0 local_data=raid5-payload remote=0 remote_data=remote-raid5" \
        "3-disk RAID5 must serve reads after one member fails on both nodes"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "umount ${RROOT}/mnt >/dev/null 2>&1; mdadm --stop /dev/md/${MD} >/dev/null 2>&1; for d in ${R1} ${R2} ${R3}; do losetup -d \$d >/dev/null 2>&1; done; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
