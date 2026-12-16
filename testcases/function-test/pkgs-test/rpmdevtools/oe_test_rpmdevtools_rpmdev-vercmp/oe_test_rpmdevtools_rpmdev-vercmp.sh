#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   caimingxiang
#@Contact   	:   mingxiang@isrc.iscas.ac.cn
#@Date      	:   2022-3-8 20:50:00
#@License   	:   Mulan PSL v2
#@Desc      	:   test rpmdev-vercmp spectool
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

_RPMBUILD_BAKUP_DIR="${HOME}/.rpmbuild.$(date +'%s')"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "rpmdevtools"

    test -d "${HOME}/rpmbuild" \
        && mv -f "${HOME}/rpmbuild" "$_RPMBUILD_BAKUP_DIR" \
        && LOG_INFO "Successfully move ${HOME}/rpmbuild to ${_RPMBUILD_BAKUP_DIR}."

    # 不再下载外部发行版的 spec；spectool 断言改用用例自带的完整 spec。
    cat > ./local_spectool.spec <<'EOF'
Name:           local-test
Version:        1.0
Release:        1%{?dist}
Summary:        Local spec for the rpmdev-spectool assertions
License:        MIT
Source0:        local-test-1.0.tar.gz
Patch1:         local-test-0.2.patch
%description
Local spec, no external distribution content.
%prep
%build
%install
%files
%changelog
EOF
    rpmdev-setuptree

    LOG_INFO "End of environmental preparation."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpmdev-vercmp 1 1 2 2 1 2
    CHECK_RESULT $? 12 0 "Failed option: n:n-n < n:n-n"
    rpmdev-vercmp 2 1 2 1 1 2
    CHECK_RESULT $? 11 0 "Failed option: n:n-n > n:n-n"
    rpmdev-vercmp 2 1
    CHECK_RESULT $? 11 0 "Failed option: n > n"
    rpmdev-vercmp 1 2
    CHECK_RESULT $? 12 0 "Failed option: n < n"
    rpmdev-vercmp 1 1
    CHECK_RESULT $? 0 0 "Failed option: n == n"
    rpmdev-vercmp 2 1 2 2 1 2
    CHECK_RESULT $? 0 0 "Failed option: n:n-n == n:n-n"
    rpmdev-vercmp -h | grep -A 5 "rpmdev-vercmp" | grep "Exit status"
    CHECK_RESULT $? 0 0 "Failed option: -h"

    rpmdev-spectool -l local_spectool.spec | grep "Source"
    CHECK_RESULT $? 0 0 "Failed option: -l"
    rpmdev-spectool -h | grep "usage:"
    CHECK_RESULT $? 0 0 "Failed option: -h"
    rpmdev-spectool -S local_spectool.spec | grep "Source"
    CHECK_RESULT $? 0 0 "Failed option: -S"
    rpmdev-spectool -P local_spectool.spec | grep "Patch"
    CHECK_RESULT $? 0 0 "Failed option: -P"
    rpmdev-spectool -s 0 local_spectool.spec | grep "Source0"
    CHECK_RESULT $? 0 0 "Failed option: -s"
    rpmdev-spectool -p 1 local_spectool.spec | grep "Patch1"
    CHECK_RESULT $? 0 0 "Failed option: -p"
    rpmdev-spectool -d 'test test1' local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -d"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    rm -rf "${HOME}/rpmbuild" ./local_spectool.spec ./*tar.xz
    test -d "$_RPMBUILD_BAKUP_DIR" \
        && mv -f "$_RPMBUILD_BAKUP_DIR" "${HOME}/rpmbuild" \
        && LOG_INFO "Successfully move ${_RPMBUILD_BAKUP_DIR} to ${HOME}/rpmbuild."
    LOG_INFO "End to restore the test environment."
}

main "$@"
