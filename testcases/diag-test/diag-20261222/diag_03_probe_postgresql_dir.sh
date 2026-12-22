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
# @Desc      :   只读诊断探针：把 postgresql-server 的 /run/postgresql 目录缺失疑点
#                与 geneve 模块可用性一次性取回机上事实。不装包、不 initdb、不启动
#                服务；唯一写操作是 /tmp/pgprobe（L3 下载目录，post_test 删掉）。
#                输出只是证据，不做任何内容断言。
# @TC        :   TC-DIAG-PG-DIR
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    local probe_done=0
    local pg_installed=0
    local path_tag="L2"
    local path_note=""
    local dl_rc dl_out

    # 每行都以 || true 收尾：rpm/modinfo/stat 任一非 0 都不许把后面的行截断，
    # 「行数=7」的判据只该因探针真的没跑完而红。
    LOG_INFO "PGPROBE dirs $(ls -ld /run/postgresql /var/run/postgresql 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE files $(rpm -ql postgresql-server 2>&1 | grep -E 'tmpfiles\.d/|postgresql\.conf$' | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    # L1：安装态证据（不计入 probe_done，实际层级由下面的 path 行给出）
    LOG_INFO "PGPROBE installed $(rpm -q postgresql-server 2>&1 | tr '\n' ' ')" || true

    if rpm -q postgresql-server >/dev/null 2>&1; then
        pg_installed=1
    fi

    if [ "${pg_installed}" -eq 1 ]; then
        # L2：已装，直接问 rpm 要脚本
        path_tag="L2"
        LOG_INFO "PGPROBE proc $(rpm -q --scripts postgresql-server 2>&1 | grep -i tmpfiles | tr '\n' ' ')" || true
    else
        # L3：未装，下载 rpm 后读包脚本。下载失败时把原文打出来，再在 path 行标
        # L3-unavailable —— 「取不到」与「取到了但没有 tmpfiles」是两件事。
        dl_rc=0
        dl_out=$(dnf -q download --destdir /tmp/pgprobe postgresql-server 2>&1) || dl_rc=$?
        if [ "${dl_rc}" -eq 0 ] && ls /tmp/pgprobe/*.rpm >/dev/null 2>&1; then
            path_tag="L3"
            LOG_INFO "PGPROBE proc $(rpm -qp --scripts /tmp/pgprobe/*.rpm 2>&1 | grep -i tmpfiles | tr '\n' ' ')" || true
            # Full scriptlet head: the grep above cannot distinguish "no tmpfiles in %pre"
            # from "grep missed it after macro expansion". Both are one line per scriptlet.
            while IFS= read -r line; do
                [ -n "${line}" ] && LOG_INFO "PGPROBE scripts_head40 ${line}"
            done < <(rpm -qp --scripts /tmp/pgprobe/*.rpm 2>&1 | head -n 40)
            # Does the rpm even ship a tmpfiles.d config for postgresql?
            LOG_INFO "PGPROBE rpmfiles $(rpm -qp --files /tmp/pgprobe/*.rpm 2>&1 | grep -E 'tmpfiles|pgsql' | tr '\n' ' ')" || true
            LOG_INFO "PGPROBE rpminfo $(rpm -qp --info /tmp/pgprobe/*.rpm 2>&1 | head -n 12 | tr '\n' ' ')" || true
        else
            path_tag="L3-unavailable"
            path_note=$(printf '%s' "${dl_out}" | head -n 1 | tr '\n' ' ')
            LOG_INFO "PGPROBE download $(printf '%s' "${dl_out}" | tail -n 3 | tr '\n' ' ')" || true
            LOG_INFO "PGPROBE proc $(printf '%s' "${dl_out}" | tail -n 3 | tr '\n' ' ')" || true
        fi
    fi
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE cat $(systemd-tmpfiles --cat-config 2>/dev/null | grep -n pgsql | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE stat $(stat -c '%n %U:%G %a' /var/lib/pgsql 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE geneve $(modinfo geneve 2>&1 | head -n 3 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    # Socket fallback evidence: if /run/postgresql is missing but postgres still starts,
    # a /tmp socket or a listening 5432 must show up. Both may legitimately be absent
    # (service not started) - that is why this row is evidence only, never an assertion.
    LOG_INFO "PGPROBE sock $(ls -l /tmp/.s.PGSQL.* 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE listen $(ss -lnp 2>/dev/null | grep 5432 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    # /run ownership: proves whether the postgres user could mkdir /run/postgresql itself.
    LOG_INFO "PGPROBE run $(stat -c '%n %U:%G %a' /run 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "PGPROBE path = ${path_tag} ${path_note}" || true
    probe_done=$((probe_done + 1))

    # Only "every probe row printed" is asserted; the values are evidence, not verdicts.
    test "${probe_done}" -eq 10
    CHECK_RESULT $? 0 0 "probe loop did not finish (${probe_done}/10)"
}

function post_test() {
    # 唯一被允许的写目录：L3 下载的 rpm 必须清掉，避免污染下一次任务。
    rm -rf /tmp/pgprobe
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
