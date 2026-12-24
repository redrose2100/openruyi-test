#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Desc      :   Background run container (run in background after creation)
# ############################################


source "${OET_PATH}/testcases/smoke-test-mugen/smoke-docker/common/prepare_docker.sh"
function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "docker-cli"
    pre_docker_env
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    containers_id=$(docker run -d "${Images_name}:${TEST_TAG}" /bin/sh -c "while true;do echo hello world;sleep 1;done")
    CHECK_RESULT $?

    docker inspect -f "{{.State.Status}}" "${containers_id}" | grep running
    CHECK_RESULT $?

    docker logs "${containers_id}" | grep "hello world"
    CHECK_RESULT $?

    # The loop must still be writing a few seconds later: a command that printed
    # once and exited would already pass the single hit above. This replaces the
    # tail that curled a public web site from inside the container, which needed
    # an external site; the property "the container keeps running" is the same
    # and stays observable on a host without network access.
    SLEEP_WAIT 5
    log_lines=$(docker logs "${containers_id}" 2>&1 | grep -c "hello world")
    [ "${log_lines}" -gt 1 ]
    CHECK_RESULT $? 0 0 "the container stopped echoing hello world (lines=${log_lines})"
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    clean_docker_env
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}

main "$@"
