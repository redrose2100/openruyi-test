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
#@Author        :   ycd21028
#@Contact       :   1076964753@qq.com
#@Date          :   2021-07-19 17:40:43
#@License       :   Mulan PSL v2
#@Version       :   1.0
#@Desc          :   use the rpmdiff command to check common errors in the rpm packages
#####################################
source "${OET_PATH}/libs/locallibs/common_lib.sh"

RPMDIFF_WORK_DIR="/tmp/rpmdiff_local_rpms"

# 生成同一 NEVRA 的两个本地 rpm：文件内容不同（digest 差异）且 mtime 不同
# （T 差异），文件大小相同（S 无差异），供下面三条 rpmdiff 断言使用。
function build_sample_rpm() {
    local payload_text=$1
    local payload_date=$2
    printf '%s\n' "${payload_text}" > "${RPMDIFF_WORK_DIR}/SOURCES/payload"
    touch -d "${payload_date}" "${RPMDIFF_WORK_DIR}/SOURCES/payload"
    rpmbuild --define "_topdir ${RPMDIFF_WORK_DIR}" \
        -bb "${RPMDIFF_WORK_DIR}/SPECS/rpmdiff-sample.spec" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "local rpmbuild failed for payload ${payload_text}"
}

function pre_test()
{
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "rpmlint rpm-build"
    rm -rf "${RPMDIFF_WORK_DIR}"
    mkdir -p "${RPMDIFF_WORK_DIR}"/{SOURCES,SPECS,BUILD,RPMS,SRPMS}
    cat > "${RPMDIFF_WORK_DIR}/SPECS/rpmdiff-sample.spec" << 'SPEC_EOF'
Name: rpmdiff-sample
Version: 1.0
Release: 1
Summary: sample package used by the rpmdiff test
License: MIT
BuildArch: noarch

%description
sample package used by the rpmdiff test

%prep

%build

%install
mkdir -p %{buildroot}/usr/lib64
cp -p %{_sourcedir}/payload %{buildroot}/usr/lib64/libraw.so.19.0.0
chmod 0755 %{buildroot}/usr/lib64/libraw.so.19.0.0

%files
/usr/lib64/libraw.so.19.0.0
SPEC_EOF

    build_sample_rpm "payload-v1" "2020-01-01 00:00:00"
    cp "${RPMDIFF_WORK_DIR}"/RPMS/noarch/rpmdiff-sample-1.0-1*.noarch.rpm ./sample-v1.rpm
    CHECK_RESULT $? 0 0 "copy of the first local rpm failed"
    build_sample_rpm "payload-v2" "2021-01-01 00:00:00"
    cp "${RPMDIFF_WORK_DIR}"/RPMS/noarch/rpmdiff-sample-1.0-1*.noarch.rpm ./sample-v2.rpm
    CHECK_RESULT $? 0 0 "copy of the second local rpm failed"
    LOG_INFO "End to prepare the test environment."
}

function run_test()
{
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    # normal
    LOG_INFO "Start to run test1."
    LOG_INFO "rpmdiff sample-v2.rpm sample-v1.rpm: $(rpmdiff ./sample-v2.rpm ./sample-v1.rpm 2>&1)"
    rpmdiff ./sample-v2.rpm ./sample-v1.rpm | grep "S.5.......T /usr/lib64/libraw.so.19.0.0"
    CHECK_RESULT $? 0 0 "rpmdiff failed"
    LOG_INFO "End to run test1."

    # ignore 5(checksum)
    LOG_INFO "Start to run test2."
    rpmdiff -i5 ./sample-v2.rpm ./sample-v1.rpm | grep "S.........T /usr/lib64/libraw.so.19.0.0"
    CHECK_RESULT $? 0 0 "rpmdiff -i 5 failed"
    LOG_INFO "End to run test2."

    # ignore T(time)
    LOG_INFO "Start to run test3."
    rpmdiff -iT ./sample-v2.rpm ./sample-v1.rpm | grep "S.5........ /usr/lib64/libraw.so.19.0.0"
    CHECK_RESULT $? 0 0 "rpmdiff -i T failed"
    LOG_INFO "End to run test3."

}

function post_test()
{
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    rm -rf ./sample-v1.rpm ./sample-v2.rpm "${RPMDIFF_WORK_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
