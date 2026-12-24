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
# @Desc      :   Security test: rpm -K passes (digests + signatures) on 100 equally sampled packages
# @TC        :   TC-SEC-SC-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

# 100 个包要 dnf download 到本地再 rpm -K，riscv64 上给足 300 秒。
EXECUTE_T=300
TEST_DIR="/tmp/security_supply_chain_03_rpm_k"
ALL_PKGS="${TEST_DIR}/all-names.txt"
SAMPLE="${TEST_DIR}/sample-100.txt"
RPM_DIR="${TEST_DIR}/rpms"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}" "${RPM_DIR}"
    supply_require_rpm

    timeout 60 rpm -qa --qf '%{NAME}\n' | sort -u >"${ALL_PKGS}"
    total=$(wc -l <"${ALL_PKGS}")
    if [ "${total}" -lt 1 ]; then
        LOG_ERROR "前置校验失败: rpmdb 里取不到包名 (期望 rpm -qa --qf '%{NAME}' 非空, 实测 0 行)"
        exit 1
    fi
    supply_sample_to_file 100 "${ALL_PKGS}" "${SAMPLE}"
    LOG_INFO "取样规则: rpm -qa --qf '%{NAME}' | sort -u 后等距取 (NR-1)%step==0 (step = ${total}/100 向下取整, 最少 1), 共 $(wc -l <"${SAMPLE}") 个"

    download_rc=0
    # --skip-unavailable: 镜像 rpmdb 里的包名未必都在已启用仓库里（如 libpkgconf7），
    # 缺包不应让整批 download 失败；缺的那些在 run_test 里按 not_downloaded 单独计数。
    supply_download_pkgs "${RPM_DIR}" "${SAMPLE}" "${TEST_DIR}/dnf-download.log" --skip-unavailable || download_rc=$?
    landed=$(find "${RPM_DIR}" -maxdepth 1 -name '*.rpm' | wc -l)
    LOG_INFO "dnf download 退出码: ${download_rc}, 落地 ${landed} 个 rpm 文件"
    if [ "${download_rc}" -ne 0 ]; then
        # 下载失败是环境/仓库可用性问题（repodata 滞后时会 404），不是"签名没问题"，
        # 所以要走判定路径判红，失败消息里带 dnf 的原文。
        LOG_WARN "dnf download 未成功, 失败信息: $(tail -n 5 "${TEST_DIR}/dnf-download.log" | tr '\n' ' ' | head -c 400)"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sampled=$(wc -l <"${SAMPLE}")
    landed=$(find "${RPM_DIR}" -maxdepth 1 -name '*.rpm' | wc -l)
    # 一个都没落地时 rpm -K 没有可检对象；此时 0/100 不能被读成"未签名"，
    # 直接按 download_failed_all 判红，并明确说明 rpm -K 未执行。
    if [ "${landed}" -eq 0 ]; then
        echo "object=rpm-K(sample=${sampled}) expected=digests+signatures-OK-for-all actual-downloaded=0 verified=0 not_downloaded=${sampled} verdict=download_failed_all" \
            >"${TEST_DIR}/evidence.log"
        CHECK_RESULT 1 0 0 "download_failed_all: 抽样 ${sampled} 个包, dnf download 落地 0 个 rpm 文件 (rc=${download_rc:-?}), 未执行 rpm -K; dnf download 尾部: $(tail -n 5 "${TEST_DIR}/dnf-download.log" 2>/dev/null | tr '\n' ' ' | head -c 400)"
        LOG_INFO "End to run test."
        return 0
    fi

    signed_ok=0
    not_downloaded=""
    not_downloaded_count=0
    digest_only_list=""
    digest_only_count=0
    bad_list=""
    bad_count=0
    while read -r name; do
        [ -n "${name}" ] || continue
        rpmfile=$(find "${RPM_DIR}" -maxdepth 1 -name "${name}-[0-9]*.rpm" | head -n 1)
        if [ -z "${rpmfile}" ]; then
            not_downloaded="${not_downloaded} ${name}"
            not_downloaded_count=$((not_downloaded_count + 1))
            continue
        fi
        timeout 60 rpm -K "${rpmfile}" >"${TEST_DIR}/rpm-k.out" 2>&1
        # rpm -K 的通过形态是 "digests signatures OK"；只有 digests OK 说明包未签名。
        class=$(supply_rpm_k_class "${TEST_DIR}/rpm-k.out")
        case "${class}" in
        digests+signatures) signed_ok=$((signed_ok + 1)) ;;
        digests-only)
            digest_only_list="${digest_only_list} ${name}"
            digest_only_count=$((digest_only_count + 1))
            ;;
        *)
            bad_list="${bad_list} ${name}(${class}: $(tr '\n' ' ' <"${TEST_DIR}/rpm-k.out" | head -c 120))"
            bad_count=$((bad_count + 1))
            ;;
        esac
    done <"${SAMPLE}"

    verified=$((signed_ok + digest_only_count + bad_count))
    LOG_INFO "rpm -K 桶计数: sample=${sampled} downloaded=${landed} verified=${verified} not_downloaded=${not_downloaded_count} signed_ok=${signed_ok} digest_only=${digest_only_count} bad=${bad_count}"
    LOG_INFO "not_downloaded 全量清单:${not_downloaded:- <none>}"
    LOG_INFO "digest_only 清单:${digest_only_list:- <none>}; bad 清单:${bad_list:- <none>}"

    # verdict 只取五个值: pass / bad-rpm-k / unsigned-digest-only / download_failed_all / insufficient_sample。
    # 先判"能验多少"再判"验出来什么"：样本不足时签名结论不成立，不能拿 3/100 当 PASS。
    # 充分性两条（与签名结论分开命名）: verified >= 50；not_downloaded * 10 <= sampled。
    # 恒等式: verified + not_downloaded_count == sampled，不成立说明分类口径本身失效。
    result=0
    verdict="pass"
    shortfall=""
    if [ "${sampled}" -ge 1 ] && [ "${not_downloaded_count}" -eq "${sampled}" ]; then
        result=1
        verdict="download_failed_all"
        shortfall="抽样 ${sampled} 个包全部未落地"
    elif [ "$((verified + not_downloaded_count))" -ne "${sampled}" ]; then
        result=1
        verdict="insufficient_sample"
        shortfall="样本分类恒等式不成立: verified(${verified}) + not_downloaded(${not_downloaded_count}) != sampled(${sampled})"
    elif [ "${verified}" -lt 50 ]; then
        result=1
        verdict="insufficient_sample"
        shortfall="verified=${verified} 低于绝对下限 50"
    elif [ "$((not_downloaded_count * 10))" -gt "${sampled}" ]; then
        result=1
        verdict="insufficient_sample"
        shortfall="not_downloaded=${not_downloaded_count}, ${not_downloaded_count}*10 > sampled=${sampled} (缺包超过 10%)"
    elif [ "${bad_count}" -gt 0 ]; then
        result=1
        verdict="bad-rpm-k"
    elif [ "${digest_only_count}" -gt 0 ]; then
        result=1
        verdict="unsigned-digest-only"
    fi
    if [ "${verdict}" = "insufficient_sample" ]; then
        shortfall="${shortfall}; 不是签名问题，是可验证样本不足 (verified=${verified} 需 >=50; not_downloaded=${not_downloaded_count} 需 *10 <= sampled=${sampled})"
    fi

    echo "object=rpm-K(sample=${sampled}) expected=digests+signatures-OK-for-all actual-downloaded=${landed} verified=${verified} not_downloaded=${not_downloaded_count} signed_ok=${signed_ok} digest_only=${digest_only_count} bad=${bad_count} verdict=${verdict} sufficiency='verified>=50 && not_downloaded*10<=sampled' not_downloaded_list='${not_downloaded}' digest_only_list='${digest_only_list}' bad_list='${bad_list}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望抽样 ${sampled} 个包 rpm -K 全部 'digests signatures OK', 实测 downloaded=${landed} verified=${verified} (signed_ok=${signed_ok} + digest_only=${digest_only_count} + bad=${bad_count}) not_downloaded=${not_downloaded_count} (充分性: verified>=50 且 not_downloaded*10<=sampled); 判定=${verdict}${shortfall:+; ${shortfall}}; not_downloaded 全量:'${not_downloaded:- <none>}', digest_only:'${digest_only_list:- <none>}', bad:'${bad_list:- <none>}'; dnf download 尾部: $(tail -n 3 "${TEST_DIR}/dnf-download.log" 2>/dev/null | tr '\n' ' ' | head -c 300)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
