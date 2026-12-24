#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   storage-md 套件夹具：多 loop、mdadm 阵列生命周期、LVM 快照准备。
#
# loop 是"环境能力"，拿不到才 255；mdadm/lvm 装不上按打包缺口判红。
# 阵列与卷组一律用本用例独占的名字，post_test 里 stop/zero-superblock/lvremove，
# 保证下一条用例不会捡到上一条的超级块。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"
source "${OET_PATH}/testcases/lib/restore.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

W5_LOOPS=()
W5_MD=""
W5_VG="w5vg"
W5_LV=""
W5_LVM_LOOP=""

# w5_loops <count> <size>：建 count 个稀疏镜像并各绑一个 loop，设备名放 W5_LOOPS。
function w5_loops() {
    local count=$1 size=$2 index dev image
    w5_require_tools losetup truncate
    modprobe loop >/dev/null 2>&1
    if [ ! -e /dev/loop-control ] && [ ! -b /dev/loop0 ]; then
        w5_skip no-loop-device "modprobe loop did not provide /dev/loop-control"
    fi
    for index in $(seq 1 "${count}"); do
        image="${TEST_DIR}/disk${index}.img"
        truncate -s "${size}" "${image}" || {
            LOG_ERROR "Precondition failed: truncate -s ${size} ${image} failed"
            exit 1
        }
        dev=$(losetup --show -f "${image}" 2>"${TEST_DIR}/losetup.err")
        if [ -z "${dev}" ] || [ ! -b "${dev}" ]; then
            w5_skip no-loop-device "losetup --show -f ${image} failed: $(w5_evidence "${TEST_DIR}/losetup.err")"
        fi
        W5_LOOPS+=("${dev}")
    done
    LOG_INFO "w5_loops: ${W5_LOOPS[*]} (${size} each)"
    return 0
}

# w5_md_pick_free：挑一个 /dev/mdN 未被占用，放 W5_MD。
function w5_md_pick_free() {
    local index
    for index in $(seq 0 15); do
        [ -e "/dev/md${index}" ] && continue
        grep -qw "md${index}" /proc/mdstat 2>/dev/null && continue
        W5_MD="/dev/md${index}"
        LOG_INFO "w5_md_pick_free: ${W5_MD}"
        return 0
    done
    LOG_ERROR "Precondition failed: no free /dev/mdN slot in 0..15 (mdstat='$(tr '\n' '|' </proc/mdstat 2>&1)')"
    exit 1
}

