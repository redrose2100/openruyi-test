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
# @Desc      :   Security test: SBOM name/version matches rpmdb for the sampled packages
# @TC        :   TC-SEC-SC-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_12_sbom_vs_rpmdb"
RPM_DIR="${TEST_DIR}/rpms"
ALL_PKGS="${TEST_DIR}/all-names.txt"
SAMPLE="${TEST_DIR}/sample-3.txt"

# 从 SBOM 里取组件名与版本：优先同名组件，没有就退到第一个组件（并让调用方看到名字不符）。
function sbom_name_version() {
    local json_file=$1 pkg=$2
    timeout 60 python3 - "${json_file}" "${pkg}" <<'PY' 2>/dev/null
import json
import sys

path, pkg = sys.argv[1], sys.argv[2]
try:
    data = json.load(open(path, encoding="utf-8"))
except Exception:
    print("")
    sys.exit(0)
comps = data.get("components") or []
if not comps:
    print("")
    sys.exit(0)
match = [c for c in comps if str(c.get("name", "")) == pkg]
target = match[0] if match else comps[0]
print("%s %s" % (target.get("name", ""), target.get("version", "")))
PY
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${RPM_DIR}"
    supply_require_rpm
    if ! command -v python3 >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: python3 不存在 (期望 python3 可用, 实测 command -v python3 为空)"
        exit 1
    fi
    timeout 60 rpm -qa --qf '%{NAME}\n' | sort -u >"${ALL_PKGS}"
    supply_sample_to_file 3 "${ALL_PKGS}" "${SAMPLE}"
    LOG_INFO "取样规则与 SC-11 一致: sort -u 后等距取 (NR-1)%step==0 的前 3 个: $(tr '\n' ' ' <"${SAMPLE}")"
    download_rc=0
    supply_download_pkgs "${RPM_DIR}" "${SAMPLE}" "${TEST_DIR}/dnf-download.log" || download_rc=$?
    LOG_INFO "dnf download rc=${download_rc}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ok=0
    scanned=0
    detail=""
    while read -r pkg; do
        [ -n "${pkg}" ] || continue
        scanned=$((scanned + 1))
        rpmfile=$(find "${RPM_DIR}" -maxdepth 1 -name "${pkg}-[0-9]*.rpm" | head -n 1)
        if [ -z "${rpmfile}" ]; then
            detail="${detail}${pkg}=<rpm-file-missing> "
            continue
        fi
        json_out="${TEST_DIR}/${pkg}.sbom.json"
        if ! supply_generate_sbom "${rpmfile}" "${json_out}"; then
            detail="${detail}${pkg}=<sbom-tool-failed> "
            continue
        fi
        sbom_nv=$(sbom_name_version "${json_out}" "${pkg}")
        rpm_nv=$(timeout 30 rpm -q --qf '%{NAME} %{VERSION}-%{RELEASE}' "${pkg}" 2>/dev/null)
        detail="${detail}${pkg}: sbom='${sbom_nv}' rpm='${rpm_nv}' "
        if [ -n "${sbom_nv}" ] && [ "${sbom_nv}" = "${rpm_nv}" ]; then
            ok=$((ok + 1))
        fi
    done <"${SAMPLE}"
    LOG_INFO "SBOM 与 rpmdb 一致 ${ok}/${scanned}: ${detail}"

    result=1
    [ "${scanned}" -ge 1 ] && [ "${ok}" -eq "${scanned}" ] && result=0
    echo "object=sbom-vs-rpmdb(sample=${scanned}) expected=name-and-version-equal actual-ok=${ok} detail='${detail}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 SBOM 的 name/version 与 rpm -q --qf '%{NAME} %{VERSION}-%{RELEASE}' 完全一致, 实测一致 ${ok}/${scanned}, 明细 '${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
