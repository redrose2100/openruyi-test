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
# @Desc      :   Security test: each sampled package's SBOM declares a real license (not NOASSERTION/none), so downstream license compliance is possible
# @TC        :   TC-SEC-SCW2-18
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=420
TEST_DIR="/tmp/sec_supply_chain_w2_18_sbom_license"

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
lic = target.get("licenses") or target.get("license")
if not lic:
    print("no-license")
    raise SystemExit(0)
names = []
for one in lic if isinstance(lic, list) else [lic]:
    if isinstance(one, dict):
        for key in ("expression", "id", "name"):
            if one.get(key):
                names.append(str(one[key]))
                break
        else:
            expr = one.get("license") or {}
            if isinstance(expr, dict) and expr.get("id"):
                names.append(str(expr["id"]))
    elif one:
        names.append(str(one))
names = [n for n in names if n]
if not names:
    print("license-empty")
elif any(n.upper() in ("NOASSERTION", "NONE") for n in names):
    print("license-unknown:" + ",".join(names))
else:
    print("ok license=" + ",".join(names)[:80])
PY
)
        detail="${detail}${pkg}=${verdict} "
        case "${verdict}" in
            ok*) ok=$((ok + 1)) ;;
        esac
    done <"${TEST_DIR}/sbom-made.txt"
    LOG_INFO "生成 SBOM ${made} 份, 许可明确 ${ok} 份: ${detail:-<none>}"

    result=1
    if [ "${made}" -ge 1 ] && [ "${ok}" -eq "${made}" ]; then
        result=0
    fi
    printf 'object=sbom-license expected=declared-and-not-NOASSERTION actual_made=%s ok=%s\n' \
        "${made}" "${ok}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每份 SBOM 的包组件都声明明确许可证 (非 NOASSERTION/NONE), 实测 ${made} 份中合格 ${ok} 份: ${detail:-<none>}; dnf list --available python3-python-sbom 原文: $(timeout 120 dnf list --available python3-python-sbom 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
