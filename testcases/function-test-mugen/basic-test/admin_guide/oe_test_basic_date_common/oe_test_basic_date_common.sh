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
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020.04-09 10:52:41
# @License   :   Mulan PSL v2
# @Desc      :   Date command line test
# ############################################
source "${OET_PATH}/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start prepare the test environment!"
    OLD_LANG=$LANG
    OLD_LC_ALL=${LC_ALL-}
    export LANG=en_US.UTF-8
    # date(1) 的星期/月份名随 locale 变化（en_US.UTF-8 未生成时会落到别的语言），
    # 本用例只比较与语言无关的值，因此把 locale 钉死在 C。
    export LC_ALL=C
    time="$(date "+%Y-%m-%d %H:%M:%S")"
    year="$(echo "${time}" | awk '{print$1}' | cut -d "-" -f1)"
    LOG_INFO "End of prepare the test environment!"
}
function run_test() {
    LOG_INFO "Start executing testcase!"
    date | grep "${year}"
    CHECK_RESULT $?
    date01=$(date | awk -F ' ' '{print $1,$2,$3}')
    # 2020.01-01 不是 date(1) 接受的日期格式，改成 2020-01-01。
    # 原先断言的是 "Wed Jan  1 00:00:00" 这种英文格式串，en_US.UTF-8 未安装时
    # date 的输出随 LANG 变化，断言会假红。改成固定时区下的 epoch 比较：
    # 2020-01-01T00:00:00Z == 1577836800，与 locale 和本机时区都无关。
    date_epoch=$(TZ=UTC date -d '2020-01-01 00:00:00' +%s)
    [ "${date_epoch}" = "1577836800" ]
    CHECK_RESULT $? 0 0 "date -d 2020-01-01 00:00:00 is not 2020-01-01T00:00:00Z: epoch=${date_epoch} raw=$(TZ=UTC date -d '2020-01-01 00:00:00' 2>&1)"
    date02=$(date | awk -F ' ' '{print $1,$2,$3}')
    # CHECK_RESULT 只接受整数，"Fri Dec 18" 这类字符串会报 integer expected，
    # 因此先做字符串比较，再用比较结果断言。
    [ "$date01" = "$date02" ]
    CHECK_RESULT $? 0 0 "date output changed after date -d: ${date01} vs ${date02}"
    date -s "10:30:00" | grep "10:30:00"
    CHECK_RESULT $?
    date -s "2015-02-04 10:30:00" | grep "10:30:00" | grep 2015 | grep -i feb | grep -i wed
    CHECK_RESULT $?
    hwclock -w
    CHECK_RESULT $?
    timedatectl | grep -i "rtc time" | grep "2015-02-04"
    CHECK_RESULT $?
    date -s "$time"
    CHECK_RESULT $?
    hwclock -w
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    export LANG=${OLD_LANG}
    if [ -n "${OLD_LC_ALL}" ]; then
        export LC_ALL="${OLD_LC_ALL}"
    else
        unset LC_ALL
    fi
    LOG_INFO "Finish environment cleanup."
}

main "$@"
