#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liujuan
# @Contact   :   lchutian@163.com
# @Date      :   2020/10/14
# @License   :   Mulan PSL v2
# @Desc      :   verify the uasge of ctest command
# ############################################
#shellcheck disable=SC1091
source "../common/common_cmake.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    deploy_env
    SOURCE_DIR="${OET_PATH}/testcases/function-test-mugen/pkgs-test/cmake/oe_test_ctest"
    BUILD_DIR="${OET_PATH}/testcases/function-test-mugen/pkgs-test/cmake/oe_test_ctest/build"
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    ctest --help | grep -E "Usage|ctest \[options\]"
    CHECK_RESULT $? 0 0 "ctest --help | grep -E \"Usage|ctest \[options\]\" failed: rc=$?"
    ctest --version | grep "ctest version"
    CHECK_RESULT $? 0 0 "ctest --version | grep \"ctest version\" failed: rc=$?"
    cmake ..
    CHECK_RESULT $? 0 0 "cmake .. failed: rc=$?"
    test -d CMakeFiles
    CHECK_RESULT $? 0 0 "expected CMakeFiles to exist: $(ls -ld CMakeFiles 2>&1 | head -1)"
    test -f cmake_install.cmake -a -f CMakeCache.txt -a -f Makefile -a -f CTestTestfile.cmake
    CHECK_RESULT $? 0 0 "test -f cmake_install.cmake -a -f CMakeCache.txt -a -f Makefile -a -f CTestTestfile.cmake failed: rc=$?"
    make | grep "Built target my_test"
    CHECK_RESULT $? 0 0 "make | grep \"Built target my_test\" failed: rc=$?"
    test -f my_test
    CHECK_RESULT $? 0 0 "expected my_test to exist: $(ls -ld my_test 2>&1 | head -1)"
    ctest -C "Debug" | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest -C \"Debug\" | grep \"100% tests passed\" failed: rc=$?"
    test -d Testing
    CHECK_RESULT $? 0 0 "expected Testing to exist: $(ls -ld Testing 2>&1 | head -1)"
    ctest --verbose | grep -E "UpdateCTestConfiguration|Test command:|100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --verbose | grep -E \"UpdateCTestConfiguration|Test command:|100% tests passed\" failed: rc=$?"
    ctest --extra-verbose | grep -E "UpdateCTestConfiguration|Test command:|100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --extra-verbose | grep -E \"UpdateCTestConfiguration|Test command:|100% tests passed\" failed: rc=$?"
    ctest --debug | grep -E "Constructing a list of tests|Done constructing a list of tests|Updating test list for fixtures|Added 0 tests to meet fixture requirements|100% tests passed|Total Test time (real)"
    CHECK_RESULT $? 0 0 "ctest --debug | grep -E \"Constructing a list of tests|Done constructing a list of tests|Updating test list for fixtures|Added 0 tests to meet fixture requirements|100% tests passed|Total Test time (real)\" failed: rc=$?"
    ctest --output-on-failure | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --output-on-failure | grep \"100% tests passed\" failed: rc=$?"
    ctest -F | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest -F | grep \"100% tests passed\" failed: rc=$?"
    ctest -j 1 | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest -j 1 | grep \"100% tests passed\" failed: rc=$?"
    ctest -Q | grep "100% tests passed"
    CHECK_RESULT $? 1 0 "ctest -Q | grep \"100% tests passed\" should exit non-zero, expected rc=1, actual rc=$?"
    ctest -O result
    CHECK_RESULT $? 0 0 "ctest -O result failed: rc=$?"
    grep -E "\[HANDLER_OUTPUT\]|100% tests passed" result
    CHECK_RESULT $? 0 0 "grep -E \"\[HANDLER_OUTPUT\]|100% tests passed\" result failed: rc=$?"
    ctest -N | grep "Total Tests: 2"
    CHECK_RESULT $? 0 0 "ctest -N | grep \"Total Tests: 2\" failed: rc=$?"
    ctest -N -E test_1_plus_3 | grep -E "Test #1: test_run2|Total Tests: 1"
    CHECK_RESULT $? 0 0 "ctest -N -E test_1_plus_3 | grep -E \"Test #1: test_run2|Total Tests: 1\" failed: rc=$?"
    ctest -R test_run2 | grep "1/1 Test #1: test_run2"
    CHECK_RESULT $? 0 0 "ctest -R test_run2 | grep \"1/1 Test #1: test_run2\" failed: rc=$?"
    ctest --build-and-test "$SOURCE_DIR" "$BUILD_DIR" --build-generator "Unix Makefiles" --test-command ctest | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-and-test \"\$SOURCE_DIR\" \"\$BUILD_DIR\" --build-generator \"Unix Makefiles\" --test-command ctest | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-target "$BUILD_DIR" | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-target \"\$BUILD_DIR\" | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-nocmake | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-nocmake | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-run-dir . | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-run-dir . | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-two-config | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-two-config | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-exe-dir . | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-exe-dir . | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-generator "Unix Makefiles" | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-generator \"Unix Makefiles\" | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-generator-toolset "Visual Studio" | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-generator-toolset \"Visual Studio\" | grep \"100% tests passed\" failed: rc=$?"
    ctest --build-project my_test | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --build-project my_test | grep \"100% tests passed\" failed: rc=$?"
    ctest --print-labels | grep "Labels"
    CHECK_RESULT $? 0 0 "ctest --print-labels | grep \"Labels\" failed: rc=$?"
    ctest --timeout 0.0001 | grep -E "0% tests passed|1 - test_run2 \(Timeout\)|2 - test_1_plus_3 \(Timeout\)"
    CHECK_RESULT $? 0 0 "ctest --timeout 0.0001 | grep -E \"0% tests passed|1 - test_run2 \(Timeout\)|2 - test_1_plus_3 \(Timeout\)\" failed: rc=$?"
    ctest --stop-time 0.001 | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --stop-time 0.001 | grep \"100% tests passed\" failed: rc=$?"
    ctest --http1.0 | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --http1.0 | grep \"100% tests passed\" failed: rc=$?"
    ctest --no-compress-output | grep "100% tests passed"
    CHECK_RESULT $? 0 0 "ctest --no-compress-output | grep \"100% tests passed\" failed: rc=$?"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    clear_env "$@"
    LOG_INFO "Finish restoring the test environment."
}

main "$@"
