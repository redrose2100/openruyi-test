
#!/usr/bin/bash
# 测试用例描述：测试kwin_wayland的--wayland-display参数

# 测试框架固定行
source "${OET_PATH}/libs/locallibs/common_lib.sh"

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/kwin/common/kwin_common.sh"

# 测试前函数
function pre_test() {
    LOG_INFO "Start environmental preparation."
    # 安装待测试的软件包
    DNF_INSTALL "kwin"
    # 准备测试数据等,如果要创建文件请使用"./你要创建的文件"直接把文件创建到当前目录下
    LOG_INFO "End of environmental preparation!"
}

# 测试函数
function run_test() {
    LOG_INFO "Start to run test."
    # 测试--wayland-display参数
    kwin_wayland --wayland-display wayland-test
    CHECK_RESULT $? 0 0 "kwin_wayland --wayland-display wayland-test failed"

    # 测试--wayland-display参数与其他参数组合
    kwin_wayland --wayland-display wayland-test --width 800 --height 600
    CHECK_RESULT $? 0 0 "kwin_wayland --wayland-display wayland-test --width 800 --height 600 failed"

    # 测试--wayland-display参数的顺序
    kwin_wayland --width 800 --wayland-display wayland-test --height 600
    CHECK_RESULT $? 0 0 "kwin_wayland --width 800 --wayland-display wayland-test --height 600 failed"

    LOG_INFO "End of the test."
}

# 测试后函数
function post_test() {
    LOG_INFO "start environment cleanup."
    # 先清理残留合成器与 wayland socket 锁文件，避免污染后续用例
    kwin_wayland_cleanup
    # 测试后环境恢复：
    # 卸载安装的软件包
    DNF_REMOVE
    # 清理测试中间产物文件
    LOG_INFO "End of environment cleanup!"
}

# 测试框架固定行
main "$@"
