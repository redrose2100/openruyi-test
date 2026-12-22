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
# @Author    :   lutianxiong
# @Contact   :   lutianxiong@huawei.com
# @Date      :   2020-10-10
# @License   :   Mulan PSL v2
# @Desc      :   rsync test
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
src_dir="$(pwd)/dir1_$$"
des_dir="$(pwd)/dir2_$$"
conf_file="/etc/rsyncd.conf"
se_stat="Enforcing"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "rsync hostname diffutils selinux-tools"
    cp "$conf_file" conf_bak
    mkdir -p "${src_dir}" "${des_dir}"
    se_stat="$(getenforce)"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    cp -raf /lib/udev/* "${src_dir}"
    touch "${des_dir}"/file_$$
    rsync -a --delete "${src_dir}"/ "${des_dir}"/
    CHECK_RESULT $?
    diff "${src_dir}" "${des_dir}" -r
    CHECK_RESULT $?
    rm -rf "${des_dir:?}/"*
    echo -e "[test]\npath =${des_dir}\nread only = no\nuid = root" >$conf_file
    getenforce | grep Enforcing && setenforce 0
    # openRuyi 的 rsync 包不提供 rsyncd.service，直接以守护进程方式启动。
    # rsync 3.5 的守护进程模式已移除 --pid-file（unknown option），改为
    # --no-detach 前台运行并记录 PID，post_test 用同一 PID 结束。
    rsync --daemon --no-detach --config="${conf_file}" &
    rsync_daemon_pid=$!
    SLEEP_WAIT 5
    rsync -a "$0" "$(hostname)"::test
    CHECK_RESULT $?
    diff "$0" "${des_dir}"/"$0"
    CHECK_RESULT $?
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    [ -n "${rsync_daemon_pid}" ] && kill "${rsync_daemon_pid}" 2>/dev/null
    mv conf_bak "$conf_file"
    rm -rf "${src_dir}" "${des_dir}"
    setenforce "${se_stat}"
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
