#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   linjianbo
# @Contact   :   jianbo.lin@outlook.com
# @Date      :   2023/07/28
# @License   :   Mulan PSL v2
# @Desc      :   test psnup
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "psutils perl-IPC-Run3"
    version=$(rpm -qa psutils | awk -F "-" '{print$2}')
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    
    # test psnup
    test "$(psnup --version 2>&1 | grep -oE '[0-9]+\.[0-9]+' | head -n 1)" == "$version"
    CHECK_RESULT $? 0 0 "psnup -v execution failed."
    # -nup 2 page per sheet
    psnup_diag=$(mktemp)
    psnup -2 ./common/a4-1.ps >/dev/null 2>"${psnup_diag}"
    psnup_rc=$?
    LOG_INFO "diag: rc=${psnup_rc} stderr=$(head -c 1000 "${psnup_diag}")"
    ls -l ./common/a4-1.ps >/dev/null 2>&1 || LOG_WARN "diag: ./common/a4-1.ps missing"
    rm -f "${psnup_diag}"
    CHECK_RESULT ${psnup_rc} 0 0 "psnup -2 ./common/a4-1.ps  execution failed."
    psnup -4 ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -4 ./common/a4-1.ps execution failed."
    psnup -q ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -q ./common/a4-1.ps execution failed."
    psnup -l ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -l ./common/a4-1.ps execution failed."
    psnup -r ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -r ./common/a4-1.ps execution failed."
    psnup -f ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -f ./common/a4-1.ps execution failed."
    psnup -c ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -c ./common/a4-1.ps execution failed."
    psnup -m42 ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -m42 ./common/a4-1.ps execution failed."
    psnup -b20 ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psnup -b20 ./common/a4-1.ps execution failed."

    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    [ -n "${psnup_diag:-}" ] && rm -f "${psnup_diag}"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
