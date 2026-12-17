#!/usr/bin/bash

# Copyright (c) 2023 Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Date      :   2023.3.9
# @License   :   Mulan PSL v2
# @Desc      :   Xmlsec1 Encrypt xml
# ############################################
# shellcheck disable=SC2046
source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # xmlsec-devel 提供 /usr/include/xmlsec1 头文件，libxml2-devel/libxslt-devel
    # 提供 xml2-config/xslt-config，缺一则编译必然失败。
    DNF_INSTALL "xmlsec xmlsec-openssl xmlsec-openssl-devel xmlsec-devel libxml2-devel libxslt-devel gcc unzip"
    pwd=$(pwd)
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # /usr/include/libxml 由 libxml2-devel 提供，不能重复创建或删除；
    # 只补建 xmlsec 兼容软链，-sfn 保证幂等。
    ln -sfn /usr/include/xmlsec1/xmlsec /usr/include/xmlsec
    CHECK_RESULT $? 0 0 "execution failed"
    unzip xmlsec1.zip
    cd xmlsec1 || exit
    gcc $(xml2-config --cflags --libs) $(xslt-config --cflags --libs) -lxmlsec1 -g -D__XMLSEC_FUNCTION__=__FUNCTION__ -DXMLSEC_NO_XKMS=1 -DXMLSEC_CRYPTO_OPENSSL -DXMLSEC_CRYPTO_DYNAMIC_LOADING=1 -DUNIX_SOCKETS -DXMLSEC_NO_SIZE_T "-DxmlSecCryptoAppKeyLoad(filename,format,pwd,cb,ctx)=xmlSecCryptoAppKeyLoadEx(filename,xmlSecKeyDataTypePrivate,format,pwd,cb,ctx)" sign.c -o sign1
    CHECK_RESULT $? 0 0 "execution failed"
    ./sign1 sign1-tmpl.xml rsakey.pem > sign1-res.xml
    CHECK_RESULT $? 0 0 "execution failed"
    cat sign1-res.xml
    CHECK_RESULT $? 0 0 "execution failed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cd "$pwd" || exit
    rm -rf xmlsec1 /usr/include/xmlsec
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"