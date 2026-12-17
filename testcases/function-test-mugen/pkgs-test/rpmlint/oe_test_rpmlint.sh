#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   ycd21028
#@Contact   	:   1076964753@qq.com
#@Date      	:   2021-07-19 16:29:13
#@License   	:   Mulan PSL v2
#@Version   	:   1.0
#@Desc      	:   use the rpmlint command to check common errors in the rpm packages
#####################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test()
{
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "rpmlint rpm-build"
    mkdir -p /tmp/rpmlint-src
    cat > /tmp/rpmlint-src/rpmlint-sample.spec << 'EOF'
Name:           rpmlint-sample
Version:        1.0
Release:        1
Summary:        locally generated package for the rpmlint checks
License:        MIT
URL:            http://example.invalid/rpmlint-sample
BuildArch:      noarch
%description
Locally generated sample package, so this case never downloads anything.
%prep
%build
%install
mkdir -p %{buildroot}/usr/share/rpmlint-sample
echo sample > %{buildroot}/usr/share/rpmlint-sample/sample.txt
%files
/usr/share/rpmlint-sample/sample.txt
%changelog
* Mon Jan 01 2024 tester <t@example.com> - 1.0-1
- initial
EOF
    rpmbuild -bb --define "_topdir /tmp/rpmlint-src/rpmbuild" /tmp/rpmlint-src/rpmlint-sample.spec
    sample_rpm=$(ls -1 /tmp/rpmlint-src/rpmbuild/RPMS/noarch/rpmlint-sample-1.0-1*.rpm 2>/dev/null | head -1)
    [ -n "${sample_rpm}" ]
    CHECK_RESULT $? 0 0 "failed to build the local sample rpm"
    mkdir -p /tmp/rpmlint-src/unzip/SPECS /tmp/rpmlint-src/unzip/SOURCES
    cat > /tmp/rpmlint-src/unzip/SPECS/unzip.spec << 'EOF'
Name:           unzip
Version:        6.0
Release:        1
Summary:        locally generated specfile for the rpmlint checks
License:        BSD
URL:            http://example.invalid/unzip
Source0:        unzip-6.0.tar.gz
%description
Locally generated specfile, so this case does not clone a public repository.
%prep
%setup -q
%build
%install
mkdir -p %{buildroot}/usr/bin
%files
%changelog
* Mon Jan 01 2024 tester <t@example.com> - 6.0-1
- initial
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test()
{
    # test rpm
    LOG_INFO "Start to run test1."
    rpmlint -i "${sample_rpm}" | grep -oE "[0-9]* packages and [0-9]* specfiles checked; [0-9]* errors, [0-9]* warnings."
    CHECK_RESULT $? 0 0 "rpmlint -i failed"
    LOG_INFO "End to run test1."

    # test -V
    LOG_INFO "Start to run test2."
    rpmlint_version=$(rpm -qa rpmlint | awk -F- '{print $2}')
    rpmlint -V | grep "$rpmlint_version"
    CHECK_RESULT $? 0 0 "rpmlint -V failed"
    LOG_INFO "End to run test2."

    # test spec
    LOG_INFO "Start to run test3."
    rpmlint /tmp/rpmlint-src/unzip/SPECS/unzip.spec | grep -oE "[0-9]* packages and [0-9]* specfiles checked; [0-9]* errors, [0-9]* warnings."
    CHECK_RESULT $? 0 0 "rpmlint unzip.spec failed"
    LOG_INFO "End to run test3."
}

function post_test()
{
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    rm -rf /tmp/rpmlint-src
    LOG_INFO "End to restore the test environment."
}

main "$@"

