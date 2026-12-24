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
# (template path discovered at runtime via rpm -ql; 2.6 shipped /usr/share/doc/openldap/slapd.ldif.default)

# 常量目录依赖套内串行执行（mugen 一次只跑一例，sssd 17 例共用 1 台机）；
# 若将来并行/分片，改为带 pid 或 case 名的后缀。
SLAPD_DB_DIR=/var/lib/ldap-slapdtest
# node2 上的还原标记；内容只允许 none 或一个绝对路径。
SLAPD_DD_MARK=/tmp/slapd_dd_bak.path

# 上一例若被中断（post_test 没跑完），先按 node2 上的标记把机器还原。
# 异常分支（空内容 / 没有前导斜杠 / 路径不存在 / 不是目录）只删标记，
# 绝不对 /etc/openldap/slapd.d 做任何删除。
function _slapd_dd_heal() {
    local probe rc bak state
    probe=$(P_SSH_CMD --node 2 --cmd "if [ -f ${SLAPD_DD_MARK} ]; then printf 'marker:'; cat ${SLAPD_DD_MARK}; else printf 'absent\\n'; fi" 2>&1)
    rc=$?
    if [ $rc -ne 0 ]; then
        LOG_WARN "post_restore=unreachable at pre_test (rc=$rc): $(printf '%s\n' "$probe" | head -n 1)"
        return 0
    fi
    case "$probe" in
        absent)
            return 0
            ;;
        marker:none)
            LOG_INFO "post_restore=heal marker=none: remove leftover /etc/openldap/slapd.d"
            P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d; rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1 ||
                LOG_WARN "post_restore=heal-failed marker=none"
            return 0
            ;;
        marker:*)
            bak=${probe#marker:}
            ;;
        *)
            LOG_WARN "post_restore=bad-marker: $(printf '%s\n' "$probe" | head -n 1)"
            P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            return 0
            ;;
    esac
    case "$bak" in
        /*[!A-Za-z0-9._+/-]*|*/|/)
            LOG_WARN "post_restore=bad-marker: '$bak'"
            P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            return 0
            ;;
    esac
    state=$(P_SSH_CMD --node 2 --cmd "test -d '$bak' && echo dir || echo nodir" 2>&1)
    if [ "$(printf '%s' "$state" | tail -n 1)" != "dir" ]; then
        LOG_WARN "post_restore=bad-marker: '$bak' is not a directory on node2"
        P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
        return 0
    fi
    LOG_INFO "post_restore=heal restore '$bak' -> /etc/openldap/slapd.d"
    P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d && mv '$bak' /etc/openldap/slapd.d && rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1 ||
        LOG_WARN "post_restore=heal-failed restore '$bak'"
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
exit 0" 2>&1)
    rc=$?
    [ -n "$out" ] && LOG_INFO "$out"
    if [ $rc -ne 0 ]; then
        LOG_ERROR "cannot clear ${SLAPD_DB_DIR} on node2 (rc=$rc)"
        return 1
    fi
    return 0
}

