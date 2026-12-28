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
# @Desc      :   tar archive, list and extract keep content and attributes
# @TC        :   TC-TR-0015-01
# @Upstream  :   testcases/functional/pkgs/TC-TR-0015-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_pkgs_tar"
SRC_DIR="${TEST_DIR}/src"
DEST_DIR="${TEST_DIR}/dest"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "tar coreutils findutils"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${SRC_DIR}/sub/deep" "${DEST_DIR}"
    echo "plain-data" >"${SRC_DIR}/plain.txt"
    echo "中文数据" >"${SRC_DIR}/中文.txt"
    : >"${SRC_DIR}/empty.txt"
    echo "space-data" >"${SRC_DIR}/file with space.txt"
    head -c 1024 /dev/urandom >"${SRC_DIR}/binary.bin"
    echo "nested-data" >"${SRC_DIR}/sub/deep/nested.txt"
    ln -s plain.txt "${SRC_DIR}/link.txt"
    ln -s /nonexistent-target "${SRC_DIR}/broken.link"
    ln "${SRC_DIR}/plain.txt" "${SRC_DIR}/hard.txt"
    printf '#!/bin/sh\necho ok\n' >"${SRC_DIR}/script.sh"
    chmod 755 "${SRC_DIR}/script.sh"
    chmod 600 "${SRC_DIR}/plain.txt"
    touch -t 202001010101 "${SRC_DIR}/plain.txt" "${SRC_DIR}/script.sh"
    (cd "${SRC_DIR}" && find . -type f -exec md5sum {} + | sort) >"${TEST_DIR}/baseline.md5"
    # Attributes that must survive archive/ extract: type, mode, owner, symlink
    # target and mtime. The inode is excluded on purpose (it cannot be preserved
    # across extraction; hard-link identity is asserted separately by inode equality).
    # 用 %Ts（整秒）而不是 %T@（带亚秒）：tar 只恢复整秒 mtime，解包后亚秒位归零，
    # 逐字比较会把"亚秒精度丢失"误判成"属性未保留"。
    (cd "${SRC_DIR}" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l|%Ts\n' | sort) \
        >"${TEST_DIR}/baseline.attr"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: test data and both baselines are complete.
    baseline_files=$(wc -l <"${TEST_DIR}/baseline.md5")
    baseline_attrs=$(wc -l <"${TEST_DIR}/baseline.attr")
    test -d "${SRC_DIR}" && test "${baseline_files}" -ge 8 && test "${baseline_attrs}" -ge 12
    CHECK_RESULT $? 0 0 "baseline incomplete: md5_lines=${baseline_files} attr_lines=${baseline_attrs}"

    # Expected result 2: archive creation exits 0.
    (cd "${TEST_DIR}" && tar -cvf test.tar src) >"${TEST_DIR}/tar-create.log" 2>&1
    create_rc=$?
    test "${create_rc}" -eq 0 && test -s "${TEST_DIR}/test.tar"
    CHECK_RESULT $? 0 0 "tar -cvf failed, rc=${create_rc}: $(tail -n 5 "${TEST_DIR}/tar-create.log")"

    # Expected result 3: the member list contains every expected member.
    tar -tf "${TEST_DIR}/test.tar" >"${TEST_DIR}/tar-list.log" 2>&1
    list_rc=$?
    members_ok=0
    for member in plain.txt 中文.txt empty.txt "file with space.txt" binary.bin sub/deep/nested.txt \
        link.txt broken.link hard.txt script.sh; do
        # -x: the member list is data, so an exact whole-line match; -v would add
        # mode/owner columns and make this a match against formatted output.
        grep -qxF "src/${member}" "${TEST_DIR}/tar-list.log" || members_ok=1
    done
    test "${list_rc}" -eq 0 && test "${members_ok}" -eq 0
    CHECK_RESULT $? 0 0 "tar member list is incomplete, rc=${list_rc}: $(cat "${TEST_DIR}/tar-list.log")"

    # Expected result 4: extraction exits 0.
    tar -xvf "${TEST_DIR}/test.tar" -C "${DEST_DIR}" >"${TEST_DIR}/tar-extract.log" 2>&1
    extract_rc=$?
    test "${extract_rc}" -eq 0 && test -d "${DEST_DIR}/src"
    CHECK_RESULT $? 0 0 "tar -xvf failed, rc=${extract_rc}: $(tail -n 5 "${TEST_DIR}/tar-extract.log")"

    # Expected result 5: md5 lists and directory structure match the baseline.
    (cd "${DEST_DIR}/src" && find . -type f -exec md5sum {} + | sort) >"${TEST_DIR}/after.md5"
    (cd "${DEST_DIR}/src" && find . -type d | sort) >"${TEST_DIR}/after.dirs"
    (cd "${SRC_DIR}" && find . -type d | sort) >"${TEST_DIR}/baseline.dirs"
    diff -u "${TEST_DIR}/baseline.md5" "${TEST_DIR}/after.md5" >"${TEST_DIR}/md5.diff" 2>&1
    md5_diff_rc=$?
    diff -u "${TEST_DIR}/baseline.dirs" "${TEST_DIR}/after.dirs" >"${TEST_DIR}/dir.diff" 2>&1
    dir_diff_rc=$?
    test "${md5_diff_rc}" -eq 0 && test "${dir_diff_rc}" -eq 0
    CHECK_RESULT $? 0 0 "content/structure mismatch: md5_diff=${md5_diff_rc} dir_diff=${dir_diff_rc}: $(tail -n 10 "${TEST_DIR}/md5.diff" "${TEST_DIR}/dir.diff")"

    # Expected result 5b: the attribute baseline taken in pre_test is reproduced by
    # the extracted tree (type mode owner symlink-target mtime), so the "attributes
    # are preserved" claim is actually compared instead of only counted.
    (cd "${DEST_DIR}/src" && find . \( -type d -o -type f -o -type l \) -printf '%p|%y|%m|%u|%l|%Ts\n' | sort) \
        >"${TEST_DIR}/after.attr"
    diff -u "${TEST_DIR}/baseline.attr" "${TEST_DIR}/after.attr" >"${TEST_DIR}/attr.diff" 2>&1
    attr_diff_rc=$?
    test "${attr_diff_rc}" -eq 0
    CHECK_RESULT $? 0 0 "attribute mismatch after extraction: $(tail -n 15 "${TEST_DIR}/attr.diff")"

    # Expected result 6: symlink and broken symlink targets are preserved.
    link_target=$(readlink "${DEST_DIR}/src/link.txt")
    broken_target=$(readlink "${DEST_DIR}/src/broken.link")
    test "${link_target}" = "plain.txt" && test "${broken_target}" = "/nonexistent-target"
    CHECK_RESULT $? 0 0 "symlink targets changed: link='${link_target}' broken='${broken_target}'"

    # Expected result 7: hard link inode is preserved.
    plain_inode=$(stat -c '%i' "${DEST_DIR}/src/plain.txt")
    hard_inode=$(stat -c '%i' "${DEST_DIR}/src/hard.txt")
    test "${plain_inode}" = "${hard_inode}"
    CHECK_RESULT $? 0 0 "hard link relationship lost: plain=${plain_inode} hard=${hard_inode}"

    # Expected result 8: permissions 600/755 and mtimes are preserved.
    plain_mode=$(stat -c '%a' "${DEST_DIR}/src/plain.txt")
    script_mode=$(stat -c '%a' "${DEST_DIR}/src/script.sh")
    plain_mtime=$(stat -c '%Y' "${DEST_DIR}/src/plain.txt")
    script_mtime=$(stat -c '%Y' "${DEST_DIR}/src/script.sh")
    src_plain_mtime=$(stat -c '%Y' "${SRC_DIR}/plain.txt")
    src_script_mtime=$(stat -c '%Y' "${SRC_DIR}/script.sh")
    test "${plain_mode}" = "600" && test "${script_mode}" = "755" &&
        test "${plain_mtime}" = "${src_plain_mtime}" && test "${script_mtime}" = "${src_script_mtime}"
    CHECK_RESULT $? 0 0 "permission/mtime mismatch: plain=${plain_mode}/${plain_mtime} script=${script_mode}/${script_mtime}"

    # Expected result 9: the test directory is removed.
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
