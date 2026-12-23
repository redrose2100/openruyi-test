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
# @Desc   : diag218v7 单机 dm-vdo 归属读数探针（取数，不判定）。
#           只取 /lib/modules/$(uname -r)/kernel/drivers/md/dm-vdo/dm-vdo.ko.xz
#           的包归属读数，用来判定 v6 `dnf -q repoquery --whatprovides
#           '*/dm-vdo.ko*'` 只回 debuginfo 包（linux-debuginfo 等三个）到底是
#           写法问题（通配把 debuginfo 里的 .ko 也匹配进来）还是真缺口（没有主包
#           提供），所以必须补 `rpm -qf` / `rpm -q --whatprovides` 这种精确路径
#           正读。每条读数一行 `DIAG218 <key> <value>`；每组原始输出整块落
#           LOG_INFO，带真实命令行与 rc。
# #############################################
#
# 只读边界：本套只跑 rpm -q* / rpm -qf / dnf -q repoquery 这类只读查询，
# 不 modprobe、不 dnf install、不写 /etc；一条命令都不改机器状态，也不建临时
# 目录，post_test 因而没有要删的东西（只留日志）。v6 实测单条
# `dnf -q repoquery` 可挂两分钟，所以每条读数都套 `timeout 180`，形态是
# `out=$(timeout 180 <cmd> 2>&1); rc=$?`，不把 stdout 丢进 head 之后扔掉：
# rc=124 时 timeout-180 与已经产生的 stdout 一起落读数，不丢弃、不重试。
#
# 子项依赖的命令在探针侧不存在时，整条 key 落 `UNAVAILABLE reason=<子项名>`；
# “命令能跑但输出为空”不算缺失，落 `rc=<n>`，不拿 none 掩盖。`rpm -qf` 的三种
# 结果分开记：回包全名 rc=0 记 `owned-by=<包全名> rc=0`；回
# `file ... is not owned by any package` rc=1 记 `not-owned rc=1`（有效读数，
# 若 dm-vdo.ko 落这一支就是真缺口）；无输出或探针侧没有 rpm 才记 UNAVAILABLE。
#
# `rpm -qa 'kernel*'` 全量排序打出（不 tail、不自己拼 kernel-<ver> 包名：拼错
# 会造“包不存在”的假结论），归属一律由 `rpm -q --whatprovides <模块文件>` 反查。
# repoquery 精确路径若回 `No matching packages`（或超时/空输出，即无法定论），
# 再兜一条 `--file '*dm-vdo.ko*'` 通配形态：两种写法一致才算定论，不一致就两种
# 都原样落读数，本套不下结论。

source "$OET_PATH/libs/locallibs/common_lib.sh"

EXECUTE_T=60m

DIAGV7_GROUP=""
DIAGV7_RAW=""
DIAGV7_OUT=""
DIAGV7_RC=0
DIAGV7_PARTS=""
DIAGV7_FAIL=""

# 读数清洗链只此一处：换行/制表压成分号、连续分号合并、按上限截断。
# emit 与 flatten 共用它，顺序不会再出现两处不一致（只有上限不同）。
function diag_clean() {
    local val=$1
    local max=$2
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-"${max}")
    clean=${clean#;}
    clean=${clean%;}
    printf '%s' "${clean}"
}

# 一条读数一行；多行值用 ; 连接，避免把日志切成多行 key。
function diag_emit() {
    local key=$1
    local val=$2
    local clean
    clean=$(diag_clean "${val}" 1500)
    if [ -z "${clean}" ]; then
        clean="UNAVAILABLE reason=empty-value"
    fi
    printf 'DIAG218 %s %s\n' "${key}" "${clean}"
}

# 多行原文压成一行读数用，保留原文不丢弃。
# 上限 1300：给单条读数里最长的一项（rpm -qa 'linux*' 这类清单）留到 key 行
# 1500 上限以内的空间，避免清单先被这一道卡到 1000 就悄悄少了几行。
function diag_flatten() {
    diag_clean "$1" 1300
}

# 跑一段 shell（允许管道/命令替换），结果放 DIAGV7_OUT / DIAGV7_RC，不改调用者状态。
function diag_cap() {
    DIAGV7_OUT=$(bash -c "$1" 2>&1)
    DIAGV7_RC=$?
}

# 整块原始输出进 LOG_INFO，带组号与真实命令行、rc。
function diag_raw_add() {
    printf -v DIAGV7_RAW '%s\n[diag218v7 %s raw] %s rc=%s\n%s' \
        "${DIAGV7_RAW}" "${DIAGV7_GROUP}" "$1" "$2" "$3"
}

# 开始一个新的 key：清空子项缓冲与失败标记。
function diag_key_begin() {
    DIAGV7_PARTS=""
    DIAGV7_FAIL=""
}