function openldap_server_pre() {
    # 上一例残留（标记 + 测试自有库目录）先处理好，不依赖 post_test 一定跑过。
    _slapd_dd_heal
    _slapd_db_dir_reset || exit 1
    # The next step SCPs server.sh to node 2; without openssh-clients the scp
    # binary is absent and every case of the suite stops at "Failed in remote
    # SCP operation: 1". The suite's own DNF_INSTALL runs after this helper.
    DNF_INSTALL "openssh-clients"
    old_hostname=$(hostname)
    cat > server.sh << !
LOG_INFO() { printf '%s  server.sh  [ INFO  ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*"; }
LOG_WARN() { printf '%s  server.sh  [ WARN  ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*"; }
LOG_ERROR() { printf '%s  server.sh  [ ERROR ]  %s\\n' "\$(date +%Y-%m-%d\\ %T)" "\$*" >&2; }
systemctl stop firewalld
systemctl disable firewalld
dnf install -y openldap openldap-client openssl expect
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
if ! out=\$(slaptest -F /etc/openldap/slapd.d -u 2>&1); then
    LOG_ERROR "slaptest -u failed: \$out"
    exit 1
fi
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

# 2.7 的模板没有 TLS / ldap:// 监听，用 ldapi 补进 cn=config（replace 可重复执行）。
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
-
replace: olcListenURI
olcListenURI: ldapi:///
olcListenURI: ldap:///
EOF
then
    LOG_ERROR "ldapmodify cn=config (TLS + listenURI) failed: \$(cat "\$modlog")"
    exit 1
fi
out=\$(ldapsearch -Y EXTERNAL -H ldapi:/// -b cn=config -s base '(objectClass=*)' olcListenURI olcTLSCertificateFile 2>&1)
if ! printf '%s\n' "\$out" | grep -q 'ldap:///'; then
    LOG_ERROR "olcListenURI has no ldap:/// after ldapmodify; cn=config is now: \$out"
    exit 1
fi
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

# olcListenURI 要重启才生效，重启后同时验 ldap:// 与 olcRootPW（ldapwhoami 走 ldap://）。
systemctl restart slapd >/dev/null 2>&1
sleep 2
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
    probe=$(P_SSH_CMD --node 2 --cmd "if [ -f ${SLAPD_DD_MARK} ]; then printf 'marker:'; cat ${SLAPD_DD_MARK}; else printf 'absent\\n'; fi" 2>&1)
    rc=$?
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
            P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d; rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
            if [ $? -ne 0 ]; then
                LOG_WARN "post_restore=unreachable (marker=none, restore command failed)"
                return 1
            fi
            out=$(P_SSH_CMD --node 2 --cmd "if [ -e /etc/openldap/slapd.d ] && [ -n \"\$(ls -A /etc/openldap/slapd.d 2>/dev/null)\" ]; then echo present; ls -la /etc/openldap/slapd.d 2>&1; else echo absent; fi" 2>&1)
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
    before=$(P_SSH_CMD --node 2 --cmd "if [ -d '$bak' ]; then find '$bak' -type f -printf '%P\n' | sort; else echo 'missing $bak'; fi" 2>&1)
    if [ $? -ne 0 ] || [ "$(printf '%s' "$before" | head -n 1)" = "missing $bak" ]; then
        LOG_WARN "post_restore=bad-marker: '$bak' is not a directory on node2 (nothing removed)"
        P_SSH_CMD --node 2 --cmd "rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
        return 1
    fi
    P_SSH_CMD --node 2 --cmd "rm -rf /etc/openldap/slapd.d && mv '$bak' /etc/openldap/slapd.d && rm -f ${SLAPD_DD_MARK}" >/dev/null 2>&1
    if [ $? -ne 0 ]; then
        LOG_WARN "post_restore=unreachable (restore '$bak' failed)"
        return 1
    fi
    after=$(P_SSH_CMD --node 2 --cmd "if [ -d /etc/openldap/slapd.d ]; then find /etc/openldap/slapd.d -type f -printf '%P\n' | sort; else echo 'missing /etc/openldap/slapd.d'; fi" 2>&1)
    if [ "$before" != "$after" ]; then
        LOG_ERROR "post_restore=mismatch '$bak' -> /etc/openldap/slapd.d"
        LOG_ERROR "$(diff -u <(printf '%s\n' "$before") <(printf '%s\n' "$after") 2>&1)"
        return 1
    fi
    LOG_INFO "post_restore=ok '$bak' -> /etc/openldap/slapd.d ($(printf '%s\n' "$before" | wc -l) files)"
    return 0
}

function openldap_server_post() {
    local out rc
    # 先停 slapd：还原配置目录、删库目录都要在它不再持有文件之后。
    out=$(P_SSH_CMD --node 2 --cmd "systemctl stop slapd 2>&1 || echo 'warn: systemctl stop slapd failed'" 2>&1)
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
    P_SSH_CMD --node 2 --cmd "
    systemctl start firewalld
    systemctl enable firewalld
    hostnamectl set-hostname '${old_hostname}'
    mv -f /etc/hosts_bak /etc/hosts
    rm -rf /home/${NODE2_USER}/server.sh
    dnf remove -y openldap openldap-client openssl expect"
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
    cp /etc/sssd/sssd.conf /etc/sssd/sssd.conf_bak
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
timeot = 30
debug_level = 6

[nss]
homedir_substring = /home
enum_cache_timeout = 10
debug_level = 6

[pam]
offline_credentials_expiration = 1
debug_level = 6
" > /etc/sssd/sssd.conf

systemctl restart sssd
}

function openldap_client_post() {
    systemctl stop sssd
    mv /etc/sssd/sssd.conf_bak /etc/sssd/sssd.conf
    hostnamectl set-hostname "${old_hostname}"
    mv -f /etc/hosts_bak /etc/hosts
    DNF_REMOVE "$@"
}
