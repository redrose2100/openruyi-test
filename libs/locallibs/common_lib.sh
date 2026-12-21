#!/usr/bin/bash
# Copyright (c) [2021] Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
# @Author  : lemon-higgins
# @email   : lemon.higgins@aliyun.com
# @Date    : 2021-04-20 15:11:47
# @License : Mulan PSL v2
# @Version : 1.0
# @Desc    :
#####################################
# shellcheck disable=SC1090

if python3 --version; then
    source "$OET_PATH/libs/locallibs/common_lib_python.sh"
else
    source "$OET_PATH/libs/locallibs/common_lib_shell.sh"
fi

# 递归查找套件 json（支持 suite2cases 下任意层级分类目录），返回唯一路径。
# 找到 0 个返回 1；找到多个（重名）返回 2 并打印冲突候选，绝不静默任选。
function find_suite_json() {
    local test_suite=$1
    local suite2cases_dir="${OET_PATH}/suite2cases"
    # matches 只在本函数里读，声明成 local，避免把候选列表泄漏成全局变量。
    local -a matches
    mapfile -t matches < <(find "${suite2cases_dir}" -type f -name "${test_suite}.json" 2>/dev/null)
    case ${#matches[@]} in
        0)
            LOG_ERROR "In the suite2cases directory, Can't find the file of testsuite:${test_suite}."
            return 1
            ;;
        1)
            echo "${matches[0]}"
            return 0
            ;;
        *)
            LOG_ERROR "Duplicate suite name: ${test_suite}.json exists in multiple directories:"
            printf '  %s\n' "${matches[@]}"
            return 2
            ;;
    esac
}

function CHECK_RESULT() {
    # mode 只在下面两处分支判断里读，必须 local：bash 是动态作用域，
    # 调用者（例如 pkgs-test/ruby/common/common_ruby.sh 的 rdoc_assert）
    # 若有同名局部变量，这里不写 local 就会把它覆盖成 ${3-0}=0，
    # 使后置检查恒定走错分支（task189: "invalid post-check mode 0"）。
    local mode=${3-0}
    actual_result=$1
    expect_result=${2-0}
    error_log=$4
    exit_mode=${5-0}

    if [ -z "$*" ]; then
        LOG_ERROR "Missing parameter error code."
        ((exec_result++))
        return 1
    fi

    if [ "$mode" -eq 0 ]; then
        test "$actual_result"x != "$expect_result"x && {
            test -n "$error_log" && LOG_ERROR "$error_log"
            ((exec_result++))
            LOG_ERROR "${BASH_SOURCE[1]} line ${BASH_LINENO[0]}"
            if [ "$exit_mode" -eq 1 ]; then
                exit 1
            fi
        }
    else
        test "$actual_result"x == "$expect_result"x && {
            test -n "$error_log" && LOG_ERROR "$error_log"
            ((exec_result++))
            LOG_ERROR "${BASH_SOURCE[1]} line ${BASH_LINENO[0]}"
            if [ "$exit_mode" -eq 1 ]; then
                exit 1
            fi
        }
    fi

    return 0
}

function CASE_RESULT() {
    case_re=$1

    test -z "$exec_result" && {
        test "$case_re" -eq 0 && {
            LOG_INFO "succeed to execute the case."
            exec_result=""
            exit 0
        }
        LOG_ERROR "failed to execute the case."
        exit "$case_re"
    }

    test "$exec_result" -gt 0 && {
        LOG_ERROR "failed to execute the case."
        # 失败次数直接当退出码会与平台的判定码撞码：255 被判 skipped、247 被判
        # conflict。只有真到 >=255 次失败才封顶到 254（仍是失败），其余保持原值。
        if [ "$exec_result" -ge 255 ]; then
            LOG_WARN "failed assertion count capped at 254 (was ${exec_result})"
            exit 254
        fi
        exit "$exec_result"
    }
    LOG_INFO "succeed to execute the case."
    exit "$exec_result"
}

# openRuyi riscv64 镜像不带 procps(pgrep/pkill/pidof)，且 procps-ng 与
# coreutils 的 /usr/bin/uptime 硬冲突无法安装。以下三个函数用 /proc 提供
# 等价的进程查找/清理能力，供用例脚本与框架层在无 procps 平台复用。
# /proc 是内核接口，不依赖任何包；在 x86_64/openEuler 等有 procps 的
# 平台上这些函数同样可用（语义与 pgrep/pkill 一致）。

# 按进程名(comm 精确匹配)返回全部 PID，等价 pgrep <name> / pidof <name>。
function proc_pids_by_name() {
    local name=$1
    local p
    for p in /proc/[0-9]*; do
        [ -r "$p/comm" ] || continue
        [ "$(cat "$p/comm")" = "$name" ] && echo "${p#/proc/}"
    done
}

# 按命令行全文(cmdline 包含 pattern)返回全部 PID，等价 pgrep -f <pattern>。
function proc_pids_by_cmdline() {
    local pattern=$1
    local p
    for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q "$pattern" && echo "${p#/proc/}"
    done
}

