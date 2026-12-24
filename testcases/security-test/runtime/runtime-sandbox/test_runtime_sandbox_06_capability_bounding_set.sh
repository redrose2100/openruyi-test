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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: sshd's capability bounding set and its file capabilities exclude CAP_SYS_ADMIN
# @TC        :   TC-SEC-RS-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_runtime_sandbox_06_capability_bounding_set"
SSHD_BIN=""
# CAP_SYS_ADMIN 在内核 capability 编号里是 21（bit 21）。
CAP_SYS_ADMIN_BIT=21

# 判据（取生效值，不读 unit 文件文本）：
#   A `systemctl show -p CapabilityBoundingSet --value sshd.service`：该属性是多值属性，
#     systemd 通常输出空格分隔的 capability 名（部分版本输出 16 进制掩码）。名字形态
#     必须逐词切分后逐项比对，cap_sys_admin 不得出现；掩码形态 bit21 必须为 0；
#     属性为空 = unit 没有收窄，systemd 默认给全量 capability 集合（含 CAP_SYS_ADMIN），
#     按"未收窄"判红。取不到任何 cap_ 词且不是掩码时按 unparsed 判红（不当跳过、也不
#     当"未收窄"通过）。服务正在跑时同时打印 /proc/<pid>/status 的 CapBnd 作为旁证。
#   B `/usr/sbin/sshd` 的文件能力（getcap）不得含 cap_sys_admin；sshd 不需要它。
# 两条都成立才算通过（本用例的检查点是"CAP_SYS_ADMIN 不被 sshd 持有"）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 unit 属性与文件能力 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! timeout 30 systemctl cat sshd.service >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "openssh-server") || install_rc=$?
        LOG_WARN "sshd.service 不存在, 尝试安装 openssh-server (rc=${install_rc})"
    fi
    if ! timeout 30 systemctl cat sshd.service >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: sshd.service 不存在 (期望 openssh-server 提供, 实测 systemctl cat 失败); dnf list --available openssh-server: $(timeout 60 dnf list --available openssh-server 2>&1 | tail -n 5 | tr '\n' '|')"
        exit 1
    fi

    # 路径从 rpm -ql 取（§5 规则 7），不写死 %{_libdir}/包内路径形态。
    SSHD_BIN=$(timeout 30 rpm -ql openssh-server 2>/dev/null | grep -E '/(sbin|bin)/sshd$' | head -n 1)
    if [ -z "${SSHD_BIN}" ] || [ ! -x "${SSHD_BIN}" ]; then
        SSHD_BIN=$(command -v sshd 2>/dev/null)
    fi
    if [ -z "${SSHD_BIN}" ] || [ ! -x "${SSHD_BIN}" ]; then
        LOG_ERROR "前置缺失: 找不到 sshd 二进制 (期望 rpm -ql openssh-server 含 /sbin/sshd 或 command -v sshd 非空, 实测 '${SSHD_BIN}'); rpm -q --whatprovides sshd: $(timeout 30 rpm -q --whatprovides sshd 2>&1 | tr '\n' '|')"
        exit 1
    fi
    if ! command -v getcap >/dev/null 2>&1; then
        install_rc=0
        # getcap 在 libcap-progs 包里（libcap 只有库与头文件，不含该二进制）。
        (DNF_INSTALL "libcap-progs") || install_rc=$?
        if ! command -v getcap >/dev/null 2>&1; then
            LOG_ERROR "前置缺失: getcap 不可用 (期望 libcap-progs 提供, DNF_INSTALL rc=${install_rc}); dnf list --available libcap-progs: $(timeout 60 dnf list --available libcap-progs 2>&1 | tail -n 5 | tr '\n' '|')"
            exit 1
        fi
    fi
    LOG_INFO "getcap: $(command -v getcap) $(timeout 10 getcap -v / 2>&1 | head -n 1)"
    LOG_INFO "sshd binary: ${SSHD_BIN}"
    LOG_INFO "End to prepare the test environment."
}

# 把 systemd 的 capability 掩码（16 进制串）转成十进制，失败输出空串。
function mask_to_dec() {
    local raw=$1
    raw=${raw#0x}
    raw=${raw#0X}
    raw=$(printf '%s' "${raw}" | tr 'A-F' 'a-f' | tr -d '[:space:]')
    case "${raw}" in
        '' | *[!0-9a-f]*) printf '' ;;
        *) printf '%s' "$((16#${raw}))" ;;
    esac
}

