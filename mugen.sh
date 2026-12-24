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
# @Date    : 2021-04-20 15:12:00
# @License : Mulan PSL v2
# @Version : 1.0
# @Desc    :
#####################################
# shellcheck disable=SC2181,SC1090,SC2086

OET_PATH=$(
    cd "$(dirname "$0")" || exit 1
    pwd
)
export OET_PATH

# mugen 自己能被观测到的最早时刻：用例超时日志里的 startup_overhead 以它为起点，
# 算到 exec_case 打开用例日志为止。ssh 建链发生在 mugen 启动之前，框架内部看不到。
MUGEN_START_EPOCH=$(date +%s 2>/dev/null)

# shellcheck disable=SC1091
source "${OET_PATH}"/libs/locallibs/common_lib.sh

if [[ -d "/etc/mugen" ]]; then
    export conf_file="/etc/mugen/mugen.json"
else
    export conf_file="${OET_PATH}/conf/mugen.json"
fi

TIMEOUT="30m"
IDLE_TIMEOUT="120"
# 用例超时宽限（秒）：**只算内层**。EXECUTE_T 是**ssh exec 窗口**而不是用例运行
# 时长，启动开销实测同一套用例在 testTask/200 是 14s、在 testTask/188 是 29s。
# inner grace only: runner clock starts at ssh dispatch; this clock starts at sleep_wait launch.
# outer must satisfy: outer_grace > startup_overhead(29) + inner_grace + KILL_GRACE(30) + margin(15)
# => inner 15 with outer 90 (runner DEFAULT_EXECUTE_T_GRACE).  29+15+30+15=89 <= 90
# 不等式写法：startup(29) + inner(15) + KILL_GRACE(30) + margin(15) <= 90。
# 时间轴：T+0 runner 派发 ssh -> T+29 mugen 起跑（最坏启动开销）-> 内层 deadline
# = mugen 起跑 + EXECUTE_T + 15 -> 内层 SIGTERM 后再等 KILL_GRACE(30) 才 SIGKILL
# -> 外层 deadline = T + EXECUTE_T + 90。
# 宽限只加在超时判定上：判定用 EXECUTE_T+EXECUTE_T_GRACE，用例脚本里的
# EXECUTE_T 原文不改写，正常结束的用例耗时也不受影响。
# 默认 15：外层 90 扣掉最坏启动开销 29、KILL_GRACE 30、余量 15 后只剩 16，内层取 15。
# 环境变量 EXECUTE_T_GRACE 可覆盖；值不可用时告警并退回默认 15，0 表示关闭宽限。
EXECUTE_T_GRACE_DEFAULT=15
# 钉住 sleep_wait.py 的 SIGTERM->SIGKILL 窗口：它参与外层宽限的预算
# （29+15+30+15=89<=90），所以不能由环境变量漂移。必须在任何 SLEEP_WAIT 调用
# 之前 export——sleep_wait.py 在进程启动时读这个值，之后 export 对已起的子进程无效。
# sleep_wait.py 自己已经有默认 30，但**默认值可以被改**，这里的 export 是本轮
# 实际取值：门禁 check_exect_grace.py 比对的就是这两处是否一致。
export SLEEP_WAIT_KILL_GRACE=30
# 当前用例的 EXECUTE_T 原文与实际用掉的宽限秒数：仅用于超时判定与超时日志，
# 不写回用例脚本，也不参与通过/失败判定。
EXECUTE_T_VALUE=""
EXECUTE_T_GRACE_USED=0
# 内层窗口：mugen 启动 -> 用例命令下发（用例日志打开）的秒数，是 runner 侧
# 14/29s 的下界（ssh 建链发生在 mugen 启动之前，框架内部看不到）。算不出来时
# 保持空值，超时日志里整段省略该字段，不猜。
STARTUP_OVERHEAD=""
COMMAND_X="no"
COMMAND_S="no"
COPY_DONE="no"
CASE_NUM=0
SUCCESS_NUM=0
FAIL_NUM=0
SKIP_NUM=0

# 远端部署根目录。root 登录沿用历史路径 /mugen_re；
# 非 root 登录无写根权限，改用该用户 $HOME/mugen_re。
REMOTE_BASE="/mugen_re"

function resolve_remote_base() {
    local remote_user remote_home

    eval "remote_user=\${NODE1_USER-root}"
    if [ "${remote_user}"x = "root"x ]; then
        REMOTE_BASE="/mugen_re"
    else
        remote_home=$(python3 "${OET_PATH}"/libs/locallibs/ssh_cmd.py \
            --node 1 --print-home 2>/dev/null | tr -d '\r\n')
        # 解析失败或落到 / 时退回根目录写法，保持与 root 场景一致
        if [ -z "${remote_home}" ] || [ "${remote_home}"x = "/"x ]; then
            LOG_WARN "Failed to resolve remote HOME for user ${remote_user}, fallback to /mugen_re."
            REMOTE_BASE="/mugen_re"
        else
            REMOTE_BASE="${remote_home%/}/mugen_re"
        fi
    fi

    export REMOTE_BASE
    LOG_INFO "Remote deploy base: ${REMOTE_BASE} (user: ${remote_user})"
}

