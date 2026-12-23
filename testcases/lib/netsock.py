#!/usr/bin/python3
# -*- coding: utf-8 -*-
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
"""matrix 网络用例的 socket 探针：只用标准库、只连本机/本 netns 地址。

每个子命令把结论打成一行 key=value；失败时带 errno 原文，用例据此断言。
"""

import os
import socket
import struct
import sys
import time

ICMP_ECHO_REQUEST = 8
ICMP_ECHO_REPLY = 0


def out(**fields):
    print(" ".join("%s=%s" % (key, value) for key, value in fields.items()))


def checksum(data):
    if len(data) % 2:
        data += b"\x00"
    total = 0
    for index in range(0, len(data), 2):
        total += (data[index] << 8) + data[index + 1]
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    return ~total & 0xFFFF


def icmp_packet(identifier, payload, reply=False):
    header = struct.pack("!BBHHH", ICMP_ECHO_REPLY if reply else ICMP_ECHO_REQUEST,
                         0, 0, identifier, 1)
    packet = header + payload
    return struct.pack("!BBHHH", ICMP_ECHO_REPLY if reply else ICMP_ECHO_REQUEST,
                       0, checksum(packet), identifier, 1) + payload


def tcp_server(ip, port, ready, halfclose):
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind((ip, int(port)))
    server.listen(1)
    open(ready, "w").close()
    conn, _ = server.accept()
    conn.settimeout(10)
    data = b""
    while True:
        chunk = conn.recv(65536)
        if not chunk:
            break
        data += chunk
        if halfclose and data.endswith(b"\n"):
            break
    conn.sendall(b"ACK:" + data)
    conn.close()
    server.close()
    out(role="server", received=len(data))


def tcp_client(ip, port, payload, halfclose):
    client = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    client.settimeout(10)
    client.connect((ip, int(port)))
    client.sendall(payload.encode() + b"\n")
    if halfclose:
        client.shutdown(socket.SHUT_WR)
    reply = b""
    while True:
        chunk = client.recv(65536)
        if not chunk:
            break
        reply += chunk
    client.close()
    out(role="client", reply=reply.decode(errors="replace"), bytes=len(reply))


def udp_server(ip, port, ready):
    server = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    server.bind((ip, int(port)))
    server.settimeout(15)
    open(ready, "w").close()
    data, peer = server.recvfrom(65536)
    server.sendto(b"ACK:" + data, peer)
    server.close()
    out(role="server", received=len(data), peer=peer[0])


def udp_client(ip, port, payload):
    client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    client.settimeout(10)
    client.sendto(payload.encode(), (ip, int(port)))
    reply, _ = client.recvfrom(65536)
    client.close()
    out(role="client", reply=reply.decode(errors="replace"), bytes=len(reply))


def icmp_echo(ip, size, df):
    identifier = os.getpid() & 0xFFFF
    payload = b"x" * max(0, int(size) - 8)
    sock = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP)
    sock.settimeout(5)
    if df:
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MTU_DISCOVER, socket.IP_PMTUDISC_DO)
    try:
        sock.sendto(icmp_packet(identifier, payload), (ip, 0))
    except OSError as exc:
        out(role="client", rc=exc.errno, error=exc.strerror, size=size)
        return 2
    deadline = time.time() + 5
    while time.time() < deadline:
        packet, _ = sock.recvfrom(65536)
        offset = (packet[0] & 0x0F) * 4
        kind, _, _, ident, _ = struct.unpack("!BBHHH", packet[offset:offset + 8])
        if kind == ICMP_ECHO_REPLY and ident == identifier:
            out(role="client", rc=0, reply_bytes=len(packet) - offset, size=size)
            return 0
    out(role="client", rc=1, error="no ICMP echo reply", size=size)
    return 1


def raw_roundtrip(ip, udp_port, payload, two_sockets=False):
    """IPPROTO_RAW + IP_HDRINCL 自己构造 IP/UDP 头打给本地 UDP server。

    同时开 IPPROTO_UDP raw socket 收回应包；两个 socket 时验证互不干扰。
    """
    body = payload.encode()
    udp_len = 8 + len(body)
    total_len = 20 + udp_len
    source_port = 39000 + (os.getpid() % 1000)
    ip_header = struct.pack("!BBHHHBBH4s4s", 0x45, 0, total_len, 0, 0, 64,
                            socket.IPPROTO_UDP, 0, socket.inet_aton(ip),
                            socket.inet_aton(ip))
    udp_header = struct.pack("!HHHH", source_port, int(udp_port), udp_len, 0)
    sender = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_RAW)
    sender.setsockopt(socket.IPPROTO_IP, socket.IP_HDRINCL, 1)
    receivers = [socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_UDP)]
    if two_sockets:
        receivers.append(socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_UDP))
    for one in receivers:
        one.settimeout(5)
        one.bind((ip, 0))
    sender.sendto(ip_header + udp_header + body, (ip, 0))
    replies = []
    errors = []
    for one in receivers:
        try:
            packet, _ = one.recvfrom(65536)
            replies.append(len(packet))
        except OSError as exc:
            errors.append("%s:%s" % (exc.errno, exc.strerror))
    for one in receivers:
        one.close()
    sender.close()
    out(role="client", rc=0 if replies else 1, sockets=len(receivers),
        replies=",".join(str(value) for value in replies),
        errors=",".join(errors) if errors else "-", payload=len(body))
    return 0 if replies else 1


