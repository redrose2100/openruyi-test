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
# @Desc   : storage-multi: LVM on top of RAID1 keeps serving after one PV member fails
# @TC     : TC-FT-STOM-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_09_lvm_on_raid1"
RROOT="/tmp/ft_stom_09_remote"
VG="oeft_vg_m09"
LV="oeft_lv_m09"
MD="oeft_m09"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mdadm pvcreate vgcreate lvcreate mkfs.ext4 mount umount losetup truncate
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
    DNF_INSTALL "mdadm lvm2" >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm/lvm2"; exit 1; }
    DNF_INSTALL "mdadm lvm2" 2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install mdadm/lvm2 on node 2"; exit 1; }
    tmp_disk 64M m09a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m09b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    P_SSH_CMD --node 2 --cmd "mkdir -p ${RROOT}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mdadm --create "/dev/md/${MD}" --run --name="${MD}" --level=1 --raid-devices=2 \
        --assume-clean "${L1}" "${L2}" >"${TEST_DIR}/md.log" 2>&1
    md_rc=$?
    pvcreate -ff -y "/dev/md/${MD}" >"${TEST_DIR}/pv.log" 2>&1
    pv_rc=$?
    vgcreate "${VG}" "/dev/md/${MD}" >"${TEST_DIR}/vg.log" 2>&1
    vg_rc=$?
    lvcreate -y -L 32M -n "${LV}" "${VG}" >"${TEST_DIR}/lv.log" 2>&1
    lv_rc=$?
    mkfs.ext4 -q -F "/dev/${VG}/${LV}" >/dev/null 2>&1
    mount "/dev/${VG}/${LV}" "${TEST_DIR}/mnt" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    printf 'before-failure\n' >"${TEST_DIR}/mnt/state.txt" 2>/dev/null
    sync

    # 打掉 RAID1 的一个成员：VG/LV 不应感知到上层故障。
    mdadm "/dev/md/${MD}" --fail "${L2}" --remove "${L2}" >"${TEST_DIR}/fail.log" 2>&1
    fail_rc=$?
    after_read=$(head -n 1 "${TEST_DIR}/mnt/state.txt" 2>/dev/null)
    printf 'after-failure\n' >"${TEST_DIR}/mnt/state.txt" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    after_write=$(head -n 1 "${TEST_DIR}/mnt/state.txt" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "true" >/dev/null 2>&1
    if [ "${md_rc}" -eq 0 ] && [ "${pv_rc}" -eq 0 ] && [ "${vg_rc}" -eq 0 ] && [ "${lv_rc}" -eq 0 ] &&
        [ "${mount_rc}" -eq 0 ] && [ "${fail_rc}" -eq 0 ] && [ "${after_read}" = "before-failure" ] &&
        [ "${write_rc}" -eq 0 ] && [ "${after_write}" = "after-failure" ]; then
        actual="served=yes"
    else
        actual="md=${md_rc} pv=${pv_rc} vg=${vg_rc} lv=${lv_rc} mount=${mount_rc} fail=${fail_rc} read=${after_read:-<missing>} write=${write_rc} after=${after_write:-<missing>}"
    fi
    assert_eq "lvm_on_degraded_raid1=${actual}" \
        "lvm_on_degraded_raid1=served=yes" \
        "an LV on RAID1 must keep read/write working after one RAID member is failed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    lvremove -f "/dev/${VG}/${LV}" >/dev/null 2>&1
    vgremove -f "${VG}" >/dev/null 2>&1
    [ -n "${MD}" ] && pvremove -ff -y "/dev/md/${MD}" >/dev/null 2>&1
    mdadm --stop "/dev/md/${MD}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
