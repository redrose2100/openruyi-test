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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: the build-time file digest algorithm is SHA-256 or stronger, for both binary and source payloads
# @TC        :   TC-SEC-SCW2-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_supply_chain_w2_13_filedigest"

# rpm 的算法编号：1=md5 2=sha1 8=sha256 9=sha512 10=sha3-256。
# 只接受 8/9/10；编号取不到或为弱算法都判红。
function digest_strength() {
    case "$1" in
        8 | 9 | 10) printf 'strong' ;;
        1 | 2 | 3 | 4 | 5 | 6 | 7) printf 'weak' ;;
        '') printf 'undefined' ;;
        *) printf 'unknown:%s' "$1" ;;
    esac
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bin_algo=$(timeout 30 rpm --eval '%{?_binary_filedigest_algorithm}' 2>/dev/null | tr -d '[:space:]')
    src_algo=$(timeout 30 rpm --eval '%{?_source_filedigest_algorithm}' 2>/dev/null | tr -d '[:space:]')
    bin_state=$(digest_strength "${bin_algo}")
    src_state=$(digest_strength "${src_algo}")
    LOG_INFO "binary_filedigest=${bin_algo:-<undefined>}(${bin_state}), source_filedigest=${src_algo:-<undefined>}(${src_state})"

    result=1
    if [ "${bin_state}" = "strong" ] && [ "${src_state}" = "strong" ]; then
        result=0
    fi
    printf 'object=file-digest-algorithm expected=binary+source-strong actual_binary=%s/%s actual_source=%s/%s\n' \
        "${bin_algo:-undefined}" "${bin_state}" "${src_algo:-undefined}" "${src_state}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 binary/source 文件摘要算法均为 SHA256+ (rpm 编号 8/9/10), 实测 binary='${bin_algo:-<undefined>}'(${bin_state}) source='${src_algo:-<undefined>}'(${src_state})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
