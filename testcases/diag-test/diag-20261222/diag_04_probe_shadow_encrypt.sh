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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   Diag probe: is yescrypt ENCRYPT_METHOD effective (build vs runtime)?
#                 Prints evidence only; asserts nothing about the product.
#                 Sole write: creates and removes the throwaway user shprobe.
# @TC        :   TC-DIAG-SHADOW-ENCRYPT
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    local hash py_out lib_hits
    local probe_done=0

    # 1) What login.defs asks for.
    LOG_INFO "SHPROBE login_defs $(grep -E '^[[:space:]]*ENCRYPT_METHOD' /etc/login.defs 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    # 2) Hash prefix of existing accounts. "$y$" = yescrypt, no prefix = DES, "$6$" = SHA512.
    #    One statement per account on purpose: the count below must be readable off the
    #    source, not inferred from how many times a loop happens to iterate.
    hash=$(getent shadow root 2>&1 | cut -d: -f2)
    LOG_INFO "SHPROBE hash user=root prefix='$(printf '%s' "${hash}" | cut -c1-3)' len=${#hash}" || true
    probe_done=$((probe_done + 1))

    hash=$(getent shadow openruyi 2>&1 | cut -d: -f2)
    LOG_INFO "SHPROBE hash user=openruyi prefix='$(printf '%s' "${hash}" | cut -c1-3)' len=${#hash}" || true
    probe_done=$((probe_done + 1))

    # 3) Does the shipped binary know yescrypt at all? (build option evidence)
    LOG_INFO "SHPROBE strings_chpasswd $(strings /usr/sbin/chpasswd 2>/dev/null | grep -c yescrypt)" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "SHPROBE strings_passwd $(strings /usr/sbin/passwd 2>/dev/null | grep -c yescrypt)" || true
    probe_done=$((probe_done + 1))

    # 4) Versions/build of the packages that own those binaries.
    LOG_INFO "SHPROBE rpm $(rpm -q shadow-utils shadow libxcrypt 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))

    # 5) Live check: set a password with the same tool the failing case used, then read the hash.
    #    useradd/chpasswd are coreutils/shadow side effects; post_test removes the user.
    userdel -r shprobe >/dev/null 2>&1 || true
    LOG_INFO "SHPROBE useradd $(useradd -m shprobe 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))
    LOG_INFO "SHPROBE chpasswd $(printf '%s\n' 'shprobe:PamUser@123' | chpasswd 2>&1 | tr '\n' ' ')" || true
    probe_done=$((probe_done + 1))
    hash=$(getent shadow shprobe 2>&1 | cut -d: -f2)
    prefix=$(printf '%s' "${hash}" | cut -c1-3)
    LOG_INFO "SHPROBE new_hash prefix='${prefix}' len=${#hash}" || true
    probe_done=$((probe_done + 1))

    # DES crypt only looks at the first 8 characters, so a 13-char hash means
    # "PamUser@" is the effective password. Record the fact, never assert on it.
    LOG_INFO "SHPROBE hash_kind $(case "${prefix}" in '$y$') echo yescrypt;; '$6$') echo sha512;; '$1$') echo md5;; *) echo 'des-or-other';; esac)" || true
    probe_done=$((probe_done + 1))

    # Runtime availability of yescrypt, independent of the building side:
    #   py  = what the interpreter's crypt module produces for METHOD_YESCRYPT
    #         (`$y$` = supported; ImportError = the module is gone in this python,
    #         which is itself evidence and not a failure of the probe)
    #   lib = whether the installed libcrypt mentions yescrypt at all
    py_out=$(python3 -c 'import crypt; print(crypt.crypt("x", crypt.mksalt(crypt.METHOD_YESCRYPT))[:3])' 2>&1 | head -n 1)
    lib_hits=$(strings /lib64/libcrypt.so.* /usr/lib64/libcrypt.so.* 2>/dev/null | grep -c yescrypt)
    LOG_INFO "SHPROBE crypt_avail py=${py_out} libcrypt_yescrypt=${lib_hits}" || true
    probe_done=$((probe_done + 1))

    LOG_INFO "SHPROBE done n=${probe_done}"
    # Every printed evidence row increments probe_done, so the number below is the
    # row count read straight off the source; nothing depends on loop iterations.
    test "${probe_done}" -eq 11
    CHECK_RESULT $? 0 0 "probe loop did not finish (${probe_done}/11)"

    LOG_INFO "Finish test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    userdel -r shprobe >/dev/null 2>&1 || true
    LOG_INFO "End to restore the test environment."
}

main "$@"