function usage() {
    printf "Usage:  \n
    -c: configuration environment of test framework\n
    -a: execute all use cases\n
    -f: designated test suite\n
    -r: designated test case\n
    -x: the shell script is executed in debug mode\n
    -b: do make for test suite if test suite path have makefile or Makefile file\n
    -s: runing test case at remote NODE1
    -m: Modify the configuration file that comes with the test case
    \n
    Example:
        run all cases:
          normal mode:
            bash mugen.sh -a
          debug mode:
            bash mugen.sh -a -x

        run test suite:
          normal mode:
            bash mugen.sh -f test_suite
          debug mode:
            bash mugen.sh -f test_suite -x

        run test case:
          normal mode:
            bash mugen.sh -f test_suite -r test_case
          debug mode:
            bash mugen.sh -f test_suite -r test_case -x

        run at remote:
          normal mode:
            bash mugen.sh -a -s
            bash mugen.sh -f test_suite -s
            bash mugen.sh -f test_suite -r test_case -s
          debug mode:
            bash mugen.sh -a -s -x
            bash mugen.sh -f test_suite -s -x
            bash mugen.sh -f test_suite -r test_case -s -x
        \n
	configure env of test framework:
	    bash mugen.sh -c --ip \$ip --password \$passwd --user \$user --port \$port\n
          if want run at remote should add --run_remote
          if want run at remote copy all testcase once add --put_all
    \n
    configure env of test case:
            bash mugen.sh -m --suite \$suite --conf \$conf --key \$key --value \$value\n
    \n
    do make for test suite:
        for all test suite:
            bash mugen.sh -b -a
        for one test suite:
            bash mugen.sh -b test_suite\n"
}

function deploy_conf() {
    python3 "${OET_PATH}"/libs/locallibs/write_conf.py "$@"
    test $? -ne 0 && exit 1 || exit 0
}

function modify_conf() {
    python3 "${OET_PATH}"/libs/locallibs/modify_conf.py "$@"
    test $? -ne 0 && exit 1 || exit 0
}

# 多机判定需要"给了几台机器"。平台声明的 machineNum 不在本仓（生成 mugen.env 的
# 代码在 runner 镜像里，不可版本追踪），只能由注入的 NODE<N>_IPV4 / NODE<N>_IPV6
# 反推，所以这个值是观测值、不是声明值，用 MULTINODE_SOURCE 标出来源。
#
# 结果只导出 _MUGEN_ALLOCATED，不导出任何机器数变量给用例进程读：obmm 那族用例在
# 用例进程里裸赋值一个同名变量（NUMA 节点数），框架一旦导出，之后所有 lib 读到的就是
# 猜出来的机器数（1 台 NUMA=4 ⇒ 以为给了 4 台）。外部输入只认 MUGEN_MACHINE_NUM：只有
# runner 会设这个名字，见到数字即按 source=runner 采用，它与用例里的同名变量刻意不同名。
# 一行一个格式：MULTINODE derive allocated=<M> nodes_present=<列表> source=runner|derived
function derive_multinode_source() {
    local _n _addr _present="" _allocated=0 _source=derived
    for _n in 1 2 3 4 5 6 7 8 9; do
        eval "_addr=\${NODE${_n}_IPV4-}"
        [ -n "${_addr}" ] || eval "_addr=\${NODE${_n}_IPV6-}"
        [ -n "${_addr}" ] || continue
        _allocated=$((_allocated + 1))
        _present="${_present}${_present:+,}${_n}"
    done
    # 外部输入第一顺位：runner 设了 MUGEN_MACHINE_NUM 就用它，节点列表仍按实注入打
    if printf '%s' "${MUGEN_MACHINE_NUM-}" | grep -qE '^[0-9]+$'; then
        _allocated="${MUGEN_MACHINE_NUM}"
        _source=runner
    fi
    export _MUGEN_ALLOCATED="${_allocated}"
    export MULTINODE_SOURCE="${_source}"
    LOG_INFO "MULTINODE derive allocated=${_MUGEN_ALLOCATED} nodes_present=${_present} source=${_source}"
}

function load_conf() {
    rm -rf "${OET_PATH}"/results

    export_var=$(python3 "${OET_PATH}"/libs/locallibs/read_conf.py env-var)
    test $? -ne 0 && exit 1

    $export_var

    # 源完 conf/mugen.env 之后先算一次多机机器数，跑的每个用例都继承这组值
    derive_multinode_source

    env_conf="$(echo -e "$conf_file" | sed -e 's/json/env/')"
    printf "%s\n" "$export_var" >"$env_conf"

    if [[ $COMMAND_S == "yes" ]]; then
        env_path="$(echo -e "$conf_file" | sed -e 's/mugen.json//')"
        resolve_remote_base
        SFTP put --node 1 --remotedir "${REMOTE_BASE}/conf/" --localdir "$env_path" --localfile "mugen.env"
    fi
}

# 用例声明的 EXECUTE_T（"30m" 之类）；缺失或不可解析时回落 30m。
# 只读用例脚本文本，不碰同名环境变量（那是用例自己的变量，框架导出会撞名）。
function case_execute_t() {
    local _case=$1 _value
    _value=$(grep -m1 -h -E '^[[:space:]]*EXECUTE_T=' "${_case}".* 2>/dev/null | head -n 1 | sed -E 's/^[[:space:]]*EXECUTE_T=//')
    _value=$(printf '%s' "$_value" | tr -d "\"'")
    if [ -z "$_value" ] || ! printf '%s' "$_value" | grep -qE '^[0-9]+[hms]?$'; then
        [ -n "$_value" ] && LOG_WARN "EXECUTE_T value not usable: [$_value], falling back to 30m" >&2
        _value="30m"
    fi
    printf '%s' "${_value}"
}

