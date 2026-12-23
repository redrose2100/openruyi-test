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
# @Desc      :   Task 218 待证 24 例的只读读数采集器（不判定）
# #############################################
#
# 用途：一次跑完 triage-218-batch2.md §C 所需的机上读数，每行一个
# `DIAG218 <key> <value>`，按 key 前缀（C01..C24、C00、C25）能直接对回 §C 条目。
# 只读：仅读文件、查单元状态、取版本号；不启停服务、不装包、不写 /etc、
# 不改内核参数、不做任何判定。进程结束码恒为 0。
#
# 刻意不 source libs/locallibs/common_lib.sh：
#   1) 该库在 source 时会执行 `python3 --version`，把版本号打到标准输出，
#      而本文件的输出契约是「每一行都是 DIAG218 ...」；
#   2) 其 main() 在缺 expect 时会执行 dnf install，与只读约束冲突。
# 因此本文件自带 diag_* helper，不定义 pre_test/post_test，直接跑 run_test 后以
# `:` 收尾（无参数、恒成功的命令），保证自然结束且结束码为 0。
#
# 取不到读数时统一输出 `DIAG218 <key> UNAVAILABLE reason=<一句话>`：
#   路径不存在 / 命令不存在 / 命令无输出 三种来源分别带 path-not-found、
#   command-not-found、no-output 前缀，便于 grep 归类。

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

