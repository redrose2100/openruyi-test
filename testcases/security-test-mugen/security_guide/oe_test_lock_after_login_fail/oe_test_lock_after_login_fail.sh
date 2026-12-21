#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @modify    :   yang_lijin@qq.com
# @Date      :   2021/05/11
# @License   :   Mulan PSL v2
# @Desc      :   Allow public key authentication
# ############################################
# shellcheck disable=SC1090

source "$OET_PATH/libs/locallibs/common_lib.sh"

# The login attempt lands on NODE2's sshd, not on the local one, so the count
# is read there. journalctl is preferred; /var/log/secure is the fallback when
# the journal has no sshd unit on that host.
function sshd_log_count() {
    local pattern=$1 count=""
    # The remote side prints "COUNT=<n>" so ssh/sudo chatter on the same stream
    # cannot be mistaken for the number.
    count=$(SSH_CMD "if journalctl -u sshd --no-pager -n 1 >/dev/null 2>&1; then n=\$(journalctl -u sshd --no-pager 2>/dev/null | grep -c '${pattern}'); else n=\$(grep -c '${pattern}' /var/log/secure 2>/dev/null); fi; echo \"COUNT=\${n:-0}\"" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>/dev/null | sed -n 's/.*COUNT=\([0-9][0-9]*\).*/\1/p' | tail -1)
    printf '%s\n' "${count:-0}"
}

# Total volume of NODE2's sshd log. It answers a different question than
# sshd_log_count: did the client issue a login attempt at all? An expect script
# that aborts before it connects (tcl parse error, missing ssh binary) leaves the
# log untouched, and "no entry" must not be reported as "sshd failed to record it".
function sshd_log_lines() {
    local count=""
    count=$(SSH_CMD "if journalctl -u sshd --no-pager -n 1 >/dev/null 2>&1; then journalctl -u sshd --no-pager 2>/dev/null | wc -l; else wc -l < /var/log/secure 2>/dev/null; fi" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>/dev/null | sed -n 's/^[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' | tail -1)
    printf '%s\n' "${count:-0}"
}

