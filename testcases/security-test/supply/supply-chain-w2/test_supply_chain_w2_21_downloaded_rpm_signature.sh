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
# @Desc      :   Security test: freshly downloaded repo packages pass rpm -K with both digests and signatures (not digests alone)
# @TC        :   TC-SEC-SCW2-21
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=420
TEST_DIR="/tmp/sec_supply_chain_w2_21_download_sig"
RPM_DIR="${TEST_DIR}/rpms"
SAMPLE="${TEST_DIR}/sample.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${RPM_DIR}"
    scw2_require_rpm
    names="${TEST_DIR}/all-names.txt"
    scw2_installed_names "${names}"
    supply_sample_to_file 5 "${names}" "${SAMPLE}"
    if ! supply_download_pkgs "${RPM_DIR}" "${SAMPLE}" "${TEST_DIR}/dnf-download.log"; then
        LOG_WARN "dnf download 部分失败: $(tail -n 5 "${TEST_DIR}/dnf-download.log" | tr '\n' '|' | head -c 400)"
    fi
    LOG_INFO "取样 $(wc -l <"${SAMPLE}") 个包, 落地 rpm $(find "${RPM_DIR}" -maxdepth 1 -name '*.rpm' | wc -l) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${SAMPLE}" 2>/dev/null || true)
    checked=0
    bad=""
    detail=""
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        rpmfile=$(find "${RPM_DIR}" -maxdepth 1 -name "${pkg}-[0-9]*.rpm" | head -n 1)
        if [ -z "${rpmfile}" ]; then
            bad="${bad}${pkg}=<not-downloaded> "
            continue
        fi
        out="${TEST_DIR}/rpmk-${pkg}.out"
        timeout 120 rpm -K "${rpmfile}" >"${out}" 2>&1
        rc=$?
        class=$(supply_rpm_k_class "${out}")
        detail="${detail}${pkg}=${class} "
        checked=$((checked + 1))
        if [ "${rc}" -ne 0 ] || [ "${class}" != "digests+signatures" ]; then
            bad="${bad}${pkg}=${class} "
        fi
    done <"${SAMPLE}"
    LOG_INFO "已下载并校验 ${checked}/${total} 个包, 明细: ${detail:-<none>}; 不合格: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ "${checked}" -eq "${total}" ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=downloaded-rpm-signature expected=digests+signatures actual_total=%s checked=%s bad=%s\n' \
        "${total}" "${checked}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${total} 个下载包都 rpm -K 通过且含签名 (digests signatures OK), 实测已校验 ${checked} 个, 不合格: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
