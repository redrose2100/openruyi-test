#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   wenjun
# @Contact   :   1009065695@qq.com
# @Date      :   2021-10-25
# @License   :   Mulan PSL v2
# @Desc      :   Enable periodic block discard
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function get_disk() {
    disks=$(TEST_DISK "$@")
    read -r -a disk_list <<< "$(echo "$disks" | tr ' ' '\n' | grep -v '^nbd' | tr '\n' ' ')"
    disk_name1=${disk_list[0]}
    disk_name2=${disk_list[1]}
    echo -e 'n\np\n1\n\n\nw' | fdisk /dev/"${disk_name1}"
    echo -e 'n\np\n1\n\n\nw' | fdisk /dev/"${disk_name2}"
    disk1=${disk_name1}1
    disk2=${disk_name2}1
    DNF_INSTALL ntfs-3g
    mkntfs --fast /dev/"${disk1}"
    mkntfs --fast /dev/"${disk2}"
}

function check_file_and_umount_disk() {
    disk=$1
    dir=$2
    file=$3
    ntfs-3g /dev/"${disk}" "${dir}"
    test -f "${dir}"/"${file}"
    CHECK_RESULT $? 0 0 "Check file failed."
    rm -rf "${dir:?}/${file:?}"
    umount "${dir}"
}

function clear_env() {
    expect <<EOF
    spawn mkfs.ext4 /dev/${disk1}
    send "y\n"
    expect eof
EOF
    rm -rf /mnt/windows
    echo -e "d\n\nw\n" | fdisk /dev/"${disk_name1}"
    echo -e "d\n\nw\n" | fdisk /dev/"${disk_name2}"
    DNF_REMOVE "$@"
}

# Assert an ntfsclone operation: rc=0, the original progress marker present,
# the produced image non-empty (when one is produced) and ntfsclone --info able
# to read the result. Prints the captured output tail on failure.
# Usage: ntfsclone_assert <label> <marker> <image|""> <info-target> <command...>
function ntfsclone_assert() {
    local label=$1 marker=$2 image=$3 info_target=$4
    local dump rc grc info_rc
    shift 4
    dump=$(mktemp)
    "$@" >"${dump}" 2>&1; rc=$?
    CHECK_RESULT "${rc}" 0 0 "${label}: ntfsclone exited non-zero"
    grep -q "${marker}" "${dump}"; grc=$?
    if [ "${rc}" -ne 0 ] || [ "${grc}" -ne 0 ]; then
        tail -c 20000 "${dump}"
    fi
    CHECK_RESULT "${grc}" 0 0 "${label}: output did not contain ${marker}"
    if [ -n "${image}" ]; then
        test -s "${image}"
        CHECK_RESULT $? 0 0 "${label}: image ${image} is missing or empty"
    fi
    ntfsclone --info "${info_target}" >"${dump}.info" 2>&1
    info_rc=$?
    if [ "${info_rc}" -ne 0 ]; then
        tail -c 20000 "${dump}.info"
    fi
    CHECK_RESULT "${info_rc}" 0 0 "${label}: ntfsclone --info cannot read ${info_target}"
    rm -f "${dump}" "${dump}.info"
}
