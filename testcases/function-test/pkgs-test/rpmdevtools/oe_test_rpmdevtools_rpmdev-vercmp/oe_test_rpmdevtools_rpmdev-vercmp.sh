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
    DNF_INSTALL "rpmdevtools python3"

    test -d "${HOME}/rpmbuild" \
        && mv -f "${HOME}/rpmbuild" "$_RPMBUILD_BAKUP_DIR" \
        && LOG_INFO "Successfully move ${HOME}/rpmbuild to ${_RPMBUILD_BAKUP_DIR}."

    # 自带源素材，不联网；SRC_DIR 用固定绝对路径，因为用例会 su 到别的用户，
    # cwd 与 HOME 都会变，$PWD 拼出的路径不可靠。
    # spectool 按 URL 取源文件，file:// 不被它当作可下载协议（会表现为"文件不存在"），
    # 因此这里起本地 http 服务，端口从 8000 起探测空闲。
    SRC_DIR=/tmp/rpmdevtools-spectool-src
    mkdir -p "${SRC_DIR}" local-src ./test_dir
    echo hi >local-src/README
    tar czf "${SRC_DIR}/local-test-1.0.tar.gz" -C local-src .
    echo "local patch" >"${SRC_DIR}/local-test-1.0.patch"
    SPECTOOL_PORT=""
    for p in 8000 8001 8002 8003 8004 8005; do
        if ! (exec 3<>"/dev/tcp/127.0.0.1/${p}") 2>/dev/null; then
            SPECTOOL_PORT=${p}
            break
        fi
    done
    [ -n "${SPECTOOL_PORT}" ]
    CHECK_RESULT $? 0 0 "no free local http port in 8000-8005"
    (
        cd "${SRC_DIR}" && exec python3 -m http.server "${SPECTOOL_PORT}"
    ) >/tmp/rpmdevtools-spectool-http.log 2>&1 &
    SPECTOOL_HTTP_PID=$!
    SLEEP_WAIT 2
    cat > ./local_spectool.spec <<EOF
Name:           local-test
Version:        1.0
Release:        1%{?dist}
Summary:        Local spec for the rpmdev-spectool assertions
License:        MIT
Source0:        http://127.0.0.1:${SPECTOOL_PORT}/local-test-1.0.tar.gz
Patch1:         http://127.0.0.1:${SPECTOOL_PORT}/local-test-1.0.patch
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
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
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
    LOG_INFO "Diagnostics: spectool -g: $(rpmdev-spectool -g local_spectool.spec 2>&1)"
    rpmdev-spectool -g local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -g"
    test -f ./local-test-1.0.tar.gz
    CHECK_RESULT $? 0 0 "Failed option: -g, tarball missing"
    rm -f ./local-test-1.0.tar.gz
    LOG_INFO "Diagnostics: spectool -C: $(rpmdev-spectool -g -C ./test_dir local_spectool.spec 2>&1)"
    rpmdev-spectool -g -C ./test_dir local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -C"
    test -f ./test_dir/*tar.gz
    CHECK_RESULT $? 0 0 "Failed option: -C, tarball missing"
    LOG_INFO "Diagnostics: spectool -R: $(rpmdev-spectool -g -R local_spectool.spec 2>&1)"
    rpmdev-spectool -g -R local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -R"
    test -f "${HOME}/rpmbuild/SOURCES"/*tar.gz
    CHECK_RESULT $? 0 0 "Failed option: -R, tarball missing"
    rm -f ./local-test-1.0.tar.gz
    LOG_INFO "Diagnostics: spectool -f: $(rpmdev-spectool -g -f local_spectool.spec 2>&1)"
    rpmdev-spectool -g -f local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -f"
    test -f ./local-test-1.0.tar.gz
    CHECK_RESULT $? 0 0 "Failed option: -f, tarball missing"
    LOG_INFO "Diagnostics: spectool -n: $(rpmdev-spectool -g -n local_spectool.spec 2>&1)"
    rpmdev-spectool -g -n local_spectool.spec | grep "local-test-1.0.tar.gz"
    CHECK_RESULT $? 0 0 "Failed option: -n"
    LOG_INFO "Diagnostics: spectool -D: $(rpmdev-spectool -D -g local_spectool.spec 2>&1)"
    rpmdev-spectool -D -g local_spectool.spec
    CHECK_RESULT $? 0 0 "Failed option: -D"
    test -f ./local-test-1.0.tar.gz
    CHECK_RESULT $? 0 0 "Failed option: -D, tarball missing"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    [ -n "${SPECTOOL_HTTP_PID}" ] && kill "${SPECTOOL_HTTP_PID}" 2>/dev/null
    rm -rf "${HOME}/rpmbuild" ./local_spectool.spec ./local-src ./test_dir ./local-test-1.0.tar.gz "${SRC_DIR}" ./*tar.gz /tmp/rpmdevtools-spectool-http.log
    test -d "$_RPMBUILD_BAKUP_DIR" \
        && mv -f "$_RPMBUILD_BAKUP_DIR" "${HOME}/rpmbuild" \
        && LOG_INFO "Successfully move ${_RPMBUILD_BAKUP_DIR} to ${HOME}/rpmbuild."
    LOG_INFO "End to restore the test environment."
}

main "$@"
