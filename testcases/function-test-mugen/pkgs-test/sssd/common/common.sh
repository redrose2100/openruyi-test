#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   wenjun
# @Contact   :   1009065695@qq.com
# @Date      :   2023.09.21
# @License   :   Mulan PSL v2
# @Desc      :   sssd prepare
# ############################################
# shellcheck disable=SC1091
source "../common/common_lib.sh"

# OpenLDAP init follows openRuyi 2.7 README.openruyi:
#   slapadd -F /etc/openldap/slapd.d -n 0 -l /usr/share/openldap/slapd-initial.ldif
#   slaptest -F /etc/openldap/slapd.d -u && chown -R ldap:ldap /etc/openldap/slapd.d
# 2.7 的 slaptest -u 是 dry-run（help 原文：don't fail if databases cannot be opened,
# but config is fine），带 -u 才不会去 slap_startup 打开数据库。pid 失败另有原因：
# slaptest 无条件 test_file(olcPidFile)，父目录不存在时 fopen 就 ENOENT，与 -u 无关；
# 所以把 olcPidFile 钉到测试自有的 /run/slapd-sssdtest，不依赖运行中的 slapd。
# (template path discovered at runtime via rpm -ql; 2.6 shipped /usr/share/doc/openldap/slapd.ldif.default)

# 常量目录依赖套内串行执行（mugen 一次只跑一例，sssd 17 例共用 1 台机）；
# 若将来并行/分片，改为带 pid 或 case 名的后缀。
SLAPD_DB_DIR=/var/lib/ldap-slapdtest
# node2 上的还原标记；内容只允许 none 或一个绝对路径。
SLAPD_DD_MARK=/tmp/slapd_dd_bak.path
# node2 上 firewalld 的原始状态标记（"<active> <enabled>" 或 absent），
# server.sh 停 firewalld 之前写入，post 只恢复到该状态。
SLAPD_FW_MARK=/tmp/slapd_firewalld.state
# slapd 的 pid 文件目录归测试自管，避免去碰 /run/slapd。
SLAPD_PID_DIR=/run/slapd-sssdtest
# marker 探针的 stderr 单独落盘：mugen 开着 set -x，xtrace 走 stderr；若用
# 2>&1 会把 xtrace 并进 $(...) 的 stdout，把 marker 协议串污染成 bad-marker。
SLAPD_PROBE_ERR=/tmp/slapd_marker_probe.err
# 上一轮 pre_test 已清理过 stale 备份的标记，用于识别“清理没生效”的重复出现。
SLAPD_STALE_MARK=/tmp/slapd_stale_backup.cleaned

# slaptest 自证失败时 server.sh 在 node2 上留下的 marker；内容固定为
# pos_rc=.. neg_pos_rc=.. neg_rc=.. reason=..。它只影响 run_test 的一条断言，
# 不阻断 slapd 启动。清理与读取都必须走 node2，本地 rm -f 清不到它。
_sssd_selftest_marker_clear() {
    local out rc
    out=$(P_SSH_CMD --node 2 --cmd 'rm -f /tmp/sssd_selftest_failed' 2>&1)
    rc=$?
    if [ $rc -ne 0 ]; then
        LOG_WARN "cannot remove /tmp/sssd_selftest_failed on node2 (rc=$rc): $(printf '%s' "$out" | tr '\n' ' ')"
    fi
    return 0
}

# run_test 阶段唯一的自检断言：node2 上 marker 非空即判红，空则记一次通过。
# 17 个用例各自定义 run_test，本文件插不进去；common_lib.sh 的 main 在 run_test
# 返回后立刻调用 CASE_RESULT，所以在那一处接一次，每例只判一次、不重复判。
_sssd_selftest_assert() {
    local out rc marker verdict
    out=$(P_SSH_CMD --node 2 --cmd 'cat /tmp/sssd_selftest_failed 2>/dev/null' 2>/dev/null)
    rc=$?
    marker=$(printf '%s' "$out" | tr -d '\r')
    LOG_INFO "self-test marker: rc=${rc} marker=[$(printf '%s' "$marker" | tr '\n' ' ')]"
    if [ $rc -ne 0 ]; then
        verdict=1
        CHECK_RESULT "$verdict" 0 0 "cannot read /tmp/sssd_selftest_failed on node2 (rc=${rc})"
        return 0
    fi
    if [ -n "$marker" ]; then
        verdict=1
        CHECK_RESULT "$verdict" 0 0 "self-test failed on node2: ${marker}"
    else
        verdict=0
        CHECK_RESULT "$verdict" 0 0 "self-test marker absent on node2 (pos_rc/neg_pos_rc/neg_rc clean)"
    fi
    return 0
}

# 本文件被重复 source 时只包装一次：否则 _sssd_case_result_orig 会取自上一次的
# 包装体，调用链变成 包装→assert→包装→… ，表现为栈溢出（rc 139 一类），
# 与产品无关。今天看起来不会发生，只因为 line 20 每次都重新 source
# common_lib.sh 并重定义 CASE_RESULT；一旦那边加了自己的 source 守卫，这个
# 循环立刻成为活的，所以守卫必须留在这里。
if ! declare -f CASE_RESULT | grep -q "_sssd_selftest_assert"; then
    eval "function _sssd_case_result_orig() $(declare -f CASE_RESULT | sed '1d')"
    function CASE_RESULT() {
        _sssd_selftest_assert
        _sssd_case_result_orig "$@"
    }
fi

# 只读 stdout 取 marker：stderr 落 ${SLAPD_PROBE_ERR}，失败时打末 5 行当证据。
# LOG_WARN 不能写在这里面被 $(...) 一起捕获，所以结果经全局变量返回。
_slapd_last_probe=""
function _slapd_marker_probe() {
    local probe rc
    probe=$(P_SSH_CMD --node 2 --cmd "if [ -f ${SLAPD_DD_MARK} ]; then printf 'marker:'; cat ${SLAPD_DD_MARK}; else printf 'absent\\n'; fi" 2>"${SLAPD_PROBE_ERR}")
    rc=$?
    _slapd_last_probe=$probe
    if [ $rc -ne 0 ]; then
        LOG_WARN "post_restore=unreachable (rc=$rc); probe stdout: $(printf '%s\n' "$probe" | head -n 1); stderr tail: $(tail -n 5 "${SLAPD_PROBE_ERR}" 2>/dev/null | tr '\n' ' ')"
    fi
    return $rc
}

