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
# @Desc      :   包级检查 samba-libs: 共享库 soname libdcerpc-binding.so.0 libdcerpc-samr.so.0 libdcerpc-server-core.so.0 libdcerpc-server.so.0 libdcerpc.so.0 libndr-krb5pac.so.0 libndr-nbt.so.0 libndr-standard.so.0 libndr.so.6 libnetapi.so.1 libsamba-credentials.so.1 libsamba-errors.so.1 libsamba-hostconfig.so.0 libsamba-passdb.so.0 libsamba-policy.so.0 libsamba-util.so.0 libsamdb.so.0 libsmbclient.so.0 libsmbconf.so.0 libsmbldap.so.2 libtevent-util.so.0 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="samba-libs"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libdcerpc-binding.so.0 libdcerpc-samr.so.0 libdcerpc-server-core.so.0 libdcerpc-server.so.0 libdcerpc.so.0 libndr-krb5pac.so.0 libndr-nbt.so.0 libndr-standard.so.0 libndr.so.6 libnetapi.so.1 libsamba-credentials.so.1 libsamba-errors.so.1 libsamba-hostconfig.so.0 libsamba-passdb.so.0 libsamba-policy.so.0 libsamba-util.so.0 libsamdb.so.0 libsmbclient.so.0 libsmbconf.so.0 libsmbldap.so.2 libtevent-util.so.0
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
