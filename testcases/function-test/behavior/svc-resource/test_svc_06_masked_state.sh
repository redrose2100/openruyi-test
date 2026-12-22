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
# @Desc   : svc-resource C01: mask makes the unit unmaskable-to-start and is-enabled=masked
# @TC     : TC-FT-SVC-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_06.service"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl readlink
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi masked state fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl mask "${UNIT}" >"/tmp/oeft_svc_06.mask" 2>&1
    mask_rc=$?
    is_enabled=$(systemctl is-enabled "${UNIT}" 2>/dev/null)
    target=$(readlink "/etc/systemd/system/${UNIT}" 2>/dev/null)
    systemctl start "${UNIT}" >"/tmp/oeft_svc_06.start" 2>&1
    start_rc=$?
    # 解除 mask 后再启动一次，作为"start 本身可用"的正对照。
    systemctl unmask "${UNIT}" >/dev/null 2>&1
    systemctl start "${UNIT}" >"/tmp/oeft_svc_06.start2" 2>&1
    start2_rc=$?
    systemctl stop "${UNIT}" >/dev/null 2>&1

    masked_state="no"
    [ "${is_enabled}" = "masked" ] && [ "${target}" = "/dev/null" ] && masked_state="yes"
    blocked="no"
    [ "${start_rc}" -ne 0 ] && blocked="yes"
    LOG_INFO "mask=${mask_rc} is_enabled=${is_enabled} target=${target} start=${start_rc} start_after_unmask=${start2_rc}"

    assert_eq "masked=${masked_state} start_blocked=${blocked} start_after_unmask=${start2_rc}" \
        "masked=yes start_blocked=yes start_after_unmask=0" \
        "mask must link the unit to /dev/null, report masked and reject start (C01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl unmask "${UNIT}" >/dev/null 2>&1
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_06.mask /tmp/oeft_svc_06.start /tmp/oeft_svc_06.start2
    LOG_INFO "End to restore the test environment."
}

main "$@"
