#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time I02: timedatectl set-timezone changes the reported zone and the /etc/localtime link
# @TC     : TC-FT-TIME-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
TARGET_ZONE=Asia/Shanghai

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd timedatectl readlink
    if [ ! -f "/usr/share/zoneinfo/${TARGET_ZONE}" ]; then
        LOG_ERROR "Precondition failed: /usr/share/zoneinfo/${TARGET_ZONE} is missing (tzdata)"
        exit 1
    fi
    ORIGINAL_ZONE=$(timedatectl show -p Timezone --value 2>/dev/null)
    if [ -z "${ORIGINAL_ZONE}" ]; then
        LOG_ERROR "Precondition failed: timedatectl cannot read the current Timezone"
        exit 1
    fi
    LOG_INFO "original timezone=${ORIGINAL_ZONE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timedatectl set-timezone "${TARGET_ZONE}" >/tmp/ft_time_02_set.log 2>&1
    set_rc=$?
    reported=$(timedatectl show -p Timezone --value 2>/dev/null)
    link=$(readlink -f /etc/localtime 2>/dev/null)
    matches=no
    [ "${reported}" = "${TARGET_ZONE}" ] && [ "${link}" = "/usr/share/zoneinfo/${TARGET_ZONE}" ] && matches=yes
    LOG_INFO "set_rc=${set_rc} reported='${reported}' localtime='${link}' matches=${matches} log=$(tr '\n' '|' </tmp/ft_time_02_set.log)"

    assert_eq "set=${set_rc} zone='${reported}' localtime='${link}' matches=${matches}" \
        "set=0 zone='${TARGET_ZONE}' localtime='/usr/share/zoneinfo/${TARGET_ZONE}' matches=yes" \
        "timedatectl set-timezone must update both the DBus timezone and /etc/localtime (I02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${ORIGINAL_ZONE}" ]; then
        timedatectl set-timezone "${ORIGINAL_ZONE}" >/dev/null 2>&1
    fi
    rm -f /tmp/ft_time_02_set.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
