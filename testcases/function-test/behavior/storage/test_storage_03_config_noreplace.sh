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
# @Desc   : storage A02: a %config(noreplace) file keeps local edits across reinstall
# @TC     : TC-FT-STO-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_storage_03_config_noreplace"
PKG="rsyslog"
CONF="/etc/rsyslog.conf"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! dnf -y install "${PKG}" >"${TEST_DIR}/install.log" 2>&1; then
        LOG_ERROR "Precondition failed: dnf install ${PKG} failed (expected rc=0): $(tail -n 5 "${TEST_DIR}/install.log" | tr '\n' ' ')"
        exit 1
    fi
    if [ ! -f "${CONF}" ]; then
        LOG_ERROR "Precondition failed: ${PKG} did not ship ${CONF} (expected file present, actual missing)"
        exit 1
    fi
    # 备份原文件：reinstall 会留下 .rpmnew，post_test 必须把两件都清掉。
    cp -f "${CONF}" "${TEST_DIR}/conf.orig"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '\n# openruyi function-test local edit\n' >>"${CONF}"
    edit_rc=$?
    dnf -y reinstall "${PKG}" >"${TEST_DIR}/reinstall.log" 2>&1
    reinstall_rc=$?
    marker="missing"
    grep -Fq 'openruyi function-test local edit' "${CONF}" && marker="present"
    rpmnew="missing"
    [ -e "${CONF}.rpmnew" ] && rpmnew="present"

    assert_eq "edit=${edit_rc} reinstall=${reinstall_rc} marker=${marker} rpmnew=${rpmnew}" \
        "edit=0 reinstall=0 marker=present rpmnew=present" \
        "dnf reinstall of ${PKG} must keep /etc edits (%config noreplace) and ship .rpmnew"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/conf.orig" ]; then
        cp -f "${TEST_DIR}/conf.orig" "${CONF}"
    fi
    rm -f "${CONF}.rpmnew" "${CONF}.rpmsave"
    dnf -y remove "${PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
