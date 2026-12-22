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
# @Desc   : storage-multi: local RAID1 still serves reads after one of two disks is failed
# @TC     : TC-FT-STOM-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_stom_02_raid1_degraded_local"
RROOT="/tmp/ft_stom_02_remote"
MD="oeft_m02"

function md_sys() {
    local real
    real=$(readlink -f "$1" 2>/dev/null)
    printf '/sys/block/%s' "${real##*/}"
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
    tmp_disk 64M m02a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m02b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=1 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: cannot create local RAID1"
        exit 1
    }
    mkfs.ext4 -q -F "/dev/md/${MD}" >/dev/null 2>&1
    mount "/dev/md/${MD}" "${TEST_DIR}/mnt" || {
        LOG_ERROR "Precondition failed: cannot mount local RAID1"
        exit 1
    }
    printf 'raid1-survives\n' >"${TEST_DIR}/mnt/payload.txt"
    sync
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm "/dev/md/${MD}" --fail "${L2}" --remove "${L2}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    degraded=$(cat "$(md_sys "/dev/md/${MD}")/md/degraded" 2>/dev/null)
    content=$(head -n 1 "${TEST_DIR}/mnt/payload.txt" 2>/dev/null)
    # 单盘故障后仍可写：写入新文件再读回，证明文件系统没有整体掉线。
    printf 'after-failure\n' >"${TEST_DIR}/mnt/new.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    new_content=$(head -n 1 "${TEST_DIR}/mnt/new.txt" 2>/dev/null)
    LOG_INFO "fail=${fail_rc} degraded=${degraded} old='${content}' write=${write_rc} new='${new_content}'"

    state="unexpected"
    if [ "${fail_rc}" -eq 0 ] && [ "${degraded}" = "1" ] &&
        [ "${content}" = "raid1-survives" ] && [ "${write_rc}" -eq 0 ] &&
        [ "${new_content}" = "after-failure" ]; then
        state="served"
    fi
    assert_eq "degraded_raid1=${state}" \
        "degraded_raid1=served" \
        "after failing one member the mounted RAID1 must keep old data readable and accept writes"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
