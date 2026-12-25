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
# @Desc      :   包级检查 grpc: 共享库 soname libaddress_sorting.so.58 libgpr.so.58 libgrpc++.so.1 libgrpc++_alts.so.1 libgrpc++_error_details.so.1 libgrpc++_reflection.so.1 libgrpc++_unsecure.so.1 libgrpc.so.58 libgrpc_authorization_provider.so.1 libgrpc_plugin_support.so.1 libgrpc_unsecure.so.58 libgrpcpp_channelz.so.1 libupb_base_lib.so.58 libupb_descriptor_lib.so.58 libupb_hash_lib.so.58 libupb_json_lib.so.58 libupb_lex_lib.so.58 libupb_mem_lib.so.58 libupb_message_lib.so.58 libupb_mini_descriptor_lib.so.58 libupb_mini_table_lib.so.58 libupb_reflection_lib.so.58 libupb_textformat_lib.so.58 libupb_wire_lib.so.58 libutf8_range_lib.so.58 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="grpc"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libaddress_sorting.so.58 libgpr.so.58 libgrpc++.so.1 libgrpc++_alts.so.1 libgrpc++_error_details.so.1 libgrpc++_reflection.so.1 libgrpc++_unsecure.so.1 libgrpc.so.58 libgrpc_authorization_provider.so.1 libgrpc_plugin_support.so.1 libgrpc_unsecure.so.58 libgrpcpp_channelz.so.1 libupb_base_lib.so.58 libupb_descriptor_lib.so.58 libupb_hash_lib.so.58 libupb_json_lib.so.58 libupb_lex_lib.so.58 libupb_mem_lib.so.58 libupb_message_lib.so.58 libupb_mini_descriptor_lib.so.58 libupb_mini_table_lib.so.58 libupb_reflection_lib.so.58 libupb_textformat_lib.so.58 libupb_wire_lib.so.58 libutf8_range_lib.so.58
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
