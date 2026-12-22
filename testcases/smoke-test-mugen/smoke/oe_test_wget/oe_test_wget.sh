#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2022/06/09
# @License   :   Mulan PSL v2
# @Desc      :   Test the basic functions of wget
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    DNF_INSTALL "wget python3 diffutils"
    mkdir -p /tmp/www
    dd if=/dev/urandom of=/tmp/www/testfile.bin bs=1M count=4 2>/dev/null
    (cd /tmp/www && python3 -m http.server 18080 >/tmp/wget_http.log 2>&1 &)
    SLEEP_WAIT 2
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    wget http://127.0.0.1:18080/testfile.bin
    CHECK_RESULT $? 0 0 "Failed to execute wget"
    [ "$(stat -c%s testfile.bin)" = "4194304" ]
    CHECK_RESULT $? 0 0 "Failed to download"
    wget -O test.tar.gz http://127.0.0.1:18080/testfile.bin
    CHECK_RESULT $? 0 0 "Failed to execute wget -O"
    cmp -s test.tar.gz testfile.bin
    CHECK_RESULT $? 0 0 "Failed to find test.tar.gz"
    rm -rf testfile.bin test.tar.gz wget-log* ratefile.bin
    LOG_INFO "Start to run test3."
    rm -f ratefile.bin
    t0=$(date +%s%N)
    timeout 30 wget --limit-rate=1M http://127.0.0.1:18080/testfile.bin -O ratefile.bin
    wget_rc=$?
    t1=$(date +%s%N)
    CHECK_RESULT ${wget_rc} 0 0 "wget --limit-rate failed to complete the download"
    elapsed_ms=$(( (t1 - t0) / 1000000 ))
    LOG_INFO "download took ${elapsed_ms} ms for 4 MiB at --limit-rate=1M"
    # 4 MiB / 1 MiB/s ≈ 4000 ms；限速未生效时会远小于该值。
    # 阈值取 3000 ms（比理论值再留 25% 余量），且要求真的下完（rc=0）。
    [ ${elapsed_ms} -ge 3000 ]
    CHECK_RESULT $? 0 0 "download finished in ${elapsed_ms} ms: --limit-rate seems ineffective"
    rm -rf testfile.bin wget-log*
    # --limit-rate keeps the transfer alive long enough to be interrupted,
    # the same reason the previous version used a dvd.iso instead of a small file.
    wget --limit-rate=1M http://127.0.0.1:18080/testfile.bin &
    CHECK_RESULT $? 0 0 "Failed to execute wget on backgroud"
    SLEEP_WAIT 2
    # openRuyi riscv64 无 pgrep：/proc 遍历按进程名取 wget PID（等价 pgrep wget）
    proc_kill_pids $(for p in /proc/[0-9]*; do [ -r "$p/comm" ] || continue; [ "$(cat "$p/comm")" = "wget" ] && echo "${p#/proc/}"; done)
    CHECK_RESULT $? 0 0 "Failed to kill wget"
    wget -c --limit-rate=1M http://127.0.0.1:18080/testfile.bin &
    CHECK_RESULT $? 0 0 "Failed to execute wget -c"
    SLEEP_WAIT 2
    # openRuyi riscv64 无 pgrep：/proc 遍历按进程名取 wget PID（等价 pgrep wget）
    proc_kill_pids $(for p in /proc/[0-9]*; do [ -r "$p/comm" ] || continue; [ "$(cat "$p/comm")" = "wget" ] && echo "${p#/proc/}"; done)
    CHECK_RESULT $? 0 0 "Failed to kill -9 wget"
    find ./ -name "testfile.bin" | wc -l | grep 1
    CHECK_RESULT $? 0 0 "Failed to continue execute wget"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    for p in /proc/[0-9]*; do
        [ -r "${p}/cmdline" ] || continue
        tr '\0' ' ' < "${p}/cmdline" | grep -q "http.server 18080" && kill -9 "${p#/proc/}" 2>/dev/null
    done
    rm -rf /tmp/www /tmp/wget_http.log testfile.bin test.tar.gz ratefile.bin wget-log*
    export LANG=${OLD_LANG}
    LOG_INFO "End to restore the test environment."
}

main "$@"
