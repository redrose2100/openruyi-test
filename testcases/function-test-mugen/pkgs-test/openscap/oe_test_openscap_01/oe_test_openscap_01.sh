#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   guochenyang
#@Contact   	:   377012421@qq.com
#@Date      	:   2020-10-10 09:30:43
#@License   	:   Mulan PSL v2
#@Desc      	:   verification opencc‘s command
#####################################

source ${OET_PATH}/libs/locallibs/common_lib.sh

# oscap 自身没有任何超时。task 227 日志（2026-12-23 13:36:24 起）：`oscap oval eval
# ... ssg-firefox-oval.xml` 在 /usr/lib64/lp64d -> . 的自环软链上打了 50 条
# "Filesystem tree cycle detected at '/usr/lib64/lp64d/lp64d/...'"，之后 25 分钟零输出，
# 一直跑到 1815s 被框架 TERM（自环软链本身是镜像缺陷，按 S2 另记）。这里给整段 oscap
# 一个 900s 的墙钟预算：能跑完就照旧判定；预算耗尽则杀掉、判红并打印现场。
# 预算依据（task 227 / 2026-12-23 日志）：pre_test 的 dnf 缓存命中时 13:31:14→13:36:22
# 约 5 分钟，冷装更久；下面 oscap 段最坏花 OSCAP_BUDGET_S=900s。默认 30m 在冷装时可能
# 先把用例杀掉、拿不到「预算耗尽」这条判定，抬到 45m。本套 7 例，套内总预算远小于 6h。
EXECUTE_T="45m"

OSCAP_BUDGET_S=900
oscap_deadline=0

function oscap_bounded() {
    local remaining prefix rc
    remaining=$((oscap_deadline - $(date +%s)))
    prefix="oscap $*"
    if [ "${remaining}" -le 0 ]; then
        LOG_ERROR "oscap budget ${OSCAP_BUDGET_S}s exhausted, refusing to start: ${prefix}"
        return 124
    fi
    LOG_INFO "oscap budget remaining ${remaining}s: ${prefix}"
    timeout "${remaining}" oscap "$@"
    rc=$?
    if [ "${rc}" -eq 124 ]; then
        LOG_ERROR "oscap did not finish inside the ${OSCAP_BUDGET_S}s budget and was killed: ${prefix}"
    fi
    return "${rc}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openscap scap-security-guide"
    LOG_INFO "End to prepare the test environment."
}
function run_test() {
    LOG_INFO "Start to run test."
    oscap_deadline=$(( $(date +%s) + OSCAP_BUDGET_S ))
    LOG_INFO "diag: $(ls -l /usr/lib64 2>/dev/null | grep lp64d | head -2)"
    LOG_INFO "diag: readlink -f /usr/lib64/lp64d = $(readlink -f /usr/lib64/lp64d 2>&1)"
    LOG_INFO "diag: find /usr/lib64 -maxdepth 2 count = $(timeout 10 find /usr/lib64 -maxdepth 2 2>/dev/null | wc -l)"
    oscap_bounded -V | grep "Version"
    CHECK_RESULT $?
    oscap_bounded --help | grep "Usage:"
    CHECK_RESULT $?
    oscap_bounded --version | grep "Version"
    CHECK_RESULT $?
    oscap_bounded info /usr/share/xml/scap/ssg/content/ssg-firefox-ds.xml | grep -E "Imported:|Stream:|Generated:|Version:|Checklists:|Checks:|Dictionaries:"
    CHECK_RESULT $?
    oscap_bounded info /usr/share/xml/scap/ssg/content/ssg-firefox-xccdf.xml | grep -E "Imported:|Generated:|Referenced check files:"
    CHECK_RESULT $?
    cd /usr/share/xml/scap/ssg/content/
    oscap_bounded oval eval --directives directives.xml --without-syschar --results oval-results.xml ssg-firefox-oval.xml
    CHECK_RESULT $?
    oscap_bounded oval eval --directives directives.xml --without-syschar --datastream-id ds.xml --oval-id oval.xml --results oval-results.xml ssg-firefox-oval.xml
    CHECK_RESULT $?
    oscap_bounded xccdf generate guide ssg-firefox-xccdf.xml >guide.html
    CHECK_RESULT $?
    test -f guide.html
    CHECK_RESULT $?
    oscap_bounded xccdf generate guide --profile standard ssg-ol7-xccdf.xml >guide1.html
    CHECK_RESULT $?
    test -f guide1.html
    CHECK_RESULT $?
    oscap_bounded xccdf eval --profile standard --results xccdf-results.xml ssg-ol7-xccdf.xml
    CHECK_RESULT $?
    oscap_bounded ds sds-split ssg-rhel7-ds.xml extracted/
    CHECK_RESULT $?
    test -d extracted
    CHECK_RESULT $?
    oscap_bounded ds sds-validate ssg-rhel7-ds.xml
    CHECK_RESULT $?
    oscap_bounded cpe validate ssg-rhel7-cpe-oval.xml
    CHECK_RESULT $?
    oscap_bounded xccdf eval --results results.xml --profile xccdf_org.ssgproject.content_profile_pci-dss ssg-rhel7-ds.xml | grep -E "Title|Rule|Ident|Result"
    CHECK_RESULT $?
    oscap_bounded xccdf generate report --output report.html results.xml
    CHECK_RESULT $?
    test -f report.html
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}
main "$@"
