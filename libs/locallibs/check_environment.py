# -*- coding: utf-8 -*-
"""
 Copyright (c) [2023] Huawei Technologies Co.,Ltd.ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Author  : zhujinlong
 @email   : zhujinlong@163.com
 @Date    : 2023-10-18 10:00:00
 @License : Mulan PSL v2
 @Version : 1.0
 @Desc    : 获取并检查执行测试用例所需要的环境信息
"""

import argparse
import json
import os
import subprocess
import read_conf
import get_test_device
import mugen_log
import sys


def _fail(name, actual, required, message):
    """打一行固定格式的判据，再按既有语义退出。

    格式固定为 `check_environment: <判据名>=<实际值> required=<要求值>`，
    判据名只用 machine_num / machine_type / network_interface_num / disk_num。
    mugen.sh 把本脚本的 stdout+stderr 一并写进用例日志，这行就是跳过原因。
    """
    mugen_log.logging("error", message)
    print("check_environment: {0}={1} required={2}".format(name, actual, required))
    sys.exit(1)


# 多机用例在只给了一台机器的任务上运行时，NODE<N>_* 没有注入，用例会把空地址
# 拼进 ssh 命令（实测报错 "extra characters after close-quote"，看起来像用例自己
# 写错）。判断点只放在这里：看 machine num 要求的那几个节点，地址变量是否真的存在。
# 不做可达性判断（不可达由 ssh_cmd.py 的建连超时兜住）。
MULTINODE_SKIP_EXIT = 255
NODE_LIMIT = 9


def node_address(node):
    """NODE<n> 的地址（IPv4 优先）；_IPV4 / _IPV6 都没注入返回 None。"""
    for suffix in ("_IPV4", "_IPV6"):
        value = (os.environ.get("NODE%d%s" % (node, suffix)) or "").strip()
        if value:
            return value
    return None


def allocated_nodes():
    """给了几台机器。

    取值顺序：框架内部的 _MUGEN_ALLOCATED（mugen.sh 算好后导出，用例侧只读）→
    MUGEN_MACHINE_NUM（runner 注入时才算外部输入）→ 数 NODE1..NODE9 里注入了地址的节点数。

    外部输入只读 MUGEN_MACHINE_NUM：obmm 那族用例会裸赋值一个同名机器数变量（NUMA
    节点数），与框架读的变量不同名才不会串。_MUGEN_ALLOCATED 用例侧不会改写。
    """
    for name in ("_MUGEN_ALLOCATED", "MUGEN_MACHINE_NUM"):
        raw = (os.environ.get(name) or "").strip()
        if raw.isdigit():
            return int(raw)
    return sum(1 for node in range(1, NODE_LIMIT + 1) if node_address(node))


def multinode_source():
    """allocated 的来源：runner（外部注入 MUGEN_MACHINE_NUM）/ derived（由地址变量反推）。

    mugen.sh 会导出 MULTINODE_SOURCE；直接调用（没有 mugen.sh）时按实际取值推断：
    没有内部值却拿到了 MUGEN_MACHINE_NUM，说明这台机器数是外部注入的。
    """
    value = (os.environ.get("MULTINODE_SOURCE") or "").strip()
    if value in ("runner", "derived"):
        return value
    internal = (os.environ.get("_MUGEN_ALLOCATED") or "").strip()
    external = (os.environ.get("MUGEN_MACHINE_NUM") or "").strip()
    if not internal.isdigit() and external.isdigit():
        return "runner"
    return "derived"


def missing_required_node(required):
    """machine num 要求的节点里第一个没有地址的节点号；都有地址返回 None。

    node 1 是执行机本身，单机用例从不依赖它自己的地址：required 为 1 时永远不判
    缺失，单机用例的行为不变。
    """
    for node in range(2, required + 1):
        if node_address(node) is not None:
            continue
        if (os.environ.get("NODE%d_LOCALTION" % node) or "").strip() == "local":
            continue
        return node
    return None


def get_suitejson_info_and_check(suite_file, case):
    """获取并检查执行测试用例所需要的环境信息

    Args:
        suite_file ([str]): 测试套json文件
        case ([str]): 测试用例名

    Returns:
    """
    # 读取测试套json文件
    with open(suite_file, 'r', encoding='utf-8') as f:
        suite_datas = json.load(f)

    # 获取执行测试用例所需要的环境信息
    for case_datas in suite_datas['cases']:
        if case_datas["name"] == case:
            machine_num_required = case_datas.get('machine num', suite_datas.get('machine num', 1))
            machine_type_required = case_datas.get('machine type', suite_datas.get('machine type', 'kvm'))
            network_interface_num_required_add = case_datas.get('add network interface', suite_datas.get('add network interface', 0))
            disk_num_required_add = len(case_datas.get('add disk', suite_datas.get('add disk', [])))
            break
    else:
        raise Exception("testcase not found")

    # 机器没给够：跳过，不拿空地址拼命令。判据是该节点自己的地址变量是否为空，
    # allocated 只是把"当时给了几台"这个事实打进日志。
    missing_node = missing_required_node(int(machine_num_required))
    if missing_node is not None:
        # 单行、固定格式，stdout 为准（mugen.sh 把这段输出写进用例日志后再回显到
        # 自己的 stdout）；不要在行内插换行。
        print(
            "MULTINODE_SKIP node=%d allocated=%d case=%s source=%s"
            % (missing_node, allocated_nodes(), case, multinode_source())
        )
        sys.exit(MULTINODE_SKIP_EXIT)

    # 获取当前机器的环境信息
    machine_num = read_conf.node_num()
    machine_type = read_conf.node_type()
    network_interface_name = get_test_device.get_test_nic(1)
    network_interface_num = subprocess.getoutput(
        "echo " + network_interface_name + " | awk '{print NF}'"
    )
    disk_name = get_test_device.get_test_disk(1)
    disk_num = len(disk_name.split())

    # 校验当前环境是否满足执行测试用例的条件
    if int(machine_num) < machine_num_required:
        _fail(
            "machine_num", machine_num, machine_num_required,
            "The number of machines don't meet the requirements for executing the testcase.")
    elif machine_type == "kvm" and machine_type_required == "physical":
        _fail(
            "machine_type", machine_type, machine_type_required,
            "The type of machines don't meet the requirements for executing the testcase.")
    elif int(network_interface_num) < network_interface_num_required_add:
        _fail(
            "network_interface_num", network_interface_num, network_interface_num_required_add,
            "The number of network interface don't meet the requirements for executing the testcase.")
    elif int(disk_num) < disk_num_required_add:
        _fail(
            "disk_num", disk_num, disk_num_required_add,
            "The number of disk don't meet the requirements for executing the testcase.")

    print("check_environment: ok")
    sys.exit(0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="manual to this script")
    parser.add_argument("--suite_file", type=str)
    parser.add_argument("--case", type=str)
    args = parser.parse_args()

    get_suitejson_info_and_check(args.suite_file, args.case)
