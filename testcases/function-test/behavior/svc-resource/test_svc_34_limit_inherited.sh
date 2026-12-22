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
# @Desc   : svc-resource D03: the service's ulimit is inherited by its children (cannot be bypassed)
# @TC     : TC-FT-SVC-34

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=120
UNIT="oeft_svc_34.service"
OUT="/run/oeft_svc_34.inherit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl
    remove_temp_unit "${UNIT}"
    rm -f "${OUT}"
    cat >"/etc/systemd/system/${UNIT}" <<'UNIT'
[Unit]
Description=openruyi ulimit inheritance fixture
[Service]
Type=simple
LimitNOFILE=128
ExecStart=/bin/sh -c 'ulimit -n > /run/oeft_svc_34.inherit; sh -c "ulimit -n" >> /run/oeft_svc_34.inherit; sleep 60'
UNIT
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start "${UNIT}" >/dev/null 2>&1
    lines=""
    for _try in $(seq 1 20); do
        if [ -s "${OUT}" ]; then
            lines=$(tr '\n' ',' <"${OUT}")
            case "${lines}" in
            *,128,128,*) break ;;
            esac
        fi
        sleep 0.2
    done
    LOG_INFO "parent+child ulimit -n='${lines}'"
    inherited="no"
    [ "${lines}" = "128,128," ] && inherited="yes"

    assert_eq "parent_child_inherit=${inherited} values='${lines:-<none>}'" \
        "parent_child_inherit=yes values='128,128,'" \
        "a child of the service must inherit LimitNOFILE=128 and cannot raise it (D03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    remove_temp_unit "${UNIT}"
    rm -f "${OUT}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
