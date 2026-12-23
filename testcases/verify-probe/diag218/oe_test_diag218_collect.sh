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
# @Author    :   redrose2100
# @Date      :   2026/12/23
# @License   :   Mulan PSL v2
# @Desc      :   Task 218 待证 24 例的诊断读数采集器 v2（装包前置 + 多机取值 + RTC 对比）
# #############################################
#
# v1（task 224 / run 290520，单机 24 例读数）有 14 例不可答：主因是只读不装包，
# 其次是取值机位置错。v2 分两段执行，产物仍是同一个 `DIAG218 <key> <value>` 行格式：
#
#   第一段 diag_install_phase：按被探用例脚本自己的 DNF_INSTALL 实参装包，包清单逐条
#   带出处注释；同一「节点 + 包集」只真装一次，重复条目落 reused 记录；装包失败落
#   `UNAVAILABLE reason=install-failed:<pkg>:<rc>`，不静默。
#
#   第二段 diag_collect_phase：同一批读数。C18/C21 的读数在 node2 上取，C24 的在 node4
#   上取——v1 都在 node1 取，读到的是错的机器。因此 suite2cases 里声明的机器数从 1 升到 4。
#
#   C18（nfs 导出）与 C24（ipvs on firewalld）的现场——/etc/exports 的允许列表、
#   /tmp/result_curl1.txt 与 10.0.0.54 所在的第二张网卡——都是被探用例运行时自己写出来的。
#   新机上这些必然为空 / path-not-found，读出来不构成证据。v2 不再假装能取，这两例只落
#   一条 `C18.unsupported` / `C24.unsupported` `reason=case-produced-state`，现场改由 218
#   复跑在 case 的 post_test 里抓。
#
# 仍然只取数：不判断 pass/fail、不启停被探服务、不改配置。唯一的写动作是 C16 按用例
# 原文创建 TestA/TestB 两个探针 unit、C10 在 127.0.0.1 起一个本地 http 服务，两者都在
# 读数结束后删掉（unit 文件原本存在时先备份再还原）。进程结束码恒为 0。
#
# 取不到读数时统一输出 `DIAG218 <key> UNAVAILABLE reason=<一句话>`；前缀 path-not-found /
# command-not-found / no-output / node-address-missing 便于 grep 归类。
#
# 键位相对 v1 的变化：C16 增加 unit 存在性证明与 start_rc；C21 的键带 node2 段，C18/C24
# 只留 node2/node4 的 identity 并各加一条 unsupported；v1 的 C25.networkd_* 实为 §A 待证项
# （§C 只到 C24），改名 A3.networkd_*，C25 让给新增的 RTC 对比读数。
#
# 刻意不 source libs/locallibs/common_lib.sh：
#   1) 该库在 source 时会执行 `python3 --version`，把版本号打到标准输出，
#      而本文件的输出契约是「每一行都是 DIAG218 ...」；
#   2) 其 main() 在缺 expect 时会执行 dnf install，与「第二段只读」的边界冲突。
# 远程取值直接用 python3 libs/locallibs/ssh_cmd.py（P_SSH_CMD 的实现），装包直接用
# libs/locallibs/rpm_manage.py（DNF_INSTALL 的实现），不另造一套约定。

EXECUTE_T=60m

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

# 简单命令（无管道）：diag_cmd <key> <cmd> [args...]
function diag_cmd() {
    local key=$1
    shift
    local out rc
    out=$("$@" 2>&1)
    rc=$?
    diag_verdict "${key}" "${out}" "${rc}"
}

# 需要 shell 语法的读数（管道/循环/多命令）：整段交给 bash -c，仍统一 2>&1
function diag_pipe() {
    local key=$1
    local pipeline=$2
    local out rc
    out=$(bash -c "${pipeline}" 2>&1)
    rc=$?
    diag_verdict "${key}" "${out}" "${rc}"
}

# 同上，但「查到了 0 条」是有效读数（grep/ps 无匹配），输出 none 而不是 UNAVAILABLE
function diag_pipe_or_none() {
    local key=$1
    local pipeline=$2
    local out rc
    out=$(bash -c "${pipeline}" 2>&1)
    rc=$?
    if [ -z "${out}" ]; then
        diag_emit "${key}" "none rc=${rc}"
    else
        diag_verdict "${key}" "${out}" "${rc}"
    fi
}

# 文件是否存在 + 大小 + mtime
function diag_stat() {
    local key=$1
    local path=$2
    local out
    if [ -e "${path}" ]; then
        out=$(stat -c 'size=%s mtime=%y' -- "${path}" 2>&1)
        diag_emit "${key}" "exists=yes ${out}"
    else
        diag_emit "${key}" "UNAVAILABLE reason=path-not-found:${path}"
    fi
}

# 在若干文件/目录里 grep 一个扩展正则；全部路径都不存在时才是 UNAVAILABLE
function diag_grep() {
    local key=$1
    local pattern=$2
    shift 2
    local f part
    local collected=""
    local readable=0
    for f in "$@"; do
        if [ -e "${f}" ]; then
            readable=1
            part=$(LC_ALL=C grep -rnE -- "${pattern}" "${f}" 2>&1)
            if [ -n "${part}" ]; then
                collected="${collected}${f}:${part};"
            fi
        fi
    done
    if [ "${readable}" -eq 0 ]; then
        diag_emit "${key}" "UNAVAILABLE reason=path-not-found:$*"
    elif [ -z "${collected}" ]; then
        diag_emit "${key}" "none"
    else
        diag_emit "${key}" "${collected}"
    fi
}

# 命中行数（0 也算读数，不当成取不到）
function diag_count() {
    local key=$1
    local pattern=$2
    local path=$3
    local n
    if [ ! -f "${path}" ]; then
        diag_emit "${key}" "UNAVAILABLE reason=path-not-found:${path}"
    else
        n=$(LC_ALL=C grep -cE -- "${pattern}" "${path}" 2>&1)
        diag_emit "${key}" "count=${n}"
    fi
}

