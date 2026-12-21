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
#@Desc      	:   set max log file syslog
#####################################
#shellcheck disable=SC1091
source "$OET_PATH/testcases/function-test-mugen/pkgs-test/audit/common/common_lib.sh"

function pre_test()
{
    LOG_INFO "Start to prepare the test environment."
    # SYSLOG 动作把记录写进 /var/log/messages，该文件由 rsyslog 维护；不装 rsyslog
    # 时用例只能报 "/var/log/messages is not available"。
    DNF_INSTALL "audit rsyslog"
    ls /var/log/audit/audit.log && rm -rf /var/log/audit/audit.log
    disk_total_mb=$(df -m / | awk 'NR==2 {print int($2 * 0.1)}')
    sed -i 's/max_log_file = 8/max_log_file = 1/g' "/etc/audit/auditd.conf"
    sed -i 's/max_log_file_action = ROTATE/max_log_file_action = SYSLOG/g' "/etc/audit/auditd.conf"
    sed -i "s/space_left = 75/space_left = $disk_total_mb/g" "/etc/audit/auditd.conf"
    AUDITD_RESTART
    LOG_INFO "End to prepare the test environment."
}

function run_test()
{
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start to run test."
    logSize=$(du -s /var/log/audit/audit.log 2>/dev/null | awk '{print $1}')
    logSize=${logSize:-0}
    if [ ! -e /var/log/messages ]; then
        LOG_ERROR "/var/log/messages is not available, rsyslog is not installed"
        CHECK_RESULT 1 0 0 "/var/log/messages is not available"
        LOG_INFO "End to run test."
        return
    fi
    if [ "${logSize}" -gt 1024 ];then
	    for (( j = 0;j < 50; j++));do
		    search_log test
		    SLEEP_WAIT 1
	    done
	    CHECK_RESULT $? 0 0 "search failed"
	    grep -iE "Audit daemon is low on disk space for logging" /var/log/messages
	    CHECK_RESULT $? 0 0 "grep first failed"
    else
	    fill_size=$(( $(df -m /var/log | awk 'NR==2{print $4}') - 1024 ))
	    dd if=/dev/zero of=/var/log/fill_disk bs=1M count=$fill_size && sync
	    systemctl daemon-reload
            systemctl restart rsyslog
            auditctl -e 1
            SLEEP_WAIT 10
	    grep -iE "Audit daemon is low on disk space for logging" /var/log/messages
	    CHECK_RESULT $? 0 0 "grep second failed"
	    search_log test
	    CHECK_RESULT $? 0 0 "search second failed"
    fi
    LOG_INFO "End to run test."
}

function post_test()
{
    LOG_INFO "Start to restore the test environment."
    sed -i 's/max_log_file = 1/max_log_file = 8/g' "/etc/audit/auditd.conf"
    sed -i 's/max_log_file_action = SYSLOG/max_log_file_action = ROTATE/g' "/etc/audit/auditd.conf"
    sed -i "s/space_left = $disk_total_mb/space_left = 75/g" "/etc/audit/auditd.conf"
    AUDITD_RESTART
    rm -f /var/log/fill_disk
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
