#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K02: repository metadata can be refreshed (makecache) without error
# @TC     : TC-FT-UPG-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给仓库元数据刷新，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -q makecache >/tmp/ft_upg_05_makecache.log 2>&1
    makecache_rc=$?
    cached=$(find /var/cache/dnf -maxdepth 2 -name '*-*-primary.xml.*' -type f 2>/dev/null | wc -l | tr -d ' ')
    LOG_INFO "makecache_rc=${makecache_rc} cached_primary_files=${cached} err=$(tail -n 3 /tmp/ft_upg_05_makecache.log | tr '\n' '|')"

    assert_eq "makecache_rc=${makecache_rc}" \
        "makecache_rc=0" \
        "dnf makecache must refresh repository metadata; a failure blocks any upgrade (K02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_upg_05_makecache.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
