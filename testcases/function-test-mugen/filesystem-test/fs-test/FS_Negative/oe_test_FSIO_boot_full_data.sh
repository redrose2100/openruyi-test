#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   @meitingli
#@Contact   	:   bubble_mt@outlook.com
#@Date      	:   2021-01-13
#@License   	:   Mulan PSL v2
#@Desc      	:   Inject data full on /boot
#####################################

source ${OET_PATH}/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 本用例的前提是 /boot 是独立文件系统；回到根文件系统上时灌满的是 /，
    # 会破坏被测机且不是用例本意。非独立 /boot 属不可构造环境，按框架约定
    # 以 255 跳过，不做破坏性写入。
    boot_fs=$(df --output=target /boot 2>/dev/null | tail -1 | tr -d ' ')
    if [ "${boot_fs}" != "/boot" ]; then
        LOG_INFO "/boot is not a separate filesystem (target='${boot_fs:-unknown}'), skip the full-/boot injection"
        exit 255
    fi
    # 若上一轮在本机 /boot 留下大文件，本轮首个"未满"断言会直接假红，
    # 因此先判使用率；>=90% 视为环境污染，打现场后退出。
    use_pct=$(df --output=pcent /boot | tail -1 | tr -d ' %')
    if [ "${use_pct}" -ge 90 ]; then
        LOG_ERROR "previous run left /boot nearly full: ${use_pct}% used"
        df -h /boot
        ls -la /boot | head -30
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # 本用例会把 /boot 灌到 100%；清理由框架的 EXIT trap 调 post_test 完成。
    # 用例内再写 trap EXIT 会覆盖 handle_signal，post_test 反而不执行
    # （173 里本用例就是被上一轮残留判红的）。

    LOG_INFO "Start to run before inject."
    echo "test" > /boot/testFile1 && grep -q "test" /boot/testFile1 >/dev/null
    CHECK_RESULT $? 0 0 "Read or write file failed befor injection."
    # df -T 不带路径时只列挂载点；/boot 不是独立分区时根本没有一条含 /boot 的行，
    # 管道空输出会让 grep -v 返回 1，把"未满"误判成"已满"。直接查 /boot 所在的
    # 文件系统并按 Use% 数值判断，独立分区与根分区上的 /boot 都成立。
    df -T /boot | awk 'NR==2 {print $6}' | grep -v "100%"
    CHECK_RESULT $? 0 0 "The device is fulled."
    LOG_INFO "End to run before inject."
    LOG_INFO "Start to run inject."
    # 原来把 df 的 Use%（如 45%）当成 dd 的 bs/count，dd 直接报非法参数。
    # 本用例的判据是"设备真的满"，所以按可用块数多写 1M 直到 ENOSPC；
    # ENOSPC 是期望结果，其它 dd 失败才判红。
    avail_kb=$(df --output=avail /boot | tail -1 | tr -d ' ')
    fill_mb=$(( avail_kb / 1024 + 1 ))
    dd_err=/tmp/boot_fill_dd.err
    dd if=/dev/zero of=/boot/test_fullfile bs=1M count=${fill_mb} 2>"${dd_err}"
    dd_rc=$?
    if [ ${dd_rc} -ne 0 ] && ! grep -qi "no space left on device" "${dd_err}"; then
        LOG_ERROR "dd failed for a reason other than a full device: $(cat "${dd_err}")"
        CHECK_RESULT 1 0 0 "filling /boot failed for an unexpected reason"
    fi
    LOG_INFO "dd exit=${dd_rc}, stderr=$(cat "${dd_err}")"
    df -T /boot | awk 'NR==2 {print $6}' | grep "100%"
    CHECK_RESULT $? 0 0 "The device isn't full but cannot write data."
    # 不再用 cp 判"写不进去"：root 在 ext4 上仍可使用保留块，cp 成功并不代表
    # 设备没满；上面的 dd 已经收到 ENOSPC，df 也显示 100%，判据已经足够。
    LOG_INFO "End to run inject."
    LOG_INFO "Start to run after revert inject."
    rm -f /boot/test_fullfile
    echo "test" > /boot/testFile3 && grep -q "test" /boot/testFile3
    CHECK_RESULT $? 0 0 "Read or write file failed befor injection."
    df -T /boot | awk 'NR==2 {print $6}' | grep -v "100%"
    CHECK_RESULT $? 0 0 "The device is fulled."
    LOG_INFO "End to run after revert inject."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf /boot/testFile1 /boot/testFile2 /boot/testFile3 /boot/test_fullfile /boot/test_fullfile2
    cd -
    LOG_INFO "End to restore the test environment."
}

main "$@"

