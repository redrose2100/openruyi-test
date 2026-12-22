#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H03: sudo ignores a drop-in that is not 0440 and honours it after chmod
# @TC     : TC-FT-AUTH-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
DROPIN=/etc/sudoers.d/90-ft-auth-14

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd visudo sudo
    tmp_user ft_auth_14_user || exit 1
    rm -f "${DROPIN}"
    printf '%s ALL=(root) NOPASSWD: /bin/true\n' "${TMP_USER}" >"${DROPIN}"
    visudo -cf "${DROPIN}" >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: the test drop-in ${DROPIN} does not parse"
        exit 1
    }
    chmod 0664 "${DROPIN}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    unsafe_out=$(sudo -n -l -U "${TMP_USER}" 2>/dev/null)
    unsafe_shown=$(printf '%s\n' "${unsafe_out}" | grep -cF -- '/bin/true')
    chmod 0440 "${DROPIN}"
    safe_out=$(sudo -n -l -U "${TMP_USER}" 2>/dev/null)
    safe_shown=$(printf '%s\n' "${safe_out}" | grep -cF -- '/bin/true')
    LOG_INFO "unsafe_mode_shown=${unsafe_shown} safe_mode_shown=${safe_shown}"

    assert_eq "unsafe_shown=${unsafe_shown} safe_shown=${safe_shown}" \
        "unsafe_shown=0 safe_shown=1" \
        "sudo must ignore a 0664 drop-in and apply it once the mode is 0440 (H03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}"
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
