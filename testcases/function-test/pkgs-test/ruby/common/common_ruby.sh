#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# ############################################
# @Author    :   liujuan
# @Contact   :   lchutian@163.com
# @Date      :   2020/11/18
# @License   :   Mulan PSL v2
# @Desc      :   public class integration
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function delete_files() {
    rm -rf $(ls | grep -vE ".sh|.rb|.erb|rakefile|.gemspec")
}

# Assert an rdoc invocation: rc=0, the expected output line present, and the
# generated tree really produced the expected artefact.
# mode: file (exists and non-empty) | absent (must not exist) |
#       dirnonempty (directory has entries)
# Usage: rdoc_assert <label> <marker-regex> <mode> <path> <rdoc args...>
function rdoc_assert() {
    local label=$1 marker=$2 mode=$3 path=$4
    local dump rc grc
    shift 4
    dump=$(mktemp)
    rdoc "$@" >"${dump}" 2>&1; rc=$?
    CHECK_RESULT "${rc}" 0 0 "${label}: rdoc exited non-zero"
    grep -qE "${marker}" "${dump}"; grc=$?
    if [ "${rc}" -ne 0 ] || [ "${grc}" -ne 0 ]; then
        tail -c 20000 "${dump}"
    fi
    CHECK_RESULT "${grc}" 0 0 "${label}: expected output line '${marker}' missing"
    case "${mode}" in
        file) test -s "${path}" ;;
        absent) test ! -e "${path}" ;;
        dirnonempty) test -n "$(ls -A "${path}" 2>/dev/null)" ;;
        *)
            LOG_ERROR "${label}: invalid post-check mode ${mode}"
            false
            ;;
    esac
    CHECK_RESULT $? 0 0 "${label}: generated output ${path} not as expected (${mode})"
    rm -f "${dump}"
}
