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
    # A file with this name may already exist on the image; keep it so post_test can
    # put the machine back instead of silently dropping it.
    if [ -e "${BAD_REPO_FILE}" ]; then
        mv -f "${BAD_REPO_FILE}" "${TEST_DIR}/bad_repo.bak"
        touch "${TEST_DIR}/bad_repo_existed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: makecache succeeds, reports cache creation and fills the cache directory.
    cache_before=$(find "${CACHE_DIR}" -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -n 1)
    dnf makecache >"${TEST_DIR}/makecache.log" 2>&1
    makecache_rc=$?
    cache_after=$(find "${CACHE_DIR}" -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -n 1)
    LOG_INFO "makecache diagnostic: $(grep -m1 -i 'metadata cache' "${TEST_DIR}/makecache.log") cache_mtime ${cache_before:-none} -> ${cache_after:-none}"
    # The cache must exist and be populated afterwards; that is what the later `-C`
    # query relies on. makecache itself is allowed to be a no-op when the cache is
    # still fresh, so the verdict is rc + populated directory, not a rewritten file.
    test "${makecache_rc}" -eq 0 && test -d "${CACHE_DIR}" &&
        test -n "$(find "${CACHE_DIR}" -type f -print -quit)"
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
    clean_metadata_rc=$?
    dnf -C repoquery --available bash >"${TEST_DIR}/uncached-query.log" 2>&1
    uncached_query_rc=$?
    dnf makecache >"${TEST_DIR}/makecache2.log" 2>&1
    makecache2_rc=$?
    LOG_INFO "cache diagnostic: $(grep -mi cache "${TEST_DIR}/uncached-query.log" | head -n 1)"
    # clean metadata must have run for "the cache is gone" to mean anything; then a
    # cache-only query must fail and makecache must restore it.
    test "${clean_metadata_rc}" -eq 0 && test "${cached_query_rc}" -eq 0 &&
        test "${uncached_query_rc}" -ne 0 && test "${makecache2_rc}" -eq 0
    CHECK_RESULT $? 0 0 "cache behaviour mismatch: clean=${clean_metadata_rc} cached=${cached_query_rc} uncached=${uncached_query_rc} makecache=${makecache2_rc}: $(cat "${TEST_DIR}/uncached-query.log")"

    # Expected result 5: an unreachable repository makes makecache fail with a connection error.
    cat >"${BAD_REPO_FILE}" <<'EOF'
[ruyi-unreachable-test]
name=openRuyi unreachable test repository
baseurl=http://127.0.0.1:9/unreachable/
enabled=1
gpgcheck=0
EOF
    test -s "${BAD_REPO_FILE}"
    CHECK_RESULT $? 0 0 "cannot write the unreachable repository definition ${BAD_REPO_FILE}"
    dnf makecache >"${TEST_DIR}/makecache-bad.log" 2>&1
    makecache_bad_rc=$?
    LOG_INFO "unreachable repo diagnostic: $(grep -m1 -iE 'fail|error|refused|connect' "${TEST_DIR}/makecache-bad.log")"
    # The verdict is: non-zero exit *and* the failure names the repository this case
    # added. That keeps "some repo failed" from passing when our bad repo did not.
    test "${makecache_bad_rc}" -ne 0 && grep -q "ruyi-unreachable-test" "${TEST_DIR}/makecache-bad.log"
    CHECK_RESULT $? 0 0 "unreachable repository did not fail makecache as expected, rc=${makecache_bad_rc}: $(tail -n 10 "${TEST_DIR}/makecache-bad.log")"

    # Expected result 6: after removing the repository, makecache succeeds again.
    rm -f "${BAD_REPO_FILE}"
    dnf clean all >"${TEST_DIR}/clean-all.log" 2>&1
    clean_all_rc=$?
    dnf makecache >"${TEST_DIR}/makecache3.log" 2>&1
    makecache3_rc=$?
    LOG_INFO "recovery diagnostic: $(grep -m1 -i 'metadata cache' "${TEST_DIR}/makecache3.log")"
    test "${clean_all_rc}" -eq 0 && test "${makecache3_rc}" -eq 0 &&
        test -n "$(find "${CACHE_DIR}" -type f -print -quit)"
    CHECK_RESULT $? 0 0 "makecache did not recover after removing the bad repository, rc=${makecache3_rc} clean=${clean_all_rc}: $(tail -n 10 "${TEST_DIR}/makecache3.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${BAD_REPO_FILE}"
    restore_rc=0
    if [ -f "${TEST_DIR}/bad_repo_existed" ] && [ -s "${TEST_DIR}/bad_repo.bak" ]; then
        cp -f "${TEST_DIR}/bad_repo.bak" "${BAD_REPO_FILE}" || {
            LOG_ERROR "failed to restore the pre-existing ${BAD_REPO_FILE}"
            restore_rc=1
        }
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_rc}" -ne 0 ]; then
        exit "${restore_rc}"
    fi
}


main "$@"
