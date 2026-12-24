#!/usr/bin/bash

# Copyright (c) 2026.Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-06-08
# @License   :   Mulan PSL v2
# @Desc      :   prepare docker
# ############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

# Every case in this suite runs a container. The image used to be downloaded
# (1204330377 B of tar.gz on riscv64, ~110 MB of tar.xz elsewhere) from a
# mirror; the transfer stopped at 91 % of it, so no case ever got an image, and
# a test case must not depend on an external site anyway. The image is now
# assembled from files this machine already has and imported by the local
# daemon, which makes the suite run offline.

LOCAL_IMAGE_REPO="openruyi-test"
LOCAL_IMAGE_TAG="local"
LOCAL_IMAGE="${LOCAL_IMAGE_REPO}:${LOCAL_IMAGE_TAG}"
# Staging paths live next to each other so cleanup cannot miss one of them.
LOCAL_IMAGE_DIR="/tmp/openruyi-test-local-rootfs"
LOCAL_IMAGE_TAR="/tmp/openruyi-test-local.tar"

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

# dockerd 不会因为装包而开始监听：日志里所有 docker 调用都报
# `failed to connect to the docker API at unix:///var/run/docker.sock`，
# 而 pre_test 从未启动过服务。这里显式起服务并断言它在跑。
function start_docker_daemon() {
    systemctl start docker
    if ! systemctl is-active docker >/dev/null 2>&1; then
        LOG_ERROR "docker daemon is not active after 'systemctl start docker'"
        systemctl status docker --no-pager
        journalctl -u docker -n 50 --no-pager
        CHECK_RESULT 1 0 0 "docker daemon is not running"
        return 1
    fi
    LOG_INFO "docker daemon is active"
    return 0
}

function pre_docker_env() {
    # avoid conflict between docker and containerd
    rm -rf /run/containerd
    DNF_INSTALL "docker tar"
    command -v docker >/dev/null 2>&1 && command -v dockerd >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "docker/dockerd are missing although the docker package install itself succeeded"
    start_docker_daemon || return 1
    clean_docker_env
    build_local_docker_image || return 1

    DEFAULT_RUN_CMD="/bin/bash"
    Images_name="${LOCAL_IMAGE_REPO}"
    TEST_TAG="${LOCAL_IMAGE_TAG}"
    LOG_INFO "the cases run ${LOCAL_IMAGE}, assembled from this machine's own files"
}

function run_docker_container() {
    containers_id=$(docker run -itd "${Images_name}:${TEST_TAG}" "${DEFAULT_RUN_CMD}")
    CHECK_RESULT $?
    docker inspect -f "{{.State.Status}}" "${containers_id}" | grep running
    CHECK_RESULT $?
}

# Every case creates containers and the local image in pre_test; post_test hands
# the daemon back empty, including the staging directory the image was packed
# from.
function clean_docker_env() {
    local ids

    ids=$(docker ps -aq 2>/dev/null)
    [ -n "${ids}" ] && docker rm -f ${ids} >/dev/null 2>&1
    ids=$(docker images -aq 2>/dev/null)
    [ -n "${ids}" ] && docker rmi -f ${ids} >/dev/null 2>&1
    rm -rf "${LOCAL_IMAGE_TAR}" "${LOCAL_IMAGE_DIR}"
    # avoid conflict between docker and containerd
    rm -rf /run/containerd
    return 0
}
