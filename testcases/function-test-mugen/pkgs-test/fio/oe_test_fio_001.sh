#!/usr/bin/bash

# Copyright (c) 2022 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   duanxuemin
# @Contact   :   duanxuemin_job@163.com
# @Date      :   2020-04-09
# @License   :   Mulan PSL v2
# @Desc      :   fio command test
# ############################################

# shellcheck disable=SC1091,SC2154,SC2034
source "${OET_PATH}"/libs/locallibs/common_lib.sh

# fio-dedupe 的测试对象改为自建 1G loop 设备：不再依赖 mugen 注入的
# ${local_disk}，但 suite2cases/fio.json 的 add disk 元数据保持不变（其他
# fio 用例仍在使用）。尺寸取 1G 是给 fio-dedupe -d 3 预留样本量，不是性能
# 调参：256M 可能不足以让 dedupe 找到足够的重复块/差异块。
loop_img="/tmp/fio_001_dedupe_1G.img"
loop_dev=""
dedupe_t_dump=""
dedupe_d_dump=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment!"
    EXECUTE_T="15m"
    DNF_INSTALL "fio libaio-devel"
    test -f test.txt || touch test.txt
    dd if=/dev/zero of="${loop_img}" bs=1M count=1024 status=none
    loop_dev=$(losetup -f --show "${loop_img}")
    if [ -z "${loop_dev}" ] || [ ! -b "${loop_dev}" ]; then
        LOG_ERROR "failed to attach 1G loop device (${loop_img}) for fio-dedupe"
        exit 1
    fi
    LOG_INFO "Attached fio-dedupe test device: ${loop_dev} (1G loop over ${loop_img})"
    LOG_INFO "End to prepare the test environment!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase!"
    fio-genzipf -t normal | grep "Generating Normal distribution"
    CHECK_RESULT $? 0 0 "fio-genzipf -t option failed"
    fio-genzipf -i zipf theta | grep "Generating Zipf distribution"
    CHECK_RESULT $? 0 0 "Generating Zipf distribution option failed"
    fio-genzipf -i zipf theta -o 2 | grep "block_size"
    CHECK_RESULT $? 0 0 "fio-genzipf -i zipf theta -o option failed"
    # 该行会按块粒度输出完整分布表（2 GiB / 4096 ≈ 52 万行），历史日志 33.2 万行 / 3.2MB。
    # 重定向到临时文件后只回放尾部 200KB；断言仍是原命令的返回码。
    zipf_dump=$(mktemp)
    fio-genzipf -i zipf theta -g 2 -o 2 -c >"${zipf_dump}" 2>&1; zipf_rc=$?
    zipf_bytes=$(wc -c <"${zipf_dump}")
    tail -c 200000 "${zipf_dump}"
    [ "${zipf_bytes}" -gt 200000 ] && LOG_INFO "[truncated: original ${zipf_bytes} bytes]"
    CHECK_RESULT "${zipf_rc}" 0 0 "fio-genzipf -i zipf theta -o 2 -c failed "
    fio-genzipf -g 2 | grep "2 GiB size and 4096 block_size"
    CHECK_RESULT $? 0 0 "fio-genzipf -g option failed"
    # fio-genzipf -p 会逐块输出百分比分布表，实测 1800s 内未结束并被框架 SIGKILL，
    # 结果退化成无信息的 "failed to execute the case."。用 timeout 限时，超时时
    # 明确 LOG_ERROR 并让 CHECK_RESULT 失败；输出同样只回放尾部 200KB。
    zipf_p_dump=$(mktemp)
    timeout 300 fio-genzipf -p 2 >"${zipf_p_dump}" 2>&1; zipf_p_rc=$?
    zipf_p_bytes=$(wc -c <"${zipf_p_dump}")
    tail -c 200000 "${zipf_p_dump}"
    [ "${zipf_p_bytes}" -gt 200000 ] && LOG_INFO "[truncated: original ${zipf_p_bytes} bytes]"
    grep -q "Total" "${zipf_p_dump}"
    zipf_p_grep_rc=$?
    if [ "${zipf_p_rc}" -eq 124 ]; then
        LOG_ERROR "fio-genzipf -p 2 timed out after 300s, 超时被打断 before completion"
        CHECK_RESULT 124 0 0 "fio-genzipf -p 2 timed out after 300s"
    else
        CHECK_RESULT "${zipf_p_grep_rc}" 0 0 "fio-genzipf -p option failed"
    fi
    rm -f "${zipf_dump}" "${zipf_p_dump}"
    fio-genzipf -b 40000 | grep "Generating Zipf distribution"
    CHECK_RESULT $? 0 0 "fio-genzipf -b option failed"
    fio-verify-state test.txt | grep "Version"
    CHECK_RESULT $? 0 0 " fio-verify-state option failed"
    # 原 `| grep` 形态在 fio-dedupe 崩溃但已打印首行时会假绿（grep 成功即 $?=0），
    # 改为 rc 与输出双判；失败时把 dump 尾部打进日志。
    dedupe_t_dump=$(mktemp)
    fio-dedupe -t 3 "${loop_dev}" >"${dedupe_t_dump}" 2>&1; dedupe_t_rc=$?
    CHECK_RESULT "${dedupe_t_rc}" 0 0 "fio-dedupe -t 3 exited non-zero"
    grep -q "Will check <${loop_dev}>" "${dedupe_t_dump}"; dedupe_t_grep_rc=$?
    if [ "${dedupe_t_rc}" -ne 0 ] || [ "${dedupe_t_grep_rc}" -ne 0 ]; then
        tail -c 20000 "${dedupe_t_dump}"
    fi
    CHECK_RESULT "${dedupe_t_grep_rc}" 0 0 "fio-dedupe -t 3 did not print the expected target"
    dedupe_d_dump=$(mktemp)
    fio-dedupe -d 3 "${loop_dev}" >"${dedupe_d_dump}" 2>&1; dedupe_d_rc=$?
    CHECK_RESULT "${dedupe_d_rc}" 0 0 "fio-dedupe -d 3 exited non-zero"
    grep -q "Will check <${loop_dev}>" "${dedupe_d_dump}"; dedupe_d_grep_rc=$?
    if [ "${dedupe_d_rc}" -ne 0 ] || [ "${dedupe_d_grep_rc}" -ne 0 ]; then
        tail -c 20000 "${dedupe_d_dump}"
    fi
    CHECK_RESULT "${dedupe_d_grep_rc}" 0 0 "fio-dedupe -d 3 did not print the expected target"
    LOG_INFO "End of testcase execution!"
}


function post_test() {
    LOG_INFO "Start environment cleanup."
    # pre_test 在 loop 建立前失败时 loop_dev 为空，必须挡住 losetup -d ""，
    # 否则会误操作；|| true 只放在整条命令末尾，避免清理把用例判失败。
    [ -n "${loop_dev}" ] && losetup -d "${loop_dev}" || true
    rm -f "${loop_img}" test.txt "${dedupe_t_dump}" "${dedupe_d_dump}" || true
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main "$@"
