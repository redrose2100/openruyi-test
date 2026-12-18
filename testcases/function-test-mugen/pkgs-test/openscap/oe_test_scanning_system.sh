#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @modify    :   wangxiaoya@qq.com
# @Date      :   2022/05/09
# @License   :   Mulan PSL v2
# @Desc      :   Vulnerability scanning system
# #############################################
# shellcheck disable=SC2034

source "$OET_PATH/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "openscap scap-security-guide"
    EXECUTE_T="60m"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase."
    # Report 174: "oscap oval eval" prints one "Definition oval:ssg-...: true/
    # false" line per definition, which filled the platform log (truncated at
    # the runner's log cap) for the whole 60m budget. The evaluation itself is
    # unchanged - same profile, same ssg-ol7-oval.xml - only its stdout/stderr go
    # to a file and the log gets a summary.
    oscap_eval_out=/tmp/oscap_eval.out
    oscap oval eval --report vulnerability.html /usr/share/xml/scap/ssg/content/ssg-ol7-oval.xml >"${oscap_eval_out}" 2>&1
    CHECK_RESULT $?
    LOG_INFO "oscap oval eval summary: $(wc -l <"${oscap_eval_out}") output lines, $(grep -c '^Definition' "${oscap_eval_out}" || true) Definition lines"
    LOG_INFO "oscap oval eval first 20 output lines:"
    head -20 "${oscap_eval_out}"
    grep -q oscap vulnerability.html
    CHECK_RESULT $?
    LOG_INFO "vulnerability.html: $(stat -c%s vulnerability.html) bytes, $(grep -c oscap vulnerability.html || true) lines mention oscap"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    rm -f "${oscap_eval_out}" /tmp/oscap_eval.out
    rm -rf vulnerability.html
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
