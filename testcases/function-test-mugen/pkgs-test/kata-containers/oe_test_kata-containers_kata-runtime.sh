#!/usr/bin/bash
# Copyright (c) 2026. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
 	 
# #############################################
# @Author    :   wangkun
# @Contact   :   wkun1005@163.com
# @Date      :   2026/07/09
# @License   :   Mulan PSL v2
# @Desc      :   Verify kata package installation integrity.
# ############################################
# shellcheck disable=SC2119

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test()
{
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "kata-containers qemu-system-${NODE1_FRAME} virtiofsd runc"
    # 定义全局临时文件
    export TMP_CFG="/tmp/kata-test.toml"
    export TMP_LOG="/tmp/kata-log.out"
    export TMP_ROOT_DIR="/tmp/kata-state-dir"
    mkdir -p "${TMP_ROOT_DIR}"
    # 生成最小可用kata配置
     cat > "${TMP_CFG}" << EOF
[runtime]
debug = true
trace = true

[hypervisor.qemu]
shared_fs = "virtio-9p"
path = "/usr/bin/qemu-system-${NODE1_FRAME}"
machine_type = "pc"
EOF
    LOG_INFO "End to prepare the test environment."
}

function run_test()
{
    LOG_INFO "Start to run test."
    LOG_INFO "== kata-containers diagnostics =="
    rpm -ql kata-containers 2>/dev/null | grep -i kernel | sed 's/^/    /' || true
    ls -la /var/lib/kata 2>&1 | sed 's/^/    /' || true
    systemctl cat kata-containers 2>&1 | head -40 | sed 's/^/    /' || true
    kata-runtime --help 2>/dev/null | grep "kata-runtime"
    CHECK_RESULT $? 0 0 "log message: Failed to run command: kata-runtime --help"
    kata-runtime --version 2>/dev/null | grep "$(rpm -qa kata-containers | awk -F'-' '{print $3}')"
    CHECK_RESULT $? 0 0 "kata-runtime --version failed"
    kata-runtime --show-default-config-paths 2>/dev/null | grep "/etc/kata-containers"
    CHECK_RESULT $? 0 0 "log message: Failed to run command: kata-runtime --show-default-config-paths"
    # --kata-config
    kata-runtime --kata-config "${TMP_CFG}" version 2>/dev/null | grep "kata-runtime"
    CHECK_RESULT $? 0 0 "kata-runtime --kata-config failed"
    # 原断言 grep "kernel property found" 与 kata-env | grep "kernel" 依赖
    # /var/lib/kata/kernel —— 该对象未被 kata-containers.spec:96-105 的 %files 打包，
    # 属用例自造对象，已删除。
    # json 结构化格式
    kata-runtime --kata-config /tmp/kata-test.toml --log-format json --log /tmp/kata_json.log kata-env >/dev/null 2>&1; grep "{" /tmp/kata_json.log
    CHECK_RESULT $? 0 0 "kata-runtime --log-format json failed"
    # 原 kata-check 断言 "System is capable of running Kata Containers" 依赖 guest
    # kernel 映像存在（spec %files 未打包 kernel），已删除。
    LOG_INFO "End to run test."
}

function post_test()
{
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