# 上一例若被中断（post_test 没跑完），先按 node2 上的标记把机器还原；
# 无标记但存在 /etc/openldap/slapd.d.bak.* 的残留，逐个 WARN stale-backup=<path>
# 后删除（只删这个前缀）。同一处 stale 第二次出现即判红，证明还原没生效。
# 异常分支（空内容 / 没有前导斜杠 / 路径不存在 / 不是目录）只删标记，
# 绝不对 /etc/openldap/slapd.d 做任何删除。
function _slapd_dd_heal() {
    local probe rc bak state stale d
    _slapd_marker_probe
    rc=$?
    probe=$_slapd_last_probe
    if [ $rc -ne 0 ]; then
        LOG_WARN "skip marker heal, node2 unreachable"
    else
        case "$probe" in
            absent)
                ;;
            marker:none)
                LOG_INFO "post_restore=heal marker=none: remove leftover /etc/openldap/slapd.d"
                P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d; rm -f ${SLAPD_DD_MARK}; rm -f ${SLAPD_STALE_MARK}" >/dev/null 2>&1 ||
                    LOG_WARN "post_restore=heal-failed marker=none"
                ;;
            marker:*)
                bak=${probe#marker:}
                ;;
            *)
                LOG_WARN "post_restore=bad-marker: $(printf '%s\n' "$probe" | head -n 1)"
                P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
                ;;
        esac
        if [ -n "$bak" ]; then
            case "$bak" in
                /*[!A-Za-z0-9._+/-]*|*/|/)
                    LOG_WARN "post_restore=bad-marker: '$bak'"
                    P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
                    bak=""
                    ;;
            esac
        fi
        if [ -n "$bak" ]; then
            state=$(P_SSH_CMD --node 2 --cmd "test -d '$bak' && echo dir || echo nodir" 2>"${SLAPD_PROBE_ERR}")
            rc=$?
            if [ $rc -ne 0 ] || [ "$(printf '%s' "$state" | tail -n 1)" != "dir" ]; then
                LOG_WARN "post_restore=bad-marker: '$bak' is not a directory on node2; stderr: $(tail -n 5 "${SLAPD_PROBE_ERR}" 2>/dev/null | tr '\n' ' ')"
                P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            else
                LOG_INFO "post_restore=heal restore '$bak' -> /etc/openldap/slapd.d"
                P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d && mv '$bak' /etc/openldap/slapd.d && rm -f ${SLAPD_DD_MARK} ${SLAPD_STALE_MARK}" >/dev/null 2>&1 ||
                    LOG_WARN "post_restore=heal-failed restore '$bak'"
            fi
        fi
    fi

    # 残留备份扫描：路径必须是 /etc/openldap/slapd.d.bak.<非空>，其它一律不碰。
    stale=$(P_SSH_CMD --node 2 --cmd "for d in /etc/openldap/slapd.d.bak.*; do [ -d \"\$d\" ] && printf '%s\n' \"\$d\"; done" 2>"${SLAPD_PROBE_ERR}")
    rc=$?
    if [ $rc -ne 0 ]; then
        LOG_WARN "post_restore=unreachable while listing stale backups (rc=$rc); stderr: $(tail -n 5 "${SLAPD_PROBE_ERR}" 2>/dev/null | tr '\n' ' ')"
        return 0
    fi
    if [ -z "$stale" ]; then
        P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_STALE_MARK}" >/dev/null 2>&1
        return 0
    fi
    if P_SSH_CMD --node 2 --cmd "test -f ${SLAPD_STALE_MARK}" >/dev/null 2>&1; then
        LOG_ERROR "post_restore=stale-backup reappeared after the previous pre_test cleaned it, restore did not take effect"
        LOG_ERROR "marker=[$(P_SSH_CMD --node 2 --cmd "cat ${SLAPD_DD_MARK}" 2>/dev/null)] backups=[$(printf '%s' "$stale" | tr '\n' ' ')]"
        exit 1
    fi
    while IFS= read -r d; do
        [ -n "$d" ] || continue
        case "$d" in
            /etc/openldap/slapd.d.bak.?*) ;;
            *)
                LOG_WARN "stale-backup=ignore '$d' (outside /etc/openldap/slapd.d.bak.*)"
                continue
                ;;
        esac
        LOG_WARN "stale-backup=$d"
        P_SSH_CMD --node 2 --cmd "rm -rf '$d'" >/dev/null 2>&1 ||
            LOG_WARN "stale-backup-remove-failed=$d"
    done <<< "$stale"
    P_SSH_CMD --node 2 --cmd "printf 'cleaned\n' > ${SLAPD_STALE_MARK}" >/dev/null 2>&1 ||
        LOG_WARN "cannot write ${SLAPD_STALE_MARK}"
    if [ "$(P_SSH_CMD --node 2 --cmd "cat ${SLAPD_STALE_MARK}" 2>"${SLAPD_PROBE_ERR}")" != "cleaned" ]; then
        LOG_ERROR "cannot read back ${SLAPD_STALE_MARK} after writing it"
        exit 1
    fi
}

