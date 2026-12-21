#!/usr/bin/bash

# Copyright (c) 2022 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   zhaozhenyang
# @Contact   :   zhaozhenyang@uniontech.com
# @Date      :   2024-04-08
# @License   :   Mulan PSL v2
# @Desc      :   test bzip2
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 用例用 cmp 比对解压结果，cmp 来自 diffutils（不装则 rc=127 被记成 bzip2 -t 失败）
    DNF_INSTALL "bzip2 diffutils"
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    # 清理上次运行残留，避免 bzip2 报 "Output file ... already exists"
    rm -f /tmp/testfile /tmp/testfile.bz2 /tmp/bzip2_03.out /tmp/bzip2_03.dec /tmp/bzip2_03.ref
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    # Report 174: this case filled the log with the bzip2 help/version text.
    # Every bzip2 invocation below now writes its stdout/stderr to
    # /tmp/bzip2_03.out; the log keeps byte counts plus a 200 byte head of the
    # version text, and the assertions read the verified stream instead.
    bz_out=/tmp/bzip2_03.out
    cd /tmp  || exit
    touch testfile
    CHECK_RESULT $? 0 0 "compress fail"
    cp testfile /tmp/bzip2_03.ref
    bzip2 -9 --small testfile >"${bz_out}" 2>&1
    test -e /tmp/testfile.bz2
    CHECK_RESULT $? 0 0 "bzip2 --small compress command execution failure"
    # -t is backed by the actual bytes: decompress the stream into a file and
    # compare it with the copy taken before compression.
    bzip2 -t testfile.bz2 >"${bz_out}" 2>&1 && bzip2 -dc testfile.bz2 >/tmp/bzip2_03.dec 2>>"${bz_out}" && cmp -s /tmp/bzip2_03.dec /tmp/bzip2_03.ref
    CHECK_RESULT $? 0 0 "bzip2 -t command execution failure"
    LOG_INFO "bzip2 -t: compressed bytes=$(stat -c%s /tmp/testfile.bz2) decompressed bytes=$(stat -c%s /tmp/bzip2_03.dec) reference bytes=$(stat -c%s /tmp/bzip2_03.ref) text bytes=$(stat -c%s "${bz_out}") head=$(head -c 200 "${bz_out}" | tr '\n' ' ')"
    bzip2 --version >"${bz_out}" 2>&1
    grep -q "bzip2" "${bz_out}" && test -s /tmp/testfile.bz2
    CHECK_RESULT $? 0 0 "bzip2 --version command execution failur"
    LOG_INFO "bzip2 --version text output: bytes=$(stat -c%s "${bz_out}") head=$(head -c 200 "${bz_out}" | tr '\n' ' ')"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    export LANG=${OLD_LANG}
    rm -f /tmp/testfile /tmp/testfile.bz2 "${bz_out}" /tmp/bzip2_03.out /tmp/bzip2_03.dec /tmp/bzip2_03.ref
    DNF_REMOVE "$@"
    LOG_INFO "End to clean the test environment."
}

main "$@"
