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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   coreutils file operations and permission control
# @TC        :   TC-TR-0015-03
# @Upstream  :   testcases/functional/pkgs/TC-TR-0015-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_pkgs_coreutils"
TEST_USER="openruyi"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "coreutils"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    chmod 755 "${TEST_DIR}"
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user ${TEST_USER} is missing: the permission check cannot run"
        exit 1
    fi
    if ! command -v runuser >/dev/null 2>&1; then
        LOG_ERROR "runuser is not available to execute commands as ${TEST_USER}"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    work="${TEST_DIR}/work"
    mkdir -p "${work}/dir"
    echo "copy-data" >"${work}/file.txt"

    # Expected result 1: mkdir/cp/mv/ln/rm all exit 0 with the expected results.
    mkdir -p "${work}/newdir" &&
        cp -f "${work}/file.txt" "${work}/copy.txt" &&
        mv -f "${work}/copy.txt" "${work}/moved.txt" &&
        ln -s file.txt "${work}/symlink" &&
        ln "${work}/file.txt" "${work}/hardlink" &&
        rm -f "${work}/moved.txt"
    ops_rc=$?
    test "${ops_rc}" -eq 0 && test -d "${work}/newdir" && test ! -e "${work}/moved.txt" &&
        test "$(readlink "${work}/symlink")" = "file.txt" &&
        test "$(stat -c '%i' "${work}/file.txt")" = "$(stat -c '%i' "${work}/hardlink")"
    CHECK_RESULT $? 0 0 "coreutils file operation failed, rc=${ops_rc}"

    # Expected result 2: chmod sets 600 on the file and 755 on the directory.
    chmod 600 "${work}/file.txt" && chmod 755 "${work}/newdir"
    chmod_rc=$?
    file_mode=$(stat -c '%a' "${work}/file.txt")
    dir_mode=$(stat -c '%a' "${work}/newdir")
    test "${chmod_rc}" -eq 0 && test "${file_mode}" = "600" && test "${dir_mode}" = "755"
    CHECK_RESULT $? 0 0 "chmod result mismatch: chmod_rc=${chmod_rc} file=${file_mode} dir=${dir_mode}"

    # Expected result 3: a normal user cannot remove a root-owned file.
    mkdir -p "${work}/rootonly"
    echo "root-data" >"${work}/rootonly/rootfile"
    chmod 700 "${work}/rootonly"
    mkdir -p "${TEST_DIR}/userhome"
    chown "${TEST_USER}" "${TEST_DIR}/userhome"
    runuser -u "${TEST_USER}" -- rm -f "${work}/rootonly/rootfile" >"${TEST_DIR}/rm-denied.log" 2>&1
    rm_rc=$?
    LOG_INFO "rm denial diagnostic: $(grep -mi 'permission denied' "${TEST_DIR}/rm-denied.log" | head -n 1)"
    # The verdict is "non-zero exit and the file survived"; the wording is recorded
    # only, because rm's message is localised.
    test "${rm_rc}" -ne 0 &&
        test -f "${work}/rootonly/rootfile" && test "$(stat -c '%U' "${work}/rootonly/rootfile")" = "root"
    CHECK_RESULT $? 0 0 "root-owned file removal was not denied, rc=${rm_rc}: $(cat "${TEST_DIR}/rm-denied.log")"

    # Expected result 4: the test directory is removed without leftovers.
    test -d "${TEST_DIR}" && rm -rf "${TEST_DIR}" && test ! -e "${TEST_DIR}"
    CHECK_RESULT $? 0 0 "test directory ${TEST_DIR} was not removed."

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
