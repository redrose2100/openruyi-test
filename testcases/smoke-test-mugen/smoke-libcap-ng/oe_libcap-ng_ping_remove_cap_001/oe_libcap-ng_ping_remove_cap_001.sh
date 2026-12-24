#!/usr/bin/bash
# Copyright (c) 2024. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
# shellcheck disable=SC2207
# shellcheck disable=SC2202
# shellcheck disable=SC2009
# shellcheck disable=SC2022
# #############################################
# @Author    :   duxiao
# @Contact   :   duxiao13@h-partners.com
# @Date      :   2024/10/22
# @License   :   Mulan PSL v2
# @Desc      :   ping命令移除capabilities，普通用户执行ping
# ############################################
# shellcheck disable=SC1090

source "${OET_PATH}"/libs/locallibs/common_lib.sh
testuser=user"$RANDOM"
path=/usr/bin/ping

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "libcap-ng-utils iputils"
    filecap || DNF_INSTALL "libcap-ng libcap-ng-utils"
    # /usr/bin/ping 由 iputils 提供：缺它时"普通用户执行 ping 被拒"只会得到
    # command not found，grep 必然失败，那环境问题不是能力位问题。
    command -v "${path}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "${path} is not installed (iputils), the ping capability cannot be tested"
    useradd "$testuser"
    grep "$testuser" /etc/shadow
    CHECK_RESULT $? 0 0 "Check testuser failed"
    ping_default_cap=($(filecap "$path" | awk 'NR==2 {$1="";$2="";print $0}' | sed 's/ //g;s/\,/ /g'))
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    #移除ping命令capabilities
    filecap "$path" none
    result=$(filecap "$path")
    test -z  "$result"

    #切换user用户执行ping命令
    su - "$testuser" -c "ping -c1 localhost" 2>&1 | grep "Operation not permitted"
    CHECK_RESULT $? 0 0 "Check Operation not permitted failed"

    #root账户恢复ping命令的capabilities
    filecap "$path" "${ping_default_cap[@]}"
    CHECK_RESULT $? 0 0 "Check filecap failed"

    #切换user用户执行ping命令
    su - "$testuser" -c "ping -c1 localhost" | grep -E "1 packets transmitted|已发送 1 个包"
    CHECK_RESULT $? 0 0 "Check 1 packets transmitted failed"
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf ping_info
    # openRuyi riscv64 无 pgrep：/proc 遍历按 cmdline 匹配 user 并 kill（等价 pgrep -f "user"；[[ ]] 避免 grep 自匹配）
    for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] || continue; [ "$BASHPID" = "${p#/proc/}" ] && continue; if [[ "$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)" == *user* ]]; then kill -9 "${p#/proc/}" 2>/dev/null; fi; done
    userdel -rf "$testuser"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"