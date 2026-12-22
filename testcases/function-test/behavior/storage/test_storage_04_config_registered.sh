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
# @Desc   : storage A02: the shipped rsyslog.conf is registered as a config file in rpm
# @TC     : TC-FT-STO-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_storage_04_config_registered"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! dnf -y install rsyslog >"${TEST_DIR}/install.log" 2>&1; then
        LOG_ERROR "Precondition failed: cannot install rsyslog: $(tail -n 5 "${TEST_DIR}/install.log" | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -qc rsyslog >"${TEST_DIR}/config.list" 2>&1
    config_rc=$?
    hit=$(grep -c '^/etc/rsyslog.conf$' "${TEST_DIR}/config.list")
    listed=$(tr '\n' '|' <"${TEST_DIR}/config.list")
    LOG_INFO "rpm -qc rc=${config_rc} hits=${hit} list='${listed}'"

    # rpm -qc 为空说明打包时漏了 %config：升级会直接覆盖用户配置。
    assert_eq "rpm_qc_rc=${config_rc} conf_hits=${hit}" \
        "rpm_qc_rc=0 conf_hits=1" \
        "rpm -qc rsyslog must list /etc/rsyslog.conf as a config file"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dnf -y remove rsyslog >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
