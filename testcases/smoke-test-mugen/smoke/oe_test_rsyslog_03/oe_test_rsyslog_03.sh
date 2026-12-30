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
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2022/06/27
# @License   :   Mulan PSL v2
# @Desc      :   Test the basic functions of rsyslog
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

# rsyslog 8.2510.0 拒绝 $StateFile / $imjournalRatelimitInterval 旧指令，
# 且发行版未在 /etc/rsyslog.conf 载入 imjournal。用例自建 drop-in 载入模块，
# imjournal 是模块，状态文件用 module(load="imjournal" StateFile=...) 设；单独写 imjournal(...) 会被 rsyslogd -N1 判语法错。
IMJOURNAL_DROPIN=/etc/rsyslog.d/99-mugen-imjournal.conf
IMJOURNAL_STATE=/run/log/mugen-imjournal.state

function remove_imjournal_dropin() {
    rm -f "${IMJOURNAL_DROPIN}"
    if [ -e "${IMJOURNAL_DROPIN}.mugen-bak" ]; then
        mv -f "${IMJOURNAL_DROPIN}.mugen-bak" "${IMJOURNAL_DROPIN}"
        LOG_INFO "Restored the pre-existing ${IMJOURNAL_DROPIN}"
    fi
}

function check_imjournal_state_after_restart() {
    local restart_ns=$1
    local state_exists=no
    local state_bytes=0
    local state_lines=0
    local state_mtime_ns=0
    if [ -e "${IMJOURNAL_STATE}" ]; then
        state_exists=yes
        state_bytes=$(stat -c %s "${IMJOURNAL_STATE}")
        state_lines=$(wc -l <"${IMJOURNAL_STATE}")
        state_mtime_ns=$(date -r "${IMJOURNAL_STATE}" +%s%N)
    fi
    LOG_INFO "state probe: path=${IMJOURNAL_STATE} exists=${state_exists} bytes=${state_bytes} lines=${state_lines} mtime_ns=${state_mtime_ns} restart_ns=${restart_ns}"
    [ "${state_exists}" = yes ]
    CHECK_RESULT $? 0 0 "imjournal state file not created: ${IMJOURNAL_STATE} (exists=${state_exists}, restart_ns=${restart_ns})"
    [ "${state_bytes}" -gt 0 ]
    CHECK_RESULT $? 0 0 "imjournal state file is empty: ${IMJOURNAL_STATE} (bytes=${state_bytes}, lines=${state_lines})"
    [ "${state_mtime_ns}" -gt "${restart_ns}" ]
    CHECK_RESULT $? 0 0 "imjournal state file was not written by this restart: mtime_ns=${state_mtime_ns} is not later than restart_ns=${restart_ns}"
}

