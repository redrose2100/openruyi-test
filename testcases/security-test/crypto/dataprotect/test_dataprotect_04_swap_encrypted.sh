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
# @Desc      :   Security test: every active swap device is backed by an /etc/crypttab entry (encrypted swap)
# @TC        :   TC-SEC-DP-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_dataprotect_04_swap_encrypted"

# 判据（运行期 + 配置两边对照）：
#   A `/proc/swaps` 里每个活动 swap 设备（第 1 列）必须在 `/etc/crypttab` 里有对应条目：
#     条目名或设备路径与该设备同名（含 /dev/mapper/<name> 形态）；
#   B `/proc/swaps` 为空（无 swap）视为通过，并打印取值。
# "有 swap 但 crypttab 无条目" = 换页到明文磁盘，休眠镜像与暂存的密钥都会落盘（判红）。
# 只看运行期：未启用的 crypttab 条目不算，未在 crypttab 里的活动 swap 才是问题。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 10 cat /proc/swaps >"${TEST_DIR}/swaps.txt" 2>"${TEST_DIR}/swaps.err"
    swaps_rc=$?
    swap_devices=$(timeout 10 awk 'NR > 1 && $1 != "" { print $1 }' "${TEST_DIR}/swaps.txt")
    swap_count=$(printf '%s\n' "${swap_devices}" | grep -c . )
    LOG_INFO "/proc/swaps rc=${swaps_rc} 活动 swap 数量=${swap_count}; 明细: $(tr '\n' '|' <"${TEST_DIR}/swaps.txt" | head -c 400)"

    crypttab="/etc/crypttab"
    crypttab_state=$([ -r "${crypttab}" ] && echo readable || echo missing)
    LOG_INFO "${crypttab}: ${crypttab_state}; 内容: $(timeout 10 tr '\n' '|' <"${crypttab}" 2>/dev/null | head -c 600)"

    if [ "${swaps_rc}" -ne 0 ]; then
        LOG_ERROR "取值失败: 读 /proc/swaps 返回 ${swaps_rc} (期望 0); stderr: $(tr '\n' '|' <"${TEST_DIR}/swaps.err" | head -c 300)"
    fi

    unencrypted=""
    while IFS= read -r dev; do
        [ -n "${dev}" ] || continue
        base=$(basename "${dev}")
        if [ "${crypttab_state}" != "readable" ]; then
            unencrypted="${unencrypted} ${dev}(no-crypttab)"
            continue
        fi
        # crypttab 第 1 列是映射名，第 2 列是底层设备；两者任一与该 swap 设备同名即视为已加密。
        if timeout 10 awk -v dev="${dev}" -v base="${base}" '
            /^[[:space:]]*#/ { next }
            NF < 1 { next }
            {
                name = $1
                src = $2
                if (dev == src || dev == ("/dev/mapper/" name) || base == name || base == src) { found = 1 }
            }
            END { exit !found }' "${crypttab}"; then
            LOG_INFO "swap ${dev} 已由 crypttab 条目覆盖"
        else
            unencrypted="${unencrypted} ${dev}"
        fi
    done <<<"${swap_devices}"

    if [ -n "${unencrypted}" ]; then
        LOG_ERROR "存在未加密的 swap: ${unencrypted} (期望每个活动 swap 都在 ${crypttab} 里有条目); /proc/swaps 明细: $(tr '\n' '|' <"${TEST_DIR}/swaps.txt" | head -c 400); crypttab 状态=${crypttab_state}"
    fi

    [ "${swaps_rc}" -eq 0 ] && [ -z "${unencrypted}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=活动 swap 的加密覆盖 expected 每个 swap 设备都有 crypttab 条目 (无 swap 也算通过) actual swap 数量=${swap_count} 未覆盖='${unencrypted:-<none>}' crypttab=${crypttab_state}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
