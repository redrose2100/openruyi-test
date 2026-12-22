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
# @Desc   : storage: nosuid mount option really suppresses a setuid-root binary
# @TC     : TC-FT-STO-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_08_nosuid_effective"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd mkfs.ext4 mount umount losetup runuser truncate
    if ! id -u nobody >/dev/null 2>&1; then
        LOG_ERROR "Precondition failed: user nobody is absent (expected id -u nobody success, actual non-zero)"
        exit 1
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tmp_disk 64M nosuid || { LOG_ERROR "Precondition failed: cannot create image"; exit 1; }
    if ! loop_dev "${TMP_DISK_PATH}"; then
        fixture_skip no_loop_device "losetup -f on ${TMP_DISK_PATH} returned no block device"
    fi
    mkfs.ext4 -q -F "${LOOP_DEV}" >"${TEST_DIR}/mkfs.log" 2>&1
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: mkfs.ext4 ${LOOP_DEV}: $(tail -n 5 "${TEST_DIR}/mkfs.log" | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mount -o nosuid "${LOOP_DEV}" "$(mktemp -d "${TMPDIR:-/tmp}/ftmnt.XXXXXX")" >"${TEST_DIR}/mount.log" 2>&1
    mnt=$(findmnt -rno TARGET -S "${LOOP_DEV}" 2>/dev/null | head -n 1)
    if [ -z "${mnt}" ]; then
        LOG_ERROR "Precondition failed: nosuid mount of ${LOOP_DEV} did not appear in findmnt: $(tr '\n' ' ' <"${TEST_DIR}/mount.log")"
        assert_eq "mount=missing" "mount=present" "nosuid mount must be visible in findmnt"
        LOG_INFO "End to run test."
        return 0
    fi
    MOUNT_POINT="${mnt}"
    # 用 /usr/bin/id 的副本做 setuid 测试：root 运行时会被降权到 nobody。
    cp -f /usr/bin/id "${MOUNT_POINT}/id"
    chmod 4755 "${MOUNT_POINT}/id"
    suid_bits=$(stat -c '%a' "${MOUNT_POINT}/id")
    runuser -u nobody -- "${MOUNT_POINT}/id" -u >"${TEST_DIR}/euid.out" 2>"${TEST_DIR}/euid.err"
    run_rc=$?
    euid=$(tr -d '\n' <"${TEST_DIR}/euid.out")
    opts=$(findmnt -no OPTIONS "${MOUNT_POINT}" 2>/dev/null)
    LOG_INFO "mount options='${opts}' setuid file mode=${suid_bits} runuser_rc=${run_rc} euid='${euid}'"

    # nosuid 生效的两个证据：选项在 findmnt 里可见，且 setuid 位不产生 root 身份。
    case ",${opts}," in
    *,nosuid,*) opt_state="present" ;;
    *) opt_state="missing" ;;
    esac
    root_state="no"
    [ "${euid}" = "0" ] && root_state="yes"
    assert_eq "option=${opt_state} euid=${euid:-<none>} got_root=${root_state}" \
        "option=present euid=65534 got_root=no" \
        "nosuid on the loop mount must prevent the setuid copy from running as root"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${MOUNT_POINT}" ] && mountpoint -q "${MOUNT_POINT}" 2>/dev/null; then
        umount -l "${MOUNT_POINT}" >/dev/null 2>&1
        rmdir "${MOUNT_POINT}" >/dev/null 2>&1
    fi
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
