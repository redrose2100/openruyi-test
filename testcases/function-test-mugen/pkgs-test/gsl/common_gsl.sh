#!/usr/bin/bash
# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
#####################################
# @Desc  : Shared assertions for gsl-randist sample output.
#####################################

# gsl-randist prints one sample per line; the second positional argument is the
# requested sample count. The helper takes that same argument as both the value
# passed to gsl-randist and the expected line count, so the two cannot drift.
# Usage: gsl_assert <label> <seed> <count> <distribution> ...
function gsl_assert() {
    local label=$1
    local seed=$2 expected=$3
    local dump rc grc count
    shift 3
    dump=$(mktemp)
    gsl-randist "${seed}" "${expected}" "$@" >"${dump}" 2>&1; rc=$?
    CHECK_RESULT "${rc}" 0 0 "${label}: gsl-randist exited non-zero"
    grep -q '[0-9]' "${dump}"; grc=$?
    if [ "${rc}" -ne 0 ] || [ "${grc}" -ne 0 ]; then
        tail -c 20000 "${dump}"
    fi
    CHECK_RESULT "${grc}" 0 0 "${label}: gsl-randist printed no numeric sample"
    count=$(grep -c '[0-9]' "${dump}")
    test "${count}" -eq "${expected}"
    CHECK_RESULT $? 0 0 "${label}: printed ${count} numeric lines, expected ${expected}"
    rm -f "${dump}"
}

# The no-argument invocation prints the usage block; there is no sample count to
# derive, so assert the usage block exactly once.
# Usage: gsl_usage_assert <label>
function gsl_usage_assert() {
    local label=$1
    local dump rc grc count
    dump=$(mktemp)
    gsl-randist >"${dump}" 2>&1; rc=$?
    CHECK_RESULT "${rc}" 0 0 "${label}: gsl-randist exited non-zero"
    grep -q 'Usage:' "${dump}"; grc=$?
    if [ "${rc}" -ne 0 ] || [ "${grc}" -ne 0 ]; then
        tail -c 20000 "${dump}"
    fi
    CHECK_RESULT "${grc}" 0 0 "${label}: gsl-randist did not print Usage:"
    count=$(grep -c 'Usage:' "${dump}")
    test "${count}" -eq 1
    CHECK_RESULT $? 0 0 "${label}: printed ${count} usage blocks, expected 1"
    rm -f "${dump}"
}
