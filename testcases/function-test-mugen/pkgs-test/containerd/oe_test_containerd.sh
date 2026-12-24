#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   wulei
# @Contact   :   wulei@uniontech.com
# @Date      :   2023/04/03
# @License   :   Mulan PSL v2
# @Desc      :   containerd command validation
# ############################################
# shellcheck disable=SC1090,SC2009

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "procps"
    # containerd may conflict with docker, must clean it before enable containerd service
    rm -rf /run/containerd
    DEPS="containerd "
    if yum list | grep -q "docker-runc"; then
        DEPS+="docker-runc "
    else
        DEPS+="runc "
    fi
    DNF_INSTALL "${DEPS}"
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    nohup containerd &
    # rm -rf /run/containerd 后 socket 要等 containerd 起完才出现；旧实现启动后
    # 立刻 ctr pull，必然撞 "cannot access socket"。
    for _i in $(seq 1 60); do
        [ -S /run/containerd/containerd.sock ] && break
        sleep 1
    done
    if [ ! -S /run/containerd/containerd.sock ]; then
        LOG_ERROR "containerd socket /run/containerd/containerd.sock did not appear within 60s"
    fi
    if [[ ${NODE1_FRAME} == "riscv64" ]]; then
        image_name=m.daocloud.io/docker.io/busybox
        image_tag=latest
    else
        image_name=m.daocloud.io/docker.io/nginx
        image_tag=latest
    fi
    ctr images pull ${image_name}:${image_tag}
    ctr images ls | grep 'docker.io'
    CHECK_RESULT $? 0 0 "Image removal failed"
    # busybox 镜像默认的 sh 在没有 tty 时立刻退出，随后的 RUNNING 断言必失败；
    # 显式给一个长时间运行的命令。
    ctr c create ${image_name}:${image_tag} nginx-container -- sh -c "sleep 3600"
    ctr c ls | grep 'nginx-container'
    CHECK_RESULT $? 0 0 "Container creation failed"
    ctr t start -d nginx-container
    CHECK_RESULT $? 0 0 "Container startup failed"
    ctr t ls | grep 'nginx-container' | grep 'RUNNING'
    CHECK_RESULT $? 0 0 "Container not running"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ctr task kill nginx-container
    ctr c rm nginx-container
    umount -lf /run/containerd/io.containerd.runtime.v2.task/default/nginx-container/rootfs
    rm -rf "/run/containerd/io.containerd.runtime.v2.task/default/nginx-container"
    ctr images rm ${image_name}:${image_tag}
    ps -ef | grep -v 'grep' | grep 'containerd' | grep -v 'oe_test_containerd' | grep -v "mugen.sh" | awk '{print $2}' | xargs -I {} kill -9 {}
    DNF_REMOVE "$@"
    # containerd may conflict with docker, must clean it before enable docker service
    rm -rf /run/containerd
    LOG_INFO "Finish restoring the test environment."
}

main "$@"
