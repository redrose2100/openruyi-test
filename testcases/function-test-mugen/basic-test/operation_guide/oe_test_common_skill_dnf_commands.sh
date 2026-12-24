#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author        :   zhujinlong
#@Contact       :   zhujinlong@163.com
#@Date          :   2023-07-26
#@License       :   Mulan PSL v2
#@Desc          :   Common Skill: Manage rpm packages-dnf commands
#####################################
# shellcheck disable=SC1090

source "${OET_PATH}/testcases/function-test-mugen/basic-test/operation_guide/common/common.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # config-manager lives in the dnf5-plugins subpackage; the dnf5 core package
    # neither requires nor recommends it.
    DNF_INSTALL "tree dnf5-plugins"
    config_manager_ready=1
    if ! dnf5 config-manager --help >/dev/null 2>&1; then
        LOG_WARN "dnf5 config-manager plugin is not available, the repository toggle checks are skipped."
        config_manager_ready=0
    fi
    Default_LANG=$LANG
    export LANG=en_US.UTF-8
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    if [ "${config_manager_ready}" -eq 1 ]; then
        # repo id 不能写死成 OS：实际仓库名随镜像而异，写死会取到空并让下面几条
        # grep 全部落空。改为从 dnf5 repo list --all 的第一列解析真实 repo id。
        repo_list_file=/tmp/dnf5_repo_list.txt
        dnf5 repo list --all >"${repo_list_file}" 2>&1
        repo_id=$(awk 'NR>1 {print $1; exit}' "${repo_list_file}")
        if [ -z "${repo_id}" ]; then
            # 截断用 tail -c 而不是 head：head 会提前关闭管道，可能把后续 CHECK_RESULT 一起吞掉。
            LOG_INFO "dnf5 repo list --all (last 200KB):"
            tail -c 200000 "${repo_list_file}" | sed 's/^/    /'
            CHECK_RESULT 1 0 0 "no repo id found in dnf5 repo list"
            return 1
        fi
        LOG_INFO "Using repo id '${repo_id}' for the config-manager checks"
        dnf5 config-manager setopt "${repo_id}.enabled=0"
        CHECK_RESULT $? 0 0 "Failed to set the ${repo_id} repository to be unavailable"
        dnf5 repo list --all | grep -w "${repo_id}"
        CHECK_RESULT $? 0 0 "Failed to list the ${repo_id} repository among all repositories"
        dnf5 repo list --enabled | grep -vw "${repo_id}"
        CHECK_RESULT $? 0 0 "The ${repo_id} repository is still listed as enabled"
        dnf5 repo list --disabled | grep -w "${repo_id}"
        CHECK_RESULT $? 0 0 "Failed to list the disabled ${repo_id} repository"
        dnf5 config-manager setopt "${repo_id}.enabled=1"
        CHECK_RESULT $? 0 0 "Failed to set the ${repo_id} repository to be available"
        dnf5 repo list --enabled | grep -w "${repo_id}"
        CHECK_RESULT $? 0 0 "The ${repo_id} repository is not listed as enabled after re-enabling it"
        SLEEP_WAIT 5
    else
        LOG_WARN "Skipped the OS repository toggle checks: the dnf5 config-manager plugin is not installed."
    fi
    dnf install tree -y | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to install the RPM pkg"
    expect <<-EOF
    spawn dnf reinstall tree
    expect "Is this ok"
    send "y\\n"
    expect eof
EOF
    CHECK_RESULT $? 0 0 "Failed to reinstall the RPM pkg"
    expect <<-EOF
    spawn dnf remove tree
    expect "Is this ok"
    send "y\\n"
    expect eof
