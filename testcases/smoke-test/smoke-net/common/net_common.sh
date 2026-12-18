#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :  2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Shared lookup criteria for the smoke-net cases
# #############################################

# 回环名解析的判据只在这里写一份：地址可以是 127.0.0.0/8 全域（127.0.0.1 只是其中
# 一个取值），也可以是 ::1（压缩写法或全展开写法）；本镜像先返回 ::1 属合法排序，
# 不按 IPv4 单一族判红。
# 用法: loopback_hits <lookup-file>
function loopback_hits() {
    awk '($1 == "::1" || $1 ~ /^127\.[0-9]+\.[0-9]+\.[0-9]+$/ || $1 ~ /^0*:0*:0*:0*:0*:0*:0*:0*1$/) && $0 ~ /localhost/ {n++} END {print n + 0}' "$1"
}
