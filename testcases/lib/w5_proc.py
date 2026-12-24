#!/usr/bin/python3
# -*- coding: utf-8 -*-
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
"""wave5 进程夹具：只在用例进程的生命周期内跑，输出一行 key=value 供断言。

子命令：
  alloc <bytes> <hold_s>   分配并触碰 <bytes> 后保持 <hold_s> 秒（制造内存压力）
  burn <seconds>           占满一个 CPU 直到截止时间（cpu.weight 测量用）
  forkstorm <n> <hold_s>   连续 fork 到失败，打印 forked/errno，然后保持 <hold_s> 秒
所有子命令都在结束后按真实原因返回 0；被信号杀死时由内核决定退出码。
"""

import errno
import os
import sys
import time


def out(**fields):
    print(" ".join("%s=%s" % (key, value) for key, value in fields.items()))
    sys.stdout.flush()


def alloc(size, hold):
    buf = bytearray(size)
    step = 4096
    for index in range(0, size, step):
        buf[index] = 1
    out(touched=size)
    time.sleep(hold)
    return 0


def burn(seconds):
    deadline = time.monotonic() + seconds
    counter = 0
    while time.monotonic() < deadline:
        counter += 1
    out(loops=counter)
    return 0


def forkstorm(children, hold):
    pids = []
    err = ""
    code = 0
    while len(pids) < children:
        try:
            pid = os.fork()
        except OSError as exc:
            err = errno.errorcode.get(exc.errno, str(exc.errno))
            code = exc.errno
            break
        if pid == 0:
            time.sleep(hold)
            os._exit(0)
        pids.append(pid)
    out(forked=len(pids), errno=err, rc=code)
    sys.stdout.flush()
    time.sleep(hold)
    for pid in pids:
        try:
            os.kill(pid, 9)
            os.waitpid(pid, 0)
        except OSError:
            pass
    return 0


def main(argv):
    if len(argv) < 2:
        print("usage: w5_proc.py alloc|burn|forkstorm ...")
        return 2
    command = argv[1]
    if command == "alloc":
        return alloc(int(argv[2]), float(argv[3]))
    if command == "burn":
        return burn(float(argv[2]))
    if command == "forkstorm":
        return forkstorm(int(argv[2]), float(argv[3]))
    print("unknown subcommand %s" % command)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
