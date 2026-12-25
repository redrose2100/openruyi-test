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
# @License   :   Mulan PSL v2
# @Desc      :   包级检查 boost: 共享库 soname libboost_atomic.so libboost_atomic.so.1 libboost_charconv.so libboost_charconv.so.1 libboost_chrono.so libboost_chrono.so.1 libboost_cobalt.so libboost_cobalt.so.1 libboost_cobalt_io.so libboost_cobalt_io.so.1 libboost_container.so libboost_container.so.1 libboost_context.so libboost_context.so.1 libboost_contract.so libboost_contract.so.1 libboost_coroutine.so libboost_coroutine.so.1 libboost_date_time.so libboost_date_time.so.1 libboost_fiber.so libboost_fiber.so.1 libboost_filesystem.so libboost_filesystem.so.1 libboost_graph.so libboost_graph.so.1 libboost_iostreams.so libboost_iostreams.so.1 libboost_json.so libboost_json.so.1 libboost_locale.so libboost_locale.so.1 libboost_log.so libboost_log.so.1 libboost_log_setup.so libboost_log_setup.so.1 libboost_math_c99.so libboost_math_c99.so.1 libboost_math_c99f.so libboost_math_c99f.so.1 libboost_math_c99l.so libboost_math_c99l.so.1 libboost_math_tr1.so libboost_math_tr1.so.1 libboost_math_tr1f.so libboost_math_tr1f.so.1 libboost_math_tr1l.so libboost_math_tr1l.so.1 libboost_nowide.so libboost_nowide.so.1 libboost_prg_exec_monitor.so libboost_prg_exec_monitor.so.1 libboost_process.so libboost_process.so.1 libboost_program_options.so libboost_program_options.so.1 libboost_python315.so libboost_python315.so.1 libboost_random.so libboost_random.so.1 libboost_regex.so libboost_regex.so.1 libboost_serialization.so libboost_serialization.so.1 libboost_stacktrace_addr2line.so libboost_stacktrace_addr2line.so.1 libboost_stacktrace_basic.so libboost_stacktrace_basic.so.1 libboost_stacktrace_noop.so libboost_stacktrace_noop.so.1 libboost_thread.so libboost_thread.so.1 libboost_timer.so libboost_timer.so.1 libboost_type_erasure.so libboost_type_erasure.so.1 libboost_unit_test_framework.so libboost_unit_test_framework.so.1 libboost_url.so libboost_url.so.1 libboost_wave.so libboost_wave.so.1 libboost_wserialization.so libboost_wserialization.so.1 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="boost"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libboost_atomic.so libboost_atomic.so.1 libboost_charconv.so libboost_charconv.so.1 libboost_chrono.so libboost_chrono.so.1 libboost_cobalt.so libboost_cobalt.so.1 libboost_cobalt_io.so libboost_cobalt_io.so.1 libboost_container.so libboost_container.so.1 libboost_context.so libboost_context.so.1 libboost_contract.so libboost_contract.so.1 libboost_coroutine.so libboost_coroutine.so.1 libboost_date_time.so libboost_date_time.so.1 libboost_fiber.so libboost_fiber.so.1 libboost_filesystem.so libboost_filesystem.so.1 libboost_graph.so libboost_graph.so.1 libboost_iostreams.so libboost_iostreams.so.1 libboost_json.so libboost_json.so.1 libboost_locale.so libboost_locale.so.1 libboost_log.so libboost_log.so.1 libboost_log_setup.so libboost_log_setup.so.1 libboost_math_c99.so libboost_math_c99.so.1 libboost_math_c99f.so libboost_math_c99f.so.1 libboost_math_c99l.so libboost_math_c99l.so.1 libboost_math_tr1.so libboost_math_tr1.so.1 libboost_math_tr1f.so libboost_math_tr1f.so.1 libboost_math_tr1l.so libboost_math_tr1l.so.1 libboost_nowide.so libboost_nowide.so.1 libboost_prg_exec_monitor.so libboost_prg_exec_monitor.so.1 libboost_process.so libboost_process.so.1 libboost_program_options.so libboost_program_options.so.1 libboost_python315.so libboost_python315.so.1 libboost_random.so libboost_random.so.1 libboost_regex.so libboost_regex.so.1 libboost_serialization.so libboost_serialization.so.1 libboost_stacktrace_addr2line.so libboost_stacktrace_addr2line.so.1 libboost_stacktrace_basic.so libboost_stacktrace_basic.so.1 libboost_stacktrace_noop.so libboost_stacktrace_noop.so.1 libboost_thread.so libboost_thread.so.1 libboost_timer.so libboost_timer.so.1 libboost_type_erasure.so libboost_type_erasure.so.1 libboost_unit_test_framework.so libboost_unit_test_framework.so.1 libboost_url.so libboost_url.so.1 libboost_wave.so libboost_wave.so.1 libboost_wserialization.so libboost_wserialization.so.1
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
