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
# @Desc      :   包级检查 xmlrpc-c: 共享库 soname libxmlrpc++.so.9 libxmlrpc.so.3 libxmlrpc_abyss++.so.9 libxmlrpc_abyss.so.3 libxmlrpc_client++.so.9 libxmlrpc_client.so.3 libxmlrpc_cpp.so.9 libxmlrpc_openssl.so.1 libxmlrpc_packetsocket.so.9 libxmlrpc_server++.so.9 libxmlrpc_server.so.3 libxmlrpc_server_abyss++.so.9 libxmlrpc_server_abyss.so.3 libxmlrpc_server_cgi++.so.9 libxmlrpc_server_cgi.so.3 libxmlrpc_server_pstream++.so.9 libxmlrpc_util++.so.9 libxmlrpc_util.so.4 libxmlrpc_xmlparse.so.3 libxmlrpc_xmltok.so.3 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="xmlrpc-c"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libxmlrpc++.so.9 libxmlrpc.so.3 libxmlrpc_abyss++.so.9 libxmlrpc_abyss.so.3 libxmlrpc_client++.so.9 libxmlrpc_client.so.3 libxmlrpc_cpp.so.9 libxmlrpc_openssl.so.1 libxmlrpc_packetsocket.so.9 libxmlrpc_server++.so.9 libxmlrpc_server.so.3 libxmlrpc_server_abyss++.so.9 libxmlrpc_server_abyss.so.3 libxmlrpc_server_cgi++.so.9 libxmlrpc_server_cgi.so.3 libxmlrpc_server_pstream++.so.9 libxmlrpc_util++.so.9 libxmlrpc_util.so.4 libxmlrpc_xmlparse.so.3 libxmlrpc_xmltok.so.3
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
