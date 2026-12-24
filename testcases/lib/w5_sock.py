#!/usr/bin/python3
# -*- coding: utf-8 -*-
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
"""wave5 网络探针：拥塞控制、SO_REUSEPORT/SO_REUSEADDR、连接分发。

每个子命令把结论打成一行 key=value（含 errno 原文），失败不吞异常。
所有地址都是本机/本 netns 的文档网段，不访问外站。
"""

import errno
import select
import socket
import sys
import time

TCP_CONGESTION = 13


def out(**fields):
    print(" ".join("%s=%s" % (key, value) for key, value in fields.items()))
    sys.stdout.flush()


def cc_get():
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        name = sock.getsockopt(socket.IPPROTO_TCP, TCP_CONGESTION, 32).split(b"\0")[0].decode()
        out(rc=0, cc=name)
        return 0
    finally:
        sock.close()


def cc_set(name):
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        sock.setsockopt(socket.IPPROTO_TCP, TCP_CONGESTION, name.encode())
        applied = sock.getsockopt(socket.IPPROTO_TCP, TCP_CONGESTION, 32).split(b"\0")[0].decode()
        out(rc=0, cc=applied)
        return 0
    except OSError as exc:
        out(rc=1, errno=errno.errorcode.get(exc.errno, exc.errno))
        return 0
    finally:
        sock.close()


def reuseport(ip, port, ready, hold):
    sockets = []
    try:
        for _ in range(2):
            sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
            sock.bind((ip, int(port)))
            sock.listen(64)
            sockets.append(sock)
    except OSError as exc:
        out(rc=1, errno=errno.errorcode.get(exc.errno, exc.errno), bound=len(sockets))
        with open(ready, "w", encoding="utf-8") as handle:
            handle.write("failed\n")
        for sock in sockets:
            sock.close()
        return 0
    with open(ready, "w", encoding="utf-8") as handle:
        handle.write("ready\n")
    counts = [0, 0]
    deadline = time.monotonic() + float(hold)
    while time.monotonic() < deadline:
        readable, _, _ = select.select(sockets, [], [], 0.2)
        for sock in readable:
            index = sockets.index(sock)
            try:
                conn, _ = sock.accept()
            except OSError:
                continue
            counts[index] += 1
            try:
                conn.recv(64)
            except OSError:
                pass
            conn.close()
    out(sock0=counts[0], sock1=counts[1])
    for sock in sockets:
        sock.close()
    return 0


def hammer(ip, port, count):
    done = 0
    for _ in range(int(count)):
        try:
            sock = socket.create_connection((ip, int(port)), timeout=3)
            sock.sendall(b"x")
            sock.close()
            done += 1
        except OSError as exc:
            out(rc=1, errno=errno.errorcode.get(exc.errno, exc.errno), done=done)
            return 0
    out(rc=0, done=done)
    return 0


def reuseaddr_twice(ip, port):
    first = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    first.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    first.bind((ip, int(port)))
    first.listen(8)
    second = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    second.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        second.bind((ip, int(port)))
        out(first_rc=0, second_rc=0, errno="none")
    except OSError as exc:
        out(first_rc=0, second_rc=1, errno=errno.errorcode.get(exc.errno, exc.errno))
    finally:
        second.close()
        first.close()
    return 0


def main(argv):
    if len(argv) < 2:
        print("usage: w5_sock.py cc-get|cc-set|reuseport|hammer|reuseaddr-twice ...")
        return 2
    command = argv[1]
    if command == "cc-get":
        return cc_get()
    if command == "cc-set":
        return cc_set(argv[2])
    if command == "reuseport":
        return reuseport(argv[2], argv[3], argv[4], argv[5])
    if command == "hammer":
        return hammer(argv[2], argv[3], argv[4])
    if command == "reuseaddr-twice":
        return reuseaddr_twice(argv[2], argv[3])
    print("unknown subcommand %s" % command)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
