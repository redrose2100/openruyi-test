#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Desc      :   The system log is recorded in a fixed log file
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
	LOG_INFO "Start environmental preparation."
	grep -qE "Storage=(auto|persistent)" /etc/systemd/journald.conf || exit 255
	if [ -d /run/log/journal ]; then
		journallog_path="/run/log/journal"
	else
		journallog_path="/var/log/journal"
	fi
	LOG_INFO "End of environmental preparation!"
}

function run_test() {
	LOG_INFO "Start executing testcase."
	folder=""
	if [[ ${NODE1_FRAME} == "riscv64" ]]; then
		systemctl restart systemd-journald
		logger "journald functional test"
		journalctl -n 5 | grep "journald functional test"
		CHECK_RESULT $?
	else
		folder=$(find "${journallog_path}/" -mindepth 1 -maxdepth 1 -type d | head -n 1)
		cp -r "${folder}" "${folder}bak"
		rm -rf "${folder:?}"
		systemctl restart systemd-journald.service
		if [ ! -d "${folder}" ]; then
			((exec_result++))
			cp -r "${folder}bak" "${folder}"
		fi
		CHECK_RESULT "$(find "${folder}" -maxdepth 1 -type f -name "*journal" | wc -l)" 1
	fi
	journal_file=$(find /run/log/journal /var/log/journal -type f -name system.journal 2>/dev/null | head -n 1)
	if [ -z "${journal_file}" ]; then
		LOG_WARN "no system.journal found; skip journalctl --file check"
		exit 255
	fi
	sudo journalctl --file "${journal_file}" | tee systemlog1
	logsize=$(stat -c%s systemlog1)
	test "${logsize}" -gt 0
	CHECK_RESULT $?
	LOG_INFO "End of testcase execution."
}

function post_test() {
	LOG_INFO "start environment cleanup."
	[ -n "${folder}" ] && rm -rf "${folder}bak"
	rm -rf systemlog1
	LOG_INFO "Finish environment cleanup."
}

main "$@"
