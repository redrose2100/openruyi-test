#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @License   :   Mulan PSL v2
# @Desc      :   The packaged sftp capability works on a dedicated sshd
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

PORT=2222
TMPDIR=""
SSHD_PID=""
REMOTE_DIR=""

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "openssh-server openssh-clients"
    # Missing sftp here is the thing this case measures: it must fail, never a
    # pass. The install above has to make it available.
    command -v sftp >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "sftp command is unavailable even after installing openssh-clients"
    command -v sshd >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "sshd command is unavailable even after installing openssh-server"

    # The dedicated instance must not disturb the system sshd, so a busy port
    # fails the case instead of silently moving to another port.
    if ss -ltn 2>/dev/null | grep -q ":${PORT}[[:space:]]"; then
        LOG_ERROR "port ${PORT} already in use"
        LOG_INFO "ss -ltn on port ${PORT}: $(ss -ltn 2>/dev/null | grep ":${PORT}")"
        CHECK_RESULT 1 0 0 "port ${PORT} already in use, the dedicated sftp sshd cannot start"
        return 0
    fi

    TMPDIR=$(mktemp -d /tmp/sftp_capability.XXXXXX)
    REMOTE_DIR=$(mktemp -d /tmp/sftp_capability_remote.XXXXXX)
    chmod 700 "${TMPDIR}"

    sftp_server=$(rpm -ql openssh-server 2>/dev/null | grep '/sftp-server$' | head -1)
    [ -z "${sftp_server}" ] && sftp_server=/usr/libexec/openssh/sftp-server
    test -x "${sftp_server}"
    CHECK_RESULT $? 0 0 "openssh-server does not provide an executable sftp-server (${sftp_server})"

    ssh-keygen -q -t ed25519 -N "" -f "${TMPDIR}/ssh_host_ed25519_key"
    CHECK_RESULT $? 0 0 "could not generate the host key for the dedicated sshd"
    ssh-keygen -q -t ed25519 -N "" -f "${TMPDIR}/client_key"
    CHECK_RESULT $? 0 0 "could not generate the client key for the sftp login"
    cp "${TMPDIR}/client_key.pub" "${TMPDIR}/authorized_keys"
    chmod 600 "${TMPDIR}/authorized_keys"

    cat >"${TMPDIR}/sshd_config.sftp" <<EOF
Port ${PORT}
ListenAddress 127.0.0.1
HostKey ${TMPDIR}/ssh_host_ed25519_key
PidFile ${TMPDIR}/sshd.pid
AuthorizedKeysFile ${TMPDIR}/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
PermitRootLogin prohibit-password
UsePAM no
StrictModes no
Subsystem sftp ${sftp_server}
EOF
    mkdir -p /run/sshd
    sshd -t -f "${TMPDIR}/sshd_config.sftp"
    CHECK_RESULT $? 0 0 "the dedicated sshd configuration is invalid"
    sshd -f "${TMPDIR}/sshd_config.sftp" -o "PidFile=${TMPDIR}/sshd.pid" -E "${TMPDIR}/sshd.log"
    CHECK_RESULT $? 0 0 "failed to start the dedicated sshd on port ${PORT}"

    local i=0
    local probe_out=""
    : >"${TMPDIR}/ss_port_probe.log"
    while [ "${i}" -lt 40 ]; do
        probe_out=$(ss -lntp 2>/dev/null | grep ":${PORT}[[:space:]]")
        printf '[%s] %s\n' "${i}" "${probe_out:-no listener on port ${PORT}}" >>"${TMPDIR}/ss_port_probe.log"
        [ -n "${probe_out}" ] && break
        SLEEP_WAIT 0.5
        i=$((i + 1))
    done
    if [ -z "${probe_out}" ]; then
        local sshd_pid
        sshd_pid=$(cat "${TMPDIR}/sshd.pid" 2>/dev/null)
        LOG_INFO "port probe history (${TMPDIR}/ss_port_probe.log):"
        cat "${TMPDIR}/ss_port_probe.log"
        LOG_INFO "ss -lntp on port ${PORT}: $(ss -lntp 2>/dev/null | grep ":${PORT}[[:space:]]")"
        LOG_INFO "sshd pid file (${TMPDIR}/sshd.pid): ${sshd_pid:-missing}"
        LOG_INFO "ps -o pid,cmd -p ${sshd_pid:-<missing>}: $(ps -o pid,cmd -p "${sshd_pid}" 2>/dev/null | tr '\n' ';')"
        LOG_INFO "dedicated sshd log (tail -20 ${TMPDIR}/sshd.log):"
        tail -20 "${TMPDIR}/sshd.log" 2>/dev/null || true
        LOG_INFO "ss -ltn: $(ss -ltn 2>/dev/null | head -20 | tr '\n' ';')"
        LOG_ERROR "the dedicated sshd did not listen on port ${PORT}"
        CHECK_RESULT 1 0 0 "the dedicated sshd did not listen on port ${PORT}"
        return 0
    fi
    SSHD_PID=$(cat "${TMPDIR}/sshd.pid" 2>/dev/null)
    LOG_INFO "Dedicated sshd listening on port ${PORT} with pid ${SSHD_PID}"
    LOG_INFO "End of environmental preparation."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    if [ -z "${SSHD_PID}" ]; then
        LOG_ERROR "the dedicated sshd is not running, sftp cannot be exercised"
        CHECK_RESULT 1 0 0 "the dedicated sshd is not running, sftp cannot be exercised"
        return 0
    fi
    local payload="${TMPDIR}/upload.txt"
    local downloaded="${TMPDIR}/downloaded.txt"
    local remote_file="${REMOTE_DIR}/uploaded.txt"

    echo "sftp capability payload $(date +%s%N)" >"${payload}"
    test -s "${payload}"
    CHECK_RESULT $? 0 0 "could not write the local payload file"

    sftp -P "${PORT}" -o BatchMode=yes -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -i "${TMPDIR}/client_key" \
        root@127.0.0.1 >"${TMPDIR}/sftp.log" 2>&1 <<EOF
put ${payload} ${remote_file}
get ${remote_file} ${downloaded}
EOF
    sftp_rc=$?
    if [ "${sftp_rc}" -ne 0 ]; then
        tail -20 "${TMPDIR}/sftp.log"
    fi
    CHECK_RESULT "${sftp_rc}" 0 0 "sftp put/get failed over the dedicated instance"

    test -s "${remote_file}"
    CHECK_RESULT $? 0 0 "sftp put did not create ${remote_file} on the server side"
    cmp "${payload}" "${remote_file}"
    CHECK_RESULT $? 0 0 "uploaded file content differs from the local payload"
    test -s "${downloaded}"
    CHECK_RESULT $? 0 0 "sftp get did not create ${downloaded}"
    cmp "${payload}" "${downloaded}"
    CHECK_RESULT $? 0 0 "downloaded file content differs from the local payload"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "Start cleanning environment."
    [ -n "${SSHD_PID}" ] && kill "${SSHD_PID}" || true
    [ -n "${REMOTE_DIR}" ] && rm -rf "${REMOTE_DIR}" || true
    [ -n "${TMPDIR}" ] && rm -rf "${TMPDIR}" || true
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
