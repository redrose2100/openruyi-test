# -*- coding: utf-8 -*-
"""
 Copyright (c) [2021] Huawei Technologies Co.,Ltd.ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Author  : lemon-higgins
 @email   : lemon.higgins@aliyun.com
 @Date    : 2021-04-22 17:20:06
 @License : Mulan PSL v2
 @Version : 1.0
 @Desc    : 远端重启
"""


import os
import re
import sys
import subprocess
import time
import argparse

SCRIPT_PATH = os.path.dirname(os.path.abspath(__file__))
sys.path.append(SCRIPT_PATH)
import mugen_log
import ssh_cmd


# 机器型号只决定"等多久"，不决定通过与否：缺省当物理机（等更久），最坏只是多等。
DEFAULT_KVM_WAIT = 300
DEFAULT_PHYSICAL_WAIT = 600
DURATION_UNITS = {"s": 1, "m": 60, "h": 3600}
FALLBACK_BUDGET_EXCEEDED = "machine_type fallback wait exceeded budget"
# mugen.sh 按用例声明的 EXECUTE_T 归一成秒后导出（缺省 30m ⇒ 1800），同时导出绝对
# 时刻 _MUGEN_CASE_DEADLINE_EPOCH = 用例启动时刻 + 预算：跨进程各自读时钟会算出两个
# 剩余值，用绝对时刻才有唯一的"剩余"。变量名刻意不用 EXECUTE_T：那是用例自己的变量名，
# 框架导出同名会被用例的子进程读到。
CASE_BUDGET_ENV = "_MUGEN_CASE_BUDGET_S"
CASE_DEADLINE_ENV = "_MUGEN_CASE_DEADLINE_EPOCH"


def _env_seconds(name):
    """读一个"秒数/epoch"环境变量；缺失或不是整数返回 None。"""
    raw = (os.environ.get(name) or "").strip()
    return int(raw) if raw.isdigit() else None


def parse_duration(value):
    """把 N / Ns / Nm / Nh 解析成秒。

    没有这个变量或格式不认识时返回 None（不设预算）。
    """
    text = str(value or "").strip().lower()
    match = re.match(r"^([0-9]+)([hms]?)$", text)
    if match is None:
        return None
    return int(match.group(1)) * DURATION_UNITS[match.group(2) or "s"]


def wait_schedule(node, wait_time=None):
    """算出这次要等多久，并把额度打进日志（额度可断言，不必真等）。

    Args:
        node ([int]): 节点号
        wait_time ([int], optional): 调用方显式给的等待时长. Defaults to None.

    Returns:
        [tuple]: (等待秒数, 缺省回退时的用例预算秒数或 None)
    """
    machine_type = os.environ.get(f"NODE{node}_MACHINE")

    if wait_time is not None:
        time_sleep = wait_time
        budget = None
        source = "waittime"
    elif (machine_type or "").lower() == "kvm":
        time_sleep = DEFAULT_KVM_WAIT
        budget = None
        source = "machine_type=kvm"
    else:
        source = "fallback"
        budget = _env_seconds(CASE_BUDGET_ENV)
        deadline = _env_seconds(CASE_DEADLINE_ENV)
        if deadline is None and budget is not None:
            # 只给了秒数（没有 mugen.sh 的绝对时刻）：本进程内退化成"预算即剩余"
            deadline = time.time() + budget
        if deadline is None:
            time_sleep = DEFAULT_PHYSICAL_WAIT
        else:
            # clamp 到 [0, BUDGET]：有两条用例会 `date -s`，时钟被往回拨时
            # DEADLINE - now 会远超总额度 ⇒ 无限等；夹住就没有这条路。
            raw_remaining = int(deadline - time.time())
            if budget is not None:
                raw_remaining = min(raw_remaining, budget)
            remaining = max(0, raw_remaining)
            # 与用例剩余预算取小：预算是墙钟上限，超了算失败（循环里判）
            time_sleep = min(DEFAULT_PHYSICAL_WAIT, remaining)
            mugen_log.logging(
                "info",
                f"budget_clamped_to={time_sleep} remaining={remaining} "
                f"budget={budget if budget is not None else remaining} "
                f"deadline={int(deadline)}",
            )
        if not machine_type:
            # 单行、机器可 grep：R4 可以用它监控镜像注入是否还在
            mugen_log.logging(
                "warn",
                f"NODE{node}_MACHINE is not set; falling back to physical-machine wait "
                f"({DEFAULT_PHYSICAL_WAIT}s), value=NODE{node}_MACHINE",
            )

    mugen_log.logging(
        "info", f"reboot wait budget={time_sleep}s node={node} source={source}"
    )
    return time_sleep, (deadline if source == "fallback" else None)


