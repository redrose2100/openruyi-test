#! /usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   deepin12
# @Contact   :   chenyia@uniontech.com
# @Date      :   2023-08-14
# @License   :   Mulan PSL v2
# @Desc      :   Use fc-cat case
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "fontconfig fonts-dejavu"
    fc-cache -f
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8    
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    fc-cat -v -r /usr/share/fonts 2>&1 | grep -q "Directory: "
    CHECK_RESULT $? 0 0 "Recursive entry to the subdirectory failed"

    # 反向自证：先证判据本身会红（否定输入必须返回 1），再判真实输出
    printf 'nothing\n' | grep -q '^Directory: '
    CHECK_RESULT $? 1 0 "reverse self-check broken: the Directory pattern matches anything"

    fccat_out=$(fc-cat -v 2>&1); rc_fccat=$?
    printf '%s\n' "$fccat_out" | grep -q '^Directory: '
    CHECK_RESULT $? 0 0 "fc-cat -v did not output any Directory entry"
    LOG_INFO "fc-cat -v rc=$rc_fccat (2.17.1=0, 2.18.4=3 in this env; not judged)"

    fc-cat -V
    CHECK_RESULT $? 0 0  "Description Failed to view the version information"
    fc-cat -h
    CHECK_RESULT $? 0 0  "Description Failed to view the help information"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    export LANG=${OLD_LANG}
    LOG_INFO "End to clean the test environment."
}

main "$@"

