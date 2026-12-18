#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test polkit.service restart
# #############################################
# shellcheck disable=SC2120

source "$OET_PATH/libs/locallibs/common_lib.sh"
source "$OET_PATH/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL polkit
    # 取证：用来一次判清 /run/polkit-1/rules.d 是 polkitd 探测的可选目录，
    # 还是 tmpfiles 该建而没建（后者才是打包缺口）。不改任何判据方向。
    LOG_INFO "polkit rules dirs: $(ls -ld /run/polkit-1 /run/polkit-1/rules.d /etc/polkit-1/rules.d 2>&1 | tr '\n' '|')"
    LOG_INFO "polkit tmpfiles: $(cat /usr/lib/tmpfiles.d/polkit-tmpfiles.conf 2>&1 | tr '\n' '|')"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    test_execution polkit.service
    test_reload polkit.service
    systemctl is-active polkit | grep -q "^active"
    CHECK_RESULT $? 0 0 "polkit is not active"
    # polkitd 装在 %{_prefix}/lib/polkit-1/ 下（polkit.spec:90），不在 PATH 里，
    # 所以用绝对路径断言该二进制存在且可执行。
    # 不对 polkitd --version 下断言：它不支持该选项（task 189 日志：
    # "Error parsing options: Unknown option --version" / "Exiting with code 1"），
    # 这条断言永远红。--help 的返回码本机无证据，也不换。
    [ -x /usr/lib/polkit-1/polkitd ]
    CHECK_RESULT $? 0 0 "polkitd binary missing or not executable at /usr/lib/polkit-1/polkitd"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start restore the test environment."
    DNF_REMOVE "$@"
    LOG_INFO "End of restore the test environment."
}

main "$@"
