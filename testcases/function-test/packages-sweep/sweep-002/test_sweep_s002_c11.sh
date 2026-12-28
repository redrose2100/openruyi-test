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
# @Desc      :   包完整性扇扫 sweep-002 第 11 例：覆盖 18 个包（libexttextcat libfaketime libfreehand libfyaml libheif libiconv libimobiledevice libiscsi-utils libjpeg-turbo-utils libjwt libkcapi libkscreen-plugin liblc3 liblognorm libmspub libmtp libmwaw libndp），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : 18（bin 112 项，unit 0 项）；时间预算 300~480s，本例预估 311s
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
    pkgsweep_package libexttextcat \
        bin:/usr/bin/createfp
    pkgsweep_package libfaketime \
        bin:/usr/bin/faketime
    pkgsweep_package libfreehand \
        bin:/usr/bin/fh2raw \
        bin:/usr/bin/fh2svg \
        bin:/usr/bin/fh2text
    pkgsweep_package libfyaml \
        bin:/usr/bin/fy-compose \
        bin:/usr/bin/fy-dump \
        bin:/usr/bin/fy-filter \
        bin:/usr/bin/fy-join \
        bin:/usr/bin/fy-testsuite \
        bin:/usr/bin/fy-tool \
        bin:/usr/bin/fy-ypath
    pkgsweep_package libheif \
        bin:/usr/bin/heif-convert \
        bin:/usr/bin/heif-dec \
        bin:/usr/bin/heif-enc \
        bin:/usr/bin/heif-info \
        bin:/usr/bin/heif-thumbnailer
    pkgsweep_package libiconv \
        bin:/usr/bin/iconv
    pkgsweep_package libimobiledevice \
        bin:/usr/bin/afcclient \
        bin:/usr/bin/idevice_id \
        bin:/usr/bin/idevicebackup \
        bin:/usr/bin/idevicebackup2 \
        bin:/usr/bin/idevicebtlogger \
        bin:/usr/bin/idevicecrashreport \
        bin:/usr/bin/idevicedate \
        bin:/usr/bin/idevicedebug \
        bin:/usr/bin/idevicedebugserverproxy \
        bin:/usr/bin/idevicedevmodectl \
        bin:/usr/bin/idevicediagnostics \
        bin:/usr/bin/ideviceenterrecovery \
        bin:/usr/bin/ideviceimagemounter \
        bin:/usr/bin/ideviceinfo \
        bin:/usr/bin/idevicename \
        bin:/usr/bin/idevicenotificationproxy \
        bin:/usr/bin/idevicepair \
        bin:/usr/bin/ideviceprovision \
        bin:/usr/bin/idevicescreenshot \
        bin:/usr/bin/idevicesetlocation \
        bin:/usr/bin/idevicesyslog
    pkgsweep_package libiscsi-utils \
        bin:/usr/bin/iscsi-discard \
        bin:/usr/bin/iscsi-inq \
        bin:/usr/bin/iscsi-ls \
        bin:/usr/bin/iscsi-md5sum \
        bin:/usr/bin/iscsi-perf \
        bin:/usr/bin/iscsi-pr \
        bin:/usr/bin/iscsi-readcapacity16 \
        bin:/usr/bin/iscsi-rtpg \
        bin:/usr/bin/iscsi-swp \
        bin:/usr/bin/iscsi-test-cu
    pkgsweep_package libjpeg-turbo-utils \
        bin:/usr/bin/cjpeg \
        bin:/usr/bin/djpeg \
        bin:/usr/bin/jpegtran \
        bin:/usr/bin/rdjpgcom \
        bin:/usr/bin/wrjpgcom
    pkgsweep_package libjwt \
        bin:/usr/bin/jwe-decrypt \
        bin:/usr/bin/jwe-encrypt \
        bin:/usr/bin/jwk2key \
        bin:/usr/bin/jwt-generate \
        bin:/usr/bin/jwt-verify \
        bin:/usr/bin/key2jwk
    pkgsweep_package libkcapi \
        bin:/usr/bin/fipscheck \
        bin:/usr/bin/fipshmac \
        bin:/usr/bin/kcapi \
        bin:/usr/bin/kcapi-convenience \
        bin:/usr/bin/kcapi-dgst \
        bin:/usr/bin/kcapi-enc \
        bin:/usr/bin/kcapi-enc-test-large \
        bin:/usr/bin/kcapi-hasher \
        bin:/usr/bin/kcapi-rng \
        bin:/usr/bin/kcapi-speed \
        bin:/usr/bin/sha1hmac \
        bin:/usr/bin/sha224hmac \
        bin:/usr/bin/sha256hmac \
        bin:/usr/bin/sha384hmac \
        bin:/usr/bin/sha512hmac \
        bin:/usr/bin/sm3hmac
    pkgsweep_package libkscreen-plugin \
        bin:/usr/bin/kscreen-doctor
    pkgsweep_package liblc3 \
        bin:/usr/bin/dlc3 \
        bin:/usr/bin/elc3
    pkgsweep_package liblognorm \
        bin:/usr/bin/lognormalizer
    pkgsweep_package libmspub \
        bin:/usr/bin/pub2raw \
        bin:/usr/bin/pub2xhtml
    pkgsweep_package libmtp \
        bin:/usr/bin/mtp-albumart \
        bin:/usr/bin/mtp-albums \
        bin:/usr/bin/mtp-connect \
        bin:/usr/bin/mtp-delfile \
        bin:/usr/bin/mtp-detect \
        bin:/usr/bin/mtp-emptyfolders \
        bin:/usr/bin/mtp-files \
        bin:/usr/bin/mtp-filetree \
        bin:/usr/bin/mtp-folders \
        bin:/usr/bin/mtp-format \
        bin:/usr/bin/mtp-getfile \
        bin:/usr/bin/mtp-getplaylist \
        bin:/usr/bin/mtp-hotplug \
        bin:/usr/bin/mtp-newfolder \
        bin:/usr/bin/mtp-newplaylist \
        bin:/usr/bin/mtp-playlists \
        bin:/usr/bin/mtp-reset \
        bin:/usr/bin/mtp-sendfile \
        bin:/usr/bin/mtp-sendtr \
        bin:/usr/bin/mtp-thumb \
        bin:/usr/bin/mtp-tracks \
        bin:/usr/bin/mtp-trexist
    pkgsweep_package libmwaw \
        bin:/usr/bin/mwaw2csv \
        bin:/usr/bin/mwaw2html \
        bin:/usr/bin/mwaw2raw \
        bin:/usr/bin/mwaw2svg \
        bin:/usr/bin/mwaw2text \
        bin:/usr/bin/mwawFile \
        bin:/usr/bin/mwawZip
    pkgsweep_package libndp \
        bin:/usr/bin/ndptool
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
