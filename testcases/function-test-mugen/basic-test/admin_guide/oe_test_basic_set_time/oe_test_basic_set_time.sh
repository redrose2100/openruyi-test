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
    # 改时钟的用例第一件事就是把原值和 chronyd 原状态记下来，post_test 才有东西可恢复。
    current_time=$(date '+%Y-%m-%d %H:%M:%S')
    chronyd_was_active=$(systemctl is-active chronyd 2>/dev/null || true)
    LOG_INFO "original clock='${current_time}', chronyd='${chronyd_was_active}'"
    timedatectl set-ntp no
    SLEEP_WAIT 5
    # 用 timedatectl show / date 取值，避免依赖固定的输出行号和字段位置
    localzone=$(timedatectl show -p Timezone --value 2>/dev/null)
    [ -n "${localzone}" ] || localzone=$(timedatectl | awk -F': *' '/Time zone/{print $2}' | awk '{print $1}')
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    # EXIT trap 归框架所有：用例内再写 trap EXIT 会覆盖 handle_signal，post_test 不执行。
    # 时钟恢复在 post_test 里做（成功与失败路径都经过框架的 EXIT trap）。
    _got_signal=0
    trap '_got_signal=1; exit 130' INT
    trap '_got_signal=1; exit 143' TERM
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
    # 恢复顺序：① 先压制 NTP——chronyd 在一两秒内就会把 set-time 的结果拉回去
    # ② timedatectl set-time 设回原值，失败回落 date -s
    # ③ 把 chronyd 恢复到 pre_test 里的原状态 ④ 打印恢复后的时间，便于核对
    timedatectl set-ntp no >/dev/null 2>&1 || true
    [ "${chronyd_was_active}" = "active" ] && systemctl stop chronyd >/dev/null 2>&1 || true
    # set-time 子命令会撞 systemd 的编译时间下限（见 run_test 注释），
    # 所以失败时回落同套件惯用的 date -s。
    timedatectl set-time "${current_time}" >/dev/null 2>&1 || date -s "${current_time}" >/dev/null
    clock_restore_rc=$?
    [ "${chronyd_was_active}" = "active" ] && systemctl start chronyd >/dev/null 2>&1 || true
    LOG_INFO "clock after restore: $(date '+%Y-%m-%d %H:%M:%S') (original '${current_time}')"
    [ "${clock_restore_rc}" -eq 0 ] || LOG_ERROR "restore system clock failed, current=$(date '+%F %T')"
    CHECK_RESULT "${clock_restore_rc}" 0 0 "restore system clock failed"
    # 立刻恢复 NTP：时钟已复位，让 chronyd 尽快把时间校准到真实时刻；
    # 放到函数末尾会因后续任一步失败/被杀而永远执行不到（本用例原 bug 的一部分）。
    timedatectl set-ntp yes || true
    [ -n "${localzone}" ] && timedatectl set-timezone "${localzone}" || true
    LOG_INFO "Finish environment cleanup."
}

main "$@"
