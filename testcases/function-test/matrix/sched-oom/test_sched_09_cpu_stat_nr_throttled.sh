#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : sched-oom 09: a 10% cpu.max quota is counted in cpu.stat nr_throttled
# @TC     : TC-FT-SCHED-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_09"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_09 cpu
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '10000 100000\n' >"${W5_CG}/cpu.max"
    quota=$(cat "${W5_CG}/cpu.max" 2>/dev/null)
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/burn.log" python3 "${W5_PROBE}" burn 3
    burner=${W5_PID}
    wait "${burner}" >/dev/null 2>&1
    nr_throttled=$(awk '/^nr_throttled/ {print $2}' "${W5_CG}/cpu.stat" 2>/dev/null)
    throttled_usec=$(awk '/^throttled_usec/ {print $2}' "${W5_CG}/cpu.stat" 2>/dev/null)
    usage_usec=$(awk '/^usage_usec/ {print $2}' "${W5_CG}/cpu.stat" 2>/dev/null)
    seen="no"
    [ -n "${nr_throttled}" ] && [ "${nr_throttled}" -ge 1 ] 2>/dev/null && seen="yes"
    LOG_INFO "cpu.max='${quota}' usage_usec=${usage_usec:-<none>} nr_throttled=${nr_throttled:-<none>} throttled_usec=${throttled_usec:-<none>} burn_log='$(w5_evidence "${TEST_DIR}/burn.log")'"

    assert_eq "cpu_max='${quota}' nr_throttled_positive=${seen}" \
        "cpu_max='10000 100000' nr_throttled_positive=yes" \
        "a 3s busy loop under a 10% cpu.max quota must be throttled at least once"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
