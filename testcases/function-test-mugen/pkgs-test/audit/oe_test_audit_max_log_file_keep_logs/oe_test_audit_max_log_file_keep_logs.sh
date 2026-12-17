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

function pre_test(){
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "audit"
    sed -i 's/max_log_file = 8/max_log_file = 1/g' "/etc/audit/auditd.conf"
    sed -i 's/num_logs = 5/num_logs = 2/g' "/etc/audit/auditd.conf"
    sed -i 's/max_log_file_action = ROTATE/max_log_file_action = KEEP_LOGS/g' "/etc/audit/auditd.conf"
    AUDITD_RESTART
    LOG_INFO "End to prepare the environment"
}
function run_test()
{
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start to run test."
    for ((i=0;i<10;i++));do
        old_size=$(du -ks /var/log/audit/ 2>/dev/null | awk '{print $1}')
        old_size=${old_size:-0}
        old_num=$(find /var/log/audit -maxdepth 1 -name "audit.log*" | wc -l)
        old=$(stat -c %i /var/log/audit/audit.log*)
        create_logfile
        new=$(stat -c %i /var/log/audit/audit.log*)
        new_size=$(du -ks /var/log/audit/ 2>/dev/null | awk '{print $1}')
        new_size=${new_size:-0}
        new_num=$(find /var/log/audit -maxdepth 1 -name "audit.log*" | wc -l)
        test $(("$new_size" - "$old_size")) -gt 1024 &&{
        if [[ "$old" != "$new" && "$old_size" -lt "$new_size" && "$old_num" -le "$new_num" ]]; then
            break
        else
            test "$i" -eq 9 &&{
                CHECK_RESULT 1 0 0 "keep_logs error"
            }
        fi		
        }
    done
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
