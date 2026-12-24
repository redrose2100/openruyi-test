#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   time-clock 套件夹具：时钟探针取值、时间同步服务停/还原、时钟快照。
#
# 改动 CLOCK_REALTIME 的用例必须先停 chronyd/ntpd（否则会被拉回去），
# 并在 post_test 里用 date -s 还原到进入用例时的秒值。
# #############################################

source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"
source "${OET_PATH}/testcases/lib/w5_common.sh"

W5_CLOCK="${OET_PATH}/testcases/lib/w5_clock.py"
W5_CLOCK_ORIGINAL=""

function w5_clock_run() {
    python3 "${W5_CLOCK}" "$@" 2>&1
}

# w5_clock_get <probe line> <key>：取 key=value 的 value。
function w5_clock_get() {
    local line=$1 key=$2
    printf '%s\n' "${line}" | sed -n "s/.*[ ]${key}=\([^ ]*\).*/\1/p" | head -n 1
}

# 停掉会改系统时钟的服务；原 active/enabled 状态由 restore_service 还原。
function w5_time_stop_sync() {
    snapshot_service chronyd
    snapshot_service ntpd
    snapshot_service systemd-timesyncd
    systemctl stop chronyd >/dev/null 2>&1
    systemctl stop ntpd >/dev/null 2>&1
    systemctl stop systemd-timesyncd >/dev/null 2>&1
    W5_CLOCK_ORIGINAL=$(date +%s)
    LOG_INFO "w5_time_stop_sync: original epoch=${W5_CLOCK_ORIGINAL}"
    return 0
}

function w5_time_restore_sync() {
    if [ -n "${W5_CLOCK_ORIGINAL}" ]; then
        date -s "@${W5_CLOCK_ORIGINAL}" >/dev/null 2>&1 || LOG_WARN "w5_time_restore_sync: cannot restore clock to ${W5_CLOCK_ORIGINAL}"
        W5_CLOCK_ORIGINAL=""
    fi
    restore_service
    return 0
}

# 整数纳秒差 → 毫秒（有符号，printf 取整）。
function w5_ns_to_ms() {
    local delta=$1
    printf '%s' $((delta / 1000000))
}
