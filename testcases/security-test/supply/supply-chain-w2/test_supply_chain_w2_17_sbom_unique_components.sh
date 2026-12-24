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
# @Desc      :   Security test: a generated SBOM has no duplicate component identity (name+version or bom-ref), so dependency graphs stay unambiguous
# @TC        :   TC-SEC-SCW2-17
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=420
TEST_DIR="/tmp/sec_supply_chain_w2_17_sbom_unique"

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
        verdict=$(timeout 60 python3 - "${TEST_DIR}/${pkg}.sbom.json" <<'PY' 2>/dev/null
import json
import sys

try:
    doc = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception as exc:
    print("unparsable:%s" % exc)
    raise SystemExit(0)
comps = doc.get("components")
if not isinstance(comps, list) or not comps:
    print("empty-components")
    raise SystemExit(0)
seen = {}
dups = []
for c in comps:
    name = str(c.get("name") or "")
    version = str(c.get("version") or "")
    ref = str(c.get("bom-ref") or c.get("purl") or "")
    key = ref if ref else name + "@" + version
    if not key:
        dups.append("<empty-identity>")
        continue
    seen[key] = seen.get(key, 0) + 1
for key, count in seen.items():
    if count > 1:
        dups.append("%s x%d" % (key, count))
if dups:
    print("duplicates:" + ",".join(dups[:5]))
else:
    print("ok components=%d" % len(comps))
PY
)
        detail="${detail}${pkg}=${verdict} "
        case "${verdict}" in
            ok*) ok=$((ok + 1)) ;;
        esac
    done <"${TEST_DIR}/sbom-made.txt"
    LOG_INFO "生成 SBOM ${made} 份, 标识唯一 ${ok} 份: ${detail:-<none>}"

    result=1
    if [ "${made}" -ge 1 ] && [ "${ok}" -eq "${made}" ]; then
        result=0
    fi
    printf 'object=sbom-component-uniqueness expected=no-duplicates actual_made=%s ok=%s\n' \
        "${made}" "${ok}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每份 SBOM 的组件标识唯一, 实测生成 ${made} 份、唯一 ${ok} 份, 明细: ${detail:-<none>}; dnf list --available python3-python-sbom 原文: $(timeout 120 dnf list --available python3-python-sbom 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
