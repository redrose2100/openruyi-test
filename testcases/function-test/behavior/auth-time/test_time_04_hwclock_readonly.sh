#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time I04: hwclock can read the RTC (read-only, the hardware clock is never written)
# @TC     : TC-FT-TIME-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd hwclock date
    # 只有"设备根本不存在"才是环境不可构造；设备在但读失败属于产品缺陷，留给 run_test 判红。
    if [ ! -e /dev/rtc0 ] && [ ! -e /dev/rtc ]; then
        fixture_skip no_rtc "no /dev/rtc0 or /dev/rtc present"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rtc_value=$(hwclock --show 2>/tmp/ft_time_04_hwclock.err)
    hwclock_rc=$?
    parsed=$(date -d "${rtc_value}" '+%Y' 2>/dev/null)
    hwclock_err=$(tr '\n' '|' </tmp/ft_time_04_hwclock.err)
    readable=no
    [ "${hwclock_rc}" -eq 0 ] && [ -n "${parsed}" ] && readable=yes
    LOG_INFO "hwclock_rc=${hwclock_rc} rtc='${rtc_value}' parsed_year='${parsed}' err='${hwclock_err}'"

    assert_eq "hwclock_rc=${hwclock_rc} rtc_readable=${readable}" \
        "hwclock_rc=0 rtc_readable=yes" \
        "hwclock --show must read a parseable RTC time; no write to the hardware clock is performed (I04): err='${hwclock_err}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_time_04_hwclock.err
    LOG_INFO "End to restore the test environment."
}

main "$@"
