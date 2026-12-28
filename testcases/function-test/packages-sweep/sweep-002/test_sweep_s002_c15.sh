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
# @Desc      :   包完整性扇扫 sweep-002 第 15 例：覆盖 17 个包（llvm24 lmbench lmdb lpsolve lsb-release lshw lsscsi ltrace luksmeta lzip mailutils mandoc marisa md4c mdevd mergerfs mergerfs-tools），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 17（bin 188 项，unit 0 项）；时间预算 300~480s，本例预估 317s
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
    pkgsweep_package llvm24 \
        bin:/usr/bin/FileCheck-24 \
        bin:/usr/bin/UnicodeCharSetsGenerator-24 \
        bin:/usr/bin/UnicodeNameMappingGenerator-24 \
        bin:/usr/bin/count-24 \
        bin:/usr/bin/dsymutil-24 \
        bin:/usr/bin/llc-24 \
        bin:/usr/bin/lli-24 \
        bin:/usr/bin/lli-child-target-24 \
        bin:/usr/bin/llubi-24 \
        bin:/usr/bin/llvm-PerfectShuffle-24 \
        bin:/usr/bin/llvm-addr2line-24 \
        bin:/usr/bin/llvm-ar-24 \
        bin:/usr/bin/llvm-as-24 \
        bin:/usr/bin/llvm-bcanalyzer-24 \
        bin:/usr/bin/llvm-bitcode-strip-24 \
        bin:/usr/bin/llvm-c-test-24 \
        bin:/usr/bin/llvm-calc-occupancy-24 \
        bin:/usr/bin/llvm-cas-24 \
        bin:/usr/bin/llvm-cat-24 \
        bin:/usr/bin/llvm-cfi-verify-24 \
        bin:/usr/bin/llvm-cgdata-24 \
        bin:/usr/bin/llvm-cov-24 \
        bin:/usr/bin/llvm-ctxprof-util-24 \
        bin:/usr/bin/llvm-cvtres-24 \
        bin:/usr/bin/llvm-cxxdump-24 \
        bin:/usr/bin/llvm-cxxfilt-24 \
        bin:/usr/bin/llvm-cxxmap-24 \
        bin:/usr/bin/llvm-debuginfo-analyzer-24 \
        bin:/usr/bin/llvm-debuginfod-24 \
        bin:/usr/bin/llvm-debuginfod-find-24 \
        bin:/usr/bin/llvm-diff-24 \
        bin:/usr/bin/llvm-dis-24 \
        bin:/usr/bin/llvm-dlltool-24 \
        bin:/usr/bin/llvm-dwarfdump-24 \
        bin:/usr/bin/llvm-dwarfutil-24 \
        bin:/usr/bin/llvm-dwp-24 \
        bin:/usr/bin/llvm-exegesis-24 \
        bin:/usr/bin/llvm-extract-24 \
        bin:/usr/bin/llvm-gpu-loader-24 \
        bin:/usr/bin/llvm-gsymutil-24 \
        bin:/usr/bin/llvm-ifs-24 \
        bin:/usr/bin/llvm-install-name-tool-24 \
        bin:/usr/bin/llvm-ir2vec-24 \
        bin:/usr/bin/llvm-jitlink-24 \
        bin:/usr/bin/llvm-jitlink-executor-24 \
        bin:/usr/bin/llvm-lib-24 \
        bin:/usr/bin/llvm-libtool-darwin-24 \
        bin:/usr/bin/llvm-link-24 \
        bin:/usr/bin/llvm-lipo-24 \
        bin:/usr/bin/llvm-lto-24 \
        bin:/usr/bin/llvm-lto2-24 \
        bin:/usr/bin/llvm-mc-24 \
        bin:/usr/bin/llvm-mca-24 \
        bin:/usr/bin/llvm-ml-24 \
        bin:/usr/bin/llvm-ml64-24 \
        bin:/usr/bin/llvm-modextract-24 \
        bin:/usr/bin/llvm-mt-24 \
        bin:/usr/bin/llvm-nm-24 \
        bin:/usr/bin/llvm-objcopy-24 \
        bin:/usr/bin/llvm-objdump-24 \
        bin:/usr/bin/llvm-offload-binary-24 \
        bin:/usr/bin/llvm-offload-wrapper-24 \
        bin:/usr/bin/llvm-opt-report-24 \
        bin:/usr/bin/llvm-otool-24 \
        bin:/usr/bin/llvm-pdbutil-24 \
        bin:/usr/bin/llvm-profdata-24 \
        bin:/usr/bin/llvm-profgen-24 \
        bin:/usr/bin/llvm-ranlib-24 \
        bin:/usr/bin/llvm-rc-24 \
        bin:/usr/bin/llvm-readelf-24 \
        bin:/usr/bin/llvm-readobj-24 \
        bin:/usr/bin/llvm-readtapi-24 \
        bin:/usr/bin/llvm-reduce-24 \
        bin:/usr/bin/llvm-remarkutil-24 \
        bin:/usr/bin/llvm-rtdyld-24 \
        bin:/usr/bin/llvm-size-24 \
        bin:/usr/bin/llvm-split-24 \
        bin:/usr/bin/llvm-stress-24 \
        bin:/usr/bin/llvm-strings-24 \
        bin:/usr/bin/llvm-strip-24 \
        bin:/usr/bin/llvm-symbolizer-24 \
        bin:/usr/bin/llvm-tblgen-24 \
        bin:/usr/bin/llvm-test-mustache-spec-24 \
        bin:/usr/bin/llvm-tli-checker-24 \
        bin:/usr/bin/llvm-undname-24 \
        bin:/usr/bin/llvm-windres-24 \
        bin:/usr/bin/llvm-xray-24 \
        bin:/usr/bin/not-24 \
        bin:/usr/bin/obj2yaml-24 \
        bin:/usr/bin/opt-24 \
        bin:/usr/bin/reduce-chunk-list-24 \
        bin:/usr/bin/sancov-24 \
        bin:/usr/bin/sanstats-24 \
        bin:/usr/bin/split-file-24 \
        bin:/usr/bin/verify-uselistorder-24 \
        bin:/usr/bin/yaml-bench-24 \
        bin:/usr/bin/yaml2obj-24
    pkgsweep_package lmbench \
        bin:/usr/bin/lmbench
    pkgsweep_package lmdb \
        bin:/usr/bin/mdb_copy \
        bin:/usr/bin/mdb_dump \
        bin:/usr/bin/mdb_load \
        bin:/usr/bin/mdb_stat
    pkgsweep_package lpsolve \
        bin:/usr/bin/lp_solve
    pkgsweep_package lsb-release \
        bin:/usr/bin/lsb_release
    pkgsweep_package lshw \
        bin:/usr/bin/lshw
    pkgsweep_package lsscsi \
        bin:/usr/bin/lsscsi
    pkgsweep_package ltrace \
        bin:/usr/bin/ltrace
    pkgsweep_package luksmeta \
        bin:/usr/bin/luksmeta
    pkgsweep_package lzip \
        bin:/usr/bin/lzip
    pkgsweep_package mailutils \
        bin:/usr/bin/comsatd \
        bin:/usr/bin/decodemail \
        bin:/usr/bin/dotlock \
        bin:/usr/bin/frm \
        bin:/usr/bin/from \
        bin:/usr/bin/gnu-mail \
        bin:/usr/bin/imap4d \
        bin:/usr/bin/lmtpd \
        bin:/usr/bin/mailutils \
        bin:/usr/bin/mailutils-config \
        bin:/usr/bin/mda \
        bin:/usr/bin/messages \
        bin:/usr/bin/mimeview \
        bin:/usr/bin/movemail \
        bin:/usr/bin/mu-mh/ali \
        bin:/usr/bin/mu-mh/anno \
        bin:/usr/bin/mu-mh/burst \
        bin:/usr/bin/mu-mh/comp \
        bin:/usr/bin/mu-mh/fmtcheck \
        bin:/usr/bin/mu-mh/folder \
        bin:/usr/bin/mu-mh/folders \
        bin:/usr/bin/mu-mh/forw \
        bin:/usr/bin/mu-mh/inc \
        bin:/usr/bin/mu-mh/install-mh \
        bin:/usr/bin/mu-mh/mark \
        bin:/usr/bin/mu-mh/mhl \
        bin:/usr/bin/mu-mh/mhn \
        bin:/usr/bin/mu-mh/mhparam \
        bin:/usr/bin/mu-mh/mhpath \
        bin:/usr/bin/mu-mh/mhseq \
        bin:/usr/bin/mu-mh/msgchk \
        bin:/usr/bin/mu-mh/next \
        bin:/usr/bin/mu-mh/pick \
        bin:/usr/bin/mu-mh/prev \
        bin:/usr/bin/mu-mh/prompter \
        bin:/usr/bin/mu-mh/refile \
        bin:/usr/bin/mu-mh/repl \
        bin:/usr/bin/mu-mh/rmf \
        bin:/usr/bin/mu-mh/rmm \
        bin:/usr/bin/mu-mh/scan \
        bin:/usr/bin/mu-mh/send \
        bin:/usr/bin/mu-mh/show \
        bin:/usr/bin/mu-mh/sortm \
        bin:/usr/bin/mu-mh/whatnow \
        bin:/usr/bin/mu-mh/whom \
        bin:/usr/bin/pop3d \
        bin:/usr/bin/popauth \
        bin:/usr/bin/putmail \
        bin:/usr/bin/readmsg \
        bin:/usr/bin/sieve
    pkgsweep_package mandoc \
        bin:/usr/bin/apropos \
        bin:/usr/bin/demandoc \
        bin:/usr/bin/makewhatis \
        bin:/usr/bin/man \
        bin:/usr/bin/mandoc \
        bin:/usr/bin/soelim \
        bin:/usr/bin/whatis
    pkgsweep_package marisa \
        bin:/usr/bin/marisa-benchmark \
        bin:/usr/bin/marisa-build \
        bin:/usr/bin/marisa-common-prefix-search \
        bin:/usr/bin/marisa-dump \
        bin:/usr/bin/marisa-lookup \
        bin:/usr/bin/marisa-predictive-search \
        bin:/usr/bin/marisa-reverse-lookup
    pkgsweep_package md4c \
        bin:/usr/bin/md2html
    pkgsweep_package mdevd \
        bin:/usr/bin/mdevd \
        bin:/usr/bin/mdevd-coldplug
    pkgsweep_package mergerfs \
        bin:/usr/bin/fsck.mergerfs \
        bin:/usr/bin/mergerfs \
        bin:/usr/bin/mergerfs-fusermount \
        bin:/usr/bin/mergerfs.collect-info \
        bin:/usr/bin/mount.mergerfs
    pkgsweep_package mergerfs-tools \
        bin:/usr/bin/mergerfs.balance \
        bin:/usr/bin/mergerfs.consolidate \
        bin:/usr/bin/mergerfs.ctl \
        bin:/usr/bin/mergerfs.dedup \
        bin:/usr/bin/mergerfs.dup \
        bin:/usr/bin/mergerfs.fsck \
        bin:/usr/bin/mergerfs.mktrash
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