# 节点是否就在本机：node 1 恒为本地；NODE<N>_LOCALTION=local 的节点也按本机跑。
function diag_node_local() {
    local node=$1
    local loc
    [ "${node}" = "1" ] && return 0
    eval "loc=\${NODE${node}_LOCALTION-}"
    [ "${loc}" = "local" ]
}

function diag_node_ip() {
    local node=$1
    local ip
    eval "ip=\${NODE${node}_IPV4-}"
    printf '%s' "${ip}"
}

# 在指定节点上跑一段 shell（管道/循环/多命令），仍统一 2>&1。
# 远端走仓库自带的 ssh_cmd.py（P_SSH_CMD 的实现），命令内嵌 timeout 兜住挂死；
# 节点地址变量没注入时输出 UNAVAILABLE，而不是把 ssh 的空地址错误当读数。
function diag_node_pipe() {
    local key=$1
    local node=$2
    local pipeline=$3
    local out rc ip quoted
    if diag_node_local "${node}"; then
        out=$(timeout 120 bash -c "${pipeline}" 2>&1)
        rc=$?
        diag_verdict "${key}" "${out}" "${rc}"
        return 0
    fi
    ip=$(diag_node_ip "${node}")
    if [ -z "${ip}" ]; then
        diag_emit "${key}" "UNAVAILABLE reason=node-address-missing:node${node}"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        diag_emit "${key}" "UNAVAILABLE reason=command-not-found:python3"
        return 0
    fi
    quoted=$(printf '%q' "${pipeline}")
    out=$(timeout 180 python3 "${OET_PATH}/libs/locallibs/ssh_cmd.py" \
        --node "${node}" --timeout 30 \
        --cmd "timeout 100 bash -c ${quoted}" 2>&1)
    rc=$?
    diag_verdict "${key}" "${out}" "${rc}"
}

# 走仓库的 rpm_manage.py（DNF_INSTALL 的实现）：内含每机一次的 dnf makecache 刷新、
# 非 root 提权、缺包 255 / 安装冲突 247 的语义。这里只报 rc 与末段输出，不做解释。
function diag_rpm_install() {
    local key=$1
    local node=$2
    local pkgs=$3
    local out rc tail_out
    out=$(timeout 1500 python3 "${OET_PATH}/libs/locallibs/rpm_manage.py" install \
        --node "${node}" --pkgs "${pkgs}" 2>&1)
    rc=$?
    tail_out=$(printf '%s' "${out}" | tail -n 3)
    diag_emit "${key}" "node=${node} rc=${rc} pkgs=${pkgs} out=${tail_out}"
    return "${rc}"
}

# rsyslog 前置（v3）：/var/log/messages、imjournal 状态文件与 rsyslog 单元状态这一类 key
# 只有 rsyslog 真跑过之后才有内容。全脚本只在这里 enable 一次并落一条读数；启不起来
# 不算脚本错误，落 enable-failed:<rc> 让下游读者自己判。
function diag_syslog_enable() {
    local rc state
    systemctl enable --now rsyslog >/dev/null 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        diag_emit SYSLOG.enable "UNAVAILABLE reason=enable-failed:${rc}"
        return 0
    fi
    state=$(systemctl show -p ActiveState,SubState --value rsyslog 2>/dev/null | paste -sd/ -)
    diag_emit SYSLOG.enable "rc=${rc} state=${state}"
}

# v2 第一段：按被探用例自己的 DNF_INSTALL 清单装包，逐条带出处。
# 表格式 <探针编号>|<节点>|<包>，包与节点都照抄用例脚本，不凭猜。
# 装包失败先逐包复装定位 <pkg>:<rc>，再落 install-failed，绝不静默。
function diag_install_phase() {
    local case_id node pkgs rc pkg pkg_rc key
    local -A installed=()
    while IFS='|' read -r case_id node pkgs; do
        case "${case_id}" in
            "" | \#*) continue ;;
        esac
        if ! command -v python3 >/dev/null 2>&1; then
            diag_emit "INSTALL.${case_id}.node${node}" "UNAVAILABLE reason=command-not-found:python3"
            continue
        fi
        if ! diag_node_local "${node}" && [ -z "$(diag_node_ip "${node}")" ]; then
            diag_emit "INSTALL.${case_id}.node${node}" "UNAVAILABLE reason=node-address-missing:node${node}"
            continue
        fi
        key="${node}|${pkgs}"
        if [ -n "${installed[${key}]+set}" ]; then
            diag_emit "INSTALL.${case_id}" "reused node=${node} pkgs=${pkgs} first=${installed[${key}]}"
            continue
        fi
        installed[${key}]="${case_id}"
        diag_rpm_install "INSTALL.${case_id}.dnf" "${node}" "${pkgs}"
        rc=$?
        if [ "${rc}" -eq 0 ]; then
            diag_emit "INSTALL.${case_id}" "ok node=${node} pkgs=${pkgs} rc=0"
            continue
        fi
        diag_emit "INSTALL.${case_id}" "FAIL node=${node} pkgs=${pkgs} rc=${rc}"
        for pkg in ${pkgs}; do
            diag_rpm_install "INSTALL.${case_id}.${pkg}.dnf" "${node}" "${pkg}"
            pkg_rc=$?
            if [ "${pkg_rc}" -ne 0 ]; then
                diag_emit "INSTALL.${case_id}.${pkg}" "UNAVAILABLE reason=install-failed:${pkg}:${pkg_rc}"
            fi
        done
    done <<'DIAG218_INSTALL_TABLE'
# C01 oe_test_valgrind.sh:23
C01|1|valgrind glibc-devel glibc-debuginfo gcc-c++
# C02 oe_test_acpid_002.sh:24
C02|1|acpid
# C03 oe_test_dbus.sh:24
C03|1|dbus
# C04 oe_test_gettext.sh:24
C04|1|gettext
# C05 oe_test_ifconfig_ipv6_01.sh:26
C05|1|inetutils
# C06 oe_test_ipv6_dnsmasq.sh:28
C06|1|dnsmasq bind-utils
# C07 oe_test_less.sh：无 DNF_INSTALL
# C08 oe_test_llvm.sh:24
C08|1|llvm clang
# C09 oe_test_log_001.sh:24
C09|1|rsyslog
# C10 oe_test_python_urllib3_urlopen_02.sh:24
C10|1|python3-pip
# C11 oe_test_rsyslog_02.sh:24
C11|1|rsyslog
# C12 oe_test_rsyslog_03.sh:24
C12|1|rsyslog
# C13 oe_test_rsyslog_05.sh:24
C13|1|rsyslog
# C14 oe_test_rsyslog_10.sh:28
C14|1|rsyslog
# C15 oe_test_sevice_001.sh:24
C15|1|audit
# C16 oe_test_systemd_SCEN_08.sh：无 DNF_INSTALL
# C17 oe_test_user_debug_iotop_03.sh:23
C17|1|iotop
# C18：v2 只取 node2 的 identity，不再读 /etc/exports、exportfs、nfs-server/firewalld，
# 装包已无消费者，node1/node2 两组条目删除（复跑现场由 case 自己的 post_test 抓）
# C19 oe_test_basic_date_common.sh：无 DNF_INSTALL
# C20 oe_test_basic_mod_current_user_pwd.sh:22
C20|1|openssh-clients selinux-tools
# C21 oe_test_service_system-update-cleanup.sh：无 DNF_INSTALL
# C22 oe_test_service_systemd-journal-remote.sh:24
C22|1|systemd-journal-remote
# C23 oe_test_socket_systemd-journald-audit.sh:24
C23|1|systemd
# C24：v2 只取 node4 的 identity，curl 结果与 IPVS 规则都是 case 运行时自己产生的，
# 装包已无消费者，node1/node2/node3 三组条目删除（复跑现场由 case 自己的 post_test 抓）
DIAG218_INSTALL_TABLE
}

