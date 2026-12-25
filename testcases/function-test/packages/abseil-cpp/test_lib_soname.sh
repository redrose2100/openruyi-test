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
# @Desc      :   包级检查 abseil-cpp: 共享库 soname libabsl_base.so.2608 libabsl_base_cpu_detect.so.2608 libabsl_city.so.2608 libabsl_civil_time.so.2608 libabsl_clock_interface.so.2608 libabsl_cord.so.2608 libabsl_cord_internal.so.2608 libabsl_cordz_functions.so.2608 libabsl_cordz_handle.so.2608 libabsl_cordz_info.so.2608 libabsl_cordz_sample_token.so.2608 libabsl_crc32c.so.2608 libabsl_crc_cord_state.so.2608 libabsl_crc_internal.so.2608 libabsl_debugging_internal.so.2608 libabsl_decode_rust_punycode.so.2608 libabsl_demangle_internal.so.2608 libabsl_demangle_rust.so.2608 libabsl_die_if_null.so.2608 libabsl_examine_stack.so.2608 libabsl_exponential_biased.so.2608 libabsl_failure_signal_handler.so.2608 libabsl_flags_commandlineflag.so.2608 libabsl_flags_commandlineflag_internal.so.2608 libabsl_flags_config.so.2608 libabsl_flags_internal.so.2608 libabsl_flags_marshalling.so.2608 libabsl_flags_parse.so.2608 libabsl_flags_private_handle_accessor.so.2608 libabsl_flags_program_name.so.2608 libabsl_flags_reflection.so.2608 libabsl_flags_usage.so.2608 libabsl_flags_usage_internal.so.2608 libabsl_generic_printer_internal.so.2608 libabsl_graphcycles_internal.so.2608 libabsl_hardening.so.2608 libabsl_hash.so.2608 libabsl_hashtable_profiler.so.2608 libabsl_hashtablez_sampler.so.2608 libabsl_int128.so.2608 libabsl_kernel_timeout_internal.so.2608 libabsl_leak_check.so.2608 libabsl_log_entry.so.2608 libabsl_log_flags.so.2608 libabsl_log_globals.so.2608 libabsl_log_initialize.so.2608 libabsl_log_internal_check_op.so.2608 libabsl_log_internal_conditions.so.2608 libabsl_log_internal_fnmatch.so.2608 libabsl_log_internal_format.so.2608 libabsl_log_internal_globals.so.2608 libabsl_log_internal_log_sink_set.so.2608 libabsl_log_internal_message.so.2608 libabsl_log_internal_nullguard.so.2608 libabsl_log_internal_proto.so.2608 libabsl_log_internal_structured_proto.so.2608 libabsl_log_severity.so.2608 libabsl_log_sink.so.2608 libabsl_malloc_internal.so.2608 libabsl_periodic_sampler.so.2608 libabsl_poison.so.2608 libabsl_profile_builder.so.2608 libabsl_random_distributions.so.2608 libabsl_random_internal_distribution_test_util.so.2608 libabsl_random_internal_entropy_pool.so.2608 libabsl_random_internal_platform.so.2608 libabsl_random_internal_randen.so.2608 libabsl_random_internal_randen_hwaes.so.2608 libabsl_random_internal_randen_hwaes_impl.so.2608 libabsl_random_internal_randen_slow.so.2608 libabsl_random_internal_seed_material.so.2608 libabsl_random_seed_gen_exception.so.2608 libabsl_random_seed_sequences.so.2608 libabsl_raw_hash_set.so.2608 libabsl_raw_logging_internal.so.2608 libabsl_scoped_set_env.so.2608 libabsl_source_location.so.2608 libabsl_spinlock_wait.so.2608 libabsl_stacktrace.so.2608 libabsl_status.so.2608 libabsl_status_builder.so.2608 libabsl_statusor.so.2608 libabsl_str_format_internal.so.2608 libabsl_strerror.so.2608 libabsl_strings.so.2608 libabsl_strings_internal.so.2608 libabsl_symbolize.so.2608 libabsl_synchronization.so.2608 libabsl_throw_delegate.so.2608 libabsl_time.so.2608 libabsl_time_zone.so.2608 libabsl_tracing_internal.so.2608 libabsl_utf8_for_code_point.so.2608 libabsl_vlog_config_internal.so.2608 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="abseil-cpp"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libabsl_base.so.2608 libabsl_base_cpu_detect.so.2608 libabsl_city.so.2608 libabsl_civil_time.so.2608 libabsl_clock_interface.so.2608 libabsl_cord.so.2608 libabsl_cord_internal.so.2608 libabsl_cordz_functions.so.2608 libabsl_cordz_handle.so.2608 libabsl_cordz_info.so.2608 libabsl_cordz_sample_token.so.2608 libabsl_crc32c.so.2608 libabsl_crc_cord_state.so.2608 libabsl_crc_internal.so.2608 libabsl_debugging_internal.so.2608 libabsl_decode_rust_punycode.so.2608 libabsl_demangle_internal.so.2608 libabsl_demangle_rust.so.2608 libabsl_die_if_null.so.2608 libabsl_examine_stack.so.2608 libabsl_exponential_biased.so.2608 libabsl_failure_signal_handler.so.2608 libabsl_flags_commandlineflag.so.2608 libabsl_flags_commandlineflag_internal.so.2608 libabsl_flags_config.so.2608 libabsl_flags_internal.so.2608 libabsl_flags_marshalling.so.2608 libabsl_flags_parse.so.2608 libabsl_flags_private_handle_accessor.so.2608 libabsl_flags_program_name.so.2608 libabsl_flags_reflection.so.2608 libabsl_flags_usage.so.2608 libabsl_flags_usage_internal.so.2608 libabsl_generic_printer_internal.so.2608 libabsl_graphcycles_internal.so.2608 libabsl_hardening.so.2608 libabsl_hash.so.2608 libabsl_hashtable_profiler.so.2608 libabsl_hashtablez_sampler.so.2608 libabsl_int128.so.2608 libabsl_kernel_timeout_internal.so.2608 libabsl_leak_check.so.2608 libabsl_log_entry.so.2608 libabsl_log_flags.so.2608 libabsl_log_globals.so.2608 libabsl_log_initialize.so.2608 libabsl_log_internal_check_op.so.2608 libabsl_log_internal_conditions.so.2608 libabsl_log_internal_fnmatch.so.2608 libabsl_log_internal_format.so.2608 libabsl_log_internal_globals.so.2608 libabsl_log_internal_log_sink_set.so.2608 libabsl_log_internal_message.so.2608 libabsl_log_internal_nullguard.so.2608 libabsl_log_internal_proto.so.2608 libabsl_log_internal_structured_proto.so.2608 libabsl_log_severity.so.2608 libabsl_log_sink.so.2608 libabsl_malloc_internal.so.2608 libabsl_periodic_sampler.so.2608 libabsl_poison.so.2608 libabsl_profile_builder.so.2608 libabsl_random_distributions.so.2608 libabsl_random_internal_distribution_test_util.so.2608 libabsl_random_internal_entropy_pool.so.2608 libabsl_random_internal_platform.so.2608 libabsl_random_internal_randen.so.2608 libabsl_random_internal_randen_hwaes.so.2608 libabsl_random_internal_randen_hwaes_impl.so.2608 libabsl_random_internal_randen_slow.so.2608 libabsl_random_internal_seed_material.so.2608 libabsl_random_seed_gen_exception.so.2608 libabsl_random_seed_sequences.so.2608 libabsl_raw_hash_set.so.2608 libabsl_raw_logging_internal.so.2608 libabsl_scoped_set_env.so.2608 libabsl_source_location.so.2608 libabsl_spinlock_wait.so.2608 libabsl_stacktrace.so.2608 libabsl_status.so.2608 libabsl_status_builder.so.2608 libabsl_statusor.so.2608 libabsl_str_format_internal.so.2608 libabsl_strerror.so.2608 libabsl_strings.so.2608 libabsl_strings_internal.so.2608 libabsl_symbolize.so.2608 libabsl_synchronization.so.2608 libabsl_throw_delegate.so.2608 libabsl_time.so.2608 libabsl_time_zone.so.2608 libabsl_tracing_internal.so.2608 libabsl_utf8_for_code_point.so.2608 libabsl_vlog_config_internal.so.2608
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