# w5_md_create <level> <devices...>：建阵列并把结果与日志留在 MD_CREATE_LOG。
function w5_md_create() {
    local level=$1
    shift
    local devices=("$@")
    w5_require_tools mdadm
    w5_md_pick_free
    MD_CREATE_LOG="${TEST_DIR}/mdadm-create.log"
    mdadm --create "${W5_MD}" --level="${level}" --raid-devices="${#devices[@]}" \
        --metadata=1.2 --run --force "${devices[@]}" >"${MD_CREATE_LOG}" 2>&1
    MD_CREATE_RC=$?
    if [ "${MD_CREATE_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: mdadm --create ${W5_MD} --level=${level} rc=${MD_CREATE_RC} output='$(w5_evidence "${MD_CREATE_LOG}")'"
        exit 1
    fi
    MD_BASE=$(basename "${W5_MD}")
    tries=50
    while [ "${tries}" -gt 0 ] && [ ! -s "/sys/block/${MD_BASE}/md/level" ]; do
        sleep 0.1
        tries=$((tries - 1))
    done
    if [ ! -s "/sys/block/${MD_BASE}/md/level" ]; then
        LOG_ERROR "Precondition failed: ${W5_MD} did not appear in sysfs after mdadm --create (mdstat='$(tr '\n' '|' </proc/mdstat 2>&1)' create_log='$(w5_evidence "${MD_CREATE_LOG}")')"
        exit 1
    fi
    LOG_INFO "w5_md_create: ${W5_MD} level=${level} members='${devices[*]}'"
    return 0
}

function w5_md_field() {
    cat "/sys/block/${MD_BASE}/md/$1" 2>/dev/null
}

function w5_md_state() {
    awk -v name="${MD_BASE}:" '$1 == name {print; exit}' /proc/mdstat 2>/dev/null
}

# 等阵列同步/重建结束：degraded=0 且 sync_action=idle，最多 tries 个 0.2s。
function w5_md_wait_sync() {
    local tries=${1-150} action degraded
    while [ "${tries}" -gt 0 ]; do
        action=$(w5_md_field sync_action)
        degraded=$(w5_md_field degraded)
        if [ "${action}" = "idle" ] && [ "${degraded}" = "0" ]; then
            return 0
        fi
        sleep 0.2
        tries=$((tries - 1))
    done
    return 1
}

# 往阵列写一段可校验的字节串，再由调用方读回比较。
function w5_md_write_pattern() {
    local pattern=$1
    printf '%s' "${pattern}" | timeout 20 dd of="${W5_MD}" bs=1 seek=1048576 conv=notrunc status=none 2>"${TEST_DIR}/dd.err"
    return $?
}

function w5_md_read_pattern() {
    local length=$1
    timeout 20 dd if="${W5_MD}" bs=1 skip=1048576 count="${length}" status=none 2>"${TEST_DIR}/dd-read.err"
    return $?
}

# LVM：一个 loop 当 PV，卷组名固定 w5vg，用例独占。
function w5_lvm_setup() {
    local size=${1-256M}
    w5_require_tools pvcreate vgcreate lvcreate lvs lvremove vgremove pvremove dmsetup
    w5_loops 1 "${size}"
    W5_LVM_LOOP=${W5_LOOPS[0]}
    mdadm --zero-superblock "${W5_LVM_LOOP}" >/dev/null 2>&1
    vgremove -f "${W5_VG}" >/dev/null 2>&1
    pvremove -ff -y "${W5_LVM_LOOP}" >/dev/null 2>&1
    pvcreate -ff -y "${W5_LVM_LOOP}" >"${TEST_DIR}/pvcreate.log" 2>&1 || {
        LOG_ERROR "Precondition failed: pvcreate ${W5_LVM_LOOP} failed: $(w5_evidence "${TEST_DIR}/pvcreate.log")"
        exit 1
    }
    vgcreate "${W5_VG}" "${W5_LVM_LOOP}" >"${TEST_DIR}/vgcreate.log" 2>&1 || {
        LOG_ERROR "Precondition failed: vgcreate ${W5_VG} ${W5_LVM_LOOP} failed: $(w5_evidence "${TEST_DIR}/vgcreate.log")"
        exit 1
    }
    LOG_INFO "w5_lvm_setup: ${W5_VG} on ${W5_LVM_LOOP}"
    return 0
}

# w5_lv_create <name> <size> [extra args]：失败判红。
function w5_lv_create() {
    local name=$1 size=$2
    shift 2
    lvcreate -y -n "${name}" -L "${size}" "$@" "${W5_VG}" >"${TEST_DIR}/lvcreate-${name}.log" 2>&1 || {
        LOG_ERROR "Precondition failed: lvcreate -n ${name} -L ${size} in ${W5_VG} failed: $(w5_evidence "${TEST_DIR}/lvcreate-${name}.log")"
        exit 1
    }
    LOG_INFO "w5_lv_create: ${W5_VG}/${name} size=${size} extra='$*'"
    return 0
}

function w5_lv_path() {
    printf '/dev/%s/%s' "${W5_VG}" "$1"
}

function w5_lv_attr() {
    lvs --noheadings -o lv_attr "${W5_VG}/$1" 2>/dev/null | tr -d ' '
}

function w5_lvm_teardown() {
    local dev
    for dev in "${W5_LOOPS[@]}"; do
        [ -b "${dev}" ] || continue
        mdadm --zero-superblock "${dev}" >/dev/null 2>&1
    done
    if command -v lvs >/dev/null 2>&1 && [ -n "${W5_VG}" ]; then
        vgremove -f "${W5_VG}" >/dev/null 2>&1
    fi
    for dev in "${W5_LOOPS[@]}"; do
        if [ -b "${dev}" ]; then
            pvremove -ff -y "${dev}" >/dev/null 2>&1
            losetup -d "${dev}" >/dev/null 2>&1
        fi
    done
    W5_LOOPS=()
    W5_LV=""
    return 0
}

function w5_md_down() {
    local dev
    if [ -n "${W5_MD}" ] && [ -e "${W5_MD}" ]; then
        mdadm --stop "${W5_MD}" >/dev/null 2>&1
        if [ -e "${W5_MD}" ]; then
            mdadm --stop --force "${W5_MD}" >/dev/null 2>&1
        fi
    fi
    for dev in "${W5_LOOPS[@]}"; do
        [ -b "${dev}" ] || continue
        mdadm --zero-superblock "${dev}" >/dev/null 2>&1
        losetup -d "${dev}" >/dev/null 2>&1
    done
    W5_LOOPS=()
    W5_MD=""
    return 0
}
