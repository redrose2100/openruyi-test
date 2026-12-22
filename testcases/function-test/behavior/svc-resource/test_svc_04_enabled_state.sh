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
# @Desc   : svc-resource C01: enable creates the wants symlink and is-enabled says enabled
# @TC     : TC-FT-SVC-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_04.service"
LINK="/etc/systemd/system/multi-user.target.wants/${UNIT}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi enabled state fixture
[Service]
Type=simple
ExecStart=/usr/bin/sleep 600
[Install]
WantedBy=multi-user.target
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl enable "${UNIT}" >"/tmp/oeft_svc_04.enable" 2>&1
    enable_rc=$?
    is_enabled=$(systemctl is-enabled "${UNIT}" 2>/dev/null)
    link_state="missing"
    [ -L "${LINK}" ] && link_state="present"
    link_target=$(readlink "${LINK}" 2>/dev/null)

    assert_eq "enable=${enable_rc} is_enabled=${is_enabled} wants_link=${link_state} target=${link_target:-<none>}" \
        "enable=0 is_enabled=enabled wants_link=present target=/etc/systemd/system/${UNIT}" \
        "enable must create the multi-user.target.wants symlink and report enabled (C01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f /tmp/oeft_svc_04.enable
    LOG_INFO "End to restore the test environment."
}

main "$@"
