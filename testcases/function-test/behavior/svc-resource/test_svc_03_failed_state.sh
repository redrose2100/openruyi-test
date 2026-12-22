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
# @Desc   : svc-resource C01: a unit whose ExecStart fails reaches failed state
# @TC     : TC-FT-SVC-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_03.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi failed state fixture
[Service]
Type=simple
ExecStart=/bin/false
Restart=no
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >"/tmp/oeft_svc_03.start" 2>&1
    start_rc=$?
    active_state=$(systemctl show -p ActiveState --value "${UNIT}" 2>/dev/null)
    result=$(systemctl show -p Result --value "${UNIT}" 2>/dev/null)
    is_active=$(systemctl is-active "${UNIT}" 2>/dev/null)
    LOG_INFO "start rc=${start_rc} ActiveState=${active_state} Result=${result} is_active=${is_active}"

    # start 本身可能返回非零（同步等待失败），判定以 unit 状态为准。
    assert_eq "ActiveState=${active_state} Result=${result} is_active=${is_active}" \
        "ActiveState=failed Result=exit-code is_active=failed" \
        "a unit whose ExecStart exits 1 must be failed, not silently inactive (C01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_03.start
    LOG_INFO "End to restore the test environment."
}

main "$@"
