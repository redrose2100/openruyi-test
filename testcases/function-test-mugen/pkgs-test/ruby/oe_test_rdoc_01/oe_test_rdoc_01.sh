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
# @Author    :   liujuan
# @Contact   :   lchutian@163.com
# @Date      :   2020/11/20
# @License   :   Mulan PSL v2
# @Desc      :   verify the uasge of rdoc command
# ############################################
# shellcheck disable=SC1091

source "../common/common_ruby.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL ruby
    # rdoc 6 起用户级 RI 目录改为 XDG 路径，直接探测而不是按发行版版本号写死
    path_rdoc=/root/.local/share/rdoc
    mkdir -p "$path_rdoc"
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rdoc --version | grep "[0-9]"
    CHECK_RESULT $? 0 0 "rdoc --version | grep \"[0-9]\" failed: rc=$?"
    rdoc --help | grep "Usage: rdoc"
    CHECK_RESULT $? 0 0 "rdoc --help | grep \"Usage: rdoc\" failed: rc=$?"
    rdoc_assert "rdoc -V" "Parsing sources" file doc/index.html -V ../common/main.rb
    test -d doc && rm -rf doc
    rdoc -q ../common/main.rb
    CHECK_RESULT $? 0 0 "rdoc -q ../common/main.rb failed: rc=$?"
    test -d doc && rm -rf doc
    rdoc ../common/main.rb --write-options
    CHECK_RESULT $? 0 0 "rdoc ../common/main.rb --write-options failed: rc=$?"
    rdoc_assert "rdoc --dry-run" "Parsing sources" absent doc ../common/main.rb --dry-run
    test -d doc
    CHECK_RESULT $? 1 0 "test -d doc should exit non-zero, expected rc=1, actual rc=$?"
    rdoc ../common/main.rb -D
    CHECK_RESULT $? 0 0 "rdoc ../common/main.rb -D failed: rc=$?"
    test -d doc && rm -rf doc
    rdoc_assert "rdoc --ignore-invalid" "Parsing sources" file doc/index.html ../common/main.rb --ignore-invalid
    rdoc_assert "rdoc -r" "Parsing sources" dirnonempty "$path_rdoc" ../common/main.rb -r
    test -n "$(ls -d $path_rdoc/Customer $path_rdoc/*/Customer 2>/dev/null)"
    CHECK_RESULT $? 0 0 "test -n \"\$(ls -d \$path_rdoc/Customer \$path_rdoc/*/Customer 2>/dev/null)\" failed: rc=$?"
    test -f $path_rdoc/cache.ri -o -f $path_rdoc/created.rid
    CHECK_RESULT $? 0 0 "test -f \$path_rdoc/cache.ri -o -f \$path_rdoc/created.rid failed: rc=$?"
    rdoc_assert "rdoc -R" "Parsing sources" dirnonempty /usr/share/ri ../common/main.rb -R
    # rdoc 7 起系统级 RI 目录带 ruby ABI 版本号，如 /usr/share/ri/4.0.0/site
    ls -d /usr/share/ri/*/site/Customer /usr/share/ri/site/Customer >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "ls -d /usr/share/ri/*/site/Customer /usr/share/ri/site/Customer >/dev/null 2>&1 failed: rc=$?"
    test -n "$(ls /usr/share/ri/*/site/cache.ri /usr/share/ri/*/site/created.rid /usr/share/ri/site/cache.ri /usr/share/ri/site/created.rid 2>/dev/null)"
    CHECK_RESULT $? 0 0 "test -n \"\$(ls /usr/share/ri/*/site/cache.ri /usr/share/ri/*/site/created.rid /usr/share/ri/site/cache.ri /usr/share/ri/site/created.rid 2>/dev/null)\" failed: rc=$?"
    rdoc ../common/main.rb -c "UTF-8"
    CHECK_RESULT $? 0 0 "rdoc ../common/main.rb -c \"UTF-8\" failed: rc=$?"
    grep "UTF-8" doc/index.html
    CHECK_RESULT $? 0 0 "grep \"UTF-8\" doc/index.html failed: rc=$?"
    grep "UTF-8" doc/Customer.html
    CHECK_RESULT $? 0 0 "grep \"UTF-8\" doc/Customer.html failed: rc=$?"
    # rdoc 7 的 aliki 生成器不再输出 table_of_contents.html，改为校验文档中编码声明
    grep -rl "UTF-8" doc/ >/dev/null
    CHECK_RESULT $? 0 0 "grep -rl \"UTF-8\" doc/ >/dev/null failed: rc=$?"
    rm -rf doc
    rdoc ../common/main.rb -A
    CHECK_RESULT $? 0 0 "rdoc ../common/main.rb -A failed: rc=$?"
    test -d doc
    CHECK_RESULT $? 0 0 "expected doc to exist: $(ls -ld doc 2>&1 | head -1)"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    delete_files
    rm -rf /root/.rdoc/ .rdoc_options /usr/share/ri /root/.local
    DNF_REMOVE "$@"
    LOG_INFO "Finish restoring the test environment."
}

main "$@"
