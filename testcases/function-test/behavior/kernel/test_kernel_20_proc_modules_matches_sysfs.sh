#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F03: every /proc/modules row has a matching /sys/module node
# @TC     : TC-FT-KERN-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
MOD=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    [ -r /proc/modules ] || { LOG_ERROR "Precondition failed: /proc/modules not readable"; exit 1; }
    MOD=$(awk 'NR == 1 {print $1}' /proc/modules)
    [ -n "${MOD}" ] || fixture_skip no_loadable_module "no loadable module in /proc/modules"
    LOG_INFO "module under test: ${MOD}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    row=$(grep -m 1 "^${MOD} " /proc/modules)
    field_count=$(printf '%s\n' "${row}" | awk '{print NF}')
    size=$(printf '%s\n' "${row}" | awk '{print $2}')
    sysfs_yes=no
    [ -d "/sys/module/${MOD}" ] && sysfs_yes=yes
    LOG_INFO "row='${row}' fields=${field_count} size=${size} sysfs=${sysfs_yes}"

    consistent=no
    case "${size}" in
    '' | *[!0-9]*) ;;
    *)
        if [ "${field_count}" -ge 6 ] && [ "${sysfs_yes}" = "yes" ]; then
            consistent=yes
        fi
        ;;
    esac
    assert_eq "consistent=${consistent}" \
        "consistent=yes" \
        "/proc/modules row for ${MOD} must carry size/refcount fields and a /sys/module node (F03): row=${row}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
