#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   SSH authentication using a key pair in place of a password
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
	LOG_INFO "Start to prepare the test environment."
	DNF_INSTALL "openssh-server openssh-clients openssh libselinux libselinux-utils"
	systemctl start sshd
	test_user=${NODE1_USER:-$(id -un)}
	verifykey_dir=$(mktemp -d /tmp/ssh-verifykey.XXXXXX)
	verifykey_port=$((20000 + RANDOM % 10000))
	sshd_bin=$(command -v sshd || echo /usr/sbin/sshd)
	ssh-keygen -t ed25519 -N "" -f "${verifykey_dir}/id_ed25519" >/dev/null
	ssh-keygen -t ed25519 -N "" -f "${verifykey_dir}/ssh_host_ed25519_key" >/dev/null
	cp "${verifykey_dir}/id_ed25519.pub" "${verifykey_dir}/authorized_keys"
	# sshd reads authorized_keys after dropping privileges; the temp directory
	# must be traversable and the key file readable by the login user.
	chmod 755 "${verifykey_dir}"
	chmod 644 "${verifykey_dir}/authorized_keys"
	mkdir -p /run/sshd
	cat > "${verifykey_dir}/sshd_config" <<EOF
Port ${verifykey_port}
ListenAddress 127.0.0.1
HostKey ${verifykey_dir}/ssh_host_ed25519_key
PidFile ${verifykey_dir}/sshd.pid
AuthorizedKeysFile ${verifykey_dir}/authorized_keys
PasswordAuthentication no
PubkeyAuthentication yes
PermitRootLogin yes
UsePAM no
StrictModes no
EOF
	"${sshd_bin}" -f "${verifykey_dir}/sshd_config" -E "${verifykey_dir}/sshd.log"
	CHECK_RESULT $? 0 0 "failed to start the temporary sshd"
	LOG_INFO "End to prepare the test environment."
}

function run_test() {
	LOG_INFO "Start to run test."
	local ssh_opts=(-F /dev/null -p "${verifykey_port}" -o StrictHostKeyChecking=no
		-o UserKnownHostsFile=/dev/null -o BatchMode=yes
		-o PreferredAuthentications=publickey -o ConnectTimeout=5)
	for _i in $(seq 1 20); do
		ssh "${ssh_opts[@]}" -i "${verifykey_dir}/id_ed25519" "${test_user}@127.0.0.1" true >/dev/null 2>&1 && break
		sleep 1
	done
	ssh "${ssh_opts[@]}" -i "${verifykey_dir}/id_ed25519" "${test_user}@127.0.0.1" true
	CHECK_RESULT $? 0 0 "public key authentication failed"
	# PasswordAuthentication is disabled in the temporary sshd; a password-only
	# attempt must be rejected.
	ssh -F /dev/null -p "${verifykey_port}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
		-o BatchMode=yes -o PreferredAuthentications=password -o ConnectTimeout=5 \
		"${test_user}@127.0.0.1" true >/dev/null 2>&1
	[ $? -ne 0 ]
	CHECK_RESULT $? 0 0 "password authentication was not rejected"
	"${sshd_bin}" -T -f "${verifykey_dir}/sshd_config" | grep -i "^passwordauthentication no$"
	CHECK_RESULT $? 0 0 "temporary sshd did not disable password authentication"
	LOG_INFO "End to run test."
}

function post_test() {
	LOG_INFO "Start to restore the test environment."
	if [ -n "${verifykey_dir:-}" ]; then
		[ -f "${verifykey_dir}/sshd.pid" ] && kill "$(cat "${verifykey_dir}/sshd.pid")" 2>/dev/null || true
		rm -rf "${verifykey_dir}"
	fi
	DNF_REMOVE "$@"
	LOG_INFO "End to restore the test environment."
}

main "$@"
