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
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Diagnostic probe: a case that cannot finish inside its inner
#                deadline, so the framework timeout path (TERM -> post_test ->
#                cleanup) becomes observable in a real platform run. Carries no
#                product assertion; this suite exists only on a verify/ branch
#                and must never be merged into mugen/os/openruyi.
# @TC        :   TC-VERIFY-GRACE-PROBE
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 内层预算 30s：框架在此基础上加 15s 宽限，内层 deadline = 45s
# （该预算语义是 ssh exec 窗口，宽限只加在超时判定上）。
# 取 30 而不是 5：该预算覆盖整个用例进程（含 pre_test 的 LOG 初始化），
# 5s 预算余量近乎为零，一旦 pre_test 慢 6s 就在 pre_test 阶段到点，
# sleep 根本到不了，判据全测不到。30s 保证 sleep 一定跑起来。
EXECUTE_T=30

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "[grace-probe] probe started at $(date '+%F %T')"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[grace-probe] inner deadline is budget(30)+grace(15)=45s; sleeping 90s"
    LOG_INFO "[grace-probe] sleep_began=$(date '+%F %T')"
    sleep 90
    LOG_INFO "[grace-probe] sleep_ended=$(date '+%F %T') (reaching this line means the deadline did NOT fire)"
    LOG_INFO "Run finished."
}

function post_test() {
    # CLEANUP_MARK_ 只证明 post_test 跑过了（存在性）。**它后面的数字不是用例退出码**：
    # TERM 路径下 handle_signal 先打 `[case-timing] end … exit=143 reason=signal`、
    # 再调 post_test，进到这里时 $? 已经是那几条语句的 0。
    # 退出码以 `[case-timing] end` 那行（exit=/reason=）为准，本行数字不参与任何判定；
    # 报告里只写 "marker present"，不比数字。
    # 一行写完仍然必要：拆成 local x / x=$? 两行时，第二行取到的是 local 的返回值 0，
    # 连"当时的 $?" 都不是了。
    local case_rc=$?
    LOG_INFO "[grace-probe] CLEANUP_MARK_present (rc_var=${case_rc} is NOT the case exit code)"
    LOG_INFO "[grace-probe] post_test entered at $(date '+%F %T') rc_var=${case_rc}"
    LOG_INFO "[grace-probe] post_test done at $(date '+%F %T')"
}

main "$@"
