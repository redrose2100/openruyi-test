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
# @Desc      :   root changes hostname with hostnamectl and restores it
# @TC        :   TC-TR-0007-01
# @Upstream  :   testcases/functional/system/TC-TR-0007-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

HOSTNAME_FILE="/etc/hostname"
NEW_HOSTNAME="ruyi-hostname-test"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if [ "$(id -u)" -ne 0 ]; then
        # Without root hostnamectl can only fail; that is a failure of the run, not
        # an environment verdict.
        LOG_ERROR "this case must run as root to modify the hostname; current uid=$(id -u)"
        exit 1
    fi
    rm -rf /tmp/oe_test_system_hostname
    mkdir -p /tmp/oe_test_system_hostname
    ORIGINAL_HOSTNAME=$(hostname)
    if [ -z "${ORIGINAL_HOSTNAME}" ]; then
        LOG_ERROR "cannot read the current hostname, the restore target is unknown"
        exit 1
    fi

    printf '%s\n' "${ORIGINAL_HOSTNAME}" >/tmp/oe_test_system_hostname/original_hostname
    cp -f "${HOSTNAME_FILE}" /tmp/oe_test_system_hostname/hostname.bak
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: hostname and hostnamectl --static agree. /etc/hostname is
    # a %ghost file that the image templates, so its content is only logged.
    hostname_out=$(hostname)
    hostnamectl_out=$(hostnamectl --static 2>/dev/null)
    file_out=$(cat "${HOSTNAME_FILE}")
    file_is_placeholder=0
    case "${file_out}" in
        ""|*\?*) file_is_placeholder=1 ;;
    esac
    LOG_INFO "baseline /etc/hostname content: '${file_out}' placeholder=${file_is_placeholder}"
    test "${hostname_out}" = "${ORIGINAL_HOSTNAME}" &&
        test "${hostnamectl_out}" = "${hostname_out}"
    CHECK_RESULT $? 0 0 "baseline hostname mismatch: hostname='${hostname_out}' hostnamectl='${hostnamectl_out}' file='${file_out}'"

    # Expected result 2: the set-hostname command reports no error.
    hostnamectl set-hostname "${NEW_HOSTNAME}" >/tmp/oe_test_system_hostname/set.log 2>&1
    set_rc=$?
    test "${set_rc}" -eq 0 && test ! -s /tmp/oe_test_system_hostname/set.log
    CHECK_RESULT $? 0 0 "hostnamectl set-hostname failed, rc=${set_rc}: $(cat /tmp/oe_test_system_hostname/set.log)"

    # Expected result 3: hostnamectl shows the new hostname. /etc/hostname is
    # compared only when the image keeps real content there.
    new_hostname_now=$(hostname)
    new_hostnamectl_now=$(hostnamectl --static 2>/dev/null)
    new_file_now=$(cat "${HOSTNAME_FILE}")
    test "${new_hostname_now}" = "${NEW_HOSTNAME}" &&
        test "${new_hostnamectl_now}" = "${NEW_HOSTNAME}"
    CHECK_RESULT $? 0 0 "new hostname not applied: hostname='${new_hostname_now}' hostnamectl='${new_hostnamectl_now}'"
    if [ "${file_is_placeholder}" -eq 1 ]; then
        LOG_WARN "skip: /etc/hostname is a %ghost placeholder in this image, not asserting it follows the runtime hostname"
    else
        test "${new_file_now}" = "${NEW_HOSTNAME}"
        CHECK_RESULT $? 0 0 "new hostname not written to /etc/hostname: file='${new_file_now}'"
    fi

    # Expected result 4: restoring the original hostname reports no error.
    hostnamectl set-hostname "${ORIGINAL_HOSTNAME}" >/tmp/oe_test_system_hostname/restore.log 2>&1
    restore_rc=$?
    test "${restore_rc}" -eq 0 && test ! -s /tmp/oe_test_system_hostname/restore.log
    CHECK_RESULT $? 0 0 "hostnamectl restore failed, rc=${restore_rc}: $(cat /tmp/oe_test_system_hostname/restore.log)"

    # Expected result 5: the runtime hostname is back to the original, and so is
    # /etc/hostname when the image maintains real content there.
    restored_file=$(cat "${HOSTNAME_FILE}")
    restored_hostname=$(hostname)
    test "${restored_hostname}" = "${ORIGINAL_HOSTNAME}"
    CHECK_RESULT $? 0 0 "hostname was not restored: runtime='${restored_hostname}' file='${restored_file}'"
    if [ "${file_is_placeholder}" -eq 1 ]; then
        LOG_WARN "skip: /etc/hostname is a %ghost placeholder in this image, not asserting it is restored to the original hostname"
    else
        test "${restored_file}" = "${ORIGINAL_HOSTNAME}"
        CHECK_RESULT $? 0 0 "restored /etc/hostname does not hold the original hostname: file='${restored_file}'"
    fi
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -s /tmp/oe_test_system_hostname/hostname.bak ] && [ -s /tmp/oe_test_system_hostname/original_hostname ]; then
        hostnamectl set-hostname "$(cat /tmp/oe_test_system_hostname/original_hostname)" >/dev/null 2>&1
        cp -f /tmp/oe_test_system_hostname/hostname.bak "${HOSTNAME_FILE}"
    fi
    rm -rf /tmp/oe_test_system_hostname
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
