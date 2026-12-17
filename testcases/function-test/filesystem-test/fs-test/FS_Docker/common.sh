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

# Byte count the mirror currently serves for a known archive (0 when unknown).
# Used in the failure log only, so "stopped early" and "finished but broken" differ.
function __fs_docker_image_expect_bytes() {
    case "$(basename "$1")" in
        24.03_docker_image.tar.gz) echo 1204330377 ;;
        openEuler-docker.x86_64.tar.xz) echo 115172656 ;;
        openEuler-docker.aarch64.tar.xz) echo 109362496 ;;
        *) echo 0 ;;
    esac
}

# Smallest byte count a complete archive of this shape can have (0 = unknown shape).
# Measured on 2026-12-17: the riscv64 tar.gz is 1204330377 B, the x86_64/aarch64
# tar.xz builds are 115172656 B and 109362496 B, so one 500 MB floor cannot cover both.
function __fs_docker_image_min_bytes() {
    case "$(basename "$1")" in
        *.xz) echo 52428800 ;;
        *.gz) echo 524288000 ;;
        *) echo 0 ;;
    esac
}

# Verify one archive is present, large enough and a readable tar. Prints the reason
# and returns 1 when it is not, so the caller decides between "reuse" and "fail".
function __fs_docker_image_check() {
    local file="$1"
    local size
    local min_size
    local tar_err="${file}.tar.err"
    local rc

    if [ ! -f "${file}" ]; then
        echo "file not found"
        return 1
    fi
    size=$(stat -c %s "${file}")
    min_size=$(__fs_docker_image_min_bytes "${file}")
    if [ "${size}" -le "${min_size}" ]; then
        echo "truncated: bytes=${size} expect_min=${min_size}"
        return 1
    fi
    case "${file}" in
        *.gz) tar -tzf "${file}" >/dev/null 2>"${tar_err}" ;;
        *.xz) tar -tJf "${file}" >/dev/null 2>"${tar_err}" ;;
        *) tar -tf "${file}" >/dev/null 2>"${tar_err}" ;;
    esac
    rc=$?
    if [ ${rc} -ne 0 ]; then
        echo "corrupt: bytes=${size} tar rc=${rc}: $(tr '\n' ' ' < "${tar_err}")"
        rm -f "${tar_err}"
        return 1
    fi
    rm -f "${tar_err}"
    return 0
}

# Fetch one docker image archive into the current directory and prove it is usable.
# Usage: download_image <url>
# Returns 0 on a complete download, 1 otherwise (a CHECK_RESULT failure is recorded).
# An archive that arrives truncated or unreadable stops the case with exit 1 instead.
#
# The transfer is bounded: `timeout 300` is the hard wall-clock cap (the equivalent of
# curl --max-time 300, which wget's own --timeout does not provide since it only bounds
# one network operation), `--tries=2` is the equivalent of curl --retry 1, and wget has
# no -f, so its exit code plus the artifact checks below are the failure path. A broken
# or incomplete archive logs the downloader's stderr, the byte count and the reason,
# then stops the case at once instead of leaving it to its time budget.
# An archive already sitting in the working directory is reused once it passes the same
# checks, which is the same path the case would use for ${image_name}.
function download_image() {
    local url="$1"
    local image_file
    local err_log
    local rc
    local size
    local reason

    image_file=$(basename "${url}")
    err_log="${image_file}.download.err"

    if __fs_docker_image_check "${image_file}" >/dev/null; then
        LOG_INFO "reuse existing docker image: ${image_file} ($(stat -c %s "${image_file}") bytes)"
        return 0
    fi

    LOG_INFO "downloading ${url} (hard cap 300s, --timeout=300, --tries=2)"
    timeout 300 wget --timeout=300 --tries=2 -O "${image_file}" "${url}" 2>"${err_log}"
    rc=$?
    size=$(stat -c %s "${image_file}" 2>/dev/null || echo 0)
    if [ ${rc} -ne 0 ]; then
        LOG_ERROR "docker image download failed: wget rc=${rc} bytes=${size} expect=$(__fs_docker_image_expect_bytes "${image_file}") url=${url}"
        LOG_ERROR "wget stderr: $(cat "${err_log}")"
        rm -f "${err_log}"
        CHECK_RESULT 1 0 0 "image download timed out/failed: ${url} (rc=${rc})"
        return 1
    fi
    if ! reason=$(__fs_docker_image_check "${image_file}"); then
        LOG_ERROR "docker image download failed: ${reason} bytes=${size} expect=$(__fs_docker_image_expect_bytes "${image_file}") url=${url}"
        LOG_ERROR "wget stderr: $(cat "${err_log}")"
        rm -f "${err_log}"
        exit 1
    fi
    rm -f "${err_log}"
    ls -l "${image_file}"
    return 0
}
