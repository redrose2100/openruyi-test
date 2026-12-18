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
# @Date      :   2020.04-27
# @License   :   Mulan PSL v2
# @Desc      :   Use the timedatectl command to set the time
# ############################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    timedatectl set-ntp no
    SLEEP_WAIT 5
    # 用 timedatectl show / date 取值，避免依赖固定的输出行号和字段位置
    localzone=$(timedatectl show -p Timezone --value 2>/dev/null)
    [ -n "${localzone}" ] || localzone=$(timedatectl | awk -F': *' '/Time zone/{print $2}' | awk '{print $1}')
    current_time=$(date '+%Y-%m-%d %H:%M:%S')
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    # 单条 EXIT trap：结束时间与恢复时钟必须写在同一个 trap 里，两个 trap 会互相覆盖。
    _got_signal=0
    _restore_clock() { date -s "${current_time}" >/dev/null 2>&1 || true; }
    _on_exit() {
        local rc=$?
        # 先恢复时钟再打 timing 行：顺序反了，end 会带上跳变后的时间戳，把问题掩盖掉
        _restore_clock
        if [ "${_got_signal}" = "1" ]; then
            # TERM/INT 退出时 $? 是 128+N（信号导致的退出码），不是用例结论
            LOG_WARN "[case-timing] end $(date +%s) $(date +%FT%T) exit=${rc} reason=signal"
        else
            LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=${rc} reason=exit"
        fi
    }
    trap '_got_signal=1; exit 130' INT
    trap '_got_signal=1; exit 143' TERM
    trap '_on_exit' EXIT
    LOG_INFO "Start executing testcase!"
    timedatectl | grep "Local time"
    CHECK_RESULT $?
    timedatectl set-ntp yes
    CHECK_RESULT $?
    SLEEP_WAIT 5
    timedatectl | grep "NTP service" | grep " active"
    CHECK_RESULT $?
    timedatectl set-ntp no
    SLEEP_WAIT 5
    # systemd 拒绝把时钟设置到编译时间之前，因此使用相对当前时间的将来时间点。
    # 只前跳 5 分钟：前跳 2 天会让墙钟 elapsed 瞬间超过 1800s 硬超时，旧 runner 直接 killpg。
    # 必须给完整时间戳：set-time 接受部分格式并把缺失部分归零，
    # 报告 173 的 48 条污染正是 set-time 2026-12-18 被补成 00:00:00 造成的。
    target_time=$(date -d '+5 minutes' '+%Y-%m-%d %H:%M:%S')
    timedatectl set-time "${target_time}"
    SLEEP_WAIT 5
    CHECK_RESULT $?
    timedatectl | grep "Local time" | grep -F "${target_time%:*}"
    CHECK_RESULT $?
    # 只给 HH:MM:SS，验证 set-time 的部分格式用法；用当前 +1 分钟，
    # 避免硬编码时刻在凌晨运行时变成最多 ~11 小时的前跳（旧框架会立刻 killpg）。
    target_hms=$(date -d '+1 minute' '+%H:%M:%S')
    timedatectl set-time "${target_hms}"
    SLEEP_WAIT 5
    CHECK_RESULT $?
    timedatectl | grep "Local time" | grep -F "${target_hms%:*}"
    CHECK_RESULT $?
    # Asia/Beijing 不是 tzdata 中的合法时区，从 list-timezones 里取一个真实存在的
    ret=$(timedatectl list-timezones | grep -c "^Asia/")
    CHECK_RESULT "$ret" 0 1
    test_zone=$(timedatectl list-timezones | grep "^Asia/" | head -n 1)
    timedatectl set-timezone "${test_zone}"
    timedatectl | grep "${test_zone}"
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    timedatectl set-ntp no || true
    # 用 date -s 恢复：set-time 子命令会撞 systemd 的编译时间下限（见 run_test 注释），
    # 同套件的 oe_test_basic_Hwclcok_setting、oe_test_basic_date_common 都用 date -s 恢复成功。
    date -s "${current_time}"
    clock_restore_rc=$?
    [ "${clock_restore_rc}" -eq 0 ] || LOG_ERROR "restore system clock failed, current=$(date '+%F %T')"
    CHECK_RESULT "${clock_restore_rc}" 0 0 "restore system clock failed"
    # 立刻恢复 NTP：时钟已复位，让 chronyd 尽快把时间校准到真实时刻；
    # 放到函数末尾会因后续任一步失败/被杀而永远执行不到（本用例原 bug 的一部分）。
    timedatectl set-ntp yes || true
    [ -n "${localzone}" ] && timedatectl set-timezone "${localzone}" || true
    LOG_INFO "Finish environment cleanup."
}

main "$@"
