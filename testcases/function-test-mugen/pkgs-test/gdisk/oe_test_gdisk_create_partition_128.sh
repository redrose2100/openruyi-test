#!/usr/bin/bash

# Copyright (c) 2023. xFusion Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.
# #############################################
# @Author    :   liyongqiang
# @Contact   :   liyongqiang@xfusion.com
# @Date      :   2023/11/20
# @License   :   Mulan PSL v2
# @Desc      :   gdisk test for create partition with max value 128
# #############################################
# shellcheck disable=SC2120,SC2119,SC2320,SC2154

source "${OET_PATH}"/libs/locallibs/common_lib.sh
source "${OET_PATH}"/testcases/function-test-mugen/pkgs-test/gdisk/common_lib.sh

function pre_test() {
    # 包名是 gptfdisk（gptfdisk.spec:53 %{_sbindir}/gdisk），仓库里没有 gdisk 包
    DNF_INSTALL "gptfdisk parted"
    rpm -q gptfdisk
    CHECK_RESULT $? 0 0 "gptfdisk is not installed, gdisk(8) is missing"
    get_unused_disk
    [ -z "$unused_disk" ] && echo "no unused disk" && exit 1
}

function run_test() {
    create_partition 128 10M
    partprobe
    SLEEP_WAIT 10
    num=$(lsblk | grep -c "${unused_disk#/dev/}")
    CHECK_RESULT "$num" 129
    for i in $(seq 1 128); do
        echo y | mkfs.ext4 "${unused_disk}$i"
        CHECK_RESULT $?
        mkdir "mount_tmp_$i"
        mount "${unused_disk}$i" "mount_tmp_$i"
        CHECK_RESULT $?
        touch "mount_tmp_$i/testfile"
        CHECK_RESULT $?
        echo 123 >"mount_tmp_$i/testfile"
        test -f "mount_tmp_$i/testfile" && grep -q 123 "mount_tmp_$i/testfile"
        CHECK_RESULT $?
        CHECK_RESULT "$(cat "mount_tmp_$i/testfile")" 123
        rm -rf "mount_tmp_$i/testfile"
        CHECK_RESULT $?
    done
    for i in $(seq 1 128); do
        umount -l "mount_tmp_$i"
        CHECK_RESULT $?
        delete_partition "$i"
    done
}

function post_test() {
    rm -rf mount_tmp*
    partprobe
    DNF_REMOVE "$@"
}

main "$@"
