#!/usr/bin/bash

#Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   xiechangyan1
# @Contact   :   xiechangyan@uniontech.com
# @Date      :   2023-8-14
# @License   :   Mulan PSL v2
# @Desc      :   Use perl-DBI case
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh


function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "perl-DBI"
    # 正对照：先确认 DBD/Proxy.pm 到底由哪个包提供（空输出＝没有包提供）。
    # 本轮不删任何 DBD::Proxy 子项，等这条日志回来再决定删除还是补装。
    LOG_INFO "rpm -qf DBD/Proxy.pm: $(rpm -qf /usr/lib/perl5/vendor_perl/DBD/Proxy.pm 2>&1 || true)"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    cat > available_drivers.pl << EOF
#!/usr/bin/perl

use strict;
use DBI;
my @ary = DBI->available_drivers();
print join("\n", @ary), "\n";
EOF
    CHECK_RESULT $? 0 0 "Error, Fail to save available_drivers.pl"
    chmod +x available_drivers.pl
    CHECK_RESULT $? 0 0 "Error,Fail to add execute command"
    drivers=$(./available_drivers.pl)
    CHECK_RESULT $? 0 0 "Error, Fail to list the available DBI drivers"
    [ -n "${drivers}" ]
    CHECK_RESULT $? 0 0 "Error, The output of the available DBI drivers is empty"
    num=$(printf '%s\n' "${drivers}" | grep -c .)
    expected=$(perl -MDBI -e 'my @d = DBI->available_drivers(); print scalar @d')
    CHECK_RESULT $? 0 0 "Error, Fail to count the available DBI drivers from DBI"
    CHECK_RESULT "${num}" "${expected}" 0 "Error, The quantity is inconsistent with the output result"
    while IFS= read -r driver; do
        [ -z "${driver}" ] && continue
        perl -M"DBD::${driver}" -e 1
        CHECK_RESULT $? 0 0 "Error, The driver DBD::${driver} listed in the output cannot be loaded"
    done <<< "${drivers}"
    duplicate=$(printf '%s\n' "${drivers}" | grep . | sort | uniq -d)
    CHECK_RESULT "${duplicate}" "" 0 "Error, The output contains duplicate drivers: ${duplicate}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf available_drivers.pl
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"