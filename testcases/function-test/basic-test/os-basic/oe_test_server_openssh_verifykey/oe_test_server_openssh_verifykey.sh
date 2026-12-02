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
# @Desc      :   SSH authentication using a key pair in place of a password
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
	LOG_INFO "Start to prepare the test environment."
	DNF_INSTALL "openssh-server openssh-clients openssh libselinux libselinux-utils"
	systemctl start sshd
	LOG_INFO "End to prepare the test environment."
}

function run_test() {
	LOG_INFO "Start to run test."
	# 默认配置里该项多为注释状态，连同注释行一起改写，确保生效。
	sed -i 's/#\?PasswordAuthentication .*/PasswordAuthentication no/' /etc/ssh/sshd_config
	CHECK_RESULT $?
	if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce)" != "Disabled" ] && command -v setsebool >/dev/null 2>&1; then
		setsebool -P use_nfs_home_dirs 1
		CHECK_RESULT $?
	fi
	systemctl reload sshd
	CHECK_RESULT $?
	# 禁用密码认证后，密钥认证仍应成功（本用例验证的是密钥对代替密码认证）
	SSH_CMD "ls" "${NODE1_IPV4}" "${NODE1_PASSWORD}" "${NODE1_USER}"
	CHECK_RESULT $? 0 0
	# 确认 sshd 生效配置中 PasswordAuthentication 已为 no。
	# 直接 grep 配置文件不可靠：openRuyi 默认只在 sshd_config.d 或注释行里声明，
	# 用 sshd -T 读取合并后的生效配置。
	sshd -T 2>/dev/null | grep -i "^passwordauthentication no$"
	CHECK_RESULT $? 0 0
	LOG_INFO "End to run test."
}

function post_test() {
	LOG_INFO "Start to restore the test environment."
	sed -i 's/#\?PasswordAuthentication .*/PasswordAuthentication yes/' /etc/ssh/sshd_config
	systemctl reload sshd
	systemctl restart sshd
	DNF_REMOVE "$@"
	LOG_INFO "End to restore the test environment."
}

main "$@"
