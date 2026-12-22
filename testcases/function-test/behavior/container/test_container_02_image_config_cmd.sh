#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J01: the imported image keeps the CMD declared at import time
# @TC     : TC-FT-CTR-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_02 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmd=$(podman image inspect --format '{{.Config.Cmd}}' "${CTR_IMAGE}" 2>/dev/null)
    entrypoint=$(podman image inspect --format '{{.Config.Entrypoint}}' "${CTR_IMAGE}" 2>/dev/null)
    LOG_INFO "image=${CTR_IMAGE} cmd='${cmd}' entrypoint='${entrypoint}'"

    assert_eq "cmd='${cmd}'" \
        "cmd='[/bin/true]'" \
        "podman import --change CMD must be stored in Config.Cmd of ${CTR_IMAGE} (J01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
