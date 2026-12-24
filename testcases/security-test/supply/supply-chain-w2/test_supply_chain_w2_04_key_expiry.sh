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
# @Desc      :   Security test: no repo signing key is expired/revoked, and every key file parses as an OpenPGP public key
# @TC        :   TC-SEC-SCW2-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_04_key_expiry"
DUMP="${TEST_DIR}/dnf-dump.txt"
KEYS="${TEST_DIR}/keys.txt"
export GNUPGHOME="${TEST_DIR}/gnupg"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${GNUPGHOME}"
    chmod 700 "${GNUPGHOME}"
    scw2_require_rpm
    scw2_require_gpg
    supply_dnf_dump "${DUMP}"
    {
        grep -oE 'file:///etc/pki/rpm-gpg/[^[:space:],]+' "${DUMP}" 2>/dev/null | sed 's|^file://||'
        find /etc/pki/rpm-gpg -maxdepth 1 -type f 2>/dev/null
    } | sort -u >"${KEYS}"
    LOG_INFO "待检 key 文件 $(grep -c . "${KEYS}" 2>/dev/null || true) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${KEYS}" 2>/dev/null || true)
    now=$(date +%s)
    parsed=0
    bad=""
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        [ -f "${f}" ] || { bad="${bad}${f}=<missing> "; continue; }
        colon="${TEST_DIR}/$(basename "${f}").colon"
        timeout 60 gpg --batch --show-keys --with-colons "${f}" >"${colon}" 2>"${colon}.err"
        gpg_rc=$?
        pub_count=$(grep -c '^pub:' "${colon}" 2>/dev/null || true)
        if [ "${gpg_rc}" -ne 0 ] || [ "${pub_count}" -eq 0 ]; then
            bad="${bad}${f}=<unparsable,rc=${gpg_rc}>"
            continue
        fi
        parsed=$((parsed + pub_count))
        while IFS=: read -r _rec validity _len _algo _kid _created expires _rest; do
            detail="${detail}${f}=validity:${validity:-?}/expires:${expires:-0} "
            case "${validity}" in
                e | r | i | d) bad="${bad}${f}=<${validity}> " ;;
            esac
            case "${expires}" in
                '' | 0 | '-') ;;
                *)
                    if [ "${expires}" -le "${now}" ]; then
                        bad="${bad}${f}=<expired@${expires}> "
                    fi
                    ;;
            esac
        done < <(grep '^pub:' "${colon}")
    done <"${KEYS}"

    LOG_INFO "解析到公钥 ${parsed} 个; 明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ "${parsed}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=repo-signing-keys expected=all-parseable-and-unexpired actual_files=%s parsed_keys=%s bad=%s\n' \
        "${total}" "${parsed}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 repo 信任锚的每个 key 文件都能解析且无过期/吊销/禁用, 实测文件 ${total} 个、公钥 ${parsed} 个, 不合规: '${bad:-<none>}', 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