# 把 "30m" / "1800" / "2h" 归一成秒；不可解析返回 1。
function duration_seconds() {
    local _value=$1 _num _unit
    case "${_value}" in
    *h)
        _num=${_value%h}
        _unit=h
        ;;
    *m)
        _num=${_value%m}
        _unit=m
        ;;
    *s)
        _num=${_value%s}
        _unit=s
        ;;
    *)
        _num=${_value}
        _unit=s
        ;;
    esac
    printf '%s' "${_num}" | grep -qE '^[0-9]+$' || return 1
    case "${_unit}" in
    h) printf '%s' $((_num * 3600)) ;;
    m) printf '%s' $((_num * 60)) ;;
    *) printf '%s' $((_num)) ;;
    esac
}

function generate_result_file() {
    local suite=$1
    local case=$2
    local exitcode=$3

    if [ "$exitcode" -eq 0 ]; then
        LOG_INFO "The case exit by code $ret_code."
        ((SUCCESS_NUM++))
        result="succeed"
    elif [ "$exitcode" -eq 255 ]; then
        LOG_ERROR "The case exit by code $ret_code."
        ((SKIP_NUM++))
        result="skipped"
    else
        LOG_ERROR "The case exit by code $ret_code."
        ((FAIL_NUM++))
        result="failed"
    fi

    local result_path="$OET_PATH/results/$suite/$result"
    mkdir -p "$result_path"
    touch "$result_path"/"$case"
}

# MULTINODE_SKIP 以 mugen stdout 为准、用例日志为副本：把用例日志里的跳过原因原样
# （同一行、同一格式）打到 stdout，避免统计只能依赖 CHECK_ENV 的日志重定向。
function _mugen_echo_skip_marker() {
    local _log=$1 _line
    [ -f "${_log}" ] || return 0
    while IFS= read -r _line; do
        printf '%s\n' "${_line}"
    done < <(grep -E '^MULTINODE_SKIP node=[0-9]+ allocated=[0-9]+ case=' "${_log}" 2>/dev/null)
}

# 宽限秒数：环境变量 EXECUTE_T_GRACE 优先，非法值告警后退回默认值（0 = 关闭）。
function execute_t_grace_seconds() {
    local grace=${EXECUTE_T_GRACE:-${EXECUTE_T_GRACE_DEFAULT}}
    if ! [[ "$grace" =~ ^[0-9]+$ ]]; then
        LOG_WARN "EXECUTE_T_GRACE value not usable: [$grace], falling back to ${EXECUTE_T_GRACE_DEFAULT}s"
        grace=${EXECUTE_T_GRACE_DEFAULT}
    fi
    printf '%s\n' "$grace"
}

# 用例被 deadline 杀掉时的唯一日志点：同时给出用例原始 EXECUTE_T 与实际用掉的
# 宽限，读日志的人能区分「用例真的超预算」与「启动开销吃掉了预算」。
# startup_overhead_mugen 与 runner 的 startup_overhead 不是同一个窗口，
# 故意用不同字段名，避免拿内层数去套外层预算。
function log_case_timeout() {
    local overhead=""
    if [[ "${STARTUP_OVERHEAD:-}" =~ ^[0-9]+$ ]]; then
        overhead=" startup_overhead_mugen=${STARTUP_OVERHEAD}s"
    fi
    LOG_WARN "The case execution timeout. EXECUTE_T=${EXECUTE_T_VALUE:-unknown} grace_used=${EXECUTE_T_GRACE_USED:-0} deadline=${TIMEOUT}s${overhead}"
}

function exec_case() {
    local cmd=$1
    local log_path=$2
    local case_name=$3
    local test_suite=$4
    local log_file="$log_path/$(date +%Y-%m-%d_%H-%M-%S).log"

    local case_log="$log_path/$(date +%Y-%m-%d_%H-%M-%S).log"

    exec 6>&1
    exec 7>&2
    exec >>"$case_log" 2>&1

    # startup_overhead_mugen：mugen 启动到用例日志被打开（用例命令即将下发）的
    # 秒数。日志打开即首行可观测时刻；不把 ssh 建链算进来（看不到），所以它是
    # runner 侧 14/29s 的下界，字段名必须与 runner 的口径区分开。
    STARTUP_OVERHEAD=""
    local log_open_epoch
    if [[ "${MUGEN_START_EPOCH:-}" =~ ^[0-9]+$ ]] && [ -f "$case_log" ]; then
        log_open_epoch=$(date +%s 2>/dev/null)
        if [[ "$log_open_epoch" =~ ^[0-9]+$ ]] && [ "$log_open_epoch" -ge "$MUGEN_START_EPOCH" ]; then
            STARTUP_OVERHEAD=$((log_open_epoch - MUGEN_START_EPOCH))
        fi
    fi

    SLEEP_WAIT "$TIMEOUT" "$cmd" 1 "$IDLE_TIMEOUT"
    ret_code=$?

    # 超时结论先写进用例日志（此时 stdout/stderr 仍指向该日志）；控制台侧在
    # 清理残留进程之后再打同一行，两处口径一致。
    test "$ret_code"x == "143"x && log_case_timeout

    exec 1>&6 6>&-
    exec 2>&7 7>&-

    _mugen_echo_skip_marker "$log_file"

    test "$ret_code"x == "143"x && {
        # sleep_wait 已对已知会话首进程执行过 killpg；这里优先复用该会话，
        # pgrep 只兜底不在会话里的残留。跳过 $$/$PPID，命令文本含 mugen.sh
        # 时也不会把自己的 shell 杀掉。
        session_pid=""
        if [ -s /tmp/mugen_timeout_session ]; then
            session_pid=$(cat /tmp/mugen_timeout_session 2>/dev/null)
            rm -f /tmp/mugen_timeout_session
        fi
        pids="$session_pid"
        skipped=0
        for pid in $(pgrep -f -- "$cmd" 2>/dev/null); do
            case " $pids " in
                *" $pid "*) continue ;;
            esac
            if [ "$pid" = "$$" ] || [ "$pid" = "$PPID" ]; then
                skipped=$((skipped + 1))
            else
                pids="$pids $pid"
            fi
        done
        killed=0
        for pid in ${pids}; do
            pid_tree=$(pstree -p "$pid" 2>/dev/null | grep -o '([0-9]*)' | tr -d '()')
            if [ -n "$pid_tree" ]; then
                kill -9 ${pid_tree} 2>/dev/null
                killed=$((killed + $(echo "${pid_tree}" | wc -w)))
            elif kill -0 "$pid" 2>/dev/null; then
                kill -9 "$pid" 2>/dev/null && killed=$((killed + 1))
            fi
        done
        LOG_WARN "killed ${killed} leftover pid(s), ${skipped} skipped as self/parent"
        log_case_timeout
    }

    generate_result_file "$test_suite" "$case_name" "$ret_code"
}

