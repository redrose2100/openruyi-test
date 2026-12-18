#!/bin/bash
source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"
# Resolve the running system release and CPU architecture at runtime instead of
# hard coding an openEuler release that does not exist in every distribution.
. /etc/os-release
oe_version=$(printf '%s' "${VERSION_ID:-${VERSION}}" | tr -cs '[:alnum:].-' '-' | sed 's/-$//')
oe_arch=$(uname -m)
img_url="https://repo.openeuler.org/openEuler-${oe_version}/virtual_machine_img/${oe_arch}/openEuler-${oe_version}-${oe_arch}.qcow2.xz"
filename=$(basename "${img_url}")
volume=${filename%.xz}

function create_domain_xml() {
    # 检查是否提供了足够的参数
    if [ "$#" -ne 2 ]; then
        echo "Usage: $0 UUID VOLUME_PATH"
        exit 1
    fi

    # 读取参数
    UUID=$1
    VOLUME=$2

    # 指定模板文件和输出文件
    TEMPLATE_FILE="common/template.xml"
    OUTPUT_FILE="domain_${UUID}.xml"

    # 读取模板文件并替换占位符，然后写入到新的文件
    sed "s|\${uuid}|${UUID}|g; s|\${volume}|${VOLUME}|g" $TEMPLATE_FILE >"$OUTPUT_FILE"
}

function create_secret_xml() {
    # 检查是否提供了足够的参数
    if [ "$#" -ne 2 ]; then
        echo "Usage: $0 UUID VOLUME_PATH"
        exit 1
    fi

    # 读取参数
    UUID=$1
    VOLUME=$2

    # 指定模板文件和输出文件
    TEMPLATE_FILE="common/secret.xml"
    OUTPUT_FILE="secxml_${UUID}.xml"

    # 读取模板文件并替换占位符，然后写入到新的文件
    sed "s|\${uuid}|${UUID}|g; s|\${volume}|${VOLUME}|g" $TEMPLATE_FILE >"$OUTPUT_FILE"
}

function createsecvm_with_sm4_sm3() {
    # 检查是否提供了足够的参数
    if [ "$#" -ne 3 ]; then
        echo "Usage: $0 UUID VOLUME_PATH ENC_VOLUME_PATH"
        exit 1
    fi

    # 读取参数
    uuid=$1
    volume=$2
    sec_volume=$3

    if [ ! -f "${volume}" ]; then
        printf "not exist %s!\n" "${volume}"
        exit 1
    fi

    #sec_volume="${volume%.qcow2}_enc_sm34.qcow2"
    create_secret_xml "${uuid}" "${sec_volume}"
    secuuid=$(virsh secret-list | grep "${sec_volume}" | cut -d " " -f2)

    if [ -n "${secuuid}" ]; then
        virsh secret-undefine "${secuuid}"
    fi
    virsh secret-define secxml_"${uuid}".xml
    secret_set "${uuid}"
    qemu-img convert -O qcow2 --object secret,id=sec0,data="${uuid}" -o encrypt.format=luks,encrypt.key-secret=sec0,encrypt.cipher-alg=sm4,encrypt.cipher-mode=xts,encrypt.ivgen-alg=plain64,encrypt.hash-alg=sm3 "${volume}" "${sec_volume}" >testlog 2>&1 || {
        if grep -iE "Algorithm 'sm4' not supported|Parameter 'hash-alg' does not accept value 'sm3'|qcow2: Invalid parameter 'sm4'" testlog; then
            exit 255
        else
            printf "qemu-img convert sec img error\n"
            exit 1
        fi
    }
    create_domain_xml "${uuid}" "${sec_volume}"
    virsh define domain_"${uuid}".xml
    virsh start "${uuid}"
}