function run_test() {
    LOG_INFO "Start to run test."

    # CapabilityBoundingSet 是多值属性：systemd 通常输出空格分隔的 capability 名（部分
    # 版本输出 16 进制掩码）。绝不能先 tr -d '[:space:]' 再整体当掩码解析——那会把
    # "cap_chown cap_dac_override ..." 粘成 cap_chowncap_dac_override…，合法输出被误判
    # 成解析失败（243 轮假红）。原文留作证据，掩码分支单独用去空白后的串。
    show_out=$(timeout 30 systemctl show -p CapabilityBoundingSet --value sshd.service 2>"${TEST_DIR}/show.err")
    show_rc=$?
    bound_mask=$(printf '%s' "${show_out}" | tr -d '[:space:]')
    bound_text=$(printf '%s' "${show_out}" | tr '\n' '|')
    # 先按 cap_ 词全量切词；若输出本身已粘连（…cap_fowner cap_chown 缺失分隔符），
    # 再在第二个及之后的 cap_ 前插入换行二次切分。
    cap_list=$(printf '%s\n' "${show_out}" | grep -o 'cap_[a-z_]\+' | sed 's/cap_/\ncap_/g' | grep '^cap_')
    cap_count=$(printf '%s\n' "${cap_list}" | grep -c '^cap_')
    main_pid=$(timeout 30 systemctl show -p MainPID --value sshd.service 2>/dev/null | tr -d '[:space:]')
    case "${main_pid}" in
        '' | *[!0-9]*) main_pid=0 ;;
    esac
    proc_bnd=""
    if [ "${main_pid}" -gt 0 ] && [ -r "/proc/${main_pid}/status" ]; then
        proc_bnd=$(timeout 10 awk '$1 == "CapBnd:" { print $2; exit }' "/proc/${main_pid}/status" 2>/dev/null)
    fi

    has_admin=0
    if [ "${cap_count}" -gt 0 ]; then
        # 名字形态：逐项比对，不拼串。
        if printf '%s\n' "${cap_list}" | grep -qx 'cap_sys_admin'; then
            has_admin=1
            bound_desc="names(count=${cap_count},cap_sys_admin=present)"
        else
            bound_desc="names(count=${cap_count},cap_sys_admin=absent)"
        fi
    elif [ -z "${bound_mask}" ] && [ "${show_rc}" -eq 0 ]; then
        # 属性为空：unit 未配置 CapabilityBoundingSet，systemd 默认全量集合（含 CAP_SYS_ADMIN）。
        has_admin=1
        bound_desc="unset(systemd 默认全量, 含 CAP_SYS_ADMIN)"
    else
        bound_dec=$(mask_to_dec "${bound_mask}")
        if [ -z "${bound_dec}" ]; then
            # 取不到任何 cap_ 词且不是掩码：判红并落原文，不当"未收窄"通过、不跳过。
            LOG_ERROR "取值失败: CapabilityBoundingSet 无 cap_ 词也不是 16 进制掩码: unparsed=$(printf '%.120s' "${bound_text}"); systemctl rc=${show_rc} stderr: $(tr '\n' '|' <"${TEST_DIR}/show.err" | head -c 300)"
            has_admin=1
            bound_desc="unparsed:$(printf '%.120s' "${bound_text}")"
        else
            if (( (bound_dec >> CAP_SYS_ADMIN_BIT) & 1 )); then
                has_admin=1
            fi
            bound_desc="0x${bound_mask}(bit21=$(( (bound_dec >> CAP_SYS_ADMIN_BIT) & 1 )))"
        fi
    fi
    LOG_INFO "CapabilityBoundingSet(raw)='${bound_text}' -> ${bound_desc}; MainPID=${main_pid} /proc 侧 CapBnd='${proc_bnd:-<unavailable>}'"

    file_caps=$(timeout 20 getcap "${SSHD_BIN}" 2>&1 | tr '\n' '|')
    LOG_INFO "getcap ${SSHD_BIN}: '${file_caps}'"
    if printf '%s' "${file_caps}" | tr 'A-Z' 'a-z' | grep -q 'cap_sys_admin'; then
        has_admin=1
        LOG_ERROR "文件能力超权: ${SSHD_BIN} 带 cap_sys_admin (期望 sshd 不需要该能力); getcap 原文='${file_caps}'"
    fi

    if [ "${has_admin}" -ne 0 ]; then
        LOG_ERROR "CAP_SYS_ADMIN 未收窄: bounding=${bound_desc}; unit 属性原文: $(timeout 30 systemctl show -p CapabilityBoundingSet -p AmbientCapabilities --value sshd.service 2>/dev/null | tr '\n' '|'); 运行进程 CapBnd='${proc_bnd:-<unavailable>}'"
    fi

    [ "${has_admin}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=sshd 的 CAP_SYS_ADMIN expected 不在 CapabilityBoundingSet 也不在文件能力里 actual bounding=${bound_desc} getcap='${file_caps}' proc_CapBnd='${proc_bnd:-<unavailable>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
