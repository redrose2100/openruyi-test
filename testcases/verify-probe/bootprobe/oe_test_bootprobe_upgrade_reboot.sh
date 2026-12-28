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
# @Desc   : bootprobe —— 查清 storage 那台的 node2 在 dnf upgrade 后为什么不回。
#           三种可能必须分开：(a) 升级后网络没起来 (b) 需要比 900s 更久
#           (c) 实例真挂了。做法是 node2 升级后重启，node1 每 30s 探一次，
#           把首次不可达与首次可达的时间戳、升级 rc/摘要、重启前后状态全部
#           以 `BOOTPROBE <key>=<value>` 一行一键打出来。
#
# 输出契约：每条读数一行 `BOOTPROBE <key>=<value>`；多行值用 `|` 压成一行。
# 只读边界：node1 只读（不改网络、不装包）；node2 唯一的写操作是 dnf upgrade
#           本身和随后的 reboot。不 source common_lib：
#             - 它会在 source 时执行 python3 --version，污染读数流；
#             - 它的 main() 在缺 expect 时会 dnf install，违反“不装额外包”。
# 因此 LOG_* 就地最小实现（走 stderr），main() 自己定义。
#
# 判定：1800s 内回来 -> exit 0（读数仍写明是在第几秒回来的）；1800s 未回 ->
#       打印 node1 侧 neigh/ping/arp 原文并 exit 1。
# #############################################

# 预算：升级上限 1800s + 等待 1800s + 状态读数与建连超时，4200s 覆盖整条链。
EXECUTE_T=4200
# Must stay equal to the framework timeout above: change both together.
budget_s=4200

NODE=2
# 等待上限与探测间隔，单位秒；两处数字与注释、消息里的 1800/30 必须一起改。
WAIT_LIMIT=1800
POLL_INTERVAL=30

TEST_DIR="/tmp/oe_test_bootprobe_upgrade_reboot"

# 单条读数长度上限（字符数），超限截断并标 [truncated]。
BP_MAX=3000
BP_N=0

function LOG_INFO() { printf '[bootprobe] %s\n' "$*" >&2; }
function LOG_WARN() { printf '[bootprobe][warn] %s\n' "$*" >&2; }
function LOG_ERROR() { printf '[bootprobe][error] %s\n' "$*" >&2; }

