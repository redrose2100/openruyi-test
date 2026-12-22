#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E03: getent resolves a name supplied by /etc/hosts
# @TC     : TC-FT-NET-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
NAME=ft-hosts-check.ft.example
ADDR=192.0.2.77
TEST_DIR=/tmp/ft_net_17

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd getent
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cp -a /etc/hosts "${TEST_DIR}/hosts.bak" || exit 1
    printf '%s %s\n' "${ADDR}" "${NAME}" >>/etc/hosts
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lookup=$(getent hosts "${NAME}" 2>/dev/null | head -n 1)
    LOG_INFO "lookup='${lookup}'"

    case "${lookup}" in
    "${ADDR}"*"${NAME}"*) resolved="yes" ;;
    *) resolved="no" ;;
    esac
    assert_eq "getent_resolved=${resolved}" \
        "getent_resolved=yes" \
        "/etc/hosts entry ${ADDR} ${NAME} must be resolved by getent hosts (E03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/hosts.bak" ]; then
        cp -a "${TEST_DIR}/hosts.bak" /etc/hosts
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
