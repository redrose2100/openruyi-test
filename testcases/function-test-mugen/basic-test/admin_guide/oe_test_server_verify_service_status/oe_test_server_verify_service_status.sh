#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   Start stop and restart services
# #############################################
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
	LOG_INFO "Start executing testcase."
	DNF_INSTALL chrony
	LOG_INFO "End of testcase execution."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
	LOG_INFO "Start executing testcase."
	# chrony 提供的 systemd 单元是 chronyd.service，openRuyi 没有 ntpd 单元
	systemctl enable chronyd
	systemctl start chronyd
	start_rc=$?
	# chrony.spec:70 装的是上游 4.8 的示例 unit：ConditionCapability=CAP_SYS_TIME、
	# DevicePolicy=closed + DeviceAllow=char-rtc/ptp/pps、ProtectSystem=strict 且
	# 没有 StateDirectory=。无 CAP/rtc 的环境里 unit 会被 Condition 跳过。
	LOG_INFO "Diagnostics: ls -ld /var/lib/chrony /var/log/chrony: $(ls -ld /var/lib/chrony /var/log/chrony 2>&1)"
	LOG_INFO "Diagnostics: systemctl show chronyd.service -p ConditionResult -p Result: $(systemctl show chronyd.service -p ConditionResult -p Result 2>&1)"
	condition_result=$(systemctl show chronyd.service -p ConditionResult --value)
	result_state=$(systemctl show chronyd.service -p Result --value)
	if [ "${condition_result}" = "no" ]; then
		# 条件不满足是环境能力问题（无 CAP_SYS_TIME / 无 rtc），不是产品缺陷。
		LOG_WARN "skip: CAP_SYS_TIME unavailable"
		LOG_INFO "End of testcase execution."
		return 0
	fi
	CHECK_RESULT ${start_rc} 0 0 "chronyd.service failed to start"
	systemctl is-active chronyd | grep -w "active"
	CHECK_RESULT $?
	if [ "${result_state}" = "exit-code" ]; then
		# 控制进程以非零退出：把日志尾部留给报告判定（/dev/rtc、目录类原因），
		# 此处只登记，不放宽断言。
		LOG_WARN "chronyd.service Result=exit-code, journal tail: $(journalctl -u chronyd -n 20 --no-pager 2>&1)"
	fi
	LOG_INFO "End of testcase execution."
}

function post_test() {
	LOG_INFO "start environment cleanup."
	DNF_REMOVE
	LOG_INFO "Finish environment cleanup."
}

main $@
