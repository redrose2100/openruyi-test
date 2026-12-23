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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   NFS export/mount/authorisation on localhost
# @TC        :   TC-TR-0009-07
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-07.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

MNT="/mnt/nfs"
BAD_MNT="/mnt/nfs-bad"
EXPORT_DIR="/srv/nfs"
TEST_DIR="/tmp/oe_test_storage_fs_nfs"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "nfs-utils nfs-kernel-server util-linux"
    rpm -q nfs-kernel-server >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "nfs-kernel-server is required for nfs-server.service but it is not installed"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}" "${BAD_MNT}" "${EXPORT_DIR}"
    cp -f /etc/exports "${TEST_DIR}/exports.bak" 2>/dev/null
    echo "${EXPORT_DIR} 127.0.0.1(rw,sync,no_root_squash)" >>/etc/exports
    systemctl enable --now nfs-server >"${TEST_DIR}/nfs-start.log" 2>&1 || {
        LOG_ERROR "failed to start nfs-server: $(cat "${TEST_DIR}/nfs-start.log")"
        exit 1
    }
    exportfs -r >"${TEST_DIR}/exportfs.log" 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: showmount lists the export.
    showmount -e 127.0.0.1 >"${TEST_DIR}/showmount.log" 2>&1
    showmount_rc=$?
    test "${showmount_rc}" -eq 0 && grep -q "${EXPORT_DIR}" "${TEST_DIR}/showmount.log"
    CHECK_RESULT $? 0 0 "export not listed, rc=${showmount_rc}: $(cat "${TEST_DIR}/showmount.log")"

    # Expected result 2: mounting succeeds and findmnt reports nfs4.
    mount -t nfs 127.0.0.1:"${EXPORT_DIR}" "${MNT}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    fstype=$(findmnt -n -o FSTYPE "${MNT}" 2>/dev/null)
    test "${mount_rc}" -eq 0 && test "${fstype}" = "nfs4"
    CHECK_RESULT $? 0 0 "NFS mount failed: rc=${mount_rc} fstype='${fstype}': $(cat "${TEST_DIR}/mount.log")"

    # Expected result 3a: the file inside the mount point matches the source md5.
    echo "nfs-data" >"${TEST_DIR}/source.txt"
    source_md5=$(md5sum "${TEST_DIR}/source.txt" | awk '{print $1}')
    cp -f "${TEST_DIR}/source.txt" "${MNT}/file.txt"
    md5_mount=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    test "${md5_mount}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5 inside mount point mismatch: ${md5_mount}/${source_md5}"

    # Expected result 3b: the server-side export directory sees the same md5.
    md5_server=$(md5sum "${EXPORT_DIR}/file.txt" | awk '{print $1}')
    test "${md5_server}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5 on the server side mismatch: ${md5_server}/${source_md5}"

    # Expected result 3c: after remount the md5 is still identical.
    umount "${MNT}"
    mount -t nfs 127.0.0.1:"${EXPORT_DIR}" "${MNT}" >"${TEST_DIR}/remount.log" 2>&1
    remount_rc=$?
    md5_remount=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    test "${remount_rc}" -eq 0 && test "${md5_remount}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5 after remount mismatch: rc=${remount_rc} md5=${md5_remount}/${source_md5}"

    # Expected result 4: mounting an unexported path is denied by the server. The
    # judgement is the mount rc plus the kernel's mount table (findmnt was already
    # proven to work by the "nfs4" check above); the old one also required the English
    # sentence "access denied by server", which is a message, not a state.
    mount -t nfs 127.0.0.1:/srv/notexported "${BAD_MNT}" >"${TEST_DIR}/bad-mount.log" 2>&1
    bad_rc=$?
    bad_mounted=$(findmnt -n -o TARGET "${BAD_MNT}" 2>/dev/null)
    LOG_INFO "unexported mount: rc=${bad_rc}, findmnt='${bad_mounted}': $(cat "${TEST_DIR}/bad-mount.log")"
    test "${bad_rc}" -ne 0 && test -z "${bad_mounted}"
    CHECK_RESULT $? 0 0 "unexported mount was not denied, rc=${bad_rc} mounted='${bad_mounted}': $(cat "${TEST_DIR}/bad-mount.log")"

    # Expected result 5a: /mnt/nfs is unmounted and its directory removed.
    umount "${MNT}"
    rmdir "${MNT}"
    test -z "$(findmnt -n "${MNT}" 2>/dev/null)" && test ! -e "${MNT}"
    CHECK_RESULT $? 0 0 "NFS mount point still present after cleanup"

    # Expected result 5b: the unused empty directory /mnt/nfs-bad is removed.
    rmdir "${BAD_MNT}"
    test ! -e "${BAD_MNT}"
    CHECK_RESULT $? 0 0 "bad mount point ${BAD_MNT} still exists"

    # Expected result 5c: nfs-server is stopped.
    systemctl stop nfs-server
    server_state=$(systemctl is-active nfs-server 2>/dev/null)
    test "${server_state}" != "active"
    CHECK_RESULT $? 0 0 "nfs-server is still active"

    # Expected result 5d: the export line is gone from /etc/exports and from the
    # kernel export table. The restore runs here, before the assertion, and not in
    # post_test: post_test is called from common_lib.sh's handle_signal EXIT trap,
    # whose status main never feeds back (main is `run_test; CASE_RESULT $?`), so an
    # assertion moved there would be recorded whatever happened. Checking only the
    # file would prove the file was edited, not that exportfs -r retracted the
    # export, so both are checked.
    if [ -f "${TEST_DIR}/exports.bak" ]; then
        cp -f "${TEST_DIR}/exports.bak" /etc/exports
    else
        sed -i "\#^${EXPORT_DIR}[[:space:]]#d" /etc/exports
    fi
    exportfs -r
    exportfs -v >"${TEST_DIR}/exportfs-v.log" 2>&1
    file_hit=$(grep -c "^${EXPORT_DIR}[[:space:]]" /etc/exports)
    table_hit=$(grep -c "^${EXPORT_DIR}[[:space:]]" "${TEST_DIR}/exportfs-v.log")
    test "${file_hit}" -eq 0 && test "${table_hit}" -eq 0
    CHECK_RESULT $? 0 0 "export line still present: /etc/exports hits=${file_hit} exportfs -v hits=${table_hit}: $(grep -n "^${EXPORT_DIR}[[:space:]]" /etc/exports "${TEST_DIR}/exportfs-v.log")"

    # Expected result 5e: the export directory and the test file inside it are deleted.
    # The file has to be there before the removal: `test ! -e` on it after `rm -rf` of
    # its parent is true by construction, so the old second conjunct could not fail.
    test -e "${EXPORT_DIR}/file.txt"
    CHECK_RESULT $? 0 0 "the test file is missing before the cleanup, so the removal check below would be vacuous: $(ls -l "${EXPORT_DIR}" 2>&1)"
    rm -rf "${EXPORT_DIR}"
    test ! -d "${EXPORT_DIR}"
    CHECK_RESULT $? 0 0 "export directory was not removed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    systemctl stop nfs-server >/dev/null 2>&1
    if [ -f "${TEST_DIR}/exports.bak" ]; then
        cp -f "${TEST_DIR}/exports.bak" /etc/exports
    else
        sed -i "\#^${EXPORT_DIR}[[:space:]]#d" /etc/exports
    fi
    exportfs -r >/dev/null 2>&1
    rmdir "${MNT}" "${BAD_MNT}" >/dev/null 2>&1
    rm -rf "${EXPORT_DIR}" "${TEST_DIR}" "${MNT}" "${BAD_MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
