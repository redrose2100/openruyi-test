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
# @Desc      :   Security test: the source RPM of a sampled installed package is obtainable from the enabled repos (source provenance is not lost)
# @TC        :   TC-SEC-SCW2-20
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=420
TEST_DIR="/tmp/sec_supply_chain_w2_20_source_rpm"
SRC_DIR="${TEST_DIR}/srpms"
SAMPLE="${TEST_DIR}/sample.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${SRC_DIR}"
    scw2_require_rpm
    if ! timeout 60 dnf download --help >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "dnf-plugins-core") || install_rc=$?
        LOG_INFO "DNF_INSTALL dnf-plugins-core rc=${install_rc}"
    fi
    names="${TEST_DIR}/all-names.txt"
    scw2_installed_names "${names}"
    supply_sample_to_file 2 "${names}" "${SAMPLE}"
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        timeout 180 dnf download --source --destdir "${SRC_DIR}" "${pkg}" >"${TEST_DIR}/dnf-${pkg}.log" 2>&1 || true
    done <"${SAMPLE}"
    LOG_INFO "取样: $(tr '\n' ' ' <"${SAMPLE}"); 落地 srpm: $(find "${SRC_DIR}" -maxdepth 1 -name '*.src.rpm' | wc -l) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${SAMPLE}" 2>/dev/null || true)
    missing=""
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        if [ -z "$(find "${SRC_DIR}" -maxdepth 1 -name "${pkg}-[0-9]*.src.rpm" | head -n 1)" ]; then
            missing="${missing}${pkg} "
            LOG_WARN "${pkg} 的源码包未取到: $(tail -n 3 "${TEST_DIR}/dnf-${pkg}.log" 2>/dev/null | tr '\n' '|' | head -c 300)"
        fi
    done <"${SAMPLE}"
    LOG_INFO "取样 ${total} 个包, 缺源码包: ${missing:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${missing}" ]; then
        result=0
    fi
    printf 'object=source-rpm-availability expected=all-sampled-downloadable actual_total=%s missing=%s\n' \
        "${total}" "${missing:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${total} 个已安装包都能从启用仓库取到 .src.rpm, 实测缺: '${missing:-<none>}'; dnf download 原文: $(head -n 3 "${TEST_DIR}"/dnf-*.log 2>/dev/null | tr '\n' '|' | head -c 500); 仓库清单: $(timeout 60 dnf repolist --all 2>&1 | head -n 10 | tr '\n' '|' | head -c 400)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
