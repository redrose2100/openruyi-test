#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   dingjiao
#@Contact   	:   15829797643@163.com
#@Date      	:   2022-07-06
#@License   	:   Mulan PSL v2
#@Desc      	:   Displays the i/o that the process or thread is actually doing
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL iotop
    echo "#!/bin/bash
while true
do
   echo 'iotop test'>test
done" >iotoptest
    chmod u+x iotoptest
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    if grep -q docker /proc/1/cgroup; then
        LOG_INFO "The current environment is Docker."
    else
        # iotop 的 -o/--only 只列出“真正在做 I/O”的进程，这一能力依赖内核统计项
        # task_delayacct。openRuyi 默认 task_delayacct=0，iotop 会只打印一条
        # "Warning: task_delayacct is 0, enable by: echo 1 > ..." 而没有任何进程行，
        # grep iotoptest 必然失败。这里先临时打开该统计项，结束后恢复默认值。
        local delayacct_file=/proc/sys/kernel/task_delayacct
        local old_delayacct=""
        if [ -w "${delayacct_file}" ]; then
            old_delayacct=$(cat "${delayacct_file}")
            [ "${old_delayacct}" = "0" ] && echo 1 >"${delayacct_file}"
        fi
        # 统计项不可写（只读 sysctl）或写入不生效时 iotop -o 不可能列出任何进程，
        # 此时应记为跳过而不是把内核配置当成用例失败。
        if [ "$(cat "${delayacct_file}" 2>/dev/null)" != "1" ]; then
            LOG_WARN "task_delayacct is not enabled (${delayacct_file}=$(cat "${delayacct_file}" 2>/dev/null)), iotop -o cannot report any process; skipping."
            exit 255
        fi
        ./iotoptest &
        CHECK_RESULT $? 0 0 "Execute i/o process:failed"
        SLEEP_WAIT 3
        iotop -o -b -n 2 -d 10 | grep "iotoptest"
        CHECK_RESULT $? 0 0 "Failed to check the running i/o process"
        running_io_total=$(iotop -o -b -n 1 -d 10 | wc -l)
        all_io_total=$(iotop -b -n 1 -d 10 | wc -l)
        [ "$all_io_total" -gt "$running_io_total" ]
        CHECK_RESULT $? 0 0 "Failed to check the all i/o process!"
        if [ "${old_delayacct}" = "0" ]; then
            echo 0 >"${delayacct_file}"
        fi
    fi
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    # openRuyi riscv64 无 pgrep：/proc 遍历按进程名取 iotoptest PID 并 kill（等价 pgrep -f iotoptest，iotoptest 的 comm 即 iotoptest）
    proc_kill_pids $(for p in /proc/[0-9]*; do [ -r "$p/comm" ] || continue; [ "$(cat "$p/comm")" = iotoptest ] && echo "${p#/proc/}"; done)
    rm -rf test iotoptest
    LOG_INFO "End to restore the test environment."
}

main "$@"