function run_test() {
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
    diag_stat C02.messages.stat /var/log/messages
    diag_pipe C02.messages.last_line 'if [ -s /var/log/messages ]; then tail -n 1 /var/log/messages; else printf "UNAVAILABLE reason=/var/log/messages-missing-or-empty"; fi'
    diag_count C02.messages.acpid_lines 'acpid' /var/log/messages
    diag_pipe C02.acpid.package 'rpm -q acpid'
    diag_pipe C02.acpid.is_active 'systemctl is-active acpid'
    diag_pipe C02.rsyslog.is_active 'systemctl is-active rsyslog'
    diag_count C09.messages.lines '.' /var/log/messages
    diag_pipe C07.messages.head3 'if [ -s /var/log/messages ]; then head -n 3 /var/log/messages; else printf "UNAVAILABLE reason=/var/log/messages-missing-or-empty"; fi'
    diag_count C14.messages.timezone_lines '(time zone|timezone|Asia/Shanghai|CST|timedatectl)' /var/log/messages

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

    # ---------------- C10 python urllib3：抓的 URL 返回什么 ----------------
    diag_pipe C10.urlopen_source 'found=0; for f in /opt/os-autotest/testcases/*/smoke/oe_test_python_urllib3_urlopen_02/*.sh; do if [ -f "$f" ]; then found=1; printf "%s;" "$f"; grep -n "urlopen" -A 3 "$f" | head -n 20; fi; done; if [ "$found" -eq 0 ]; then printf "UNAVAILABLE reason=path-not-found:/opt/os-autotest/testcases/*/smoke/oe_test_python_urllib3_urlopen_02"; fi'
    diag_pipe C10.url_response 'u=$(for f in /opt/os-autotest/testcases/*/smoke/oe_test_python_urllib3_urlopen_02/*.sh; do if [ -f "$f" ]; then grep -oE "https?://[^\" ]+" "$f" | head -n 1; fi; done | head -n 1); if [ -z "$u" ]; then printf "UNAVAILABLE reason=no-url-found-in-case-script"; else printf "url=%s body=" "$u"; timeout 8 curl -m 6 -sS "$u" | head -c 300; fi'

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

    # ---------------- C16 TestA.service 的真实状态 ----------------
    diag_pipe C16.TestA.show 'systemctl show -p ActiveState,Result,ExecMainStatus,UnitFileState,ExecStart TestA.service'
    diag_pipe C16.TestA.status 'systemctl status TestA --no-pager | head -n 12'
    diag_pipe C16.TestA.unit_files 'for f in /etc/systemd/system/TestA.service /usr/lib/systemd/system/TestA.service; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'
    diag_pipe C16.TestA.unit_body 'systemctl cat TestA.service | head -n 20'

    # ---------------- C17 iotop 能否看到 IO 进程 ----------------
    diag_pipe C17.iotop.version 'rpm -q iotop'
    diag_pipe C17.iotop.batch_line 'o=$(iotop -o -b -q -n 1 2>&1); rc=$?; if [ -n "$o" ]; then printf "%s" "$o"; else printf "none-visible rc=%s" "$rc"; fi'

    # ---------------- C18 nfs 导出与 firewalld ----------------
    diag_stat C18.exports.stat /etc/exports
    diag_pipe C18.exports.content 'if [ -f /etc/exports ]; then cat /etc/exports; else printf "UNAVAILABLE reason=path-not-found:/etc/exports"; fi'
    diag_pipe C18.exportfs_v 'exportfs -v'
    diag_pipe C18.nfs_server.state 'systemctl show -p ActiveState,UnitFileState,SubState nfs-server'
    diag_pipe_or_none C18.nfs_unit_files 'systemctl list-unit-files | grep -E "^(nfs|rpc)"'
    diag_pipe C18.firewalld.state 'firewall-cmd --state'
    diag_pipe C18.firewalld.list_all 'firewall-cmd --list-all'

    # ---------------- C19 date -d 2020-01-01 的时区与 locale ----------------
    diag_pipe C19.date_2020_01_01 'date -d 2020-01-01'
    diag_pipe C19.date_2020_01_01_c_locale 'LC_ALL=C date -d 2020-01-01'
    diag_pipe C19.locale 'locale | head -n 3'
    diag_pipe C19.timedatectl 'timedatectl | head -n 4'
    diag_pipe C19.localtime_symlink 'readlink -f /etc/localtime'
    diag_pipe C19.timezone_file 'if [ -r /etc/timezone ]; then cat /etc/timezone; else printf "UNAVAILABLE reason=path-not-found:/etc/timezone"; fi'

    # ---------------- C20 root 密码登录被拒的策略面 ----------------
    diag_grep C20.sshd_config_auth '^(PermitRootLogin|PasswordAuthentication)' /etc/ssh/sshd_config
    diag_pipe C20.sshd_config_effective 'sshd -T 2>&1 | grep -E "^(permitrootlogin|passwordauthentication)"'
    diag_pipe C20.passwd_S_root 'passwd -S root'
    diag_pipe C20.sshd.is_active 'systemctl is-active sshd'

    # ---------------- C21 /system-update 与 node2 可达性 ----------------
    diag_pipe C21.system_update_file 'if [ -e /system-update ]; then stat -c "size=%s mtime=%y" /system-update; else printf "absent"; fi'
    diag_grep C21.system_update_units 'system-update' /etc/systemd/system
    diag_pipe C21.node2_ssh_reach 'timeout 8 ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no openruyi@10.0.0.20 true; printf " rc=%s" "$?"'

    # ---------------- C22 systemd-journal-remote ----------------
    diag_pipe C22.journal_remote.show 'systemctl show -p ActiveState,SubState,Result,ExecMainStatus,UnitFileState systemd-journal-remote.service'
    diag_pipe C22.journal_remote.enabled 'systemctl is-enabled systemd-journal-remote.service'
    diag_pipe C22.journal_remote.status_tail 'systemctl status systemd-journal-remote --no-pager | tail -n 15'
    diag_pipe C22.journal_remote.journal 'journalctl -u systemd-journal-remote -n 30 --no-pager'

    # ---------------- C23 systemd-journald-audit.socket ----------------
    diag_pipe C23.journald_audit_socket.show 'systemctl show -p ActiveState,SubState,Result,UnitFileState,Listen systemd-journald-audit.socket'
    diag_pipe C23.journald_audit_socket.status 'systemctl status systemd-journald-audit.socket --no-pager | head -n 12'
    diag_pipe C23.journald_audit_socket.unit_files 'for f in /usr/lib/systemd/system/systemd-journald-audit.socket /etc/systemd/system/systemd-journald-audit.socket; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'

    # ---------------- C24 ipvs on firewalld：node4 抓到的内容与防火墙规则 ----------------
    diag_stat C24.node4_result_curl1 /tmp/result_curl1.txt
    diag_pipe C24.node4_result_curl1_content 'if [ -f /tmp/result_curl1.txt ]; then head -n 20 /tmp/result_curl1.txt; else printf "UNAVAILABLE reason=path-not-found:/tmp/result_curl1.txt"; fi'
    diag_pipe C24.node4_result_curl1_count 'if [ -f /tmp/result_curl1.txt ]; then grep -c "10.0.0.54" /tmp/result_curl1.txt; else printf "UNAVAILABLE reason=path-not-found:/tmp/result_curl1.txt"; fi'
    diag_pipe C24.firewalld.list_all 'firewall-cmd --list-all'
    diag_pipe C24.ipvsadm_rules 'ipvsadm -Ln'

    # ---------------- §C 尾「归属判定补读」：I2 记 valgrind 还是 glibc ----------------
    diag_pipe A1.glibc_debuginfo_package 'rpm -q glibc-debuginfo'
    diag_pipe A1.glibc_debuginfo_ld_linux_paths 'rpm -ql glibc-debuginfo | grep -E "ld-linux"'
    diag_pipe A1.debuginfo_ld_linux_stat 'for f in /usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug; do if [ -e "$f" ]; then stat -c "%n size=%s mtime=%y" "$f"; else printf "UNAVAILABLE reason=path-not-found:/usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug"; fi; done'
    diag_pipe A1.debuginfo_strcmp 'h=0; for f in /usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug; do if [ -e "$f" ]; then h=1; printf "%s;" "$f"; readelf -sW "$f" | grep -w strcmp | head -n 3; fi; done; if [ "$h" -eq 0 ]; then printf "UNAVAILABLE reason=path-not-found:/usr/lib/debug/usr/lib/ld-linux-riscv64-lp64d.so.1-*.debug"; fi'
    diag_pipe A2.valgrind_none_extra_debuginfo 'timeout 60 valgrind --tool=none --extra-debuginfo-path=/usr/lib/debug /bin/true; printf " rc=%s" "$?"'

    # ---------------- C25 systemd-networkd.socket（§A 待证项，§C 未单列） ----------------
    diag_pipe C25.networkd_socket.show 'systemctl show -p ActiveState,SubState,Result,UnitFileState,Listen systemd-networkd.socket'
    diag_pipe C25.networkd_socket.status 'systemctl status systemd-networkd.socket --no-pager | head -n 15'
    diag_pipe C25.networkd.journal_n5 'journalctl -u systemd-networkd -n 5 --no-pager'
    diag_pipe C25.networkd_socket.unit_files 'for f in /usr/lib/systemd/system/systemd-networkd.socket /etc/systemd/system/systemd-networkd.socket; do if [ -e "$f" ]; then printf "%s exists;" "$f"; else printf "%s missing;" "$f"; fi; done'
}

run_test
:
