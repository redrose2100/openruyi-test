#!/usr/bin/bash

# Copyright (c) 2026 openRuyi test team. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
# You may obtain a copy of Mulan PSL v2 at:
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Desc   : diag218v6 单机三键归因读数探针（取数，不判定）。
#           每条读数一行 `DIAG218 <key> <value>`；每组原始输出整块落 LOG_INFO。
# #############################################
#
# 三个 key 的所有子项都要取：子项依赖的命令不存在时，整条 key 落
# `UNAVAILABLE reason=<子项名>`；“命令能跑但输出为空”不算缺失，落 `rc=<n>`，
# 不用 none 掩盖，也不把被测命令自己的报错误当成探针缺失。
#
# DIFF.pkg 顺序固定：先证明 diff 缺失时同一 bzdiff 命令报错，装上 diffutils 后
# 同一命令通过——只跑报错不能证明是 diffutils 缺失，装上后通过才算正对照。
#
# 写动作只有两处：本用例自建临时目录（post_test 删净），以及 DIFF.pkg 里
# `dnf -y install diffutils` 这一条有意安装。其余全是只读取数。

source "$OET_PATH/libs/locallibs/common_lib.sh"

EXECUTE_T=60m

DIAGV6_OUT=""
DIAGV6_RC=0
DIAGV6_TMP=""
DIAGV6_PARTS=""
DIAGV6_FAIL=""

# 一条读数一行；多行值用 ; 连接，避免把日志切成多行 key。
function diag_emit() {
    local key=$1
    local val=$2
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-1500)
    clean=${clean#;}
    clean=${clean%;}
    if [ -z "${clean}" ]; then
        clean="UNAVAILABLE reason=empty-value"
    fi
    printf 'DIAG218 %s %s\n' "${key}" "${clean}"
}

# 跑一段 shell（允许管道/命令替换），结果放 DIAGV6_OUT / DIAGV6_RC，不改调用者状态。
function diag_cap() {
    DIAGV6_OUT=$(bash -c "$1" 2>&1)
    DIAGV6_RC=$?
}

# 开始一个新的 key：清空子项缓冲与失败标记。
function diag_key_begin() {
    DIAGV6_PARTS=""
    DIAGV6_FAIL=""
}

# 子项依赖的命令必须先在探针侧存在，否则整条 key 就是 UNAVAILABLE；
# 这样“被测命令报 command not found”仍是读数，不会被当成探针缺失。
function diag_need() {
    local cmd=$1
    local name=$2
    if command -v "${cmd}" >/dev/null 2>&1; then
        return 0
    fi
    [ -n "${DIAGV6_FAIL}" ] || DIAGV6_FAIL="${name}"
    return 1
}

# 追加一个子项：取到就落原文，空输出落 rc=<n>，非零返回码附在原文末尾。
function diag_part_add() {
    local name=$1
    local out=$2
    local rc=$3
    local piece
    if [ -z "${out}" ]; then
        piece="${name}: rc=${rc}"
    elif [ "${rc}" -ne 0 ]; then
        piece="${name}: ${out} rc=${rc}"
    else
        piece="${name}: ${out}"
    fi
    if [ -z "${DIAGV6_PARTS}" ]; then
        DIAGV6_PARTS="${piece}"
    else
        DIAGV6_PARTS="${DIAGV6_PARTS} | ${piece}"
    fi
}

# 结束一个 key：有子项取不到就整条落 UNAVAILABLE reason=<子项名>，否则落全部子项原文。
function diag_key_end() {
    local key=$1
    if [ -n "${DIAGV6_FAIL}" ]; then
        diag_emit "${key}" "UNAVAILABLE reason=${DIAGV6_FAIL}"
    else
        diag_emit "${key}" "${DIAGV6_PARTS}"
    fi
}

