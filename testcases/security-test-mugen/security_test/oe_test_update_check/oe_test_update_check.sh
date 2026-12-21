#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @Date      :   2020/04/22
# @License   :   Mulan PSL v2
# @Desc      :   System check update
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

# 只装一个包：本用例要证明的是“能装上一个已知版本、装完后仓库对它没有待更新”，
# 不是“把仓库当前的全量更新跑一遍”——后者的耗时完全由外部仓库状态决定
# （189: 104 包 / 202: 220 包，337 MiB / 755 MiB，两轮之间没有可比性）。
# 包名固定，版本在运行时从仓库元数据取：仓库是滚动发布的，写死的 NVR 会随仓库滚动
# 被删掉，用例就会因为外部原因变红；这也意味着“版本由仓库当前状态决定”的不确定性
# 仍在，本用例验的是装包动作生效，不是升级路径。
UPDATE_PKGS_CANDIDATES="lsof bash"

function run_test() {
    LOG_INFO "Start executing testcase."
    update_pkg=""
    target_ver=""
    for candidate in ${UPDATE_PKGS_CANDIDATES}; do
        target_ver=$(dnf -q list --available --latest-limit 1 "${candidate}" 2>/dev/null |
            awk -v p="${candidate}" 'index($0, p ".") == 1 {print $2}' | tail -1)
        if [ -n "${target_ver}" ]; then
            update_pkg=${candidate}
            break
        fi
    done
    if [ -z "${update_pkg}" ]; then
        LOG_WARN "none of '${UPDATE_PKGS_CANDIDATES}' is available in the enabled repositories, skipping the case"
        exit 255
    fi

    LOG_INFO "update exactly one package: ${update_pkg}-${target_ver}"
    dnf install -y "${update_pkg}-${target_ver}"
    CHECK_RESULT $? 0 0 "dnf install ${update_pkg}-${target_ver} failed"

    installed_ver=$(rpm -q --qf '%{VERSION}-%{RELEASE}\n' "${update_pkg}" 2>/dev/null | tail -1)
    LOG_INFO "rpm -q ${update_pkg} -> '${installed_ver}', target '${target_ver}'"
    CHECK_RESULT "${installed_ver}" "${target_ver}" 0 "installed ${update_pkg} version '${installed_ver}' != target '${target_ver}'"

    # 只看我们装的那一个包：全系统 cleanliness 取决于“此刻仓库里有什么”，
    # 不属于单个用例的职责。
    pending=$(dnf -q check-update --quiet "${update_pkg}" 2>/dev/null)
    check_rc=$?
    listed=$(printf '%s\n' "${pending}" | grep -cE "^${update_pkg}\.")
    LOG_INFO "dnf check-update ${update_pkg} -> rc=${check_rc} listed=${listed} output='${pending}'"
    test "${check_rc}" -eq 0 && test "${listed}" -eq 0
    CHECK_RESULT $? 0 0 "dnf check-update still reports ${update_pkg} as upgradeable (rc=${check_rc}): ${pending}"
    LOG_INFO "Finish testcase execution."
}
main "$@"
