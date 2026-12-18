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
    DNF_INSTALL bzip2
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
    # Report 173: this case hit the runner's `exec cmd timeout[1800s]`
    # (exit_status_code: 124). `bzip2 --version` prints the license to stderr
    # and then keeps its default action going: with no file operands it
    # compresses stdin to stdout, and the runner pty never sends EOF.
    # stdin is /dev/null now, and stdout/stderr go to files, so the log keeps
    # only byte counts and a short readable head of the license text.
    out_file="${TMPDIR:-/tmp}/bzip2_03-out.bin"
    stream_file="${TMPDIR:-/tmp}/bzip2_03-stream.bin"
    cd /tmp  || exit
    touch testfile
    CHECK_RESULT $? 0 0 "compress fail"
    cp testfile /tmp/bzip2_03.ref
    bzip2 -9 --small testfile >"${out_file}" 2>&1
    test -e /tmp/testfile.bz2
    CHECK_RESULT $? 0 0 "bzip2 --small compress command execution failure"
    # -t is backed by the actual bytes: decompress the stream into a file and
    # compare it with the copy taken before compression.
    bzip2 -t testfile.bz2 >"${out_file}" 2>&1 && bzip2 -dc testfile.bz2 >/tmp/bzip2_03.dec 2>>"${out_file}" && cmp -s /tmp/bzip2_03.dec /tmp/bzip2_03.ref
    CHECK_RESULT $? 0 0 "bzip2 -t command execution failure"
    LOG_INFO "bzip2 -t: compressed bytes=$(stat -c%s /tmp/testfile.bz2) decompressed bytes=$(stat -c%s /tmp/bzip2_03.dec) reference bytes=$(stat -c%s /tmp/bzip2_03.ref) text bytes=$(stat -c%s "${out_file}") head=$(head -c 2000 "${out_file}" | tr '\n' ' ')"
    bzip2 --version </dev/null >"${stream_file}" 2>"${out_file}"
    grep -q "bzip2" "${out_file}" && test -s /tmp/testfile.bz2
    CHECK_RESULT $? 0 0 "bzip2 --version command execution failur"
    out_bytes=$(stat -c%s "${out_file}")
    LOG_INFO "bzip2 --version license bytes: ${out_bytes}, stream bytes: $(stat -c%s "${stream_file}"), head=$(head -c 2000 "${out_file}" | tr '\n' ' ')"
    [ "${out_bytes}" -gt 2000 ] && LOG_INFO "[truncated: original ${out_bytes} bytes]"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    export LANG=${OLD_LANG}
    rm -f /tmp/testfile /tmp/testfile.bz2 "${out_file}" "${stream_file}" /tmp/bzip2_03.dec /tmp/bzip2_03.ref
    DNF_REMOVE "$@"
    LOG_INFO "End to clean the test environment."
}

main "$@"
