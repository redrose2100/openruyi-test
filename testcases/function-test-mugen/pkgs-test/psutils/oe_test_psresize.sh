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
# @Desc      :   test psresize
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "psutils perl-IPC-Run3"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."

    # test psresize
    psresize_diag=$(mktemp)
    psresize -PA4 -pA5 ./common/a4-1.ps >/dev/null 2>"${psresize_diag}"; psresize_rc=$?
    LOG_INFO "diag: rc=${psresize_rc} stderr=$(head -c 1000 "${psresize_diag}")"
    ls -l ./common/a4-1.ps >/dev/null 2>&1 || LOG_WARN "diag: ./common/a4-1.ps missing"
    rm -f "${psresize_diag}"
    CHECK_RESULT ${psresize_rc} 0 0 "psresize -PA4 -pA5 ./common/a4-1.ps execution failed."
    psresize -W595 -H842 -w600 -h800 ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psresize -W595 -H842 -w600 -h800 ./common/a4-1.ps execution failed."
    psresize -PA4 -pA5 -q ./common/a4-1.ps >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "psresize -PA4 -pA5 -q ./common/a4-1.ps execution failed."

    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    [ -n "${psresize_diag:-}" ] && rm -f "${psresize_diag}"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
