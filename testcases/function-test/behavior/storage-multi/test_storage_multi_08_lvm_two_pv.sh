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
# @Desc   : storage-multi: LVM VG over two PVs mounts and serves data on both nodes
# @TC     : TC-FT-STOM-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=360
TEST_DIR="/tmp/ft_stom_08_lvm_two_pv"
RROOT="/tmp/ft_stom_08_remote"
VG="oeft_vg_m08"
LV="oeft_lv_m08"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd pvcreate vgcreate lvcreate mkfs.ext4 mount umount losetup truncate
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
    DNF_INSTALL lvm2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install lvm2"; exit 1; }
    DNF_INSTALL lvm2 2 >/dev/null 2>&1 || { LOG_ERROR "Precondition failed: cannot install lvm2 on node 2"; exit 1; }
    tmp_disk 64M m08a || { LOG_ERROR "Precondition failed: image 1"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "losetup -f returned empty locally"
    L1=${LOOP_DEV}
    tmp_disk 64M m08b || { LOG_ERROR "Precondition failed: image 2"; exit 1; }
    loop_dev "${TMP_DISK_PATH}" || fixture_skip no_loop_device "second losetup -f returned empty locally"
    L2=${LOOP_DEV}
    P_SSH_CMD --node 2 --cmd "set -e; mkdir -p ${RROOT}; vgremove -f ${VG} >/dev/null 2>&1 || true; truncate -s 64M ${RROOT}/d1.img; losetup --show -f ${RROOT}/d1.img" >"${TEST_DIR}/r1.out" 2>&1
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

    pvcreate -ff -y "${L1}" "${L2}" >"${TEST_DIR}/pv.log" 2>&1
    pv_rc=$?
    vgcreate "${VG}" "${L1}" "${L2}" >"${TEST_DIR}/vg.log" 2>&1
    vg_rc=$?
    lvcreate -y -L 64M -n "${LV}" "${VG}" >"${TEST_DIR}/lv.log" 2>&1
    lv_rc=$?
    mkfs.ext4 -q -F "/dev/${VG}/${LV}" >/dev/null 2>&1
    mount "/dev/${VG}/${LV}" "${TEST_DIR}/mnt" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    printf 'node1-lvm\n' >"${TEST_DIR}/mnt/node.txt" 2>/dev/null
    local_content=$(head -n 1 "${TEST_DIR}/mnt/node.txt" 2>/dev/null)

    P_SSH_CMD --node 2 --cmd "set -e; pvcreate -ff -y ${R1} ${R2} >/dev/null 2>&1; vgcreate ${VG} ${R1} ${R2} >/dev/null 2>&1; lvcreate -y -L 64M -n ${LV} ${VG} >/dev/null 2>&1; mkfs.ext4 -q -F /dev/${VG}/${LV}; mkdir -p ${RROOT}/mnt; mount /dev/${VG}/${LV} ${RROOT}/mnt; printf 'node2-lvm\\n' > ${RROOT}/mnt/node.txt; cat ${RROOT}/mnt/node.txt; umount ${RROOT}/mnt" \
        >"${TEST_DIR}/remote.out" 2>&1
    remote_rc=$?
    remote_content=$(grep -x 'node2-lvm' "${TEST_DIR}/remote.out" | head -n 1)

    if [ "${pv_rc}" -eq 0 ] && [ "${vg_rc}" -eq 0 ] && [ "${lv_rc}" -eq 0 ] && [ "${mount_rc}" -eq 0 ] &&
        [ "${local_content}" = "node1-lvm" ] && [ "${remote_rc}" -eq 0 ] && [ "${remote_content}" = "node2-lvm" ]; then
        actual="lifecycle=ok"
    else
        actual="pv=${pv_rc} vg=${vg_rc} lv=${lv_rc} mount=${mount_rc} local=${local_content:-<missing>} remote=${remote_rc} remote_data=${remote_content:-<missing>}"
    fi
    assert_eq "two_pv_lvm=${actual}" \
        "two_pv_lvm=lifecycle=ok" \
        "a VG spanning two loop PVs must mount and serve data on node1 and node2"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount "${TEST_DIR}/mnt" >/dev/null 2>&1
    lvremove -f "/dev/${VG}/${LV}" >/dev/null 2>&1
    vgremove -f "${VG}" >/dev/null 2>&1
    [ -n "${L1}" ] && pvremove -ff -y "${L1}" >/dev/null 2>&1
    [ -n "${L2}" ] && pvremove -ff -y "${L2}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "umount ${RROOT}/mnt >/dev/null 2>&1; lvremove -f /dev/${VG}/${LV} >/dev/null 2>&1; vgremove -f ${VG} >/dev/null 2>&1; pvremove -ff -y ${R1} ${R2} >/dev/null 2>&1; losetup -d ${R1} >/dev/null 2>&1; losetup -d ${R2} >/dev/null 2>&1; rm -rf ${RROOT}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
