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
# @Desc   : container-virt 域的公共执行层（不是用例；文件名以 _lib.sh 结尾，
#           check_suite_cases.py 按 NON_CASE_SCRIPT_SUFFIXES 排除，不计入 examples）。
#           职责：装/探测 podman、用**本地现造**的 rootfs 打 tar 后 `podman import`
#           造镜像（不连外站、不拉 docker.io）、清容器与镜像。
#
# 镜像口径：优先用发行版自带的 busybox 造最小 rootfs；busybox 不在时退回复制
# 宿主的一小组二进制及其 ldd 依赖（sh/cat/stat/id/ls/sleep/readlink），仍然完全本地。
# cat 来自 coreutils（部分发行版只装到 /usr/bin），复制后统一补 /bin/<name> 软链。
# #############################################

CV_PODMAN_ARGS=()
CV_IMAGE=""
CV_ROOTFS=""

# cv_require_podman <output_file>
#   podman 缺失先 DNF_INSTALL；`podman info` 失败时退回 vfs 存储驱动再试一次；
#   两轮都失败才判红并打印 podman info 原文（区分"装不上"与"存储不可用"）。
function cv_require_podman() {
    local info_out=$1
    if ! command -v podman >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "podman crun containers-common") || install_rc=$?
        if ! command -v podman >/dev/null 2>&1; then
            LOG_ERROR "前置缺失: podman 不可用 (DNF_INSTALL \"podman crun containers-common\" rc=${install_rc}); dnf list --available podman: $(timeout 60 dnf list --available podman 2>&1 | tail -n 5 | tr '\n' '|')"
            exit 1
        fi
    fi

    CV_PODMAN_ARGS=()
    if ! timeout 120 podman info >"${info_out}" 2>&1; then
        if timeout 120 podman --storage-driver=vfs info >"${info_out}.vfs" 2>&1; then
            CV_PODMAN_ARGS=(--storage-driver=vfs)
            LOG_WARN "overlay 不可用, 退回 --storage-driver=vfs"
        fi
    fi
    if ! timeout 120 podman "${CV_PODMAN_ARGS[@]}" info >"${info_out}" 2>&1; then
        LOG_ERROR "前置失败: podman 存储不可用, podman info 返回非 0 (期望 rc=0); dnf list --available podman: $(timeout 60 dnf list --available podman 2>&1 | tail -n 3 | tr '\n' '|'); podman info 原文: $(tr '\n' '|' <"${info_out}" | head -c 800)"
        exit 1
    fi
    LOG_INFO "podman: $(command -v podman) $(podman --version 2>&1 | head -n 1) 存储驱动参数='${CV_PODMAN_ARGS[*]}'"
}

function cv_podman() {
    timeout 240 podman "${CV_PODMAN_ARGS[@]}" "$@"
}

# cv_make_rootfs <rootfs_dir>
#   busybox 在仓就只用 busybox（含 /bin/sh 与全部 applet）；否则复制宿主的
#   最小二进制集合 + ldd 依赖。两条路都不联网。
function cv_make_rootfs() {
    local root=$1 bin lib src busybox=""
    # cat 来自 coreutils；宿主机缺它时先补包，镜像里才有可用的 cat。
    if ! command -v cat >/dev/null 2>&1; then
        LOG_WARN "宿主机缺 cat (通常来自 coreutils), 尝试 DNF_INSTALL coreutils"
        (DNF_INSTALL "coreutils") || LOG_WARN "DNF_INSTALL coreutils 未成功"
    fi
    busybox=$(command -v busybox 2>/dev/null)
    timeout 30 mkdir -p "${root}/bin" "${root}/usr/bin" "${root}/etc" "${root}/tmp" "${root}/root" "${root}/proc"

    if [ -n "${busybox}" ]; then
        timeout 60 cp -f "${busybox}" "${root}/bin/busybox"
        timeout 30 chmod 0755 "${root}/bin/busybox"
        for bin in sh cat stat id ls sleep chmod; do
            timeout 30 ln -sf /bin/busybox "${root}/bin/${bin}"
        done
    else
        for bin in sh cat stat id ls sleep readlink; do
            src=$(command -v "${bin}" 2>/dev/null)
            [ -n "${src}" ] || continue
            # 走真实路径复制，再按命令名补 /bin/<name> 软链：/bin 与 /usr/bin
            # 在不同发行版里指向不同位置，容器内只认 PATH 里的命令名。
            timeout 30 mkdir -p "${root}$(dirname "${src}")" "${root}/bin"
            timeout 60 cp -f "$(readlink -f "${src}")" "${root}${src}" 2>/dev/null || continue
            timeout 30 chmod 0755 "${root}${src}" 2>/dev/null || true
            if [ "${src}" != "/bin/${bin}" ]; then
                timeout 30 ln -sf "${src}" "${root}/bin/${bin}" 2>/dev/null || true
            fi
            for lib in $(timeout 30 ldd "$(readlink -f "${src}")" 2>/dev/null | awk '/^\//{print $1} /=> \//{print $3}'); do
                [ -e "${lib}" ] || continue
                timeout 30 mkdir -p "${root}$(dirname "${lib}")"
                timeout 30 cp -f "$(readlink -f "${lib}")" "${root}${lib}" 2>/dev/null || true
            done
        done
    fi

    printf 'root:x:0:0:root:/root:/bin/sh\nnobody:x:65534:65534:nobody:/:/bin/sh\n' >"${root}/etc/passwd"
    printf 'root:x:0:\nnobody:x:65534:\n' >"${root}/etc/group"
    timeout 30 chmod 0644 "${root}/etc/passwd" "${root}/etc/group"
    if [ ! -x "${root}/bin/sh" ] && [ ! -e "${root}/usr/bin/sh" ] && [ ! -e "${root}/bin/busybox" ]; then
        LOG_ERROR "造 rootfs 失败: 生成物里没有 /bin/sh (期望 busybox 或宿主 /bin/sh 被复制, 实测 $(timeout 10 ls -1 "${root}/bin" 2>&1 | tr '\n' '|'))"
        exit 1
    fi
}

