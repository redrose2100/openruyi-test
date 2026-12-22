#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time I03: a manual forward clock step is visible to CLOCK_REALTIME and reversible
# @TC     : TC-FT-TIME-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180
ORIGINAL_EPOCH=""
STEP=5

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd date systemctl
    # chronyd/ntpd 在跑时会把 date -s 的结果拉回去，先停掉；原状态由 post_test 还原。
    snapshot_service chronyd
    snapshot_service ntpd
    systemctl stop chronyd >/dev/null 2>&1
    systemctl stop ntpd >/dev/null 2>&1
    ORIGINAL_EPOCH=$(date +%s)
    LOG_INFO "original epoch=${ORIGINAL_EPOCH}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    target_epoch=$((ORIGINAL_EPOCH + STEP))
    date -s "@${target_epoch}" >/tmp/ft_time_03_set.log 2>&1
    set_rc=$?
    new_epoch=$(date +%s)
    jumped=$((new_epoch - ORIGINAL_EPOCH))
    set_err=$(tr '\n' '|' </tmp/ft_time_03_set.log)
    LOG_INFO "set_rc=${set_rc} new_epoch=${new_epoch} jumped=${jumped} expected=${STEP} err='${set_err}'"

    # root 已就绪，date -s 失败与跳变量不符都是缺陷：一条断言同时覆盖退出码与严格等值。
    assert_eq "set_rc=${set_rc} clock_advanced_by=${jumped}" \
        "set_rc=0 clock_advanced_by=${STEP}" \
        "date -s @${target_epoch} must move CLOCK_REALTIME forward by ${STEP}s (I03): set_rc=${set_rc} err='${set_err}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${ORIGINAL_EPOCH}" ]; then
        date -s "@${ORIGINAL_EPOCH}" >/dev/null 2>&1 || LOG_WARN "could not restore clock to ${ORIGINAL_EPOCH}"
    fi
    restore_service
    rm -f /tmp/ft_time_03_set.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
