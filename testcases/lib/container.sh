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
# @Desc      :   容器用例共用的本机镜像夹具：只用本机二进制拼 rootfs tar 再 podman import，
#                不访问任何外站镜像仓库。
#
# 用法（直接调用，不要用命令替换，登记数组在子 shell 里会丢）：
#   source "${OET_PATH}/testcases/lib/container.sh"
#   ctr_prepare                       # 校验 root/podman；运行时不可用则 skip_reason=no_podman_runtime
#   ctr_image ftbatch3_01             # 建镜像；结果 CTR_IMAGE=localhost/ftbatch3_01:latest
#   ctr_cleanup                       # post_test 无条件调用
#
# 镜像内容固定为 coreutils 的 true/false/sleep/echo/cat 及其动态库，够覆盖退出码、
# 长驻进程、日志与挂载场景，且不依赖任何仓库或网络。
# #############################################

CTR_IMAGES=()
CTR_CONTAINERS=()
CTR_NETWORKS=()
CTR_VOLUMES=()
CTR_DIRS=()
CTR_TAR=""
CTR_IMAGE=""

function _ctr_register() {
    local kind=$1 value=$2
    case "${kind}" in
    image) CTR_IMAGES+=("${value}") ;;
    container) CTR_CONTAINERS+=("${value}") ;;
    network) CTR_NETWORKS+=("${value}") ;;
    volume) CTR_VOLUMES+=("${value}") ;;
    dir) CTR_DIRS+=("${value}") ;;
    esac
}

function ctr_prepare() {
    require_root
    if ! command -v podman >/dev/null 2>&1; then
        if ! DNF_INSTALL podman >/tmp/ft_ctr_install.log 2>&1; then
            LOG_ERROR "Precondition failed: podman is not installed and cannot be installed from the repo: $(tail -n 3 /tmp/ft_ctr_install.log | tr '\n' '|')"
            exit 1
        fi
    fi
    require_cmd podman tar
    if ! podman info >/tmp/ft_ctr_info.log 2>&1; then
        fixture_skip no_podman_runtime "podman info failed: $(tail -n 3 /tmp/ft_ctr_info.log | tr '\n' '|')"
    fi
    rm -f /tmp/ft_ctr_install.log /tmp/ft_ctr_info.log
    return 0
}

# _ctr_copy_with_libs <binary> <rootdir>：复制二进制及其 ldd 依赖，保留绝对路径。
function _ctr_copy_with_libs() {
    local binary=$1 root=$2 lib
    mkdir -p "${root}$(dirname "${binary}")" || return 1
    cp -a "${binary}" "${root}${binary}" || return 1
    while IFS= read -r lib; do
        [ -n "${lib}" ] || continue
        [ -f "${lib}" ] || continue
        mkdir -p "${root}$(dirname "${lib}")" || return 1
        cp -a "${lib}" "${root}${lib}" || return 1
    done < <(ldd "${binary}" 2>/dev/null | awk '/=>/ {print $3} /^\// {print $1}' | sort -u)
    return 0
}

# ctr_make_tar：生成本机最小 rootfs tar，路径放 CTR_TAR（调用方决定 import 还是拒绝）。
function ctr_make_tar() {
    local dir binary
    CTR_TAR=""
    dir=$(mktemp -d "${TMPDIR:-/tmp}/ftctr.XXXXXX") || return 1
    _ctr_register dir "${dir}"
    for binary in /bin/true /bin/false /bin/sleep /bin/echo /bin/cat /bin/sh /bin/dd; do
        _ctr_copy_with_libs "${binary}" "${dir}" || {
            LOG_ERROR "ctr_make_tar: cannot copy ${binary} and its libraries"
            return 1
        }
    done
    # 最小 /etc/passwd 与 /etc/group：部分运行时在缺少它们时会拒绝创建容器。
    mkdir -p "${dir}/etc" "${dir}/tmp" "${dir}/root" || return 1
    printf 'root:x:0:0:root:/root:/bin/true\n' >"${dir}/etc/passwd" || return 1
    printf 'root:x:0:\n' >"${dir}/etc/group" || return 1
    CTR_TAR="${dir}/rootfs.tar"
    tar -C "${dir}" -cf "${CTR_TAR}" . || {
        LOG_ERROR "ctr_make_tar: tar -C ${dir} failed"
        CTR_TAR=""
        return 1
    }
    LOG_INFO "ctr_make_tar: ${CTR_TAR} ($(stat -c '%s' "${CTR_TAR}" 2>/dev/null) bytes)"
    return 0
}

