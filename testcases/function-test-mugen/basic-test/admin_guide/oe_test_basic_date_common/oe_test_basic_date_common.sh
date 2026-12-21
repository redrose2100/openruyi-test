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
    export LANG=en_US.UTF-8
    time="$(date "+%Y-%m-%d %H:%M:%S")"
    year="$(echo "${time}" | awk '{print$1}' | cut -d "-" -f1)"
    LOG_INFO "End of prepare the test environment!"
}
function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase!"
    date | grep "${year}"
    CHECK_RESULT $?
    date01=$(date | awk -F ' ' '{print $1,$2,$3}')
    # 2020.01-01 不是 date(1) 接受的日期格式，改成 2020-01-01。
    # 期望串里只有时区名（CST）是环境相关的，本机是 +03；按 date(1) 的格式化输出
    # 比较日期、时刻与星期，不写死时区。
    date -d 2020-01-01 | grep "Wed Jan  1 00:00:00"
    CHECK_RESULT $? 0 0 "date -d 2020-01-01 output is not the expected date"
    [ "$(date -d 2020-01-01 +%F' '%T)" = "2020-01-01 00:00:00" ] && [ "$(date -d 2020-01-01 +%a)" = "Wed" ]
    CHECK_RESULT $? 0 0 "date -d 2020-01-01 date/time/weekday mismatch: $(date -d 2020-01-01 '+%F %T %a %Z')"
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
    LOG_INFO "Finish environment cleanup."
}

main "$@"
