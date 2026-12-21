# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @Date      :   2020/05/28
# @License   :   Mulan PSL v2
# @Desc      :   Set password validity
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    # 时钟、login.defs 与测试用户全部落在 NODE2，避免污染 NODE1 的时间与账号。
    # 改时钟的用例第一件事就是把原值和 chronyd 的原状态记下来，post_test 才有东西可恢复。
    orig_clock=$(SSH_CMD "date '+%Y-%m-%d %H:%M:%S'" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>/dev/null |
        grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' | tail -1)
    chronyd_was_active=$(SSH_CMD "systemctl is-active chronyd 2>/dev/null || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>/dev/null | tail -1)
    LOG_INFO "NODE2 original clock='${orig_clock}', chronyd='${chronyd_was_active}'"
    if [ -z "${orig_clock}" ]; then
        # 原值读不到就无法恢复，继续跑只会把 NODE2 的时钟留在被改过的状态。
        LOG_ERROR "cannot read NODE2 clock before the test, the clock could not be restored afterwards"
        exit 1
    fi
    DNF_INSTALL openssh-clients
    SSH_CMD "
    cp /etc/login.defs /etc/login.defs-bak
    grep '^test:' /etc/passwd && userdel -rf test || true
    rm -rf /tmp/spv_testlog /tmp/spv_log /run/faillock/test
    # 没有可用的 ntp 服务时 set-ntp 会返回非 0，不应因此判定用例失败
    timedatectl set-ntp false || true
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "Failed to prepare NODE2 for password validity test"
    rm -rf testlog log
    rm -f /root/.ssh/known_hosts
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "
    sed -i -E 's/^[[:space:]]*PASS_MAX_DAYS.*/PASS_MAX_DAYS   5/' /etc/login.defs
    sed -i -E 's/^[[:space:]]*PASS_WARN_AGE.*/PASS_WARN_AGE   2/' /etc/login.defs
    useradd test
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "Failed to configure login.defs and test user on NODE2"
    SSH_CMD "echo 'test:${NODE2_PASSWORD}' | chpasswd" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "Failed to set password for test on NODE2"
    SSH_CMD "date -s '4 day'" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "Failed to shift NODE2 clock by 4 days"

    expect <<EOF1
        log_file testlog
        set timeout 15
        spawn ssh test@${NODE2_IPV4}
        expect {
               "*yes/no*" {
               send "yes\\r"
               }
        }
        expect {
               "assword:" {
               send "${NODE2_PASSWORD}\\r"
               }
        }
        expect {
               "]" {
               send "exit\\r"
               }
        }
        expect eof
EOF1
    # openssh 实际输出为 "Your password will expire in 1 day."（首字母大写、
    # 末尾带句号），大小写敏感 grep 会漏匹配，改成不区分大小写。
    grep -qi 'your password will expire in 1 day' testlog
    CHECK_RESULT $?
    rm -f /root/.ssh/known_hosts
    SSH_CMD "date -s '2 day'" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "Failed to shift NODE2 clock by 2 more days"
    expect <<EOF1
        set timeout 15
        log_file log
        spawn ssh test@${NODE2_IPV4}
        expect {
               "*yes/no*" {
                send "yes\\r"
                }
        }
        expect {
                "assword:" {
                send "${NODE2_PASSWORD}\\r"
                }
        }
        expect {
                "assword:" {
                send "${NODE2_PASSWORD}\\r"
                }
        }
        expect {
                "assword:" {
                send "Administritor45##\\r"
                }
        }
        expect {
                "assword:" {
                send "Administritor45##\\r"
                }
        }
        expect {
                "]" {
                send "exit\\r"
                }
        }
        expect eof
EOF1
    # 不同发行版/不同 passwd 版本的成功提示不同：
    # openEuler 系为 "all authentication tokens updated successfully"，
    # 新版 shadow-utils 为 "passwd: password updated successfully"。
    # 两者都认为是修改成功，不再写死其中一条。
    grep 'Current password' log && grep -qE 'password updated successfully' log
    CHECK_RESULT $?
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 回滚 NODE2 时钟：① 先压制 NTP（chronyd 在一两秒内就会把时间拉回去）
    # ② timedatectl set-time 设回原值，失败则回落 date -s ③ chronyd 恢复到原状态 ④ 打印恢复后的时间
    if [ -z "${orig_clock}" ]; then
        LOG_WARN "original NODE2 clock was not recorded (pre_test aborted early), leaving the clock as it is"
    else
        restore_out=$(SSH_CMD "
    timedatectl set-ntp false || true
    systemctl is-active --quiet chronyd && systemctl stop chronyd || true
    timedatectl set-time '${orig_clock}' || date -s '${orig_clock}'
    [ '${chronyd_was_active}' = 'active' ] && systemctl start chronyd || true
    timedatectl set-ntp true || true
    date '+%Y-%m-%d %H:%M:%S'
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>&1)
        restored_clock=$(printf '%s\n' "${restore_out}" |
            grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' | tail -1)
        LOG_INFO "NODE2 clock restored from '${orig_clock}' to '${restored_clock}'"
        [ -n "${restored_clock}" ] || LOG_ERROR "NODE2 clock was not restored, expected '${orig_clock}', output: ${restore_out}"
    fi
    SSH_CMD "
    rm -rf /tmp/spv_testlog /tmp/spv_log /tmp/spv_orig_time /run/faillock/test
    userdel -rf test
    if [ -f /etc/login.defs-bak ]; then
        mv /etc/login.defs-bak /etc/login.defs -f
    fi
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    rm -rf testlog log
    rm -f /root/.ssh/known_hosts
    LOG_INFO "Finish environment cleanup!"
}

main "$@"

