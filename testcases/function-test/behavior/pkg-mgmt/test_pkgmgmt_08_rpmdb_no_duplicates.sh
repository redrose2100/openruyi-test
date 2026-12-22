#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   pkg-mgmt B01: install/remove/install cycles do not duplicate rpmdb entries
# @TC        :   TC-FT-PKG-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_08_rpmdb_no_duplicates"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg bc tree zip unzip || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cycle_rc=""
    for round in 1 2 3; do
        dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install_${round}.log" 2>&1
        cycle_rc="${cycle_rc}${?}"
        dnf -y remove "${PICK_PKG}" >"${TEST_DIR}/remove_${round}.log" 2>&1
        cycle_rc="${cycle_rc}${?}"
    done
    LOG_INFO "install/remove rc sequence: ${cycle_rc} (expect 000000)"

    # 最后一轮装回来，再查重复：只查已安装集合，避免把仓库里的多版本误判成重复。
    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/final.log" 2>&1
    final_rc=$?
    duplicates=$(rpm -qa --qf '%{NAME}\n' 2>/dev/null | sort | uniq -d | tr '\n' ' ')
    LOG_INFO "duplicate installed package names: '${duplicates:-<none>}'"

    if [ "${cycle_rc}" = "000000" ] && [ "${final_rc}" -eq 0 ] && [ -z "${duplicates}" ]; then
        actual="rc=clean duplicates=<none>"
    else
        actual="rc=${cycle_rc} final=${final_rc} duplicates=${duplicates:-<none>}"
    fi
    assert_eq "${actual}" "rc=clean duplicates=<none>" \
        "three install/remove cycles of ${PICK_PKG} must keep rpmdb free of duplicate names"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dnf -y remove "${PICK_PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
