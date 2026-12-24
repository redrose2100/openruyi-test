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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: no installed package has a BUILDTIME in the future or before 2000-01-01, so provenance metadata is plausible
# @TC        :   TC-SEC-SCW2-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_11_buildtime"
QF="${TEST_DIR}/buildtime.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 180 rpm -qa --qf '%{NAME}\t%{BUILDTIME}\n' >"${QF}" 2>"${TEST_DIR}/rpm.err"
    now=$(date +%s)
    upper=$((now + 86400))
    lower=946684800
    total=0
    bad=""
    while IFS=$'\t' read -r pkg bt; do
        [ "${pkg}" = "gpg-pubkey" ] && continue
        total=$((total + 1))
        case "${bt}" in
            '' | *[!0-9]*) bad="${bad}${pkg}=<unparsed:${bt}> " ; continue ;;
        esac
        if [ "${bt}" -gt "${upper}" ] || [ "${bt}" -lt "${lower}" ]; then
            bad="${bad}${pkg}=${bt} "
        fi
    done <"${QF}"
    LOG_INFO "已安装包 ${total} 个, BUILDTIME 越界: ${bad:-<none>} (允许区间 ${lower}..${upper})"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=package-buildtime expected=within-sane-window actual_total=%s bad=%s window=%s..%s\n' \
        "${total}" "${bad:-none}" "${lower}" "${upper}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望所有包 BUILDTIME 在 2000-01-01 至 now+1d 之间, 实测 ${total} 个包中越界: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