# 清空测试自有库目录：先停 slapd（停不下来只记 WARN），再删，删不掉就判红。
function _slapd_db_dir_reset() {
    local out rc
    out=$(P_SSH_CMD --node 2 --cmd "systemctl stop slapd >/dev/null 2>&1 || echo 'warn: stop slapd failed'
sleep 2
if [ -e ${SLAPD_DB_DIR} ]; then
    rm -rf ${SLAPD_DB_DIR}
    if [ -e ${SLAPD_DB_DIR} ]; then
        echo 'busy: db dir still exists'; lsof ${SLAPD_DB_DIR} 2>&1 | head -n 5; ls -la ${SLAPD_DB_DIR} 2>&1
        exit 1
    fi
    echo 'note: cleared ${SLAPD_DB_DIR}'
fi
exit 0" 2>"${SLAPD_PROBE_ERR}")
    rc=$?
    [ -n "$out" ] && LOG_INFO "$out"
    if [ $rc -ne 0 ]; then
        LOG_ERROR "cannot clear ${SLAPD_DB_DIR} on node2 (rc=$rc): $(tail -n 5 "${SLAPD_PROBE_ERR}" 2>/dev/null | tr '\n' ' ')"
        return 1
    fi
    return 0
}

function openldap_server_pre() {
    # 上一例的 slaptest 自检结论先清掉（node2 上），否则 run_test 会读到旧 marker。
    _sssd_selftest_marker_clear
    # 上一例残留（标记 + 测试自有库目录）先处理好，不依赖 post_test 一定跑过。
    _slapd_dd_heal
    _slapd_db_dir_reset || exit 1
    # pid 文件目录由 pre 先建好并 chown：slapd 的 pid 不再落到 /run/slapd。
    # 首例上 ldap 用户可能还没建（openldap 由 server.sh 装），server.sh 装包后再纠正。
    out=$(P_SSH_CMD --node 2 --cmd "mkdir -p ${SLAPD_PID_DIR}
if getent passwd ldap >/dev/null 2>&1; then chown ldap:ldap ${SLAPD_PID_DIR}; fi
ls -ld ${SLAPD_PID_DIR}" 2>"${SLAPD_PROBE_ERR}")
    rc=$?
    LOG_INFO "pid-dir: $(printf '%s' "$out" | tail -n 1) (rc=$rc)"
    if [ $rc -ne 0 ]; then
        LOG_ERROR "cannot prepare ${SLAPD_PID_DIR} on node2 (rc=$rc): $(tail -n 5 "${SLAPD_PROBE_ERR}" 2>/dev/null | tr '\n' ' ')"
        exit 1
    fi
    # The next step SCPs server.sh to node 2; without openssh-clients the scp
    # binary is absent and every case of the suite stops at "Failed in remote
    # SCP operation: 1". The suite's own DNF_INSTALL runs after this helper.
    DNF_INSTALL "openssh-clients"
    old_hostname=$(hostname)
    cat > server.sh << !
LOG_INFO() { printf '%s  server.sh  [ INFO  ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*"; }
LOG_WARN() { printf '%s  server.sh  [ WARN  ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*"; }
LOG_ERROR() { printf '%s  server.sh  [ ERROR ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*" >&2; }

# slaptest 只做配置校验：-F 指配置目录；2.7 help 里 -u 是 dry-run（不打开数据库、
# 不需要运行中的 slapd），所以 -F 与 -u 一起用。pid/args 文件由 slaptest 无条件
# test_file：父目录不存在就 ENOENT，与 -u 无关，故配置里把 olcPidFile 钉到测试
# 自有目录。
#
# 自证三段，结论只写 marker、不再阻断：
#   pos_rc      真实目录 slaptest -F dir -u 的 rc（原样打印）
#   neg_pos_rc  真实目录副本（不注入任何东西）的 rc（期望 0，证明副本可当基底）
#   neg_rc      副本追加一条自造非法条目后的 rc（期望非 0）
# 判据：pos_rc=0 且 neg_pos_rc=0 且 neg_rc!=0 才算通过。neg_rc=0 现在的含义是
# "slaptest 连未知 objectClass 都收" → 校验恒真，必须记 marker 判红（真结论）。
# 这条自证证明的是「slaptest 会拒绝非法条目」，不是「会拒绝缺 olcDbDirectory 的
# DB 段」；后者要验另开独立用例，不压在自检里。
# 真实配置此刻还没有 {1}mdb/olcDbDirectory（{1}mdb 在 slapd 起来之后才 ldapmodify
# 补），所以负向证据不能从真实配置派生（删掉真实目录里没有的东西只会回到原配置，
# neg_rc 恒等于 pos_rc），只能自造一条比原配置更坏的条目。
selftest_verdict() {
    if [ -z "\$4" ]; then
        rm -f /tmp/sssd_selftest_failed
        LOG_INFO "self-test PASSED: pos_rc=\$1 neg_pos_rc=\$2 neg_rc=\$3"
        return 0
    fi
    if ! printf '%s' "pos_rc=\$1 neg_pos_rc=\$2 neg_rc=\$3 reason=\$4" > /tmp/sssd_selftest_failed; then
        LOG_ERROR "cannot write /tmp/sssd_selftest_failed (reason=\$4)"
    fi
    LOG_ERROR "self-test FAILED (marker written): \$4"
    return 0
}

check_slapd_config() {
    dir=\$1
    pos_rc=NA
    neg_pos_rc=NA
    neg_rc=NA
    neg=/tmp/slapd.d.selftest
    help=\$(slaptest --help 2>&1 || slaptest -h 2>&1)
    LOG_INFO "slaptest help: \$(printf '%s' "\$help" | grep -E -- '-[Fu]|usage:' | head -n 3 | tr '\n' ' ')"
    # 先看 help 认选项，再决定用法：-F（配置目录）+ -u（dry-run，配置-only）。
    if ! printf '%s' "\$help" | grep -q -- '-F'; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "build-failed:slaptest-help-has-no-F"
        return 0
    fi
    if ! printf '%s' "\$help" | grep -q -- '-u'; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "build-failed:slaptest-help-has-no-u"
        return 0
    fi
    out=\$(slaptest -F "\$dir" -u 2>&1)
    pos_rc=\$?
    LOG_INFO "pos_rc=\$pos_rc: slaptest -F \$dir -u: \$(printf '%s' "\$out" | tr '\n' ' ')"
    # 基底：真实目录的副本，不注入任何东西；不可 cp 就只留证据，负向记 NA，仍不阻断。
    rm -rf "\$neg"
    out=\$(cp -a "\$dir" "\$neg" 2>&1)
    if [ \$? -ne 0 ]; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "build-failed:\$(printf '%s' "\$out" | head -n 1)"
        return 0
    fi
    out=\$(slaptest -F "\$neg" -u 2>&1)
    neg_pos_rc=\$?
    LOG_INFO "neg_pos_rc=\$neg_pos_rc: slaptest -F \$neg -u on the plain copy: \$(printf '%s' "\$out" | tr '\n' ' ')"
    # 负向证据自造：追加一条语法合法、内容非法的条目（未知 objectClass），
    # 让 slaptest 必须拒它；这样判据不依赖真实配置里有没有 DB 段。
    if [ -d "\$neg/cn=config" ]; then
        broken=\$neg/cn=config/cn=selftest-broken.ldif
    else
        broken=\$neg/cn=selftest-broken.ldif
    fi
    if ! printf 'dn: cn=slaptest-broken,cn=config\\nobjectClass: olcNoSuchClass\\ncn: slaptest-broken\\n' > "\$broken"; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "build-failed:cannot-write-\$broken"
        rm -rf "\$neg"
        return 0
    fi
    # 注入必须可回读：否则"注入没写进去、slaptest 因别的原因 rc!=0"会被误读成"负向被拒"。
    n_inj=\$(grep -c 'cn=slaptest-broken' "\$broken" 2>/dev/null)
    LOG_INFO "self-test: injected dn=cn=slaptest-broken,cn=config objectClass=olcNoSuchClass grep_count=\$n_inj"
    if [ "\$n_inj" -lt 1 ]; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "build-failed:inject-not-visible"
        rm -rf "\$neg"
        return 0
    fi
    out=\$(slaptest -F "\$neg" -u 2>&1)
    neg_rc=\$?
    if [ "\$neg_rc" -eq 0 ]; then
        LOG_ERROR "self-test: slaptest accepted an unknown objectClass (rc=0); the check is vacuous"
    else
        LOG_INFO "self-test: slaptest rejected the injected entry rc=\$neg_rc: \$(printf '%s' "\$out" | head -n 2 | tr '\n' ' ')"
    fi
    rm -rf "\$neg"
    if [ "\$pos_rc" -ne 0 ]; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "pos-rc:\$pos_rc"
    elif [ "\$neg_pos_rc" -ne 0 ]; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "neg-pos-rc:\$neg_pos_rc"
    elif [ "\$neg_rc" -eq 0 ]; then
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" "neg-rc-zero"
    else
        selftest_verdict "\$pos_rc" "\$neg_pos_rc" "\$neg_rc" ""
    fi
    return 0
}

# 显式等 :389 监听；30s 不到即判红，并打 journalctl -u slapd 末 20 行。
wait_ldap_389() {
    i=0
    while [ \$i -lt 30 ]; do
        if ss -lntp 2>/dev/null | grep -q ':389 '; then
            LOG_INFO "ldap://:389 is listening after \${i}s"
            return 0
        fi
        i=\$((i + 1))
        sleep 1
    done
    LOG_ERROR "ldap://:389 is not listening after 30s"
    LOG_ERROR "ss -lntp: \$(ss -lntp 2>&1 | head -n 10)"
    LOG_ERROR "\$(journalctl -u slapd -n 20 --no-pager 2>&1)"
    return 1
}

# 停 firewalld 之前先记原状态；post 只按这份记录恢复，不假设它本来开着。
fw_state=absent
if systemctl cat firewalld.service >/dev/null 2>&1; then
    if systemctl is-active --quiet firewalld; then
        fw_active=active
    else
        fw_active=inactive
    fi
    fw_enabled=\$(systemctl is-enabled firewalld 2>/dev/null || echo unknown)
    fw_state="\$fw_active \$fw_enabled"
fi
printf '%s\n' "\$fw_state" > ${SLAPD_FW_MARK}
if [ "\$(cat ${SLAPD_FW_MARK} 2>/dev/null)" != "\$fw_state" ]; then
    LOG_ERROR "cannot read back firewalld state marker ${SLAPD_FW_MARK}"
    exit 1
fi
LOG_INFO "firewalld pre-state: \$(cat ${SLAPD_FW_MARK})"
systemctl stop firewalld >/dev/null 2>&1 ||
    LOG_WARN "stop firewalld failed (is-active: \$(systemctl is-active firewalld 2>&1))"
systemctl disable firewalld >/dev/null 2>&1 || LOG_WARN "disable firewalld failed"
dnf install -y openldap openldap-client openssl expect
if ! install -d -m 0755 -o ldap -g ldap ${SLAPD_PID_DIR}; then
    LOG_ERROR "cannot create/chown ${SLAPD_PID_DIR}"
    exit 1
fi
LOG_INFO "evidence: \$(ls -ld /run/slapd 2>&1 | tr '\n' ' ')"
hostnamectl set-hostname ldap.huawei.com
cp /etc/hosts /etc/hosts_bak
echo "${NODE2_IPV4} ldap.huawei.com" >> /etc/hosts
# openldap.spec does not ship /etc/openldap/certs, create it before use.
mkdir -p /etc/openldap/certs
cd /etc/openldap/certs/
openssl genrsa -out rootCA.key 4096

expect <<EOF
spawn openssl req -x509 -new -nodes -key rootCA.key -sha256 -days 1024 -out rootCA.pem
expect "Country Name*" {send "\n"}
expect "State or Province Name*" {send "\n"}
expect "Locality Name*" {send "\n"}
expect "Organization Name*" {send "\n"}
expect "Organizational Unit Name*" {send "\n"}
expect "Common Name*" {send "CACenter\n"}
expect "Email Address*" {send "\n"}
expect "" {send "quit\n"}
expect eof
EOF

openssl genrsa -out ldapserver.key 4096

expect <<EOF
spawn openssl req -new -key ldapserver.key -out ldapserver.csr
expect "Country Name*" {send "\n"}
expect "State or Province Name*" {send "\n"}
expect "Locality Name*" {send "\n"}
expect "Organization Name*" {send "\n"}
expect "Organizational Unit Name*" {send "\n"}
expect "Common Name*" {send "ldap.huawei.com\n"}
expect "Email Address*" {send "\n"}
expect "*password*" {send "\n"}
expect "*company name*" {send "\n"}
expect "" {send "quit\n"}
expect eof
EOF

openssl x509 -req -in ldapserver.csr -CA rootCA.pem -CAkey rootCA.key -CAcreateserial -out ldapserver.csr -days 1460 -sha256
chown -R ldap:ldap /etc/openldap/certs

# 模板路径运行时发现：2.7 在 /usr/share/openldap/slapd-initial.ldif，2.6 是
# /usr/share/doc/openldap/slapd.ldif.default（2.7 不再交付后者）。
tpl=\$(rpm -ql openldap 2>/dev/null | grep -iE 'slapd.*\.ldif\$' | grep -v '\.default\$' | head -1)
[ -z "\$tpl" ] && tpl=/usr/share/openldap/slapd-initial.ldif
if [ ! -r "\$tpl" ]; then
    LOG_ERROR "no slapd template found (tpl=\$tpl)"
    LOG_ERROR "\$(rpm -q openldap 2>&1)"
    LOG_ERROR "\$(rpm -ql openldap 2>&1)"
    exit 1
fi
# pid 文件必须在生成配置时就钉到测试自有目录（模板默认 /run/slapd/slapd.pid）；
# 2.7 的模板有 olcPidFile，2.6 的默认模板没有，缺就补到 cn=config 条目后。
tplsrc=\$tpl
tpl=/tmp/slapd-initial-sssdtest.ldif
sed -e 's|^olcPidFile:.*|olcPidFile: ${SLAPD_PID_DIR}/slapd.pid|' \
    -e 's|^olcArgsFile:.*|olcArgsFile: ${SLAPD_PID_DIR}/slapd.args|' "\$tplsrc" > "\$tpl"
if ! grep -q '^olcPidFile:' "\$tpl"; then
    sed -i '/^dn: cn=config\$/a olcPidFile: ${SLAPD_PID_DIR}/slapd.pid' "\$tpl"
fi
if [ ! -s "\$tpl" ] || ! grep -q "^olcPidFile: ${SLAPD_PID_DIR}/slapd.pid" "\$tpl"; then
    LOG_ERROR "cannot set olcPidFile in the slapd template (tplsrc=\$tplsrc)"
    LOG_ERROR "template head: \$(head -n 5 "\$tplsrc" 2>&1)"
    exit 1
fi
LOG_INFO "template: \$tplsrc -> \$tpl with olcPidFile=${SLAPD_PID_DIR}/slapd.pid"

# 口令只算一次哈希，明文不落 node2 的任何文件。
pwhash=\$(slappasswd -s "${NODE2_PASSWORD}" 2>&1)
if [ -z "\$pwhash" ] || [ "\${pwhash#\{*}" = "\$pwhash" ]; then
    LOG_ERROR "slappasswd did not produce a hash"
    exit 1
fi

# 先停 slapd（停不下来只 WARN），再把配置目录备份到标记里记下的路径。
systemctl stop slapd >/dev/null 2>&1 ||
    LOG_WARN "systemctl stop slapd failed: \$(systemctl is-active slapd 2>&1)"
if [ -d /etc/openldap/slapd.d ] && [ -n "\$(ls -A /etc/openldap/slapd.d 2>/dev/null)" ]; then
    bak=/etc/openldap/slapd.d.bak.\$(date +%s)
    if ! mv /etc/openldap/slapd.d "\$bak"; then
        LOG_ERROR "backup /etc/openldap/slapd.d -> \$bak failed; nothing removed"
        exit 1
    fi
    if ! printf '%s\n' "\$bak" > ${SLAPD_DD_MARK} || ! grep -qx "\$bak" ${SLAPD_DD_MARK}; then
        LOG_ERROR "cannot write restore marker ${SLAPD_DD_MARK}; rolling \$bak back"
        mv "\$bak" /etc/openldap/slapd.d
        exit 1
    fi
    LOG_INFO "backed up /etc/openldap/slapd.d -> \$bak (marker ${SLAPD_DD_MARK})"
else
    if ! printf 'none\n' > ${SLAPD_DD_MARK} || [ "\$(cat ${SLAPD_DD_MARK})" != "none" ]; then
        LOG_ERROR "cannot write restore marker ${SLAPD_DD_MARK} (none); nothing removed"
        exit 1
    fi
    LOG_INFO "no previous /etc/openldap/slapd.d; marker=none"
fi

rm -rf /etc/openldap/slapd.d
mkdir -m 0700 -p /etc/openldap/slapd.d
if [ ! -d /etc/openldap/slapd.d ]; then
    LOG_ERROR "cannot create /etc/openldap/slapd.d"
    exit 1
fi
if ! out=\$(slapadd -F /etc/openldap/slapd.d -n 0 -l "\$tpl" 2>&1); then
    LOG_ERROR "slapadd failed (tpl=\$tpl): \$out"
    LOG_ERROR "template head: \$(head -n 5 "\$tpl" 2>&1)"
    exit 1
fi
if [ -z "\$(ls -A /etc/openldap/slapd.d 2>/dev/null)" ]; then
    LOG_ERROR "slapadd left /etc/openldap/slapd.d empty (tpl=\$tpl)"
    exit 1
fi
# 证据（不参与判定）：pid 目录与生成后的 PidFile 实际值。
LOG_INFO "evidence: \$(ls -ld /run/slapd ${SLAPD_PID_DIR} 2>&1 | tr '\n' ' ')"
LOG_INFO "evidence: \$(grep -r -E 'PidFile|ArgsFile' /etc/openldap/slapd.d 2>&1 | head -n 5 | tr '\n' ' ')"
# 自检失败不阻断：结论已写进 /tmp/sssd_selftest_failed（node2），由 node1 的
# run_test 只判一次；这里不再 exit，避免自检本身把 slapd 拦在门外。
check_slapd_config /etc/openldap/slapd.d
if ! chown -R ldap:ldap /etc/openldap/slapd.d; then
    LOG_ERROR "chown -R ldap:ldap /etc/openldap/slapd.d failed"
    exit 1
fi
out=\$(find /etc/openldap/slapd.d \\( ! -user ldap -o ! -group ldap \\) -print 2>&1 | head -n 3)
if [ -n "\$out" ]; then
    LOG_ERROR "slapd.d owner is still not ldap:ldap: \$out"
    exit 1
fi

# 数据库目录是套内自有常量，不复用机器默认的 /var/lib/ldap。
if ! getent passwd ldap >/dev/null 2>&1; then
    LOG_ERROR "no ldap user in passwd"
    exit 1
fi
if ! mkdir -p ${SLAPD_DB_DIR} || ! chown ldap:ldap ${SLAPD_DB_DIR} || ! chmod 0700 ${SLAPD_DB_DIR}; then
    LOG_ERROR "cannot prepare ${SLAPD_DB_DIR}"
    exit 1
fi
out=\$(stat -c '%U:%G %a' ${SLAPD_DB_DIR} 2>&1)
if [ "\$out" != "ldap:ldap 700" ]; then
    LOG_ERROR "${SLAPD_DB_DIR} owner/mode is '\$out', expected 'ldap:ldap 700'"
    exit 1
fi

modlog=/tmp/slapd_modify.log
if ! out=\$(systemctl start slapd 2>&1); then
    LOG_ERROR "systemctl start slapd failed: \$out"
    exit 1
fi
if ! systemctl is-active slapd >/dev/null 2>&1; then
    LOG_ERROR "slapd is not active after start: \$(systemctl status slapd 2>&1 | head -n 15)"
    exit 1
fi

# 监听地址：本镜像 slapd 的 cn=config 里没有 listen 属性——267 实测 olcListenURI 与
# olcListenURL 都回 "attribute type undefined"，而 unit 的 ExecStart 固定为 -h ldapi:///。
# 因此不再猜属性名，改用 systemd drop-in 覆盖 ExecStart 直接加 ldap:///。
slapd_banner=\$(slapd -VV 2>&1 | head -n 1)
slapd_ver=\$(printf '%s' "\$slapd_banner" | sed -n 's/.*slapd \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p')
if [ -z "\$slapd_ver" ]; then
    slapd_ver=\$(rpm -q --qf '%{VERSION}' openldap 2>/dev/null | cut -d. -f1-2)
fi
SLAPD_UNIT_DIR=/etc/systemd/system/slapd.service.d
SLAPD_DROPIN=\$SLAPD_UNIT_DIR/10-mugen-listen.conf
slapd_exec=\$(systemctl cat slapd 2>/dev/null | sed -n 's/^ExecStart=//p' | grep -v '^\$' | head -n 1)
slapd_bin=\$(printf '%s' "\$slapd_exec" | awk '{print \$1}')
if [ -z "\$slapd_bin" ] || [ ! -x "\$slapd_bin" ]; then
    slapd_bin=/usr/libexec/slapd
fi
mkdir -p "\$SLAPD_UNIT_DIR"
cat >"\$SLAPD_DROPIN" <<DROPIN
[Service]
ExecStart=
ExecStart=\$slapd_bin -d 0 -F /etc/openldap/slapd.d -h ldapi:/// ldap:///
DROPIN
systemctl daemon-reload >/dev/null 2>&1
if ! out=\$(systemctl restart slapd 2>&1); then
    LOG_ERROR "restart slapd with listen drop-in failed: \$out dropin=\$(cat "\$SLAPD_DROPIN") status=\$(systemctl status slapd 2>&1 | head -n 15)"
    exit 1
fi
listen_n=\$(ss -ltn 2>/dev/null | grep -c ':389 ')
LOG_INFO "slapd: \${slapd_banner:-unknown} version=\${slapd_ver:-unknown} bin=\$slapd_bin tcp389_listeners=\$listen_n"
if [ "\$listen_n" -lt 1 ]; then
    LOG_ERROR "slapd not listening on 389 after drop-in (listeners=\$listen_n bin=\$slapd_bin dropin=\$(cat "\$SLAPD_DROPIN") status=\$(systemctl status slapd 2>&1 | head -n 15))"
    exit 1
fi
if ! ldapmodify -Y EXTERNAL -H ldapi:/// >>"\$modlog" 2>&1 <<EOF
dn: cn=config
changetype: modify
replace: olcTLSCACertificateFile
olcTLSCACertificateFile: /etc/openldap/certs/rootCA.pem
-
replace: olcTLSCertificateFile
olcTLSCertificateFile: /etc/openldap/certs/ldapserver.csr
-
replace: olcTLSCertificateKeyFile
olcTLSCertificateKeyFile: /etc/openldap/certs/ldapserver.key
EOF
then
    LOG_ERROR "ldapmodify cn=config (TLS) failed: slapd=\${slapd_banner:-unknown} version=\${slapd_ver:-unknown} error=\$(cat "\$modlog")"
    exit 1
fi
out=\$(ldapsearch -Y EXTERNAL -H ldapi:/// -b cn=config -s base '(objectClass=*)' olcTLSCertificateFile 2>&1)
if ! printf '%s\n' "\$out" | grep -q 'olcTLSCertificateFile: /etc/openldap/certs/ldapserver.csr'; then
    LOG_ERROR "olcTLSCertificateFile not stored; cn=config is now: \$out"
    exit 1
fi

# 数据数据库：模板里没有，按 2.6 那份补（{1}mdb + olcSuffix + olcRootDN）。
if ldapsearch -Y EXTERNAL -H ldapi:/// -b 'olcDatabase={1}mdb,cn=config' -s base '(objectClass=*)' dn 2>/dev/null | grep -q '^dn:'; then
    LOG_WARN "olcDatabase={1}mdb,cn=config already present; deleting before re-add"
    if ! ldapdelete -Y EXTERNAL -H ldapi:/// 'olcDatabase={1}mdb,cn=config' >>"\$modlog" 2>&1; then
        LOG_ERROR "ldapdelete olcDatabase={1}mdb failed: \$(cat "\$modlog")"
        exit 1
    fi
fi
if ! ldapmodify -Y EXTERNAL -H ldapi:/// >>"\$modlog" 2>&1 <<EOF
dn: olcDatabase={1}mdb,cn=config
changetype: add
objectClass: olcDatabaseConfig
objectClass: olcMdbConfig
olcDatabase: {1}mdb
olcSuffix: dc=my-domain,dc=com
olcRootDN: cn=Manager,dc=my-domain,dc=com
olcRootPW: \$pwhash
olcDbDirectory: ${SLAPD_DB_DIR}
olcAccess: to * by dn.exact="gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth" manage by * none
EOF
then
    LOG_ERROR "ldapmodify add olcDatabase={1}mdb failed: \$(cat "\$modlog")"
    exit 1
fi
out=\$(ldapsearch -Y EXTERNAL -H ldapi:/// -b 'olcDatabase={1}mdb,cn=config' -s base '(objectClass=*)' 2>&1)
if ! printf '%s\n' "\$out" | grep -q 'olcSuffix: dc=my-domain,dc=com'; then
    LOG_ERROR "olcSuffix missing after add; {1}mdb now: \$out"
    exit 1
fi
if ! printf '%s\n' "\$out" | grep -q 'olcRootDN: cn=Manager,dc=my-domain,dc=com'; then
    LOG_ERROR "olcRootDN missing after add; {1}mdb now: \$out"
    exit 1
fi
if ! printf '%s\n' "\$out" | grep -q "olcDbDirectory: ${SLAPD_DB_DIR}"; then
    LOG_ERROR "olcDbDirectory is not ${SLAPD_DB_DIR}; {1}mdb now: \$out"
    exit 1
fi

# 监听属性要重启才生效，重启后同时验 ldap:// 与 olcRootPW（ldapwhoami 走 ldap://）。
if ! out=\$(systemctl restart slapd 2>&1); then
    LOG_ERROR "systemctl restart slapd failed: \$out"
    LOG_ERROR "\$(journalctl -u slapd -n 20 --no-pager 2>&1)"
    exit 1
fi
if ! wait_ldap_389; then
    exit 1
fi
out=\$(ldapsearch -H ldap://127.0.0.1:389 -x -s base -b '' 2>&1)
rc=\$?
if [ \$rc -ne 0 ]; then
    LOG_ERROR "ldap://127.0.0.1:389 not reachable (rc=\$rc): \$out"
    LOG_ERROR "listeners: \$(ss -ltn 2>&1 | head -n 5)"
    LOG_ERROR "\$(systemctl status slapd 2>&1 | head -n 15)"
    exit 1
fi
out=\$(ldapwhoami -H ldap://127.0.0.1:389 -x -D cn=Manager,dc=my-domain,dc=com -w "${NODE2_PASSWORD}" 2>&1)
rc=\$?
if [ \$rc -ne 0 ]; then
    LOG_ERROR "ldapwhoami over ldap:// as cn=Manager failed (rc=\$rc): \$out"
    exit 1
fi

# 模板里没有 nis/inetorgperson schema：加载成功与否只影响日志，不判红；
# 但“说加载成功”的每一条都必须能在 cn=schema,cn=config 里查到，否则判红。
loaded_schemas=0
failed_schemas=0
skipped_schemas=0
loaded_list=""
schema_summary=""
for s in cosine nis inetorgperson; do
    sf=/etc/openldap/schema/\$s.ldif
    if [ ! -r "\$sf" ]; then
        alt=\$(ls /etc/openldap/schema/\$s.schema 2>/dev/null | head -n 1)
        if [ -n "\$alt" ]; then
            LOG_WARN "schema \$s: skipped, \$sf not present (found \$alt; no conversion, no .schema load attempted)"
        else
            LOG_WARN "schema \$s: skipped, \$sf not present and no \$s.schema either"
        fi
        skipped_schemas=\$((skipped_schemas + 1))
        schema_summary="\$schema_summary \$s:skipped"
        continue
    fi
    if ldapadd -Y EXTERNAL -H ldapi:/// -f "\$sf" >>"\$modlog" 2>&1; then
        LOG_INFO "schema \$s: loaded from \$sf"
        loaded_schemas=\$((loaded_schemas + 1))
        loaded_list="\$loaded_list \$s"
        schema_summary="\$schema_summary \$s:loaded"
    else
        LOG_WARN "schema \$s: failed, ldapadd \$sf rc=\$? said: \$(tail -n 3 "\$modlog")"
        failed_schemas=\$((failed_schemas + 1))
        schema_summary="\$schema_summary \$s:failed"
    fi
done
for s in \$loaded_list; do
    if ! ldapsearch -Y EXTERNAL -H ldapi:/// -b 'cn=schema,cn=config' -s one "(cn=*\$s*)" dn 2>/dev/null | grep -qiE "^dn: cn=(\{[0-9]+\})?\$s,cn=schema,cn=config\$"; then
        LOG_ERROR "schema \$s: reported loaded but cn=schema,cn=config has no cn=\$s entry"
        ldapsearch -Y EXTERNAL -H ldapi:/// -b 'cn=schema,cn=config' -s one '(objectClass=*)' cn 2>&1
        exit 1
    fi
done
LOG_INFO "schema load: loaded=\$loaded_schemas failed=\$failed_schemas skipped=\$skipped_schemas:\$schema_summary"

echo "dn: dc=my-domain,dc=com
dc: my-domain
objectClass: top
objectClass: domain

dn: cn=Manager,dc=my-domain,dc=com
objectClass: organizationalRole
cn: Manager


dn: ou=People,dc=my-domain,dc=com
ou: People
objectClass: top
objectClass: organizationalUnit


dn: ou=Group,dc=my-domain,dc=com
ou: Group
objectClass: top
objectClass: organizationalUnit
" > /etc/openldap/base.ldif

echo "dn: cn=group1,ou=Group,dc=my-domain,dc=com
objectClass: posixGroup
objectClass: top
cn: group1
gidNumber: 1001


dn: cn=group2,ou=Group,dc=my-domain,dc=com
objectClass: posixGroup
objectClass: top
cn: group2
gidNumber: 1002
" > /etc/openldap/group.ldif

echo "dn: uid=user1,ou=People,dc=my-domain,dc=com
uid: user1
cn: user1
objectClass: account
objectClass: posixAccount
objectClass: top
objectClass: shadowAccount
userPassword: {crypt}*
shadowMax: 99999
shadowWarning: 7
loginShell: /bin/bash
uidNumber: 1001
gidNumber: 1001
homeDirectory: /home/user1

dn: uid=user2,ou=People,dc=my-domain,dc=com
uid: user2
cn: user2
objectClass: account
objectClass: posixAccount
objectClass: top
objectClass: shadowAccount
userPassword: {crypt}*
shadowMax: 99999
shadowWarning: 7
loginShell: /bin/bash
uidNumber: 1002
gidNumber: 1002
homeDirectory: /home/user2
" > /etc/openldap/user.ldif

if ! ldapadd -D "cn=Manager,dc=my-domain,dc=com" -x -f /etc/openldap/base.ldif -H ldapi:/// -w "${NODE2_PASSWORD}" >>"\$modlog" 2>&1; then
    LOG_ERROR "ldapadd base.ldif failed: \$(tail -n 5 "\$modlog")"
    exit 1
fi
if ! ldapadd -D "cn=Manager,dc=my-domain,dc=com" -x -f /etc/openldap/group.ldif -H ldapi:/// -w "${NODE2_PASSWORD}" >>"\$modlog" 2>&1; then
    LOG_ERROR "ldapadd group.ldif failed: \$(tail -n 5 "\$modlog")"
    exit 1
fi
if ! ldapadd -D "cn=Manager,dc=my-domain,dc=com" -x -f /etc/openldap/user.ldif -H ldapi:/// -w "${NODE2_PASSWORD}" >>"\$modlog" 2>&1; then
    LOG_ERROR "ldapadd user.ldif failed: \$(tail -n 5 "\$modlog")"
    exit 1
fi

if ! ldappasswd -x -D 'cn=Manager,dc=my-domain,dc=com' -w "${NODE2_PASSWORD}" -H ldapi:/// "uid=user1,ou=People,dc=my-domain,dc=com" -s "${NODE2_PASSWORD}" >>"\$modlog" 2>&1; then
    LOG_ERROR "ldappasswd user1 failed: \$(tail -n 5 "\$modlog")"
    exit 1
fi
if ! ldappasswd -x -D 'cn=Manager,dc=my-domain,dc=com' -w "${NODE2_PASSWORD}" -H ldapi:/// "uid=user2,ou=People,dc=my-domain,dc=com" -s "${NODE2_PASSWORD}" >>"\$modlog" 2>&1; then
    LOG_ERROR "ldappasswd user2 failed: \$(tail -n 5 "\$modlog")"
    exit 1
fi

systemctl restart slapd >/dev/null 2>&1

#search
out=\$(ldapsearch -H ldapi:/// -b "dc=my-domain,dc=com" -D "cn=Manager,dc=my-domain,dc=com" -w "${NODE2_PASSWORD}" 2>&1)
rc=\$?
if [ \$rc -ne 0 ] || ! printf '%s\n' "\$out" | grep -q '^dn: dc=my-domain,dc=com'; then
    LOG_ERROR "ldapsearch -b dc=my-domain,dc=com failed (rc=\$rc): \$(printf '%s\n' "\$out" | head -n 10)"
    exit 1
fi
!
    # 节点 2 以非 root 用户登录（SSH_SCP 不做提权），上传到该用户家目录；
    # P_SSH_CMD 会自动用 sudo 执行，无需写入 /root。
    SSH_SCP server.sh "${NODE2_USER}"@"${NODE2_IPV4}":/home/"${NODE2_USER}"/server.sh "${NODE2_PASSWORD}"
    P_SSH_CMD --node 2 --cmd "sh /home/${NODE2_USER}/server.sh"
    server_rc=$?
    rm -rf server.sh
    if [ $server_rc -ne 0 ]; then
        LOG_ERROR "server.sh failed on node2 (rc=$server_rc), see the [ ERROR ] lines above"
        return 1
    fi
}

# post_test：按标记还原 node2 的 /etc/openldap/slapd.d，并验还原后的相对路径清单。
# 标记缺失 / ssh 不通 / 清单不一致都必须留痕，不许静默 return 0。
function _slapd_dd_restore() {
    local probe rc bak before after out
    _slapd_marker_probe
    rc=$?
    probe=$_slapd_last_probe
    if [ $rc -ne 0 ]; then
        LOG_WARN "post_restore=unreachable (rc=$rc): $(printf '%s\n' "$probe" | head -n 1)"
        return 1
    fi
    case "$probe" in
        absent)
            LOG_WARN "post_restore=unreachable marker ${SLAPD_DD_MARK} is missing on node2"
            return 1
            ;;
        marker:none)
            P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d; rm -f ${SLAPD_DD_MARK} ${SLAPD_STALE_MARK}" >/dev/null 2>&1
            if [ $? -ne 0 ]; then
                LOG_WARN "post_restore=unreachable (marker=none, restore command failed)"
                return 1
            fi
            out=$(P_SSH_CMD --node 2 --cmd "if [ -e /etc/openldap/slapd.d ] && [ -n \"\$(ls -A /etc/openldap/slapd.d 2>/dev/null)\" ]; then echo present; ls -la /etc/openldap/slapd.d 2>&1; else echo absent; fi" 2>"${SLAPD_PROBE_ERR}")
            if [ $? -ne 0 ] || [ "$(printf '%s' "$out" | head -n 1)" != "absent" ]; then
                LOG_ERROR "post_restore=mismatch marker=none but /etc/openldap/slapd.d is still there: $out"
                return 1
            fi
            LOG_INFO "post_restore=ok marker=none"
            return 0
            ;;
        marker:*)
            bak=${probe#marker:}
            ;;
        *)
            LOG_WARN "post_restore=bad-marker: $(printf '%s\n' "$probe" | head -n 1) (nothing removed)"
            P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            return 1
            ;;
    esac
    case "$bak" in
        /*[!A-Za-z0-9._+/-]*|*/|/)
            LOG_WARN "post_restore=bad-marker: '$bak' (nothing removed)"
            P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            return 1
            ;;
    esac
    before=$(P_SSH_CMD --node 2 --cmd "if [ -d '$bak' ]; then find '$bak' -type f -printf '%P\n' | sort; else echo 'missing $bak'; fi" 2>"${SLAPD_PROBE_ERR}")
    if [ $? -ne 0 ] || [ "$(printf '%s' "$before" | head -n 1)" = "missing $bak" ]; then
        LOG_WARN "post_restore=bad-marker: '$bak' is not a directory on node2 (nothing removed)"
        P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
        return 1
    fi
    P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d && mv '$bak' /etc/openldap/slapd.d && rm -f ${SLAPD_DD_MARK} ${SLAPD_STALE_MARK}" >/dev/null 2>&1
    if [ $? -ne 0 ]; then
        LOG_WARN "post_restore=unreachable (restore '$bak' failed)"
        return 1
    fi
    after=$(P_SSH_CMD --node 2 --cmd "if [ -d /etc/openldap/slapd.d ]; then find /etc/openldap/slapd.d -type f -printf '%P\n' | sort; else echo 'missing /etc/openldap/slapd.d'; fi" 2>"${SLAPD_PROBE_ERR}")
    if [ "$before" != "$after" ]; then
        LOG_ERROR "post_restore=mismatch '$bak' -> /etc/openldap/slapd.d"
        LOG_ERROR "$(diff -u <(printf '%s\n' "$before") <(printf '%s\n' "$after") 2>&1)"
        return 1
    fi
    LOG_INFO "post_restore=ok '$bak' -> /etc/openldap/slapd.d ($(printf '%s\n' "$before" | wc -l) files)"
    return 0
}

# firewalld 按 pre 记录的状态恢复：absent 不动，inactive 保持停止，active 才 start；
# enable/disable 也按记录走。恢复段失败只留痕，不判红、不掩盖 pre/run 的真因。
function _slapd_fw_restore() {
    local out rc
    out=$(P_SSH_CMD --node 2 --cmd "state=\$(cat ${SLAPD_FW_MARK} 2>/dev/null)
rm -f ${SLAPD_FW_MARK}
if [ -z \"\$state\" ]; then
    echo 'missing-state: server.sh did not record it, nothing changed'
    exit 0
fi
set -- \$state
if [ \"\$1\" = absent ]; then
    echo 'state=absent: firewalld was not installed, nothing to restore'
    exit 0
fi
if [ \"\$1\" = active ]; then
    if systemctl start firewalld; then echo 'started firewalld'; else echo \"start firewalld failed rc=\$?\"; fi
else
    systemctl stop firewalld >/dev/null 2>&1 || true
    echo 'kept firewalld stopped (pre-state inactive)'
fi
case \"\$2\" in
    enabled) systemctl enable firewalld >/dev/null 2>&1 || echo 'enable firewalld failed' ;;
    disabled|masked|static|indirect|unknown|'') ;;
    *) systemctl disable firewalld >/dev/null 2>&1 || true ;;
esac
echo \"restored firewalld: \$state\"
exit 0" 2>&1)
    rc=$?
    LOG_INFO "post_restore firewalld: $(printf '%s' "$out" | tr '\n' '; ') (rc=$rc)"
    return 0
}

function openldap_server_post() {
    local out rc
    # 自检结论随本例结束清掉：marker 不许残留到下一例的 run_test。
    _sssd_selftest_marker_clear
    # 先停 slapd：还原配置目录、删库目录都要在它不再持有文件之后。
    out=$(P_SSH_CMD --node 2 --cmd "systemctl stop slapd 2>&1 || echo 'warn: systemctl stop slapd failed'" 2>"${SLAPD_PROBE_ERR}")
    [ -n "$out" ] && LOG_WARN "post stop slapd: $(printf '%s' "$out" | head -n 3)"
    _slapd_dd_restore
    # 删测试自有库目录：stop 之后 sleep 2，删不掉就把 lsof/ls 原文打进日志并判失败。
    out=$(P_SSH_CMD --node 2 --cmd "sleep 2
rm -rf ${SLAPD_DB_DIR}
if [ -e ${SLAPD_DB_DIR} ]; then
    echo 'busy: ${SLAPD_DB_DIR} still exists after rm'
    lsof ${SLAPD_DB_DIR} 2>&1 | head -n 5
    ls -la ${SLAPD_DB_DIR} 2>&1
    exit 1
fi
exit 0" 2>&1)
    rc=$?
    if [ $rc -ne 0 ]; then
        LOG_ERROR "cannot remove ${SLAPD_DB_DIR} on node2 (rc=$rc): $(printf '%s\n' "$out" | head -n 10)"
    fi
    # 恢复段：先按原状态恢复被动过的系统设置，最后才卸包；任何一步失败只留痕，
    # 不判红，也不让恢复报错盖住 pre/run 的真因。
    _slapd_fw_restore
    out=$(P_SSH_CMD --node 2 --cmd "hostnamectl set-hostname '${old_hostname}' 2>&1 || echo 'restore hostname failed'
if [ -f /etc/hosts_bak ]; then
    mv -f /etc/hosts_bak /etc/hosts || echo 'restore /etc/hosts failed'
else
    echo '/etc/hosts_bak missing; /etc/hosts left as is'
fi
rm -rf /home/${NODE2_USER}/server.sh" 2>&1)
    rc=$?
    [ -n "$out" ] && LOG_INFO "post_restore host: $(printf '%s' "$out" | tr '\n' '; ') (rc=$rc)"
    out=$(P_SSH_CMD --node 2 --cmd "dnf remove -y openldap openldap-client openssl expect" 2>&1)
    rc=$?
    if [ $rc -ne 0 ]; then
        LOG_WARN "dnf remove on node2 returned rc=$rc (packages may remain): $(printf '%s' "$out" | tail -n 5 | tr '\n' '; ')"
    else
        LOG_INFO "post_restore dnf remove done"
    fi
    return 0
}

function openldap_client_pre() {
    DNF_INSTALL "openldap-client sssd"
    old_hostname=$(hostname)
    hostnamectl set-hostname openldap.client
    cp /etc/hosts /etc/hosts_bak
    echo "${NODE2_IPV4} ldap.huawei.com" >> /etc/hosts
    echo "BASE dc=my-domain,dc=com
URI ldap://ldap.huawei.com
TLS_CACERT never
" >> /etc/openldap/ldap.conf
    ldapsearch -H ldap://ldap.huawei.com -b "dc=my-domain,dc=com" -D "cn=Manager,dc=my-domain,dc=com" -w "${NODE1_PASSWORD}"

    echo "auth        sufficient    pam_sss.so use_first_pass
account     [default=bad success=ok user_unknown=ignore] pam_sss.so
password    sufficient    pam_sss.so use_authtok
session     optional      pam_sss.so
session optional pam_mkhomedir.so umask=0077
" >> /etc/pam.d/password-auth
    if [ -f /etc/sssd/sssd.conf ]; then
        cp -f /etc/sssd/sssd.conf /etc/sssd/sssd.conf_bak
    else
        rm -f /etc/sssd/sssd.conf_bak
    fi
    echo "[sssd]
services = nss, pam
domains = LDAP
debug_level = 6

[domain/LDAP]
id_provider = ldap
auth_provider = ldap
chpass_provider = ldap
autofs_provider = ldap
ldap_schema = rfc2307bis
ldap_id_use_start_tls = false
ldap_tls_reqcert = never
enumerate = True
cache_credentials = True
ldap_uri = ldap://ldap.huawei.com:389
ldap_search_base = dc=my-domain,dc=com
timeout = 30
debug_level = 6

[nss]
homedir_substring = /home
enum_cache_timeout = 10
debug_level = 6

[pam]
offline_credentials_expiration = 1
debug_level = 6
" > /etc/sssd/sssd.conf
    # sssd 会拒绝非 0600 的 sssd.conf；显式钉住，避免下次红在权限而不是配置语义。
    chmod 0600 /etc/sssd/sssd.conf

    # 同一次运行内自证 sssd 真的起来了：restart rc=0、is-active=active、
    # 配置校验通过。任何一条不成立就直接在 pre_test 判红并打出 sssd 自己的
    # journal，而不是让后面的 socket 用例只报 "dependency job failed"。
    systemctl restart sssd
    sssd_rc=$?
    sleep 2
    sssd_state=$(systemctl is-active sssd 2>&1)
    LOG_INFO "sssd restart rc=${sssd_rc} is-active=${sssd_state}"
    if [ "${sssd_rc}" -ne 0 ] || [ "${sssd_state}" != "active" ]; then
        LOG_ERROR "sssd did not start (restart rc=${sssd_rc}, is-active=${sssd_state}); sssd-*.socket would only fail as dependency jobs, so fail at the root here"
        journalctl -u sssd -n 20 --no-pager 2>&1
        exit 1
    fi
    if command -v sssctl >/dev/null 2>&1; then
        out=$(sssctl config-check 2>&1)
        rc=$?
        LOG_INFO "sssctl config-check rc=${rc}: $(printf '%s' "$out" | tr '\n' ' ')"
        if [ "${rc}" -ne 0 ]; then
            LOG_ERROR "sssctl config-check rejected /etc/sssd/sssd.conf (rc=${rc}): $out"
            exit 1
        fi
    else
        LOG_WARN "sssctl is not installed; trying 'sssd -t' for the config check"
        out=$(timeout 30 sssd -t 2>&1)
        rc=$?
        if printf '%s' "$out" | grep -qiE 'unknown option|invalid option|usage:'; then
            LOG_WARN "sssd -t is not supported by this build, recorded as evidence only: $(printf '%s' "$out" | head -n 2 | tr '\n' ' ')"
        else
            LOG_INFO "sssd -t rc=${rc}: $(printf '%s' "$out" | tr '\n' ' ')"
            if [ "${rc}" -ne 0 ]; then
                LOG_ERROR "sssd -t rejected /etc/sssd/sssd.conf (rc=${rc}): $out"
                exit 1
            fi
        fi
    fi
}

function openldap_client_post() {
    systemctl stop sssd
    if [ -f /etc/sssd/sssd.conf_bak ]; then
        mv /etc/sssd/sssd.conf_bak /etc/sssd/sssd.conf
    else
        rm -f /etc/sssd/sssd.conf
    fi
    if [ -n "${old_hostname}" ]; then
        hostnamectl set-hostname "${old_hostname}"
    fi
    if [ -f /etc/hosts_bak ]; then
        mv -f /etc/hosts_bak /etc/hosts
    fi
    DNF_REMOVE "$@"
}