function probe_imjournal_state_after_dropin_removal() {
    local mtime_first
    local mtime_second
    local round=0
    local imjournal_refs

    # 确定性判据：配置里已无 imjournal 引用，模块不可能再被载入。
    # -N1 输出只给版本与校验结论、不枚举已载模块，故用配置引用计数。
    imjournal_refs=$(grep -rl 'imjournal' /etc/rsyslog.conf /etc/rsyslog.d/ 2>/dev/null | wc -l)
    LOG_INFO "post-cleanup probe: imjournal config references=${imjournal_refs} (expect 0)"
    [ "${imjournal_refs}" -eq 0 ]
    CHECK_RESULT $? 0 0 "post-cleanup probe: imjournal is still referenced by /etc/rsyslog.conf or /etc/rsyslog.d (${imjournal_refs} file(s))"

    if [ ! -e "${IMJOURNAL_STATE}" ]; then
        LOG_INFO "post-cleanup probe: ${IMJOURNAL_STATE} absent after drop-in removal and restart, nothing writes it; imjournal refs=0"
        return 0
    fi
    mtime_first=$(date -r "${IMJOURNAL_STATE}" +%s%N)
    logger -t mugen-imjournal-probe "imjournal drop-in removed; write trigger for ${IMJOURNAL_STATE}"
    CHECK_RESULT $? 0 0 "post-cleanup probe: logger write trigger failed"
    while ((round < 10)); do
        SLEEP_WAIT 1
        mtime_second=$(date -r "${IMJOURNAL_STATE}" +%s%N 2>/dev/null)
        LOG_INFO "post-cleanup probe: round=$((round + 1)) mtime_ns first=${mtime_first} current=${mtime_second:-missing}"
        if [ "${mtime_second}" != "${mtime_first}" ]; then
            break
        fi
        round=$((round + 1))
    done
    [ "${mtime_second}" = "${mtime_first}" ]
    CHECK_RESULT $? 0 0 "post-cleanup probe: mtime changed after drop-in removal+restart+logger trigger within 10 rounds (first=${mtime_first} last=${mtime_second:-missing}); ${IMJOURNAL_STATE} is written by something else, case conclusion void"
    if [ "${mtime_second}" = "${mtime_first}" ]; then
        LOG_INFO "post-cleanup probe: mtime frozen for 10 rounds (first=${mtime_first} last=${mtime_second}), residual state file is not written any more; imjournal config refs=${imjournal_refs}"
        rm -f "${IMJOURNAL_STATE}"
    fi
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL rsyslog
    systemctl start rsyslog
    CHECK_RESULT $? 0 0 "Rsyslog not started"
    # Iterate over the journal files instead of relying on a glob that expands
    # to several arguments, and only back up the imjournal state when the
    # running rsyslog actually keeps one.
    for jf in /var/log/journal/*/system.journal /run/log/journal/*/system.journal \
        /run/log/imjournal.state /var/run/log/imjournal.state; do
        [ -f "${jf}" ] || continue
        cp -f "${jf}" "${jf}.bak"
    done
    # 正对照：imjournal drop-in 尚未写入时，它指定的 state 路径必须不存在。
    # 若已存在，则该路径由别的东西产出，后面的"本次产出"判断不成立。
    test ! -e "${IMJOURNAL_STATE}"
    CHECK_RESULT $? 0 0 "positive control failed: ${IMJOURNAL_STATE} exists before the imjournal drop-in is written"
    test ! -e "${IMJOURNAL_DROPIN}"
    CHECK_RESULT $? 0 0 "positive control failed: ${IMJOURNAL_DROPIN} exists before the case writes its own drop-in"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    systemctl restart systemd-journald
    CHECK_RESULT $? 0 0 "Systemd-journald not started"

    if [ -e "${IMJOURNAL_DROPIN}" ]; then
        cp -f "${IMJOURNAL_DROPIN}" "${IMJOURNAL_DROPIN}.mugen-bak"
        LOG_WARN "${IMJOURNAL_DROPIN} already existed, backed up to ${IMJOURNAL_DROPIN}.mugen-bak"
    fi
    cat >"${IMJOURNAL_DROPIN}" <<EOF
module(load="imjournal" StateFile="${IMJOURNAL_STATE}")
EOF
    LOG_INFO "Wrote ${IMJOURNAL_DROPIN}:"
    while IFS= read -r dropin_line; do
        LOG_INFO "  ${dropin_line}"
    done <"${IMJOURNAL_DROPIN}"

    # -N1 只校验配置：rc 必须为 0，末 5 行原文同时入日志。
    n1_output=$(rsyslogd -N1 2>&1)
    n1_rc=$?
    n1_last5=$(printf '%s\n' "${n1_output}" | tail -n 5)
    LOG_INFO "rsyslogd -N1 rc=${n1_rc}, last 5 lines:"
    printf '%s\n' "${n1_last5}" | while IFS= read -r n1_line; do
        LOG_INFO "  ${n1_line}"
    done
    CHECK_RESULT "${n1_rc}" 0 0 "rsyslogd -N1 rejected the imjournal drop-in (rc=${n1_rc}): $(printf '%s\n' "${n1_last5}" | tr '\n' '|')"

    # restart 时刻取本次实测 ns 值，产物 mtime 必须严格晚于它。
    restart_ns=$(date +%s%N)
    systemctl restart rsyslog
    CHECK_RESULT $? 0 0 "Rsyslog not restarted"
    check_imjournal_state_after_restart "${restart_ns}"

    if [ -d /var/log/journal ]; then
        find /var/log/journal/ -name system.journal -type f
        CHECK_RESULT $? 0 0 "Failed to find system.journal"
    else
        find /run/log/journal/ -name system.journal -type f
        CHECK_RESULT $? 0 0 "Failed to find system.journal"
    fi

    # 收尾：删 drop-in 后再 restart，断该路径不再被写。
    remove_imjournal_dropin
    test ! -e "${IMJOURNAL_DROPIN}"
    CHECK_RESULT $? 0 0 "failed to remove ${IMJOURNAL_DROPIN}"
    systemctl restart rsyslog
    CHECK_RESULT $? 0 0 "Rsyslog not restarted after the imjournal drop-in was removed"
    probe_imjournal_state_after_dropin_removal
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    for jf in /var/log/journal/*/system.journal.bak /run/log/journal/*/system.journal.bak \
        /run/log/imjournal.state.bak /var/run/log/imjournal.state.bak; do
        [ -f "${jf}" ] || continue
        mv -f "${jf}" "${jf%.bak}"
    done
    remove_imjournal_dropin
    if systemctl is-active --quiet rsyslog; then
        systemctl restart rsyslog
    fi
    rm -f "${IMJOURNAL_STATE}"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