function pre_test() {
    LOG_INFO "Start environmental preparation."
    grep "^test:" /etc/passwd && userdel -rf test
    ls testlog && rm -rf testlog
    cp /etc/ssh/sshd_config /etc/ssh/sshd_config-bak
    # 注释态（#PubkeyAuthentication yes）不等于关闭，实际默认值就是 yes。
    # 原脚本直接 grep 显式配置行，在未显式写出该指令的发行版上必然失败。
    if ! grep -qE '^[[:space:]]*PubkeyAuthentication[[:space:]]+yes' /etc/ssh/sshd_config; then
        sed -i -E 's/^[#[:space:]]*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
        grep -qE '^[[:space:]]*PubkeyAuthentication[[:space:]]+yes' /etc/ssh/sshd_config ||
            echo 'PubkeyAuthentication yes' >>/etc/ssh/sshd_config
        systemctl restart sshd
    fi
    # 避免节点 2 家目录残留属主为 root 的 .ssh，导致 ssh-copy-id 写入失败。
    SSH_CMD "rm -rf /home/${NODE2_USER}/.ssh" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    grep -qE '^[[:space:]]*PubkeyAuthentication[[:space:]]+yes' /etc/ssh/sshd_config
    CHECK_RESULT $? 0 0 "grep 'PubkeyAuthentication yes' failed"
    expect <<EOF
	set timeout 15
        spawn ssh-keygen -t rsa
        expect {
            "save the key" {
                send "\\r"
            }
        }
        expect {
            "Enter passphrase" {
                send "\\r"
            }
        }
        expect {
            "Enter same passphrase again" {
                send "\\r"
            }
        }
        expect {
            "*Enter file in which to save the key*"{
                send "\\r"
            }
        }
        expect {
            "*y/n*" {
                send "y\\r"
            }
        }
        expect eof
EOF
    ls -l /root/.ssh/*id_rsa*
    CHECK_RESULT $? 0 0 "grep id_rsa failed"
    expect <<EOF
        set timeout 15
        spawn ssh-copy-id -i /root/.ssh/id_rsa.pub ${NODE2_USER}@${NODE2_IPV4}
        expect {
            "*yes/no*" {
                send "yes\\r"
            }
        }
        expect {
            "*password*" {
                send "${NODE2_PASSWORD}\\r"
            }
        }
        expect eof
EOF
    # ssh-copy-id 把公钥写进目标用户自己的 ~/.ssh/authorized_keys，不是 /root 下。
    SSH_CMD "grep ssh-rsa \$(eval echo ~${NODE2_USER})/.ssh/authorized_keys" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "grep ssh-rsa in ${NODE2_USER} authorized_keys failed"
    # A wrong password must be recorded by sshd. The localized prompt text is
    # not evidence: it depends on LANG and on the client wording.
    failed_before=$(sshd_log_count 'Failed password')
    log_lines_before=$(sshd_log_lines)
    LOG_INFO "sshd log lines before the wrong-password attempt=${log_lines_before}"
    # The expect transcript is kept so the attempt itself can be verified: tcl
    # only accepts a quote at the start of a word, so `"user"@"ip"` aborts with
    # "extra characters after close-quote" and ssh is never spawned.
    wrong_login_log=wrong_password_login.log
    expect >"${wrong_login_log}" 2>&1 <<EOF
        set timeout 15
        spawn ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${NODE2_USER}@${NODE2_IPV4}"
        expect {
            "*yes/no*" {
                send "yes\\r"
                exp_continue
            }
            "*assword*" {
                send "definitely_wrong_password\\r"
                exp_continue
            }
            eof
        }
        catch wait result
        exit [lindex \$result 3]
EOF
    CHECK_RESULT $? 0 1 "login with a wrong password succeeded"
    log_lines_after=$(sshd_log_lines)
    LOG_INFO "sshd log lines before=${log_lines_before} after=${log_lines_after}"
    if [ "${log_lines_after}" -gt "${log_lines_before}" ] ||
        grep -qE 'Password:|Permission denied' "${wrong_login_log}"; then
        LOG_INFO "the wrong-password attempt reached sshd (log lines ${log_lines_before} -> ${log_lines_after})"
    else
        # Measured before any count assertion: without this, an attempt that never
        # happened is read as "sshd did not record a 'Failed password' entry".
        LOG_ERROR "expect did not issue a login attempt (log lines unchanged)"
        LOG_ERROR "expect output: $(tail -n 3 "${wrong_login_log}" 2>/dev/null | tr '\n' ' ')"
        exit 1
    fi
    failed_after=$(sshd_log_count 'Failed password')
    LOG_INFO "sshd 'Failed password' before=${failed_before} after=${failed_after}"
    test "${failed_after}" -gt "${failed_before}"
    CHECK_RESULT $? 0 0 "sshd did not record a new 'Failed password' entry (before=${failed_before}, after=${failed_after})"
    # A successful login is proven by sshd's own "Accepted" line, not by the
    # remote prompt text.
    accepted_before=$(sshd_log_count 'Accepted')
    expect <<EOF
        set timeout 15
        log_file testlog
        spawn ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "${NODE2_USER}@${NODE2_IPV4}"
        expect {
            "*yes/no*" {
                send "yes\\r"
                exp_continue
            }
            "*assword*" {
                send "${NODE2_PASSWORD}\\r"
                exp_continue
            }
            eof
        }
EOF
    SLEEP_WAIT 1
    accepted_after=$(sshd_log_count 'Accepted')
    LOG_INFO "sshd 'Accepted' before=${accepted_before} after=${accepted_after}"
    test "${accepted_after}" -gt "${accepted_before}"
    CHECK_RESULT $? 0 0 "sshd did not record an 'Accepted' login (before=${accepted_before}, after=${accepted_after})"
    grep -E "${NODE2_USER}@" testlog || true
    LOG_INFO "remote prompt text (diagnostic only): $(grep -E "${NODE2_USER}@" testlog 2>/dev/null | tail -1)"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "Start cleanning environment."
    mv /etc/ssh/sshd_config-bak /etc/ssh/sshd_config -f
    systemctl restart sshd
    SSH_CMD "rm -f \$(eval echo ~${NODE2_USER})/.ssh/authorized_keys" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    rm -rf /root/.ssh/id_rsa /root/.ssh/id_rsa.pub testlog wrong_password_login.log
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