def bind_twice(family, ip, port):
    port = int(port)
    if family == "tcp":
        kind, proto = socket.SOCK_STREAM, socket.IPPROTO_TCP
    elif family == "udp":
        kind, proto = socket.SOCK_DGRAM, socket.IPPROTO_UDP
    elif family == "icmp":
        kind, proto = socket.SOCK_DGRAM, socket.IPPROTO_ICMP
    else:
        kind, proto = socket.SOCK_RAW, socket.IPPROTO_ICMP

    first = socket.socket(socket.AF_INET, kind, proto)
    second = socket.socket(socket.AF_INET, kind, proto)
    first_rc = 0
    try:
        first.bind((ip, port))
    except OSError as exc:
        first_rc = exc.errno
    second_rc = 0
    second_error = "-"
    try:
        second.bind((ip, port))
    except OSError as exc:
        second_rc = exc.errno
        second_error = exc.strerror
    reuse = socket.socket(socket.AF_INET, kind, proto)
    reuse.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    reuse_rc = 0
    try:
        reuse.bind((ip, port))
    except OSError as exc:
        reuse_rc = exc.errno
    reuse.close()
    second.close()
    first.close()
    out(role="bind", family=family, first_rc=first_rc, second_rc=second_rc,
        second_error=second_error, reuse_rc=reuse_rc)
    return 0


def _mtu_socket(family, ip, port):
    if family == "tcp":
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.settimeout(5)
        sock.connect((ip, int(port)))
        return sock
    if family == "udp":
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.settimeout(5)
        return sock
    if family == "icmp":
        return socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP)
    return socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_RAW)


def mtu_probe(family, ip, port, size):
    size = int(size)
    if family == "icmp":
        return icmp_echo(ip, size, True)
    sock = _mtu_socket(family, ip, port)
    try:
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MTU_DISCOVER, socket.IP_PMTUDISC_DO)
        if family == "tcp":
            sent = sock.send(b"x" * size)
        elif family == "udp":
            sock.sendto(b"x" * size, (ip, int(port)))
            sent = size
        else:
            total = 20 + size
            header = struct.pack("!BBHHHBBH4s4s", 0x45, 0, total, 0, 0, 64,
                                 socket.IPPROTO_UDP, 0, socket.inet_aton(ip),
                                 socket.inet_aton(ip))
            sent = sock.sendto(header + b"x" * size, (ip, 0))
    except OSError as exc:
        out(role="mtu", family=family, rc=exc.errno, error=exc.strerror, size=size)
        sock.close()
        return 2
    out(role="mtu", family=family, rc=0, sent=sent, size=size)
    sock.close()
    return 0


def shutdown_probe(family, ip, port):
    """shutdown(SHUT_WR) 之后接收方向仍可用；不支持时把 errno 原文打出来。"""
    port = int(port)
    if family == "tcp":
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.settimeout(10)
        sock.connect((ip, port))
        sock.sendall(b"half\n")
    elif family == "udp":
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.settimeout(10)
        sock.connect((ip, port))
        sock.send(b"half\n")
    elif family == "icmp":
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_ICMP)
        sock.settimeout(10)
        sock.connect((ip, 0))
        sock.send(icmp_packet(os.getpid() & 0xFFFF, b"half"))
    else:
        sock = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP)
        sock.settimeout(10)
        sock.connect((ip, 0))
        sock.send(icmp_packet(os.getpid() & 0xFFFF, b"half"))
    shutdown_rc = 0
    shutdown_error = "-"
    try:
        sock.shutdown(socket.SHUT_WR)
    except OSError as exc:
        shutdown_rc = exc.errno
        shutdown_error = exc.strerror
    recv_rc = 0
    recv_error = "-"
    recv_bytes = 0
    try:
        recv_bytes = len(sock.recv(65536))
    except OSError as exc:
        recv_rc = exc.errno
        recv_error = exc.strerror
    sock.close()
    out(role="shutdown", family=family, shutdown_rc=shutdown_rc,
        shutdown_error=shutdown_error, recv_rc=recv_rc, recv_error=recv_error,
        recv_bytes=recv_bytes)
    return 0


def main(argv):
    command = argv[1]
    if command == "tcp-server":
        tcp_server(argv[2], argv[3], argv[4], len(argv) > 5 and argv[5] == "halfclose")
    elif command == "tcp-client":
        tcp_client(argv[2], argv[3], argv[4], len(argv) > 5 and argv[5] == "halfclose")
    elif command == "udp-server":
        udp_server(argv[2], argv[3], argv[4])
    elif command == "udp-client":
        udp_client(argv[2], argv[3], argv[4])
    elif command == "bind-twice":
        bind_twice(argv[2], argv[3], argv[4])
    elif command == "mtu-probe":
        return mtu_probe(argv[2], argv[3], argv[4], argv[5])
    elif command == "icmp-echo":
        return icmp_echo(argv[2], argv[3], len(argv) > 4 and argv[4] == "df")
    elif command == "raw-roundtrip":
        return raw_roundtrip(argv[2], argv[3], argv[4])
    elif command == "raw-two-sockets":
        return raw_roundtrip(argv[2], argv[3], argv[4], two_sockets=True)
    elif command == "shutdown-probe":
        return shutdown_probe(argv[2], argv[3], argv[4])
    else:
        print("unknown command: %s" % command, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
