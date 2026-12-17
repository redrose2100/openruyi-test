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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   repository metadata cache, query and unreachable repo handling
# @TC        :   TC-TR-0014-04
# @Upstream  :   testcases/functional/package-mgmt/TC-TR-0014-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_package_mgmt_repo"
BAD_REPO_FILE="/etc/yum.repos.d/ruyi-unreachable-test.repo"
CACHE_DIR="/var/cache/libdnf5"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${BAD_REPO_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: makecache succeeds, reports cache creation and fills the cache directory.
    dnf makecache >"${TEST_DIR}/makecache.log" 2>&1
    makecache_rc=$?
    test "${makecache_rc}" -eq 0 && grep -q "Metadata cache created" "${TEST_DIR}/makecache.log" &&
        test -d "${CACHE_DIR}" && test -n "$(find "${CACHE_DIR}" -type f -print -quit)"
    CHECK_RESULT $? 0 0 "dnf makecache failed or cache is empty, rc=${makecache_rc}: $(tail -n 10 "${TEST_DIR}/makecache.log")"

    # Expected result 2: repolist shows repositories and repoquery --info bash is complete.
    dnf -q repolist >"${TEST_DIR}/repolist.log" 2>&1
    repolist_rc=$?
    dnf repoquery --info bash >"${TEST_DIR}/bash-info.log" 2>&1
    repoquery_rc=$?
    test "${repolist_rc}" -eq 0 && test -n "$(grep -E '^[^[:space:]]' "${TEST_DIR}/repolist.log" | head -n 1)" &&
        test "${repoquery_rc}" -eq 0 && grep -qE "^(Version|Arch|Size|From repository)[[:space:]]*:" "${TEST_DIR}/bash-info.log"
    CHECK_RESULT $? 0 0 "repolist/repoquery --info failed: repolist=${repolist_rc} repoquery=${repoquery_rc}: $(tail -n 10 "${TEST_DIR}/bash-info.log")"

    # Expected result 3: dependency check passes and check-update returns 0 or 100.
    dnf check --dependencies >"${TEST_DIR}/check-deps.log" 2>&1
    check_deps_rc=$?
    dnf check-update >"${TEST_DIR}/check-update.log" 2>&1
    check_update_rc=$?
    test "${check_deps_rc}" -eq 0 && { [ "${check_update_rc}" -eq 0 ] || [ "${check_update_rc}" -eq 100 ]; }
    CHECK_RESULT $? 0 0 "metadata consistency check failed: check=${check_deps_rc} check-update=${check_update_rc}"

    # Expected result 4: cache-only query works, fails after clean metadata and recovers after makecache.
    dnf -C repoquery --available bash >"${TEST_DIR}/cached-query.log" 2>&1
    cached_query_rc=$?
    dnf clean metadata >"${TEST_DIR}/clean.log" 2>&1
    dnf -C repoquery --available bash >"${TEST_DIR}/uncached-query.log" 2>&1
    uncached_query_rc=$?
    dnf makecache >"${TEST_DIR}/makecache2.log" 2>&1
    makecache2_rc=$?
    test "${cached_query_rc}" -eq 0 && test "${uncached_query_rc}" -ne 0 &&
        grep -qi "cache" "${TEST_DIR}/uncached-query.log" && test "${makecache2_rc}" -eq 0
    CHECK_RESULT $? 0 0 "cache behaviour mismatch: cached=${cached_query_rc} uncached=${uncached_query_rc} makecache=${makecache2_rc}: $(cat "${TEST_DIR}/uncached-query.log")"

    # Expected result 5: an unreachable repository makes makecache fail with a connection error.
    cat >"${BAD_REPO_FILE}" <<'EOF'
[ruyi-unreachable-test]
name=openRuyi unreachable test repository
baseurl=http://127.0.0.1:9/unreachable/
enabled=1
gpgcheck=0
EOF
    dnf makecache >"${TEST_DIR}/makecache-bad.log" 2>&1
    makecache_bad_rc=$?
    test "${makecache_bad_rc}" -eq 1 && grep -qiE "fail|error|refused|connect" "${TEST_DIR}/makecache-bad.log"
    CHECK_RESULT $? 0 0 "unreachable repository did not fail makecache as expected, rc=${makecache_bad_rc}: $(tail -n 10 "${TEST_DIR}/makecache-bad.log")"

    # Expected result 6: after removing the repository, makecache succeeds again.
    rm -f "${BAD_REPO_FILE}"
    dnf clean all >"${TEST_DIR}/clean-all.log" 2>&1
    dnf makecache >"${TEST_DIR}/makecache3.log" 2>&1
    makecache3_rc=$?
    test "${makecache3_rc}" -eq 0 && grep -q "Metadata cache created" "${TEST_DIR}/makecache3.log"
    CHECK_RESULT $? 0 0 "makecache did not recover after removing the bad repository, rc=${makecache3_rc}: $(tail -n 10 "${TEST_DIR}/makecache3.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${BAD_REPO_FILE}"
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
