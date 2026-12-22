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
# @Desc      :   Security test: oscap completes an evaluation of the openRuyi `standard` profile
# @TC        :   TC-SEC-OSC-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 实测：openRuyi 26.11 riscv64（qemu 模拟）上 standard profile 共 256 条规则，
# 单次 oscap xccdf eval 约 960 秒，整例约 1000 秒；这里留 2 倍以上余量。
EXECUTE_T=2400
TEST_DIR="/tmp/security_openscap_01_standard_profile"
RESULTS="${TEST_DIR}/results.xml"
REPORT="${TEST_DIR}/report.html"
PROFILE="standard"

# 只认 openRuyi 自己的 datastream：scap-security-guide 的 2000-add-support-for-openRuyi.patch
# 新增了 openruyi 产品，产物固定为 <datadir>/xml/scap/ssg/content/ssg-openruyi-ds.xml。
# 同目录下的 ssg-ubuntu2404-ds.xml / ssg-rhel9-ds.xml 是别的产品，跑它们等于测别人的策略。
DS="/usr/share/xml/scap/ssg/content/ssg-openruyi-ds.xml"
DS_DIR="/usr/share/xml/scap/ssg/content"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    # 子 shell 归一化 DNF_INSTALL 内部的 255（包不存在）：本用例里包缺失就是前置失败，
    # 不能让它冒成"skipped"，否则缺 openscap 的镜像会静默变成不测。
    install_rc=0
    (DNF_INSTALL "openscap scap-security-guide") || install_rc=$?
    if [ "${install_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: DNF_INSTALL \"openscap scap-security-guide\" 未成功 (期望 rc=0, 实测 rc=${install_rc}); openscap 提供 /usr/bin/oscap, scap-security-guide 提供 openruyi datastream"
        exit 1
    fi

    if ! command -v oscap >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: oscap 命令不存在 (期望 openscap 包提供 /usr/bin/oscap, 实测 command -v oscap 为空)"
        exit 1
    fi

    if [ ! -s "${DS}" ]; then
        LOG_ERROR "前置校验失败: 缺少 openRuyi datastream ${DS} (期望 scap-security-guide 产出该文件, 实测 $(test -e "${DS}" && echo '存在但为空' || echo '不存在')); ${DS_DIR} 实际内容: $(ls -1 "${DS_DIR}" 2>&1 | tr '\n' ' ')"
        exit 1
    fi

    # 产品归属正对照：datastream 必须声明 openRuyi 的 CPE（product.yml 里是
    # cpe:/o:openruyi:openruyi:creek）。只按文件名判断不够——文件被别的产品覆盖时
    # 文件名仍然对，内容是别人的策略。
    if ! grep -q 'cpe:/o:openruyi:openruyi' "${DS}"; then
        LOG_ERROR "前置校验失败: ${DS} 未声明 openRuyi CPE (期望含 'cpe:/o:openruyi:openruyi', 实测 grep 无命中); 该文件不是 openRuyi 产品的 datastream, 不能用来评估本产品基线"
        exit 1
    fi

    oscap info --profiles "${DS}" >"${TEST_DIR}/profiles.txt" 2>"${TEST_DIR}/profiles.err"
    profiles_rc=$?
    if [ "${profiles_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: oscap info --profiles 应成功 (期望 rc=0, 实测 rc=${profiles_rc}), stderr='$(tr '\n' ' ' <"${TEST_DIR}/profiles.err" | head -c 500)'"
        exit 1
    fi
    # oscap info --profiles 的实测输出形如：
    #   xccdf_org.ssgproject.content_profile_standard:Standard System Security Profile for openRuyi
    if ! grep -q "content_profile_${PROFILE}" "${TEST_DIR}/profiles.txt"; then
        LOG_ERROR "前置校验失败: datastream 里没有 ${PROFILE} profile (期望 profiles 列表含 'content_profile_${PROFILE}', 实测: $(tr '\n' ' ' <"${TEST_DIR}/profiles.txt" | head -c 800))"
        exit 1
    fi
    LOG_INFO "datastream profiles: $(tr '\n' ' ' <"${TEST_DIR}/profiles.txt" | head -c 500)"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # oscap 的退出码语义：0 = 全部规则通过；2 = 评估完成但有规则不通过（或 error）；
    # 1 及其它 = 工具自身失败。所以这里的期望值是 0 或 2，不能写成 CHECK_RESULT $? 0 0。
    timeout 2100 oscap xccdf eval --profile "${PROFILE}" \
        --results "${RESULTS}" --report "${REPORT}" "${DS}" \
        >"${TEST_DIR}/oscap.out" 2>"${TEST_DIR}/oscap.err"
    oscap_rc=$?
    LOG_INFO "oscap xccdf eval rc=${oscap_rc} (0=全部通过, 2=有规则不通过)"
    case "${oscap_rc}" in
        0 | 2) oscap_rc_ok=0 ;;
        *) oscap_rc_ok=1 ;;
    esac
    CHECK_RESULT "${oscap_rc_ok}" 0 0 "oscap 期望 rc 为 0 或 2 (2=有规则不通过), 实测 rc=${oscap_rc}; stderr='$(tr '\n' ' ' <"${TEST_DIR}/oscap.err" | head -c 800)'"

    test -s "${RESULTS}"
    CHECK_RESULT $? 0 0 "结果 XML 期望非空, 实测 $(test -s "${RESULTS}" && echo '非空' || echo '不存在或为空'): ${RESULTS}"

    test -s "${REPORT}"
    CHECK_RESULT $? 0 0 "HTML 报告期望非空, 实测 $(test -s "${REPORT}" && echo '非空' || echo '不存在或为空'): ${REPORT}"

    # 每条被评估的规则落成 <rule-result idref="..."><result>STATE</result>。
    # 注意 oscap 1.4.4 输出的属性名是全小写 idref（不是 idRef），按小写比较；
    # idref 与 <result> 也不保证同一行，按行状态机取"最近一次的 idref + 本行 result"。
    awk '
        /<rule-result[[:space:]]/ {
            line = tolower($0)
            if (match(line, /idref="[^"]*"/)) {
                rule = substr($0, RSTART + 7, RLENGTH - 8)
            } else {
                rule = ""
            }
        }
        /<result>/ {
            state = $0
            sub(/.*<result>/, "", state)
            sub(/<\/result>.*/, "", state)
            gsub(/[[:space:]]/, "", state)
            if (state != "") print rule " " state
        }
    ' "${RESULTS}" >"${TEST_DIR}/rule-results.txt"

    total=$(wc -l <"${TEST_DIR}/rule-results.txt")
    passed=$(grep -c ' pass$' "${TEST_DIR}/rule-results.txt" || true)
    failed=$(grep -c ' fail$' "${TEST_DIR}/rule-results.txt" || true)
    errored=$(grep -c ' error$' "${TEST_DIR}/rule-results.txt" || true)
    na=$(grep -c ' notapplicable$' "${TEST_DIR}/rule-results.txt" || true)
    LOG_INFO "oscap_total=${total} oscap_pass=${passed} oscap_fail=${failed} oscap_error=${errored} oscap_notapplicable=${na}"

    # "评估真的完成了"的最低证据：结果里必须真有规则级结果，而不是空文档。
    test "${total}" -gt 0
    CHECK_RESULT $? 0 0 "结果 XML 里期望至少 1 条规则级 <result>, 实测 ${total} 条 (results=${RESULTS})"

    # profile 必须真的选中了能评估的规则；全 notapplicable 说明评的不是本产品基线。
    test $((passed + failed)) -gt 0
    CHECK_RESULT $? 0 0 "期望至少 1 条规则被实际判定 (pass+fail>0), 实测 pass=${passed} fail=${failed} notapplicable=${na}"

    # error 是"工具跑不动"（探查/OVal 执行失败），不是"系统不合规"，必须单独判红，
    # 否则一批 error 会被当成普通不通过混进 fail 统计里。打出前 3 条 error 规则 id 便于定位。
    if [ "${errored}" -ne 0 ]; then
        LOG_ERROR "oscap 评估过程中出现规则 error (工具自身执行失败, 不是系统不合规): ${errored} 条, 前 3 条: $(grep ' error$' "${TEST_DIR}/rule-results.txt" | head -n 3 | awk '{print $1}' | tr '\n' ' ')"
    fi
    test "${errored}" -eq 0
    CHECK_RESULT $? 0 0 "期望 error 规则数 0 (评估完成), 实测 ${errored} 条: $(grep ' error$' "${TEST_DIR}/rule-results.txt" | head -n 3 | awk '{print $1}' | tr '\n' ' ')"

    # 规则不通过不算脚本失败：这是系统状态问题，由 fail 计数进日志供人跟踪。
    LOG_INFO "oscap 评估完成: ${total} 条规则, pass=${passed} fail=${failed} notapplicable=${na}, 报告 ${REPORT}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    # DNF_INSTALL 在子 shell 里跑，这次的安装清单不会回传到父 shell，
    # 所以按包名显式回滚，避免把两个包留在镜像上影响后续用例。
    DNF_REMOVE 1 "openscap scap-security-guide"
    LOG_INFO "End to restore the test environment."
}

main "$@"
