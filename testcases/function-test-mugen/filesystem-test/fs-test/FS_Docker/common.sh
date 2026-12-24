#!/usr/bin/bash

# Copyright (c) 2026. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
# @Desc    :   build the docker image the FS_Docker cases run, from local files
#####################################

# This suite runs one container per case. It used to download a finished image
# first (1204330377 B of tar.gz for riscv64, 115 MB of tar.xz otherwise) from a
# mirror. That made the suite depend on an external site, and on the lab network
# the transfer stopped between 596 MB and 827 MB, so no case ever got a usable
# image. The image is now assembled from files this machine already has and
# imported by the local daemon, so the suite needs no network at all.

LOCAL_IMAGE_REPO="openruyi-test"
LOCAL_IMAGE_TAG="local"
LOCAL_IMAGE="${LOCAL_IMAGE_REPO}:${LOCAL_IMAGE_TAG}"
# Staging paths live next to each other so cleanup cannot miss one of them.
LOCAL_IMAGE_DIR="/tmp/openruyi-test-local-rootfs"
LOCAL_IMAGE_TAR="/tmp/openruyi-test-local.tar"
# Repository name the cases grep for in `docker images`.
TEST_IMAGE="${LOCAL_IMAGE_REPO}"

# Commands the cases run inside the container: /bin/bash as the entry command,
# plus the core utilities they call with `docker exec`. /bin/sh travels with
# /bin/bash because the cases also exec it explicitly.
LOCAL_IMAGE_BINS="/bin/bash /bin/sh /bin/ls /bin/cat /bin/grep /bin/echo /bin/df /bin/sleep /bin/touch /bin/true /bin/mkdir /bin/cp /bin/rm"

# Copy one host file plus every shared object it is linked against, keeping the
# absolute layout so the loader finds them inside the container as well.
function __local_image_add_file() {
    local rootfs="$1"
    local path="$2"
    local lib
    local -a libs

    cp -L --parents "${path}" "${rootfs}/" || return 1
    mapfile -t libs < <(ldd "${path}" 2>/dev/null | awk '/=> \//{print $3} /^[[:space:]]*\//{print $1}')
    for lib in "${libs[@]}"; do
        [ -n "${lib}" ] || continue
        cp -L --parents "${lib}" "${rootfs}/" || return 1
    done
    return 0
}

# Stage a rootfs a container can boot from: the binaries above, their libraries,
# the account files `ls`/`df` expect and the directories docker mounts into.
function __local_image_build_rootfs() {
    local rootfs="${LOCAL_IMAGE_DIR}"
    local path

    rm -rf "${rootfs}"
    mkdir -p "${rootfs}/bin" "${rootfs}/etc" "${rootfs}/proc" "${rootfs}/root" "${rootfs}/tmp" || return 1
    chmod 1777 "${rootfs}/tmp"
    for path in ${LOCAL_IMAGE_BINS}; do
        if [ ! -x "${path}" ]; then
            LOG_ERROR "cannot build ${LOCAL_IMAGE}: ${path} is missing or not executable"
            return 1
        fi
        if ! __local_image_add_file "${rootfs}" "${path}"; then
            LOG_ERROR "cannot build ${LOCAL_IMAGE}: staging ${path} and its libraries failed"
            return 1
        fi
    done
    for path in /etc/passwd /etc/group; do
        cp -L --parents "${path}" "${rootfs}/" || return 1
    done
    # A distribution image ships an interactive prompt that shows the working
    # directory; bash otherwise falls back to `bash-5.1# `. The staged rootfs
    # carries the same one-liner so an attached shell looks like the real one.
    cat > "${rootfs}/root/.bashrc" <<'EOF'
PS1='[\u@\h \w]\$ '
EOF
    return 0
}

# Make sure ${LOCAL_IMAGE} exists and can actually run the commands the cases
# call. A host that cannot produce a working image has to fail here: letting the
# case continue would report a docker error that has nothing to do with what the
# case tests.
function build_local_docker_image() {
    local rc

    if ! command -v ldd >/dev/null 2>&1; then
        LOG_ERROR "cannot build ${LOCAL_IMAGE}: ldd is missing, so the libraries of the staged binaries cannot be located"
        return 1
    fi
    if docker image inspect "${LOCAL_IMAGE}" >/dev/null 2>&1; then
        LOG_INFO "reuse ${LOCAL_IMAGE} left behind by an earlier case"
    else
        __local_image_build_rootfs || return 1
        if ! tar -C "${LOCAL_IMAGE_DIR}" -cf "${LOCAL_IMAGE_TAR}" .; then
            LOG_ERROR "cannot build ${LOCAL_IMAGE}: packing ${LOCAL_IMAGE_DIR} failed"
            return 1
        fi
        if ! docker import -c 'CMD ["/bin/sh"]' "${LOCAL_IMAGE_TAR}" "${LOCAL_IMAGE}" >/dev/null; then
            LOG_ERROR "cannot build ${LOCAL_IMAGE}: docker import of ${LOCAL_IMAGE_TAR} failed"
            return 1
        fi
        LOG_INFO "imported ${LOCAL_IMAGE} from $(stat -c %s "${LOCAL_IMAGE_TAR}") bytes of this machine's own files"
    fi
    docker run --rm "${LOCAL_IMAGE}" /bin/bash -c 'ls / >/dev/null && df -iT >/dev/null && touch /tmp/local_image_ok' >/dev/null 2>&1
    rc=$?
    if [ "${rc}" -ne 0 ]; then
        LOG_ERROR "${LOCAL_IMAGE} cannot run ls/df/touch inside a container (rc=${rc}); refusing to run the case on a broken image"
        return 1
    fi
    return 0
}

# The image is created in pre_test, so post_test has to take it away again:
# a leftover image would hide a failed build in the next case.
function cleanup_local_docker_image() {
    docker rmi -f "${LOCAL_IMAGE}" >/dev/null 2>&1
    rm -rf "${LOCAL_IMAGE_TAR}" "${LOCAL_IMAGE_DIR}"
}
