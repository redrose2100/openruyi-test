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
# @Desc      :   CIFS share mount, read/write and credential boundaries
# @TC        :   TC-TR-0009-08
# @Upstream  :   testcases/functional/storage-fs/TC-TR-0009-08.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

MNT="/mnt/cifs"
BAD_MNT="/mnt/cifs-bad"
SHARE_DIR="/srv/cifs"
TEST_DIR="/tmp/oe_test_storage_fs_cifs"
SMB_USER="tcsmb"
SMB_PASS="RuyiSmb@123"
CRED="${TEST_DIR}/cred"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "cifs-utils samba util-linux"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${MNT}" "${BAD_MNT}" "${SHARE_DIR}"
    LOG_INFO "share dir: $(ls -ld "${SHARE_DIR}" 2>&1); session user: ${SMB_USER}"
    cp -f /etc/samba/smb.conf "${TEST_DIR}/smb.conf.bak" 2>/dev/null
    cat >>/etc/samba/smb.conf <<EOF

[tc]
   path = ${SHARE_DIR}
   writable = yes
   valid users = ${SMB_USER}
EOF
    # 可写是 share 段的配置责任：落盘前留痕，再用 sed 强制 writable = yes。
    LOG_INFO "smb.conf [tc] before writable fix: $(grep -A5 '^\[tc\]' /etc/samba/smb.conf 2>&1)"
    sed -i '/^\[tc\]$/,/^$/{/^[[:space:]]*writable[[:space:]]*=/d}' /etc/samba/smb.conf
    sed -i '/^\[tc\]$/a\   writable = yes' /etc/samba/smb.conf
    LOG_INFO "smb.conf [tc] after writable fix: $(grep -A5 '^\[tc\]' /etc/samba/smb.conf 2>&1)"
    if ! id -u "${SMB_USER}" >/dev/null 2>&1; then
        useradd -M -s /sbin/nologin "${SMB_USER}"
        touch "${TEST_DIR}/user_created"
    else
        # An account this case did not create is not ours to delete: the cleanup
        # below and post_test both key off user_created.
        LOG_WARN "${SMB_USER} already exists, it will not be removed by the cleanup"
    fi
    # share 目录是上面 mkdir -p 以 root 建的；writable = yes 只放开 SMB 层，
    # POSIX 层 root:root 0755 时 tcsmb 仍写不进去，所以属主必须显式交给它。
    chown "${SMB_USER}" "${SHARE_DIR}"
    chmod 0775 "${SHARE_DIR}"
    share_owner=$(stat -c '%U' "${SHARE_DIR}" 2>/dev/null)
    share_mode=$(stat -c '%a' "${SHARE_DIR}" 2>/dev/null)
    test "${share_owner}" = "${SMB_USER}"
    CHECK_RESULT $? 0 0 "share dir owner is '${share_owner}' (mode ${share_mode}), expected '${SMB_USER}' so the SMB session user can write"
    printf '%s\n%s\n' "${SMB_PASS}" "${SMB_PASS}" | smbpasswd -a -s "${SMB_USER}" >"${TEST_DIR}/smbpasswd.log" 2>&1
    systemctl enable --now smb >"${TEST_DIR}/smb-start.log" 2>&1
    printf 'username=%s\npassword=%s\n' "${SMB_USER}" "${SMB_PASS}" >"${CRED}"
    chmod 600 "${CRED}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: smb is running and smb.conf contains [tc].
    smb_state=$(systemctl is-active smb 2>/dev/null)
    test "${smb_state}" = "active" && grep -q "^\[tc\]" /etc/samba/smb.conf
    CHECK_RESULT $? 0 0 "smb not active or [tc] missing: state='${smb_state}': $(tail -n 5 "${TEST_DIR}/smb-start.log")"

    # Expected result 2a: the credential file is mode 600.
    cred_mode=$(stat -c '%a' "${CRED}")
    test "${cred_mode}" = "600"
    CHECK_RESULT $? 0 0 "credential file mode is ${cred_mode}, expected 600"

    # Expected result 2b: mounting succeeds and negotiates cifs 3.x. The dialect is read
    # out of findmnt's option list and compared numerically: pinning the literal
    # "vers=3.1.1" turned a working 3.0.2 negotiation into a red.
    mount -t cifs //127.0.0.1/tc "${MNT}" -o credentials="${CRED}" >"${TEST_DIR}/mount.log" 2>&1
    mount_rc=$?
    fstype=$(findmnt -n -o FSTYPE "${MNT}" 2>/dev/null)
    options=$(findmnt -n -o OPTIONS "${MNT}" 2>/dev/null)
    vers=$(printf '%s\n' "${options}" | tr ',' '\n' | sed -n 's/^vers=//p')
    test "${mount_rc}" -eq 0 && test "${fstype}" = "cifs" && test -n "${vers}" &&
        awk -F. -v v="${vers}" 'BEGIN {exit !(v + 0 >= 3.0)}'
    CHECK_RESULT $? 0 0 "CIFS mount/version mismatch: rc=${mount_rc} fstype='${fstype}' vers='${vers}' options='${options}': $(cat "${TEST_DIR}/mount.log")"

    # Expected result 2c: mount options show the authenticated user.
    printf '%s\n' "${options}" | grep -q "username=${SMB_USER}"
    CHECK_RESULT $? 0 0 "username is missing from mount options: '${options}'"

    # Expected result 3a: the file inside the mount point matches the source md5.
    echo "cifs-data" >"${TEST_DIR}/source.txt"
    source_md5=$(md5sum "${TEST_DIR}/source.txt" | awk '{print $1}')
    cp -f "${TEST_DIR}/source.txt" "${MNT}/file.txt" 2>"${TEST_DIR}/cp.log"
    cp_rc=$?
    CHECK_RESULT "${cp_rc}" 0 0 "copy into CIFS mount failed, rc=${cp_rc}: $(cat "${TEST_DIR}/cp.log")"
    md5_mount=$(md5sum "${MNT}/file.txt" 2>/dev/null | awk '{print $1}')
    [ -n "${md5_mount}" ]
    CHECK_RESULT $? 0 0 "md5_mount='${md5_mount}' source_md5='${source_md5}' (empty means md5sum found no file)"
    test "${md5_mount}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5_mount='${md5_mount}' source_md5='${source_md5}'"

    # Expected result 3b: the share directory sees the same md5.
    md5_share=$(md5sum "${SHARE_DIR}/file.txt" | awk '{print $1}')
    test "${md5_share}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5 on the server side mismatch: ${md5_share}/${source_md5}"

    # Expected result 3c: after remount the md5 is still identical.
    umount "${MNT}"
    mount -t cifs //127.0.0.1/tc "${MNT}" -o credentials="${CRED}" >"${TEST_DIR}/remount.log" 2>&1
    remount_rc=$?
    md5_remount=$(md5sum "${MNT}/file.txt" | awk '{print $1}')
    test "${remount_rc}" -eq 0 && test "${md5_remount}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "md5 after remount mismatch: rc=${remount_rc} md5=${md5_remount}/${source_md5}"

    # Expected result 4a: a read-only remount succeeds.
    umount "${MNT}"
    mount -t cifs //127.0.0.1/tc "${MNT}" -o credentials="${CRED}",ro >"${TEST_DIR}/ro-mount.log" 2>&1
    ro_mount_rc=$?
    test "${ro_mount_rc}" -eq 0 && printf '%s\n' "$(findmnt -n -o OPTIONS "${MNT}" 2>/dev/null)" | grep -qw "ro"
    CHECK_RESULT $? 0 0 "read-only mount failed, rc=${ro_mount_rc}: $(cat "${TEST_DIR}/ro-mount.log")"

    # Expected result 4b/4c: writing on the read-only mount fails and leaves nothing
    # behind. The redirect itself is what fails, so the group carries the stderr
    # capture; attaching 2> to echo alone leaves the log empty. Judged on the rc and
    # on the file not existing, not on the English EROFS sentence.
    { echo "must-fail" >"${MNT}/ro.txt"; } 2>"${TEST_DIR}/ro-write.log"
    ro_write_rc=$?
    test "${ro_write_rc}" -ne 0 && test ! -e "${MNT}/ro.txt" && test ! -e "${SHARE_DIR}/ro.txt"
    CHECK_RESULT $? 0 0 "writing to a read-only mount did not fail as a refused write, rc=${ro_write_rc}, target exists=$(ls -l "${MNT}/ro.txt" 2>&1): $(cat "${TEST_DIR}/ro-write.log")"

    # Expected result 5: mounting with a wrong password is denied and leaves no mount.
    # Judged on the mount rc plus the mount table; "mount error(13): Permission denied"
    # is cifs-utils' wording over an errno, and the errno is what the rc carries.
    umount "${MNT}"
    printf 'username=%s\npassword=WrongPass@1\n' "${SMB_USER}" >"${TEST_DIR}/bad-cred"
    chmod 600 "${TEST_DIR}/bad-cred"
    mount -t cifs //127.0.0.1/tc "${BAD_MNT}" -o credentials="${TEST_DIR}/bad-cred" >"${TEST_DIR}/bad-mount.log" 2>&1
    bad_rc=$?
    bad_mounted=$(findmnt -n -o TARGET "${BAD_MNT}" 2>/dev/null)
    LOG_INFO "wrong-password mount: rc=${bad_rc}, findmnt='${bad_mounted}': $(cat "${TEST_DIR}/bad-mount.log")"
    test "${bad_rc}" -ne 0 && test -z "${bad_mounted}"
    CHECK_RESULT $? 0 0 "wrong-password mount mismatch, rc=${bad_rc} mounted='${bad_mounted}': $(cat "${TEST_DIR}/bad-mount.log")"

    # Expected result 6a: /mnt/cifs is unmounted.
    umount "${MNT}" 2>/dev/null
    test -z "$(findmnt -n "${MNT}" 2>/dev/null)"
    CHECK_RESULT $? 0 0 "mount point ${MNT} is still mounted"

    # Expected result 6b: both mount point directories are removed.
    rmdir "${MNT}" "${BAD_MNT}"
    test ! -e "${MNT}" && test ! -e "${BAD_MNT}"
    CHECK_RESULT $? 0 0 "mount point directories were not removed"

    # Expected result 6c: the credential file is removed.
    rm -f "${CRED}"
    test ! -e "${CRED}"
    CHECK_RESULT $? 0 0 "credential file was not removed"

    # Expected result 6d: smb is stopped.
    systemctl stop smb
    smb_state=$(systemctl is-active smb 2>/dev/null)
    test "${smb_state}" != "active"
    CHECK_RESULT $? 0 0 "smb is still active"

    # Expected result 6e: the [tc] share is gone and the account is back to the state
    # pre_test found it in: removed when this case created it, left in place when it
    # already existed (deleting a pre-existing account was a side effect the case never
    # restored).
    if [ -f "${TEST_DIR}/smb.conf.bak" ]; then
        cp -f "${TEST_DIR}/smb.conf.bak" /etc/samba/smb.conf
    else
        sed -i '/^\[tc\]$/,/^$/d' /etc/samba/smb.conf
    fi
    if [ -f "${TEST_DIR}/user_created" ]; then
        smbpasswd -x "${SMB_USER}" >/dev/null 2>&1
        userdel -rf "${SMB_USER}" >/dev/null 2>&1
        account_state=removed
        ! id -u "${SMB_USER}" >/dev/null 2>&1
        account_rc=$?
    else
        account_state=pre-existing
        id -u "${SMB_USER}" >/dev/null 2>&1
        account_rc=$?
    fi
    ! grep -q "^\[tc\]" /etc/samba/smb.conf
    CHECK_RESULT $? 0 0 "share section [tc] still exists in /etc/samba/smb.conf"
    CHECK_RESULT "${account_rc}" 0 0 "account state of ${SMB_USER} is wrong: expected ${account_state}"

    # Expected result 6f: the share directory and the test file inside it are removed.
    # The file has to be there before the removal: `test ! -e` on it after `rm -rf` of
    # its parent is true by construction, so the old second conjunct could not fail.
    test -e "${SHARE_DIR}/file.txt"
    CHECK_RESULT $? 0 0 "the share file is missing before the cleanup, so the removal check below would be vacuous: $(ls -l "${SHARE_DIR}" 2>&1)"
    rm -rf "${SHARE_DIR}"
    test ! -d "${SHARE_DIR}"
    CHECK_RESULT $? 0 0 "share directory was not removed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if mountpoint -q "${MNT}" 2>/dev/null; then
        umount -l "${MNT}" >/dev/null 2>&1
    fi
    if mountpoint -q "${BAD_MNT}" 2>/dev/null; then
        umount -l "${BAD_MNT}" >/dev/null 2>&1
    fi
    systemctl stop smb >/dev/null 2>&1
    if [ -f "${TEST_DIR}/smb.conf.bak" ]; then
        cp -f "${TEST_DIR}/smb.conf.bak" /etc/samba/smb.conf
        systemctl restart smb >/dev/null 2>&1
    fi
    # Only remove what pre_test created; a pre-existing account is left alone.
    if [ -f "${TEST_DIR}/user_created" ]; then
        smbpasswd -x "${SMB_USER}" >/dev/null 2>&1
        userdel -rf "${SMB_USER}" >/dev/null 2>&1
    fi
    rmdir "${MNT}" "${BAD_MNT}" >/dev/null 2>&1
    rm -rf "${SHARE_DIR}" "${TEST_DIR}" "${MNT}" "${BAD_MNT}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
