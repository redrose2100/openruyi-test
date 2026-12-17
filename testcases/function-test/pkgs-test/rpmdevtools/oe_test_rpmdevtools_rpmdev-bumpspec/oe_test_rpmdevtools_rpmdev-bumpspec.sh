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
#@Date      	:   2022-3-18 19:37:00
#@License   	:   Mulan PSL v2
#@Desc      	:   test rpmdev-bumpspec rpmdev-newinit rpmdev-newspec
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

# 只断言"生成了一份非空 spec 且带 rpm 必需字段"，不再 pin 模板正文：
# 模板内容随 rpm 版本变化，写死会把模板更新变成用例失败。
function check_generated_spec() {
    local spec_file="$1"
    [ -s "${spec_file}" ]
    CHECK_RESULT $? 0 0 "${spec_file} was not created or is empty"
    grep -q '^Name:' "${spec_file}"
    CHECK_RESULT $? 0 0 "${spec_file} has no Name: field"
    grep -q '^Version:' "${spec_file}"
    CHECK_RESULT $? 0 0 "${spec_file} has no Version: field"
    grep -q '^Release:' "${spec_file}"
    CHECK_RESULT $? 0 0 "${spec_file} has no Release: field"
}

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "rpmdevtools git-core"
    VERSION_ID=$(grep "VERSION_ID" /etc/os-release | awk -F '\"' '{print$2}')
    # rpm>=6 的 rpmdev-newspec minimal 模板 Version 为空，bumpspec 会报
    # "error: line 2: Empty tag: Version:" 而无法解析；这里改用自带完整 spec。
    cat > test.spec <<'EOF'
Name:           test
Version:        1.0
Release:        1%{?dist}
Summary:        Test spec for rpmdev-bumpspec
License:        MIT
URL:            https://example.com/test
Source0:        test-1.0.tar.gz
%description
Test spec used by the rpmdev-bumpspec assertions, no external content.
%prep
%build
%install
%files
%changelog
* Mon Jan 01 2024 Your Name <you@example.com> - 1.0-1
- Initial package
EOF
    echo "test -f." >file1

    LOG_INFO "End of environmental preparation."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."

    rpmdev-bumpspec -h | grep "Usage: rpmdev-bumpspec \[OPTION\]"
    CHECK_RESULT $? 0 0 "Failed option: -h"
    rpmdev-bumpspec -c "test1" test.spec
    grep -A 2 "%changelog" test.spec | grep "\- test1"
    CHECK_RESULT $? 0 0 "Failed option: -c"
    rpmdev-bumpspec -V test.spec | grep -A 2 "test.spec" | grep -A 1 "-" | grep "+"
    CHECK_RESULT $? 0 0 "Failed option: -V"
    rpmdev-bumpspec -v | grep 'rpmdev-bumpspec version'
    CHECK_RESULT $? 0 0 "Failed option: -v"
    rpmdev-bumpspec -u test_name\ xxxxxxxxxx@qq.com test.spec
    grep -A 2 "%changelog" test.spec | grep "\*.*test_name xxxxxxxxxx@qq.com"
    CHECK_RESULT $? 0 0 "Failed option: -u"
    rpmdev-bumpspec -f file1 test.spec
    grep -A 2 "changelog" test.spec | grep "\- test -f."
    CHECK_RESULT $? 0 0 "Failed option: -f"
    rpmdev-bumpspec -r test.spec
    grep -A 2 "%changelog" test.spec | grep "\- rebuilt"
    CHECK_RESULT $? 0 0 "Failed option: -r"
    rpmdev-bumpspec -s release test.spec
    grep -A 2 "%changelog" test.spec | grep "\- rebuilt"
    CHECK_RESULT $? 0 0 "Failed option: -s"
    rpmdev-bumpspec -n new_test test.spec
    grep -A 2 "%changelog" test.spec | grep "\- new version"
    CHECK_RESULT $? 0 0 "Failed option: -n"

    rpmdev-newinit -v | grep 'rpmdev-newinit version'
    CHECK_RESULT $? 0 0 "Failed options: -v"
    rpmdev-newinit -h | grep "Usage: rpmdev-newinit \[option\]"
    CHECK_RESULT $? 0 0 "Failed options: -h"
    rpmdev-newinit -o test.init
    test -f ./test.init
    CHECK_RESULT $? 0 0 "Failted options: -o"

    rpmdev-newspec -o testo.spec
    CHECK_RESULT $? 0 0 "Failed option: -o"
    check_generated_spec testo.spec
    rpmdev-newspec -t python -o testt.spec
    CHECK_RESULT $? 0 0 "Failed option: -t"
    check_generated_spec testt.spec
    if [ "$VERSION_ID" != "24.03" ] && [ "$VERSION_ID" != "24.09" ] && [ "$VERSION_ID" != "25.03" ] && [ "$VERSION_ID" != "25.09" ]; then
	rpmdev-newspec -m -o testm.spec
        CHECK_RESULT $? 0 0 "Failed option: -m"
        check_generated_spec testm.spec
    fi 
    rpmdev-newspec -r 4.3 -o testr.spec
    CHECK_RESULT $? 0 0 "Failed option: -r"
    check_generated_spec testr.spec
    grep -q '^Release:.*4\.3' testr.spec
    CHECK_RESULT $? 0 0 "Failed option: -r, the release override 4.3 is not in the generated spec"
    rpmdev-newspec -h | grep "Usage: rpmdev-newspec \[option\]"
    CHECK_RESULT $? 0 0 "Failed option: -h"
    rpmdev-newspec -v | grep 'rpmdev-newspec version'
    CHECK_RESULT $? 0 0 "Failed option: -v"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    rm -rf test* file1
    LOG_INFO "End to restore the test environment."
}

main "$@"