def _log_wait_result(node, started, rounds, budget, result):
    """一行、机器可统计的真实等待，便于和预算对账。

    格式：REMOTE_REBOOT_WAIT node=<n> waited=<秒> rounds=<轮数> budget=<秒> result=<ok|timeout>
    """
    waited = int(round(time.time() - started))
    mugen_log.logging(
        "info",
        f"REMOTE_REBOOT_WAIT node={node} waited={waited} rounds={rounds} "
        f"budget={budget} result={result}",
    )


def reboot_wait(node=2, wait_time=None):
    """等待重启成功

    等待额度按**墙钟秒**解释（旧实现把同一个值当"轮数"用，每轮 ≥1s，同一参数下
    实际等待会被放大）。每轮至少 1s，所以轮数与秒数接近但不相等。

    Args:
        node (int, optional): 节点号. Defaults to 2.
        wait_time ([int], optional): 等待重启的时长（秒），默认虚拟机:300s，物理机:600s. Defaults to None.

    Returns:
        [int]: 成功-0，失败-非0
    """
    rounds = 0

    if node == 1:
        mugen_log.logging(
            "error", "The local machine is unavailable for reboot operation"
        )
        sys.exit(1)

    time_sleep, fallback_deadline = wait_schedule(node, wait_time)
    started = time.time()
    deadline = started + time_sleep
    # 额度被用例预算夹小 ⇒ 这次等待是被预算截断的，没等到节点就是预算超了（return 1），
    # 而不是"物理机 600s 等满"（519）。两种结果对 R4 的含义不同。
    budget_bounded = fallback_deadline is not None and time_sleep < DEFAULT_PHYSICAL_WAIT

    while time.time() < deadline:
        # 缺省的 600s 同样受用例剩余预算约束：每轮先看绝对 deadline
        if fallback_deadline is not None and time.time() >= fallback_deadline:
            mugen_log.logging("error", FALLBACK_BUDGET_EXCEEDED)
            _log_wait_result(node, started, rounds, time_sleep, "timeout")
            return 1
        exitcode = subprocess.getstatusoutput(
            f"ping -c 3 -w 3 {os.environ.get(f'NODE{node}_IPV4')}"
        )[0]
        if exitcode == 0:
            conn = ssh_cmd.pssh_conn(
                os.environ.get(f"NODE{node}_IPV4"),
                os.environ.get(f"NODE{node}_PASSWORD"),
                os.environ.get(f"NODE{node}_SSH_PORT"),
                os.environ.get(f"NODE{node}_USER"),
                log_level="warn",
            )
            if conn:
                ret, _ = ssh_cmd.pssh_cmd(conn, "ls")
                ssh_cmd.pssh_close(conn)
                if ret == 0:
                    _log_wait_result(node, started, rounds, time_sleep, "ok")
                    return 0
        rounds += 1
        time.sleep(1)

    if budget_bounded or (
        fallback_deadline is not None and time.time() >= fallback_deadline
    ):
        mugen_log.logging("error", FALLBACK_BUDGET_EXCEEDED)
        _log_wait_result(node, started, rounds, time_sleep, "timeout")
        return 1

    mugen_log.logging(
        "error",
        f"The remote machine:{os.environ.get(f'NODE{node}_IPV4')} failed to restart."
    )
    _log_wait_result(node, started, rounds, time_sleep, "timeout")
    return 519


def remote_reboot(node=2, wait_time=None):
    """重启

    Args:
        node (int, optional): 节点号. Defaults to 2.
        wait_time ([int], optional): 等待重启的时长，默认虚拟机:300s，物理机:600s. Defaults to None.
    """
    if node == 1:
        mugen_log.logging(
            "error", "The local machine is unavailable for reboot operation"
        )
        sys.exit(1)

    conn = ssh_cmd.pssh_conn(
        os.environ.get("NODE" + str(node) + "_IPV4"),
        os.environ.get("NODE" + str(node) + "_PASSWORD"),
        os.environ.get("NODE" + str(node) + "_SSH_PORT"),
        os.environ.get("NODE" + str(node) + "_USER"),
    )
    exitcode, error_output = ssh_cmd.pssh_cmd(conn, "reboot")
    ssh_cmd.pssh_close(conn)
    if exitcode != -1 and exitcode != 0:
        mugen_log.logging("error", error_output)
        sys.exit(exitcode)

    sys.exit(reboot_wait(node, wait_time))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        usage="remote_reboot.py reboot|wait [-h] [--node NODE]",
        description="manual to this script",
    )
    parser.add_argument("operation", type=str, choices=["reboot", "wait"], default=None)
    parser.add_argument("--node", type=int, default=2)
    parser.add_argument("--waittime", type=int, default=None)
    args = parser.parse_args()

    if args.operation == "wait":
        sys.exit(reboot_wait(args.node, args.waittime))
    elif args.operation == "reboot":
        remote_reboot(args.node, args.waittime)
    else:
        mugen_log.logging(
            "error", "usage: remote_reboot.py reboot|wait [-h] [--node NODE]"
        )
        sys.exit(1)
