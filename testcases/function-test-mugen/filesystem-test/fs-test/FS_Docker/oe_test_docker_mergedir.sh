#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   @meitingli
#@Contact   	:   bubble_mt@outlook.com
#@Date      	:   2021-06-07
#@License   	:   Mulan PSL v2
#@Desc      	:   write file on docker MergedDir
#####################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source ./common.sh

function config_params() {
    LOG_INFO "Start to config params of the case."
    EXECUTE_T="20m"
    LOG_INFO "End to config params of the case."
}

function pre_test() {
    LOG_INFO "Start to prepare the database config."
    DNF_INSTALL "moby docker-cli"
    command -v docker >/dev/null 2>&1 && command -v dockerd >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "docker client/daemon binaries are missing after installing moby and docker-cli"
    cur_lang=$LANG
    export LANG=en_US.UTF-8
    systemctl start docker
    SLEEP_WAIT 3
    build_local_docker_image || exit 1
    image_id=$(docker images -q "${LOCAL_IMAGE}")
    mkdir -p /home/docker_dir
    docker_id=$(docker create -it -v /home/docker_dir:/home/common "${image_id}" /bin/bash)
    merge_dir=$(docker inspect "$docker_id" | grep MergedDir | awk '{print $2}' | cut -d '"' -f 2)
    LOG_INFO "Finish to prepare the database config."
}

function run_test() {
    LOG_INFO "Start to run test."
    ls -l "$merge_dir" 2>&1
    CHECK_RESULT $? 2 0 "MergedDir exists unexpectly when docker doesn't start."
    docker start "$docker_id"
    ls -l "$merge_dir"
    CHECK_RESULT $? 0 0 "MergedDir exists unexpectly when docker start."
    echo "testfile" > "$merge_dir/testfile"
    CHECK_RESULT $? 0 0 "Write file to merge_dir failed."
    docker start "$docker_id"
    docker exec -t "$docker_id" /bin/bash -c 'cat /testfile | grep testfile'
    CHECK_RESULT $? 0 0 "Check file in docker failed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    docker rm -f "${docker_id}"
    cleanup_local_docker_image
    DNF_REMOVE "$@"
    rm -rf /home/docker_dir
    export LANG=$cur_lang
    LOG_INFO "End to restore the test environment."
}

main "$@"