# 子项依赖的命令必须先在探针侧存在，否则整条 key 就是 UNAVAILABLE；
# 这样“被测命令报 command not found”仍是读数，不会被当成探针缺失。
function diag_need() {
    local cmd=$1
    local name=$2
    if command -v "${cmd}" >/dev/null 2>&1; then
        return 0
    fi
    [ -n "${DIAGV7_FAIL}" ] || DIAGV7_FAIL="${name}"
    return 1
}

function diag_piece_append() {
    local piece=$1
    if [ -z "${DIAGV7_PARTS}" ]; then
        DIAGV7_PARTS="${piece}"
    else
        DIAGV7_PARTS="${DIAGV7_PARTS} | ${piece}"
    fi
}

# 追加一个普通子项：取到就落原文，空输出落 rc=<n>；rc=124 是 timeout 到点，
# 把 timeout-180 原样标进读数，已产生的 stdout 一并保留。
function diag_part_add() {
    local name=$1
    local out=$2
    local rc=$3
    local clean
    local mark=""
    clean=$(diag_flatten "${out}")
    if [ "${rc}" -eq 124 ]; then
        mark=" timeout-180"
    fi
    if [ -z "${clean}" ]; then
        diag_piece_append "${name}:${mark} rc=${rc}"
    elif [ "${rc}" -ne 0 ]; then
        diag_piece_append "${name}: ${clean}${mark} rc=${rc}"
    else
        diag_piece_append "${name}: ${clean}"
    fi
}

# rpm -qf 三态：owned-by / not-owned / 缺失。rc=124 最先判、无论 stdout 是否为空
# 都落 timeout-180（超时留痕，不因空输出丢掉）；只有 rc≠124 且输出为空才算探针缺失。
function diag_qf_part() {
    local name=$1
    local out=$2
    local rc=$3
    local clean
    clean=$(diag_flatten "${out}")
    if [ "${rc}" -eq 124 ]; then
        diag_piece_append "${name}:${clean:+ ${clean}} timeout-180 rc=${rc}"
        return 0
    fi
    if [ -z "${clean}" ]; then
        [ -n "${DIAGV7_FAIL}" ] || DIAGV7_FAIL="${name}"
        return 1
    fi
    case "${clean}" in
    *"is not owned by any package"*)
        diag_piece_append "${name}: not-owned rc=${rc}: ${clean}"
        ;;
    *)
        if [ "${rc}" -eq 0 ]; then
            diag_piece_append "${name}: owned-by=${clean} rc=0"
        else
            diag_piece_append "${name}: rc=${rc}: ${clean}"
        fi
        ;;
    esac
    return 0
}

# 结束一个 key：有子项取不到就整条落 UNAVAILABLE reason=<子项名>，否则落全部子项原文。
function diag_key_end() {
    local key=$1
    if [ -n "${DIAGV7_FAIL}" ]; then
        diag_emit "${key}" "UNAVAILABLE reason=${DIAGV7_FAIL}"
    else
        diag_emit "${key}" "${DIAGV7_PARTS}"
    fi
}

# 一个普通子项：依赖命令在探针侧存在才取数；命令串自带 timeout 前缀。
# 子项名既是 UNAVAILABLE 的原因，也是读数里的标签，一处定义。
function diag_sub() {
    local need_cmd=$1
    local need_name=$2
    local cmd=$3
    if ! diag_need "${need_cmd}" "${need_name}"; then
        return 1
    fi
    diag_cap "${cmd}"
    diag_raw_add "${cmd}" "${DIAGV7_RC}" "${DIAGV7_OUT}"
    diag_part_add "${need_name}" "${DIAGV7_OUT}" "${DIAGV7_RC}"
    return 0
}

# 一个 rpm -qf 子项：三态分记。
function diag_qf_sub() {
    local need_cmd=$1
    local need_name=$2
    local cmd=$3
    if ! diag_need "${need_cmd}" "${need_name}"; then
        return 1
    fi
    diag_cap "${cmd}"
    diag_raw_add "${cmd}" "${DIAGV7_RC}" "${DIAGV7_OUT}"
    diag_qf_part "${need_name}" "${DIAGV7_OUT}" "${DIAGV7_RC}"
    return 0
}

