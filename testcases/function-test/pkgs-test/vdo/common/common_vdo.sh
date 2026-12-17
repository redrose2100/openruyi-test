#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author        :   zhujinlong
#@Contact       :   zhujinlong@163.com
#@Date          :   2025-6-26
#@License       :   Mulan PSL v2
#@Desc          :   Public class
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function deploy_env() {
    DNF_INSTALL "vdo"
    if lsmod | grep kvdo; then
        dd if=/dev/zero of=vdo_test_device bs=1M count=10240
        losetup /dev/loop0 vdo_test_device
        vdo create -n my_vdo_volume --device /dev/loop0
    else
        kvdo_modinfo_out=$(modinfo kvdo 2>&1)
        kvdo_modinfo_rc=$?
        LOG_INFO "kvdo probe: modinfo kvdo rc=$kvdo_modinfo_rc"
        LOG_INFO "kvdo probe: modinfo kvdo first 3 lines: $(printf '%s\n' "$kvdo_modinfo_out" | head -n 3 | tr '\n' '|')"
        kvdo_find_out=$(find "/lib/modules/$(uname -r)" -name 'kvdo*' 2>/dev/null)
        LOG_INFO "kvdo probe: find /lib/modules/$(uname -r) -name kvdo* output: ${kvdo_find_out:-no kvdo module file}"
        kvdo_lsmod_out=$(lsmod | grep kvdo)
        kvdo_lsmod_rc=$?
        LOG_INFO "kvdo probe: lsmod | grep kvdo rc=$kvdo_lsmod_rc output: ${kvdo_lsmod_out:-no match}"
        LOG_INFO "kvdo probe: kernel $(uname -r)"
        kvdo_config_out=$(grep -E 'CONFIG_BLK_DEV_VDO|CONFIG_DM_VDO' "/boot/config-$(uname -r)" 2>/dev/null || zcat /proc/config.gz 2>/dev/null | grep -E 'CONFIG_BLK_DEV_VDO|CONFIG_DM_VDO')
        kvdo_config_rc=$?
        if [ -n "$kvdo_config_out" ]; then
            LOG_INFO "kvdo probe: kernel config CONFIG_BLK_DEV_VDO|CONFIG_DM_VDO rc=$kvdo_config_rc output: $kvdo_config_out"
        elif [ ! -r "/boot/config-$(uname -r)" ] && [ ! -r /proc/config.gz ]; then
            LOG_INFO "kvdo probe: kernel config CONFIG_BLK_DEV_VDO|CONFIG_DM_VDO rc=$kvdo_config_rc output: no kernel config available"
        else
            LOG_INFO "kvdo probe: kernel config CONFIG_BLK_DEV_VDO|CONFIG_DM_VDO rc=$kvdo_config_rc output: no matching CONFIG"
        fi
        LOG_WARN "Kernel module kvdo not found"
        exit 255
    fi
}

function clear_env() {
    vdo remove -n my_vdo_volume
    losetup -d /dev/loop0
    rm vdo_test_device -f
    DNF_REMOVE "$@"
}
