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
# @Date      :   2026-12-30
# @License   :   Mulan PSL v2
# @Desc      :   cloud-native 用例共用的本地容器基础镜像夹具
# #############################################
#
# 为什么要自建而不是拉外站镜像：
#   这些用例测的是 openRuyi 的容器栈（podman / crun / netavark / 内核 namespace、
#   cgroup、overlayfs、capability），夹具必须尽量简单，且不能把"外站不可达"
#   变成用例的红因。所以夹具直接用被测发行版自带的 busybox 构建，零外网。
#
# 环境已预置 CN_BASE_IMAGE（podman load / save 出来的本地镜像）时直接复用，
# 本脚本不改动它。
#
# 用法：
#   source "${OET_PATH}/testcases/function-test/cloud-native/common/cn_fixture.sh"
#   cn_ensure_base_image "${TEST_DIR}" "sh uname sleep ip ping nc mount grep ls cat"
#   返回 0 = 镜像可用；非 0 = 构造失败（调用方判红，不许 255）
#   post_test 里调用 cn_release_base_image（只删除本用例自己建的镜像）

CN_BASE_IMAGE="${CN_BASE_IMAGE:-localhost/openruyi-ci/base:latest}"
CN_FIXTURE_BUILT="${CN_FIXTURE_BUILT:-0}"
# 夹具用的 busybox 路径；留空则按 rpm 归属自动解析，测试时可显式指定
CN_BUSYBOX_BIN="${CN_BUSYBOX_BIN:-}"

# 解析 busybox 可执行文件：不同发行版落在 /usr/bin 或 /sbin，按 rpm 归属为准
function cn_resolve_busybox() {
    local candidate
    if [ -n "${CN_BUSYBOX_BIN}" ] && [ -x "${CN_BUSYBOX_BIN}" ]; then
        printf '%s\n' "${CN_BUSYBOX_BIN}"
        return 0
    fi
    candidate=$(rpm -ql busybox 2>/dev/null | grep -E '/(s?bin)/busybox$' | head -n 1)
    if [ -n "${candidate}" ] && [ -x "${candidate}" ]; then
        printf '%s\n' "${candidate}"
        return 0
    fi
    for candidate in /usr/bin/busybox /sbin/busybox /bin/busybox; do
        if [ -x "${candidate}" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}

# busybox 是否带某个 applet
# 注意：不能用 `busybox --list | grep -q`。调用方常带 set -o pipefail，
# grep -q 匹配后立即退出会让 busybox 收到 SIGPIPE（141），pipefail 下整条管道返回非 0，
# 于是"有该 applet"被误判成"没有"。这里先把列表读进变量再比较，不产生管道提前退出。
function cn_busybox_has() {
    local busybox_path=$1
    local applet_name=$2
    local applet_list
    applet_list=$("${busybox_path}" --list 2>/dev/null | tr '\n' ' ')
    case " ${applet_list} " in
    *" ${applet_name} "*) return 0 ;;
    *) return 1 ;;
    esac
}

# 这些 applet 优先用发行版自己的二进制，而不是 busybox 内建实现：
#   ip    busybox 版不支持 -br，用例断言依赖该输出格式
#   ping  busybox 版在容器内报 "permission denied (are you root?)"，即使容器是 root
# 其余 applet 用 busybox 内建即可（体积小、依赖少）
CN_FIXTURE_PREFER_HOST="${CN_FIXTURE_PREFER_HOST:-ip ping}"

# 某个 applet 在 busybox 里没有时，去哪个发行版包里找（离线、名字固定）
function cn_applet_package() {
    case "$1" in
    nc) printf 'nmap\n' ;;
    *) printf '\n' ;;
    esac
}

# 把宿主上的某个可执行文件及其动态依赖拷进 rootfs
function cn_copy_binary_into_rootfs() {
    local rootfs=$1
    local binary_path=$2
    local dep_path
    cp -f "${binary_path}" "${rootfs}/bin/$(basename "${binary_path}")" || return 1
    for dep_path in $(ldd "${binary_path}" 2>/dev/null | grep -oE '/[^[:space:]]+'); do
        mkdir -p "${rootfs}$(dirname "${dep_path}")"
        cp -f "${dep_path}" "${rootfs}${dep_path}" 2>/dev/null || return 1
    done
    return 0
}

