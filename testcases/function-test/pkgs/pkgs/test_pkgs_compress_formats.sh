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
# @Desc      :   gzip/xz/zstd compression, decompression and integrity checks
# @TC        :   TC-TR-0015-02
# @Upstream  :   testcases/functional/pkgs/TC-TR-0015-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_pkgs_compress"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gzip xz zstd tar coreutils"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/pkgsrc/sub" "${TEST_DIR}/out-gz" "${TEST_DIR}/out-xz" "${TEST_DIR}/out-zst"
    head -c 4194304 /dev/urandom >"${TEST_DIR}/data.bin"
    echo "source-one" >"${TEST_DIR}/pkgsrc/one.txt"
    echo "source-two" >"${TEST_DIR}/pkgsrc/sub/two.txt"
    md5sum "${TEST_DIR}/data.bin" | awk '{print $1}' >"${TEST_DIR}/source.md5"
    (cd "${TEST_DIR}/pkgsrc" && find . -type f -exec md5sum {} + | awk '{print $1}' | sort) >"${TEST_DIR}/pkgsrc.md5"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    source_md5=$(cat "${TEST_DIR}/source.md5")

    # Expected result 1: the fixture exists. Its size is this script's own `head -c`
    # output, so it is logged, not asserted; the md5 baseline must be usable though,
    # otherwise every "content preserved" verdict below compares against nothing.
    LOG_INFO "data.bin size=$(stat -c '%s' "${TEST_DIR}/data.bin") source_md5=${source_md5}"
    test -n "${source_md5}"
    CHECK_RESULT $? 0 0 "the md5 baseline of data.bin was not recorded"

    # Expected result 2: gzip, xz and zstd compress with exit code 0.
    (cd "${TEST_DIR}" && gzip -k data.bin) >"${TEST_DIR}/gzip.log" 2>&1
    gzip_rc=$?
    (cd "${TEST_DIR}" && xz -k data.bin) >"${TEST_DIR}/xz.log" 2>&1
    xz_rc=$?
    (cd "${TEST_DIR}" && zstd -k data.bin) >"${TEST_DIR}/zstd.log" 2>&1
    zstd_rc=$?
    test "${gzip_rc}" -eq 0 && test "${xz_rc}" -eq 0 && test "${zstd_rc}" -eq 0
    CHECK_RESULT $? 0 0 "compression failed: gzip=${gzip_rc} xz=${xz_rc} zstd=${zstd_rc}"

    # Expected result 3: all three formats decompress with exit code 0.
    (cd "${TEST_DIR}" && gzip -dc data.bin.gz >data.gzip.bin) >"${TEST_DIR}/gunzip.log" 2>&1
    gunzip_rc=$?
    (cd "${TEST_DIR}" && xz -dc data.bin.xz >data.xz.bin) >"${TEST_DIR}/unxz.log" 2>&1
    unxz_rc=$?
    (cd "${TEST_DIR}" && zstd -dc data.bin.zst >data.zstd.bin) >"${TEST_DIR}/unzstd.log" 2>&1
    unzstd_rc=$?
    test "${gunzip_rc}" -eq 0 && test "${unxz_rc}" -eq 0 && test "${unzstd_rc}" -eq 0
    CHECK_RESULT $? 0 0 "decompression failed: gzip=${gunzip_rc} xz=${unxz_rc} zstd=${unzstd_rc}"

    # Expected result 4: all three integrity tests exit 0.
    (cd "${TEST_DIR}" && gzip -t data.bin.gz) >"${TEST_DIR}/gzip-t.log" 2>&1
    gzip_t_rc=$?
    (cd "${TEST_DIR}" && xz -t data.bin.xz) >"${TEST_DIR}/xz-t.log" 2>&1
    xz_t_rc=$?
    (cd "${TEST_DIR}" && zstd -t data.bin.zst) >"${TEST_DIR}/zstd-t.log" 2>&1
    zstd_t_rc=$?
    test "${gzip_t_rc}" -eq 0 && test "${xz_t_rc}" -eq 0 && test "${zstd_t_rc}" -eq 0
    CHECK_RESULT $? 0 0 "integrity check failed: gzip=${gzip_t_rc} xz=${xz_t_rc} zstd=${zstd_t_rc}"

    # Expected result 5: the three decompressed outputs keep the original md5.
    gzip_md5=$(md5sum "${TEST_DIR}/data.gzip.bin" | awk '{print $1}')
    xz_md5=$(md5sum "${TEST_DIR}/data.xz.bin" | awk '{print $1}')
    zstd_md5=$(md5sum "${TEST_DIR}/data.zstd.bin" | awk '{print $1}')
    test "${gzip_md5}" = "${source_md5}" && test "${xz_md5}" = "${source_md5}" && test "${zstd_md5}" = "${source_md5}"
    CHECK_RESULT $? 0 0 "decompressed md5 mismatch: gzip=${gzip_md5} xz=${xz_md5} zstd=${zstd_md5} source=${source_md5}"

    # Expected result 6: tar+gzip/xz/zstd create, list and extract, and md5 sets match the source.
    (cd "${TEST_DIR}" && tar -czf test.tar.gz pkgsrc) >"${TEST_DIR}/targz.log" 2>&1
    targz_rc=$?
    (cd "${TEST_DIR}" && tar -cJf test.tar.xz pkgsrc) >"${TEST_DIR}/tarxz.log" 2>&1
    tarxz_rc=$?
    (cd "${TEST_DIR}" && tar --zstd -cf test.tar.zst pkgsrc) >"${TEST_DIR}/tarzst.log" 2>&1
    tarzst_rc=$?
    tar -tf "${TEST_DIR}/test.tar.gz" >/dev/null 2>&1; list_gz_rc=$?
    tar -tf "${TEST_DIR}/test.tar.xz" >/dev/null 2>&1; list_xz_rc=$?
    tar -tf "${TEST_DIR}/test.tar.zst" >/dev/null 2>&1; list_zst_rc=$?
    tar -xf "${TEST_DIR}/test.tar.gz" -C "${TEST_DIR}/out-gz" 2>/dev/null; ex_gz_rc=$?
    tar -xf "${TEST_DIR}/test.tar.xz" -C "${TEST_DIR}/out-xz" 2>/dev/null; ex_xz_rc=$?
    tar -xf "${TEST_DIR}/test.tar.zst" -C "${TEST_DIR}/out-zst" 2>/dev/null; ex_zst_rc=$?
    (cd "${TEST_DIR}/out-gz/pkgsrc" && find . -type f -exec md5sum {} + | awk '{print $1}' | sort) >"${TEST_DIR}/out-gz.md5"
    (cd "${TEST_DIR}/out-xz/pkgsrc" && find . -type f -exec md5sum {} + | awk '{print $1}' | sort) >"${TEST_DIR}/out-xz.md5"
    (cd "${TEST_DIR}/out-zst/pkgsrc" && find . -type f -exec md5sum {} + | awk '{print $1}' | sort) >"${TEST_DIR}/out-zst.md5"
    test "${targz_rc}" -eq 0 && test "${tarxz_rc}" -eq 0 && test "${tarzst_rc}" -eq 0 &&
        test "${list_gz_rc}" -eq 0 && test "${list_xz_rc}" -eq 0 && test "${list_zst_rc}" -eq 0 &&
        test "${ex_gz_rc}" -eq 0 && test "${ex_xz_rc}" -eq 0 && test "${ex_zst_rc}" -eq 0 &&
        diff -q "${TEST_DIR}/pkgsrc.md5" "${TEST_DIR}/out-gz.md5" >/dev/null &&
        diff -q "${TEST_DIR}/pkgsrc.md5" "${TEST_DIR}/out-xz.md5" >/dev/null &&
        diff -q "${TEST_DIR}/pkgsrc.md5" "${TEST_DIR}/out-zst.md5" >/dev/null
    CHECK_RESULT $? 0 0 "tar+compression pipeline failed: gz=${targz_rc}/${ex_gz_rc} xz=${tarxz_rc}/${ex_xz_rc} zst=${tarzst_rc}/${ex_zst_rc}"

    # Expected result 7: all test files and directories are removed.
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
