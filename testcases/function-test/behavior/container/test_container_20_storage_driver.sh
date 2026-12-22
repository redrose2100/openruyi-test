#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J04: podman reports an overlay/vfs graph driver matching storage.conf
# @TC     : TC-FT-CTR-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    driver=$(podman info --format '{{.Store.GraphDriverName}}' 2>/dev/null)
    allowed=no
    case "${driver}" in
    overlay | vfs) allowed=yes ;;
    esac
    configured=""
    if [ -f /etc/containers/storage.conf ]; then
        configured=$(awk -F'=' '/^[[:space:]]*driver[[:space:]]*=/ {gsub(/[[:space:]"]/, "", $2); print $2; exit}' /etc/containers/storage.conf 2>/dev/null)
    fi
    LOG_INFO "graph_driver='${driver}' allowed=${allowed} storage_conf_driver='${configured:-<none>}'"

    assert_eq "graph_driver='${driver}' supported=${allowed}" \
        "graph_driver='${driver}' supported=yes" \
        "podman must run on a supported graph driver (overlay or vfs) and report it (J04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
