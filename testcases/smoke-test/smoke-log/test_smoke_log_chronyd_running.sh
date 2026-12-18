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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: the chronyd service is active and running as a process
# @TC        :   TC-SMOKE-LOG-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_chronyd_running"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "chrony package: $(rpm -q chrony 2>&1 || true)"
    LOG_INFO "chronyd is-enabled: $(systemctl is-enabled chronyd 2>&1 || true)"
    LOG_INFO "chronyd is-active: $(systemctl is-active chronyd 2>&1 || true)"
    LOG_INFO "chronyd status: $(systemctl status --no-pager --lines=0 chronyd 2>&1 || true)"
    if ! systemctl is-active --quiet chronyd; then
        LOG_INFO "chronyd journal (tail 20): $(journalctl -u chronyd -n 20 --no-pager 2>&1 || true)"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    state=$(systemctl is-active chronyd.service 2>"${TEST_DIR}/active.err")
    pids=$(proc_pids_by_name chronyd | wc -l)
    tracked=$(chronyc tracking 2>/dev/null | head -n 1)

    test "${state}" = "active" && test "${pids}" -ge 1
    CHECK_RESULT $? 0 0 "chronyd 服务应为 active 且有守护进程, 实际: state='${state}' pids=${pids} tracking='${tracked}' stderr='$(cat "${TEST_DIR}/active.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
