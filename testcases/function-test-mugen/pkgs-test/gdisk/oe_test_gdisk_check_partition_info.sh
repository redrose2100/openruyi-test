#!/usr/bin/bash
# Copyright (c) 2023. xFusion Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.
# #############################################
# @Author    :   liyongqiang
# @Contact   :   liyongqiang@xfusion.com
# @Date      :   2023/11/20
# @License   :   Mulan PSL v2
# @Desc      :   gdisk check partition info test
# #############################################
# shellcheck disable=SC2120,SC2119

source "${OET_PATH}"/libs/locallibs/common_lib.sh
source "${OET_PATH}"/testcases/function-test-mugen/pkgs-test/gdisk/common_lib.sh

function pre_test() {
	# 包名是 gptfdisk（gptfdisk.spec:53 %{_sbindir}/gdisk），仓库里没有 gdisk 包
	DNF_INSTALL gptfdisk
	rpm -q gptfdisk
	CHECK_RESULT $? 0 0 "gptfdisk is not installed, gdisk(8) is missing"
	get_unused_disk
	[ -z "$unused_disk" ] && echo "no unused disk" && exit 1
}

function run_test() {
	create_partition
	lsblk | grep "${unused_disk#/dev/}1"
	CHECK_RESULT $?
	expect <<-END
		log_file gdisk_info
		spawn gdisk $unused_disk
		expect "*help):"
		send "p\r"
		expect "*help):"
		send "i\r"
		expect "*help):"
		send "q\r"
		expect eof
		exit
	END
	grep "Partition size.*5.0 GiB" gdisk_info
	CHECK_RESULT $?
	delete_partition
	lsblk | grep "${unused_disk#/dev/}1"
	CHECK_RESULT $? 0 1
}

function post_test() {
	rm -rf gdisk_info
	DNF_REMOVE
}

main "$@"

