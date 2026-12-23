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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   matrix quota 套件夹具：ext4 / xfs 的配额准备，tmpfs 的"明确不支持"基线。
#
# ext4 走 quota 工具的 quotacheck/quotaon/setquota；xfs 走挂载 uquota + xfs_quota。
# 两条路径都保留原生命令输出，失败消息里能直接看到实测原文。
# #############################################

source "${OET_PATH}/testcases/lib/matrix_fs.sh"

QUOTA_FS=""
QUOTA_USER="oeft_matrix_quota"

function quota_install_tools() {
    local fs=$1
    if [ "${fs}" = "xfs" ]; then
        DNF_INSTALL "xfsprogs quota" >"${TEST_DIR}/install.log" 2>&1 ||
            LOG_WARN "quota_install_tools: DNF_INSTALL xfsprogs quota failed: $(matrix_evidence "${TEST_DIR}/install.log")"
    else
        DNF_INSTALL "quota e2fsprogs" >"${TEST_DIR}/install.log" 2>&1 ||
            LOG_WARN "quota_install_tools: DNF_INSTALL quota e2fsprogs failed: $(matrix_evidence "${TEST_DIR}/install.log")"
    fi
}

# quota_prepare <ext4|xfs|tmpfs> <size> <tag>：挂好文件系统并建临时用户。
function quota_prepare() {
    local fs=$1 size=$2 tag=$3
    QUOTA_FS=${fs}
    TEST_DIR=${TEST_DIR:-/tmp/ft_matrix_quota_${tag}}
    mkdir -p "${TEST_DIR}"
    quota_install_tools "${fs}"
    require_cmd mount umount findmnt losetup truncate runuser
    if [ "${fs}" = "tmpfs" ]; then
        require_cmd mount
        MATRIX_TYPE=tmpfs
        MATRIX_DEV=tmpfs
        MATRIX_MNT="${TEST_DIR}/mnt"
        rm -rf "${TEST_DIR}/mnt"
        mkdir -p "${TEST_DIR}/mnt"
        if ! snapshot_mounts || ! snapshot_loops; then
            LOG_ERROR "Precondition failed: cannot snapshot mount/loop state"
            exit 1
        fi
        mount -t tmpfs -o size="${size}" tmpfs "${MATRIX_MNT}" >"${TEST_DIR}/mount.log" 2>&1 || {
            LOG_ERROR "Precondition failed: mount -t tmpfs -o size=${size} failed: $(matrix_evidence "${TEST_DIR}/mount.log")"
            exit 1
        }
    else
        require_cmd mkfs."${fs}"
        if [ "${fs}" = "xfs" ]; then
            require_cmd xfs_quota
            matrix_fs_prepare xfs "${size}" "${tag}" -f
            mount -t xfs -o uquota "${MATRIX_DEV}" "${MATRIX_MNT}" >"${TEST_DIR}/mount.log" 2>&1 || {
                LOG_ERROR "Precondition failed: mount -o uquota xfs failed: $(matrix_evidence "${TEST_DIR}/mount.log")"
                exit 1
            }
        else
            require_cmd quotacheck quotaon quotaoff setquota repquota
            matrix_fs_prepare ext4 "${size}" "${tag}" -q -F -O quota
            mount -t ext4 "${MATRIX_DEV}" "${MATRIX_MNT}" >"${TEST_DIR}/mount.log" 2>&1 || {
                LOG_ERROR "Precondition failed: mount ext4 failed: $(matrix_evidence "${TEST_DIR}/mount.log")"
                exit 1
            }
            quotacheck -cum "${MATRIX_MNT}" >"${TEST_DIR}/quotacheck.log" 2>&1 || {
                LOG_ERROR "Precondition failed: quotacheck -cum ${MATRIX_MNT} failed: $(matrix_evidence "${TEST_DIR}/quotacheck.log")"
                exit 1
            }
            quotaon -u "${MATRIX_MNT}" >"${TEST_DIR}/quotaon.log" 2>&1 || {
                LOG_ERROR "Precondition failed: quotaon -u ${MATRIX_MNT} failed: $(matrix_evidence "${TEST_DIR}/quotaon.log")"
                exit 1
            }
        fi
    fi
    chmod 777 "${MATRIX_MNT}"
    tmp_user "${QUOTA_USER}" || {
        LOG_ERROR "Precondition failed: cannot create user ${QUOTA_USER}"
        exit 1
    }
    LOG_INFO "quota_prepare: fs=${fs} mnt=${MATRIX_MNT} user=${QUOTA_USER}"
    return 0
}

# quota_set_user <soft-kb> <hard-kb>：按 fs 类型设置块配额。
function quota_set_user() {
    local soft=$1 hard=$2
    if [ "${QUOTA_FS}" = "xfs" ]; then
        xfs_quota -x -c "limit -u bsoft=${soft}k bhard=${hard}k ${QUOTA_USER}" "${MATRIX_MNT}" \
            >"${TEST_DIR}/setquota.log" 2>&1
        return $?
    fi
    setquota -u "${QUOTA_USER}" "${soft}" "${hard}" 0 0 "${MATRIX_MNT}" >"${TEST_DIR}/setquota.log" 2>&1
    return $?
}

# quota_write <bytes> <name>：以临时用户写入，输出与 rc 留在文件里。
function quota_write() {
    local bytes=$1 name=$2
    runuser -u "${QUOTA_USER}" -- dd if=/dev/zero of="${MATRIX_MNT}/${name}" bs=1024 count=$((bytes / 1024)) \
        >"${TEST_DIR}/write.log" 2>&1
    return $?
}

function quota_cleanup() {
    if [ -n "${MATRIX_MNT}" ] && mountpoint -q "${MATRIX_MNT}" 2>/dev/null; then
        if [ "${QUOTA_FS}" = "ext4" ]; then
            quotaoff -u "${MATRIX_MNT}" >/dev/null 2>&1
        fi
    fi
    matrix_fs_cleanup
    userdel -f "${QUOTA_USER}" >/dev/null 2>&1
    return 0
}
