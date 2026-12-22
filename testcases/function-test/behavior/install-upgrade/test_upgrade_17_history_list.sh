#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K04: dnf history lists the last transaction with an id
# @TC     : TC-FT-UPG-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    txn_id=$(dnf history list 2>/dev/null | awk '$1 ~ /^[0-9]+$/ {print $1; exit}')
    last_id=$(dnf history list 2>/dev/null | awk '$1 ~ /^[0-9]+$/ {id=$1} END {print id}')
    listed=no
    [ -n "${txn_id}" ] && [ -n "${last_id}" ] && listed=yes
    LOG_INFO "first_txn_id='${txn_id}' last_txn_id='${last_id}' listed=${listed}"

    assert_eq "history_listed=${listed} last_txn='${last_id}'" \
        "history_listed=yes last_txn='${last_id}'" \
        "dnf history must record rollback points with numeric transaction ids (K04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
