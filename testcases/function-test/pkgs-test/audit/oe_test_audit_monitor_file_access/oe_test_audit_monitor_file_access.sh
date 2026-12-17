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
#@Date      	:   2021-04-14 16:29:43
#@License   	:   Mulan PSL v2
#@Version   	:   1.0
#@Desc      	:   monitor file access
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test(){
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "audit"
    LOG_INFO "End to prepare the environment"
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
    AUDITD_RESTART
    auditctl -D
    CHECK_RESULT $? 0 0 "delete rules failed"
    auditctl -w /etc/passwd -p wa -k passwd_changes
    auditctl -l | grep -e "-w /etc/passwd -p wa -k passwd_changes"
    CHECK_RESULT $? 0 0 "catch failed"
    starttime=$(date +%T)
    useradd Jevons
    CHECK_RESULT $? 0 0 "useradd failed"
    endtime=$(date +%T)
    for ((i=0;i<10;i++));do
	    
	    if ! ausearch -ts "${starttime}" -te "${endtime}" -k passwd_changes;then
		    SLEEP_WAIT 1
	    else
	   	 break
	    fi
    done
    if [[ $i -eq 10 ]];then 
            CHECK_RESULT 1 0 0 "monitor file access error"
    fi
    LOG_INFO "End to run test."
}
function post_test()
{
    LOG_INFO "Start to restore the test environment."
    userdel -rf Jevons
    auditctl -D
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
