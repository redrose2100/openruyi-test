#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E03: nsswitch keeps files before dns for hosts lookups
# @TC     : TC-FT-NET-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd getent
    [ -r /etc/nsswitch.conf ] || { LOG_ERROR "Precondition failed: /etc/nsswitch.conf is not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    hosts_line=$(awk '$1 == "hosts:" {$1 = ""; sub(/^[ \t]+/, ""); print; exit}' /etc/nsswitch.conf 2>/dev/null)
    files_pos=$(printf '%s\n' "${hosts_line}" | awk '{for (i = 1; i <= NF; i++) if ($i == "files") {print i; exit}}')
    dns_pos=$(printf '%s\n' "${hosts_line}" | awk '{for (i = 1; i <= NF; i++) if ($i == "dns") {print i; exit}}')
    localhost_line=$(getent hosts localhost 2>/dev/null | head -n 1)
    LOG_INFO "hosts_line='${hosts_line}' files_pos=${files_pos:-none} dns_pos=${dns_pos:-none} localhost='${localhost_line}'"

    order="bad"
    if [ -n "${files_pos}" ] && [ -n "${dns_pos}" ] && [ "${files_pos}" -lt "${dns_pos}" ]; then
        order="files_before_dns"
    fi
    case "${localhost_line}" in
    127.0.0.1*|::1*) localhost_ok="yes" ;;
    *) localhost_ok="no" ;;
    esac
    assert_eq "hosts_order=${order} localhost=${localhost_ok}" \
        "hosts_order=files_before_dns localhost=yes" \
        "nsswitch hosts must consult files before dns and still resolve localhost (E03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