# ctr_import <tag> <tar>：导入后登记镜像。tag 不含仓库前缀，统一加 localhost/。
function ctr_import() {
    local tag=$1 tar_file=$2
    CTR_IMAGE=""
    if [ ! -f "${tar_file}" ]; then
        LOG_ERROR "ctr_import: tar ${tar_file} does not exist"
        return 1
    fi
    # 上一次异常中断可能留下同名 tag；先清掉，避免把"已存在"当成导入成功或失败。
    podman rmi -f "localhost/${tag}:latest" >/dev/null 2>&1
    podman import --change 'CMD ["/bin/true"]' "${tar_file}" "localhost/${tag}:latest" >/tmp/ft_ctr_import.log 2>&1 || {
        LOG_ERROR "ctr_import: podman import localhost/${tag}:latest failed: $(tail -n 3 /tmp/ft_ctr_import.log | tr '\n' '|')"
        return 1
    }
    _ctr_register image "localhost/${tag}:latest"
    CTR_IMAGE="localhost/${tag}:latest"
    LOG_INFO "ctr_import: ${CTR_IMAGE}"
    return 0
}

# ctr_image <tag>：建 tar 并导入，一次调用完成。
function ctr_image() {
    local tag=$1
    ctr_make_tar || return 1
    ctr_import "${tag}" "${CTR_TAR}" || return 1
    # 镜像可运行性属于运行时能力：受限环境（无 cgroup/namespace 权限）只允许 skip。
    if ! podman run --rm "${CTR_IMAGE}" /bin/true >/tmp/ft_ctr_probe.log 2>&1; then
        fixture_skip no_podman_runtime "podman run probe failed: $(tail -n 3 /tmp/ft_ctr_probe.log | tr '\n' '|')"
    fi
    LOG_INFO "ctr_image: ${CTR_IMAGE} runs"
    return 0
}

# ctr_container <name>：登记容器，供 cleanup 删除。
function ctr_container() {
    _ctr_register container "$1"
}

function ctr_network() {
    _ctr_register network "$1"
}

function ctr_volume() {
    _ctr_register volume "$1"
}

# 逆序清理：容器 → 网络/卷 → 镜像 → 临时目录。全部幂等，post_test 可无条件调用。
function ctr_cleanup() {
    local index item
    index=${#CTR_CONTAINERS[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        item=${CTR_CONTAINERS[${index}]}
        podman rm -f -t 0 "${item}" >/dev/null 2>&1
    done
    CTR_CONTAINERS=()
    index=${#CTR_NETWORKS[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        podman network rm -f "${CTR_NETWORKS[${index}]}" >/dev/null 2>&1
    done
    CTR_NETWORKS=()
    index=${#CTR_VOLUMES[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        podman volume rm -f "${CTR_VOLUMES[${index}]}" >/dev/null 2>&1
    done
    CTR_VOLUMES=()
    index=${#CTR_IMAGES[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        podman rmi -f "${CTR_IMAGES[${index}]}" >/dev/null 2>&1
    done
    CTR_IMAGES=()
    index=${#CTR_DIRS[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        rm -rf "${CTR_DIRS[${index}]}" >/dev/null 2>&1
    done
    CTR_DIRS=()
    rm -f /tmp/ft_ctr_import.log /tmp/ft_ctr_probe.log
    return 0
}