# 自建两个内容相同的 .bz2：不得依赖外网或外部素材，只用本机 bzip2。
function diag_make_bz2_pair() {
    local t=${DIAGV6_TMP}
    printf 'diag218v6 positive control line 1\n' > "${t}/a"
    printf 'diag218v6 positive control line 1\n' > "${t}/b"
    ( cd "${t}" && bzip2 -kf a b ) 2>&1
}

# G1 VDO.file：dm-vdo / kvdo 的模块文件、模块信息、rpm 与 repoquery 归属。
function diag_group_vdo() {
    local raw
    diag_key_begin

    # 全目录清单只进 raw：目录不存在时错误在这里可见，key 里只留 grep 结果。
    diag_cap 'ls -l /lib/modules/$(uname -r)/kernel/drivers/md/ 2>&1'
    raw="[diag218v6 G1 raw] ls -l /lib/modules/\$(uname -r)/kernel/drivers/md/ rc=${DIAGV6_RC}
${DIAGV6_OUT}"

    diag_cap 'ls -l /lib/modules/$(uname -r)/kernel/drivers/md/ 2>&1 | grep -i vdo'
    raw="${raw}
[diag218v6 G1 raw] ls -l /lib/modules/\$(uname -r)/kernel/drivers/md/ | grep -i vdo rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need grep ls-md-vdo; then
        diag_part_add ls-md-vdo "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap 'modinfo dm-vdo 2>&1 | head -3'
    raw="${raw}
[diag218v6 G1 raw] modinfo dm-vdo | head -3 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need modinfo modinfo-dm-vdo; then
        diag_part_add modinfo-dm-vdo "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap 'rpm -q kmod-dm-vdo kmod-kvdo'
    raw="${raw}
[diag218v6 G1 raw] rpm -q kmod-dm-vdo kmod-kvdo rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need rpm rpm-kmod-dm-vdo-kvdo; then
        diag_part_add rpm-kmod-dm-vdo-kvdo "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap "dnf -q repoquery --whatprovides '*/dm-vdo.ko*' 2>&1 | head -3"
    raw="${raw}
[diag218v6 G1 raw] dnf -q repoquery --whatprovides '*/dm-vdo.ko*' | head -3 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need dnf repoquery-dm-vdo; then
        diag_part_add repoquery-dm-vdo "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap "dnf -q repoquery --whatprovides '*/kvdo.ko*' 2>&1 | head -3"
    raw="${raw}
[diag218v6 G1 raw] dnf -q repoquery --whatprovides '*/kvdo.ko*' | head -3 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need dnf repoquery-kvdo; then
        diag_part_add repoquery-kvdo "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    LOG_INFO "${raw}"
    diag_key_end VDO.file
}

# G2 IFCONFIG.provider：ifconfig 的属主包、provides、net-tools 包信息。
function diag_group_ifconfig() {
    local raw
    diag_key_begin

    diag_cap 'rpm -qf /usr/sbin/ifconfig 2>&1'
    raw="[diag218v6 G2 raw] rpm -qf /usr/sbin/ifconfig rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need rpm rpm-qf-ifconfig; then
        diag_part_add rpm-qf-ifconfig "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap 'dnf -q repoquery --whatprovides ifconfig 2>&1 | head -3'
    raw="${raw}
[diag218v6 G2 raw] dnf -q repoquery --whatprovides ifconfig | head -3 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need dnf repoquery-ifconfig; then
        diag_part_add repoquery-ifconfig "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    diag_cap 'dnf -q info net-tools 2>&1 | head -5'
    raw="${raw}
[diag218v6 G2 raw] dnf -q info net-tools | head -5 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    if diag_need dnf dnf-info-net-tools; then
        diag_part_add dnf-info-net-tools "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    LOG_INFO "${raw}"
    diag_key_end IFCONFIG.provider
}

