#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-25
# @License: Mulan PSL v2
# @Desc   : upstream kselftest group 'mm/mremap_test': mremap(2) move, shrink and
#           merge semantics, including the 2GB PUD-aligned configurations
# @TC     : TC-FT-UPSTREAM-KSELFTEST-MM-MREMAP
#
# KSFT_PLAN is the TAP plan of the pinned binary below (15 configuration cases +
# 2 expand/merge + 9 misc; the three 1GB perf cases are switched off by the
# default 4MB validation threshold). A different plan means the product or the
# upstream test changed and the case turns UNKNOWN instead of PASS.

EXECUTE_T="40m"
KSFT_GROUP="mm"
KSFT_TEST="mremap_test"
KSFT_PLAN="26"
KSFT_TIMEOUT="30m"

source "${OET_PATH}/testcases/function-test/upstream/lib/kselftest_case.sh"

main "$@"
