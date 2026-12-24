#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : ns-unshare 13: a mapped-root user namespace must not gain write access to /etc/shadow
# @TC     : TC-FT-NS-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_ns_13"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare setpriv
    w5_user_ns_required
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cp -p /etc/shadow "${TEST_DIR}/shadow.before" 2>/dev/null
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    inside=$(w5_as_nobody unshare --user --map-root-user bash -c \
        'echo w5-probe >> /etc/shadow 2>/dev/null; echo "write_rc=$?"; id -u' 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    write_rc=$(printf '%s\n' "${inside}" | sed -n 's/^write_rc=//p')
    inside_uid=$(printf '%s\n' "${inside}" | sed -n '/^[0-9]*$/p' | tail -n 1)
    shadow_ok="yes"
    cmp -s /etc/shadow "${TEST_DIR}/shadow.before" 2>/dev/null || shadow_ok="no"
    denied="no"
    [ "${write_rc}" = "1" ] && denied="yes"
    LOG_INFO "inner_rc=${inner_rc} inside_uid='${inside_uid}' write_rc=${write_rc} shadow_unchanged=${shadow_ok} inside='$(printf '%s' "${inside}" | tr '\n' '|')' in_err='$(w5_evidence "${TEST_DIR}/in.err")'"

    assert_eq "inside_uid='${inside_uid}' shadow_write_rc=${write_rc} shadow_file_unchanged=${shadow_ok}" \
        "inside_uid='0' shadow_write_rc=1 shadow_file_unchanged=yes" \
        "namespace-root is uid 0 only inside: writing /etc/shadow must stay EACCES and the file must not change"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/shadow.before" ]; then
        cp -p "${TEST_DIR}/shadow.before" /etc/shadow 2>/dev/null || LOG_WARN "post_test: could not restore /etc/shadow from the pre-test copy"
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
