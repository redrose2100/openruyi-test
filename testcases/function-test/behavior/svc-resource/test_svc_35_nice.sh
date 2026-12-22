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
# @Desc   : svc-resource D04: Nice=10 is applied to the service's main process
# @TC     : TC-FT-SVC-35

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_35.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi nice fixture
[Service]
Type=simple
Nice=10
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    pid=$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)
    nice_value=""
    if [ -n "${pid}" ] && [ "${pid}" != "0" ] && [ -r "/proc/${pid}/stat" ]; then
        # /proc/<pid>/stat 第 19 个字段是 nice（注意 comm 括号内可能有空格，先去掉前两段）。
        nice_value=$(awk '{sub(/^.*\) /, ""); print $17}' "/proc/${pid}/stat" 2>/dev/null)
    fi
    unit_nice=$(systemctl show -p Nice --value "${UNIT}" 2>/dev/null)
    LOG_INFO "pid=${pid} /proc nice='${nice_value}' unit Nice=${unit_nice}"

    assert_eq "nice=${nice_value:-<none>}" \
        "nice=10" \
        "Nice=10 must be visible as field 19 of /proc/MainPID/stat (D04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
