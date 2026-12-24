#!/usr/bin/python3
# -*- coding: utf-8 -*-
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
"""在给定路径上挂一个 inotify 监视，把收到的事件逐行写进日志。

用法：w5_inotify.py <path> <ready_file> <log_file> <seconds>
输出行：<EVENT>|<EVENT> <name>
ready_file 只在 inotify_add_watch 成功后才写，调用方据此决定何时制造事件；
初始化失败打印 errno 原文并返回 2（由用例判红，不静默当成“没事件”）。
"""

import ctypes
import os
import select
import struct
import sys
import time

IN_ALL_EVENTS = 0x0FFF

EVENT_NAMES = {
    0x00000001: "ACCESS",
    0x00000002: "MODIFY",
    0x00000004: "ATTRIB",
    0x00000008: "CLOSE_WRITE",
    0x00000010: "CLOSE_NOWRITE",
    0x00000020: "OPEN",
    0x00000040: "MOVED_FROM",
    0x00000080: "MOVED_TO",
    0x00000100: "CREATE",
    0x00000200: "DELETE",
    0x00000400: "DELETE_SELF",
    0x00000800: "MOVE_SELF",
}


def main(argv):
    if len(argv) != 5:
        print("usage: w5_inotify.py <path> <ready_file> <log_file> <seconds>")
        return 2
    path, ready, log, seconds = argv[1], argv[2], argv[3], float(argv[4])
    libc = ctypes.CDLL("libc.so.6", use_errno=True)
    libc.inotify_init1.restype = ctypes.c_int
    libc.inotify_add_watch.restype = ctypes.c_int
    handle = libc.inotify_init1(os.O_NONBLOCK)
    if handle < 0:
        print("inotify_init1 errno=%s" % ctypes.get_errno())
        return 2
    watch = libc.inotify_add_watch(handle, path.encode(), IN_ALL_EVENTS)
    if watch < 0:
        print("inotify_add_watch(%s) errno=%s" % (path, ctypes.get_errno()))
        os.close(handle)
        return 2
    with open(ready, "w", encoding="utf-8") as handle_file:
        handle_file.write("ready\n")
    deadline = time.monotonic() + seconds
    output = open(log, "w", encoding="utf-8")
    while time.monotonic() < deadline:
        readable, _, _ = select.select([handle], [], [], 0.2)
        if not readable:
            continue
        data = os.read(handle, 65536)
        if not data:
            continue
        offset = 0
        while offset + 16 <= len(data):
            _wd, mask, _cookie, length = struct.unpack_from("iIII", data, offset)
            offset += 16
            name = data[offset:offset + length].split(b"\0")[0].decode("utf-8", "replace")
            offset += length
            bits = [label for bit, label in sorted(EVENT_NAMES.items()) if mask & bit]
            output.write("%s %s\n" % ("|".join(bits), name))
            output.flush()
    output.close()
    os.close(handle)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
