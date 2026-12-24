#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test dnf-automatic.service restart
# #############################################
# shellcheck disable=SC1091
source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    if rpm -ql cyrus-sasl; then
        flag=true
        DNF_REMOVE 1 "cyrus-sasl"
    fi
    # dnf-automatic 不是包名：它由 dnf5 交付（dnf5.spec:156 %{_bindir}/dnf-automatic、
    # :157 %{_unitdir}/dnf-automatic.service）。按不存在的包名安装会静默装不上，
    # 后续 systemctl start dnf-automatic.service 才报错，看不出是包名问题。
    # dnf5-automatic.service 的启动依赖 dnf5 的 plugins 子包（dnf5-plugins），
    # 只装 dnf5 时 start 直接 "control process exited with error code"。
    DNF_INSTALL "dnf5 dnf5-plugins"
    rpm -q dnf5
    CHECK_RESULT $? 0 0 "dnf5 is not installed, dnf-automatic.service is missing"
    service=dnf-automatic.service
    log_time=$(date '+%Y-%m-%d %T')
    status='inactive (dead)'
    systemctl start "${service}"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    LOG_INFO "Diagnostics: rpm -qf $(systemctl show -p FragmentPath --value dnf-automatic.service 2>/dev/null): $(rpm -qf "$(systemctl show -p FragmentPath --value dnf-automatic.service 2>/dev/null)" 2>&1)"
    LOG_INFO "Diagnostics: rpm -q dnf5-plugins: $(rpm -q dnf5-plugins 2>&1)"
    LOG_INFO "Diagnostics: ls -l $(systemctl show -p FragmentPath --value dnf-automatic.service 2>/dev/null): $(ls -l "$(systemctl show -p FragmentPath --value dnf-automatic.service 2>/dev/null)" 2>&1)"
    systemctl status "${service}" | grep "Active" | grep -v "${status}"
    CHECK_RESULT $? 0 1 "There is an error for the status of ${service}"
    test_enabled "${service}"
    journalctl --since "${log_time}" -u "${service}" | grep -i "fail\|error" | grep -v -i "DEBUG\|INFO\|WARNING" | grep -v "libgpg-error" | grep -v "_sasl_plugin_load failed on sasl_canonuser_init"
    CHECK_RESULT $? 0 1 "There is an error message for the log of ${service}"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    if [ "${flag}" = "true" ]; then
        DNF_INSTALL "cyrus-sasl"
    fi
    LOG_INFO "End to restore the test environment."
}

main "$@"
