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
# @Desc      :   包级检查 kea: 共享库 soname libkea-asiodns.so.75 libkea-asiolink.so.106 libkea-cc.so.98 libkea-cfgrpt.so.3 libkea-config.so.98 libkea-cryptolink.so.77 libkea-d2srv.so.76 libkea-database.so.88 libkea-dhcp.so.130 libkea-dhcp_ddns.so.83 libkea-dhcpsrv.so.150 libkea-dns.so.85 libkea-eval.so.98 libkea-exceptions.so.55 libkea-hooks.so.140 libkea-http.so.100 libkea-log-interprocess.so.4 libkea-log.so.86 libkea-mysql.so.107 libkea-process.so.105 libkea-stats.so.64 libkea-tcp.so.46 libkea-util-io.so.12 libkea-util.so.119 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="kea"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libkea-asiodns.so.75 libkea-asiolink.so.106 libkea-cc.so.98 libkea-cfgrpt.so.3 libkea-config.so.98 libkea-cryptolink.so.77 libkea-d2srv.so.76 libkea-database.so.88 libkea-dhcp.so.130 libkea-dhcp_ddns.so.83 libkea-dhcpsrv.so.150 libkea-dns.so.85 libkea-eval.so.98 libkea-exceptions.so.55 libkea-hooks.so.140 libkea-http.so.100 libkea-log-interprocess.so.4 libkea-log.so.86 libkea-mysql.so.107 libkea-process.so.105 libkea-stats.so.64 libkea-tcp.so.46 libkea-util-io.so.12 libkea-util.so.119
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
