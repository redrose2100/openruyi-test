#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H02: pam_pwquality rejects an obviously weak password through pwscore
# @TC     : TC-FT-AUTH-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v pwscore >/dev/null 2>&1 || DNF_INSTALL libpwquality
    require_cmd pwscore
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    weak_rc=0
    printf '%s\n' 'abc' | pwscore >/tmp/ft_auth_07_weak.log 2>&1
    weak_rc=$?
    strong_rc=0
    printf '%s\n' 'OpenRuyi-Ft-2026!' | pwscore >/tmp/ft_auth_07_strong.log 2>&1
    strong_rc=$?
    rejected=no
    [ "${weak_rc}" -ne 0 ] && [ "${strong_rc}" -eq 0 ] && rejected=yes
    LOG_INFO "weak_rc=${weak_rc} strong_rc=${strong_rc} weak_msg=$(tr '\n' '|' </tmp/ft_auth_07_weak.log) rejected=${rejected}"

    assert_eq "weak_rejected=${rejected}" \
        "weak_rejected=yes" \
        "pwquality must reject 'abc' and accept a strong password (H02): weak_rc=${weak_rc} strong_rc=${strong_rc}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_07_weak.log /tmp/ft_auth_07_strong.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