function createsecvm_with_sm4_sha256() {
    # 检查是否提供了足够的参数
    if [ "$#" -ne 3 ]; then
        echo "Usage: $0 UUID VOLUME_PATH ENC_VOLUME_PATH"
        exit 1
    fi

    # 读取参数
    uuid=$1
    volume=$2
    sec_volume=$3

    if [ ! -f "${volume}" ]; then
        printf "not exist %s\n" "${volume}"
        exit 1
    fi

    #sec_volume="${volume%.qcow2}_enc_sm4.qcow2"
    create_secret_xml "${uuid}" "${sec_volume}"
    secuuid=$(virsh secret-list | grep "${sec_volume}" | cut -d " " -f2)

    if [ -n "${secuuid}" ]; then
        virsh secret-undefine "${secuuid}"
    fi
    virsh secret-define secxml_"${uuid}".xml
    secret_set "${uuid}"
    qemu-img convert -O qcow2 --object secret,id=sec0,data="${uuid}" -o encrypt.format=luks,encrypt.key-secret=sec0,encrypt.cipher-alg=sm4,encrypt.cipher-mode=xts,encrypt.ivgen-alg=plain64,encrypt.hash-alg=sha256 "${volume}" "${enc_volume}" >testlog 2>&1 || {
        if grep -E "Algorithm 'sm4' not supported|qcow2: Invalid parameter 'sm4'" testlog; then
            exit 255
        else
            printf "qemu-img convert sec img error\n"
            exit 1
        fi
    }
    create_domain_xml "${uuid}" "${sec_volume}"
    virsh define domain_"${uuid}".xml
    virsh start "${uuid}"
}

function createsecvm_with_aes_sm3() {
    # 检查是否提供了足够的参数
    if [ "$#" -ne 3 ]; then
        echo "Usage: $0 UUID VOLUME_PATH ENC_VOLUME_PATH"
        exit 1
    fi

    # 读取参数
    uuid=$1
    volume=$2
    sec_volume=$3

    if [ ! -f "${volume}" ]; then
        printf "not exist %s\n" "${volume}"
        exit 1
    fi

    #sec_volume="${volume%.qcow2}_enc_aes_sm3.qcow2"
    create_secret_xml "${uuid}" "${sec_volume}"
    secuuid=$(virsh secret-list | grep "${sec_volume}" | cut -d " " -f2)

    if [ -n "${secuuid}" ]; then
        virsh secret-undefine "${secuuid}"
    fi
    virsh secret-define secxml_"${uuid}".xml
    secret_set "${uuid}"
    qemu-img convert -O qcow2 --object secret,id=sec0,data="${uuid}" -o encrypt.format=luks,encrypt.key-secret=sec0,encrypt.cipher-alg=aes-256,encrypt.cipher-mode=xts,encrypt.ivgen-alg=plain64,encrypt.hash-alg=sm3 "${volume}" "${enc_volume}" >testlog 2>&1 || {
        if grep -iE "PBKDF does not support hash algorithm sm3|Parameter 'hash-alg' does not accept value 'sm3'|qcow2: Invalid parameter 'sm3'" testlog; then
            exit 255
        else
            printf "qemu-img convert sec img error\n"
            exit 1
        fi
    }
    create_domain_xml "${uuid}" "${sec_volume}"
    virsh define domain_"${uuid}".xml
    virsh start "${uuid}"
}

function secret_set() {
    if [ "$#" -ne 1 ]; then
        echo "Usage: $0 UUID"
        exit 1
    fi

    # 读取参数
    uuid=$1
    seuuid=$(echo -n "${uuid}" | base64)
    echo "${seuuid}" >/tmp/secuuid_"${uuid}"
    virsh secret-set-value "${uuid}" --file /tmp/secuuid_"${uuid}"
    rm -f /tmp/secuuid_"${uuid}"
}

function download_openeuler_img() {
    if [ ! -e "${volume}" ]; then
        curl -C - -O -fsSL "${img_url}"
        xz -d "${volume}".xz
    fi
}

