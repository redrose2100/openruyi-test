#!/usr/bin/python3
# -*- coding: utf-8 -*-
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
"""wave5 时钟探针：clock_gettime/getres、timerfd、clock_nanosleep、POSIX timer。

每个子命令把结论打成一行 key=value。不支持的时钟返回 -1（用例据此判红/取证据），
系统调用失败打印 errno 名字，绝不把失败吞成 0。
"""

import ctypes
import errno
import os
import select
import signal
import struct
import sys
import time

CLOCK_REALTIME = 0
CLOCK_MONOTONIC = 1
CLOCK_PROCESS_CPUTIME_ID = 2
CLOCK_THREAD_CPUTIME_ID = 3
CLOCK_MONOTONIC_RAW = 4
CLOCK_REALTIME_COARSE = 5
CLOCK_MONOTONIC_COARSE = 6
CLOCK_BOOTTIME = 7
CLOCK_REALTIME_ALARM = 8
CLOCK_BOOTTIME_ALARM = 9
CLOCK_TAI = 11

TIMER_ABSTIME = 1
SIGEV_SIGNAL = 0

LIBC = ctypes.CDLL("libc.so.6", use_errno=True)


class Timespec(ctypes.Structure):
    _fields_ = [("tv_sec", ctypes.c_long), ("tv_nsec", ctypes.c_long)]


class Itimerspec(ctypes.Structure):
    _fields_ = [("it_interval", Timespec), ("it_value", Timespec)]


class Sigevent(ctypes.Structure):
    _fields_ = [
        ("sigev_value", ctypes.c_void_p),
        ("sigev_signo", ctypes.c_int),
        ("sigev_notify", ctypes.c_int),
        ("sigev_tid", ctypes.c_int),
    ]


def out(**fields):
    print(" ".join("%s=%s" % (key, value) for key, value in fields.items()))
    sys.stdout.flush()


def now_ns(clock_id):
    spec = Timespec()
    if LIBC.clock_gettime(clock_id, ctypes.byref(spec)) != 0:
        return -1
    return spec.tv_sec * 1000000000 + spec.tv_nsec


def resolution_ns(clock_id):
    spec = Timespec()
    if LIBC.clock_getres(clock_id, ctypes.byref(spec)) != 0:
        return -1
    return spec.tv_sec * 1000000000 + spec.tv_nsec


