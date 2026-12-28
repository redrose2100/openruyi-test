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
# @License   :   Mulan PSL v2
# @Desc      :   包完整性扇扫 sweep-001 第 17 例：覆盖 17 个包（clang22-analyzer clang22-tools-extra clang23-analyzer clang23-tools-extra clang24 clang24-analyzer clang24-tools-extra clinfo cloop cloud-hypervisor cloud-utils-cloud-localds cloud-utils-ec2metadata cloud-utils-growpart cloud-utils-mount-image-callback cloud-utils-resize-part-image cloud-utils-vcs-run cloud-utils-write-mime-multipart），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 144 项，unit 0 项）；时间预算 300~480s，本例预估 314s
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS=0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pkgsweep_package clang22-analyzer \
        bin:/usr/bin/analyze-build-22 \
        bin:/usr/bin/intercept-build-22 \
        bin:/usr/bin/scan-build-22 \
        bin:/usr/bin/scan-build-py-22 \
        bin:/usr/bin/scan-view-22
    pkgsweep_package clang22-tools-extra \
        bin:/usr/bin/amdgpu-arch-22 \
        bin:/usr/bin/c-index-test-22 \
        bin:/usr/bin/clang-apply-replacements-22 \
        bin:/usr/bin/clang-change-namespace-22 \
        bin:/usr/bin/clang-check-22 \
        bin:/usr/bin/clang-doc-22 \
        bin:/usr/bin/clang-extdef-mapping-22 \
        bin:/usr/bin/clang-format-22 \
        bin:/usr/bin/clang-format-diff-22 \
        bin:/usr/bin/clang-include-cleaner-22 \
        bin:/usr/bin/clang-include-fixer-22 \
        bin:/usr/bin/clang-installapi-22 \
        bin:/usr/bin/clang-linker-wrapper-22 \
        bin:/usr/bin/clang-move-22 \
        bin:/usr/bin/clang-nvlink-wrapper-22 \
        bin:/usr/bin/clang-offload-bundler-22 \
        bin:/usr/bin/clang-offload-packager-22 \
        bin:/usr/bin/clang-query-22 \
        bin:/usr/bin/clang-refactor-22 \
        bin:/usr/bin/clang-reorder-fields-22 \
        bin:/usr/bin/clang-repl-22 \
        bin:/usr/bin/clang-sycl-linker-22 \
        bin:/usr/bin/clang-tidy-22 \
        bin:/usr/bin/clangd-22 \
        bin:/usr/bin/diagtool-22 \
        bin:/usr/bin/find-all-symbols-22 \
        bin:/usr/bin/git-clang-format-22 \
        bin:/usr/bin/hmaptool-22 \
        bin:/usr/bin/modularize-22 \
        bin:/usr/bin/nvptx-arch-22 \
        bin:/usr/bin/offload-arch-22 \
        bin:/usr/bin/pp-trace-22 \
        bin:/usr/bin/run-clang-tidy-22
    pkgsweep_package clang23-analyzer \
        bin:/usr/bin/analyze-build-23 \
        bin:/usr/bin/intercept-build-23 \
        bin:/usr/bin/scan-build-23 \
        bin:/usr/bin/scan-build-py-23 \
        bin:/usr/bin/scan-view-23
    pkgsweep_package clang23-tools-extra \
        bin:/usr/bin/amdgpu-arch-23 \
        bin:/usr/bin/c-index-test-23 \
        bin:/usr/bin/clang-apply-replacements-23 \
        bin:/usr/bin/clang-change-namespace-23 \
        bin:/usr/bin/clang-check-23 \
        bin:/usr/bin/clang-doc-23 \
        bin:/usr/bin/clang-extdef-mapping-23 \
        bin:/usr/bin/clang-format-23 \
        bin:/usr/bin/clang-format-diff-23 \
        bin:/usr/bin/clang-include-cleaner-23 \
        bin:/usr/bin/clang-include-fixer-23 \
        bin:/usr/bin/clang-installapi-23 \
        bin:/usr/bin/clang-linker-wrapper-23 \
        bin:/usr/bin/clang-move-23 \
        bin:/usr/bin/clang-nvlink-wrapper-23 \
        bin:/usr/bin/clang-offload-bundler-23 \
        bin:/usr/bin/clang-offload-packager-23 \
        bin:/usr/bin/clang-query-23 \
        bin:/usr/bin/clang-refactor-23 \
        bin:/usr/bin/clang-reorder-fields-23 \
        bin:/usr/bin/clang-repl-23 \
        bin:/usr/bin/clang-ssaf-analyzer-23 \
        bin:/usr/bin/clang-ssaf-format-23 \
        bin:/usr/bin/clang-ssaf-linker-23 \
        bin:/usr/bin/clang-sycl-linker-23 \
        bin:/usr/bin/clang-tidy-23 \
        bin:/usr/bin/clangd-23 \
        bin:/usr/bin/diagtool-23 \
        bin:/usr/bin/find-all-symbols-23 \
        bin:/usr/bin/git-clang-format-23 \
        bin:/usr/bin/hmaptool-23 \
        bin:/usr/bin/llvm-extract-bundle-entry-23 \
        bin:/usr/bin/modularize-23 \
        bin:/usr/bin/nvptx-arch-23 \
        bin:/usr/bin/offload-arch-23 \
        bin:/usr/bin/pp-trace-23 \
        bin:/usr/bin/run-clang-tidy-23
    pkgsweep_package clang24 \
        bin:/usr/bin/clang++-24 \
        bin:/usr/bin/clang-24 \
        bin:/usr/bin/clang-cl-24 \
        bin:/usr/bin/clang-cpp-24 \
        bin:/usr/bin/clang-scan-deps-24
    pkgsweep_package clang24-analyzer \
        bin:/usr/bin/analyze-build-24 \
        bin:/usr/bin/intercept-build-24 \
        bin:/usr/bin/scan-build-24 \
        bin:/usr/bin/scan-build-py-24 \
        bin:/usr/bin/scan-view-24
    pkgsweep_package clang24-tools-extra \
        bin:/usr/bin/amdgpu-arch-24 \
        bin:/usr/bin/c-index-test-24 \
        bin:/usr/bin/cir-lsp-server-24 \
        bin:/usr/bin/cir-offload-merge-24 \
        bin:/usr/bin/cir-opt-24 \
        bin:/usr/bin/cir-translate-24 \
        bin:/usr/bin/clang-apply-replacements-24 \
        bin:/usr/bin/clang-change-namespace-24 \
        bin:/usr/bin/clang-check-24 \
        bin:/usr/bin/clang-doc-24 \
        bin:/usr/bin/clang-dxc-24 \
        bin:/usr/bin/clang-extdef-mapping-24 \
        bin:/usr/bin/clang-format-24 \
        bin:/usr/bin/clang-format-diff-24 \
        bin:/usr/bin/clang-include-cleaner-24 \
        bin:/usr/bin/clang-include-fixer-24 \
        bin:/usr/bin/clang-installapi-24 \
        bin:/usr/bin/clang-linker-wrapper-24 \
        bin:/usr/bin/clang-move-24 \
        bin:/usr/bin/clang-nvlink-wrapper-24 \
        bin:/usr/bin/clang-offload-bundler-24 \
        bin:/usr/bin/clang-offload-packager-24 \
        bin:/usr/bin/clang-query-24 \
        bin:/usr/bin/clang-refactor-24 \
        bin:/usr/bin/clang-reorder-fields-24 \
        bin:/usr/bin/clang-repl-24 \
        bin:/usr/bin/clang-ssaf-analyzer-24 \
        bin:/usr/bin/clang-ssaf-format-24 \
        bin:/usr/bin/clang-ssaf-linker-24 \
        bin:/usr/bin/clang-ssaf-src-edit-merge-24 \
        bin:/usr/bin/clang-sycl-linker-24 \
        bin:/usr/bin/clang-tidy-24 \
        bin:/usr/bin/clangd-24 \
        bin:/usr/bin/diagtool-24 \
        bin:/usr/bin/find-all-symbols-24 \
        bin:/usr/bin/git-clang-format-24 \
        bin:/usr/bin/hmaptool-24 \
        bin:/usr/bin/llvm-extract-bundle-entry-24 \
        bin:/usr/bin/modularize-24 \
        bin:/usr/bin/nvptx-arch-24 \
        bin:/usr/bin/offload-arch-24 \
        bin:/usr/bin/pp-trace-24 \
        bin:/usr/bin/run-clang-tidy-24
    pkgsweep_package clinfo \
        bin:/usr/bin/clinfo
    pkgsweep_package cloop \
        bin:/usr/bin/cloop
    pkgsweep_package cloud-hypervisor \
        bin:/usr/bin/ch-remote \
        bin:/usr/bin/cloud-hypervisor
    pkgsweep_package cloud-utils-cloud-localds \
        bin:/usr/bin/cloud-localds
    pkgsweep_package cloud-utils-ec2metadata \
        bin:/usr/bin/ec2metadata
    pkgsweep_package cloud-utils-growpart \
        bin:/usr/bin/growpart
    pkgsweep_package cloud-utils-mount-image-callback \
        bin:/usr/bin/mount-image-callback
    pkgsweep_package cloud-utils-resize-part-image \
        bin:/usr/bin/resize-part-image
    pkgsweep_package cloud-utils-vcs-run \
        bin:/usr/bin/vcs-run
    pkgsweep_package cloud-utils-write-mime-multipart \
        bin:/usr/bin/write-mime-multipart
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