function test_crypto_qcow2_sm4_sha256() {
    uuid=$1
    enc_volume=$2
    if [ ! -e "${volume}" ]; then
        download_openeuler_img
    fi
    createsecvm_with_sm4_sha256 "${uuid}" "$(pwd)/${volume}" "$(pwd)/${enc_volume}"
    get_openeuler_runing "${uuid}"
}

function test_crypto_qcow2_aes_sm3() {
    uuid=$1
    enc_volume=$2
    if [ ! -e "${volume}" ]; then
        download_openeuler_img
    fi
    createsecvm_with_aes_sm3 "${uuid}" "$(pwd)/${volume}" "$(pwd)/${enc_volume}"
    get_openeuler_runing "${uuid}"
}

function test_crypto_qcow2_sm4_sm3() {
    uuid=$1
    enc_volume=$2
    if [ ! -e "${volume}" ]; then
        download_openeuler_img
    fi
    createsecvm_with_sm4_sm3 "${uuid}" "$(pwd)/${volume}" "$(pwd)/${enc_volume}"
    get_openeuler_runing "${uuid}"
}

function get_openeuler_runing() {
    uuid=$1
    if virsh domstate "${uuid}" | grep -q running; then
        get_openeuler_vendor "${uuid}"
        return 0
    else
        return 1
    fi
}

function get_openeuler_vendor() {
    uuid=$1
    serial_device=$(virsh dumpxml "${uuid}" | sed -n "s/.*tty='\(\/dev\/pts\/[0-9]\+\)'.*/\1/p")
    username="root"
    password="openEuler12#$"
    command="echo __START__; cat /etc/os-release; echo __END__"
    timeout=120

    # 检查是否成功提取串口设备路径
    if [ -z "$serial_device" ]; then
        echo "未能提取到串口设备路径。请检查虚拟机的串口配置。
    "
        exit 1
    fi

    # 将变量传递给 Expect 脚本
    export username password command timeout serial_device

    # 运行 Expect 脚本
    expect <<'EOF'
        log_user 1
        #exp_internal 1;   
    
        # 从环境变量中获取变量
        set username $env(username)
        set password $env(password)
        set command $env(command)
        set timeout [expr {$env(timeout)}]
        set serial_device $env(serial_device)
    
        # 启动 socat 与串口设备的连接
        spawn socat - $serial_device
    
        # 发送初始回车以触发登录提示符
        send "\r"
    
        # 等待提示符
        expect {
            -re {login: *$} {
                send "$username\r"
                exp_continue
            }
            -re {Password: *$} {
                send "$password\r"
                exp_continue
            }
            -re {[\$#] *$} {
                # 已登录，发送命令
                send "$command\r"
                # 等待命令回显结束
                expect -re "\r\n"
            }
            timeout {
                puts "等待提示符超时"
                exit 1
            }
        }
    
        # 跳过命令回显和可能的额外输出，直到匹配到 `__START__`
        expect {
            -re {\r*__START__\r*\n} {
                # 已匹配到 `__START__`，开始捕获内容
            }
            timeout {
                puts "等待 __START__ 标识符超时"
                exit 1
            }
        }
    
        # 捕获输出直到 `__END__`
        set output ""
        expect {
            -re "(?ms)(.*?)\r*__END__\r*\n" {
                append output $expect_out(1,string)
                # 去除多余的空白字符
                set output [string trim $output]
                puts "Captured Output: $output"
                # 检查输出是否包含 "openEuler"
                if {[string match "*openEuler*" $output]} {
                    puts "检测成功：输出包含 'openEuler'"
                    exit 0
                } else {
                    puts "检测失败：输出不包含 'openEuler'"
                    exit 1
                }
            }
            timeout {
                puts "等待 __END__ 标识符超时"
                exit 1
            }
        }
EOF

    # 获取 Expect 脚本的退出码
    RESULT=$?

    # 根据 Expect 脚本的退出码执行操作
    if [ "$RESULT" -eq 0 ]; then
        exit 0
    else
        exit 1
    fi

}

function destroy_vm() {
    uuid=$1
    if virsh list | grep -q "${uuid}"; then
        virsh destroy "${uuid}"
    fi
}

function undefine_vm() {
    uuid=$1
    if virsh list --inactive | grep -q "${uuid}"; then
        virsh undefine "${uuid}"
    fi
}

function deletesecvm() {
    uuid=$1
    destroy_vm "${uuid}"
    undefine_vm "${uuid}"
}

function delete_openeuler_img() {
    local sec_volume=$1
    local volume=$2
    rm -f "${sec_volume}"
    rm -f "${volume}"
    rm -rf testlog
}

# Domain names in this directory come from `uuidgen`, so no name prefix can
# identify them; a domain belongs to this case when its XML references the
# case's encrypted image. Print those domain names.
function list_qemu_case_domains() {
    local sec_volume=$1
    local case_dir
    local case_path
    local real_case_path
    local vm
    local xml

    [ -n "${sec_volume}" ] || return 0
    command -v virsh >/dev/null 2>&1 || return 0

    case_dir=$(pwd)
    case_path="${case_dir}/${sec_volume}"
    real_case_path=$(realpath -m -- "${case_path}" 2>/dev/null)

    for vm in $(virsh list --name --all 2>/dev/null); do
        xml=$(virsh dumpxml "${vm}" 2>/dev/null) || continue
        case "${xml}" in
            *"${case_path}"*)
                printf '%s\n' "${vm}"
                continue
                ;;
        esac
        [ -n "${real_case_path}" ] || continue
        case "${xml}" in
            *"${real_case_path}"*) printf '%s\n' "${vm}" ;;
        esac
    done
}

