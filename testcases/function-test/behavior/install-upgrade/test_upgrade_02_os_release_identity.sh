#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K01: /etc/os-release and /usr/lib/os-release agree on ID and VERSION_ID
# @TC     : TC-FT-UPG-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
ETC_RELEASE=/etc/os-release
USR_RELEASE=/usr/lib/os-release

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd awk
    if [ ! -f "${ETC_RELEASE}" ] || [ ! -f "${USR_RELEASE}" ]; then
        LOG_ERROR "Precondition failed: ${ETC_RELEASE} or ${USR_RELEASE} is missing"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    etc_id=$(awk -F= '$1=="ID" {gsub(/"/, "", $2); print $2}' "${ETC_RELEASE}" 2>/dev/null)
    usr_id=$(awk -F= '$1=="ID" {gsub(/"/, "", $2); print $2}' "${USR_RELEASE}" 2>/dev/null)
    etc_ver=$(awk -F= '$1=="VERSION_ID" {gsub(/"/, "", $2); print $2}' "${ETC_RELEASE}" 2>/dev/null)
    usr_ver=$(awk -F= '$1=="VERSION_ID" {gsub(/"/, "", $2); print $2}' "${USR_RELEASE}" 2>/dev/null)
    consistent=no
    [ -n "${etc_id}" ] && [ "${etc_id}" = "${usr_id}" ] && [ -n "${etc_ver}" ] && [ "${etc_ver}" = "${usr_ver}" ] && consistent=yes
    LOG_INFO "etc_id='${etc_id}' usr_id='${usr_id}' etc_ver='${etc_ver}' usr_ver='${usr_ver}' consistent=${consistent}"

    assert_eq "etc='${etc_id}/${etc_ver}' usr='${usr_id}/${usr_ver}' consistent=${consistent}" \
        "etc='${etc_id}/${etc_ver}' usr='${etc_id}/${etc_ver}' consistent=yes" \
        "${ETC_RELEASE} and ${USR_RELEASE} must carry the same ID and VERSION_ID (K01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
