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
# @Desc   : ns-unshare 14: inside the user namespace the process holds CAP_SYS_ADMIN in its own ns
# @TC     : TC-FT-NS-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_ns.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_ns_14"
CAP_SYS_ADMIN_BIT=2097152

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools unshare awk
    w5_user_ns_required
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    inside_cap=$(unshare --user --map-root-user cat /proc/self/status 2>"${TEST_DIR}/in.err" |
        awk '$1 == "CapEff:" {print $2; exit}')
    inner_rc=$?
    host_cap=$(awk '$1 == "CapEff:" {print $2; exit}' /proc/self/status 2>/dev/null)
    if [ -z "${inside_cap}" ]; then
        LOG_ERROR "Precondition failed: no CapEff inside the user namespace (stderr='$(w5_evidence "${TEST_DIR}/in.err")')"
        exit 1
    fi
    inside_dec=$((16#${inside_cap}))
    if [ $((inside_dec & CAP_SYS_ADMIN_BIT)) -ne 0 ]; then
        has_admin="yes"
    else
        has_admin="no"
    fi
    LOG_INFO "inner_rc=${inner_rc} inside_cap_eff=${inside_cap} host_cap_eff=${host_cap} has_cap_sys_admin=${has_admin}"

    assert_eq "cap_eff_readable=$([ -n "${inside_cap}" ] && echo yes || echo no) has_cap_sys_admin=${has_admin}" \
        "cap_eff_readable=yes has_cap_sys_admin=yes" \
        "a mapped-root user namespace must grant CAP_SYS_ADMIN inside it (mount/netns work without real privilege)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
