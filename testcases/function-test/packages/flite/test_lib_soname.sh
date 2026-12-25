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
# @License   :   Mulan PSL v2
# @Desc      :   包级检查 flite: 共享库 soname libflite.so.1 libflite.so.2 libflite_cmu_grapheme_lang.so.1 libflite_cmu_grapheme_lang.so.2 libflite_cmu_grapheme_lex.so.1 libflite_cmu_grapheme_lex.so.2 libflite_cmu_indic_lang.so.1 libflite_cmu_indic_lang.so.2 libflite_cmu_indic_lex.so.1 libflite_cmu_indic_lex.so.2 libflite_cmu_time_awb.so.1 libflite_cmu_time_awb.so.2 libflite_cmu_us_awb.so.1 libflite_cmu_us_awb.so.2 libflite_cmu_us_kal.so.1 libflite_cmu_us_kal.so.2 libflite_cmu_us_kal16.so.1 libflite_cmu_us_kal16.so.2 libflite_cmu_us_rms.so.1 libflite_cmu_us_rms.so.2 libflite_cmu_us_slt.so.1 libflite_cmu_us_slt.so.2 libflite_cmulex.so.1 libflite_cmulex.so.2 libflite_usenglish.so.1 libflite_usenglish.so.2 可被 ldconfig 解析，ldd 输出无 not found
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="flite"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    check_lib "${PKG}" libflite.so.1 libflite.so.2 libflite_cmu_grapheme_lang.so.1 libflite_cmu_grapheme_lang.so.2 libflite_cmu_grapheme_lex.so.1 libflite_cmu_grapheme_lex.so.2 libflite_cmu_indic_lang.so.1 libflite_cmu_indic_lang.so.2 libflite_cmu_indic_lex.so.1 libflite_cmu_indic_lex.so.2 libflite_cmu_time_awb.so.1 libflite_cmu_time_awb.so.2 libflite_cmu_us_awb.so.1 libflite_cmu_us_awb.so.2 libflite_cmu_us_kal.so.1 libflite_cmu_us_kal.so.2 libflite_cmu_us_kal16.so.1 libflite_cmu_us_kal16.so.2 libflite_cmu_us_rms.so.1 libflite_cmu_us_rms.so.2 libflite_cmu_us_slt.so.1 libflite_cmu_us_slt.so.2 libflite_cmulex.so.1 libflite_cmulex.so.2 libflite_usenglish.so.1 libflite_usenglish.so.2
    LOG_INFO "End to run test."
    return 0
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
