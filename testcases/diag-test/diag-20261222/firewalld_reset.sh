#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @License   :   Mulan PSL v2
# @Desc      :   Deterministic reset of permanent firewalld state written by
#                the state-writing cases. No backup/restore: set every knob
#                back to its default value, then reload.
# #############################################

# source: testcases/function-test-mugen/pkgs-test/firewalld/common/firewalld_reset.sh
# source-blob: 9eb469f7ac1fd30eca54c55cfb5c301a14933bb1
# sync: 该 blob 变化时本文件必须同步更新

function firewalld_reset() {
    local out
    local icmp_types
    local type

    if ! command -v firewall-cmd >/dev/null 2>&1; then
        LOG_INFO "firewalld_reset: firewall-cmd not found, skip reset."
        return 0
    fi

    out=$(sudo firewall-cmd --permanent --set-target=default 2>&1) ||
        LOG_WARN "firewalld_reset: sudo firewall-cmd --permanent --set-target=default rc=$?: ${out}"

    out=$(sudo firewall-cmd --remove-icmp-block-inversion 2>&1) ||
        LOG_WARN "firewalld_reset: sudo firewall-cmd --remove-icmp-block-inversion rc=$?: ${out}"

    if icmp_types=$(sudo firewall-cmd --get-icmptypes 2>&1); then
        for type in ${icmp_types}; do
            out=$(sudo firewall-cmd --permanent --remove-icmp-block="${type}" 2>&1) ||
                LOG_WARN "firewalld_reset: sudo firewall-cmd --permanent --remove-icmp-block=${type} rc=$?: ${out}"
        done
    else
        LOG_WARN "firewalld_reset: sudo firewall-cmd --get-icmptypes rc=$?: ${icmp_types}"
    fi

    out=$(sudo firewall-cmd --set-default-zone=public 2>&1) ||
        LOG_WARN "firewalld_reset: sudo firewall-cmd --set-default-zone=public rc=$?: ${out}"

    out=$(sudo firewall-cmd --reload 2>&1) ||
        LOG_WARN "firewalld_reset: sudo firewall-cmd --reload rc=$?: ${out}"

    LOG_INFO "firewalld_reset done"
    return 0
}
