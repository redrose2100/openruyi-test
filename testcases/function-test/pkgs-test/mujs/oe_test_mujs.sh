
#!/usr/bin/bash
# 请填写测试用例描述：测试 mujs 命令的基本功能和参数

# 测试框架固定行
source "${OET_PATH}/libs/locallibs/common_lib.sh"

# 测试前函数
function pre_test() {
    LOG_INFO "Start environmental preparation."
    # 安装待测试的软件包
    DNF_INSTALL "mujs"
    # 准备测试数据等,如果要创建文件请使用"./你要创建的文件"直接把文件创建到当前目录下
    echo 'print("Hello, World!");' > ./test_script.js
    LOG_INFO "End of environmental preparation!"
}

# 测试函数
function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    # Report 173: this case hit the runner's `exec cmd timeout[1800s]`
    # (exit_status_code: 124) at `mujs -i`. -i enters the REPL after running
    # the script and then reads stdin, and the runner pty never sends EOF.
    # stdin is /dev/null now, and output goes to a file, so the log keeps a
    # short readable head instead of the raw REPL stream.
    out_file="${TMPDIR:-/tmp}/mujs-out.bin"

    # 测试 mujs 命令的基本功能
    mujs ./test_script.js >"${out_file}" 2>&1
    CHECK_RESULT $? 0 0 "mujs basic function test failed"
    grep -q "Hello, World!" "${out_file}"
    CHECK_RESULT $? 0 0 "mujs basic function test did not print Hello, World!"
    out_bytes=$(stat -c%s "${out_file}")
    LOG_INFO "mujs basic output size: ${out_bytes} bytes head=$(head -c 2000 "${out_file}" | tr '\n' ' ')"
    [ "${out_bytes}" -gt 2000 ] && LOG_INFO "[truncated: original ${out_bytes} bytes]"

    # 测试 -i 参数
    mujs -i ./test_script.js </dev/null >"${out_file}" 2>&1
    CHECK_RESULT $? 0 0 "mujs -i parameter test failed"

    # 测试 -s 参数
    mujs -s ./test_script.js >"${out_file}" 2>&1
    CHECK_RESULT $? 0 0 "mujs -s parameter test failed"

    # 测试 -i 和 -s 参数组合
    mujs -i -s ./test_script.js </dev/null >"${out_file}" 2>&1
    CHECK_RESULT $? 0 0 "mujs -i -s parameter combination test failed"

    LOG_INFO "End of the test."
}

# 测试后函数
function post_test() {
    LOG_INFO "start environment cleanup."
    # 测试后环境恢复：
    # 卸载安装的软件包
    DNF_REMOVE "mujs"
    # 清理测试中间产物文件
    rm -f ./test_script.js "${out_file}"
    LOG_INFO "End of environment cleanup!"
}

# 测试框架固定行
main "$@"
