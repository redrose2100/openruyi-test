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
# @Desc      :   Security test: a 1-byte tampered package must fail rpm -K while the pristine copy passes
# @TC        :   TC-SEC-SC-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_04_tamper"
RPM_DIR="${TEST_DIR}/rpms"
PRISTINE="${TEST_DIR}/pristine.rpm"
TAMPERED="${TEST_DIR}/tampered.rpm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${RPM_DIR}"
    supply_require_rpm

    # 取 3 个小候选包，逐个试下载，用第一个下载成功的做样本（避免某个包名在仓库里不存在）。
    printf '%s\n' which less nano >"${TEST_DIR}/candidates.txt"
    download_rc=0
    supply_download_pkgs "${RPM_DIR}" "${TEST_DIR}/candidates.txt" "${TEST_DIR}/dnf-download.log" || download_rc=$?
    sample=$(find "${RPM_DIR}" -maxdepth 1 -name '*.rpm' | sort | head -n 1)
    if [ -z "${sample}" ]; then
        LOG_ERROR "前置校验失败: 无法取得任何本地 rpm 样本用于篡改 (期望 dnf download 至少下到 1 个包, 实测 0, rc=${download_rc}); dnf 原文: $(tail -n 5 "${TEST_DIR}/dnf-download.log" 2>/dev/null | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    cp -f "${sample}" "${PRISTINE}"
    cp -f "${sample}" "${TAMPERED}"
    LOG_INFO "样本包: ${sample}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    size=$(stat -c '%s' "${TAMPERED}")
    # 落在文件尾部 1KiB：避开 header 与签名块，改动只体现在 payload 摘要上，
    # 这样 rpm -K 报的是摘要不符（真篡改），不会退化成"文件头解析失败"。
    offset=$((size - 1024))
    if [ "${size}" -lt 4096 ] || [ "${offset}" -lt 1 ]; then
        LOG_ERROR "前置校验失败: 样本太小无法定位 payload 偏移 (期望 size>=4096, 实测 size=${size})"
        exit 1
    fi
    orig_byte=$(od -An -tx1 -j "${offset}" -N 1 "${TAMPERED}" | tr -d ' \n')
    new_byte=$(printf '%02x' $((0x${orig_byte} ^ 0xff)))
    printf "$(printf '\\x%s' "${new_byte}")" |
        dd of="${TAMPERED}" bs=1 seek="${offset}" conv=notrunc >/dev/null 2>&1
    flip_rc=$?
    sha_pristine=$(sha256sum "${PRISTINE}" | awk '{print $1}')
    sha_tampered=$(sha256sum "${TAMPERED}" | awk '{print $1}')
    LOG_INFO "篡改: 偏移 ${offset} ${orig_byte} -> ${new_byte} (dd rc=${flip_rc}); sha256 ${sha_pristine:0:16}… -> ${sha_tampered:0:16}…"

    pristine_rc=0
    timeout 60 rpm -K "${PRISTINE}" >"${TEST_DIR}/pristine.out" 2>&1 || pristine_rc=$?
    pristine_class=$(supply_rpm_k_class "${TEST_DIR}/pristine.out")

    tampered_rc=0
    timeout 60 rpm -K "${TAMPERED}" >"${TEST_DIR}/tampered.out" 2>&1 || tampered_rc=$?
    tampered_class=$(supply_rpm_k_class "${TEST_DIR}/tampered.out")

    LOG_INFO "rpm -K 原始副本: rc=${pristine_rc} 结论=${pristine_class}; 篡改副本: rc=${tampered_rc} 结论=${tampered_class}"

    # 本用例本身就是"断言能失败"的证明：同一份文件的原件必须验过（证明 rpm -K 与
    # 仓库签名可用），改掉 1 个字节后必须报坏（证明校验真的在看内容）。
    result=1
    detail="结论不成立"
    if [ "${sha_pristine}" = "${sha_tampered}" ]; then
        detail="篡改未生效(两份 sha256 相同), 断言无意义"
    elif [ "${pristine_class}" = "bad" ] || [ "${pristine_class}" = "error" ]; then
        detail="原始副本本身验不过(${pristine_class}), 无法区分是篡改被发现还是签名体系坏了"
    elif [ "${tampered_class}" != "bad" ]; then
        detail="篡改副本未被判坏(${tampered_class})"
    else
        result=0
        detail="原始副本通过, 篡改副本被判坏"
    fi

    echo "object=tampered-rpm expected=rpm-K-fails actual-pristine=${pristine_class} actual-tampered=${tampered_class} sha_equal=$([ "${sha_pristine}" = "${sha_tampered}" ] && echo yes || echo no)" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "篡改 1 字节后期望 rpm -K 判坏, 且原始副本必须通过; 实测 pristine='${pristine_class}'(rc=${pristine_rc}) tampered='${tampered_class}'(rc=${tampered_rc}), 判定='${detail}', pristine 输出: $(tr '\n' ' ' <"${TEST_DIR}/pristine.out" | head -c 300), tampered 输出: $(tr '\n' ' ' <"${TEST_DIR}/tampered.out" | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
