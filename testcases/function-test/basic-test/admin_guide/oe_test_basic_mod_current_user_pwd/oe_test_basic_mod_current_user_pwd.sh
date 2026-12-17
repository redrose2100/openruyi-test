#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020.04-09
# @License   :   Mulan PSL v2
# @Desc      :   User password modification_current user
# ############################################
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "openssh-clients selinux-tools"
    useradd test26
    passwd test26 <<EOF
${NODE1_PASSWORD}
${NODE1_PASSWORD}
EOF
    LOG_INFO "Environmental preparation is over."
}
function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase!"
    echo test >/home/tmp
    su test26 -c "mkdir -p /tmp/tmp26"
    CHECK_RESULT $?
    expect -c"
        spawn scp /home/tmp test26@${NODE1_IPV4}:/tmp/tmp26
        expect {
                \"*)?\"  {
                        send \"yes\r\"
                        exp_continue
                }
                \"*assword:*\"  {
                        send \"${NODE1_PASSWORD}\r\"
                        exp_continue
                }
}
"
    CHECK_RESULT $? 0 0 "The scp to the remote host failed"
    LOG_INFO "Diagnostics: remote copy: $(SSH_CMD "ls -l /tmp/tmp26/tmp" "${NODE1_IPV4}" "${NODE1_PASSWORD}" 2>&1)"
    SSH_CMD "ls /tmp/tmp26/tmp" "${NODE1_IPV4}" "${NODE1_PASSWORD}"
    CHECK_RESULT $? 0 0 "The remote copy /tmp/tmp26/tmp is missing on ${NODE1_IPV4}"
    test -s /home/tmp
    CHECK_RESULT $? 0 0 "The local source file /home/tmp is missing or empty"
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    userdel -r test26
    rm -rf /tmp/tmp26 /home/tmp
    LOG_INFO "Finish environment cleanup."
}

main $@
