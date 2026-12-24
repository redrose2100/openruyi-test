#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2025/08/01
# @License   :   Mulan PSL v2
# @Desc      :   Test systemd-journal-remote.service restart
# #############################################
# shellcheck disable=SC1091
source "../common/common_lib.sh"

# 判据不变（test_execution 内部断言 Result=success）。这里只把失败现场的
# 证据做厚：unit 的 Result/ExecMain* 加 systemctl status 与 journal 末 20 行。
function log_unit_diagnostics() {
    local unit=$1
    local result
    result="$(systemctl show "${unit}" -p Result --value 2>/dev/null)"
    [ "${result}" = "success" ] && return 0
    LOG_ERROR "${unit} Result=${result} ExecMainStatus=$(systemctl show "${unit}" -p ExecMainStatus --value 2>/dev/null) ExecMainCode=$(systemctl show "${unit}" -p ExecMainCode --value 2>/dev/null)"
    LOG_ERROR "${unit} status: $(systemctl status "${unit}" --no-pager 2>&1 | tr '\n' '|')"
    LOG_ERROR "${unit} journal tail: $(journalctl -u "${unit}" --no-pager -n 20 2>&1 | tr '\n' '|')"
    return 1
}

# systemd-journal-remote.service 属于子包 systemd-journal-remote，主包 systemd 不带
# 它（2026-12-24 实测 systemd-261.1-25.2.or）。原来的 `rpm -ql | grep unit` 不成立就
# exit 255（= skipped），DNF_INSTALL 遇到"源里没有这个包"同样 exit 255，两条路都把
# "unit 不存在"记成静默跳过。这里改成判红，并把 rpm/dnf 的原文打进日志。
function _fail_missing_journal_remote() {
    local reason=$1
    LOG_ERROR "systemd-journal-remote.service cannot be tested: ${reason}"
    LOG_ERROR "rpm -q systemd-journal-remote:"
    rpm -q systemd-journal-remote 2>&1 | sed 's/^/    /'
    LOG_ERROR "rpm -ql systemd-journal-remote | grep -i service:"
    rpm -ql systemd-journal-remote 2>/dev/null | grep -i service | sed 's/^/    /'
    LOG_ERROR "dnf -q info systemd-journal-remote:"
    dnf -q info systemd-journal-remote 2>&1 | sed 's/^/    /'
    exit 1
}

function pre_test() {
    LOG_INFO "Start environmental preparation."
    if rpm -q systemd-journal-remote >/dev/null 2>&1 || dnf -q info systemd-journal-remote >/dev/null 2>&1; then
        DNF_INSTALL systemd-journal-remote
    else
        _fail_missing_journal_remote "the package is neither installed nor available in the enabled dnf repositories"
    fi
    rpm -ql systemd-journal-remote 2>/dev/null | grep -q systemd-journal-remote.service ||
        _fail_missing_journal_remote "the installed package does not ship systemd-journal-remote.service"
    mkdir -p /etc/ssl/ca /etc/ssl/certs /etc/ssl/private
    chmod 700 /etc/ssl/private
    chmod 755 /etc/ssl/ca /etc/ssl/certs
    openssl genrsa -out /etc/ssl/ca/ca.key 4096
    chmod 600 /etc/ssl/ca/ca.key
    tee /etc/ssl/ca/ca.cnf <<'EOF'
[ req ]
default_bits = 4096
prompt = no
default_md = sha256
distinguished_name = dn

[ dn ]
C = CN
ST = Beijing
L = Beijing
O = My Organization
OU = CA Department
CN = My Internal CA

[ v3_ca ]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:TRUE
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
EOF
    
    openssl req -x509 -new -nodes -key /etc/ssl/ca/ca.key \
    -days 3650 -out /etc/ssl/ca/ca.crt \
    -config /etc/ssl/ca/ca.cnf -extensions v3_ca
    cp /etc/ssl/ca/ca.crt /etc/ssl/ca/trusted.pem
    openssl genrsa -out /etc/ssl/private/journal-remote.key 2048
    chmod 600 /etc/ssl/private/journal-remote.key
    tee /etc/ssl/certs/journal-remote.cnf <<'EOF'
[ req ]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn

[ dn ]
C = CN
ST = Beijing
L = Beijing
O = My Organization
OU = Journal Remote
CN = journal-remote.example.com

[ v3_req ]
subjectAltName = DNS:journal-remote.example.com
extendedKeyUsage = serverAuth
keyUsage = digitalSignature, keyEncipherment
EOF
    openssl req -new -key /etc/ssl/private/journal-remote.key \
    -out /etc/ssl/certs/journal-remote.csr \
    -config /etc/ssl/certs/journal-remote.cnf
    openssl x509 -req -in /etc/ssl/certs/journal-remote.csr \
    -CA /etc/ssl/ca/ca.crt -CAkey /etc/ssl/ca/ca.key -CAcreateserial \
    -out /etc/ssl/certs/journal-remote.pem \
    -days 365 -sha256 \
    -extfile /etc/ssl/certs/journal-remote.cnf -extensions v3_req
    chmod 755 /etc/ssl/private/ -R
    # 这个配置是本次用例追加的，post_test 必须还原：否则每跑一次就多三行，
    # 残留的证书路径会带到后面的用例里。
    cp -p /etc/systemd/journal-remote.conf /tmp/journal-remote.conf.oetest.bak
    echo -e "ServerKeyFile=/etc/ssl/private/journal-remote.key\nServerCertificateFile=/etc/ssl/certs/journal-remote.pem\nTrustedCertificateFile=/etc/ssl/ca/trusted.pem" >> /etc/systemd/journal-remote.conf
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution systemd-journal-remote.service
    log_unit_diagnostics systemd-journal-remote.service
    LOG_INFO "journal-remote.conf: $(tr '\n' '|' </etc/systemd/journal-remote.conf 2>&1)"
    test_reload systemd-journal-remote.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "Start environmental preparation."
    if [ -f /tmp/journal-remote.conf.oetest.bak ]; then
        mv -f /tmp/journal-remote.conf.oetest.bak /etc/systemd/journal-remote.conf
    fi
    rm -rf /etc/ssl/ca/ca* /etc/ssl/ca/trusted.pem /etc/ssl/certs/journal-remote* /etc/ssl/private/journal-remote*
    DNF_REMOVE "$@"
    LOG_INFO "End of environmental preparation!"
}

main "$@"
