#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   Jevons
#@Contact   	:   1557927445@qq.com
#@Date      	:   2021-05-31 09:39:43
#@License   	:   Mulan PSL v2
#@Version   	:   1.0
#@Desc      	:   set max log file keep logs
#####################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
# shellcheck disable=SC1091
source "$OET_PATH/testcases/function-test-mugen/pkgs-test/audit/common/common_lib.sh"

# mugen 的 main() 不看 pre_test 的返回值（libs/locallibs/common_lib.sh），前置
# 校验失败后 run_test 照跑，用例最终仍是 passed。这里把失败记进全局变量，由
# run_test 开头落成 CHECK_RESULT 并 exit。不能改成 skip（exit 255）：那是"包不
# 存在"的语义，issue #14 修好后这一例必须真的转绿，不能先变成永久跳过。
PRE_TEST_RC=0

function pre_test(){
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "audit"
    sed -i 's/max_log_file = 8/max_log_file = 1/g' "/etc/audit/auditd.conf"
    sed -i 's/num_logs = 5/num_logs = 2/g' "/etc/audit/auditd.conf"
    sed -i 's/max_log_file_action = ROTATE/max_log_file_action = KEEP_LOGS/g' "/etc/audit/auditd.conf"
    if ! AUDITD_RESTART; then
        PRE_TEST_RC=1
        LOG_ERROR "auditd is not active after the config change, so no audit event can be generated; the case will be recorded as failed"
    fi
    LOG_INFO "End to prepare the environment"
}
function run_test()
{
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start to run test."
    if [ "${PRE_TEST_RC}" -ne 0 ]; then
        CHECK_RESULT "${PRE_TEST_RC}" 0 0 "pre_test failed: auditd is not active, KEEP_LOGS rotation cannot be tested"
        exit 1
    fi
    local rotated=0
    local create_rc size_rc size_out new_size growth old_rc old_out
    for ((i=0;i<10;i++));do
        # old_size 与 new_size 同规格：读不到就是读不到，不许落成 0。写成 0 会
        # 放大 growth（new_size - 0），使"根本没在长"的一轮越过 1024 门槛继续走
        # 轮转判据，把一个坏的基线喂成绿侧输入。
        old_out=$(du -ks /var/log/audit 2>&1)
        old_rc=$?
        old_size=$(printf '%s\n' "${old_out}" | awk '{print $1}')
        if [ "${old_rc}" -ne 0 ] || ! [[ "${old_size}" =~ ^[0-9]+$ ]]; then
            LOG_ERROR "cannot read the size of /var/log/audit before the attempt (du rc=${old_rc}, output: ${old_out})"
            CHECK_RESULT 1 0 0 "/var/log/audit size is unreadable before the attempt, KEEP_LOGS rotation cannot be judged"
            return 1
        fi
        old_num=$(find /var/log/audit -maxdepth 1 -name "audit.log*" | wc -l)
        old=$(stat -c %i /var/log/audit/audit.log*)
        create_logfile
        create_rc=$?
        # create_logfile 返回非 0 表示 audit 规则没加上、不会产生任何 audit 事件。
        # 仅 LOG_WARN 就继续 = 把这条路径放成 green，必须进 exec_result 并中止。
        CHECK_RESULT "${create_rc}" 0 0 "the audit rule could not be added, so no audit event is generated"
        if [ "${create_rc}" -ne 0 ]; then
            return 1
        fi
        new=$(stat -c %i /var/log/audit/audit.log*)
        # du 失败或输出里没有数字时，new_size 曾一律落成 0，与"目录确实是 0 KiB"
        # 混为一谈，下面的增长判据于是永远算成 0、静默通过。这里判红并打原文。
        size_out=$(du -ks /var/log/audit 2>&1)
        size_rc=$?
        new_size=$(printf '%s\n' "${size_out}" | awk '{print $1}')
        if [ "${size_rc}" -ne 0 ] || ! [[ "${new_size}" =~ ^[0-9]+$ ]]; then
            LOG_ERROR "cannot read the size of /var/log/audit (du rc=${size_rc}, output: ${size_out})"
            CHECK_RESULT 1 0 0 "/var/log/audit size is unreadable, KEEP_LOGS rotation cannot be judged"
            return 1
        fi
        new_num=$(find /var/log/audit -maxdepth 1 -name "audit.log*" | wc -l)
        growth=$((new_size - old_size))
        if [ "${growth}" -le 1024 ]; then
            LOG_ERROR "attempt $((i+1)): /var/log/audit grew ${growth} KiB (${old_size} -> ${new_size}), not more than 1024 KiB; KEEP_LOGS rotation not triggered yet"
            continue
        fi
        if [[ "$old" != "$new" && "$old_size" -lt "$new_size" && "$old_num" -le "$new_num" ]]; then
            rotated=1
            break
        fi
        LOG_ERROR "attempt $((i+1)): /var/log/audit grew ${growth} KiB but the rotation check failed (inode ${old//$'\n'/ } -> ${new//$'\n'/ }, files ${old_num} -> ${new_num})"
    done
    # 原写法把 `test $((new_size-old_size)) -gt 1024` 当 if 条件用，条件为假时什么都
    # 不记，循环跑完 run_test 返回 0；new_size=0 因此恒"通过"。改成循环后统一落一条
    # 断言：10 轮里没有观察到 inode 变化 + 体积增长 + 文件数不减的 KEEP_LOGS 轮转即红。
    CHECK_RESULT "${rotated}" 1 0 "keep_logs error: no KEEP_LOGS rotation was observed in 10 attempts"
    LOG_INFO "End to run test."
}

function post_test()
{
    LOG_INFO "Start to restore the test environment."
    sed -i 's/max_log_file = 1/max_log_file = 8/g' "/etc/audit/auditd.conf"
    sed -i 's/num_logs = 2/num_logs = 5/g' "/etc/audit/auditd.conf"
    sed -i 's/max_log_file_action = KEEP_LOGS/max_log_file_action = ROTATE/g' "/etc/audit/auditd.conf"
    AUDITD_RESTART
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
