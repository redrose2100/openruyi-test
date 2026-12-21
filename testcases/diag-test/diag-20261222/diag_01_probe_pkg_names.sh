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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Diag probe: rpm availability facts for 12 package names (no product assertions)
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=600

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local -a pkg_names=(
        net-tools ansible sendmail alsa-utils ldirectord pcs mysql
        ceph-immutable-object-cache cephfs-mirror g++ python3 clamd
    )
    local name rq rq_rc av rb rb_rc
    local probe_done=0

    for name in "${pkg_names[@]}"; do
        rq=$(rpm -q "${name}" 2>&1)
        rq_rc=$?
        # rpm_q 字段只放数字 rc；rpm 的 stdout（"package X is not installed"）一律丢弃。
        rq=${rq_rc}

        av=$(dnf list --available "${name}" 2>/dev/null | wc -l | tr -d ' ')

        rb=$(rpm -q --whatprovides "*/bin/${name}" 2>&1)
        rb_rc=$?
        # bin 字段同样只放数字 rc。
        rb=${rb_rc}

        LOG_INFO "PKGPROBE name=${name} rpm_q=${rq} avail=${av} bin=${rb}"
        probe_done=$((probe_done + 1))
    done

    LOG_INFO "PKGPROBE done n=${probe_done}"
    # 本用例只守"跑完 12 次"，不对任何包名做存在/不存在断言。
    test "${probe_done}" -eq 12
    CHECK_RESULT $? 0 0 "probe loop did not finish (${probe_done}/12)"

    LOG_INFO "Finish test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
