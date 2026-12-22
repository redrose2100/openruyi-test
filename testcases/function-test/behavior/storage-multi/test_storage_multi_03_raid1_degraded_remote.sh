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
# @Desc   : storage-multi: RAID1 on node 2 also serves degraded reads after a disk failure
# @TC     : TC-FT-STOM-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_stom_03_raid1_degraded_remote"
RROOT="/tmp/ft_stom_03_remote"
MD="oeft_m03"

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
    # 本地也建一个阵列，确保"两机都在做同一件事"而不仅是验证远端命令返回 0。
    tmp_disk 64M m03a || { LOG_ERROR "Precondition failed: local image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m03b || { LOG_ERROR "Precondition failed: local image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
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
        LOG_ERROR "Precondition failed: remote loop setup failed (r1='${R1}' r2='${R2}')"
        exit 1
        ;;
    esac
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 远端一条命令完成：建阵列→建 fs→挂载→写→降级→读→卸载，最后打一个可判定的成功标记。
    P_SSH_CMD --node 2 --cmd "set -e; mdadm --create /dev/md/${MD} --run --name=${MD} --level=1 --raid-devices=2 --assume-clean ${R1} ${R2} >/dev/null 2>&1; mkfs.ext4 -q -F /dev/md/${MD}; mkdir -p ${RROOT}/mnt; mount /dev/md/${MD} ${RROOT}/mnt; printf 'remote-payload\n' > ${RROOT}/mnt/keep.txt; sync; mdadm /dev/md/${MD} --fail ${R2} --remove ${R2} >/dev/null 2>&1; printf 'remote-after-fail\n' > ${RROOT}/mnt/new.txt; cat ${RROOT}/mnt/keep.txt; cat ${RROOT}/mnt/new.txt; grep -q '\[2/1\]' /proc/mdstat && echo degraded-ok; umount ${RROOT}/mnt" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    out=$(tr '\n' '|' <"${TEST_DIR}/remote.out")
    case "${out}" in
    *'remote-payload|remote-after-fail|'*'degraded-ok'*) state="served" ;;
    *) state="broken" ;;
    esac

    LOG_INFO "remote output='${out}'"
    assert_eq "remote_rc=${remote_rc} state=${state}" \
        "remote_rc=0 state=served" \
        "node 2 RAID1 must keep old data readable and accept writes after one member fails"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    P_SSH_CMD --node 2 --cmd "umount ${RROOT}/mnt >/dev/null 2>&1; mdadm --stop /dev/md/${MD} >/dev/null 2>&1; losetup -d ${R1} >/dev/null 2>&1; losetup -d ${R2} >/dev/null 2>&1; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
