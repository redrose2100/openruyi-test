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
# @Desc      :   Security test: pam_rootok.so only appears in the root-only services listed in the baseline
# @TC        :   TC-SEC-AP-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_pam_09_pam_rootok_baseline"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_FILE="${SCRIPT_DIR}/baseline/rootok.txt"

# 命中口径：PAM 栈文件里"非注释行"出现 pam_rootok.so，就算该服务信任 root 免密。
# 基线是"按设计允许 root 免密的 root 专属服务"白名单（su/runuser/sudo/chfn/chsh），
# 断言指向：实际命中 ⊆ 基线（新增服务才红；机器上少几项不红）。这与 SUID/caps
# 基线的口径一致：把发行版收紧的部分报成红会把"更安全"说成"回退"。
function rootok_hits() {
    local pam_dir=$1
    local f
    for f in "${pam_dir}"/*; do
        [ -f "${f}" ] || continue
        if timeout 20 awk '/^[[:space:]]*#/ { next } /pam_rootok\.so/ { found = 1 } END { exit !found }' "${f}"; then
            printf '%s\n' "$(basename -- "${f}")"
        fi
    done
}

function load_baseline() {
    local baseline=$1 out=$2
    timeout 20 awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        { print $1 }
    ' "${baseline}" | LC_ALL=C sort -u >"${out}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 /etc/pam.d (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -d /etc/pam.d ]; then
        LOG_ERROR "前置校验失败: /etc/pam.d 不存在 (期望 pam 提供, 实测缺失)"
        exit 1
    fi
    if [ ! -f "${BASELINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: 缺少基线文件 ${BASELINE_FILE} (期望随用例入库, 实测不存在; 基线缺失时不放行, fail-closed)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    load_baseline "${BASELINE_FILE}" "${TEST_DIR}/allowed.list"
    allowed_count=$(timeout 10 wc -l <"${TEST_DIR}/allowed.list")
    declared=$(timeout 10 grep -oE 'entries=[0-9]+' "${BASELINE_FILE}" | timeout 10 tail -n 1 | timeout 10 sed 's/entries=//')
    if [ -z "${declared}" ]; then
        LOG_ERROR "前置校验失败: 基线 ${BASELINE_FILE} 缺少 entries= 采数元信息 (期望首行含 entries=N, 实测首行: $(timeout 10 head -n 1 "${BASELINE_FILE}"))"
        exit 1
    fi
    if [ "${declared}" -ne "${allowed_count}" ]; then
        LOG_ERROR "前置校验失败: 基线条目数与 entries= 不一致 (期望 ${declared}, 实测 ${allowed_count}), 基线被截断时断言会漏掉真实新增, fail-closed"
        exit 1
    fi

    rootok_hits /etc/pam.d >"${TEST_DIR}/actual.list"
    LC_ALL=C timeout 20 sort -u "${TEST_DIR}/actual.list" -o "${TEST_DIR}/actual.list"
    LC_ALL=C timeout 20 comm -23 "${TEST_DIR}/actual.list" "${TEST_DIR}/allowed.list" >"${TEST_DIR}/new.list"
    new_count=$(timeout 10 wc -l <"${TEST_DIR}/new.list")
    LOG_INFO "pam_rootok 命中 $(timeout 10 wc -l <"${TEST_DIR}/actual.list") 个服务: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/actual.list")"
    LOG_INFO "基线允许 ${allowed_count} 个, 基线外 ${new_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/new.list")"

    test "${new_count}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/pam.d 里 pam_rootok.so 的服务集合 expected 全部在基线 ${BASELINE_FILE} 内 actual 基线外 ${new_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/new.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

# 采数入口（只打印、不断言），用于刷新 baseline/rootok.txt：
#   bash test_auth_pam_09_pam_rootok_baseline.sh --collect
function collect_baseline() {
    if [ ! -d /etc/pam.d ]; then
        printf '/etc/pam.d 不存在, 无法采数\n' >&2
        return 1
    fi
    local tmp hits image
    tmp=$(mktemp -d)
    rootok_hits /etc/pam.d | LC_ALL=C sort -u >"${tmp}/actual.list"
    hits=$(wc -l <"${tmp}/actual.list")
    image=$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-unknown}")
    printf '# image="%s" date=%s command="grep -l pam_rootok.so /etc/pam.d/*" entries=%s\n' \
        "${image}" "$(date -Iseconds)" "${hits}"
    cat "${tmp}/actual.list"
    rm -rf "${tmp}"
}

# 离线自证：不碰真机，用 fixture 的 pam.d 目录证明"基线外命中必须判红、收紧不判红"。
# mugen 以 `bash <本文件>` 无参数调用，不会进入这个分支。
function rootok_selftest() {
    local tmp failures=0
    tmp=$(mktemp -d)
    mkdir -p "${tmp}/pam.d"

    # 1) 命中都在基线内 -> 必须绿（su 用 rootok 是设计允许的）
    printf '%s\n' 'auth sufficient pam_rootok.so' 'auth include system-auth' >"${tmp}/pam.d/su"
    printf '%s\n' 'auth sufficient pam_rootok.so' >"${tmp}/pam.d/runuser"
    printf '%s\n' su runuser >"${tmp}/allowed.list"
    LC_ALL=C sort -u "${tmp}/allowed.list" -o "${tmp}/allowed.list"
    rootok_hits "${tmp}/pam.d" | LC_ALL=C sort -u >"${tmp}/actual.list"
    LC_ALL=C comm -23 "${tmp}/actual.list" "${tmp}/allowed.list" >"${tmp}/new1"
    if [ ! -s "${tmp}/new1" ]; then
        printf 'PASS 用例1(基线内应绿): %s\n' "$(tr '\n' ' ' <"${tmp}/actual.list")"
    else
        printf 'FAIL 用例1(基线内应绿): new=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new1")"
        failures=$((failures + 1))
    fi

    # 2) pam_rootok 出现在共用认证栈 system-auth -> 必须红
    printf '%s\n' 'auth sufficient pam_rootok.so' >"${tmp}/pam.d/system-auth"
    rootok_hits "${tmp}/pam.d" | LC_ALL=C sort -u >"${tmp}/actual2.list"
    LC_ALL=C comm -23 "${tmp}/actual2.list" "${tmp}/allowed.list" >"${tmp}/new2"
    if grep -qx 'system-auth' "${tmp}/new2"; then
        printf 'PASS 用例2(共用栈命中应红): %s\n' "$(tr '\n' ' ' <"${tmp}/new2")"
    else
        printf 'FAIL 用例2(共用栈命中应红): new=(%s)\n' "$(tr '\n' ' ' <"${tmp}/new2")"
        failures=$((failures + 1))
    fi

    # 3) 注释掉的 pam_rootok 不算命中 -> 必须绿
    rm -rf "${tmp}/pam.d"
    mkdir -p "${tmp}/pam.d"
    printf '%s\n' '# auth sufficient pam_rootok.so' 'auth include system-auth' >"${tmp}/pam.d/su"
    rootok_hits "${tmp}/pam.d" >"${tmp}/actual3.list"
    if [ ! -s "${tmp}/actual3.list" ]; then
        printf 'PASS 用例3(注释行不算命中应绿): 0 个命中\n'
    else
        printf 'FAIL 用例3(注释行不算命中应绿): hits=(%s)\n' "$(tr '\n' ' ' <"${tmp}/actual3.list")"
        failures=$((failures + 1))
    fi

    rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 3/3\n'
    return 0
}

case "${1:-}" in
    --collect)
        collect_baseline
        exit $?
        ;;
    --fixture-selftest)
        rootok_selftest
        exit $?
        ;;
esac

main "$@"
