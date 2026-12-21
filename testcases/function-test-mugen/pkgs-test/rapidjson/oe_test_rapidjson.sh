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
# @Author    :   zhaozhengyang
# @Contact   :   zhaozhengyang@uniontech.com
# @Date      :   2023/04/11
# @License   :   Mulan PSL v2
# @Desc      :   test rapidjson
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
  LOG_INFO "Start environmental preparation."
  # rapidjson 只有 -devel 子包（rapidjson.spec:36 %package devel，头文件与 pkgconfig
  # 都在 devel 里），主包名在仓库里匹配不到任何二进制包。
  DNF_INSTALL "rapidjson-devel gcc-c++"
  rpm -q rapidjson-devel
  CHECK_RESULT $? 0 0 "rapidjson-devel is not installed, rapidjson headers are missing"
  LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
  LOG_INFO "Start to run test."
  g++ rapidjsontest.cpp -o rapidjsontest
  test -e rapidjsontest
  CHECK_RESULT $? 0 0 "rapidjsontest not exist"
  ./rapidjsontest 2>&1 | grep -i '{"project":"rapidjson","stars":11}'
  CHECK_RESULT $? 0 0 "rapidjson failure"
  LOG_INFO "End of the test."
}

function post_test() {
  LOG_INFO "start environment cleanup."
  DNF_REMOVE "$@"
  rm -rf rapidjsontest
  LOG_INFO "Finish environment cleanup!"
}

main "$@"
