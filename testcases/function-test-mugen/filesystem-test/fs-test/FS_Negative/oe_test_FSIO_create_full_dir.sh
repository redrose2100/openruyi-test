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
#@Author    	:   @meitingli
#@Contact   	:   bubble_mt@outlook.com
#@Date      	:   2021-01-18
#@License   	:   Mulan PSL v2
#@Desc      	:   Inject full dir on fs
#####################################
# shellcheck disable=SC1091,SC2207,SC2116,SC2068,SC2119,SC2003,SC2004,SC2012,SC2181
source ../common_lib/fsio_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the database config."
    point_list=($(CREATE_FS))
    DNF_INSTALL "sysstat procps"
    pwd=$(pwd)
    LOG_INFO "End to prepare the database config."
}

function run_test() {
    LOG_INFO "Start to run test."
    for i in $(seq 1 $((${#point_list[@]} - 1))); do
        mnt_point=${point_list[$i]}
        cd "$mnt_point"
        CHECK_RESULT $? 0 0 "cd ${mnt_point} failed"
        top -d 2 >"$mnt_point"/cpu.log &
        iostat -d 2 >"$mnt_point"/iostat.log &
        start_time=$(date +%s)
        max_name_len=$(getconf NAME_MAX "$mnt_point")
        i=0
        # 旧实现先 i++ 再 mkdir，失败时 i 比实际深度多 1，回退循环会多 cd 一次
        # 跑出挂载点（日志里 pwd=/tmp）。这里只在 mkdir+cd 都成功后计数。
        while :; do
            dirName=$(GET_RANDOMNAME "$max_name_len")
            mkdir "$dirName" || break
            cd "$dirName" || exit 1
            i=$((i + 1))
        done
        LOG_INFO "created ${i} nested directories in ${mnt_point}"
        # 直接回到挂载点，删掉本轮生成的整棵树；保留 lost+found 以及仍在后台
        # 写入的 cpu.log/iostat.log（CHECK_BKG_MONITOR 稍后要读它们）。
        cd "$mnt_point" || exit 1
        find . -mindepth 1 -maxdepth 1 ! -name lost+found ! -name cpu.log ! -name iostat.log -exec rm -rf {} +
        [ "$(pwd)" = "$mnt_point" ]
        CHECK_RESULT $? 0 0 "pwd mismatch: pwd=$(pwd) mnt_point=${mnt_point:-<empty>}"
        SLEEP_WAIT 10
        end_time=$(date +%s)
        exec_time=$(expr $(("$end_time" - "$start_time")))
        LOG_INFO "Execute time is ""$exec_time"
        CHECK_BKG_MONITOR "$mnt_point" "85.0" "2500.00"
        CHECK_RESULT $? 0
        cd "$pwd" || exit 1
    done
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    list=$(echo ${point_list[@]})
    REMOVE_FS "$list"
    REMOVE_VG
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"