# G3 DIFF.pkg：diff 缺失态报错 -> 装 diffutils -> rpm 确认 -> 同一命令通过。
function diag_group_diff() {
    local raw
    diag_key_begin

    diag_cap 'command -v diff 2>&1'
    raw="[diag218v6 G3 raw] command -v diff rc=${DIAGV6_RC}
${DIAGV6_OUT}"
    # diff 缺失正是要取的现象，不是探针缺失：空输出落真实 rc。
    diag_part_add command-v-diff "${DIAGV6_OUT}" "${DIAGV6_RC}"

    # 两个自建文本 + 本机 bzip2；bz2 造不出来就没有正对照，直接记原因。
    if [ -z "${DIAGV6_TMP}" ]; then
        [ -n "${DIAGV6_FAIL}" ] || DIAGV6_FAIL="mktemp-tmpdir"
        raw="${raw}
[diag218v6 G3 raw] self-made bz2 skipped: tmp unavailable"
    elif diag_need bzip2 bzip2-selfmade-bz2; then
        DIAGV6_OUT=$(diag_make_bz2_pair 2>&1)
        DIAGV6_RC=$?
        raw="${raw}
[diag218v6 G3 raw] bzip2 -kf a b in ${DIAGV6_TMP} rc=${DIAGV6_RC}
${DIAGV6_OUT}"
        if [ "${DIAGV6_RC}" -ne 0 ]; then
            [ -n "${DIAGV6_FAIL}" ] || DIAGV6_FAIL="bzip2-selfmade-bz2"
        fi
    else
        raw="${raw}
[diag218v6 G3 raw] self-made bz2 skipped: bzip2 missing"
    fi

    if [ -n "${DIAGV6_TMP}" ] && diag_need bzdiff bzdiff-before-install; then
        diag_cap 'cd "${DIAGV6_TMP}" && bzdiff a.bz2 b.bz2 2>&1'
        raw="${raw}
[diag218v6 G3 raw] bzdiff a.bz2 b.bz2 (before install) rc=${DIAGV6_RC}
${DIAGV6_OUT}"
        diag_part_add bzdiff-before-install "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    if diag_need dnf dnf-install-diffutils; then
        diag_cap 'dnf -y install diffutils 2>&1 | tail -5'
        raw="${raw}
[diag218v6 G3 raw] dnf -y install diffutils | tail -5 rc=${DIAGV6_RC}
${DIAGV6_OUT}"
        diag_part_add dnf-install-diffutils "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    if diag_need rpm rpm-q-diffutils; then
        diag_cap 'rpm -q diffutils 2>&1'
        raw="${raw}
[diag218v6 G3 raw] rpm -q diffutils rc=${DIAGV6_RC}
${DIAGV6_OUT}"
        diag_part_add rpm-q-diffutils "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    if [ -n "${DIAGV6_TMP}" ] && diag_need bzdiff bzdiff-after-install; then
        diag_cap 'cd "${DIAGV6_TMP}" && bzdiff a.bz2 b.bz2 2>&1'
        raw="${raw}
[diag218v6 G3 raw] bzdiff a.bz2 b.bz2 (after install) rc=${DIAGV6_RC}
${DIAGV6_OUT}"
        diag_part_add bzdiff-after-install "${DIAGV6_OUT}" "${DIAGV6_RC}"
    fi

    LOG_INFO "${raw}"
    diag_key_end DIFF.pkg
}

function run_test() {
    LOG_INFO "Start diag218v6 collection."
    export DIAGV6_TMP
    DIAGV6_TMP=$(mktemp -d /tmp/diag218v6.XXXXXX 2>&1)
    if [ ! -d "${DIAGV6_TMP}" ]; then
        LOG_WARN "mktemp failed, diffutils positive control incomplete: ${DIAGV6_TMP}"
        DIAGV6_TMP=""
    fi
    diag_group_vdo
    diag_group_ifconfig
    diag_group_diff
    LOG_INFO "Finish diag218v6 collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 只清本用例自建对象；diffutils 是有意安装，保留在机器上（报告里说明）。
    if [ -n "${DIAGV6_TMP}" ]; then
        rm -rf "${DIAGV6_TMP}"
        LOG_INFO "removed ${DIAGV6_TMP}"
    fi
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
