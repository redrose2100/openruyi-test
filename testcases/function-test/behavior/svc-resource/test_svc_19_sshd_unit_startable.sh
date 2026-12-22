#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : svc-resource C05: the package-declared sshd unit actually starts and listens on 22
# @TC     : TC-FT-SVC-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=150
TEST_DIR="/tmp/ft_svc_19_sshd"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd systemctl ss ssh-keygen
    require_pkg openssh-server
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    snapshot_service sshd
    # 生成主机密钥：部分镜像首次启动前没有 sshd 主机密钥，start 会直接失败。
    if [ ! -s /etc/ssh/ssh_host_rsa_key ]; then
        ssh-keygen -A >"${TEST_DIR}/keygen.log" 2>&1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl start sshd >"${TEST_DIR}/start.log" 2>&1
    start_rc=$?
    active_state=$(systemctl show -p ActiveState --value sshd 2>/dev/null)
    ss -ltn >"${TEST_DIR}/ss.out" 2>&1
    listen_state="missing"
    grep -qE '[:.]22[[:space:]]' "${TEST_DIR}/ss.out" && listen_state="listening"
    unit_owner=$(rpm -ql openssh-server 2>/dev/null | grep -cE 'sshd\.service$')
    LOG_INFO "start=${start_rc} ActiveState=${active_state} listen=${listen_state} unit_files=${unit_owner}"

    # C05 要求"包声明的 unit 能 start"，证据是 active + 真的在 22 端口监听。
    assert_eq "start=${start_rc} ActiveState=${active_state} port22=${listen_state}" \
        "start=0 ActiveState=active port22=listening" \
        "openssh-server's sshd unit must start and listen on port 22 (C05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_service
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
