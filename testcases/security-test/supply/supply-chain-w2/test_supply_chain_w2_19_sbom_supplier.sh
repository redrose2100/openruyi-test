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
# @Desc      :   Security test: each sampled package's SBOM records a supplier/publisher, so the origin of the component is attributable
# @TC        :   TC-SEC-SCW2-19
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=420
TEST_DIR="/tmp/sec_supply_chain_w2_19_sbom_supplier"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    scw2_build_sboms "${TEST_DIR}" 3
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    made=$(grep -c . "${TEST_DIR}/sbom-made.txt" 2>/dev/null || true)
    ok=0
    detail=""
    while IFS= read -r pkg; do
        [ -n "${pkg}" ] || continue
        verdict=$(timeout 60 python3 - "${TEST_DIR}/${pkg}.sbom.json" "${pkg}" <<'PY' 2>/dev/null
import json
import sys

path, pkg = sys.argv[1], sys.argv[2]
try:
    doc = json.load(open(path, encoding="utf-8"))
except Exception as exc:
    print("unparsable:%s" % exc)
    raise SystemExit(0)
comps = doc.get("components") or []
target = next((c for c in comps if str(c.get("name", "")) == pkg), None)
if target is None:
    print("component-missing")
    raise SystemExit(0)
supplier = target.get("supplier") or {}
name = ""
if isinstance(supplier, dict):
    name = str(supplier.get("name") or "")
if not name:
    name = str(target.get("publisher") or "")
if not name:
    print("no-supplier")
else:
    print("ok supplier=" + name[:80])
PY
)
        detail="${detail}${pkg}=${verdict} "
        case "${verdict}" in
            ok*) ok=$((ok + 1)) ;;
        esac
    done <"${TEST_DIR}/sbom-made.txt"
    LOG_INFO "生成 SBOM ${made} 份, 带供应商 ${ok} 份: ${detail:-<none>}"

    result=1
    if [ "${made}" -ge 1 ] && [ "${ok}" -eq "${made}" ]; then
        result=0
    fi
    printf 'object=sbom-supplier expected=non-empty-supplier-or-publisher actual_made=%s ok=%s\n' \
        "${made}" "${ok}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每份 SBOM 的包组件都有 supplier.name 或 publisher, 实测 ${made} 份中合格 ${ok} 份: ${detail:-<none>}; dnf list --available python3-python-sbom 原文: $(timeout 120 dnf list --available python3-python-sbom 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
