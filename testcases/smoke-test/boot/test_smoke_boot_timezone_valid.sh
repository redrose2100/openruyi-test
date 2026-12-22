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
# @Desc      :   Smoke test: the timezone is a valid zoneinfo name and /etc/localtime is set
# @TC        :   TC-SMOKE-BOOT-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_timezone_valid"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tz=$(timedatectl show -p Timezone --value 2>/dev/null)
    link_target=$(readlink -f /etc/localtime 2>/dev/null)
    if [ -z "${tz}" ]; then
        tz=$(printf '%s' "${link_target}" | sed -n 's#.*/zoneinfo/##p')
    fi

    test -r /etc/localtime && test -n "${tz}" && test -f "/usr/share/zoneinfo/${tz}"
    CHECK_RESULT $? 0 0 "时区应为 zoneinfo 中存在的时区名, 实际: tz='${tz}' localtime='${link_target}' zoneinfo=$(test -f "/usr/share/zoneinfo/${tz}" && echo present || echo missing)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
