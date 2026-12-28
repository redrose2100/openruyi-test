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
# @Desc      :   包完整性扇扫 sweep-002 第 14 例：覆盖 13 个包（lld22 lld23 lld24 lldb22 lldb23 lldb24 llvm llvm-bolt llvm-bolt22 llvm-bolt23 llvm-bolt24 llvm22 llvm23），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 13（bin 287 项，unit 0 项）；时间预算 300~480s，本例预估 303s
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
    pkgsweep_package lld22 \
        bin:/usr/bin/ld \
        bin:/usr/bin/ld.lld-22 \
        bin:/usr/bin/ld64.lld-22 \
        bin:/usr/bin/lld-22 \
        bin:/usr/bin/lld-link-22 \
        bin:/usr/bin/wasm-ld-22
    pkgsweep_package lld23 \
        bin:/usr/bin/ld \
        bin:/usr/bin/ld.lld-23 \
        bin:/usr/bin/ld64.lld-23 \
        bin:/usr/bin/lld-23 \
        bin:/usr/bin/lld-link-23 \
        bin:/usr/bin/wasm-ld-23
    pkgsweep_package lld24 \
        bin:/usr/bin/ld \
        bin:/usr/bin/ld.lld-24 \
        bin:/usr/bin/ld64.lld-24 \
        bin:/usr/bin/lld-24 \
        bin:/usr/bin/lld-link-24 \
        bin:/usr/bin/wasm-ld-24
    pkgsweep_package lldb22 \
        bin:/usr/bin/lldb-22 \
        bin:/usr/bin/lldb-argdumper-22 \
        bin:/usr/bin/lldb-dap-22 \
        bin:/usr/bin/lldb-instr-22 \
        bin:/usr/bin/lldb-mcp-22 \
        bin:/usr/bin/lldb-server-22
    pkgsweep_package lldb23 \
        bin:/usr/bin/lldb-23 \
        bin:/usr/bin/lldb-argdumper-23 \
        bin:/usr/bin/lldb-dap-23 \
        bin:/usr/bin/lldb-instr-23 \
        bin:/usr/bin/lldb-mcp-23 \
        bin:/usr/bin/lldb-server-23
    pkgsweep_package lldb24 \
        bin:/usr/bin/lldb-24 \
        bin:/usr/bin/lldb-argdumper-24 \
        bin:/usr/bin/lldb-dap-24 \
        bin:/usr/bin/lldb-instr-24 \
        bin:/usr/bin/lldb-mcp-24 \
        bin:/usr/bin/lldb-server-24
    pkgsweep_package llvm \
        bin:/usr/bin/FileCheck \
        bin:/usr/bin/dsymutil \
        bin:/usr/bin/llc \
        bin:/usr/bin/lli \
        bin:/usr/bin/llvm-addr2line \
        bin:/usr/bin/llvm-ar \
        bin:/usr/bin/llvm-as \
        bin:/usr/bin/llvm-bcanalyzer \
        bin:/usr/bin/llvm-cov \
        bin:/usr/bin/llvm-cxxfilt \
        bin:/usr/bin/llvm-diff \
        bin:/usr/bin/llvm-dis \
        bin:/usr/bin/llvm-dwarfdump \
        bin:/usr/bin/llvm-dwarfutil \
        bin:/usr/bin/llvm-dwp \
        bin:/usr/bin/llvm-extract \
        bin:/usr/bin/llvm-link \
        bin:/usr/bin/llvm-lto \
        bin:/usr/bin/llvm-lto2 \
        bin:/usr/bin/llvm-mc \
        bin:/usr/bin/llvm-mca \
        bin:/usr/bin/llvm-nm \
        bin:/usr/bin/llvm-objcopy \
        bin:/usr/bin/llvm-objdump \
        bin:/usr/bin/llvm-profdata \
        bin:/usr/bin/llvm-profgen \
        bin:/usr/bin/llvm-ranlib \
        bin:/usr/bin/llvm-readelf \
        bin:/usr/bin/llvm-readobj \
        bin:/usr/bin/llvm-reduce \
        bin:/usr/bin/llvm-size \
        bin:/usr/bin/llvm-strings \
        bin:/usr/bin/llvm-strip \
        bin:/usr/bin/llvm-symbolizer \
        bin:/usr/bin/llvm-tblgen \
        bin:/usr/bin/opt
    pkgsweep_package llvm-bolt \
        bin:/usr/bin/llvm-bolt \
        bin:/usr/bin/llvm-bolt-binary-analysis \
        bin:/usr/bin/llvm-bolt-heatmap \
        bin:/usr/bin/llvm-boltdiff \
        bin:/usr/bin/merge-fdata \
        bin:/usr/bin/perf2bolt
    pkgsweep_package llvm-bolt22 \
        bin:/usr/bin/llvm-bolt-22 \
        bin:/usr/bin/llvm-bolt-binary-analysis-22 \
        bin:/usr/bin/llvm-bolt-heatmap-22 \
        bin:/usr/bin/llvm-boltdiff-22 \
        bin:/usr/bin/merge-fdata-22 \
        bin:/usr/bin/perf2bolt-22
    pkgsweep_package llvm-bolt23 \
        bin:/usr/bin/llvm-bolt-23 \
        bin:/usr/bin/llvm-bolt-binary-analysis-23 \
        bin:/usr/bin/llvm-bolt-heatmap-23 \
        bin:/usr/bin/llvm-boltdiff-23 \
        bin:/usr/bin/merge-fdata-23 \
        bin:/usr/bin/perf2bolt-23
    pkgsweep_package llvm-bolt24 \
        bin:/usr/bin/llvm-bolt-24 \
        bin:/usr/bin/llvm-bolt-binary-analysis-24 \
        bin:/usr/bin/llvm-bolt-heatmap-24 \
        bin:/usr/bin/llvm-boltdiff-24 \
        bin:/usr/bin/merge-fdata-24 \
        bin:/usr/bin/perf2bolt-24
    pkgsweep_package llvm22 \
        bin:/usr/bin/FileCheck-22 \
        bin:/usr/bin/UnicodeNameMappingGenerator-22 \
        bin:/usr/bin/bugpoint-22 \
        bin:/usr/bin/count-22 \
        bin:/usr/bin/dsymutil-22 \
        bin:/usr/bin/llc-22 \
        bin:/usr/bin/lli-22 \
        bin:/usr/bin/lli-child-target-22 \
        bin:/usr/bin/llvm-PerfectShuffle-22 \
        bin:/usr/bin/llvm-addr2line-22 \
        bin:/usr/bin/llvm-ar-22 \
        bin:/usr/bin/llvm-as-22 \
        bin:/usr/bin/llvm-bcanalyzer-22 \
        bin:/usr/bin/llvm-bitcode-strip-22 \
        bin:/usr/bin/llvm-c-test-22 \
        bin:/usr/bin/llvm-cas-22 \
        bin:/usr/bin/llvm-cat-22 \
        bin:/usr/bin/llvm-cfi-verify-22 \
        bin:/usr/bin/llvm-cgdata-22 \
        bin:/usr/bin/llvm-cov-22 \
        bin:/usr/bin/llvm-ctxprof-util-22 \
        bin:/usr/bin/llvm-cvtres-22 \
        bin:/usr/bin/llvm-cxxdump-22 \
        bin:/usr/bin/llvm-cxxfilt-22 \
        bin:/usr/bin/llvm-cxxmap-22 \
        bin:/usr/bin/llvm-debuginfo-analyzer-22 \
        bin:/usr/bin/llvm-debuginfod-22 \
        bin:/usr/bin/llvm-debuginfod-find-22 \
        bin:/usr/bin/llvm-diff-22 \
        bin:/usr/bin/llvm-dis-22 \
        bin:/usr/bin/llvm-dlltool-22 \
        bin:/usr/bin/llvm-dwarfdump-22 \
        bin:/usr/bin/llvm-dwarfutil-22 \
        bin:/usr/bin/llvm-dwp-22 \
        bin:/usr/bin/llvm-exegesis-22 \
        bin:/usr/bin/llvm-extract-22 \
        bin:/usr/bin/llvm-gsymutil-22 \
        bin:/usr/bin/llvm-ifs-22 \
        bin:/usr/bin/llvm-install-name-tool-22 \
        bin:/usr/bin/llvm-ir2vec-22 \
        bin:/usr/bin/llvm-jitlink-22 \
        bin:/usr/bin/llvm-jitlink-executor-22 \
        bin:/usr/bin/llvm-lib-22 \
        bin:/usr/bin/llvm-libtool-darwin-22 \
        bin:/usr/bin/llvm-link-22 \
        bin:/usr/bin/llvm-lipo-22 \
        bin:/usr/bin/llvm-lto-22 \
        bin:/usr/bin/llvm-lto2-22 \
        bin:/usr/bin/llvm-mc-22 \
        bin:/usr/bin/llvm-mca-22 \
        bin:/usr/bin/llvm-ml-22 \
        bin:/usr/bin/llvm-ml64-22 \
        bin:/usr/bin/llvm-modextract-22 \
        bin:/usr/bin/llvm-mt-22 \
        bin:/usr/bin/llvm-nm-22 \
        bin:/usr/bin/llvm-objcopy-22 \
        bin:/usr/bin/llvm-objdump-22 \
        bin:/usr/bin/llvm-offload-binary-22 \
        bin:/usr/bin/llvm-offload-wrapper-22 \
        bin:/usr/bin/llvm-opt-report-22 \
        bin:/usr/bin/llvm-otool-22 \
        bin:/usr/bin/llvm-pdbutil-22 \
        bin:/usr/bin/llvm-profdata-22 \
        bin:/usr/bin/llvm-profgen-22 \
        bin:/usr/bin/llvm-ranlib-22 \
        bin:/usr/bin/llvm-rc-22 \
        bin:/usr/bin/llvm-readelf-22 \
        bin:/usr/bin/llvm-readobj-22 \
        bin:/usr/bin/llvm-readtapi-22 \
        bin:/usr/bin/llvm-reduce-22 \
        bin:/usr/bin/llvm-remarkutil-22 \
        bin:/usr/bin/llvm-rtdyld-22 \
        bin:/usr/bin/llvm-sim-22 \
        bin:/usr/bin/llvm-size-22 \
        bin:/usr/bin/llvm-split-22 \
        bin:/usr/bin/llvm-stress-22 \
        bin:/usr/bin/llvm-strings-22 \
        bin:/usr/bin/llvm-strip-22 \
        bin:/usr/bin/llvm-symbolizer-22 \
        bin:/usr/bin/llvm-tblgen-22 \
        bin:/usr/bin/llvm-test-mustache-spec-22 \
        bin:/usr/bin/llvm-tli-checker-22 \
        bin:/usr/bin/llvm-undname-22 \
        bin:/usr/bin/llvm-windres-22 \
        bin:/usr/bin/llvm-xray-22 \
        bin:/usr/bin/not-22 \
        bin:/usr/bin/obj2yaml-22 \
        bin:/usr/bin/opt-22 \
        bin:/usr/bin/reduce-chunk-list-22 \
        bin:/usr/bin/sancov-22 \
        bin:/usr/bin/sanstats-22 \
        bin:/usr/bin/split-file-22 \
        bin:/usr/bin/verify-uselistorder-22 \
        bin:/usr/bin/yaml-bench-22 \
        bin:/usr/bin/yaml2obj-22
    pkgsweep_package llvm23 \
        bin:/usr/bin/FileCheck-23 \
        bin:/usr/bin/UnicodeNameMappingGenerator-23 \
        bin:/usr/bin/count-23 \
        bin:/usr/bin/dsymutil-23 \
        bin:/usr/bin/llc-23 \
        bin:/usr/bin/lli-23 \
        bin:/usr/bin/lli-child-target-23 \
        bin:/usr/bin/llubi-23 \
        bin:/usr/bin/llvm-PerfectShuffle-23 \
        bin:/usr/bin/llvm-addr2line-23 \
        bin:/usr/bin/llvm-ar-23 \
        bin:/usr/bin/llvm-as-23 \
        bin:/usr/bin/llvm-bcanalyzer-23 \
        bin:/usr/bin/llvm-bitcode-strip-23 \
        bin:/usr/bin/llvm-c-test-23 \
        bin:/usr/bin/llvm-cas-23 \
        bin:/usr/bin/llvm-cat-23 \
        bin:/usr/bin/llvm-cfi-verify-23 \
        bin:/usr/bin/llvm-cgdata-23 \
        bin:/usr/bin/llvm-cov-23 \
        bin:/usr/bin/llvm-ctxprof-util-23 \
        bin:/usr/bin/llvm-cvtres-23 \
        bin:/usr/bin/llvm-cxxdump-23 \
        bin:/usr/bin/llvm-cxxfilt-23 \
        bin:/usr/bin/llvm-cxxmap-23 \
        bin:/usr/bin/llvm-debuginfo-analyzer-23 \
        bin:/usr/bin/llvm-debuginfod-23 \
        bin:/usr/bin/llvm-debuginfod-find-23 \
        bin:/usr/bin/llvm-diff-23 \
        bin:/usr/bin/llvm-dis-23 \
        bin:/usr/bin/llvm-dlltool-23 \
        bin:/usr/bin/llvm-dwarfdump-23 \
        bin:/usr/bin/llvm-dwarfutil-23 \
        bin:/usr/bin/llvm-dwp-23 \
        bin:/usr/bin/llvm-exegesis-23 \
        bin:/usr/bin/llvm-extract-23 \
        bin:/usr/bin/llvm-gpu-loader-23 \
        bin:/usr/bin/llvm-gsymutil-23 \
        bin:/usr/bin/llvm-ifs-23 \
        bin:/usr/bin/llvm-install-name-tool-23 \
        bin:/usr/bin/llvm-ir2vec-23 \
        bin:/usr/bin/llvm-jitlink-23 \
        bin:/usr/bin/llvm-jitlink-executor-23 \
        bin:/usr/bin/llvm-lib-23 \
        bin:/usr/bin/llvm-libtool-darwin-23 \
        bin:/usr/bin/llvm-link-23 \
        bin:/usr/bin/llvm-lipo-23 \
        bin:/usr/bin/llvm-lto-23 \
        bin:/usr/bin/llvm-lto2-23 \
        bin:/usr/bin/llvm-mc-23 \
        bin:/usr/bin/llvm-mca-23 \
        bin:/usr/bin/llvm-ml-23 \
        bin:/usr/bin/llvm-ml64-23 \
        bin:/usr/bin/llvm-modextract-23 \
        bin:/usr/bin/llvm-mt-23 \
        bin:/usr/bin/llvm-nm-23 \
        bin:/usr/bin/llvm-objcopy-23 \
        bin:/usr/bin/llvm-objdump-23 \
        bin:/usr/bin/llvm-offload-binary-23 \
        bin:/usr/bin/llvm-offload-wrapper-23 \
        bin:/usr/bin/llvm-opt-report-23 \
        bin:/usr/bin/llvm-otool-23 \
        bin:/usr/bin/llvm-pdbutil-23 \
        bin:/usr/bin/llvm-profdata-23 \
        bin:/usr/bin/llvm-profgen-23 \
        bin:/usr/bin/llvm-ranlib-23 \
        bin:/usr/bin/llvm-rc-23 \
        bin:/usr/bin/llvm-readelf-23 \
        bin:/usr/bin/llvm-readobj-23 \
        bin:/usr/bin/llvm-readtapi-23 \
        bin:/usr/bin/llvm-reduce-23 \
        bin:/usr/bin/llvm-remarkutil-23 \
        bin:/usr/bin/llvm-rtdyld-23 \
        bin:/usr/bin/llvm-sim-23 \
        bin:/usr/bin/llvm-size-23 \
        bin:/usr/bin/llvm-split-23 \
        bin:/usr/bin/llvm-stress-23 \
        bin:/usr/bin/llvm-strings-23 \
        bin:/usr/bin/llvm-strip-23 \
        bin:/usr/bin/llvm-symbolizer-23 \
        bin:/usr/bin/llvm-tblgen-23 \
        bin:/usr/bin/llvm-test-mustache-spec-23 \
        bin:/usr/bin/llvm-tli-checker-23 \
        bin:/usr/bin/llvm-undname-23 \
        bin:/usr/bin/llvm-windres-23 \
        bin:/usr/bin/llvm-xray-23 \
        bin:/usr/bin/not-23 \
        bin:/usr/bin/obj2yaml-23 \
        bin:/usr/bin/opt-23 \
        bin:/usr/bin/reduce-chunk-list-23 \
        bin:/usr/bin/sancov-23 \
        bin:/usr/bin/sanstats-23 \
        bin:/usr/bin/split-file-23 \
        bin:/usr/bin/verify-uselistorder-23 \
        bin:/usr/bin/yaml-bench-23 \
        bin:/usr/bin/yaml2obj-23
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
