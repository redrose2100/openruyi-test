#!/usr/bin/env bash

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
# @Desc   : storage-multi: RAID1 reassembles after stop (reboot simulation) with data intact
# @TC     : TC-FT-STOM-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_10_reassemble"
RROOT="/tmp/ft_stom_10_remote"
MD="oeft_m10"

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "umount ${RROOT}/mnt >/dev/null 2>&1; mdadm --stop /dev/md/${MD} >/dev/null 2>&1; losetup -d ${R1} >/dev/null 2>&1; losetup -d ${R2} >/dev/null 2>&1; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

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
    tmp_disk 64M m10a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m10b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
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

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=1 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >/dev/null 2>&1
    mkfs.ext4 -q -F "/dev/md/${MD}" >/dev/null 2>&1
    mount "/dev/md/${MD}" "${TEST_DIR}/mnt" >/dev/null 2>&1
    printf 'survives-reboot\n' >"${TEST_DIR}/mnt/state.txt"
    sync
    umount "${TEST_DIR}/mnt"
    mdadm --stop "/dev/md/${MD}" >"${TEST_DIR}/stop.log" 2>&1
    # 模拟重启后自动/手动组装：按成员盘重新组装，再挂载读回。
    mdadm --assemble "/dev/md/${MD}" "${L1}" "${L2}" >"${TEST_DIR}/assemble.log" 2>&1
    assemble_rc=$?
    mount "/dev/md/${MD}" "${TEST_DIR}/mnt" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    local_content=$(head -n 1 "${TEST_DIR}/mnt/state.txt" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "set -e; mdadm --create /dev/md/${MD} --run --name=${MD} --level=1 --raid-devices=2 --assume-clean ${R1} ${R2} >/dev/null 2>&1; mkfs.ext4 -q -F /dev/md/${MD}; mkdir -p ${RROOT}/mnt; mount /dev/md/${MD} ${RROOT}/mnt; printf 'remote-reboot\\n' > ${RROOT}/mnt/state.txt; sync; umount ${RROOT}/mnt; mdadm --stop /dev/md/${MD} >/dev/null 2>&1; mdadm --assemble /dev/md/${MD} ${R1} ${R2} >/dev/null 2>&1; mount /dev/md/${MD} ${RROOT}/mnt; cat ${RROOT}/mnt/state.txt; umount ${RROOT}/mnt" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_content=$(grep -x 'remote-reboot' "${TEST_DIR}/remote.out" | head -n 1)

    if [ "${assemble_rc}" -eq 0 ] && [ "${mount_rc}" -eq 0 ] && [ "${local_content}" = "survives-reboot" ] &&
        [ "${remote_rc}" -eq 0 ] && [ "${remote_content}" = "remote-reboot" ]; then
        actual="reassembled=both"
    else
        actual="assemble=${assemble_rc} mount=${mount_rc} local=${local_content:-<missing>} remote=${remote_rc} remote_data=${remote_content:-<missing>}"
    fi
    assert_eq "raid1=${actual}" \
        "raid1=reassembled=both" \
        "a stopped RAID1 must reassemble and expose its data on node1 and node2"

    LOG_INFO "End to run test."
}

main "$@"
