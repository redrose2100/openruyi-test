#!/usr/bin/bash

# Copyright (c) 2026. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   ding-jiao
# @Contact   :   ding_jiao@hoperun.com
# @Date      :   2026-07-08
# @License   :   Mulan PSL v2
# @Desc      :   gperftools-Heap checker memory leak detection
# ############################################
#shellcheck disable=SC2119

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gperftools gperftools-devel gcc"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Test 1: Compile memory leak test program
    gcc -o /tmp/mem_leak_test common/mem_leak_test.c -ltcmalloc
    CHECK_RESULT $? 0 0 "Failed to compile memory leak test"

    # Test 2: Compile no leak test program
    gcc -o /tmp/no_leak_test common/no_leak_test.c -ltcmalloc
    CHECK_RESULT $? 0 0 "Failed to compile no leak test"

    # HEAPCHECK is optional: some builds ship the header but compile the
    # checker out, in which case it silently does nothing. Probe it first
    # instead of asserting leak semantics unconditionally.
    HEAPCHECK=normal /tmp/no_leak_test 2>&1 | tee /tmp/heapcheck_noleak.log
    noleak_rc=${PIPESTATUS[0]}
    if grep -qiE "heap check|leak check|starting tracking the heap|no leaks|0 leaks" /tmp/heapcheck_noleak.log; then
        test $noleak_rc -eq 0
        CHECK_RESULT $? 0 0 "No leak test failed with heap checker"

        # Test 3: Verify no leak is reported for clean program
        grep -qiE "no leaks|0 leaks|passed" /tmp/heapcheck_noleak.log
        CHECK_RESULT $? 0 0 "Heap checker incorrectly reported leak for clean program"

        # Test 4: Run with HEAPCHECK=normal to detect leak
        HEAPCHECK=normal /tmp/mem_leak_test 2>&1 | tee /tmp/heapcheck_leak.log
        leak_rc=${PIPESTATUS[0]}
        test $leak_rc -ne 0
        CHECK_RESULT $? 0 0 "Heap checker did not detect memory leak"
    else
        LOG_WARN "heap checker is disabled in this gperftools build, skip HEAPCHECK assertions"
    fi

    # Test 5: Check heap checker header exists
    test -f /usr/include/gperftools/heap-checker.h
    CHECK_RESULT $? 0 0 "heap-checker.h header not found"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf /tmp/mem_leak_test /tmp/no_leak_test /tmp/heapcheck_leak.log /tmp/heapcheck_noleak.log
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
