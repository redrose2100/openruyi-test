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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Diag probe: rpm availability facts for 12 package names (no product assertions)
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=900

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Rename candidates: name -> the command path the case under review actually executes.
    # Three independent columns per name (do not collapse them into one verdict):
    #   repoq  dnf -q repoquery <name>            rc + line count  -> "can the repo see this name at all"
    #   rpmq   rpm -q <name>                      rc               -> 0 installed / 1 not installed
    #   prov   dnf -q repoquery --whatprovides <path>  package list -> repo side provider of that file
    # repoq/prov query the repo; prov must NOT use rpm -q --whatprovides (installed only).
    local -a pkg_names=(
        gdisk:/usr/sbin/sgdisk
        ninja-build:/usr/bin/ninja
        tidy:/usr/bin/tidy
        iperf3:/usr/bin/iperf3
        oathtool:/usr/bin/oathtool
        dnf-automatic:/usr/bin/dnf-automatic
        qemu-img:/usr/bin/qemu-img
        bsdcpio:/usr/bin/bsdcpio
    )
    local entry name path rq rq_rc rq_n rq1 rq_tool rpmq prov prov_rc provs where
    local probe_done=0

    # dnf5 may not accept the "dnf repoquery" spelling, so try the three ways that exist
    # in the field and record which one answered. A wrong tool must not look like "no hit".
    _repoq() {
        local args=("$@")
        local try
        for try in "dnf -q repoquery" "dnf5 -q repoquery" "repoquery"; do
            # shellcheck disable=SC2086
            out=$(${try} "${args[@]}" 2>&1) && { rq_tool=${try}; return 0; }
        done
        rq_tool=none
        return 1
    }

    for entry in "${pkg_names[@]}"; do
        name=${entry%%:*}
        path=${entry#*:}

        rq_tool=none
        _repoq "${name}"
        rq_rc=$?
        out=${out:-}
        rq_n=$(printf '%s\n' "${out}" | grep -c . || true)
        # Keep the first repo hit short enough for one log line; the count is what matters.
        rq1=$(printf '%s\n' "${out}" | grep . | head -n 1)
        rq=${rq_rc}

        rpm -q "${name}" >/dev/null 2>&1
        rpmq=$?

        _repoq --whatprovides "${path}"
        prov_rc=$?
        out=${out:-}
        provs=$(printf '%s\n' "${out}" | grep . | sort -u | tr '\n' ',')
        [ -z "${provs}" ] && provs=NONE

        where=$(command -v "${path##*/}" 2>/dev/null || true)
        [ -z "${where}" ] && where=NOTFOUND

        LOG_INFO "PKGPROBE name=${name} path=${path} tool=${rq_tool} repoq_rc=${rq} repoq_n=${rq_n} repoq1=${rq1} rpmq=${rpmq} prov_rc=${prov_rc} prov=${provs} which=${where}"
        probe_done=$((probe_done + 1))
    done

    LOG_INFO "PKGPROBE done n=${probe_done}"
    # Only "the loop finished" is asserted; every value above is evidence, not a pass/fail.
    test "${probe_done}" -eq 8
    CHECK_RESULT $? 0 0 "probe loop did not finish (${probe_done}/8)"

    LOG_INFO "Finish test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
