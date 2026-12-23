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
# @Desc      :   Security test: rpm -K passes (digests + signatures) on 100 equally sampled packages
# @TC        :   TC-SEC-SC-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

# 100 个包要 dnf download 到本地再 rpm -K，riscv64 上给足 300 秒。
EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_03_rpm_k"
ALL_PKGS="${TEST_DIR}/all-names.txt"
SAMPLE="${TEST_DIR}/sample-100.txt"
RPM_DIR="${TEST_DIR}/rpms"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${RPM_DIR}"
    supply_require_rpm

    timeout 60 rpm -qa --qf '%{NAME}\n' | sort -u >"${ALL_PKGS}"
    total=$(wc -l <"${ALL_PKGS}")
    if [ "${total}" -lt 1 ]; then
        LOG_ERROR "前置校验失败: rpmdb 里取不到包名 (期望 rpm -qa --qf '%{NAME}' 非空, 实测 0 行)"
        exit 1
    fi
    supply_sample_to_file 100 "${ALL_PKGS}" "${SAMPLE}"
    LOG_INFO "取样规则: rpm -qa --qf '%{NAME}' | sort -u 后等距取 (NR-1)%step==0 (step = ${total}/100 向下取整, 最少 1), 共 $(wc -l <"${SAMPLE}") 个"

    download_rc=0
    supply_download_pkgs "${RPM_DIR}" "${SAMPLE}" "${TEST_DIR}/dnf-download.log" || download_rc=$?
    LOG_INFO "dnf download 退出码: ${download_rc}, 落地 $(find "${RPM_DIR}" -name '*.rpm' | wc -l) 个 rpm 文件"
    if [ "${download_rc}" -ne 0 ]; then
        # 下载失败是环境/仓库可用性问题（repodata 滞后时会 404），不是"签名没问题"，
        # 所以要走判定路径判红，失败消息里带 dnf 的原文。
        LOG_WARN "dnf download 未成功, 失败信息: $(tail -n 5 "${TEST_DIR}/dnf-download.log" | tr '\n' ' ' | head -c 400)"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ok=0
    digests_only=""
    bad=""
    missing=""
    while read -r name; do
        [ -n "${name}" ] || continue
        rpmfile=$(find "${RPM_DIR}" -maxdepth 1 -name "${name}-[0-9]*.rpm" | head -n 1)
        if [ -z "${rpmfile}" ]; then
            missing="${missing}${name} "
            continue
        fi
        timeout 60 rpm -K "${rpmfile}" >"${TEST_DIR}/rpm-k.out" 2>&1
        # rpm -K 的通过形态是 "digests signatures OK"；只有 digests OK 说明包未签名。
        class=$(supply_rpm_k_class "${TEST_DIR}/rpm-k.out")
        case "${class}" in
        digests+signatures) ok=$((ok + 1)) ;;
        digests-only) digests_only="${digests_only}${name} " ;;
        *) bad="${bad}${name}(${class}: $(tr '\n' ' ' <"${TEST_DIR}/rpm-k.out" | head -c 120)) " ;;
        esac
    done <"${SAMPLE}"

    sampled=$(wc -l <"${SAMPLE}")
    LOG_INFO "rpm -K 结果: 摘要+签名均通过 ${ok}/${sampled}, 仅摘要 ${digests_only:-无}, 失败 ${bad:-无}, 缺文件 ${missing:-无}"

    result=1
    # 三条同时成立才算过：样本全落地、每个包都带有效签名、没有坏摘要。
    if [ "${sampled}" -ge 1 ] && [ "${ok}" -eq "${sampled}" ] && [ -z "${digests_only}" ] && [ -z "${bad}" ] && [ -z "${missing}" ]; then
        result=0
    fi
    echo "object=rpm-K(sample=${sampled}) expected=digests+signatures-OK-for-all actual-ok=${ok} unsigned='${digests_only}' bad='${bad}' missing='${missing}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${sampled} 个包 rpm -K 全部 'digests signatures OK', 实测通过 ${ok}, 仅摘要(未签名) '${digests_only}', 坏摘要/失败 '${bad}', 文件缺失 '${missing}'; dnf download 尾部: $(tail -n 3 "${TEST_DIR}/dnf-download.log" 2>/dev/null | tr '\n' ' ' | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