# 按 PID 列表杀进程，等价 pkill -9 <pid...> / kill -9 <pid...>。
# 用法：proc_kill_pids $(proc_pids_by_name dnf)
# 注意：没有匹配到进程时 pids 为空、kill 不执行，函数必须返回 0。
# 之前直接靠 `[ -n "$pids" ] && kill ...` 作为默认返回值，无进程时
# 返回 1，导致用例里 `proc_kill_pids $(...); CHECK_RESULT $?` 误报失败。
function proc_kill_pids() {
    local pids=$*
    if [ -n "$pids" ]; then
        kill -9 $pids 2>/dev/null
    fi
    return 0
}

function POST_TEST_DEFAULT() {
    LOG_INFO "$0 post_test"
}

function main() {
    # 只执行一次清理
    __TRAP_EXECUTED=0
    # 每个进程只打一条 [case-timing] end：TERM 路径先打 reason=signal，随后
    # `exit 143` 触发的 EXIT trap 看到本标志已置 1，不再打第二条。与
    # __TRAP_EXECUTED（管 post_test）分开，避免 stage 门禁语义被合并。
    __CT_END_PRINTED=0
    # 记录用例推进到哪一步：init -> config -> pre -> run。
    # post_test 里常含 fdisk/pvremove/wipefs 等破坏性清理动作，只有在 pre_test
    # 已经开始（磁盘环境可能已被改动）之后才允许执行；否则像 config_params 里
    # exit 255 这种“跳过”场景也会触发清理，把本不该动的盘清掉。
    __MAIN_STAGE=init
    handle_signal() {
        local __ct_rc=$?
        local __ct_reason=exit
        local __ct_exit=${__ct_rc}
        # $? 必须在任何其它语句之前取：EXIT trap 进入后 LOG_* 会把它改写成 0。
        # reason 四值互斥：exit / signal / skip / conflict。exit= 一律取该路径
        # 实际将要执行的退出码：无参数路径才用入口 $?；信号 143、NOPKG 255、
        # PKGCONFLICT 247。信号路径的 $? 只是"信号到达前最后一条命令的状态"，
        # 放 interrupted_rc 供追查，不参与分类。
        # 分析端口径：reason ∈ {exit, skip} 属正常路径（skip 是"包不存在，跳过"）；
        # exit=255 是平台判 skipped 的依据，绝不能写成 0。
        case "${1:-}" in
            SIGTERM_ABORT) __ct_reason=signal; __ct_exit=143 ;;
            NOPKG) __ct_reason=skip; __ct_exit=255 ;;
            PKGCONFLICT) __ct_reason=conflict; __ct_exit=247 ;;
        esac
        # end 行先于 post_test 落盘，配置/init 阶段退出同样打印（stage 门禁只管
        # 跑不跑 post_test，不管打不打日志）。非 EXIT 路径先打，随后 EXIT trap
        # 进来时本标志已置 1，不再重复。
        if [ "${__CT_END_PRINTED:-0}" -eq 0 ]; then
            __CT_END_PRINTED=1
            if [ "${__ct_reason}" = "exit" ]; then
                LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=${__ct_exit} reason=exit exec_result=${exec_result:-0}"
            else
                LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=${__ct_exit} reason=${__ct_reason} exec_result=${exec_result:-0} interrupted_rc=${__ct_rc}"
            fi
        fi
        if [ $__TRAP_EXECUTED -eq 0 ]; then
            __TRAP_EXECUTED=1
            case $__MAIN_STAGE in
                pre | run)
                    # 选盘阶段就已中止（disk_select_lib.sh 的 __abort_test_disk）：
                    # 一块测试盘都没被改动过，local_disk* 全为空，此时跑 post_test
                    # 会让 `pvremove -f /dev/${local_disk}` 退化成清理 /dev/ 目录。
                    if [ "${__TEST_DISK_ABORT:-0}" = "1" ]; then
                        LOG_WARN "test disk selection aborted before touching any disk, skip post_test."
                    elif [ -n "$(type -t post_test)" ]; then
                        post_test
                        local __pt_rc=$?
                        LOG_INFO "post_test done rc=${__pt_rc}"
                    else
                        POST_TEST_DEFAULT
                        local __pt_rc=$?
                        LOG_INFO "post_test done rc=${__pt_rc}"
                    fi
                    ;;
                *)
                    if [ -z "$(type -t post_test)" ]; then
                        POST_TEST_DEFAULT
                    else
                        LOG_WARN "case stopped at stage ${__MAIN_STAGE}, skip post_test to avoid touching disks."
                    fi
                    ;;
            esac
        fi
        if [ $# -gt 0 ]; then
            if [ "$1" == "NOPKG" ]; then
                exit 255
            elif [ "$1" == "PKGCONFLICT" ]; then
                exit 247
            elif [ "$1" == "SIGTERM_ABORT" ]; then
                LOG_WARN "aborted by signal, result will be recorded as 143"
                exit 143
            fi
        fi
    }
    trap 'handle_signal SIGTERM_ABORT; exit 143' TERM INT HUP || exit 1
    trap handle_signal EXIT || exit 1
    trap "handle_signal NOPKG" SIGRTMIN || exit 255
    trap "handle_signal PKGCONFLICT" SIGRTMIN+1 || exit 247

    if ! rpm -qa | grep expect >/dev/null 2>&1; then
        # 带超时与重试的 expect 安装：dnf 挂起时不拖死整个用例会话，
        # 失败仅告警（非致命），保持既有"静默继续"语义。
        local _install_expect=0
        local _try
        for _try in 1 2 3; do
            if timeout 120 dnf -y install expect; then
                _install_expect=1
                break
            fi
            proc_kill_pids $(proc_pids_by_name dnf)
            rm -f /var/cache/dnf/*.pid 2>/dev/null
            sleep 5
        done
        test $_install_expect -eq 0 && LOG_WARN "expect install failed, continue anyway"
    fi

    if [ -n "$(type -t config_params)" ]; then
        config_params
        __MAIN_STAGE=config
    fi

    if [ -n "$(type -t pre_test)" ]; then
        __MAIN_STAGE=pre
        pre_test
    fi

    if [ -n "$(type -t run_test)" ]; then
        __MAIN_STAGE=run
        LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
        run_test
        CASE_RESULT $?
    fi
}

# firewalld 新版本启动后 firewall-cmd 未必立即可用；用例侧统一等待就绪。
function FIREWALLD_WAIT_READY() {
    local timeout=${1:-60}
    local elapsed=0
    while [ "${elapsed}" -lt "${timeout}" ]; do
        if sudo firewall-cmd --state 2>/dev/null | grep -q '^running$'; then
            return 0
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    LOG_ERROR "firewalld did not become running within ${timeout}s"
    sudo firewall-cmd --state 2>&1 || true
    return 1
}

function FIREWALLD_START() {
    sudo systemctl start firewalld
    FIREWALLD_WAIT_READY "${1:-60}"
}

function FIREWALLD_RESTART() {
    sudo systemctl restart firewalld
    FIREWALLD_WAIT_READY "${1:-60}"
}

function FIREWALLD_START_REMOTE() {
    local node=${1:-2}
    local timeout=${2:-60}
    P_SSH_CMD --node "${node}" --cmd "systemctl start firewalld; i=0; while [ \$i -lt ${timeout} ]; do firewall-cmd --state 2>/dev/null | grep -q '^running\$' && exit 0; sleep 1; i=\$((i + 1)); done; firewall-cmd --state; exit 1"
}

function ensure_ssh_client() {
    command -v ssh >/dev/null 2>&1 && return 0
    DNF_INSTALL "openssh-clients"
    command -v ssh >/dev/null 2>&1
}

function FIREWALLD_KERNEL_LOG() {
    if [ -f /var/log/messages ]; then
        cat /var/log/messages
    else
        journalctl -k --no-pager --since "10 min ago" 2>/dev/null
    fi
}

function FIREWALLD_AUDIT_LOG() {
    if [ -f /var/log/audit/audit.log ]; then
        cat /var/log/audit/audit.log
    elif command -v ausearch >/dev/null 2>&1; then
        ausearch -m NETFILTER_PKT --raw 2>/dev/null
    else
        journalctl -k --no-pager --since "10 min ago" 2>/dev/null
    fi
}

function AUDITD_START() {
    command -v auditctl >/dev/null 2>&1 || DNF_INSTALL "audit"
    systemctl start auditd 2>/dev/null || true
    local elapsed=0
    while [ "${elapsed}" -lt 10 ]; do
        if systemctl is-active --quiet auditd; then
            return 0
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    LOG_ERROR "auditd is not active; kernel audit may be disabled (audit=0/off or CONFIG_AUDIT=n)"
    return 1
}

function AUDITD_STOP() {
    local pid
    pid=$(cat /run/audit/auditd.pid 2>/dev/null)
    if [ -n "${pid}" ]; then
        kill -TERM "${pid}" 2>/dev/null || true
    else
        systemctl kill -s TERM auditd 2>/dev/null || true
    fi
    local elapsed=0
    while [ "${elapsed}" -lt 10 ]; do
        systemctl is-active --quiet auditd || return 0
        sleep 1
        elapsed=$((elapsed + 1))
    done
    return 1
}

function AUDITD_RESTART() {
    local pid
    if systemctl is-active --quiet auditd; then
        pid=$(cat /run/audit/auditd.pid 2>/dev/null)
        if [ -n "${pid}" ]; then
            kill -HUP "${pid}" 2>/dev/null || return 1
        else
            systemctl kill -s HUP auditd 2>/dev/null || return 1
        fi
        sleep 1
        systemctl is-active --quiet auditd
        return $?
    fi
    AUDITD_START
}

function AUDITD_RELOAD() {
    AUDITD_RESTART
}
