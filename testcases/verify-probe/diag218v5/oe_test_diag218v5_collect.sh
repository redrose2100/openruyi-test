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
# @Desc   : diag218v5 六组归因读数探针（只读取数，不判定、不改产品配置）
#           每条读数一行 `DIAG218 <key> <value>`；每组原始多行输出整块落 LOG_INFO。
# #############################################
#
# 执行顺序固定：G1 DIFF -> G3 MANDB -> G4 MOD -> G5 KDUMP -> G2 NETTOOLS -> G6 DUMMY。
# G5 与 G2 各装一个包（kexec-tools、net-tools），G6 建删 or-dummy0；除这三处外不写机器。
# G2 必须排在 G6 之前：G6 的 ifconfig 来自 net-tools，G2 失败时 G6 会落 ifconfig-missing。
#
# 单条命令失败不中断：读数落 `UNAVAILABLE reason=...` 或原始错误输出，继续跑下一组；
# run_test 恒返回 0，用例结果恒 0（只读取数套）。

source "$OET_PATH/libs/locallibs/common_lib.sh"

EXECUTE_T=60m

DIAGV5_OUT=""
DIAGV5_RC=0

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

# 跑一段 shell（允许管道/命令替换），结果放 DIAGV5_OUT / DIAGV5_RC，不改调用者状态。
function diag_cap() {
    DIAGV5_OUT=$(bash -c "$1" 2>&1)
    DIAGV5_RC=$?
}

# 通用落值规则：取不到就落原因，取到就落原文；非零返回码附在原文末尾。
function diag_verdict() {
    local key=$1
    local out=$2
    local rc=$3
    case "${out}" in
        *"command not found"*)
            diag_emit "${key}" "UNAVAILABLE reason=command-not-found"
            ;;
        "")
            diag_emit "${key}" "UNAVAILABLE reason=no-output rc=${rc}"
            ;;
        *)
            if [ "${rc}" -ne 0 ]; then
                diag_emit "${key}" "${out} rc=${rc}"
            else
                diag_emit "${key}" "${out}"
            fi
            ;;
    esac
}

# 先落全量输出再在本地过滤：生产者失败时错误不会被过滤器吞掉，
# “没有命中”只在生产者成功后成立，不会把命令缺失伪装成 none。
function diag_filtered() {
    local key=$1
    local pattern=$2
    local out=$3
    local rc=$4
    local label=$5
    local hit
    hit=$(printf '%s\n' "${out}" | grep -i -- "${pattern}")
    if [ -n "${hit}" ]; then
        diag_emit "${key}" "${hit}"
    elif [ "${rc}" -ne 0 ]; then
        diag_emit "${key}" "UNAVAILABLE reason=${label}-failed:rc=${rc}:${out}"
    else
        diag_emit "${key}" none
    fi
}

# 空输出时至少留下返回码，便于区分“成功但无输出”和“失败且无输出”。
function diag_part() {
    local out=$1
    local rc=$2
    if [ -z "${out}" ]; then
        printf 'rc=%s' "${rc}"
    else
        printf '%s' "${out}"
    fi
}

# G1 DIFF：bzdiff/zdiff 报 diff: command not found，是缺 diffutils 还是包未声明 Requires。
function diag_group_diff() {
    local out1 out2 rc1 rc2
    diag_cap 'rpm -q diffutils bzip2 gzip 2>&1'
    out1=${DIAGV5_OUT}
    rc1=${DIAGV5_RC}
    diag_cap 'rpm -qR bzip2 gzip 2>&1'
    out2=${DIAGV5_OUT}
    rc2=${DIAGV5_RC}
    LOG_INFO "[diag218v5 G1 raw] rpm -q diffutils bzip2 gzip rc=${rc1}
${out1}
[diag218v5 G1 raw] rpm -qR bzip2 gzip rc=${rc2}
${out2}"
    diag_verdict DIFF.rpms "${out1}" "${rc1}"
    diag_filtered DIFF.requires diff "${out2}" "${rc2}" rpm-query
}

# G3 MANDB：mandb 是否存在、版本、索引库、能否重建、accessdb 末两行。
function diag_group_mandb() {
    local raw=""
    diag_cap 'command -v mandb 2>&1 || echo none'
    raw="${raw}[diag218v5 G3 raw] command -v mandb rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MANDB.command "${DIAGV5_OUT}" "${DIAGV5_RC}"

    diag_cap 'mandb --version 2>&1 | head -1'
    raw="${raw}
[diag218v5 G3 raw] mandb --version | head -1 rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MANDB.version "${DIAGV5_OUT}" "${DIAGV5_RC}"

    diag_cap 'ls -l /var/cache/man/index.db 2>&1'
    raw="${raw}
[diag218v5 G3 raw] ls -l /var/cache/man/index.db rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MANDB.indexdb "${DIAGV5_OUT}" "${DIAGV5_RC}"

    diag_cap '/usr/bin/mandb 2>&1 | tail -3'
    raw="${raw}
[diag218v5 G3 raw] /usr/bin/mandb | tail -3 rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MANDB.run "${DIAGV5_OUT}" "${DIAGV5_RC}"

    diag_cap 'accessdb --debug 2>&1 | tail -2'
    raw="${raw}
[diag218v5 G3 raw] accessdb --debug | tail -2 rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MANDB.accessdb "${DIAGV5_OUT}" "${DIAGV5_RC}"
    LOG_INFO "${raw}"
}

# G4 MOD：nfnetlink 的模块信息、内核 config 三处退路、模块文件是否在产物里。
function diag_group_mod() {
    local raw krel cand out rc hit grc res size
    krel=$(uname -r 2>&1)
    raw="[diag218v5 G4 raw] uname -r
${krel}"

    diag_cap 'modinfo nfnetlink 2>&1 | head -3'
    raw="${raw}
[diag218v5 G4 raw] modinfo nfnetlink | head -3 rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict MOD.info "${DIAGV5_OUT}" "${DIAGV5_RC}"

    res=""
    for cand in "/boot/config-${krel}" "/proc/config.gz" "/usr/lib/modules/${krel}/config"; do
        if [ "${cand}" = "/proc/config.gz" ]; then
            [ -e "${cand}" ] || continue
            if ! command -v zcat >/dev/null 2>&1; then
                res="${cand} :: UNAVAILABLE reason=zcat-missing"
                break
            fi
            out=$(zcat "${cand}" 2>&1)
            rc=$?
            raw="${raw}
[diag218v5 G4 raw] zcat ${cand} rc=${rc}"
            if [ "${rc}" -ne 0 ]; then
                res="${cand} :: UNAVAILABLE reason=read-failed:rc=${rc}"
                break
            fi
            hit=$(printf '%s\n' "${out}" | grep -i CONFIG_NFNETLINK)
            res="${cand} :: ${hit:-none}"
            break
        fi
        [ -s "${cand}" ] || continue
        size=$(wc -c < "${cand}")
        out=$(grep -i CONFIG_NFNETLINK "${cand}" 2>&1)
        grc=$?
        raw="${raw}
[diag218v5 G4 raw] grep -i CONFIG_NFNETLINK ${cand} size=${size} rc=${grc}
${out}"
        if [ "${grc}" -gt 1 ]; then
            res="${cand} :: UNAVAILABLE reason=read-failed:rc=${grc}"
            break
        fi
        if [ "${grc}" -ne 0 ]; then
            out=""
        fi
        res="${cand} :: ${out:-none}"
        break
    done
    if [ -z "${res}" ]; then
        res="UNAVAILABLE reason=config-not-packaged"
    fi
    diag_emit MOD.config "${res}"

    diag_cap 'ls /lib/modules/$(uname -r)/kernel/net/netfilter/ 2>&1'
    raw="${raw}
[diag218v5 G4 raw] ls /lib/modules/\$(uname -r)/kernel/net/netfilter/ rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_filtered MOD.module_files nfnetlink "${DIAGV5_OUT}" "${DIAGV5_RC}" ls
    LOG_INFO "${raw}"
}

# G5 KDUMP：先装 kexec-tools（会改机器状态），再取包、包内 unit、unit 文件。
function diag_group_kdump() {
    local raw inst_rc inst_out ql_out ql_rc n
    diag_cap 'dnf -y install kexec-tools 2>&1'
    inst_out=${DIAGV5_OUT}
    inst_rc=${DIAGV5_RC}
    raw="[diag218v5 G5 raw] dnf -y install kexec-tools rc=${inst_rc}
${inst_out}"
    diag_emit KDUMP.rpm.install "rc=${inst_rc}"

    diag_cap 'rpm -q kexec-tools 2>&1'
    raw="${raw}
[diag218v5 G5 raw] rpm -q kexec-tools rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_verdict KDUMP.rpm "${DIAGV5_OUT}" "${DIAGV5_RC}"

    diag_cap 'rpm -ql kexec-tools 2>&1'
    ql_out=${DIAGV5_OUT}
    ql_rc=${DIAGV5_RC}
    raw="${raw}
[diag218v5 G5 raw] rpm -ql kexec-tools rc=${ql_rc}
${ql_out}"
    if [ "${ql_rc}" -ne 0 ]; then
        diag_emit KDUMP.units_in_pkg "UNAVAILABLE reason=rpm-ql-failed:rc=${ql_rc}:${ql_out}"
    else
        n=$(printf '%s\n' "${ql_out}" | grep -c 'kdump.service')
        diag_emit KDUMP.units_in_pkg "${n}"
    fi

    diag_cap 'systemctl list-unit-files 2>&1'
    raw="${raw}
[diag218v5 G5 raw] systemctl list-unit-files rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    diag_filtered KDUMP.unitfiles kdump "${DIAGV5_OUT}" "${DIAGV5_RC}" systemctl
    LOG_INFO "${raw}"
}

# G2 NETTOOLS：装 net-tools（会改机器状态），取 dnf 末 5 行与 netstat 的 provide。
function diag_group_nettools() {
    local raw full dnf_out dnf_rc prov_out prov_full prov_rc
    diag_cap 'dnf -y install net-tools 2>&1'
    full=${DIAGV5_OUT}
    dnf_rc=${DIAGV5_RC}
    dnf_out=$(printf '%s\n' "${full}" | tail -5)
    raw="[diag218v5 G2 raw] dnf -y install net-tools rc=${dnf_rc}
${full}"
    diag_verdict NETTOOLS.dnf "${dnf_out}" "${dnf_rc}"

    diag_cap "dnf -q repoquery --whatprovides '*/bin/netstat' 2>&1"
    prov_full=${DIAGV5_OUT}
    prov_rc=${DIAGV5_RC}
    prov_out=$(printf '%s\n' "${prov_full}" | head -3)
    raw="${raw}
[diag218v5 G2 raw] dnf -q repoquery --whatprovides '*/bin/netstat' | head -3 rc=${prov_rc}
${prov_out}"
    if [ -n "${prov_out}" ]; then
        diag_emit NETTOOLS.provides "${prov_out}"
    elif [ "${prov_rc}" -ne 0 ]; then
        diag_emit NETTOOLS.provides "UNAVAILABLE reason=repoquery-failed:rc=${prov_rc}:${prov_full}"
    else
        diag_emit NETTOOLS.provides none
    fi
    LOG_INFO "${raw}"
}

# G6 DUMMY：先证明 ifconfig 从哪来；取不到就只落 state=ifconfig-missing 与 cleanup。
# 五条输出按 add/up/show/ifconfig/del 顺序用 ' | ' 连接；空输出落 rc=<n>。
function diag_group_dummy() {
    local raw ifc_out ifc_rc p1 p2 p3 p4 p5 del_rc
    diag_cap 'command -v ifconfig 2>&1'
    ifc_out=${DIAGV5_OUT}
    ifc_rc=${DIAGV5_RC}
    raw="[diag218v5 G6 raw] command -v ifconfig rc=${ifc_rc}
${ifc_out}"
    diag_verdict DUMMY.ifconfig_source "${ifc_out}" "${ifc_rc}"

    if [ -z "${ifc_out}" ] || [ "${ifc_rc}" -ne 0 ]; then
        del_rc=0
        diag_emit DUMMY.state "UNAVAILABLE reason=ifconfig-missing"
        if ip link show or-dummy0 >/dev/null 2>&1; then
            diag_cap 'ip link del or-dummy0 2>&1'
            del_rc=${DIAGV5_RC}
            raw="${raw}
[diag218v5 G6 raw] leftover or-dummy0 removed rc=${del_rc}"
        fi
        LOG_INFO "${raw}"
        diag_emit DUMMY.cleanup "rc=${del_rc}"
        return 0
    fi

    diag_cap 'ip link add or-dummy0 type dummy 2>&1'
    p1=$(diag_part "${DIAGV5_OUT}" "${DIAGV5_RC}")
    raw="${raw}
[diag218v5 G6 raw] ip link add or-dummy0 type dummy rc=${DIAGV5_RC}
${DIAGV5_OUT}"

    diag_cap 'ip link set or-dummy0 up 2>&1'
    p2=$(diag_part "${DIAGV5_OUT}" "${DIAGV5_RC}")
    raw="${raw}
[diag218v5 G6 raw] ip link set or-dummy0 up rc=${DIAGV5_RC}
${DIAGV5_OUT}"

    diag_cap 'ip -o link show or-dummy0 2>&1'
    p3=$(diag_part "${DIAGV5_OUT}" "${DIAGV5_RC}")
    raw="${raw}
[diag218v5 G6 raw] ip -o link show or-dummy0 rc=${DIAGV5_RC}
${DIAGV5_OUT}"

    diag_cap 'ifconfig or-dummy0 2>&1'
    p4=$(diag_part "${DIAGV5_OUT}" "${DIAGV5_RC}")
    raw="${raw}
[diag218v5 G6 raw] ifconfig or-dummy0 rc=${DIAGV5_RC}
${DIAGV5_OUT}"

    diag_cap 'ip link del or-dummy0 2>&1'
    p5=$(diag_part "${DIAGV5_OUT}" "${DIAGV5_RC}")
    del_rc=${DIAGV5_RC}
    raw="${raw}
[diag218v5 G6 raw] ip link del or-dummy0 rc=${DIAGV5_RC}
${DIAGV5_OUT}"
    LOG_INFO "${raw}"

    diag_emit DUMMY.state "${p1} | ${p2} | ${p3} | ${p4} | ${p5}"
    diag_emit DUMMY.cleanup "rc=${del_rc}"
}

function run_test() {
    LOG_INFO "Start diag218v5 collection."
    diag_group_diff
    diag_group_mandb
    diag_group_mod
    diag_group_kdump
    diag_group_nettools
    diag_group_dummy
    LOG_INFO "Finish diag218v5 collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # G6 已在组内删除并落 DUMMY.cleanup；这里只兜底，防止中断留下同名网卡。
    ip link del or-dummy0 >/dev/null 2>&1
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