# 换行/制表压成 `|`，连续分隔符合并，按上限截断；空值统一记 UNAVAILABLE。
function bp_clean() {
    local val=$1
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' '|||' | tr -s '|' | cut -c1-"${BP_MAX}")
    clean=${clean#|}
    clean=${clean%|}
    printf '%s' "${clean}"
}

function bp() {
    local key=$1
    local val
    val=$(bp_clean "$2")
    if [ -z "${val}" ]; then
        printf 'BOOTPROBE %s=UNAVAILABLE\n' "${key}"
    else
        printf 'BOOTPROBE %s=%s\n' "${key}" "${val}"
    fi
    BP_N=$((BP_N + 1))
}

# 时间戳成对打印：epoch 用于算差，UTC 用于和平台日志对齐。
function bp_time() {
    local key=$1
    local epoch=$2
    bp "${key}.epoch" "${epoch}"
    if [ "${epoch}" -gt 0 ] 2>/dev/null; then
        bp "${key}.utc" "$(date -u -d "@${epoch}" '+%FT%TZ' 2>/dev/null)"
    else
        bp "${key}.utc" "not-observed"
    fi
}

# node2 的 ssh 传输。--timeout 只约束建连：节点丢包时不让一次探测卡满内核重传。
function node_cmd_bounded() {
    local conn_timeout=$1
    local cmd=$2
    timeout $((conn_timeout + 20)) python3 "${OET_PATH}/libs/locallibs/ssh_cmd.py" \
        --node "${NODE}" --timeout "${conn_timeout}" --cmd "${cmd}"
}

function node_cmd() {
    node_cmd_bounded 30 "$1"
}

# 只有能拿回非空读数才算“可达”：ssh 返回 0 但 stdout 为空时，按不可达记，
# 避免把“连上了但机器没启动完”误当成 node2 已经回来。
function node_boot_id() {
    local out
    out=$(node_cmd_bounded 10 "cat /proc/sys/kernel/random/boot_id" 2>/dev/null)
    [ $? -eq 0 ] || return 1
    out=$(printf '%s' "${out}" | tr -d '\r\n')
    [ -n "${out}" ] || return 1
    printf '%s' "${out}"
}

function bp_node_state() {
    local prefix=$1
    local boot_id uname_r ip_addr failed
    boot_id=$(node_cmd "cat /proc/sys/kernel/random/boot_id" 2>&1)
    uname_r=$(node_cmd "uname -r" 2>&1)
    ip_addr=$(node_cmd "ip -o addr" 2>&1)
    failed=$(node_cmd "systemctl --failed --no-legend" 2>&1)
    bp "${prefix}.boot_id" "${boot_id}"
    bp "${prefix}.uname_r" "${uname_r}"
    bp "${prefix}.ip_addr" "${ip_addr}"
    bp "${prefix}.failed_units" "${failed}"
}

function pre_test() {
    LOG_INFO "Start bootprobe pre-check (node1 read-only)."
    if [ -z "${NODE2_IPV4:-}" ]; then
        printf 'BOOTPROBE precheck.node2=UNAVAILABLE reason=node2-ipv4-empty\n'
        LOG_ERROR "NODE2_IPV4 为空：本套必须在 machine num=2 的分配下运行"
        return 1
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    bp precheck.node1 "$(uname -n 2>&1)"
    bp precheck.node2_ipv4 "${NODE2_IPV4}"
    local probe_rc
    node_cmd_bounded 15 "true" >/dev/null 2>&1
    probe_rc=$?
    bp precheck.node2_ssh_rc "${probe_rc}"
    if [ "${probe_rc}" -ne 0 ]; then
        LOG_ERROR "node2 ${NODE2_IPV4} 在升级前就不回 ssh（rc=${probe_rc}），无法把升级后的不可达归因给它"
        return 1
    fi
    LOG_INFO "End bootprobe pre-check."
    return 0
}

function run_test() {
    LOG_INFO "Start bootprobe run."
    local before_epoch before_boot_id before_uname before_ip before_failed
    local node2_if node2_mac n2_neigh
    local upgrade_start upgrade_end upgrade_rc upgrade_secs
    local reboot_epoch reboot_utc reboot_rc
    local wait_start now elapsed polls first_down_epoch first_up_epoch last_probe remain
    local down_observed up_observed last_boot_id
    local after_boot_id after_uname after_ip after_failed
    local deadline_epoch diag_rc

    before_epoch=$(date +%s)
    bp_time before "${before_epoch}"
    before_boot_id=$(node_cmd "cat /proc/sys/kernel/random/boot_id" 2>&1)
    before_uname=$(node_cmd "uname -r" 2>&1)
    before_ip=$(node_cmd "ip -o addr" 2>&1)
    before_failed=$(node_cmd "systemctl --failed --no-legend" 2>&1)
    bp node2.before.boot_id "${before_boot_id}"
    bp node2.before.uname_r "${before_uname}"
    bp node2.before.ip_addr "${before_ip}"
    bp node2.before.failed_units "${before_failed}"

    # node2 MAC 是 node1 侧定位它会话的锚。优先按 node2 自己拥有 NODE2_IPV4 的
    # 接口读 /sys/class/net/<if>/address；读不到再退到 node1 邻居表。两处都落读数。
    node2_if=$(printf '%s\n' "${before_ip}" | awk -v ip="${NODE2_IPV4}" '$4 ~ ("^" ip "/") {print $2; exit}')
    node2_mac=""
    if [ -n "${node2_if}" ]; then
        node2_mac=$(node_cmd "cat /sys/class/net/${node2_if}/address" 2>/dev/null | tr -d '\r\n')
    fi
    n2_neigh=""
    if [ -z "${node2_mac}" ]; then
        n2_neigh=$(ip neigh show "${NODE2_IPV4}" 2>&1)
        node2_mac=$(printf '%s\n' "${n2_neigh}" | awk '{for (i = 1; i <= NF; i++) if ($i == "lladdr") print $(i + 1)}' | head -n 1)
    fi
    bp node2.ifname "${node2_if}"
    bp node2.mac "${node2_mac}"
    bp node1.neigh_before "${n2_neigh:-$(ip neigh show 2>&1)}"

    # dnf upgrade: rc 与 Transaction Summary 一并留证。用 timeout 1800 包住传输层，
    # 与 node2 上 dnf 的实际耗时分开记（rc=124 单独判红，不混进 upgrade 失败）。
    upgrade_start=$(date +%s)
    bp_time upgrade.start "${upgrade_start}"
    LOG_INFO "node2 dnf -y upgrade starting at ${upgrade_start} (node1 epoch)"
    timeout 1800 python3 "${OET_PATH}/libs/locallibs/ssh_cmd.py" \
        --node "${NODE}" --cmd "dnf -y upgrade" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    upgrade_end=$(date +%s)
    upgrade_secs=$((upgrade_end - upgrade_start))
    bp node2.upgrade.rc "${upgrade_rc}"
    bp node2.upgrade.secs "${upgrade_secs}"
    bp node2.upgrade.lines "$(wc -l <"${TEST_DIR}/upgrade.log")"
    bp node2.upgrade.transaction_lines "$(awk '/Transaction Summary/ {f = 1} f {print}' "${TEST_DIR}/upgrade.log" | wc -l)"
    bp node2.upgrade.transaction "$(awk '/Transaction Summary/ {f = 1} f {print}' "${TEST_DIR}/upgrade.log")"
    bp node2.upgrade.markers "$(grep -nE 'Transaction Summary|Running transaction|Complete!|Nothing to do|Error|Failed' "${TEST_DIR}/upgrade.log")"
    bp_time upgrade.end "${upgrade_end}"
    if [ "${upgrade_rc}" -eq 124 ]; then
        LOG_ERROR "node2 dnf -y upgrade exceeded 1800s: rc=124 log_tail=$(tail -n 10 "${TEST_DIR}/upgrade.log" | tr '\n' '|')"
        return 1
    fi
    if [ "${upgrade_rc}" -ne 0 ]; then
        LOG_ERROR "node2 dnf -y upgrade failed: rc=${upgrade_rc} log_tail=$(tail -n 10 "${TEST_DIR}/upgrade.log" | tr '\n' '|')"
        return 1
    fi

    # reboot: 命令 rc 只记录不判红（ssh 常被自己触发的重启掐断）；真正判据是等待环。
    reboot_epoch=$(date +%s)
    reboot_utc=$(date -u -d "@${reboot_epoch}" '+%FT%TZ' 2>/dev/null)
    bp_time reboot.issued "${reboot_epoch}"
    node_cmd_bounded 15 "reboot" >/dev/null 2>&1
    reboot_rc=$?
    bp node1.reboot.cmd_rc "${reboot_rc}"
    LOG_INFO "node2 reboot issued at ${reboot_utc} (cmd_rc=${reboot_rc}); polling every ${POLL_INTERVAL}s up to ${WAIT_LIMIT}s"

    # 每 30s 一次，上限 1800s。down_observed 之前的一切“ssh 成功”都只说明还没关到；
    # first_down 记首次 ssh 拿不到 boot_id 的时刻，first_up 记 down 之后首次拿到的时刻。
    wait_start=$(date +%s)
    polls=0
    down_observed=0
    up_observed=0
    first_down_epoch=0
    first_up_epoch=0
    last_boot_id="${before_boot_id}"
    last_probe="${wait_start}"
    while :; do
        now=$(date +%s)
        elapsed=$((now - wait_start))
        [ "${elapsed}" -lt "${WAIT_LIMIT}" ] || break
        last_probe=$(date +%s)
        polls=$((polls + 1))
        if last_boot_id=$(node_boot_id 2>/dev/null); then
            if [ "${down_observed}" -eq 1 ]; then
                up_observed=1
                first_up_epoch=$(date +%s)
                bp_time wait.first_up "${first_up_epoch}"
                LOG_INFO "node2 answered ssh again after ${elapsed}s (polls=${polls}, boot_id=${last_boot_id})"
                break
            fi
            if [ "${last_boot_id}" != "${before_boot_id}" ]; then
                # 重启比一个轮询还快：没观察到 down，但 boot_id 已变，仍算回来。
                up_observed=1
                first_up_epoch=$(date +%s)
                bp wait.first_down_epoch 0
                bp wait.first_down_utc not-observed
                bp_time wait.first_up "${first_up_epoch}"
                LOG_INFO "node2 rebooted within one poll (boot_id ${before_boot_id} -> ${last_boot_id})"
                break
            fi
        else
            if [ "${down_observed}" -eq 0 ]; then
                down_observed=1
                first_down_epoch=$(date +%s)
                bp_time wait.first_down "${first_down_epoch}"
                LOG_INFO "node2 first unreachable at epoch=${first_down_epoch}"
            fi
        fi
        # 固定 30s 节奏：探测本身耗时（建连超时）从这一段里扣，不把它叠加到间隔上。
        now=$(date +%s)
        remain=$((POLL_INTERVAL - (now - last_probe)))
        [ "${remain}" -gt 0 ] && sleep "${remain}"
    done
    wait_end=$(date +%s)
    bp node1.wait.polls "${polls}"
    bp node1.wait.down_observed "${down_observed}"
    bp node1.wait.up_observed "${up_observed}"
    bp node1.wait.elapsed_s "$((wait_end - wait_start))"
    bp node1.wait.limit_s "${WAIT_LIMIT}"
    bp node1.wait.interval_s "${POLL_INTERVAL}"

    if [ "${up_observed}" -eq 0 ]; then
        deadline_epoch=$(date +%s)
        bp_time wait.deadline "${deadline_epoch}"
        bp node1.wait.outcome "unreachable_${WAIT_LIMIT}s"
        # node1 侧三份原文：邻居表（含 MAC 过滤）、ping、arp 表。只读命令，
        # 不改 node1 网络配置，也不装 ping/arp 之类的新包。
        bp node1.diag.neigh "$(ip neigh show 2>&1)"
        if [ -n "${node2_mac}" ]; then
            bp node1.diag.neigh_by_mac "$(ip neigh show 2>&1 | grep -F "${node2_mac}")"
        fi
        diag_rc=0
        ping -c 3 -W 2 "${NODE2_IPV4}" >"${TEST_DIR}/ping.log" 2>&1 || diag_rc=$?
        bp node1.diag.ping_rc "${diag_rc}"
        bp node1.diag.ping "$(cat "${TEST_DIR}/ping.log")"
        bp node1.diag.arp "$(cat /proc/net/arp 2>&1)"
        LOG_ERROR "1800s 未回：node2 在升级重启后 1800s 内不可达。时间戳：before_epoch=${before_epoch} upgrade_end_epoch=${upgrade_end} reboot_epoch=${reboot_epoch} first_down_epoch=${first_down_epoch} deadline_epoch=${deadline_epoch}（four+ 时间戳全部原样，down_observed=${down_observed} up_observed=${up_observed} polls=${polls}）"
        return 1
    fi

    after_boot_id=$(node_cmd "cat /proc/sys/kernel/random/boot_id" 2>&1)
    after_uname=$(node_cmd "uname -r" 2>&1)
    after_ip=$(node_cmd "ip -o addr" 2>&1)
    after_failed=$(node_cmd "systemctl --failed --no-legend" 2>&1)
    bp node2.after.boot_id "${after_boot_id}"
    bp node2.after.uname_r "${after_uname}"
    bp node2.after.ip_addr "${after_ip}"
    bp node2.after.failed_units "${after_failed}"

    if [ -z "${after_boot_id}" ] || [ "${after_boot_id}" = "${before_boot_id}" ]; then
        bp node1.result "boot_id_unchanged"
        LOG_ERROR "node2 answered ssh but boot_id did not change: before='${before_boot_id}' after='${after_boot_id}'"
        return 1
    fi
    if [ -z "${after_ip}" ]; then
        bp node1.result "returned_without_ip"
        LOG_ERROR "node2 answered ssh but ip -o addr returned nothing after the reboot"
        return 1
    fi
    bp node1.result "returned_after_$((first_up_epoch - wait_start))s"
    LOG_INFO "bootprobe finished: returned, emitted=${BP_N} BOOTPROBE lines"
    return 0
}

# 只读探针：node1 无改动；node2 的唯一改动是 upgrade 与 reboot，没有要还原的配置。
function post_test() {
    LOG_INFO "bootprobe is read-only on node1; nothing to restore."
    rm -rf "${TEST_DIR}"
}

function main() {
    local rc=0
    pre_test || rc=1
    if [ "${rc}" -eq 0 ]; then
        run_test || rc=1
    fi
    post_test
    LOG_INFO "BOOTPROBE emitted=${BP_N} rc=${rc}"
    exit "${rc}"
}

main "$@"