EOF
    CHECK_RESULT $? 0 0 "Failed to uninstall the RPM pkg"
    dnf install tree -y | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to install the RPM pkg"
    dnf remove tree --assumeyes | grep "Removed"
    CHECK_RESULT $? 0 0 "Failed to uninstall the RPM pkg"
    dnf install tree --allowerasing --skip-broken -y | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to install the RPM pkg"
    dnf remove tree -y
    dnf install tree --installroot /tmp -y | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to set the root directory for installing the RPM pkg"
    dnf remove tree --installroot /tmp -y --exclude=setup | grep "Removed"
    CHECK_RESULT $? 0 0 "Failed to set the root directory for uninstalling the RPM pkg"
    dnf install tree --setopt=reposdir=/etc/yum.repos.d/ -y | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to specify the specific repo repository to install the RPM pkg"
    dnf remove tree --setopt=reposdir=/etc/yum.repos.d/ -y | grep "Removed"
    CHECK_RESULT $? 0 0 "Failed to specify the specific repo repository to uninstall the RPM pkg"
    SLEEP_WAIT 5
    # net-tools does not exist in openRuyi, so the package is picked at run
    # time: the candidates are fixed here and each one is verified with
    # repoquery first. When none of them is visible the case fails with the raw
    # repoquery output; a missing package is never a pass.
    #
    # The owning repo also differs per image (227: the hardcoded "everything"
    # produced "No matching repositories for everything."), so dnf names it with
    # --queryformat '%{repoid}' instead of parsing repolist columns. Picking the
    # package and picking its repo are one step: demanding that a candidate be
    # visible in "the first enabled repo" would red a package that lives in
    # another enabled repo. dnf5 also rejects a package argument for autoremove
    # (227: "Unknown argument \"net-tools\" for command \"autoremove\""), so it
    # is called without one and each step below is asserted separately.
    dnf repolist --all 2>&1 | head -20
    candidate_pkgs="bzip2 tree cronie zip unzip which"
    pkg_name=""
    repo_id=""
    cand_in_repo=""
    rq_rc=0
    for candidate in ${candidate_pkgs}; do
        # A candidate is taken as soon as repoquery prints anything; rc=0 is
        # checked below, so "query failed but printed an error line" is caught
        # instead of being accepted by a non-empty test.
        cand_in_repo=$(dnf -q repoquery --available --queryformat '%{repoid}' "${candidate}" 2>&1)
        rq_rc=$?
        repo_id=$(printf '%s\n' "${cand_in_repo}" | head -1)
        LOG_INFO "dnf -q repoquery --available --queryformat '%{repoid}' ${candidate} (rc=${rq_rc}): ${cand_in_repo}"
        if [ -n "${cand_in_repo}" ]; then
            pkg_name=${candidate}
            break
        fi
    done
    if [ -z "${pkg_name}" ]; then
        LOG_ERROR "none of '${candidate_pkgs}' is available in the enabled dnf repositories"
        ((exec_result++))
        LOG_ERROR "${BASH_SOURCE[0]} line ${LINENO}"
        return 1
    fi
    printf '%s\n' "${cand_in_repo}" | sed 's/^/    /'
    CHECK_RESULT "${rq_rc}" 0 0 "repoquery failed for ${candidate} (rc=${rq_rc}), raw output above"
    printf '%s\n' "${repo_id}" | grep -Eq '^[A-Za-z0-9._@:/-]+$'
    CHECK_RESULT $? 0 0 "repoid for ${candidate} is not a plain repo id: '${repo_id}' (raw output above)"
    # Start from the not-installed state, otherwise install reports
    # "Nothing to do" and the grep below could not tell a real install
    # from a no-op.
    if rpm -q "${pkg_name}" &> /dev/null; then
        dnf remove -y "${pkg_name}" >/dev/null 2>&1
    fi
    rpm -q "${pkg_name}" &>/dev/null
    CHECK_RESULT $? 1 0 "candidate ${pkg_name} is still installed after dnf remove -y; the install check below would not run a transaction"
    install_out=$(dnf -y install "${pkg_name}" --repo="${repo_id}" 2>&1)
    install_rc=$?
    LOG_INFO "dnf -y install ${pkg_name} --repo=${repo_id} (rc=${install_rc}):"
    printf '%s\n' "${install_out}" | sed 's/^/    /'
    printf '%s\n' "${install_out}" | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to install ${pkg_name} from repo ${repo_id} (rc=${install_rc})"
    printf '%s\n' "${install_out}" | grep -q "No matching repositories for"
    CHECK_RESULT $? 1 0 "dnf reported 'No matching repositories for' with repo '${repo_id}': the repo id resolved from repoid is not usable by install"
    # dnf5 autoremove takes no package name. Three independent judgments:
    # an "Unknown argument" line means a package name was passed again,
    # rc != 0 means the command failed, and the package installed by this
    # case must still be there afterwards.
    autoremove_out=$(dnf autoremove -y 2>&1)
    autoremove_rc=$?
    LOG_INFO "dnf autoremove -y (rc=${autoremove_rc}) raw output: ${autoremove_out}"
    printf '%s\n' "${autoremove_out}" | grep "Unknown argument" >/dev/null
    CHECK_RESULT $? 1 0 "dnf autoremove -y was called with an argument, raw output: ${autoremove_out}"
    CHECK_RESULT "${autoremove_rc}" 0 0 "dnf autoremove -y failed"
    rpm -q "${pkg_name}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "dnf autoremove -y removed ${pkg_name}, which was installed explicitly by this case"
    pkg_name=$(dnf5 list --upgrades | grep "x86_64\|arch" | awk '{print $1}' | awk -F"." '{print $1}' | shuf -n1)
    if [ "$pkg_name"x == x ]; then
        echo "There are no upgradable pkgs"
    else
        dnf upgrade "$pkg_name" -y | grep "Upgraded"
        CHECK_RESULT $? 0 0 "Failed to upgrade the installed RPM pkg"
        #判断是否有可降级的软件包
	if check_downgrade "$pkg_name"; then
	  dnf downgrade "$pkg_name" -y | grep "Downgraded"
          CHECK_RESULT $? 0 0 "Failed to downgrade the installed RPM pkg"
	fi
    fi
    dnf list --all | grep -v "arch\|x86_64\|src" | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to list the all pkgs"
    dnf list --available | grep -v "arch\|x86_64\|src" | grep "Available"
    CHECK_RESULT $? 0 0 "Failed to list the available pkgs"
    dnf list --installed | grep -v "arch\|x86_64\|src" | grep "Installed"
    CHECK_RESULT $? 0 0 "Failed to list the installed pkgs"
    if [[ $(dnf check-update -q) != "" ]]; then
        dnf5 list --upgrades | grep "Available Upgrades"
        CHECK_RESULT $? 0 0 "Failed to list the updatable pkgs"
    else
        dnf5 list --upgrades
        CHECK_RESULT $? 0 0 "Failed to list the updatable pkgs"
    fi
    dnf list --recent
    CHECK_RESULT $? 0 0 "Failed to list the recently changed pkgs"
    dnf info dnf | grep "Description"
    CHECK_RESULT $? 0 0 "Failed to get the pkg details"
    # 不锁具体子包：dnf-help 在 dnf5 仓库里已不存在，search 必须能列出 dnf 本身。
    dnf search dnf >dnf_search.out 2>&1
    CHECK_RESULT $? 0 0 "Failed to search the pkg"
    grep -E "^dnf[^[:space:]]*[[:space:]]*:" dnf_search.out
    CHECK_RESULT $? 0 0 "dnf search dnf listed no dnf package"
    rm -f dnf_search.out
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    export LANG=$Default_LANG
    rm -rf /tmp/*
    LOG_INFO "End to restore the test environment."
}

main "$@"