function run_test_case() {

    local test_suite=$1
    local test_case=$2
    export exec_result

    if [[ -z "$test_suite" || -z "$test_case" ]]; then
        LOG_ERROR "Parameter(test suite or test case) loss."
        exit 1
    fi

    # 每个用例重置：解析出 EXECUTE_T 之前的 skip/环境不满足路径里 exec_case
    # 也可能进超时日志，残留上一个用例的数字会让日志说谎。
    EXECUTE_T_VALUE=""
    EXECUTE_T_GRACE_USED=0

    suite_json=$(find_suite_json "$test_suite") || return $?

    find_err_file=$(mktemp)
    result_files=$(find "${OET_PATH}"/results/"${test_suite}" -name "${test_case}" 2>"${find_err_file}")
    cleaned_results=0
    for result_file in $result_files; do
        if [ -f "$result_file" ]; then
            rm -rf "$result_file" && cleaned_results=$((cleaned_results + 1))
        fi
    done
    if [ "${cleaned_results}" -gt 0 ]; then
        LOG_INFO "clean stale results: ${cleaned_results} file(s) for ${test_case}"
    fi
    if [ -s "${find_err_file}" ]; then
        LOG_WARN "clean stale results: find reported: $(tr '\n' ' ' <"${find_err_file}")"
    fi
    rm -f "${find_err_file}"

    suite_path=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key path)
    test $? -ne 0 && return 1
    test -d "$suite_path" || {
        LOG_ERROR "Path value:${suite_path} in a JSON file that does not exist in the environment."
        return 1
    }

    if ! grep -q "$test_case" "$suite_json"; then
        LOG_ERROR "In the suite2cases directory, Can't find the case name:${test_case} in the file of testsuite:${test_suite}."
        # 只有 -r 能走到这里（-a/-f 的用例名本来就来自 json）：请求的用例不在套内
        # 是我们自己配错，先落标记；退出码保持原样，-r 最终仍按统计行 exit ${FAIL_NUM}。
        write_config_error_marker "$test_suite" "case_not_in_suite" \
            "case '${test_case}' is not listed in suite json: ${suite_json}" 1
        return 1
    fi

    mapfile -t case_path < <(find "${suite_path}" -name "${test_case}.*" | sed -e "s#/${test_case}.\(sh\|py\)##")
    test ${#case_path[@]} -gt 1 && {
        LOG_ERROR "Multiple identical test case scripts have been found under the test suite. Please check your use case scripts. Test suite path:${suite_path}"
        return 1
    }

    ((CASE_NUM++))

    log_path="${OET_PATH}/logs/${test_suite}/${test_case}"
    mkdir -p "${log_path}"
    local env_log="${log_path}/$(date +%Y-%m-%d_%H-%M-%S).log"

    LOG_INFO "start to run testcase:$test_case."

    if [ -z "${case_path[*]}" ]; then
        echo -e "Can't find the test script:$test_case, Please confirm whether the code is submitted." >>"$log_path"/"$(date +%Y-%m-%d_%H-%M-%S)".log 2>&1
        exec_case "exit 255" "$log_path" "$test_case" "$test_suite"
        return 1
    else
        CHECK_ENV "$suite_json" "${test_case}" >>"${env_log}" 2>&1
        if [ $? -ne 0 ]; then
            echo -e "The test environment don't meet the requirements, please check your environment." >>"${env_log}" 2>&1
            _mugen_echo_skip_marker "${env_log}"
            exec_case "exit 255" "$log_path" "$test_case" "$test_suite"
            return 1
        fi
    fi

    if [[ $COMMAND_S == "yes" && $COPY_DONE == "no" ]]; then
        remote_dir_clean=$(echo -e "${suite_path}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        P_SSH_CMD --node 1 --cmd "rm -rf $remote_dir_clean /tmp/mugen_oe_test_*"

        common_files=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key common-files)
        test $? -ne 0 && return 1

        for one_file in $common_files; do
            local_dir=${one_file%/*}
            local_file=${one_file##*/}
            remote_dir=$(echo -e "${local_dir}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
            SFTP put --node 1 --remotedir "$remote_dir" --remotefile "$local_file" --localdir "$local_dir" --localfile "$local_file"
            if [ $? -ne 0 ]; then
                LOG_ERROR "Copy $test_suite suite2cases to remote fail."
                return 1
            fi
        done

        remote_dir=$(echo -e "${case_path%/*}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        SFTP put --node 1 --remotedir "$remote_dir" --localdir "${case_path[*]}"
        test $? -ne 0 && return 1
    fi

    pushd "${case_path[*]}" >/dev/null || return 1

    local time_out
    time_out=$(case_execute_t "${test_case}")
    # 同一个额度归一成秒后导出：remote_reboot.py 的缺省 600s 回退预算也受它约束，
    # 默认路径（用例没写 EXECUTE_T ⇒ 30m）同样武装。
    # 变量名刻意不用 EXECUTE_T：461 个用例自己在写这个名字，框架导出同名会让它们的
    # 子进程读到框架那份（用例内赋值不改变父进程，但会改变它自己的子进程）。
    local case_budget_s case_deadline_epoch
    case_budget_s=$(duration_seconds "$time_out") || case_budget_s=1800
    # 绝对时刻而不是"剩余秒数"：跨进程各自读时钟会算出两个不同的剩余值，
    # deadline 是同一个数，R4 里 waited= 与 remaining= 一减就能对账。
    case_deadline_epoch=$(($(date +%s) + case_budget_s))
    export _MUGEN_CASE_BUDGET_S="$case_budget_s"
    export _MUGEN_CASE_DEADLINE_EPOCH="$case_deadline_epoch"
    LOG_INFO "_MUGEN_CASE_BUDGET_S=${case_budget_s} (from EXECUTE_T=${time_out}) _MUGEN_CASE_DEADLINE_EPOCH=${case_deadline_epoch}"
    # 内层宽限：EXECUTE_T 是 ssh exec 窗口，判定 = EXECUTE_T + EXECUTE_T_GRACE；
    # 归一成秒用 duration_seconds（与 clamp 到剩余墙钟共用同一个换算），
    # 用例脚本里的 EXECUTE_T 原文不改写。
    EXECUTE_T_VALUE=$time_out
    EXECUTE_T_GRACE_USED=$(execute_t_grace_seconds)
    local TIMEOUT=$((case_budget_s + EXECUTE_T_GRACE_USED))

    local script_type
    script_type=$(find . -name "${test_case}.*" | awk -F '.' '{print $NF}')

    if [[ "$script_type"x == "sh"x ]] || [[ "$script_type"x == "bash"x ]]; then
        if [ "$COMMAND_X"x == "yes"x ]; then
            run_cmd="bash -x ${test_case}.sh"
        else
            run_cmd="bash ${test_case}.sh"
        fi
    elif [ "$script_type"x == "py"x ]; then
        run_cmd="python3 ${test_case}.py"
    fi

    if [[ $COMMAND_S == "yes" ]]; then
        remote_case_path=$(echo -e "${case_path[*]}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        echo "$test_case" > /tmp/mugen_remote_case_name
        export MUGEN_SSH_NODE=1
        remote_cmd="bash -c 'trap \"\" SIGHUP; . ${REMOTE_BASE}/conf/mugen.env &&
                 export OET_PATH=${REMOTE_BASE} &&
                 pushd \"$remote_case_path\" >/dev/null || exit 1 &&
                 $run_cmd > /tmp/mugen_re.log 2>&1; __mugen_ret=\$?;
                 echo \"__MUGEN_RET__=\$__mugen_ret\" >> /tmp/mugen_re.log;
                 cat /tmp/mugen_re.log; rm -rf /tmp/mugen_re.log; popd >/dev/null;
                 exit \$__mugen_ret
                 '"
        run_cmd="python3 \"${OET_PATH}\"/libs/locallibs/ssh_cmd.py --node 1 --cmd \"${remote_cmd}\""
    fi

    exec_case "$run_cmd" "$log_path" "$test_case" "$test_suite"

    popd >/dev/null || return 1

    if [[ $COMMAND_S == "yes" && $COPY_DONE == "no" ]]; then
        remote_dir=$(echo -e "${suite_path}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        P_SSH_CMD --node 1 --cmd "rm -rf $remote_dir /tmp/mugen_oe_test_*"
    fi

    LOG_INFO "End to run testcase:$test_case."
}

function run_test_suite() {
    local test_suite=$1
    local on_error=${2-abort}

    local suite_json
    suite_json=$(find_suite_json "$test_suite") || {
        _find_rc=$?
        # python 日志层把 ERROR 写 stderr，只有候选路径在 stdout；shell 回退层整条都走
        # stdout。命令替换只会吞 stdout，所以有内容就原样补打，空则不打空行。
        if [ -n "${suite_json}" ]; then
            printf '%s\n' "${suite_json}"
        fi
        # -a 的坏套件记录统一用 "suite configuration error:" 前缀，重名单独点名，
        # 平台按这一个前缀即可归到套件级错误；-f/-r 文案保持不变。
        local _suite_err="suite configuration error: cannot resolve suite '${test_suite}' (rc=${_find_rc})"
        local _suite_kind="suite_not_found"
        if [ "${_find_rc}" -eq 2 ]; then
            _suite_kind="duplicate_suite"
        fi
        if [ "${on_error}" = "continue" ] && [ "${_find_rc}" -eq 2 ]; then
            _suite_err="suite configuration error: duplicate suite name (suite: ${test_suite})"
        fi
        suite_config_fail "${_suite_err}" "$on_error" "$test_suite" "$_suite_kind"
        return 1
    }
    require_suite_dir "$test_suite" "$on_error" || return 1

    local this_copy=false
    local suite_path=""
    if [[ $COMMAND_S == "yes" && $COPY_DONE == "no" && ${NODE1_COPY_ALL}x == "true"x ]]; then
        suite_path=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key path)
        test $? -ne 0 && return 1

        remote_dir=$(echo -e "${suite_path%/*}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        SFTP put --node 1 --remotedir "$remote_dir" --localdir "$suite_path"
        if [ $? -ne 0 ]; then
            LOG_ERROR "Copy $test_suite testcases to remote fail."
            return 1
        fi
        COPY_DONE="yes"
        this_copy=true
    fi

    local suite_cases
    suite_cases=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key cases-name) || {
        if [ -n "${suite_cases}" ]; then
            printf '%s\n' "${suite_cases}"
        fi
        suite_config_fail "suite configuration error: cannot read cases for '${test_suite}' (suite: ${test_suite})" "$on_error" "$test_suite"
        return 1
    }
    # json 的 cases 为空时原来一例都不跑、统计行写 0 例却 exit 0，平台只能当全绿。
    # 这是套件自己配错，按配置错误处理（-a 记录后跳过，-f/-r 立即 exit 2）。
    if [ -z "${suite_cases}" ]; then
        suite_config_fail "suite configuration error: suite json declares 0 cases (suite: ${test_suite})" "$on_error" "$test_suite" "zero_cases_executed"
        return 1
    fi
    for test_case in ${suite_cases}; do
        run_test_case "$test_suite" "$test_case"
    done

    if $this_copy; then
        remote_dir=$(echo -e "${suite_path}" | sed -e "s#${OET_PATH}#${REMOTE_BASE}#")
        P_SSH_CMD --node 1 --cmd "rm -rf $remote_dir"
    fi
}

function run_all_cases() {
    mapfile -t test_suites < <(find "${OET_PATH}"/suite2cases/ -type f -name "*.json" | awk -F '/' '{print $NF}' | sed -e 's/.json$//g' | sort -u)
    test ${#test_suites[@]} -eq 0 && {
        LOG_ERROR "Can't find recording about test_suites."
        return 1
    }

    local this_copy=false
    if [[ $COMMAND_S == "yes" && $COPY_DONE == "no" && ${NODE1_COPY_ALL}x == "true"x ]]; then
        local this_copy=true
    fi

    for test_suite in "${test_suites[@]}"; do
        run_test_suite "$test_suite" continue
        COPY_DONE="no"
        local this_copy=true
    done

    if $this_copy; then
        P_SSH_CMD --node 1 --cmd "rm -rf ${REMOTE_BASE}/testcases"
    fi
}

# 套件配置错误标记：results/<suite>/.config_error，四行固定键名，四种 kind：
#   suite_config_error=<duplicate_suite|suite_not_found|case_not_in_suite|zero_cases_executed>
#   suite_config_error_detail=<单行，不得含换行>
#   runner_cmd_rc=<mugen.sh 退出码>
#   at=<date -Is>
# 路径与 .retried 同目录：生产环境 OET_PATH 就是 /opt/os-autotest，展开即契约里的
# /opt/os-autotest/results/<suite>/.config_error。读方在 mugen-generator 的 runner，
# 不读这个文件的一方（旧 runner）只会当它不存在，不影响任何既有行为。
CONFIG_ERROR_MARKER=".config_error"

# 只在本来就 LOG_ERROR 的套件配置错误分支里调用；写失败只告警，绝不改退出码语义。
function write_config_error_marker() {
    local test_suite=${1-}
    local kind=$2
    local detail=${3-}
    local cmd_rc=${4-2}
    local marker_dir
    local marker_file

    # 没有套件名（例如 suite2cases 下一个 json 都没有）就无处落盘，保留原 LOG_ERROR。
    [ -n "${test_suite}" ] || return 0
    marker_dir="${OET_PATH}/results/${test_suite}"
    marker_file="${marker_dir}/${CONFIG_ERROR_MARKER}"

    # 读方逐行取键值：detail 里的换行/回车必须压平成空格，否则四行契约当场破。
    detail=$(printf '%s' "${detail}" | tr '\r\n' '  ')

    mkdir -p "${marker_dir}" 2>/dev/null
    {
        printf 'suite_config_error=%s\n' "${kind}"
        printf 'suite_config_error_detail=%s\n' "${detail}"
        printf 'runner_cmd_rc=%s\n' "${cmd_rc}"
        printf 'at=%s\n' "$(date -Is)"
    } >"${marker_file}" 2>/dev/null ||
        LOG_WARN "Failed to write suite config error marker: ${marker_file}"
    return 0
}

# 退出码语义（三支 mugen/os/openruyi 同源）：
#   正常跑完 -> exit "${FAIL_NUM}"，即失败用例数，0 表示全过；
#   2        -> 套件配置错误（重名 / 找不到 / 套件目录缺失 / json 声明 0 例 /
#               suite2cases 为空）。
#               -f/-r 立即中止；-a 跳过坏套件、跑完好套件后统一退出。
#               exit 2 之前照打统计行（-a 用已执行数，前置校验时 total 为 0）；
#   255      -> 用例级 skip（MULTINODE_SKIP 等），已被 generate_result_file 占用，不要挪用。
# 参数：$1 错误文案，$2 套件名（空则不写标记），$3 kind，缺省 suite_not_found。
function suite_config_abort() {
    if [ -n "${1-}" ]; then
        LOG_ERROR "$1"
    fi
    write_config_error_marker "${2-}" "${3-suite_not_found}" "${1-}" 2
    LOG_INFO "A total of ${CASE_NUM} use cases were executed, with ${SUCCESS_NUM} successes ${FAIL_NUM} failures and ${SKIP_NUM} skips."
    exit 2
}

# -a 遍历时单个套件配置错误只记录并跳过，跑完后统一 exit 2；-f/-r 单目标仍立即中止。
SUITE_CONFIG_ERRORS=0

function suite_config_error_record() {
    LOG_ERROR "$1"
    write_config_error_marker "${2-}" "${3-suite_not_found}" "${1-}" 2
    SUITE_CONFIG_ERRORS=$((SUITE_CONFIG_ERRORS + 1))
}

# 两种模式二选一：continue 记录后返回 1（跳过该套件），abort 立即统计后退出。
# 参数：$1 错误文案，$2 模式，$3 套件名，$4 kind；后两个透传给标记文件。
function suite_config_fail() {
    if [ "${2-abort}" = "continue" ]; then
        suite_config_error_record "$1" "${3-}" "${4-suite_not_found}"
        return 1
    fi
    suite_config_abort "$1" "${3-}" "${4-suite_not_found}"
}

# 套件配置正确但目录缺失时，run_test_case 只会 return 1，派发入口曾经据此 exit 0。
# json 里的 path 只有 suite_case.py 能正确解析（$OET_PATH 展开），所以这里多跑一次。
function require_suite_dir() {
    local test_suite=$1
    local on_error=${2-abort}
    local suite_dir

    suite_dir=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key path) || {
        if [ -n "${suite_dir}" ]; then
            printf '%s\n' "${suite_dir}"
        fi
        suite_config_fail "suite configuration error: cannot resolve suite path for '${test_suite}'" "$on_error" "$test_suite"
        return 1
    }
    test -d "$suite_dir" || {
        suite_config_fail "suite configuration error: suite directory not found: ${suite_dir} (suite: ${test_suite})" "$on_error" "$test_suite"
        return 1
    }
}

function statistic_result() {
    LOG_INFO "A total of ${CASE_NUM} use cases were executed, with ${SUCCESS_NUM} successes ${FAIL_NUM} failures and ${SKIP_NUM} skips."
    exit "${FAIL_NUM}"
}

DO_MAKE_COUNT=0
NOT_DO_MAKE_COUNT=0
TOTAL_MAKE_COUNT=0

function build_one_suite() {
    ((TOTAL_MAKE_COUNT++))
    local test_suite=$1

    local suite_json
    suite_json=$(find_suite_json "$test_suite") || return $?

    suite_path=$(python3 "${OET_PATH}"/libs/locallibs/suite_case.py --suite "$test_suite" --key path)
    if [ $? -ne 0 ]; then
        LOG_ERROR "find ${test_suite} test suite path fail"
        return 1
    fi
    test -d "$suite_path" || {
        LOG_ERROR "Path value:${suite_path} in a JSON file that does not exist in the environment."
        return 1
    }

    pushd "$suite_path" >/dev/null || return 1

    if [[ -n "${SDK_PATH}" && -d "${SDK_PATH}" ]]; then
        source_path=$(find ${SDK_PATH} -name "environment-setup-*")
        source ${source_path}
    fi

    if [[ -f "./makefile" || -f "./Makefile" ]]; then
        LOG_INFO "do make for testsuite: ${test_suite}"
        make
        if [ $? -ne 0 ]; then
            LOG_ERROR "do make for testsuite: ${test_suite} fail"
            popd >/dev/null || exit
            return 1
        fi
        ((DO_MAKE_COUNT++))
    else
        if [[ $2 != "no_print" ]]; then
            LOG_INFO "This test suite $suite_path have no makefile or Makefile"
        fi
        ((NOT_DO_MAKE_COUNT++))
    fi

    popd >/dev/null || return 1

    return 0
}

function build_all() {
    mapfile -t test_suites < <(find "${OET_PATH}"/suite2cases/ -type f -name "*.json" | awk -F '/' '{print $NF}' | sed -e 's/.json$//g' | sort -u)
    test ${#test_suites[@]} -eq 0 && {
        LOG_ERROR "Can't find recording about test_suites."
        return 1
    }

    do_error_count=0

    for test_suite in "${test_suites[@]}"; do
        build_one_suite "$test_suite" "no_print"
        if [ $? -ne 0 ]; then
            LOG_ERROR "doing test suite $test_suite make fail"
            ((do_error_count++))
        fi
    done

    LOG_INFO "A total ${TOTAL_MAKE_COUNT} test suite run make, ${DO_MAKE_COUNT} had make, ${NOT_DO_MAKE_COUNT} no need do make, ${do_error_count} do make fail"
    if [ "$do_error_count" -ne 0 ]; then
        exit 1
    fi

    exit 0
}

function copy_libs_to_node1() {
    if [[ $COMMAND_S == "no" ]]; then
        return
    fi
    P_SSH_CMD --node 1 --cmd "ls -l ${REMOTE_BASE}/" | grep -q "libs"
    if [ $? -ne 0 ]; then
        SFTP put --node 1 --remotedir "${REMOTE_BASE}/" --localdir "${OET_PATH}"/libs/
    fi
}

while getopts "c:af:r:dxb:s:m" option; do
    case $option in
    c)
        deploy_conf ${*//-c/}
        ;;
    m)
        modify_conf ${*//-m/}
        ;;
    d)
        echo -e "The test script download function has been discarded."
        ;;
    a)
        if echo "$@" | grep -q -e '-a * -x *$\| -x * -a *$\| -ax *$\| -xa *$'; then
            COMMAND_X="yes"
        elif echo "$@" | grep -q -e '-a * -s *$\| -s * -a *$\| -as *$\| -sa *$'; then
            COMMAND_S="yes"
        elif echo "$@" | grep -q -e '-a * -b *$\| -b * -a *$\| -ab *$\| -ba *$'; then
            build_all
            exit $?
        elif ! echo "$@" | grep -q -e '-a *$'; then
            usage
            exit 1
        fi

        load_conf
        copy_libs_to_node1
        # suite2cases 下一个 json 都没有时没有可遍历的套件，直接按配置错误中止。
        suite_json_files=$(find "${OET_PATH}"/suite2cases/ -type f -name "*.json" 2>/dev/null)
        if [ -z "${suite_json_files}" ]; then
            suite_config_abort "suite configuration error: no suite json found under ${OET_PATH}/suite2cases"
        fi
        # 单个套件的配置错误（重名 / 目录缺失 / json 解析失败）由 run_test_suite 逐条
        # LOG_ERROR 后跳过，好套件照常跑完；收尾按配置错误统一 exit 2，统计行用已执行数。
        run_all_cases
        if [ "${SUITE_CONFIG_ERRORS}" -gt 0 ]; then
            suite_config_abort ""
        fi
        statistic_result
        ;;
    b)
        test_suite=$OPTARG
        op_list=('-f' '-r' '-x' '-d' '-c' '-s')

        for op in "${op_list[@]}"; do
            if [[ $test_suite == "$op" ]]; then
                usage
                exit 1
            fi
        done
        if [[ -n "${SDK_PATH}" && -d "${SDK_PATH}" ]]; then
            source_path=$(find ${SDK_PATH} -name "environment-setup-*")
            source ${source_path}
        fi
        if echo "$@" | grep -q -e ' * -a *$\| -ba *$'; then
            build_all
        else
            build_one_suite "$test_suite"
        fi

        ;;
    f)
        test_suite=$OPTARG

        echo "$@" | grep -q -e " -b *$"
        if [ $? -eq 0 ]; then
            usage
            exit 1
        fi

        echo "$test_suite" | grep -q -e ' -a \| -r \| -x \| -d ' && {
            usage
            exit 1
        }

        echo "$@" | grep -q -e ' * -x *\| * -xf *' && {
            COMMAND_X="yes"
        }

        echo "$@" | grep -q -e ' * -s *\| * -sf *' && {
            COMMAND_S="yes"
        }

        echo "$@" | grep -q -e ' -r ' || {
            load_conf
            copy_libs_to_node1
            suite_json=$(find_suite_json "$test_suite") || {
                _find_rc=$?
                # 命令替换只吞 stdout：python 日志层的 ERROR 在 stderr、候选路径在 stdout；
                # shell 回退层整条都在 stdout。有内容就补打，平台按 "Duplicate suite
                # name" / "find the file of testsuite" 识别套件级错误。
                if [ -n "${suite_json}" ]; then
                    printf '%s\n' "${suite_json}"
                fi
                _suite_kind="suite_not_found"
                [ "${_find_rc}" -eq 2 ] && _suite_kind="duplicate_suite"
                suite_config_abort "suite configuration error: cannot resolve suite '${test_suite}' (rc=${_find_rc})" "$test_suite" "$_suite_kind"
            }
            run_test_suite "$test_suite"
            statistic_result
        }
        ;;
    r)
        test_case=$OPTARG

        echo "$@" | grep -q -e " -b *$"
        if [ $? -eq 0 ]; then
            usage
            exit 1
        fi

        echo "$test_case" | grep -q -e ' -a \| -f \| -x \| -d ' && {
            usage
            exit 1
        }

        echo "$@" | grep -q -e ' * -x *\| * -xr *\| * -xf *' && {
            COMMAND_X="yes"
        }

        echo "$@" | grep -q -e ' * -s *\| * -sr *\| * -sf *' && {
            COMMAND_S="yes"
        }

        load_conf
        copy_libs_to_node1
        suite_json=$(find_suite_json "$test_suite") || {
            _find_rc=$?
            # 同上：命令替换只吞 stdout，有内容就补打底层 ERROR/候选路径。
            if [ -n "${suite_json}" ]; then
                printf '%s\n' "${suite_json}"
            fi
            _suite_kind="suite_not_found"
            [ "${_find_rc}" -eq 2 ] && _suite_kind="duplicate_suite"
            suite_config_abort "suite configuration error: cannot resolve suite '${test_suite}' (rc=${_find_rc})" "$test_suite" "$_suite_kind"
        }
        require_suite_dir "$test_suite"
        run_test_case "$test_suite" "$test_case"
        statistic_result
        ;;
    x)
        echo "$@" | grep -q -e '^ [a-zA-Z0-9_-]-x *$' && {
            LOG_ERROR "The -x parameter must be used in combination with -a, -f, and -r."
            exit 1
        }
        ;;
    s)
        echo "$@" | grep -q -e '^ [a-Z0-9_-]-x *$' && {
            LOG_ERROR "The -s parameter must be used in combination with -a, -f, and -r."
            exit 1
        }
        ;;
    *)
        usage
        exit 1
        ;;

    esac
done
