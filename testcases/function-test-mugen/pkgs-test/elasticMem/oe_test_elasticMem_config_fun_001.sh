#!/usr/bin/bash

# Copyright (c) 2026. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   xu_yishen
# @Contact   :   xuyishen3@huawei.com
# @Date      :   2026/06/30
# @License   :   Mulan PSL v2
# @Desc      :   Verify default policy=paral service start
# #############################################

source "${OET_PATH}"/testcases/function-test-mugen/pkgs-test/elasticMem/common/em_common.sh

function pre_test() {
    LOG_INFO "Start environmental preparation."
    em_check_env || exit 255
    em_install_elasticmem || exit 255
    em_backup_config
    em_stop_service
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    # write a clean paral config (non-empty whitelist to ensure service init)
    em_write_paral_config "[test]" 1
    grep '^policy' "$CONFIG_PATH"
    CHECK_RESULT $? 0 0 "policy not set to paral"

    # start the service
    em_start_service "elasticMem service start failed"

    # check status
    systemctl status "$SERVICE_NAME" --no-pager -l | grep "active (running)"
    CHECK_RESULT $? 0 0 "service not active"

    # check logs (elasticMem prints "ParalTune activated" and "ElasticMem service started")
    em_assert_log_contains "ParalTune activated" "log missing ParalTune activated"
    em_assert_log_contains "ElasticMem service started" "log missing service started"

    # confirm the process exists
    pgrep -x elasticMem >/dev/null
    CHECK_RESULT $? 0 0 "elasticMem process not found"

    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    em_kill_bg
    em_stop_service
    em_restore_config
    em_remove_elasticmem
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
