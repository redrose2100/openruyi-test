#!/bin/bash
# #############################################
# @Desc    : 实测 dnf install texlive texlive-texmf 是否在 %post 阶段卡住
#            背景：247/pkg-mathjax 观察到装包 30 分钟以上未返回（仅一次样本，未复现）
#            本探针只取读数，不认定缺陷
# @License : Mulan PSL v2
# #############################################
# 判读口径（写死在日志里，便于事后对账）：
#   ctrl_elapsed     对照：装小包 jq，验证 dnf 与仓库通路正常
#   main_elapsed     主测：装 texlive + texlive-texmf，上限 2700s
#   main_rc          0=装完   124=被本探针 timeout 终止（即卡住）   其它=失败原因见 tail
#   noscript_elapsed 对照组：仅在主测卡住时执行，--setopt=tsflags=noscripts 跳过脚本
#   ps: ... etimes   etimes 是真实存活秒数；**不能把 PID 列当 elapsed**
source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=3000

PROBE_LAST_RC=0
PROBE_LAST_TIMEDOUT=0

function _probe_dnf() {
    local tag="$1" tmo="$2"
    shift 2
    local t0 t1
    t0=$(date +%s)
    timeout "${tmo}" dnf -y "$@" >"/tmp/dnf_${tag}.log" 2>&1
    PROBE_LAST_RC=$?
    t1=$(date +%s)
    PROBE_LAST_TIMEDOUT=0
    [ "${PROBE_LAST_RC}" -eq 124 ] && PROBE_LAST_TIMEDOUT=1
    echo "PROBE ${tag}_elapsed=$((t1 - t0)) ${tag}_rc=${PROBE_LAST_RC} ${tag}_timedout=${PROBE_LAST_TIMEDOUT}"
    echo "PROBE ${tag}_logsize=$(wc -c <"/tmp/dnf_${tag}.log" 2>/dev/null)"
    tail -6 "/tmp/dnf_${tag}.log" 2>/dev/null | sed "s/^/PROBE ${tag}_tail: /"
}

function _dump_lock_holders() {
    echo "PROBE lock_begin"
    if command -v fuser >/dev/null 2>&1; then
        fuser -v /var/lib/rpm/.rpm.lock 2>&1 | sed 's/^/PROBE lock: /'
    else
        echo "PROBE lock=UNAVAILABLE reason=fuser-not-installed"
    fi
    ps -eo pid,ppid,etimes,stat,args 2>/dev/null |
        grep -E 'updmap|fmtutil|texhash|rpm-tmp|dnf ' |
        grep -v grep | sed 's/^/PROBE ps: /'
    echo "PROBE lock_end"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    echo "PROBE date=$(date +'%F %T %z')"
    echo "PROBE kernel=$(uname -r) arch=$(uname -m) nproc=$(nproc)"
    echo "PROBE mem=$(free -m | awk '/Mem:/{print $2"MB total,"$7"MB avail"}')"
    echo "PROBE disk_root=$(df -h / | awk 'NR==2{print $4" avail"}')"
    echo "PROBE osrelease=$(grep -E '^(NAME|VERSION)=' /etc/os-release | tr '\n' ' ')"
    echo "PROBE rpm_q_pre=$(rpm -q texlive texlive-texmf 2>&1 | tr '\n' ' ')"
    echo "PROBE repo=$(dnf repolist 2>/dev/null | awk 'NR==2{print $1}')"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    _probe_dnf ctrl 600 install jq

    _probe_dnf main 2700 install texlive texlive-texmf
    local main_rc=${PROBE_LAST_RC} main_to=${PROBE_LAST_TIMEDOUT}

    echo "PROBE rpm_q_after_main=$(rpm -q texlive texlive-texmf 2>&1 | tr '\n' ' ')"
    _dump_lock_holders

    if [ "${main_to}" -eq 1 ] || [ "${main_rc}" -ne 0 ]; then
        echo "PROBE main_incomplete=1 reason=rc:${main_rc},timedout:${main_to}"
        _probe_dnf noscript 900 --setopt=tsflags=noscripts install texlive texlive-texmf
        echo "PROBE rpm_q_after_noscript=$(rpm -q texlive texlive-texmf 2>&1 | tr '\n' ' ')"
        _dump_lock_holders
    else
        echo "PROBE main_incomplete=0"
    fi

    echo "PROBE done"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if rpm -q texlive >/dev/null 2>&1; then
        echo "PROBE cleanup=dnf_remove"
        timeout 600 dnf -y remove texlive texlive-texmf >/dev/null 2>&1
        echo "PROBE cleanup_rc=$?"
    else
        echo "PROBE cleanup=none"
    fi
    LOG_INFO "End to restore the test environment."
}

main "$@"