# G1 VDO.owner：dm-vdo.ko.xz 的包归属——rpm 精确问询两种写法 + repoquery 两种
# 形态 + kernel 包全量清单 + 目录归属。
function diag_group_vdo() {
    local mod='/lib/modules/$(uname -r)/kernel/drivers/md/dm-vdo/dm-vdo.ko.xz'
    local rq_out=""
    local rq_rc=0
    local rq_fallback=0
    DIAGV7_GROUP=G1
    diag_key_begin

    diag_qf_sub rpm rpm-qf-dmvdo-ko \
        "timeout 180 rpm -qf ${mod} 2>&1"

    diag_sub rpm rpm-whatprovides-dmvdo-ko \
        "timeout 180 rpm -q --whatprovides ${mod} 2>&1"

    # 精确全路径、不用 */dm-vdo.ko* 通配：v6 的通配只回 debuginfo 包，正是待判的点。
    if diag_sub dnf repoquery-exact-path \
        "timeout 180 dnf -q repoquery --whatprovides --available ${mod} 2>&1"; then
        rq_out=${DIAGV7_OUT}
        rq_rc=${DIAGV7_RC}
        rq_fallback=0
        # 超时或空输出等于没给答案，不能算“精确写法已回答”。
        if [ "${rq_rc}" -eq 124 ] || [ -z "${rq_out}" ]; then
            rq_fallback=1
        else
            case "${rq_out}" in
            *"No matching packages"*|*"no matching packages"*)
                rq_fallback=1
                ;;
            esac
        fi
        if [ "${rq_fallback}" -eq 1 ]; then
            # 精确路径无包提供（或无法定论）：兜通配形态做交叉读数。
            diag_sub dnf repoquery-wildcard-fallback \
                "timeout 180 dnf -q repoquery --available --file '*dm-vdo.ko*' 2>&1"
        else
            diag_piece_append "repoquery-wildcard-fallback: not-run reason=exact-query-answered rc=${rq_rc}"
        fi
    fi

    # 不自己拼 kernel-<ver>：包名拼错会造“包不存在”的假结论，改为全量清单。
    diag_sub rpm rpm-qa-kernel \
        "set -o pipefail; timeout 180 rpm -qa 'kernel*' 2>&1 | sort"

    diag_qf_sub rpm rpm-qf-dir \
        "timeout 180 rpm -qf /lib/modules/$(uname -r)/kernel/drivers/md/dm-vdo/ 2>&1"

    LOG_INFO "${DIAGV7_RAW}"
    DIAGV7_RAW=""
    diag_key_end VDO.owner
}

# G2 HOST.id / HOST.kernelpkg：这台机器的身份读数，读数脱离机器就没有意义。
# linux 包名清单条数不可预知，与身份三项同处一行会顶到 cut -c1-1500，故单列
# 一个 key；两组读数都在同一个 [diag218v7 G2 raw] 块里留原文。
function diag_group_host() {
    DIAGV7_GROUP=G2
    diag_key_begin

    diag_sub grep os-release-id \
        "timeout 180 grep -E '^(ID|VERSION_ID)=' /etc/os-release 2>&1"

    diag_sub uname uname-r \
        "timeout 180 uname -r 2>&1"

    diag_sub rpm rpm-q-kernel \
        "timeout 180 rpm -q kernel 2>&1"

    diag_key_end HOST.id

    # 补 linux 包名读数（S5）：kernel 与 linux 两套包名并存，只读清单不拼名。
    # 先落总数再落清单：清单会被单子项 1300 上限截断，总数在才判得出“截断、不全”。
    diag_key_begin
    # pipefail 必须写在 bash -c 里面：管道在子 shell 里，写在外面管不到它，
    # rpm 一失败 wc 仍打 0、rc 仍 0，读数就变成假“0 个包”。
    diag_sub rpm linux-pkgs-total \
        "timeout 180 bash -c \"set -o pipefail; rpm -qa 'linux*' | wc -l\" 2>&1"

    diag_sub rpm rpm-qa-linux \
        "set -o pipefail; timeout 180 rpm -qa 'linux*' 2>&1 | sort"

    diag_sub rpm rpm-q-linux \
        "timeout 180 rpm -q linux 2>&1"

    diag_key_end HOST.kernelpkg

    LOG_INFO "${DIAGV7_RAW}"
    DIAGV7_RAW=""
}

# G3 SHADOW.owner：235 侧不再为 chpasswd/shadow 归属单起任务，本组是这行读数的
# 唯一来源，必须真的跑出来；跑不出来就落 UNAVAILABLE，不许用已知值补齐。
function diag_group_shadow() {
    DIAGV7_GROUP=G3
    diag_key_begin

    diag_sub bash command-v-chpasswd \
        "timeout 180 bash -c 'command -v chpasswd' 2>&1"

    # chpasswd 不存在时先判空：否则命令行退化成 `rpm -qf ""`，会被记成
    # “not-owned”，把“命令缺失”伪装成“文件不属任何包”。
    diag_qf_sub rpm rpm-qf-chpasswd \
        "p=\$(command -v chpasswd); if [ -z \"\$p\" ]; then printf 'chpasswd-not-found rc=1\n'; exit 1; fi; timeout 180 rpm -qf \"\$p\" 2>&1"

    diag_sub rpm rpm-q-shadow \
        "timeout 180 rpm -q shadow shadow-utils 2>&1"

    diag_qf_sub rpm rpm-qf-login-defs \
        "timeout 180 rpm -qf /etc/login.defs 2>&1"

    LOG_INFO "${DIAGV7_RAW}"
    DIAGV7_RAW=""
    diag_key_end SHADOW.owner
}

function run_test() {
    LOG_INFO "Start diag218v7 collection."
    diag_group_vdo
    diag_group_host
    diag_group_shadow
    LOG_INFO "Finish diag218v7 collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 本套不建临时目录、不装包、不写文件，没有要删的对象；这里只留轨迹。
    LOG_INFO "diag218v7 is read-only, nothing to remove."
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
