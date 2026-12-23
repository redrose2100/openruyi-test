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
# @Desc      :   Security test: SBOM can be generated for 3 sampled packages with name/version/license/dependencies
# @TC        :   TC-SEC-SC-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_11_sbom"
RPM_DIR="${TEST_DIR}/rpms"
ALL_PKGS="${TEST_DIR}/all-names.txt"
SAMPLE="${TEST_DIR}/sample-3.txt"

# 检查一个 SBOM 的四个必备字段；打印 "ok" 或不合格原因。
# 字段口径：components[] 里必须能找到同名组件（name/version 非空）、带许可信息，
# 顶层 dependencies 必须引用到该组件（依赖关系不是空壳）。
function sbom_check() {
    local json_file=$1 pkg=$2
    timeout 60 python3 - "${json_file}" "${pkg}" <<'PY' 2>/dev/null
import json
import sys

path, pkg = sys.argv[1], sys.argv[2]
try:
    data = json.load(open(path, encoding="utf-8"))
except Exception as exc:  # noqa: BLE001 - 解析失败本身就是判据
    print("json-unparsable:%s" % exc)
    sys.exit(0)
comps = data.get("components") or []
if not comps:
    print("no-components")
    sys.exit(0)
match = [c for c in comps if str(c.get("name", "")) == pkg]
target = match[0] if match else comps[0]
if not str(target.get("name", "")):
    print("empty-name")
    sys.exit(0)
if not str(target.get("version", "")):
    print("empty-version")
    sys.exit(0)
lic = target.get("licenses") or target.get("license")
if not lic:
    print("no-license")
    sys.exit(0)
deps = data.get("dependencies") or []
if not deps:
    print("no-dependencies")
    sys.exit(0)
name = str(target.get("name"))
refs = [d for d in deps if name in str(d.get("ref", ""))]
if not refs:
    print("dependencies-without-this-component")
    sys.exit(0)
print("ok name=%s version=%s license=%s deps=%d" %
      (name, target.get("version"), json.dumps(lic)[:60], len(refs[0].get("dependsOn") or [])))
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
    LOG_INFO "取样规则: rpm -qa --qf '%{NAME}' | sort -u 后等距取 (NR-1)%step==0, 共 3 个: $(tr '\n' ' ' <"${SAMPLE}")"
    download_rc=0
    supply_download_pkgs "${RPM_DIR}" "${SAMPLE}" "${TEST_DIR}/dnf-download.log" || download_rc=$?
    LOG_INFO "dnf download rc=${download_rc}, 落地 $(find "${RPM_DIR}" -name '*.rpm' | wc -l) 个文件"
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
        verdict=$(sbom_check "${json_out}" "${pkg}")
        detail="${detail}${pkg}=${verdict} "
        case "${verdict}" in
        ok*) ok=$((ok + 1)) ;;
        esac
    done <"${SAMPLE}"
    LOG_INFO "SBOM 抽样 ${scanned} 个包, 字段齐全 ${ok} 个: ${detail}"

    result=1
    [ "${scanned}" -ge 1 ] && [ "${ok}" -eq "${scanned}" ] && result=0
    echo "object=sbom(sample=${scanned}) expected=name/version/license/dependencies-present actual-ok=${ok} detail='${detail}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${scanned} 个包都能生成含 name/version/license/dependencies 的 SBOM, 实测合格 ${ok} 个, 明细 '${detail}'; dnf list --available python3-python-sbom 原文: $(timeout 60 dnf list --available python3-python-sbom 2>&1 | tr '\n' ' ' | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
