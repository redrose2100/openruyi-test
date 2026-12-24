#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: repo definition files are root-owned and not writable by group/world, so a local user cannot repoint package sources
# @TC        :   TC-SEC-SCW2-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_supply_chain_w2_02_repo_file_perm"
FILES="${TEST_DIR}/repo-files.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    # 两个目录都收：dnf 与传统 yum 路径都可能承载 repo 定义。
    find /etc/yum.repos.d /etc/dnf/repos.d -maxdepth 1 -type f -name '*.repo' 2>/dev/null | sort >"${FILES}"
    LOG_INFO "repo 定义文件 $(grep -c . "${FILES}" 2>/dev/null || true) 个: $(tr '\n' ' ' <"${FILES}")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${FILES}" 2>/dev/null || true)
    bad=""
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        read -r owner group mode <<EOF
$(timeout 10 stat -c '%U %G %a' "${f}" 2>/dev/null)
EOF
        detail="${detail}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        # 622 & 022 = 0 才算组/其他不可写；mode 必须能解析成八进制。
        if [ "${owner}" != "root" ] || [ "${group}" != "root" ] || [ $((0${mode} & 022)) -ne 0 ]; then
            bad="${bad}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        fi
    done <"${FILES}"

    LOG_INFO "repo 文件属主/权限明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    # 正对照：一个 repo 文件都没有，说明取数口径错了或机器没配源，一律红。
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=repo-files expected=root:root,no-gw-ow actual_total=%s bad=%s\n' \
        "${total}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 /etc/yum.repos.d 与 /etc/dnf/repos.d 下每个 *.repo 属主 root:root 且组/其他不可写, 实测 ${total} 个文件中不合规: '${bad:-<none>}', 全量明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
