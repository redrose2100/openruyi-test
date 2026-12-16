#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
# @Desc    :   docker image download helpers for the FS_Docker suite
#####################################

# Download one docker image archive into the current directory with a bounded wait.
# Usage: download_image <url>
# Returns 0 on a complete download, 1 otherwise (a CHECK_RESULT failure is recorded).
#
# Why: the suite used bare `wget <url>` for a ~1.2 GB archive. On a slow or unstable
# mirror the transfer never ended, the case sat there until the per-case 60 minute
# cap, and 10 FS_Docker cases each burned about an hour in report 173. The cap here
# is 900 s total with --timeout=30 --tries=2 per request, so a stuck mirror fails in
# 15 minutes with the URL and the bytes already written in the log.
function download_image() {
    local url="$1"
    local image_file
    local rc

    image_file=$(basename "${url}")
    LOG_INFO "downloading ${url} (timeout 900s, --timeout=30, --tries=2)"
    timeout 900 wget --timeout=30 --tries=2 -q "${url}"
    rc=$?
    if [ ${rc} -ne 0 ]; then
        LOG_ERROR "image download timed out/failed: ${url} (rc=${rc})"
        ls -l "${image_file}" 2>&1
        CHECK_RESULT 1 0 0 "image download timed out/failed: ${url} (rc=${rc})"
        return 1
    fi
    ls -l "${image_file}"
    return 0
}
