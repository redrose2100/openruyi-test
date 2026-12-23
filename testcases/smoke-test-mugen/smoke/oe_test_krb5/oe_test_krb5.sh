#!/usr/bin/bash

# Copyright (c) 2022 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   chengweibin
# @Contact   :   chengweibin@uniontech.com
# @Date      :   2022-10-08
# @License   :   Mulan PSL v2
# @Desc      :   smoke basic os test-krb5
# ############################################
source "$OET_PATH/libs/locallibs/common_lib.sh"


function pre_test(){
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "krb5"
    LOG_INFO "End of environmental preparation!"
}

# 管理服务单元名由发行版决定：RHEL 系 kadmin.service，Debian 系 krb5-admin-server.service，
# 本发行版 kadmind.service。命令名 kadmin 不是单元名，必须按 unit 是否存在来解析。
function resolve_admin_unit() {
    local unit
    for unit in kadmin.service kadmind.service; do
        if systemctl cat "$unit" >/dev/null 2>&1; then
            ADMIN_UNIT="$unit"
            return 0
        fi
    done
    return 1
}

function run_test() {
    LOG_INFO "Start testing..."
    ADMIN_UNIT=""
    resolve_admin_unit
    if [ -z "$ADMIN_UNIT" ]; then
        LOG_INFO "krb5 admin service unit not installed, fallback install krb5-server krb5-kdc"
        # DNF_INSTALL 失败时内部 exit 1，用子 shell 隔离，装包失败只告警；成功后补记录供 DNF_REMOVE 清理。
        if ( DNF_INSTALL "krb5-server krb5-kdc" ); then
            __installed_pkgs+=" krb5-server krb5-kdc"
        else
            LOG_WARN "fallback install krb5-server krb5-kdc failed, continue"
        fi
        resolve_admin_unit
    fi
    if [ -z "$ADMIN_UNIT" ]; then
        admin_unit_files=$(systemctl list-unit-files | grep -i kadmin)
        LOG_ERROR "krb5 admin service unit missing; tried kadmin.service and kadmind.service"
        LOG_ERROR "systemctl list-unit-files | grep -i kadmin output: [${admin_unit_files}]"
        CHECK_RESULT 1 0 0 "krb5 admin service unit missing; tried kadmin.service and kadmind.service; systemctl list-unit-files | grep -i kadmin output: [${admin_unit_files}]"
        return 1
    fi
    LOG_INFO "krb5 admin service unit: ${ADMIN_UNIT}"

    systemctl status krb5kdc  | grep "inactive"
    CHECK_RESULT $? 0 0 "krbekdc status abnormal"

    KCM=$(cat /etc/krb5.conf | grep default_ccache_name | awk '{print $3}')
    sed  -i "s/KCM/${KCM}/g" /etc/krb5.conf.d/kcm_default_ccache
    /usr/sbin/kdb5_util create -s -r EXAMPLE.COM << EOF
123
123
EOF
    re=$(ls /var/kerberos/krb5kdc/ | grep principal | wc -l)
    CHECK_RESULT ${re} 4 0 "krb5kdc config fail"

    systemctl start krb5kdc
    systemctl status krb5kdc | grep "running"
    CHECK_RESULT $? 0 0 "krb5kdc start success"

    systemctl start "$ADMIN_UNIT"
    systemctl status "$ADMIN_UNIT" | grep "running"
    CHECK_RESULT $? 0 0 "kadmin start success"

    kadmin.local << EOF
?
exit
EOF
    CHECK_RESULT $? 0 0 "kadmin config success"
    LOG_INFO "Finish test!"
}
function post_test(){
    LOG_INFO "start environment cleanup."
    systemctl stop krb5kdc
    if [ -n "$ADMIN_UNIT" ]; then
        systemctl stop "$ADMIN_UNIT"
    fi
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main $@
