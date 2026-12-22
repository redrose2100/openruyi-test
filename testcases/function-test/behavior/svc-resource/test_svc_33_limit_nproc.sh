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
# @Desc   : svc-resource D03: LimitNPROC=32 is enforced for the service process
# @TC     : TC-FT-SVC-33

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_33.service"
OUT="/run/oeft_svc_33.nproc"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    rm -f "${OUT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi LimitNPROC fixture
[Service]
Type=simple
LimitNPROC=32
ExecStart=/bin/sh -c 'ulimit -u > /run/oeft_svc_33.nproc; sleep 60'
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    limit=""
    for _try in $(seq 1 20); do
        [ -s "${OUT}" ] && limit=$(tr -d ' \n' <"${OUT}")
        [ -n "${limit}" ] && break
        sleep 0.2
    done
    LOG_INFO "ulimit -u in service='${limit}'"

    assert_eq "service_nproc=${limit:-<none>}" \
        "service_nproc=32" \
        "LimitNPROC=32 must be visible as ulimit -u inside the service process (D03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f "${OUT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
