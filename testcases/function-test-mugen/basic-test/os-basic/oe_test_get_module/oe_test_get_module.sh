#!/usr/bin/bash
# Copyright (c) 2023 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   Elvis-surfing
# @Contact   :   liuhuiqian@uniontech.com
# @Date      :   2023-12-18
# @License   :   Mulan PSL v2
# @Desc      :   获取模块信息-get_module
# ############################################
source "$OET_PATH/libs/locallibs/common_lib.sh"

function run_test() {
    LOG_INFO "Start to run test."
    if [[ "${NODE1_FRAME}" == "aarch64" ]]; then
        modinfo kvm | grep sig
        CHECK_RESULT $? 0 1 "modinfo function error"
        if [ "$(rpm -qa kmod | awk -F- '{print $2}')" -ge "30" ]; then
            modinfo drm | grep sig
            CHECK_RESULT $? 0 0 "modinfo function error"
        else
            modinfo drm | grep sig
            CHECK_RESULT $? 0 1 "modinfo function error"
        fi
    elif [[ "${NODE1_FRAME}" == "riscv64" ]]; then
        modinfo kvm | grep file
        CHECK_RESULT $? 0 0 "modinfo function error"
        modinfo drm | grep file
        CHECK_RESULT $? 0 0 "modinfo function error"
    else
        modinfo kvm | grep sig
        CHECK_RESULT $? 0 0 "modinfo function error"
        modinfo drm | grep sig
        CHECK_RESULT $? 0 0 "modinfo function error"
    fi
    modinfo kvm | grep parm
    CHECK_RESULT $? 0 0 "modinfo function error"
    modinfo drm | grep parm
    CHECK_RESULT $? 0 0 "modinfo function error"
    modinfo nfnetlink >/dev/null 2>&1; nfnetlink_modinfo_rc=$?
    # grep -w 要的是词边界：modules.builtin 里是路径形态 kernel/net/netlink/nfnetlink.ko，-w 能命中 .ko 前那个边界，又不会误命中 nfnetlink_acct.ko（_ 是词字符）
    nfnetlink_builtin_out=$(grep -w nfnetlink "/lib/modules/$(uname -r)/modules.builtin" 2>/dev/null); nfnetlink_builtin_rc=$?
    if [ "$nfnetlink_modinfo_rc" -eq 0 ] || [ "$nfnetlink_builtin_rc" -eq 0 ]; then nfnetlink_avail=yes; else nfnetlink_avail=no; fi
    [ "$nfnetlink_avail" = yes ]
    CHECK_RESULT $? 0 0 "nfnetlink neither loadable (modinfo rc=$nfnetlink_modinfo_rc) nor builtin (modules.builtin rc=$nfnetlink_builtin_rc)"
    nfnetlink_sysdir=no; [ -d /sys/module/nfnetlink ] && nfnetlink_sysdir=yes
    nfnetlink_loaded=no; grep -qw nfnetlink /proc/modules && nfnetlink_loaded=yes
    nfnetlink_config_out=$(grep -E '^CONFIG_NFNETLINK' "/boot/config-$(uname -r)" 2>/dev/null || zcat /proc/config.gz 2>/dev/null | grep -E '^CONFIG_NFNETLINK')
    nfnetlink_config_off=$(grep -E '^# CONFIG_NFNETLINK is not set' "/boot/config-$(uname -r)" 2>/dev/null || zcat /proc/config.gz 2>/dev/null | grep -E '^# CONFIG_NFNETLINK is not set')
    LOG_INFO "nfnetlink probe: ls -d /sys/module/nfnetlink rc=$([ -d /sys/module/nfnetlink ] && echo 0 || echo 1)"
    LOG_INFO "nfnetlink probe: grep -w nfnetlink /proc/modules output=[$(grep -w nfnetlink /proc/modules 2>/dev/null)]"
    LOG_INFO "nfnetlink probe: ls -l /boot/config-$(uname -r) -> $(ls -l "/boot/config-$(uname -r)" 2>&1)"
    nfnetlink_builtin_check_out=$(grep -w nfnetlink "/lib/modules/$(uname -r)/modules.builtin" 2>&1); nfnetlink_builtin_check_rc=$?
    LOG_INFO "nfnetlink probe: modules.builtin -> $nfnetlink_builtin_check_out; builtin_rc=$nfnetlink_builtin_check_rc"
    LOG_INFO "nfnetlink probe: kernel config explicit-off=[$nfnetlink_config_off]"
    if [ "$nfnetlink_sysdir" = yes ] && [ "$nfnetlink_loaded" = no ]; then
        nfnetlink_class=A_builtin
    elif [ "$nfnetlink_sysdir" = yes ] && [ "$nfnetlink_loaded" = yes ]; then
        nfnetlink_class=B_module_loaded
    elif [ "$nfnetlink_sysdir" = no ] && [ "$nfnetlink_loaded" = no ] && printf '%s\n' "$nfnetlink_config_out" | grep -q '=m'; then
        nfnetlink_class=C_packaging_gap
    elif [ "$nfnetlink_sysdir" = no ] && [ "$nfnetlink_loaded" = no ] && printf '%s\n' "$nfnetlink_config_out" | grep -q '=y'; then
        nfnetlink_class=E_unclassified
    elif [ "$nfnetlink_sysdir" = no ] && [ "$nfnetlink_loaded" = no ] && [ -n "$nfnetlink_config_off" ]; then
        nfnetlink_class=D1_config_n
    elif [ "$nfnetlink_sysdir" = no ] && [ "$nfnetlink_loaded" = no ] && [ -z "$nfnetlink_config_out" ] && [ -z "$nfnetlink_config_off" ]; then
        nfnetlink_class=D2_no_config
    else
        nfnetlink_class=E_unclassified
    fi
    LOG_INFO "nfnetlink probe: sysdir=$nfnetlink_sysdir loaded=$nfnetlink_loaded modinfo_rc=$nfnetlink_modinfo_rc config=[$nfnetlink_config_out] state=$nfnetlink_class"
    modinfo nfnetlink | head -3
    LOG_INFO "End to run test."
}

main "$@"