# v2 第二段：读数。每个键对应 triage-218-batch2.md §C 的一条 #Q。
# C18/C21 的读数在 node2、C24 的 identity 在 node4 上取；其余在本机（node1）。
function diag_collect_phase() {
    # ---------------- C00 基线：内核命令行 + audit 子系统 ----------------
    diag_pipe C00.cmdline 'if [ -r /proc/cmdline ]; then cat /proc/cmdline; else printf "UNAVAILABLE reason=/proc/cmdline-not-readable"; fi'
    diag_pipe C00.cmdline.audit0 'if [ -r /proc/cmdline ]; then if grep -qw "audit=0" /proc/cmdline; then printf "present"; else printf "absent"; fi; else printf "UNAVAILABLE reason=/proc/cmdline-not-readable"; fi'
    diag_pipe C00.auditd.show 'systemctl show -p ActiveState,LoadState,UnitFileState,ConditionResult,ExecMainStatus auditd'
    diag_pipe C00.auditd.is_active 'systemctl is-active auditd'
    diag_pipe C00.auditd.pid 'if [ -r /run/audit/auditd.pid ]; then cat /run/audit/auditd.pid; else printf "UNAVAILABLE reason=/run/audit/auditd.pid-not-found"; fi'
    diag_pipe C00.auditctl_s 'auditctl -s'
    diag_count C00.netlink_audit_lines 'audit' /proc/net/netlink
    diag_count C00.netlink_all_lines '.' /proc/net/netlink

    # ---------------- C01 valgrind 自身能否跑通 ----------------
    diag_pipe C01.valgrind.version 'rpm -q valgrind'
    diag_pipe C01.valgrind.memcheck_true 'timeout 60 valgrind --tool=memcheck --leak-check=full /bin/true; printf " rc=%s" "$?"'

    # ---------------- C02/C07/C09/C14 /var/log/messages 与 acpid ----------------
    # 下面这一族 key 都依赖 rsyslog 真的跑过：/var/log/messages、imjournal 状态文件、
    # rsyslog 单元状态。先取一次 rsyslog 的 enable 前现场，再执行 diag_syslog_enable
    # 这一处前置（全脚本只此一次），其后所有 syslog 类读数才成立。
    diag_pipe C02.rsyslog.is_active 'systemctl is-active rsyslog'
    diag_syslog_enable
    # 前置前后成对：enable 之前的现场在上面那条，这条是 enable 之后紧接着的同一读数
    diag_pipe C02.rsyslog.is_active.after 'systemctl is-active rsyslog'
    diag_stat C02.messages.stat /var/log/messages
    diag_pipe C02.messages.last_line 'if [ -s /var/log/messages ]; then tail -n 1 /var/log/messages; else printf "UNAVAILABLE reason=/var/log/messages-missing-or-empty"; fi'
    diag_count C02.messages.acpid_lines 'acpid' /var/log/messages
    diag_pipe C02.acpid.package 'rpm -q acpid'
    diag_pipe C02.acpid.is_active 'systemctl is-active acpid'
    diag_count C09.messages.lines '.' /var/log/messages
    diag_pipe C07.messages.head3 'if [ -s /var/log/messages ]; then head -n 3 /var/log/messages; else printf "UNAVAILABLE reason=/var/log/messages-missing-or-empty"; fi'
    diag_count C14.messages.timezone_lines '(time zone|timezone|Asia/Shanghai|CST|timedatectl)' /var/log/messages

    # ---------------- SYSLOG 旧形态配置校验（只读：不写 /etc、不 restart） ----------------
    # 判据只留三档，脚本不据此下结论，只落 rc 与原串：
    #   rc=0                                 ⇒ 旧形态仍被支持，imjournal 用例可以直接用旧指令；
    #   rc≠0 且末 5 行点名 imjournalRatelimitInterval 或 StateFile
    #                                        ⇒ 旧指令已不支持，用例改用现代 imjournal(...) RainerScript；
    #   rc≠0 但错在别处（module path 等）     ⇒ 本读数无效，不许据此改用例，
    #                                          标 UNAVAILABLE reason=config-check-inconclusive。
    # 校验文件必须是 /etc/rsyslog.conf 全文再追加旧指令：只测片段会因缺 module path /
    # $WorkDirectory 报错，那种 rc≠0 说明不了旧指令是否被支持。
    diag_pipe SYSLOG.version 'rsyslogd -v 2>&1 | head -n 1'
    local n1_conf=/tmp/diag218_n1.conf n1_err=/tmp/diag218_n1.err n1_rc n1_tail
    if [ -r /etc/rsyslog.conf ]; then
        cat /etc/rsyslog.conf > "${n1_conf}"
        printf '%s\n' '$ModLoad imjournal' '$imjournalRatelimitInterval 0' '$StateFile="/run/log/imjournal.state"' >> "${n1_conf}"
        # stdout 与 stderr 合并进同一文件（顺序不能反）：rsyslogd 的校验输出走哪个流
        # 随版本不保证，只留 stderr 可能拿到空 tail，空 tail 就无法判档；合并后 rc 与
        # tail 出自同一次运行。
        rsyslogd -N1 -f "${n1_conf}" >"${n1_err}" 2>&1
        n1_rc=$?
        n1_tail=$(tail -n 5 "${n1_err}" 2>/dev/null | paste -sd';' -)
        diag_emit SYSLOG.legacy_N1 "rc=${n1_rc} tail=${n1_tail}"
        rm -f "${n1_conf}" "${n1_err}"
    else
        diag_emit SYSLOG.legacy_N1 "UNAVAILABLE reason=path-not-found:/etc/rsyslog.conf"
        rm -f "${n1_conf}" "${n1_err}"
    fi

    # ---------------- C03 dbus 总线实现 ----------------
    diag_pipe_or_none C03.dbus.process 'ps -eo pid,comm | grep -Ei "dbus"'
    diag_pipe C03.dbus-broker.pid 'pidof dbus-broker'
    diag_pipe C03.packages 'rpm -q dbus-broker dbus'
    diag_pipe C03.dbus.is_active 'systemctl is-active dbus'
    diag_pipe C03.dbus.show 'systemctl show -p ActiveState,SubState,MainPID,ExecMainStartTimestamp dbus'

    # ---------------- C04 gettext：zh_CN.UTF-8 是否生成 ----------------
    diag_pipe C04.env_LANG 'printf "%s" "${LANG:-unset}"'
    diag_pipe C04.locale_zh_CN 'LANG=zh_CN.UTF-8 locale | head -n 3'
    diag_pipe_or_none C04.locale_list_zh_CN 'locale -a | grep -i "zh_CN"'
    diag_pipe C04.locale_list_head 'locale -a | head -n 10'

    # ---------------- C05 IPv6 是否可用 ----------------
    diag_pipe C05.ip6_addr 'ip -6 addr show'
    diag_pipe C05.sysctl_disable_ipv6 'sysctl -n net.ipv6.conf.all.disable_ipv6'
    diag_pipe_or_none C05.ipv6_module 'lsmod | grep -E "^ipv6"'

    # ---------------- C06 dnsmasq 启动失败原因 ----------------
    diag_pipe C06.dnsmasq.is_active 'systemctl is-active dnsmasq'
    diag_pipe C06.dnsmasq.status_tail 'systemctl status dnsmasq --no-pager | tail -n 20'
    diag_pipe C06.dnsmasq.journal 'journalctl -u dnsmasq -n 30 --no-pager'

    # ---------------- C08 llvm：posix_spawn 缺哪个可执行 ----------------
    diag_pipe C08.commands 'for c in ld clang lld gcc cc; do printf "%s=%s;" "$c" "$(command -v "$c" 2>/dev/null || printf missing)"; done'
    diag_pipe C08.clang_version 'clang -v 2>&1 | head -n 3'
    diag_pipe C08.ld_version 'ld --version 2>&1 | head -n 2'

    # ---------------- CLANG 链接期取证：posix_spawn 缺的到底是文件还是 PATH ----------------
    # 全只读：不装包、不启服务，只在 /tmp/diag218_llvm 写一个 x.c，取完 key 立刻删。
    # 判据（不越出这三条下结论，尤其不许直接写「缺 lld」）：
    #   1) driver_plan 里出现要 spawn 的绝对路径而该路径不存在 ⇒ 缺文件/打包问题；
    #   2) 出现裸 ld 而 PATH 里没有 /usr/sbin ⇒ PATH/环境问题；
    #   3) 两者都不是，才需要再实测链接。
    local clang_dir=/tmp/diag218_llvm clang_rc clang_err
    rm -rf "${clang_dir}"
    mkdir -p "${clang_dir}"
    printf '%s\n' 'int main(void){return 0;}' > "${clang_dir}/x.c"
    timeout 60 clang "${clang_dir}/x.c" -o "${clang_dir}/x" 2>"${clang_dir}/err"
    clang_rc=$?
    clang_err=$(tail -n 5 "${clang_dir}/err" 2>/dev/null | paste -sd';' -)
    diag_emit CLANG.link_try "rc=${clang_rc} err=${clang_err}"
    diag_pipe CLANG.driver_plan "clang -### ${clang_dir}/x.c -o ${clang_dir}/x 2>&1 | tail -n 20"
    diag_pipe CLANG.path 'printf "%s" "${PATH}"'
    diag_pipe CLANG.linkers 'for c in ld ld.lld lld gcc; do printf "%s=%s;" "$c" "$(command -v "$c" 2>/dev/null || printf missing)"; done; ls -l /usr/bin/ld /usr/sbin/ld 2>&1'
    diag_pipe CLANG.verbose_head 'clang -v 2>&1 | head -n 3'
    rm -rf "${clang_dir}"

    # ---------------- C11/C12/C13 rsyslog imjournal 配置与状态文件 ----------------
    diag_pipe C11.rsyslog.version 'rpm -q rsyslog'
    diag_grep C11.imjournal_conf 'imjournal' /etc/rsyslog.conf /etc/rsyslog.d
    diag_grep C11.imjournalRatelimitInterval 'imjournalRatelimitInterval' /etc/rsyslog.conf /etc/rsyslog.d
    diag_grep C12.statefile_workdirectory 'StateFile|WorkDirectory' /etc/rsyslog.conf /etc/rsyslog.d
    diag_stat C12.imjournal_state_run_log /run/log/imjournal.state
    diag_stat C12.imjournal_state_var_run_log /var/run/log/imjournal.state
    diag_stat C12.imjournal_state_var_lib_rsyslog /var/lib/rsyslog/imjournal.state
    diag_pipe C12.run_log_ls 'for p in /run/log /var/lib/rsyslog; do if [ -e "$p" ]; then ls -ld "$p"; else printf "UNAVAILABLE reason=path-not-found:%s;" "$p"; fi; done'
    diag_pipe C12.var_lib_rsyslog_ls 'if [ -d /var/lib/rsyslog ]; then ls -l /var/lib/rsyslog; else printf "UNAVAILABLE reason=path-not-found:/var/lib/rsyslog"; fi'
    diag_pipe C13.imjournal_state_search 'for p in /run/log/imjournal.state /var/run/log/imjournal.state /var/lib/rsyslog/imjournal.state; do if [ -e "$p" ]; then printf "%s exists;" "$p"; else printf "%s missing;" "$p"; fi; done'

    # ---------------- C15 audit 包与 auditd 单元是否存在 ----------------
    diag_pipe C15.audit_package 'rpm -q audit'
    diag_pipe_or_none C15.auditd_unit_files 'systemctl list-unit-files | grep -iE "auditd"'
    diag_pipe_or_none C15.audit_units_in_service_list 'systemctl list-units -t service --all --no-pager | grep -iE "audit"'
    diag_pipe C15.auditd_unit_files_on_disk 'for f in /usr/lib/systemd/system/auditd.service /usr/lib/systemd/system/auditd.socket /etc/systemd/system/auditd.service; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'

    # ---------------- C10 python urllib3：URL 从本地 fixture 取 ----------------
    diag_pipe C10.urlopen_source 'found=0; for f in /opt/os-autotest/testcases/*/smoke/oe_test_python_urllib3_urlopen_02/*.sh; do if [ -f "$f" ]; then found=1; printf "%s;" "$f"; grep -n "urlopen" -A 3 "$f" | head -n 20; fi; done; if [ "$found" -eq 0 ]; then printf "UNAVAILABLE reason=path-not-found:/opt/os-autotest/testcases/*/smoke/oe_test_python_urllib3_urlopen_02"; fi'
    local web_dir=/tmp/diag218_www web_port="" web_pid="" p
    rm -rf "${web_dir}"
    mkdir -p "${web_dir}"
    printf '%s\n' 'openRuyi local fixture' > "${web_dir}/index.html"
    for p in 8000 8001 8002 8003 8004 8005; do
        if ! (exec 3<>"/dev/tcp/127.0.0.1/${p}") 2>/dev/null; then
            web_port=${p}
            break
        fi
    done
    if [ -z "${web_port}" ]; then
        diag_emit C10.fixture "UNAVAILABLE reason=no-free-local-port:8000-8005"
        diag_emit C10.url "UNAVAILABLE reason=no-free-local-port:8000-8005"
        diag_emit C10.url_response "UNAVAILABLE reason=no-free-local-port:8000-8005"
    else
        (cd "${web_dir}" && exec python3 -m http.server "${web_port}" --bind 127.0.0.1 >/tmp/diag218_http.log 2>&1) &
        web_pid=$!
        # 就绪轮询替代固定 sleep：226 上固定等待结束后 curl 仍可能抢在 http.server 的
        # listen 之前，拿到的是连接失败；同一份代码在 225 上 http_code=200。判据是 ss 里
        # 真有所选端口的监听行（ss 不可用才退回 curl 探活），C10.listen 落的就是证据。
        # 端口用 ${web_port} 而非写死 8000：8000 被占时会退到 8001-8005。
        local ready=no tries=0 listen_line="" listen_ss=""
        while [ "${tries}" -lt 10 ]; do
            tries=$((tries + 1))
            listen_line=$(ss -ltn 2>/dev/null | grep -m1 ":${web_port}")
            if [ -n "${listen_line}" ]; then
                ready=yes
                break
            fi
            if ! command -v ss >/dev/null 2>&1 && curl -s -o /dev/null --max-time 1 "http://127.0.0.1:${web_port}/"; then
                ready=yes
                break
            fi
            sleep 0.3
        done
        diag_emit C10.listen "ready=${ready} tries=${tries}"
        # 紧随其后落命中行的原文，回指 listen=yes 到底看的是哪一行；ready=yes 而
        # 走的是 curl 回退、或 ss 在但 10 次都没命中时，落 UNAVAILABLE 说明原因。
        if [ -n "${listen_line}" ]; then
            listen_ss=${listen_line}
        elif ! command -v ss >/dev/null 2>&1; then
            listen_ss="UNAVAILABLE reason=ss-missing:curl-probe=${ready}"
        else
            listen_ss="UNAVAILABLE reason=no-listen-line:port=${web_port}:tries=${tries}"
        fi
        diag_emit C10.listen_ss "${listen_ss}"
        diag_emit C10.fixture "path=${web_dir}/index.html bytes=$(stat -c %s "${web_dir}/index.html" 2>&1) sha256=$(sha256sum "${web_dir}/index.html" 2>/dev/null | cut -d" " -f1)"
        diag_emit C10.url "url=http://127.0.0.1:${web_port}/index.html source=local-fixture"
        diag_pipe C10.url_response "curl -sS -m 6 -w \" http_code=%{http_code}\" http://127.0.0.1:${web_port}/index.html"
        kill "${web_pid}" 2>/dev/null
        rm -rf "${web_dir}" /tmp/diag218_http.log
        diag_emit C10.cleanup "served=127.0.0.1:${web_port} pid=${web_pid} removed=yes"
    fi

    # ---------------- C16 TestA.service：先建 unit 并证明存在，再读 Result ----------------
    local ta_frag=/usr/lib/systemd/system/TestA.service
    local tb_frag=/usr/lib/systemd/system/TestB.service
    local ta_state=absent tb_state=absent load_state start_rc
    local diag_tmp=/tmp/diag218_units
    mkdir -p "${diag_tmp}"
    if [ -e "${ta_frag}" ]; then
        ta_state=preexisting
        cp -f "${ta_frag}" "${diag_tmp}/TestA.service.bak"
    fi
    if [ -e "${tb_frag}" ]; then
        tb_state=preexisting
        cp -f "${tb_frag}" "${diag_tmp}/TestB.service.bak"
    fi
    printf '%s\n' '[Unit]' 'Description=Test Service A' 'Requires=TestB.service' '[Service]' 'ExecStart=/usr/bin/slee 200' > "${ta_frag}"
    printf '%s\n' '[Unit]' 'Description=Test Service B' '[Service]' 'ExecStart=/usr/bin/sleep 200' > "${tb_frag}"
    systemctl daemon-reload
    diag_emit C16.TestA.prepared "unit=${ta_frag} bytes=$(stat -c %s "${ta_frag}" 2>&1) preexisting=${ta_state}; unit=${tb_frag} bytes=$(stat -c %s "${tb_frag}" 2>&1) preexisting=${tb_state}"
    diag_pipe C16.TestA.unit_present 'systemctl list-unit-files TestA.service --no-legend; systemctl show -p LoadState,UnitFileState,FragmentPath TestA.service'
    load_state=$(systemctl show -p LoadState --value TestA.service 2>/dev/null)
    if [ "${load_state}" != "loaded" ]; then
        diag_emit C16.TestA.unit_state "LoadState=${load_state:-unknown} verdict=unit-missing"
        diag_emit C16.TestA.start_rc "skipped=yes reason=unit-missing"
        diag_emit C16.TestA.show "UNAVAILABLE reason=unit-missing"
        diag_emit C16.TestA.Result "UNAVAILABLE reason=unit-missing"
    else
        timeout 60 systemctl start TestA.service >/dev/null 2>&1
        start_rc=$?
        diag_emit C16.TestA.unit_state "LoadState=${load_state} verdict=unit-present"
        diag_emit C16.TestA.start_rc "rc=${start_rc} unit=TestA.service"
        diag_pipe C16.TestA.show 'systemctl show -p ActiveState,Result,ExecMainStatus,UnitFileState,ExecStart TestA.service'
        diag_pipe C16.TestA.Result 'systemctl show -p Result --value TestA.service'
        diag_pipe C16.TestA.status 'systemctl status TestA --no-pager | head -n 12'
        diag_pipe C16.TestA.unit_body 'systemctl cat TestA.service | head -n 20'
    fi
    timeout 60 systemctl stop TestA.service TestB.service >/dev/null 2>&1
    systemctl reset-failed TestA.service TestB.service >/dev/null 2>&1
    if [ "${ta_state}" = "preexisting" ]; then
        cp -f "${diag_tmp}/TestA.service.bak" "${ta_frag}"
    else
        rm -f "${ta_frag}"
    fi
    if [ "${tb_state}" = "preexisting" ]; then
        cp -f "${diag_tmp}/TestB.service.bak" "${tb_frag}"
    else
        rm -f "${tb_frag}"
    fi
    systemctl daemon-reload
    rm -rf "${diag_tmp}"
    diag_emit C16.TestA.cleanup "stopped=TestA,TestB removed=absent-fragments restored=${ta_state},${tb_state}"

    # ---------------- C17 iotop 能否看到 IO 进程 ----------------
    diag_pipe C17.iotop.version 'rpm -q iotop'
    diag_pipe C17.iotop.batch_line 'o=$(iotop -o -b -q -n 1 2>&1); rc=$?; if [ -n "$o" ]; then printf "%s" "$o"; else printf "none-visible rc=%s" "$rc"; fi'

    # ---------------- C18 nfs 导出：node2 identity + 现场标为 case-produced ----------------
    diag_node_pipe C18.node2.identity 2 'hostname; ip -4 -o addr show scope global'
    # /etc/exports 的允许列表、exportfs 输出、nfs-server/firewalld 状态都要等被探用例跑起来
    # 才存在，只读机上读到的是空 / not-found，不是证据；现场由 218 复跑在 post_test 抓。
    diag_emit C18.unsupported "reason=case-produced-state"

    # ---------------- C19 date -d 2020-01-01 的时区与 locale ----------------
    diag_pipe C19.date_2020_01_01 'date -d 2020-01-01'
    diag_pipe C19.date_2020_01_01_c_locale 'LC_ALL=C date -d 2020-01-01'
    diag_pipe C19.locale 'locale | head -n 3'
    diag_pipe C19.timedatectl 'timedatectl | head -n 4'
    diag_pipe C19.localtime_symlink 'readlink -f /etc/localtime'
    diag_pipe C19.timezone_file 'if [ -r /etc/timezone ]; then cat /etc/timezone; else printf "UNAVAILABLE reason=path-not-found:/etc/timezone"; fi'

    # ---------------- C20 root 密码登录被拒的策略面 ----------------
    diag_grep C20.sshd_config_auth '^(PermitRootLogin|PasswordAuthentication)' /etc/ssh/sshd_config
    diag_pipe C20.sshd_binary 'command -v sshd'
    local sshd_t_out sshd_t_rc sshd_t_eff
    # stderr 单独丢弃：sshd -T 的告警（privilege separation 目录缺失之类）混进 stdout 会让
    # 下游 grep 拿到非配置行；有效值大小写随发行版，grep 用 -iE。
    sshd_t_out=$(timeout 20 sshd -T 2>/dev/null)
    sshd_t_rc=$?
    sshd_t_eff=$(printf '%s\n' "${sshd_t_out}" | grep -iE '^(permitrootlogin|passwordauthentication)' | tr '\n' ';')
    if [ "${sshd_t_rc}" -eq 0 ] && [ -n "${sshd_t_eff}" ]; then
        diag_emit C20.sshd_T "usable=yes rc=0"
    else
        diag_emit C20.sshd_T "usable=no rc=${sshd_t_rc} fallback=sshd_config.d+pam"
        diag_pipe C20.fallback.sshd_config_d 'for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do if [ -f "$f" ]; then printf "%s:" "$f"; grep -nE "^(PermitRootLogin|PasswordAuthentication|Include|Match|AuthenticationMethods)" "$f" | tr "\n" ";"; fi; done'
        diag_pipe C20.fallback.pam 'for f in /etc/pam.d/sshd /etc/pam.d/password-auth /etc/pam.d/system-auth /etc/pam.d/common-auth; do if [ -f "$f" ]; then printf "%s:" "$f"; grep -nE "^[^#].*pam_" "$f" | tr "\n" ";"; fi; done'
    fi
    # 取不到行时 diag_emit 按既有约定落 UNAVAILABLE reason=empty-value，不再落成空白。
    diag_emit C20.sshd_T.effective "${sshd_t_eff}"
    diag_pipe C20.passwd_S_root 'passwd -S root'
    diag_pipe C20.sshd.is_active 'systemctl is-active sshd'

    # ---------------- C21 /system-update 与 node2 可达性：读数在 node2 ----------------
    local node2_ip
    node2_ip=$(diag_node_ip 2)
    if [ -z "${node2_ip}" ] && diag_node_local 2; then
        node2_ip=127.0.0.1
    fi
    diag_node_pipe C21.node2.identity 2 'hostname; ip -4 -o addr show scope global'
    diag_node_pipe C21.node2.system_update_file 2 'if [ -e /system-update ]; then stat -c "size=%s mtime=%y" /system-update; else printf "absent"; fi'
    diag_node_pipe C21.node2.system_update_units 2 'o=$(grep -rn "system-update" /etc/systemd/system 2>/dev/null | head -n 20); if [ -n "$o" ]; then printf "%s" "$o"; else printf "none"; fi'
    diag_node_pipe C21.node2.unit_show 2 'systemctl show -p ActiveState,SubState,UnitFileState,Result,ExecMainStatus system-update-cleanup.service'
    diag_node_pipe C21.node2.unit_enabled 2 'systemctl is-enabled system-update-cleanup.service'
    diag_node_pipe C21.node2.unit_journal 2 'journalctl -u system-update-cleanup -n 10 --no-pager'
    diag_node_pipe C21.node2.sshd 2 'systemctl is-active sshd; systemctl show -p ActiveState,SubState sshd'
    diag_node_pipe C21.node2.tcp22_self 2 'timeout 5 bash -c "exec 3<>/dev/tcp/127.0.0.1/22" && printf reachable || printf unreachable'
    if [ -n "${node2_ip}" ]; then
        diag_pipe C21.node2.tcp22_from_node1 "timeout 5 bash -c \"exec 3<>/dev/tcp/${node2_ip}/22\" && printf reachable || printf unreachable"
    else
        diag_emit C21.node2.tcp22_from_node1 "UNAVAILABLE reason=node-address-missing:node2"
    fi

    # ---------------- C22 systemd-journal-remote ----------------
    diag_pipe C22.journal_remote.show 'systemctl show -p ActiveState,SubState,Result,ExecMainStatus,UnitFileState systemd-journal-remote.service'
    diag_pipe C22.journal_remote.enabled 'systemctl is-enabled systemd-journal-remote.service'
    diag_pipe C22.journal_remote.status_tail 'systemctl status systemd-journal-remote --no-pager | tail -n 15'
    diag_pipe C22.journal_remote.journal 'journalctl -u systemd-journal-remote -n 30 --no-pager'

    # ---------------- C23 systemd-journald-audit.socket ----------------
    diag_pipe C23.journald_audit_socket.show 'systemctl show -p ActiveState,SubState,Result,UnitFileState,Listen systemd-journald-audit.socket'
    diag_pipe C23.journald_audit_socket.status 'systemctl status systemd-journald-audit.socket --no-pager | head -n 12'
    diag_pipe C23.journald_audit_socket.unit_files 'for f in /usr/lib/systemd/system/systemd-journald-audit.socket /etc/systemd/system/systemd-journald-audit.socket; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'

    # ---------------- C24 ipvs on firewalld：node4 identity + 现场标为 case-produced ----------------
    diag_node_pipe C24.node4.identity 4 'hostname; ip -4 -o addr show scope global'
    # /tmp/result_curl1.txt、VIP 10.0.0.54 的第二张网卡、ipvsadm 规则都是 case 自己在 node4
    # 上建出来的，新机上必然是空 / not-found；现场由 218 复跑在 post_test 抓。
    diag_emit C24.unsupported "reason=case-produced-state"

    # ---------------- §C 尾「归属判定补读」：I2 记 valgrind 还是 glibc ----------------
    diag_pipe A1.glibc_debuginfo_package 'rpm -q glibc-debuginfo'
    diag_pipe A1.glibc_debuginfo_ld_linux_paths 'rpm -ql glibc-debuginfo | grep -E "ld-linux"'
    diag_pipe A1.debuginfo_ld_linux_stat 'for f in /usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug; do if [ -e "$f" ]; then stat -c "%n size=%s mtime=%y" "$f"; else printf "UNAVAILABLE reason=path-not-found:/usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug"; fi; done'
    diag_pipe A1.debuginfo_strcmp 'h=0; for f in /usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug; do if [ -e "$f" ]; then h=1; printf "%s;" "$f"; readelf -sW "$f" | grep -w strcmp | head -n 3; fi; done; if [ "$h" -eq 0 ]; then printf "UNAVAILABLE reason=path-not-found:/usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug"; fi'
    diag_pipe A2.valgrind_none_extra_debuginfo 'timeout 60 valgrind --tool=none --extra-debuginfo-path=/usr/lib/debug /bin/true; printf " rc=%s" "$?"'

    # ---------------- A3 systemd-networkd.socket（§A 待证项；v1 编号为 C25） ----------------
    diag_pipe A3.networkd_socket.show 'systemctl show -p ActiveState,SubState,Result,UnitFileState,Listen systemd-networkd.socket'
    diag_pipe A3.networkd_socket.status 'systemctl status systemd-networkd.socket --no-pager | head -n 15'
    diag_pipe A3.networkd.journal_n5 'journalctl -u systemd-networkd -n 5 --no-pager'
    diag_pipe A3.networkd_socket.unit_files 'for f in /usr/lib/systemd/system/systemd-networkd.socket /etc/systemd/system/systemd-networkd.socket; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'

    # ---------------- C25 RTC 与 Local 对比读数（复核 RTC 比 Local 落后 91 天） ----------------
    diag_pipe C25.timedatectl 'timedatectl'
    diag_pipe C25.timedatectl_show 'timedatectl show -p Timezone -p LocalRTC -p NTP -p NTPSynchronized -p TimeUSec -p RTCTimeUSec'
    diag_pipe C25.hwclock 'printf "hwclock="; hwclock --show 2>&1; printf ";hwclock_utc="; hwclock --show --utc 2>&1'
    diag_pipe C25.date_utc 'date -u "+epoch=%s iso=%Y-%m-%dT%H:%M:%SZ"'
    # TimeUSec/RTCTimeUSec 是 `Wed 2026-12-23 10:00:00.123456 CST` 这类日期串，不是数字；
    # 旧实现按纯数字比较，两个串永远不匹配，读数必然落到 rtc-time-unavailable。这里改成
    # 原串分别过 date -d +%s 取 epoch，再相减（RTC − 系统）。
    local t_raw rtc_raw t_us rtc_us rtc_s rtc_days rtc_ok=0
    t_raw=$(timedatectl show -p TimeUSec --value 2>/dev/null)
    rtc_raw=$(timedatectl show -p RTCTimeUSec --value 2>/dev/null)
    t_us=""
    rtc_us=""
    if [ -n "${t_raw}" ]; then
        t_us=$(date -d "${t_raw}" +%s 2>/dev/null)
    fi
    if [ -n "${rtc_raw}" ]; then
        rtc_us=$(date -d "${rtc_raw}" +%s 2>/dev/null)
    fi
    if printf '%s' "${t_us}" | grep -qE '^[0-9]+$' && printf '%s' "${rtc_us}" | grep -qE '^[0-9]+$'; then
        rtc_ok=1
        rtc_s=$((rtc_us - t_us))
        # 四舍五入到天并保留符号：显式取半进位，避免 awk 的 %.0f 在 .5 上按偶数舍入
        rtc_days=$(awk -v s="${rtc_s}" 'BEGIN { d = s / 86400; printf "%d", (d >= 0 ? int(d + 0.5) : -int(-d + 0.5)) }')
        diag_emit C25.rtc_offset_s "${rtc_s}"
        diag_emit C25.rtc_offset_days "${rtc_days}"
        diag_emit C25.rtc_offset "s=${rtc_s} days=${rtc_days} system=${t_raw} rtc=${rtc_raw}"
    else
        diag_emit C25.rtc_offset_s "UNAVAILABLE reason=parse-failed:TimeUSec=${t_raw:-empty}"
        diag_emit C25.rtc_offset_days "UNAVAILABLE reason=parse-failed:RTCTimeUSec=${rtc_raw:-empty}"
        diag_emit C25.rtc_offset "UNAVAILABLE reason=parse-failed:TimeUSec=${t_raw:-empty}:RTCTimeUSec=${rtc_raw:-empty}"
    fi

    # ---------------- FACT：两条事实读数（是读数，不是判定） ----------------
    diag_pipe FACT.audit_spec 'printf "package=%s;" "$(rpm -q audit 2>&1)"; printf "rpm_filelist_units=%s;" "$(rpm -ql audit 2>/dev/null | grep -E "/auditd\.(service|socket)$" | tr "\n" ",")"; for f in /usr/lib/systemd/system/auditd.service /usr/lib/systemd/system/auditd.socket; do if [ -e "$f" ]; then printf "%s=present;" "$f"; else printf "%s=absent;" "$f"; fi; done'
    if [ "${rtc_ok}" -eq 1 ]; then
        diag_emit FACT.rtc_offset_s "${rtc_s}"
        diag_emit FACT.rtc_offset_days "${rtc_days}"
        diag_emit FACT.rtc_offset "s=${rtc_s} days=${rtc_days} system=${t_raw} rtc=${rtc_raw}"
    else
        diag_emit FACT.rtc_offset_s "UNAVAILABLE reason=parse-failed:TimeUSec=${t_raw:-empty}"
        diag_emit FACT.rtc_offset_days "UNAVAILABLE reason=parse-failed:RTCTimeUSec=${rtc_raw:-empty}"
        diag_emit FACT.rtc_offset "UNAVAILABLE reason=parse-failed:TimeUSec=${t_raw:-empty}:RTCTimeUSec=${rtc_raw:-empty}"
    fi
}

