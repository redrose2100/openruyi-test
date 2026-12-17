#!/usr/bin/bash

# Copyright (c) 2024. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   changxuqing
# @Contact   :   changxuqing@uniontech.com
# @Date      :   2024/1/12
# @License   :   Mulan PSL v2
# @Desc      :   test python-wheel
# ############################################
# shellcheck disable=SC1090,SC2119

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
  LOG_INFO "Start environmental preparation."
  DNF_INSTALL "python3-wheel python3-pip python3-setuptools"
  mkdir -p /tmp/mypackage_src
  cat > /tmp/mypackage_src/setup.py << 'EOF'
import setuptools

setuptools.setup(
    name="mypackage",
    version="0.1",
    py_modules=["mymodule"],
)
EOF
  cat > /tmp/mypackage_src/mymodule.py << 'EOF'
def hello():
    return "hello from mypackage"
EOF
  LOG_INFO "End of environmental preparation!"
}

function run_test() {
  LOG_INFO "Start to run test."
  cd /tmp/mypackage_src && pip3 wheel . --no-index --no-build-isolation
  CHECK_RESULT $? 0 0 "pip3 wheel failed"
  wheel_file=$(ls -1 mypackage-*.whl 2>/dev/null | head -1)
  [ -n "${wheel_file}" ] && [ -s "${wheel_file}" ]
  CHECK_RESULT $? 0 0 "pip3 wheel did not produce a non-empty mypackage-*.whl"
  LOG_INFO "End of the test."
}

function post_test() {
  LOG_INFO "start environment cleanup."
  DNF_REMOVE
  rm -rf /tmp/mypackage_src ./*.whl
  LOG_INFO "Finish environment cleanup!"
}

main "$@"
