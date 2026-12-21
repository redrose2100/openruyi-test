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
