#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   doraemon2020
#@Contact   	:   xcl_job@163.com
#@Date      	:   2020-10-16
#@License   	:   Mulan PSL v2
#@Desc      	:   The command rst2latex parameter coverage test of the python-docutils package
#####################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    cp -r ../common/testfile_tex.rst ./testfile.rst
    DNF_INSTALL "python-docutils"
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rst2latex --table-style=booktabs testfile.rst test1.tex &&
        grep 'toprule' test1.tex
    CHECK_RESULT $? 0 0 "grep 'toprule' test1.tex failed: rc=$?"
    rst2latex --use-docutils-toc testfile.rst test2.tex &&
        grep -i 'DUtitle.*contents' test2.tex
    CHECK_RESULT $? 0 0 "grep -i 'DUtitle.*contents' test2.tex failed: rc=$?"
    rst2latex --use-part-section testfile.rst test3.tex &&
        grep 'part{Title 1' test3.tex
    CHECK_RESULT $? 0 0 "grep 'part{Title 1' test3.tex failed: rc=$?"
    rst2latex --font-encoding=OT1 testfile.rst test4.tex &&
        grep 'usepackage\[OT1\]{fontenc}' test4.tex
    CHECK_RESULT $? 0 0 "grep 'usepackage\[OT1\]{fontenc}' test4.tex failed: rc=$?"
    rst2latex --use-latex-docinfo testfile.rst test5.tex &&
        grep 'author{TESTER}' test5.tex
    CHECK_RESULT $? 0 0 "grep 'author{TESTER}' test5.tex failed: rc=$?"
    rst2latex -V | grep "$(rpm -qa python3-docutils | awk -F "-" '{print$3}')"
    CHECK_RESULT $? 0 0 "rst2latex -V | grep \"\$(rpm -qa python3-docutils | awk -F \"-\" '{print\$3}')\" failed: rc=$?"
    rst2latex -h | grep 'Usage'
    CHECK_RESULT $? 0 0 "rst2latex -h | grep 'Usage' failed: rc=$?"
    rst2latex --hyperlink-color=red testfile.rst test8.tex &&
        grep 'urlcolor=red' test8.tex
    CHECK_RESULT $? 0 0 "grep 'urlcolor=red' test8.tex failed: rc=$?"
    rst2latex --hyperref-options=hyperref testfile.rst test9.tex &&
        grep -E 'usepackage\[.*,hyperref\]{hyperref}' test9.tex
    CHECK_RESULT $? 0 0 "grep -E 'usepackage\[.*,hyperref\]{hyperref}' test9.tex failed: rc=$?"
    rst2latex --reference-label=ref* testfile.rst test10.tex &&
        grep 'hyperref\[cit1\]{\\ref\*{cit1}}' test10.tex
    CHECK_RESULT $? 0 0 "grep 'hyperref\[cit1\]{\\ref\*{cit1}}' test10.tex failed: rc=$?"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    rm -rf ./*.tex ./*.rst ./*.log ./*.sty
    export LANG=${OLD_LANG}
    LOG_INFO "Finish restoring the test environment."
}

main "$@"
