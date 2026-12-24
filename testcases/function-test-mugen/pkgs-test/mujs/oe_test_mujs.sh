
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
    LOG_INFO "Start to run test."
    # 测试 mujs 命令的基本功能
    mujs ./test_script.js
    CHECK_RESULT $? 0 0 "mujs basic function test failed"

    # 测试 -i 参数
    # -i 打开交互式 REPL：task 227 日志里 `mujs -i ./test_script.js` 打印
    # "Welcome to MuJS 1.3.8." 和 ">" 之后一直等 stdin，进程存活 28 分钟直到 1815s 被杀。
    # stdin 接 /dev/null 让 REPL 读到 EOF 自行退出，并限时 60s，卡住就判红。
    mujs_rc=0
    timeout 60 mujs -i ./test_script.js </dev/null || mujs_rc=$?
    [ "${mujs_rc}" -eq 124 ] && LOG_ERROR "mujs -i did not exit within 60s (REPL still reading stdin)"
    CHECK_RESULT "${mujs_rc}" 0 0 "mujs -i parameter test failed"

    # 测试 -s 参数
    mujs -s ./test_script.js
    CHECK_RESULT $? 0 0 "mujs -s parameter test failed"

    # 测试 -i 和 -s 参数组合
    mujs_rc=0
    timeout 60 mujs -i -s ./test_script.js </dev/null || mujs_rc=$?
    [ "${mujs_rc}" -eq 124 ] && LOG_ERROR "mujs -i -s did not exit within 60s (REPL still reading stdin)"
    CHECK_RESULT "${mujs_rc}" 0 0 "mujs -i -s parameter combination test failed"

    LOG_INFO "End of the test."
}

# 测试后函数
function post_test() {
    LOG_INFO "start environment cleanup."
    # 测试后环境恢复：
    # 卸载安装的软件包
    DNF_REMOVE "mujs"
    # 清理测试中间产物文件
    rm -f ./test_script.js
    LOG_INFO "End of environment cleanup!"
}

# 测试框架固定行
main "$@"
