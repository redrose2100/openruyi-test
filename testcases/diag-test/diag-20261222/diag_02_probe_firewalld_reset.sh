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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Diag: poison permanent firewalld state, then prove firewalld_reset clears it
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/diag-test/diag-20261222/firewalld_reset.sh"

EXECUTE_T=600

# Print one FWDIAG line per executed command: step, rc and the stdout on one line.
function _fwdiag_log() {
    local step=$1
    local rc=$2
    local out=$3
    LOG_INFO "FWDIAG step=${step} rc=${rc} out=$(printf '%s' "${out}" | tr '\n' ' ')"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL firewalld
    FIREWALLD_START
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local out
    local rc
    local target

    # a) Poison the runtime target. It must be the runtime copy: step3
    #    (--runtime-to-permanent) copies runtime over permanent, so poisoning
    #    only the permanent zone would be erased by step3 itself.
    out=$(sudo firewall-cmd --set-target=DROP 2>&1)
    rc=$?
    _fwdiag_log 1 "${rc}" "${out}"
    CHECK_RESULT "${rc}" 0 0 "step1: --set-target=DROP failed"

    out=$(sudo firewall-cmd --add-icmp-block-inversion 2>&1)
    rc=$?
    _fwdiag_log 2 "${rc}" "${out}"
    CHECK_RESULT "${rc}" 0 0 "step2: --add-icmp-block-inversion failed"

    out=$(sudo firewall-cmd --runtime-to-permanent 2>&1)
    rc=$?
    _fwdiag_log 3 "${rc}" "${out}"
    CHECK_RESULT "${rc}" 0 0 "step3: --runtime-to-permanent failed"

    out=$(sudo firewall-cmd --reload 2>&1)
    rc=$?
    _fwdiag_log 4 "${rc}" "${out}"
    CHECK_RESULT "${rc}" 0 0 "step4: --reload failed"

    # b) Prove the poison is actually in effect.
    out=$(firewall-cmd --query-icmp-block-inversion 2>&1)
    rc=$?
    _fwdiag_log 5 "${rc}" "${out}"
    [ "${rc}" -eq 0 ] && [ "${out}" = "yes" ]
    CHECK_RESULT $? 0 0 "step5: poisoned inversion expected yes, got rc=${rc} out=${out}"

    out=$(firewall-cmd --permanent --list-all 2>&1)
    rc=$?
    _fwdiag_log 6 "${rc}" "${out}"
    target=$(printf '%s\n' "${out}" | grep -E '^[[:space:]]*target:' | head -n 1)
    printf '%s\n' "${target}" | grep -q 'DROP'
    CHECK_RESULT $? 0 0 "step6: poisoned permanent target expected DROP, got '${target}'"

    # c) Run the shared reset helper.
    firewalld_reset
    _fwdiag_log 7 0 "firewalld_reset invoked"

    # d) Prove the reset is actually in effect.
    # --query-* answers "state true => rc 0, state false => rc 1" and still prints the
    # state. Asserting rc==0 after the reset would therefore be a permanently failing
    # check on any firewall-cmd following that contract, so only the printed state is
    # asserted here; rc is logged for the record.
    out=$(firewall-cmd --query-icmp-block-inversion 2>&1)
    rc=$?
    _fwdiag_log 8 "${rc}" "${out}"
    [ "${out}" = "no" ]
    CHECK_RESULT $? 0 0 "step8: inversion expected no after reset, got rc=${rc} out=${out}"

    out=$(firewall-cmd --permanent --list-all 2>&1)
    rc=$?
    _fwdiag_log 9 "${rc}" "${out}"
    target=$(printf '%s\n' "${out}" | grep -E '^[[:space:]]*target:' | head -n 1)
    printf '%s\n' "${target}" | grep -q 'default'
    CHECK_RESULT $? 0 0 "step9: permanent target expected default after reset, got '${target}'"

    out=$(firewall-cmd --get-default-zone 2>&1)
    rc=$?
    _fwdiag_log 10 "${rc}" "${out}"
    [ "${rc}" -eq 0 ] && [ "${out}" = "public" ]
    CHECK_RESULT $? 0 0 "step10: default zone expected public after reset, got rc=${rc} out=${out}"

    LOG_INFO "Finish test."
}

function post_test() {
    firewalld_reset
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
