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
# @Desc      :   Security test: dnf refuses to install a locally tampered rpm while the pristine copy installs
# @TC        :   TC-SEC-SC-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

# 真装一个包再卸掉，riscv64 上给足 300 秒。
EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_07_local_install"
RPM_DIR="${TEST_DIR}/rpms"
PRISTINE="${TEST_DIR}/pristine.rpm"
TAMPERED="${TEST_DIR}/tampered.rpm"
PKG_NAME=""
INSTALLED=0

# 候选：体积小、通常不在最小镜像里的包，逐个确认"未安装"再下载。
function pick_candidate() {
    local name
    for name in which less tree bc nano; do
        if ! timeout 30 rpm -q "${name}" >/dev/null 2>&1; then
            printf '%s' "${name}"
            return 0
        fi
    done
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${RPM_DIR}"
    supply_require_rpm

    PKG_NAME=$(pick_candidate) || PKG_NAME=""
    if [ -z "${PKG_NAME}" ]; then
        LOG_ERROR "前置校验失败: 找不到任何未安装的小候选包 (期望 which/less/tree/bc/nano 至少一个未安装, 实测都已安装)"
        exit 1
    fi
    printf '%s\n' "${PKG_NAME}" >"${TEST_DIR}/candidates.txt"
    download_rc=0
    supply_download_pkgs "${RPM_DIR}" "${TEST_DIR}/candidates.txt" "${TEST_DIR}/dnf-download.log" || download_rc=$?
    sample=$(find "${RPM_DIR}" -maxdepth 1 -name "${PKG_NAME}-*.rpm" | sort | head -n 1)
    if [ -z "${sample}" ]; then
        LOG_ERROR "前置校验失败: 候选包 ${PKG_NAME} 下载失败 (期望 dnf download 成功, 实测 rc=${download_rc} 且无文件); dnf 原文: $(tail -n 5 "${TEST_DIR}/dnf-download.log" 2>/dev/null | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    cp -f "${sample}" "${PRISTINE}"
    cp -f "${sample}" "${TAMPERED}"
    LOG_INFO "候选包 ${PKG_NAME} 已下载: ${sample}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 篡改：payload 尾部 1 字节取反，只破坏摘要，不动文件头结构。
    size=$(stat -c '%s' "${TAMPERED}")
    offset=$((size - 1024))
    if [ "${size}" -lt 4096 ] || [ "${offset}" -lt 1 ]; then
        LOG_ERROR "前置校验失败: 样本太小无法定位 payload 偏移 (期望 size>=4096, 实测 size=${size})"
        exit 1
    fi
    orig_byte=$(od -An -tx1 -j "${offset}" -N 1 "${TAMPERED}" | tr -d ' \n')
    new_byte=$(printf '%02x' $((0x${orig_byte} ^ 0xff)))
    printf "$(printf '\\x%s' "${new_byte}")" |
        dd of="${TAMPERED}" bs=1 seek="${offset}" conv=notrunc >/dev/null 2>&1
    LOG_INFO "篡改位置 ${offset}: ${orig_byte} -> ${new_byte}"

    not_installed=0
    timeout 30 rpm -q "${PKG_NAME}" >/dev/null 2>&1 || not_installed=1
    if [ "${not_installed}" -ne 1 ]; then
        LOG_ERROR "前置校验失败: ${PKG_NAME} 在安装前就已存在 (期望 rpm -q 失败, 实测已安装)"
        exit 1
    fi

    tamper_rc=0
    timeout 240 dnf install -y "${TAMPERED}" >"${TEST_DIR}/install-tampered.log" 2>&1 || tamper_rc=$?
    LOG_INFO "安装篡改包 rc=${tamper_rc}"

    # 正向对照：同一份文件的原始副本必须装得上，否则"篡改包安装失败"可能只是 dnf
    # 坏了或仓库不可用——那种情况下断言没有意义。
    control_rc=0
    timeout 240 dnf install -y "${PRISTINE}" >"${TEST_DIR}/install-pristine.log" 2>&1 || control_rc=$?
    if [ "${control_rc}" -eq 0 ]; then
        INSTALLED=1
    fi
    installed_now=0
    timeout 30 rpm -q "${PKG_NAME}" >/dev/null 2>&1 && installed_now=1
    LOG_INFO "安装原始包 rc=${control_rc}, rpm -q ${PKG_NAME} 命中=${installed_now}"

    result=1
    detail="结论不成立"
    if [ "${tamper_rc}" -eq 0 ]; then
        detail="篡改包竟然安装成功(rc=0), 本地包校验未生效"
    elif [ "${control_rc}" -ne 0 ] || [ "${installed_now}" -ne 1 ]; then
        detail="原始包未能安装(rc=${control_rc}, installed=${installed_now}), 无法证明失败来自篡改"
    else
        result=0
        detail="篡改包被拒, 原始包安装成功"
    fi
    LOG_INFO "判定: ${detail}"

    echo "object=dnf-install(tampered local rpm) expected=refused actual-tampered-rc=${tamper_rc} actual-pristine-rc=${control_rc} installed=${installed_now}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "篡改本地包安装期望失败且原始包可安装; 实测 tampered rc=${tamper_rc} pristine rc=${control_rc} installed=${installed_now}, 判定='${detail}', tampered 输出: $(tail -n 6 "${TEST_DIR}/install-tampered.log" | tr '\n' ' ' | head -c 400), pristine 输出: $(tail -n 4 "${TEST_DIR}/install-pristine.log" | tr '\n' ' ' | head -c 300)"

    LOG_INFO "End to run test."
}

# 装过就必须卸干净：判定失败时同样要卸，否则污染后续用例的 rpmdb。
function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${PKG_NAME}" ]; then
        if timeout 30 rpm -q "${PKG_NAME}" >/dev/null 2>&1; then
            timeout 240 dnf remove -y "${PKG_NAME}" >"${TEST_DIR}/remove.log" 2>&1 ||
                LOG_WARN "post_test: dnf remove ${PKG_NAME} 失败, 需人工清理: $(tail -n 3 "${TEST_DIR}/remove.log" 2>/dev/null | tr '\n' ' ')"
            if timeout 30 rpm -q "${PKG_NAME}" >/dev/null 2>&1; then
                LOG_WARN "post_test: ${PKG_NAME} 仍留在 rpmdb 中 (INSTALLED=${INSTALLED})"
            else
                LOG_INFO "post_test: ${PKG_NAME} 已卸载"
            fi
        else
            LOG_INFO "post_test: ${PKG_NAME} 未安装, 无需卸载"
        fi
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
