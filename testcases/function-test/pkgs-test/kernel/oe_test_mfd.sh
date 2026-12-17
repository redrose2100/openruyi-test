#!/usr/bin/bash

# Copyright (c) 2024. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL cd v2 for more detaitest -f.

# #############################################
# @Author    :   liuyafei
# @Contact   :   liuyafei@uniontech.com
# @Date      :   2024/04/01
# @License   :   Mulan PSL v2
# @Desc      :   Huawei mfd module
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if grep mfd-core.ko /lib/modules/"$(uname -r)"/modules.builtin; then
        LOG_WARN "mfd is builtin, skipping module load/unload steps"
        exit 255
    fi
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    kernel_name=$(uname -r)
    cd /usr/lib/modules/"${kernel_name}"/kernel/drivers/mfd ||return
    test -f mfd-core.ko.xz
    CHECK_RESULT $? 0 0 "file does not exist"
    modprobe mfd_core
    CHECK_RESULT $? 0 0 "Information display failed"
    modinfo  mfd_core|grep version
    CHECK_RESULT $? 0 0 "Module not loaded"
    lsmod | grep mfd_core
    CHECK_RESULT $? 0 0 "Module loaded failed"
    rmmod mfd_core
    CHECK_RESULT $? 0 0 "Module uninstall failed"
    lsmod | grep mfd_core
    CHECK_RESULT $? 1 0 "Module not loaded"

}
function post_test() {
    LOG_INFO "start environment cleanup."
    rmmod mfd_core 
    LOG_INFO "Finish environment cleanup!"
}
main "$@"