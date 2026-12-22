#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: every enabled repo stanza keeps gpgcheck=1
# @TC     : TC-FT-UPG-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
REPO_DIR=/etc/yum.repos.d

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd awk
    if [ ! -d "${REPO_DIR}" ]; then
        LOG_ERROR "Precondition failed: ${REPO_DIR} is missing"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 按 stanza 判定：只有 enabled=1 的 section 才参与 gpgcheck 要求。
    result=$(awk -F= '
        function flush() {
            if (section != "" && enabled == 1) {
                repos++
                if (gpg != 1) {
                    unsafe = unsafe " " section "(gpgcheck=" gpg ")"
                }
            }
        }
        /^[[:space:]]*\[/ { flush(); section=$0; enabled=0; gpg="unset"; next }
        /^[[:space:]]*enabled[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); enabled=$2 + 0; next }
        /^[[:space:]]*gpgcheck[[:space:]]*=/ { gsub(/[[:space:]]/, "", $2); gpg=$2 + 0; next }
        END { flush(); print repos ":" (unsafe == "" ? "none" : unsafe) }
    ' "${REPO_DIR}"/*.repo 2>/dev/null)
    enabled_repos=${result%%:*}
    unsafe=${result#*:}
    ok=no
    [ -n "${enabled_repos}" ] && [ "${enabled_repos}" -ge 1 ] && [ "${unsafe}" = "none" ] && ok=yes
    LOG_INFO "enabled_repos=${enabled_repos} unsafe='${unsafe}' gpg_ok=${ok}"

    assert_eq "enabled_repos=${enabled_repos} unsafe='${unsafe}' gpg_ok=${ok}" \
        "enabled_repos=${enabled_repos} unsafe='none' gpg_ok=yes" \
        "every enabled repo used by an upgrade must keep gpgcheck=1 (K02): unsafe='${unsafe}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