def ns_to_spec(value):
    return Timespec(int(value // 1000000000), int(value % 1000000000))


def cmd_read():
    out(
        realtime=now_ns(CLOCK_REALTIME),
        realtime_coarse=now_ns(CLOCK_REALTIME_COARSE),
        monotonic=now_ns(CLOCK_MONOTONIC),
        monotonic_raw=now_ns(CLOCK_MONOTONIC_RAW),
        boottime=now_ns(CLOCK_BOOTTIME),
        tai=now_ns(CLOCK_TAI),
        process_cpu=now_ns(CLOCK_PROCESS_CPUTIME_ID),
        thread_cpu=now_ns(CLOCK_THREAD_CPUTIME_ID),
    )
    return 0


def cmd_res():
    out(
        realtime=resolution_ns(CLOCK_REALTIME),
        realtime_coarse=resolution_ns(CLOCK_REALTIME_COARSE),
        monotonic=resolution_ns(CLOCK_MONOTONIC),
        monotonic_coarse=resolution_ns(CLOCK_MONOTONIC_COARSE),
        boottime=resolution_ns(CLOCK_BOOTTIME),
        thread_cpu=resolution_ns(CLOCK_THREAD_CPUTIME_ID),
    )
    return 0


def timerfd_create():
    LIBC.timerfd_create.restype = ctypes.c_int
    handle = LIBC.timerfd_create(CLOCK_MONOTONIC, 0)
    if handle < 0:
        raise OSError(ctypes.get_errno(), "timerfd_create")
    return handle


def timerfd_arm(handle, value_ns, interval_ns):
    spec = Itimerspec(ns_to_spec(interval_ns), ns_to_spec(value_ns))
    return LIBC.timerfd_settime(handle, 0, ctypes.byref(spec), None)


def timerfd_remaining(handle):
    spec = Itimerspec()
    if LIBC.timerfd_gettime(handle, ctypes.byref(spec)) != 0:
        return -1
    return spec.it_value.tv_sec * 1000000000 + spec.it_value.tv_nsec


def timerfd_wait(handle, timeout_s):
    readable, _, _ = select.select([handle], [], [], timeout_s)
    if not readable:
        return None
    return struct.unpack("Q", os.read(handle, 8))[0]


def cmd_timerfd(interval_ms, count, periodic):
    handle = timerfd_create()
    try:
        interval = int(interval_ms) * 1000000
        LIBC.timerfd_settime(handle, 0,
                             ctypes.byref(Itimerspec(ns_to_spec(interval if periodic else 0),
                                                     ns_to_spec(interval))), None)
        start = now_ns(CLOCK_MONOTONIC)
        fired = 0
        first_ms = -1
        while fired < count:
            ticks = timerfd_wait(handle, 5)
            if ticks is None:
                break
            if fired == 0:
                first_ms = (now_ns(CLOCK_MONOTONIC) - start) // 1000000
            fired += ticks
        elapsed_ms = (now_ns(CLOCK_MONOTONIC) - start) // 1000000
        out(fired=fired, first_ms=first_ms, elapsed_ms=elapsed_ms)
        return 0
    finally:
        os.close(handle)


def cmd_timerfd_rearm():
    handle = timerfd_create()
    try:
        timerfd_arm(handle, 5000000000, 0)
        before = timerfd_remaining(handle) // 1000000
        start = now_ns(CLOCK_MONOTONIC)
        timerfd_arm(handle, 100000000, 0)
        after = timerfd_remaining(handle) // 1000000
        ticks = timerfd_wait(handle, 2)
        waited_ms = (now_ns(CLOCK_MONOTONIC) - start) // 1000000
        out(remaining_before_ms=before, remaining_after_ms=after,
            fired=0 if ticks is None else ticks, waited_ms=waited_ms)
        return 0
    finally:
        os.close(handle)


def cmd_timerfd_cancel():
    handle = timerfd_create()
    try:
        timerfd_arm(handle, 100000000, 100000000)
        if timerfd_arm(handle, 0, 0) != 0:
            out(rc=1, errno=errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
            return 0
        remaining = timerfd_remaining(handle)
        ticks = timerfd_wait(handle, 0.4)
        out(rc=0, remaining_ns=remaining, fired=0 if ticks is None else ticks)
        return 0
    finally:
        os.close(handle)


def cmd_nanosleep_abs(milliseconds):
    deadline = now_ns(CLOCK_MONOTONIC) + int(milliseconds) * 1000000
    target = ns_to_spec(deadline)
    rc = LIBC.clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, ctypes.byref(target), None)
    elapsed_ms = (now_ns(CLOCK_MONOTONIC) - (deadline - int(milliseconds) * 1000000)) // 1000000
    out(rc=0 if rc == 0 else 1, errno=errno.errorcode.get(rc, rc), elapsed_ms=elapsed_ms)
    return 0


def cmd_settime_monotonic():
    spec = ns_to_spec(now_ns(CLOCK_MONOTONIC) + 60000000000)
    rc = LIBC.clock_settime(CLOCK_MONOTONIC, ctypes.byref(spec))
    out(rc=0 if rc == 0 else 1, errno="none" if rc == 0 else errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
    return 0


def cmd_monotonic_scan(count):
    previous = now_ns(CLOCK_MONOTONIC)
    backwards = 0
    for _ in range(int(count)):
        current = now_ns(CLOCK_MONOTONIC)
        if current < previous:
            backwards += 1
        previous = current
    out(samples=int(count), backwards=backwards)
    return 0


def cmd_posix_timer(milliseconds):
    timer = ctypes.c_int(0)
    event = Sigevent()
    event.sigev_value = None
    event.sigev_signo = signal.SIGUSR1
    event.sigev_notify = SIGEV_SIGNAL
    event.sigev_tid = 0
    rc = LIBC.timer_create(CLOCK_MONOTONIC, ctypes.byref(event), ctypes.byref(timer))
    if rc != 0:
        out(rc=1, stage="create", errno=errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
        return 0
    spec = Itimerspec(Timespec(0, 0), ns_to_spec(int(milliseconds) * 1000000))
    start = now_ns(CLOCK_MONOTONIC)
    if LIBC.timer_settime(timer, 0, ctypes.byref(spec), None) != 0:
        out(rc=1, stage="settime", errno=errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
        LIBC.timer_delete(timer)
        return 0
    signal.sigwait([signal.SIGUSR1])
    elapsed_ms = (now_ns(CLOCK_MONOTONIC) - start) // 1000000
    LIBC.timer_delete(timer)
    out(rc=0, fired=1, elapsed_ms=elapsed_ms)
    return 0


def cmd_thread_cpu_burn(milliseconds):
    start_thread = now_ns(CLOCK_THREAD_CPUTIME_ID)
    start_wall = now_ns(CLOCK_MONOTONIC)
    deadline = time.monotonic() + int(milliseconds) / 1000.0
    counter = 0
    while time.monotonic() < deadline:
        counter += 1
    thread_ms = (now_ns(CLOCK_THREAD_CPUTIME_ID) - start_thread) // 1000000
    wall_ms = (now_ns(CLOCK_MONOTONIC) - start_wall) // 1000000
    out(thread_cpu_ms=thread_ms, wall_ms=wall_ms)
    return 0


def cmd_proc_cpu_sleep(milliseconds):
    start_proc = now_ns(CLOCK_PROCESS_CPUTIME_ID)
    start_wall = now_ns(CLOCK_MONOTONIC)
    time.sleep(int(milliseconds) / 1000.0)
    proc_ms = (now_ns(CLOCK_PROCESS_CPUTIME_ID) - start_proc) // 1000000
    wall_ms = (now_ns(CLOCK_MONOTONIC) - start_wall) // 1000000
    out(proc_cpu_ms=proc_ms, wall_ms=wall_ms)
    return 0


def cmd_now_ns():
    out(realtime=now_ns(CLOCK_REALTIME), monotonic=now_ns(CLOCK_MONOTONIC))
    return 0


def cmd_jump(delta_seconds):
    old = now_ns(CLOCK_REALTIME)
    target = ns_to_spec(old + int(delta_seconds) * 1000000000)
    rc = LIBC.clock_settime(CLOCK_REALTIME, ctypes.byref(target))
    out(rc=0 if rc == 0 else 1, old_ns=old, new_ns=now_ns(CLOCK_REALTIME),
        errno="none" if rc == 0 else errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
    return 0


def cmd_settime_ns(value):
    spec = ns_to_spec(int(value))
    rc = LIBC.clock_settime(CLOCK_REALTIME, ctypes.byref(spec))
    out(rc=0 if rc == 0 else 1, errno="none" if rc == 0 else errno.errorcode.get(ctypes.get_errno(), ctypes.get_errno()))
    return 0


def main(argv):
    if len(argv) < 2:
        print("usage: w5_clock.py read|res|timerfd|timerfd-rearm|timerfd-cancel|nanosleep-abs|settime-monotonic|monotonic-scan|posix-timer|thread-cpu|proc-cpu-sleep|now-ns|jump|settime-ns ...")
        return 2
    command = argv[1]
    if command == "read":
        return cmd_read()
    if command == "res":
        return cmd_res()
    if command == "timerfd":
        return cmd_timerfd(argv[2], int(argv[3]), argv[4] == "periodic")
    if command == "timerfd-rearm":
        return cmd_timerfd_rearm()
    if command == "timerfd-cancel":
        return cmd_timerfd_cancel()
    if command == "nanosleep-abs":
        return cmd_nanosleep_abs(argv[2])
    if command == "settime-monotonic":
        return cmd_settime_monotonic()
    if command == "monotonic-scan":
        return cmd_monotonic_scan(argv[2])
    if command == "posix-timer":
        return cmd_posix_timer(argv[2])
    if command == "thread-cpu":
        return cmd_thread_cpu_burn(argv[2])
    if command == "proc-cpu-sleep":
        return cmd_proc_cpu_sleep(argv[2])
    if command == "now-ns":
        return cmd_now_ns()
    if command == "jump":
        return cmd_jump(argv[2])
    if command == "settime-ns":
        return cmd_settime_ns(argv[2])
    print("unknown subcommand %s" % command)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
