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
# @Desc      :   包级检查 rust: 共享库 soname libdarling_macro-7fe0ebe93cc4efae.so libderive_setters-dd141724c5183bfc.so libderive_where-a0d4e32a93529fc9.so libdisplaydoc-dc5c26479d25d86e.so libproc_macro_hack-0c9bf3d1a43d7572.so libref_cast_impl-ab6fd0c7650857d6.so librustc_driver-6c063db4b68fe145.so librustc_index_macros-dc2229f418bab175.so librustc_macros-e40626ad53e35646.so librustc_type_ir_macros-84757ce7b6123297.so libschemars_derive-ac751ae0ac9ccf78.so libserde_derive-438b618eed4d5fa5.so libthiserror_impl-f25d7bffc4ec5c8d.so libtracing_attributes-23ae453f65441130.so libunic_langid_macros_impl-0bf96f0f4048c067.so libyoke_derive-18b8322860381d41.so libzerofrom_derive-5a6e7ca75ba24e72.so libzerovec_derive-dfb3da5fac592021.so 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="rust"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libdarling_macro-7fe0ebe93cc4efae.so libderive_setters-dd141724c5183bfc.so libderive_where-a0d4e32a93529fc9.so libdisplaydoc-dc5c26479d25d86e.so libproc_macro_hack-0c9bf3d1a43d7572.so libref_cast_impl-ab6fd0c7650857d6.so librustc_driver-6c063db4b68fe145.so librustc_index_macros-dc2229f418bab175.so librustc_macros-e40626ad53e35646.so librustc_type_ir_macros-84757ce7b6123297.so libschemars_derive-ac751ae0ac9ccf78.so libserde_derive-438b618eed4d5fa5.so libthiserror_impl-f25d7bffc4ec5c8d.so libtracing_attributes-23ae453f65441130.so libunic_langid_macros_impl-0bf96f0f4048c067.so libyoke_derive-18b8322860381d41.so libzerofrom_derive-5a6e7ca75ba24e72.so libzerovec_derive-dfb3da5fac592021.so
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
