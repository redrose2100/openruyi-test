#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : ns-unshare 18: mount+uts+pid+net unshared together isolate all four views at once
# @TC     : TC-FT-NS-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_ns_18"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare hostname ip findmnt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/mnt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_hostname=$(hostname 2>/dev/null)
    host_links=$(ip -o link show 2>/dev/null | wc -l)
    inside=$(unshare --mount --uts --pid --net --fork bash -c "
        hostname w5ns18
        echo \"hostname=\$(hostname)\"
        echo \"links=\$(ip -o link show | wc -l)\"
        echo \"self=\$\$\"
        mount -t tmpfs tmpfs '${TEST_DIR}/mnt'
        echo \"propagation=\$(findmnt -no PROPAGATION /)\"
    " 2>"${TEST_DIR}/in.err")
    inner_rc=$?
    inside_hostname=$(printf '%s\n' "${inside}" | sed -n 's/^hostname=//p')
    inside_links=$(printf '%s\n' "${inside}" | sed -n 's/^links=//p')
    inside_self=$(printf '%s\n' "${inside}" | sed -n 's/^self=//p')
    inside_prop=$(printf '%s\n' "${inside}" | sed -n 's/^propagation=//p')
    all_ok="no"
    [ "${inside_hostname}" = "w5ns18" ] && [ "${inside_links}" = "1" ] && [ "${inside_self}" = "1" ] &&
        [ "${inside_prop}" = "private" ] && all_ok="yes"
    after_hostname=$(hostname 2>/dev/null)
    host_untouched="no"
    [ "${after_hostname}" = "${host_hostname}" ] && host_untouched="yes"
    LOG_INFO "inner_rc=${inner_rc} hostname='${inside_hostname}' links='${inside_links}' self='${inside_self}' propagation='${inside_prop}' host_hostname_before='${host_hostname}' after='${after_hostname}' host_links_before=${host_links}"

    assert_eq "inner_rc=${inner_rc} all_four_views_isolated=${all_ok} host_hostname_untouched=${host_untouched}" \
        "inner_rc=0 all_four_views_isolated=yes host_hostname_untouched=yes" \
        "combined unshare must give a separate hostname, one loopback, PID 1 and a private mount tree in one child"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
