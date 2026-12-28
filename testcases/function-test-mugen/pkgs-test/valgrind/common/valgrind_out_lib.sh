#!/usr/bin/bash

# Valgrind tool cases feed a generated profile file to cg_annotate / callgrind_annotate /
# cg_diff / cg_merge / callgrind_control / ms_print. If valgrind did not produce it, the
# rest of the case cannot run. Missing input is a hard failure, not a skip, and the
# message must name the file pattern that is missing.
function require_valgrind_out() {
    local pattern=$1 rc=$2 what=$3
    local files fail
    files=$(compgen -G "${pattern}" 2>/dev/null)
    if [ "${rc}" -ne 0 ] || [ -z "${files}" ]; then
        LOG_ERROR "${what}: valgrind rc=${rc}; expected input ${pattern} is missing"
        LOG_ERROR "${what}: ls -l ${pattern} on node1: $(ls -l ${pattern} 2>&1 | tr '\n' ';')"
        LOG_ERROR "${what}: valgrind_test.log tail: $(tail -n 5 valgrind_test.log 2>&1 | tr '\n' ';')"
        fail=1
        CHECK_RESULT "${fail}" 0 0 "prepare ${pattern} file fail: missing ${pattern} (valgrind rc=${rc})"
        exit 1
    fi
    LOG_INFO "${what}: input file(s): $(printf '%s' "${files}" | tr '\n' ' ')"
}
