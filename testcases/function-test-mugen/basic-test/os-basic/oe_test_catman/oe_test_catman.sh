#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   deepin12
# @Contact   :   chenyia@uniontech.com
# @Date      :   2023-04-12
# @License   :   Mulan PSL v2
# @Desc      :   Command test-catman
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

# The bounded run formats 3 pages; mugen.sh reads this upper bound.
# shellcheck disable=SC2034
EXECUTE_T=300

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "man-db"
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    # catman formats every page of the requested sections. The whole system man
    # tree is 2944 pages and costs ~0.79s per page on riscv64 qemu TCG (~39min),
    # so the functional check runs on a bounded manpath holding exactly 3 pages.
    CATMAN_ROOT=/tmp/catman-test
    rm -rf "$CATMAN_ROOT"
    mkdir -p "$CATMAN_ROOT/man/man1"
    for page in $(find /usr/share/man/man1 -name '*.1.gz' | head -3); do
        cp "$page" "$CATMAN_ROOT/man/man1/"
    done
    CATMAN_SRC_CNT=$(find "$CATMAN_ROOT/man/man1" -name '*.1.gz' | wc -l)
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    command -v catman
    CHECK_RESULT $? 0 0 "catman not found"
    [ "$CATMAN_SRC_CNT" -eq 3 ]
    CHECK_RESULT $? 0 0 "expected 3 source man pages, got $CATMAN_SRC_CNT"
    mandb -c "$CATMAN_ROOT/man" >"$CATMAN_ROOT/mandb.log" 2>&1
    CHECK_RESULT $? 0 0 "mandb failed on the bounded manpath"
    [ -f "$CATMAN_ROOT/man/index.db" ]
    CHECK_RESULT $? 0 0 "mandb did not create index.db on the bounded manpath"
    catman -M "$CATMAN_ROOT/man" 1 >"$CATMAN_ROOT/catman.log" 2>&1
    CATMAN_RC=$?
    cat "$CATMAN_ROOT/catman.log"
    CHECK_RESULT $CATMAN_RC 0 0 "catman failed on the bounded manpath"
    grep -q "Updating cat files for section 1 of man hierarchy $CATMAN_ROOT/man" "$CATMAN_ROOT/catman.log"
    CHECK_RESULT $? 0 0 "catman did not report the bounded man hierarchy"
    # The debug output differs across man-db builds: the 24.03-based riscv
    # image prints "Updating cat files for section ..." on stdout, the 26.11
    # image prints only the "sections:" debug list on stderr. Merge the
    # streams and assert the section list so both builds are covered.
    catman -d >"$CATMAN_ROOT/catman-d.log" 2>&1
    CHECK_RESULT $? 0 0 "catman -d failed"
    grep -q "sections:" "$CATMAN_ROOT/catman-d.log"
    CHECK_RESULT $? 0 0 "description Failed to print debugging information"
    CATMAN_CAT_CNT=$(find "$CATMAN_ROOT/man/cat1" -name '*.1.gz' 2>/dev/null | wc -l)
    [ "$CATMAN_CAT_CNT" -eq "$CATMAN_SRC_CNT" ]
    CHECK_RESULT $? 0 0 "catman wrote $CATMAN_CAT_CNT cat pages, expected $CATMAN_SRC_CNT"
    catman -V|grep catman
    CHECK_RESULT $? 0 0 "check version fail"
    catman -? 2>&1 | grep -q "Usage: catman"
    CHECK_RESULT $? 0 0 "check help message fail"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    export LANG=${OLD_LANG}
    rm -rf /tmp/catman-test
    LOG_INFO "Finish environment cleanup!"
}

main "$@"