# Remove this case's domains; failures are only warnings so that the testcase
# verdict stays with the test itself.
function destroy_qemu_case_domains() {
    local sec_volume=$1
    local vm

    for vm in $(list_qemu_case_domains "${sec_volume}"); do
        LOG_INFO "removing leftover qemu domain ${vm}"
        virsh destroy "${vm}" >/dev/null 2>&1 || LOG_WARN "virsh destroy ${vm} failed"
        virsh undefine "${vm}" --nvram >/dev/null 2>&1 || virsh undefine "${vm}" >/dev/null 2>&1 || LOG_WARN "virsh undefine ${vm} failed"
    done
}

# Fail the run when a VM of a previous run still holds this case's image:
# remove it first, and refuse to continue if it cannot be removed.
function assert_no_leftover_vm() {
    local sec_volume=$1
    local leftovers

    command -v virsh >/dev/null 2>&1 || {
        LOG_WARN "virsh is not installed, leftover VM check skipped"
        return 0
    }
    if ! virsh list --name --all >/dev/null 2>&1; then
        LOG_ERROR "cannot enumerate libvirt domains, leftover VM state of ${sec_volume} is unknown"
        exit 1
    fi

    leftovers=$(list_qemu_case_domains "${sec_volume}")
    if [ -z "${leftovers}" ]; then
        return 0
    fi

    LOG_WARN "leftover qemu domain of a previous run still uses ${sec_volume}: $(echo ${leftovers})"
    destroy_qemu_case_domains "${sec_volume}"

    leftovers=$(list_qemu_case_domains "${sec_volume}")
    if [ -n "${leftovers}" ]; then
        LOG_ERROR "cannot remove the leftover qemu domain(s) of ${sec_volume}: $(echo ${leftovers})"
        exit 1
    fi
}

function cleanup() {
    local sec_volume=$1
    local volume=$2
    # get_openeuler_vendor() exits the shell on success, so the testcase never
    # reaches deletesecvm: drop this case's leftover domain first, while its
    # image still exists.
    destroy_qemu_case_domains "${sec_volume}"
    delete_openeuler_img "${sec_volume}" "${volume}"
    rm -rf ./*.xml*
}
