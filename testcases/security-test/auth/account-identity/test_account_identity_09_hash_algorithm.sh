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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: no /etc/shadow hash uses MD5 or an unknown scheme
# @TC        :   TC-SEC-AI-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_09_hash_algorithm"

# 判据：只认以下几种第二字段形态，其余全部判红（含 $1$ MD5、$2$ bcrypt、$3$ MD4、
# 以及任何没有算法前缀的裸哈希）：
#   $y$  / $gy$  yescrypt（openRuyi 26.11 默认 ENCRYPT_METHOD=YESCRYPT 的产物）
#   $6$  SHA512、$5$ SHA256
#   ! / *  锁定标记（以 ! 或 * 开头，等价于没有可用口令）
# 未知前缀一律按"算法不明"判红：算法不可辨就无法评估强度，也不能当加固达标。
function bad_hash_accounts() {
    local shadow_file=$1
    timeout 20 awk -F: '
        $2 == "" { next }
        $2 ~ /^!/ || $2 ~ /^\*/ { next }
        {
            if ($2 ~ /^\$(y|gy)\$/ || $2 ~ /^\$6\$/ || $2 ~ /^\$5\$/) { next }
            algorithm = "unknown"
            if ($2 ~ /^\$1\$/) { algorithm = "md5" }
            else if ($2 ~ /^\$2[aby]?\$/) { algorithm = "bcrypt" }
            else if ($2 ~ /^\$3\$/) { algorithm = "md4" }
            else if ($2 ~ /^\$/) {
                algorithm = substr($2, 2, index(substr($2, 2), "$") - 1)
                if (algorithm == "") { algorithm = "unknown" }
            }
            printf "%s %s %s\n", $1, algorithm, substr($2, 1, 7)
        }
    ' "${shadow_file}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 /etc/shadow (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -r /etc/shadow ]; then
        LOG_ERROR "前置校验失败: /etc/shadow 不可读 (期望 -r /etc/shadow 成立, 实测不可读)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bad_hash_accounts /etc/shadow >"${TEST_DIR}/bad.list"
    parser_rc=$?
    if [ "${parser_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 解析 /etc/shadow 失败 (期望 awk rc=0, 实测 rc=${parser_rc})"
        exit 1
    fi
    bad_count=$(timeout 10 wc -l <"${TEST_DIR}/bad.list")
    # 正对照：确认 shadow 里至少存在一条可识别的哈希（否则解析口径塌缩会让违规数恒为 0）。
    good_count=$(timeout 20 awk -F: '$2 ~ /^\$(y|gy|6|5)\$/' /etc/shadow | timeout 10 wc -l)
    LOG_INFO "可识别哈希账号 ${good_count} 个, 异常算法账号 ${bad_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    verdict=0
    [ "${bad_count}" -eq 0 ] || verdict=1
    [ "${good_count}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/shadow 哈希算法 expected 全部为 yescrypt(\$y\$/\$gy\$)/SHA512(\$6\$)/SHA256(\$5\$)/锁定标记 actual 异常 ${bad_count} 个(可识别 ${good_count} 个): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
