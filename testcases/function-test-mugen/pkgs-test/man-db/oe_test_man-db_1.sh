#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   libeibei
# @Contact   :   libeibei@uniontech..com
# @Date      :   2025/08/12
# @License   :   Mulan PSL v2
# @Desc      :   Test man-db
# #############################################

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "man-db man-pages"
    systemctl start man-db.service
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    apropos grep | grep -w "grep"
    CHECK_RESULT $? 0 0 "apropos command failed after service restart"
    man vi | head -n 10 | grep -i 'VI'
    CHECK_RESULT $? 0 0 "man command failed after service restart"
    whatis vi |grep -q "vi"
    CHECK_RESULT $? 0 0 "whatis command failed after service restart"
    LOG_INFO "Finish test!"
}
main "$@"

