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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Security test: clevis LUKS binding against a tang server on node2
# @TC        :   TC-SEC-DP-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=900
TEST_DIR="/tmp/security_dataprotect_02_clevis_tang"
IMG="${TEST_DIR}/clevis.img"
KEY="${TEST_DIR}/clevis.key"
MAPPER="oe_sec_dp_clevis"
LOOP=""
TANG_STARTED=0
PKGS_INSTALLED=0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."

    node_num=$(python3 "${OET_PATH}/libs/locallibs/read_conf.py" node-num 2>/dev/null | tr -d '[:space:]')
    case "${node_num}" in
        '' | *[!0-9]*) node_num=1 ;;
    esac
    ip2=${NODE2_IPV4:-}

    # 引导级前置缺失：clevis+tang 需要第二台机器做 tang 服务端。单机环境根本不可能
    # 完成绑定，只能 255 跳过，并在日志里给出要求值与实测值。
    if [ -z "${ip2}" ] || [ "${node_num}" -lt 2 ]; then
        LOG_INFO "skip_reason=needs_2_machines required=2 actual=${node_num} node2_ipv4=${ip2:-<empty>}"
        exit 255
    fi
    LOG_INFO "node2: ipv4=${ip2} (node num=${node_num})"

    # NODE2_IPV4 有值但连不上属于环境不可解释的问题，按任务要求判红留证，不静默跳过。
    P_SSH_CMD --node 2 --cmd "true" >"${TEST_DIR}.reach.out" 2>&1
    reach_rc=$?
    if [ "${reach_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: NODE2_IPV4=${ip2} 已配置但 node2 不可达 (期望 P_SSH_CMD --node 2 成功, 实测 rc=${reach_rc}); 输出: $(tr '\n' ' ' <"${TEST_DIR}.reach.out" | head -c 600)"
        rm -f "${TEST_DIR}.reach.out"
        exit 1
    fi
    rm -rf "${TEST_DIR}" "${TEST_DIR}.reach.out"
    mkdir -p "${TEST_DIR}"

    # clevis 包自带 /usr/bin/clevis 与 clevis-luks-*，tang 由 tang 包提供。
    # DNF_INSTALL 的 255 表示"包不存在"，这里必须判红并写出包名：tang 缺失是产品缺口，
    # 不是环境问题，静默跳过会让整个绑定能力长期无人跟踪。
    clevis_rc=0
    (DNF_INSTALL "clevis") || clevis_rc=$?
    if [ "${clevis_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL \"clevis\" 未成功 (期望 rc=0, 实测 rc=${clevis_rc}); 包名 clevis"
        exit 1
    fi
    tang_rc=0
    (DNF_INSTALL "tang" 2) || tang_rc=$?
    if [ "${tang_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL \"tang\" (node 2) 未成功 (期望 rc=0, 实测 rc=${tang_rc}); 包名 tang 在 openRuyi 仓库中取不到, clevis 的 tang pin 无法验证"
        exit 1
    fi
    PKGS_INSTALLED=1

    local tool missing=""
    for tool in clevis cryptsetup losetup; do
        command -v "${tool}" >/dev/null 2>&1 || { missing="${tool}"; break; }
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "前置校验失败: 本机 ${missing} 缺失 (期望 clevis/cryptsetup/util-linux 提供, 实测 command -v ${missing} 为空)"
        exit 1
    fi
    if ! command -v clevis-luks-bind >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: clevis-luks-bind 不存在 (期望 clevis 包提供, 实测 command -v clevis-luks-bind 为空)"
        exit 1
    fi
    P_SSH_CMD --node 2 --cmd "command -v tangd" >"${TEST_DIR}/tangd.out" 2>&1
    tangd_rc=$?
    if [ "${tangd_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: node2 上 tangd 不存在 (期望 tang 包提供 /usr/bin/tangd, 实测 rc=${tangd_rc}); 输出: $(tr '\n' ' ' <"${TEST_DIR}/tangd.out" | head -c 400)"
        exit 1
    fi

    truncate -s 64M "${IMG}"
    truncate_rc=$?
    if [ "${truncate_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 创建 64M 镜像文件失败 (期望 truncate -s 64M 成功, 实测 rc=${truncate_rc})"
        exit 1
    fi
    printf '%s' "RuyiClevis@2026" >"${KEY}"
    chmod 600 "${KEY}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    LOOP=$(losetup --show -f "${IMG}" 2>"${TEST_DIR}/losetup.err")
    losetup_rc=$?
    test "${losetup_rc}" -eq 0 && [ -n "${LOOP}" ] && test -b "${LOOP}"
    CHECK_RESULT $? 0 0 "losetup 应成功并返回块设备 (期望 rc=0 且设备存在, 实测 rc=${losetup_rc} device='${LOOP}'), stderr='$(tr '\n' ' ' <"${TEST_DIR}/losetup.err" | head -c 300)'"

    cryptsetup luksFormat --type luks2 --batch-mode --key-file "${KEY}" "${LOOP}" >"${TEST_DIR}/format.log" 2>&1
    format_rc=$?
    CHECK_RESULT "${format_rc}" 0 0 "cryptsetup luksFormat 期望 rc=0, 实测 rc=${format_rc}: $(tr '\n' ' ' <"${TEST_DIR}/format.log" | head -c 600)"

    # tang 服务端（node2）。tang 用 socket 激活，起 tangd.socket 即可监听 80 端口。
    TANG_STARTED=1
    P_SSH_CMD --node 2 --cmd "systemctl enable --now tangd.socket && systemctl is-active tangd.socket" >"${TEST_DIR}/tangd-start.out" 2>&1
    tang_start_rc=$?
    LOG_INFO "node2 tangd.socket start rc=${tang_start_rc}: $(tr '\n' ' ' <"${TEST_DIR}/tangd-start.out" | head -c 400)"
    CHECK_RESULT "${tang_start_rc}" 0 0 "node2 起 tangd.socket 期望成功 (期望 rc=0 且 is-active 输出 active, 实测 rc=${tang_start_rc}): $(tr '\n' ' ' <"${TEST_DIR}/tangd-start.out" | head -c 600)"

    # 绑定：-y 自动确认，-k 用已有密钥槽的口令文件，避免交互式提问。
    timeout 300 clevis luks bind -y -k "${KEY}" -d "${LOOP}" tang "{\"url\":\"http://${NODE2_IPV4}\"}" >"${TEST_DIR}/bind.log" 2>&1
    bind_rc=$?
    CHECK_RESULT "${bind_rc}" 0 0 "clevis luks bind 期望 rc=0, 实测 rc=${bind_rc}: $(tr '\n' ' ' <"${TEST_DIR}/bind.log" | head -c 800)"

    # 正对照：绑定必须真的落成 tang 类型的 LUKS token，而不是命令返回 0 但什么都没写。
    clevis luks list -d "${LOOP}" >"${TEST_DIR}/list.out" 2>&1
    list_rc=$?
    test "${list_rc}" -eq 0 && grep -q 'tang' "${TEST_DIR}/list.out"
    CHECK_RESULT $? 0 0 "clevis luks list 期望成功且列出 tang token (期望 rc=0 且含 'tang', 实测 rc=${list_rc}): $(tr '\n' ' ' <"${TEST_DIR}/list.out" | head -c 600)"

    tokens=$(cryptsetup luksDump "${LOOP}" 2>/dev/null | grep -cE '^[[:space:]]*[0-9]+: clevis')
    LOG_INFO "luksDump token 数=${tokens} clevis luks list: $(tr '\n' ' ' <"${TEST_DIR}/list.out" | head -c 400)"

    # 解封：用 clevis 自己从 tang 取密钥解封并建映射，证明网络解封链路真的可用。
    timeout 300 clevis luks unlock -d "${LOOP}" -n "${MAPPER}" >"${TEST_DIR}/unlock.log" 2>&1
    unlock_rc=$?
    test "${unlock_rc}" -eq 0 && test -b "/dev/mapper/${MAPPER}"
    CHECK_RESULT $? 0 0 "clevis luks unlock 期望成功并出现 /dev/mapper/${MAPPER} (期望 rc=0, 实测 rc=${unlock_rc}): $(tr '\n' ' ' <"${TEST_DIR}/unlock.log" | head -c 800)"

    cryptsetup close "${MAPPER}" >"${TEST_DIR}/close.log" 2>&1
    close_rc=$?
    test "${close_rc}" -eq 0 && [ ! -e "/dev/mapper/${MAPPER}" ]
    CHECK_RESULT $? 0 0 "cryptsetup close 期望成功且映射消失 (期望 rc=0, 实测 rc=${close_rc}): $(tr '\n' ' ' <"${TEST_DIR}/close.log" | head -c 400)"

    LOG_INFO "clevis+tang 绑定与网络解封完成: tang=http://${NODE2_IPV4}, token 数=${tokens}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ "${TANG_STARTED}" = "1" ] && [ -n "${NODE2_IPV4:-}" ]; then
        P_SSH_CMD --node 2 --cmd "systemctl disable --now tangd.socket" >/dev/null 2>&1 ||
            LOG_WARN "post_test: node2 停 tangd.socket 失败 (残留服务, 需人工处理)"
    fi
    if [ -e "/dev/mapper/${MAPPER}" ]; then
        cryptsetup close "${MAPPER}" || LOG_WARN "post_test: cryptsetup close ${MAPPER} 失败 (残留映射, 需人工处理)"
    fi
    if [ -n "${LOOP}" ] && [ -b "${LOOP}" ]; then
        losetup -d "${LOOP}" || LOG_WARN "post_test: losetup -d ${LOOP} 失败 (残留 loop, 需人工处理)"
    fi
    rm -f "${IMG}" "${KEY}"
    rm -rf "${TEST_DIR}" "${TEST_DIR}.reach.out"
    # 两台机器都回滚（node 0 = 全部节点）：tang 装在 node2，clevis 装在 node1。
    # 单机跳过（255）时从未装包，此时不碰节点清单，避免在无 env 配置的环境里报错。
    if [ "${PKGS_INSTALLED}" = "1" ]; then
        DNF_REMOVE 0 "clevis tang"
    fi
    LOG_INFO "End to restore the test environment."
}

main "$@"
