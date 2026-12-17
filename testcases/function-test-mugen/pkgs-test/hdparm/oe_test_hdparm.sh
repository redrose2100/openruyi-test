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
# @Author    :   dengailing
# @Contact   :   dengailing@uniontech.com
# @Date      :   2023-02-16
# @License   :   Mulan PSL v2
# @Desc      :   test hdparm
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    DNF_INSTALL "hdparm"
    lsblk >>lsblk.txt
    dev=$(sed -n "2, 1p" lsblk.txt | awk '{print $1}')
    if [[ "${dev}" =~ ^(vd|nbd|mtd) ]]; then
        LOG_INFO "hdparm does not support virtio/nbd/mtdblock devices."
        exit 255
    fi
    hdparm -I /dev/"$dev" || exit 1
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    hdparm -h | grep -i "Usage"
    CHECK_RESULT $? 0 0 "hdparm -h fail"
    hdparm -a /dev/"$dev" | grep -i /dev/"$dev"
    CHECK_RESULT $? 0 0 "hdparm -a system fail"
    if ! hdparm -I /dev/sda | grep "DMA: not supported";then
        hdparm -c /dev/"$dev" | grep -i "IO_support"
        CHECK_RESULT $? 0 0 "hdparm -c system fail"
    fi
    hdparm -m /dev/"$dev" | grep -i "multcount"
    CHECK_RESULT $? 0 0 "hdparm -m system fail"
    hdparm -V /dev/"$dev" | grep -i "hdparm"
    CHECK_RESULT $? 0 0 "hdparm -V system fail"
    hdparm -r /dev/"$dev" | grep -i "readonly"
    CHECK_RESULT $? 0 0 "hdparm -r system fail"
    hdparm -I /dev/"$dev" | grep -i "Capabilities"
    CHECK_RESULT $? 0 0 "hdparm -I system fail"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf lsblk.txt
    DNF_REMOVE "$@"
    export LANG=${OLD_LANG}
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
