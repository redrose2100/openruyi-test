#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: at least one loaded module exposes a readable sysfs parameter
# @TC     : TC-FT-KERN-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
PARAM_FILE=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    PARAM_FILE=$(find /sys/module -mindepth 3 -maxdepth 3 -path '*/parameters/*' -type f 2>/dev/null | head -n 1)
    if [ -z "${PARAM_FILE}" ]; then
        fixture_skip no_module_parameters "no /sys/module/*/parameters/* file on this kernel"
    fi
    LOG_INFO "parameter file: ${PARAM_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    module=$(printf '%s\n' "${PARAM_FILE}" | awk -F/ '{print $4}')
    value=$(cat "${PARAM_FILE}" 2>/dev/null)
    read_rc=$?
    module_loaded=no
    grep -qw "${module}" /proc/modules && module_loaded=yes
    LOG_INFO "module=${module} read_rc=${read_rc} value='${value}' loaded=${module_loaded}"

    readable=no
    [ "${read_rc}" -eq 0 ] && [ "${module_loaded}" = "yes" ] && readable=yes
    assert_eq "readable=${readable}" \
        "readable=yes" \
        "module ${module} must expose a readable parameter at ${PARAM_FILE} (F03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
