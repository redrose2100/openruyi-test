#!/usr/bin/bash

# Copyright (c) 2021 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-10
# @License   :   Mulan PSL v2
# @Desc      :   File system common command test-grep
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    # auditd 是下面 pgrep 等价检查的被测对象：装包并确保服务真的起来了，
    # 起不来就判失败（用例红），不把环境缺陷降级成 skip。
    DNF_INSTALL audit
    LOG_INFO "rpm -q audit: $(rpm -q audit || true)"
    systemctl start auditd
    systemctl is-active auditd
    if [ $? -ne 0 ]; then
        LOG_ERROR "auditd failed to start, cannot verify the auditd process list"
        systemctl status auditd --no-pager
        cat /proc/cmdline
        auditctl -s
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start testing..."
    if [ "$NODE1_FRAME"x == "ppc64le"x ];then
        grep -c processor /proc/cpuinfo
        CHECK_RESULT $?
        grep -n processor /proc/cpuinfo
        CHECK_RESULT $?
    else
        grep -c id /proc/cpuinfo
        CHECK_RESULT $?
        grep -n id /proc/cpuinfo
        CHECK_RESULT $?
    fi

    # openRuyi riscv64 无 pgrep：/proc 遍历展示 auditd 进程 PID 与完整命令行（等价 pgrep auditd -a，auditd 的 comm 即 auditd）
    # 注意：for 循环的返回值是最后一次 test 的返回值，直接 CHECK_RESULT $? 在
    # 没有匹配进程时必然报错。这里先收结果，再在 if 之外判空。
    audit_proc=$(for p in /proc/[0-9]*; do [ -r "$p/comm" ] || continue; [ "$(cat "$p/comm")" = auditd ] && echo "${p#/proc/} $(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)"; done)
    echo "${audit_proc}"
    # 空值即失败：pre_test 已装 audit 并确认 auditd 处于 active，
    # 此处为空说明没有采集到 auditd 进程。
    [ -n "${audit_proc}" ]
    CHECK_RESULT $? 0 0 "ps output for audit proc is empty"

    grep --help | grep "Usage"
    CHECK_RESULT $?

    ls /tmp/test && rm -rf /tmp/test
    echo 'abc' >/tmp/test
    grep -i 'A' /tmp/test
    CHECK_RESULT $?
    grep -v 'A' /tmp/test
    CHECK_RESULT $?
    grep -r 'ssh_config' /etc/ssh
    CHECK_RESULT $?
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf /tmp/test
    export LANG=${OLD_LANG}
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
