#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time I01: chronyd serves its local tracking data over the cmd socket, no external NTP
# @TC     : TC-FT-TIME-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v chronyd >/dev/null 2>&1 || DNF_INSTALL chrony
    require_cmd chronyd chronyc systemctl
    snapshot_service chronyd
    systemctl start chronyd >/dev/null 2>&1
    systemctl is-active --quiet chronyd || { LOG_ERROR "Precondition failed: chronyd cannot be started with the shipped config"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tracking=$(chronyc -n tracking 2>/tmp/ft_time_01_chronyc.err)
    chronyc_rc=$?
    has_reference=$(printf '%s\n' "${tracking}" | grep -cE '^Reference ID[[:space:]]*:')
    local_socket=no
    [ "${chronyc_rc}" -eq 0 ] && [ "${has_reference}" -ge 1 ] && local_socket=yes
    LOG_INFO "chronyc_rc=${chronyc_rc} reference_lines=${has_reference} first='$(printf '%s\n' "${tracking}" | head -n 1)' err=$(tail -n 2 /tmp/ft_time_01_chronyc.err | tr '\n' '|')"

    assert_eq "chronyc_local_tracking=${local_socket}" \
        "chronyc_local_tracking=yes" \
        "chronyd must answer chronyc over its local socket and report a Reference ID (I01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_time_01_chronyc.err
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