# v3 第三段：lld 装机读数，必须最后执行。dnf install 会改机器状态（装包、改 rpmdb），
# 排在 install/collect 两段之后，前面 22 个单机 key 的现场才没被它动过。
# repo=缺 只在 dnf 明说「没有这个包」时落；网络/GPG/依赖/locked 等一律 install-failed，
# 不让基础仓库不可用被误读成「仓库里没有 lld」。
function diag_lld_phase() {
    local out rc ver lld_path
    out=$(timeout 300 dnf -y install lld 2>&1)
    rc=$?
    if [ "${rc}" -eq 0 ]; then
        ver=$(rpm -q --qf '%{VERSION}-%{RELEASE}' lld 2>&1)
        diag_emit lld.install "rc=${rc} repo=有 ver=${ver}"
    else
        case "${out}" in
            *"No match for argument"* | *"Unable to find a match"*)
                diag_emit lld.install "rc=${rc} repo=缺 ver=none"
                ;;
            *)
                diag_emit lld.install "UNAVAILABLE reason=install-failed:${rc}"
                ;;
        esac
    fi
    diag_emit lld.install.dnf "$(printf '%s' "${out}" | tail -n 3)"
    lld_path=$(command -v lld 2>/dev/null)
    if [ -z "${lld_path}" ]; then
        diag_emit lld.which "UNAVAILABLE reason=command-not-found"
    else
        diag_emit lld.which "${lld_path}"
    fi
    diag_emit lld.version "$(rpm -q lld lld23 2>&1 | paste -sd';' -)"
}

function run_test() {
    diag_install_phase
    diag_collect_phase
    diag_lld_phase
}

run_test
:
