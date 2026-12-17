
#!/usr/bin/bash
# 请填写测试用例描述：测试kwin_wayland命令的--scale参数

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
    # 测试--scale参数
    kwin_wayland --scale 1
    CHECK_RESULT $? 0 0 "kwin_wayland --scale 1 failed"
    
    kwin_wayland --scale 2
    CHECK_RESULT $? 0 0 "kwin_wayland --scale 2 failed"
    
    kwin_wayland --scale 0.5
    CHECK_RESULT $? 0 0 "kwin_wayland --scale 0.5 failed"
    
    kwin_wayland --scale 1.5
    CHECK_RESULT $? 0 0 "kwin_wayland --scale 1.5 failed"
    
    kwin_wayland --scale 3
    CHECK_RESULT $? 0 0 "kwin_wayland --scale 3 failed"
    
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