# cv_import_image <rootfs_dir> <image_ref>
#   tar 通过管道喂给 `podman import`，不落压缩包、不联网。
function cv_import_image() {
    local root=$1 ref=$2
    CV_IMAGE=${ref}
    if ! tar -C "${root}" -cf - . 2>"${root}.tar.err" | cv_podman import - "${ref}" >"${root}.import.out" 2>&1; then
        LOG_ERROR "造镜像失败: podman import 返回非 0 (期望 rc=0); tar stderr: $(tr '\n' '|' <"${root}.tar.err" | head -c 300); import 输出: $(tr '\n' '|' <"${root}.import.out" | head -c 500); podman info 片段: $(cv_podman info --format '{{.Store.GraphRoot}} {{.Store.GraphDriverName}}' 2>&1 | tr '\n' '|')"
        exit 1
    fi
    LOG_INFO "本地镜像已造好: ${ref} ($(cv_podman images --format '{{.Repository}}:{{.Tag}} {{.Size}}' 2>/dev/null | grep -F "${ref}" | head -n 1))"
}

# cv_prepare_image <work_dir> <tag> [helper_bin]
#   一次做完 rootfs + import；helper_bin 非空时把它（连同 ldd 依赖）复制成
#   rootfs 里的 /usr/bin/esc-id 并 chmod 4755（用于 setuid 场景）。
#   SUID 位在造 rootfs 时就显式打上，并在这里断言确实生效：连这一步都不成立时
#   是脚本自己没造出夹具，不是被测产品的问题，所以判红也不对，但仍要留痕。
function cv_prepare_image() {
    local work=$1 tag=$2 helper=${3-} bin_src="" bin_real="" lib=""
    CV_ROOTFS="${work}/rootfs"
    cv_make_rootfs "${CV_ROOTFS}"
    if [ -n "${helper}" ]; then
        bin_src=$(command -v "${helper}" 2>/dev/null)
        if [ -z "${bin_src}" ]; then
            LOG_ERROR "造 rootfs 失败: 宿主机没有 ${helper} 可用于 setuid 对照 (期望 command -v ${helper} 非空)"
            exit 1
        fi
        bin_real=$(readlink -f "${bin_src}")
        timeout 30 cp -f "${bin_real}" "${CV_ROOTFS}/usr/bin/esc-id"
        # 只复制二进制时，最小 rootfs 里缺动态库会让对照二进制直接 exec 失败，
        # 症状会被算成"对照没提权"。这里把 ldd 依赖一并放进镜像。
        for lib in $(timeout 30 ldd "${bin_real}" 2>/dev/null | awk '/^\//{print $1} /=> \//{print $3}'); do
            [ -e "${lib}" ] || continue
            timeout 30 mkdir -p "${CV_ROOTFS}$(dirname "${lib}")"
            timeout 30 cp -f "$(readlink -f "${lib}")" "${CV_ROOTFS}${lib}" 2>/dev/null
        done
        timeout 30 chmod 4755 "${CV_ROOTFS}/usr/bin/esc-id"
        if [ ! -u "${CV_ROOTFS}/usr/bin/esc-id" ]; then
            LOG_ERROR "造 rootfs 失败: SUID 对照 ${CV_ROOTFS}/usr/bin/esc-id 未带上 setuid 位 (期望 chmod 4755 生效, 实测 $(timeout 10 stat -c '%a %U:%G' "${CV_ROOTFS}/usr/bin/esc-id" 2>&1 | tr '\n' '|'))"
            exit 1
        fi
        LOG_INFO "SUID 对照已放入 rootfs: /usr/bin/esc-id mode=$(timeout 10 stat -c '%a' "${CV_ROOTFS}/usr/bin/esc-id" 2>/dev/null) 来源=$(basename "${bin_real}")"
    fi
    cv_import_image "${CV_ROOTFS}" "localhost/sec-cv-test:${tag}"
}