# cn_build_base_image <work_dir> <applet...>
function cn_build_base_image() {
    local work_dir=$1
    shift
    local applets="$*"
    local rootfs="${work_dir}/cnbase-rootfs"
    local import_log="${work_dir}/cnbase-import.log"
    local busybox_path applet missing="" fallback_pkg fallback_bin dep_path

    if [ ! -x "$(cn_resolve_busybox 2>/dev/null)" ]; then
        DNF_INSTALL "busybox"
    fi
    busybox_path=$(cn_resolve_busybox) || {
        LOG_ERROR "fixture: 本发行版未提供 busybox，无法构建本地基础镜像"
        return 1
    }
    LOG_INFO "fixture: busybox=${busybox_path}（$("${busybox_path}" 2>&1 | head -n 1)）"

    rm -rf "${rootfs}"
    mkdir -p "${rootfs}/bin" "${rootfs}/lib" "${rootfs}/etc" "${rootfs}/tmp" "${rootfs}/proc" "${rootfs}/sys"
    cp -f "${busybox_path}" "${rootfs}/bin/busybox" || {
        LOG_ERROR "fixture: 复制 ${busybox_path} 失败"
        rm -rf "${rootfs}"
        return 1
    }
    for dep_path in $(ldd "${busybox_path}" 2>/dev/null | grep -oE '/[^[:space:]]+'); do
        mkdir -p "${rootfs}$(dirname "${dep_path}")"
        if ! cp -f "${dep_path}" "${rootfs}${dep_path}" 2>/dev/null; then
            LOG_ERROR "fixture: 复制 busybox 依赖失败 ${dep_path}"
            rm -rf "${rootfs}"
            return 1
        fi
    done

    for applet in ${applets}; do
        # 首选：该 applet 要求用发行版自己的实现
        case " ${CN_FIXTURE_PREFER_HOST} " in
        *" ${applet} "*)
            fallback_bin=$(command -v "${applet}" 2>/dev/null)
            if [ -n "${fallback_bin}" ]; then
                if ! cn_copy_binary_into_rootfs "${rootfs}" "${fallback_bin}"; then
                    LOG_ERROR "fixture: 复制 ${fallback_bin} 及其依赖失败"
                    rm -rf "${rootfs}"
                    return 1
                fi
                LOG_INFO "fixture: applet ${applet} 取自 ${fallback_bin}（按 PREFER_HOST 用发行版实现）"
                continue
            fi
            ;;
        esac
        if cn_busybox_has "${busybox_path}" "${applet}"; then
            ln -sf /bin/busybox "${rootfs}/bin/${applet}"
            continue
        fi
        # busybox 没有该 applet（例如 openEuler 的 busybox 不含 nc）：
        # 从发行版里对应的包取二进制，连同它的动态依赖一起放进镜像。
        fallback_pkg=$(cn_applet_package "${applet}")
        fallback_bin=$(command -v "${applet}" 2>/dev/null)
        if [ -z "${fallback_bin}" ] && [ -n "${fallback_pkg}" ]; then
            DNF_INSTALL "${fallback_pkg}"
            fallback_bin=$(command -v "${applet}" 2>/dev/null)
        fi
        if [ -n "${fallback_bin}" ]; then
            if ! cn_copy_binary_into_rootfs "${rootfs}" "${fallback_bin}"; then
                LOG_ERROR "fixture: 复制 ${fallback_bin} 及其依赖失败"
                rm -rf "${rootfs}"
                return 1
            fi
            LOG_INFO "fixture: applet ${applet} 取自 ${fallback_bin}（busybox 不含该 applet）"
            continue
        fi
        missing="${missing} ${applet}"
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "fixture: 无法提供 applet:${missing}（busybox 无、发行版也未找到提供者）"
        rm -rf "${rootfs}"
        return 1
    fi

    if ! tar -C "${rootfs}" -cf - . 2>"${import_log}" | podman import -c 'CMD ["/bin/sh"]' - "${CN_BASE_IMAGE}" >>"${import_log}" 2>&1; then
        LOG_ERROR "fixture: podman import 失败：$(tail -n 3 "${import_log}" | tr '\n' '|')"
        rm -rf "${rootfs}"
        return 1
    fi
    rm -rf "${rootfs}"
    CN_FIXTURE_BUILT=1
    LOG_INFO "fixture: 已构建 ${CN_BASE_IMAGE}（applets: ${applets}）"
    return 0
}

# cn_ensure_base_image <work_dir> <applet...>
function cn_ensure_base_image() {
    local work_dir=$1
    shift
    local applets="$*"
    local probe_out probe_rc

    if podman image exists "${CN_BASE_IMAGE}"; then
        LOG_INFO "fixture: 复用环境预置的本地镜像 ${CN_BASE_IMAGE}"
        # 不改 CN_FIXTURE_BUILT：本例此前若已自建，仍由它负责在 post_test 删除
    elif ! cn_build_base_image "${work_dir}" ${applets}; then
        return 1
    fi

    # 自证：容器里每个 applet 都要能解析到（预置镜像同样要验，不信任外部预置）
    probe_out=$(podman run --rm "${CN_BASE_IMAGE}" /bin/sh -c \
        'for t in '"${applets}"'; do command -v "$t" >/dev/null 2>&1 || printf "%s " "$t"; done' 2>"${work_dir}/cnbase-probe.log")
    probe_rc=$?
    if [ "${probe_rc}" -ne 0 ]; then
        LOG_ERROR "fixture: 镜像内 /bin/sh 无法执行（rc=${probe_rc}）：$(tail -n 3 "${work_dir}/cnbase-probe.log" | tr '\n' '|')"
        return 1
    fi
    if [ -n "${probe_out}" ]; then
        LOG_ERROR "fixture: 镜像内缺少命令:${probe_out}"
        return 1
    fi
    LOG_INFO "fixture: 镜像自证通过（applets: ${applets}）"
    return 0
}

# cn_release_base_image：只删除本用例自己构建的镜像，环境预置的不动
function cn_release_base_image() {
    if [ "${CN_FIXTURE_BUILT}" = "1" ]; then
        podman rmi -f "${CN_BASE_IMAGE}" >/dev/null 2>&1
        LOG_INFO "fixture: 已删除本用例构建的 ${CN_BASE_IMAGE}"
        CN_FIXTURE_BUILT=0
    fi
    return 0
}
