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
# @Date      :   2024-04-02
# @License   :   Mulan PSL v2
# @Desc      :   test bzip2
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL bzip2
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    # 清理上次运行残留，避免 bzip2 报 "Output file ... already exists"
    rm -f /tmp/testfile /tmp/testfile.bz2 /tmp/bzip2_02.out /tmp/bzip2_02.dec /tmp/bzip2_02.ref
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start testing..."
    # Report 174: the log tail of this case was a raw bzip2 stream fragment
    # ("BZh9rE8P...") instead of text. Every bzip2 invocation below now writes
    # its stdout/stderr to /tmp/bzip2_02.out, so no bzip2 byte can reach the log;
    # the log only keeps byte counts and a 200 byte head of that text output.
    bz_out=/tmp/bzip2_02.out
    cd /tmp  || exit
    touch testfile
    CHECK_RESULT $? 0 0 "compress fail"
    bzip2 --compress testfile >"${bz_out}" 2>&1
    test -e /tmp/testfile.bz2
    CHECK_RESULT $? 0 0 "bzip2 --compress command execution failure"
    # bzip2 -L 不带文件参数时会先去读 stdin：task 227 日志里它 23:14 起就停在这一行
    # （进程树只剩 `bzip2 -L`），近 30 分钟直到 23:43:56 被框架 TERM。stdin 接 /dev/null 并限时 30s，
    # 真卡住就由 timeout 杀掉，CHECK_RESULT 判红，不再吃光用例预算。
    bz_rc=0
    timeout 30 bzip2 -L </dev/null >"${bz_out}" 2>&1 && test -s "${bz_out}" || bz_rc=$?
    [ "${bz_rc}" -eq 124 ] && LOG_ERROR "bzip2 -L blocked on stdin and was killed after 30s"
    CHECK_RESULT "${bz_rc}" 0 0 "bzip2 -L command execution failure"
    LOG_INFO "bzip2 -L text output: bytes=$(stat -c%s "${bz_out}") head=$(head -c 200 "${bz_out}" | tr '\n' ' ')"
    bzip2 -d testfile.bz2 >>"${bz_out}" 2>&1 && cp testfile /tmp/bzip2_02.ref
    # The stream is verified against the bytes it was built from: decompress
    # testfile.bz2 into a file and compare it with the pre-compression copy.
    bzip2 -s testfile >>"${bz_out}" 2>&1 && bzip2 -dc testfile.bz2 >/tmp/bzip2_02.dec 2>>"${bz_out}" && cmp -s /tmp/bzip2_02.dec /tmp/bzip2_02.ref
    CHECK_RESULT $? 0 0 "bzip2 -s command execution failur"
    LOG_INFO "compressed file: bytes=$(stat -c%s /tmp/testfile.bz2) decompressed bytes=$(stat -c%s /tmp/bzip2_02.dec) reference bytes=$(stat -c%s /tmp/bzip2_02.ref)"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    export LANG=${OLD_LANG}
    rm -f /tmp/testfile /tmp/testfile.bz2 "${bz_out}" /tmp/bzip2_02.out /tmp/bzip2_02.dec /tmp/bzip2_02.ref
    DNF_REMOVE "$@"
    LOG_INFO "End to clean the test environment."
}

main "$@"