# cv_require_container_fixture <work_dir>
#   在造好的镜像里跑最小夹具探测：/bin/sh 能起、cat 能读 /proc（cv_01 读 uid_map、
#   cv_03 读 status、cv_07 读 stat/readlink，共同前提就是这条）。
#   探测失败说明本机的 podman run / 镜像 / 挂载不可用，不是被测产品的缺陷：
#   打 skip_reason=container-fixture-broken + exit 255，不判红。
#   探测的 stderr 走独立文件，宿主的 xtrace 不会混进这条证据。
function cv_require_container_fixture() {
    local work=$1
    local out="${work}/fixture.out" err="${work}/fixture.err"
    if ! cv_podman run --rm --network=none "${CV_IMAGE}" /bin/sh -c 'cat /proc/self/uid_map >/dev/null 2>&1 && echo ok' >"${out}" 2>"${err}"; then
        LOG_WARN "skip_reason=container-fixture-broken"
        LOG_WARN "夹具前置探测失败: 镜像 ${CV_IMAGE} 内 /bin/sh -c 'cat /proc/self/uid_map' 不可用 (期望 rc=0); stdout: $(tr '\n' '|' <"${out}" | head -c 200); stderr 原文: $(tr '\n' '|' <"${err}" | head -c 300)"
        exit 255
    fi
    LOG_INFO "夹具前置探测通过: ${CV_IMAGE} 内 sh/cat 与 /proc 可用 ($(tr '\n' '|' <"${out}" | head -c 100))"
}

# 镜像内 SUID 扫描的唯一口径：
#   逐目录展开后用 `ls -ld` 的模式串第 4 位（s=有 x 的 setuid，S=无 x 的 setuid）判定。
#   不依赖 find -perm（busybox 可能未编入 FEATURE_FIND_PERM），也不依赖 cut
#   （最小 rootfs 里没有 cut）：这两种依赖正是 243 轮扫出 0 个的根因。
#   /bin/ls 在两条造 rootfs 路径下都必然存在。
CV_SUID_SCAN_CMD='for f in /usr/bin/esc-id /bin/* /usr/bin/* /sbin/* /usr/sbin/* /usr/libexec/* /usr/local/bin/*; do [ -f "$f" ] || continue; l=$(ls -ld "$f" 2>/dev/null) || continue; case "$l" in ???[sS]*) echo "$f ${l%% *}";; esac; done'

# cv_scan_suid <out_file> <err_file>
#   在镜像内按 CV_SUID_SCAN_CMD 枚举 SUID 可执行，逐行写 "<path> <mode>"。
#   返回 podman run 的 rc：rc=0 且输出为空 = 镜像里确实没有 SUID（夹具不完整）；
#   rc≠0 = 探测本身没跑起来（容器/镜像不可用）。两种情况都由调用方分别处理。
function cv_scan_suid() {
    local out=$1 err=$2
    cv_podman run --rm --network=none "${CV_IMAGE}" /bin/sh -c "${CV_SUID_SCAN_CMD}" >"${out}" 2>"${err}"
}

function cv_rm_container() {
    local name=$1
    [ -n "${name}" ] || return 0
    timeout 120 podman "${CV_PODMAN_ARGS[@]}" rm -f "${name}" >/dev/null 2>&1 || LOG_WARN "post_test: podman rm -f ${name} 未成功 (容器可能已退出并自动删除)"
}

function cv_rm_image() {
    local ref=$1
    [ -n "${ref}" ] || return 0
    timeout 120 podman "${CV_PODMAN_ARGS[@]}" rmi -f "${ref}" >/dev/null 2>&1 || LOG_WARN "post_test: podman rmi -f ${ref} 未成功 (镜像可能已不存在)"
}

# cv_cleanup <container_name> <work_dir>
function cv_cleanup() {
    local name=${1-} work=${2-}
    cv_rm_container "${name}"
    cv_rm_image "${CV_IMAGE}"
    CV_IMAGE=""
    if [ -n "${work}" ]; then
        timeout 30 rm -rf "${work}"
    fi
}
