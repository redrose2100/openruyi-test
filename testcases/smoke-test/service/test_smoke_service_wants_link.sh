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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: sshd is pulled in by multi-user.target (wants link or WantedBy)
# @TC        :   TC-SMOKE-SERVICE-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_wants_link"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ls -l /etc/systemd/system/multi-user.target.wants/ >"${TEST_DIR}/wants.log" 2>"${TEST_DIR}/wants.err"
    link_hits=$(grep -c 'sshd.service' "${TEST_DIR}/wants.log")
    wanted_by=$(systemctl show -p WantedBy sshd 2>/dev/null | sed 's/^WantedBy=//')
    wanted_hits=$(printf '%s' "${wanted_by}" | grep -c 'multi-user.target')
    # 两种落地形态都算过：wants 目录里的链接，或 unit 自报 WantedBy。
    test "${link_hits}" -ge 1 || test "${wanted_hits}" -ge 1
    CHECK_RESULT $? 0 0 "sshd 应被 multi-user.target 拉起(wants 链接或 WantedBy 命中其一), 实际: link_hits=${link_hits} wanted_by='${wanted_by}' wants_list='$(tr '\n' '|' <"${TEST_DIR}/wants.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/wants.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
