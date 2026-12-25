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
# @Desc      :   包级检查 rust-bin: 共享库 soname libdarling_macro-e4b1780c4c3a2007.so libderive_setters-82cb4b3e0442c453.so libderive_where-e703e42179f1265b.so libdisplaydoc-204d447f1925d409.so libproc_macro_hack-ba094bec4d090de5.so libref_cast_impl-ffbe2e509b487723.so librustc_driver-87894f7a8d848951.so librustc_index_macros-cfbe03726d48fb72.so librustc_macros-9601c3722205c1e6.so librustc_type_ir_macros-97e1e5171ba00d0a.so libschemars_derive-254832209b05f94a.so libserde_derive-46822b3f52272720.so libthiserror_impl-0c65fdd143f35245.so libtracing_attributes-f9702c399cfa0170.so libunic_langid_macros_impl-053b7c93fc021bc9.so libyoke_derive-ca32f214a6c30919.so libzerofrom_derive-6bfda80aafad6c34.so libzerovec_derive-6b10b105931f2a80.so 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="rust-bin"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libdarling_macro-e4b1780c4c3a2007.so libderive_setters-82cb4b3e0442c453.so libderive_where-e703e42179f1265b.so libdisplaydoc-204d447f1925d409.so libproc_macro_hack-ba094bec4d090de5.so libref_cast_impl-ffbe2e509b487723.so librustc_driver-87894f7a8d848951.so librustc_index_macros-cfbe03726d48fb72.so librustc_macros-9601c3722205c1e6.so librustc_type_ir_macros-97e1e5171ba00d0a.so libschemars_derive-254832209b05f94a.so libserde_derive-46822b3f52272720.so libthiserror_impl-0c65fdd143f35245.so libtracing_attributes-f9702c399cfa0170.so libunic_langid_macros_impl-053b7c93fc021bc9.so libyoke_derive-ca32f214a6c30919.so libzerofrom_derive-6bfda80aafad6c34.so libzerovec_derive-6b10b105931f2a80.so
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
