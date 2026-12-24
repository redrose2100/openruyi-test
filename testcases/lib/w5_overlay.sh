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
# @Desc      :   fs-layer 套件夹具：loop 上的镜像文件系统、overlay 四目录、inotify 探针。
#
# lower/upper/work 都落在 loop 挂载的 ext4 上：不依赖宿主根文件系统的类型，
# 也不会因为把 overlay 叠在 overlay 上而误判。overlay 挂不上判红（容器要靠它），
# 不拿 255 掩盖。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"

W5_INOTIFY="${OET_PATH}/testcases/lib/w5_inotify.py"
W5_FS_MNT=""
W5_FS_BACKING=""
W5_LOWER=""
W5_UPPER=""
W5_WORK=""
W5_MERGE=""
W5_OVL_RC=0
W5_INOTIFY_PID=""

# w5_imgfs_up <tag> <size>：在 loop 上建 ext4 并挂到 ${MATRIX_MNT}。
function w5_imgfs_up() {
    local tag=$1 size=${2-128M}
    TEST_DIR=${TEST_DIR:-/tmp/ft_w5_${tag}}
    matrix_fs_prepare ext4 "${size}" "${tag}"
    matrix_fs_mount_now
    if [ "${MATRIX_RC}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: mounting the ext4 image failed rc=${MATRIX_RC} output='${MATRIX_DETAIL}'"
        exit 1
    fi
    W5_FS_BACKING="loop"
    W5_FS_MNT=${MATRIX_MNT}
    LOG_INFO "w5_imgfs_up: ${MATRIX_DEV} -> ${W5_FS_MNT}"
    return 0
}

# w5_tmpfs_up <tag> [size]：内存文件系统，用于满盘/配额这类只关心容量语义的场景。
function w5_tmpfs_up() {
    local tag=$1 size=${2-4M}
    TEST_DIR=${TEST_DIR:-/tmp/ft_w5_${tag}}
    W5_FS_MNT="${TEST_DIR}/mnt"
    rm -rf "${TEST_DIR}"
    mkdir -p "${W5_FS_MNT}"
    if ! snapshot_mounts; then
        LOG_ERROR "Precondition failed: cannot snapshot the mount table"
        exit 1
    fi
    mount -t tmpfs -o "size=${size}" tmpfs "${W5_FS_MNT}" >"${TEST_DIR}/mount.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mount -t tmpfs -o size=${size} failed: $(w5_evidence "${TEST_DIR}/mount.log")"
        exit 1
    fi
    W5_FS_BACKING="tmpfs"
    LOG_INFO "w5_tmpfs_up: tmpfs size=${size} -> ${W5_FS_MNT}"
    return 0
}

# w5_ovl_up <tag> <size>：镜像 fs 之上再切出 lower/upper/work/merged 四个目录。
function w5_ovl_up() {
    w5_imgfs_up "$1" "${2-128M}"
    W5_LOWER="${W5_FS_MNT}/lower"
    W5_UPPER="${W5_FS_MNT}/upper"
    W5_WORK="${W5_FS_MNT}/work"
    W5_MERGE="${W5_FS_MNT}/merged"
    mkdir -p "${W5_LOWER}" "${W5_UPPER}" "${W5_WORK}" "${W5_MERGE}"
    return 0
}

# w5_ovl_mount [extra option]：挂 overlay，rc 与 stderr 放 W5_OVL_RC / ovl.log。
function w5_ovl_mount() {
    local options="lowerdir=${W5_LOWER},upperdir=${W5_UPPER},workdir=${W5_WORK}"
    [ $# -gt 0 ] && options="${options},$*"
    mkdir -p "${W5_MERGE}"
    mount -t overlay overlay -o "${options}" "${W5_MERGE}" >"${TEST_DIR}/ovl.log" 2>&1
    W5_OVL_RC=$?
    LOG_INFO "w5_ovl_mount: options='${options}' rc=${W5_OVL_RC} output='$(w5_evidence "${TEST_DIR}/ovl.log")'"
    return "${W5_OVL_RC}"
}

function w5_ovl_umount() {
    if mountpoint -q "${W5_MERGE}" 2>/dev/null; then
        umount -f "${W5_MERGE}" >/dev/null 2>&1 || umount -l "${W5_MERGE}" >/dev/null 2>&1
    fi
    return 0
}

# 起 inotify 探针：等 ready 之后才返回，ready 没出现就判红（探针起不来不算"没事件"）。
function w5_inotify_start() {
    local path=$1 seconds=${2-6}
    W5_INOTIFY_READY="${TEST_DIR}/inotify.ready"
    W5_INOTIFY_LOG="${TEST_DIR}/inotify.log"
    rm -f "${W5_INOTIFY_READY}" "${W5_INOTIFY_LOG}"
    python3 "${W5_INOTIFY}" "${path}" "${W5_INOTIFY_READY}" "${W5_INOTIFY_LOG}" "${seconds}" \
        >"${TEST_DIR}/inotify.err" 2>&1 &
    W5_INOTIFY_PID=$!
    w5_wait_grep 'ready' "${W5_INOTIFY_READY}" 100
    if [ ! -s "${W5_INOTIFY_READY}" ]; then
        LOG_ERROR "Precondition failed: inotify probe did not become ready on ${path} (stderr='$(w5_evidence "${TEST_DIR}/inotify.err")')"
        exit 1
    fi
    LOG_INFO "w5_inotify_start: watching ${path} pid=${W5_INOTIFY_PID}"
    return 0
}

# 给事件一点传播时间再取日志；返回后把探针进程收掉。
function w5_inotify_stop() {
    local wait_s=${1-1.5}
    sleep "${wait_s}"
    if [ -n "${W5_INOTIFY_PID}" ]; then
        kill -TERM "${W5_INOTIFY_PID}" >/dev/null 2>&1
        wait "${W5_INOTIFY_PID}" >/dev/null 2>&1
        W5_INOTIFY_PID=""
    fi
    return 0
}

function w5_fs_down() {
    w5_ovl_umount
    if [ -n "${W5_INOTIFY_PID}" ]; then
        kill -KILL "${W5_INOTIFY_PID}" >/dev/null 2>&1
        wait "${W5_INOTIFY_PID}" >/dev/null 2>&1
        W5_INOTIFY_PID=""
    fi
    if [ -n "${W5_FS_MNT}" ] && mountpoint -q "${W5_FS_MNT}" 2>/dev/null; then
        umount -f "${W5_FS_MNT}" >/dev/null 2>&1 || umount -l "${W5_FS_MNT}" >/dev/null 2>&1
    fi
    if [ "${W5_FS_BACKING}" = "loop" ]; then
        matrix_fs_cleanup
    else
        restore_mounts
        rm -rf "${TEST_DIR}"
    fi
    W5_FS_MNT=""
    W5_FS_BACKING=""
    return 0
}
