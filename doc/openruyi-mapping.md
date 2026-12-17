# openRuyi 上游用例映射表（Phase 1）

- 上游：`woqidaideshi/openRuyi-test` @ `master`（67 个 md：functional 66 + smoke 1）
- 目标分支：`openruyi`
- 判定口径：md 表格字段 + 本任务硬性脚本规范（禁公网/第三方源、禁用例自身重启被测机、禁 ISO/桌面/物理机专项）
- `覆盖设备 = KVM/物理机` 视为可在 KVM 上自动化；只有 `物理机` 的行才因设备被排除。
- Phase 1 = 53 例；Phase 2 = 14 例（owner 放行的 TC-TR-0001-02、TC-TR-0002-02、TC-TR-0023-01..05 已补入 Phase 1），其中 5 条已于 2026-12-17 实现（2 机，见 network-multi / storage-fs-multi）。

## 命名与关联

- 脚本名：`test_<module>_<short>.sh`（owner 2026-12-17 定稿，不带 `oe` 前缀），module 为上游目录名，`-` 换 `_`；short 取 md 标题里的核心动作词，不用 TC 号。
  - 例外说明：smoke 的 `TC-SMOKE-001` 若写成 `test_smoke_001` 就把 TC 号当成了脚本名，与命名规则冲突，故取标题动作词 `test_smoke_boot_login`。
- 关联只发生在两处：suite json 的 `cases[].name`（= 脚本名去 `.sh`）；脚本头 `# @TC` + 本表。
- 每模块一个 suite；用例级差异（机器数/网卡/磁盘）只在同一 json 内覆盖。

## 全量映射

| TC 号 | 上游 md 路径 | 脚本相对路径 | suite json 路径 | 优先级 | 覆盖设备 | Phase | 理由 | 旧名→新名 |
|---|---|---|---|---|---|---|---|---|
| TC-TR-0001-01 | testcases/functional/kernel/TC-TR-0001-01.md | testcases/function-test/kernel/kernel/test_kernel_update_keep_running.sh | suite2cases/function-test/kernel/kernel.json | P2 | KVM/物理机 | 1 | 字段满足；单机，dnf 源内更新内核后校验旧内核包/引导项/模块保留，无重启 | oe_test_kernel_update_keep_running.sh → test_kernel_update_keep_running.sh |
| TC-TR-0001-02 | testcases/functional/kernel/TC-TR-0001-02.md | testcases/function-test/kernel/kernel/test_kernel_old_kernel_boot.sh | suite2cases/function-test/kernel/kernel.json | P2 | KVM/物理机 | 1 | 2 机：node1 跑脚本，node2 用 grub-reboot 指定旧内核后重启，REMOTE_REBOOT_WAIT 回连断言 uname/next_entry | - |
| TC-TR-0001-03 | testcases/functional/kernel/TC-TR-0001-03.md | testcases/function-test/kernel/kernel/test_kernel_retention_keep_running.sh | suite2cases/function-test/kernel/kernel.json | P2 | KVM/物理机 | 1 | 字段满足；单机；保留上限未达时按 md 前置条件跳过 | oe_test_kernel_retention_keep_running.sh → test_kernel_retention_keep_running.sh |
| TC-TR-0002-01 | testcases/functional/kernel/TC-TR-0002-01.md | testcases/function-test/kernel/kernel/test_kernel_update_new_entry.sh | suite2cases/function-test/kernel/kernel.json | P1 | KVM/物理机 | 1 | 字段满足；单机，dnf 更新后校验新内核包/映像/模块/引导项 | oe_test_kernel_update_new_entry.sh → test_kernel_update_new_entry.sh |
| TC-TR-0002-02 | testcases/functional/kernel/TC-TR-0002-02.md | testcases/function-test/kernel/kernel/test_kernel_new_kernel_boot.sh | suite2cases/function-test/kernel/kernel.json | P1 | KVM/物理机 | 1 | 2 机：node1 跑脚本，node2 用 grub-reboot 一次性引导到最新内核，REMOTE_REBOOT_WAIT 回连断言 boot_id/uname/next_entry | - |
| TC-TR-0003-01 | testcases/functional/system/TC-TR-0003-01.md | testcases/function-test/system/system/test_system_service_lifecycle.sh | suite2cases/function-test/system/system.json | P1 | KVM/物理机 | 1 | 字段满足；单机 systemd 服务生命周期，自建 unit | oe_test_system_service_lifecycle.sh → test_system_service_lifecycle.sh |
| TC-TR-0004-01 | testcases/functional/system/TC-TR-0004-01.md | - | - | P1 | KVM/物理机 | 2 | md 标可自动化=否；需虚拟控制台登录与重新开机（带外） | - |
| TC-TR-0005-01 | testcases/functional/system/TC-TR-0005-01.md | testcases/function-test/system/system/test_system_time_sync.sh | suite2cases/function-test/system/system.json | P1 | KVM/物理机 | 1 | 字段满足；单机，检查 timesyncd/chrony 启用与同步状态 | oe_test_system_time_sync.sh → test_system_time_sync.sh |
| TC-TR-0006-01 | testcases/functional/system/TC-TR-0006-01.md | testcases/function-test/system/system/test_system_journal.sh | suite2cases/function-test/system/system.json | P1 | KVM/物理机 | 1 | 字段满足；单机 journald/rsyslog 日志收集 | oe_test_system_journal.sh → test_system_journal.sh |
| TC-TR-0007-01 | testcases/functional/system/TC-TR-0007-01.md | testcases/function-test/system/system/test_system_hostname.sh | suite2cases/function-test/system/system.json | P1 | KVM/物理机 | 1 | 字段满足；单机 hostnamectl 修改并恢复 | oe_test_system_hostname.sh → test_system_hostname.sh |
| TC-TR-0008-01 | testcases/functional/system/TC-TR-0008-01.md | testcases/function-test/system/system/test_system_passwd.sh | suite2cases/function-test/system/system.json | P1 | KVM/物理机 | 1 | 字段满足；单机，pre_test 为用户设置已知口令，post_test 恢复原 hash | oe_test_system_passwd.sh → test_system_passwd.sh |
| TC-TR-0009-01 | testcases/functional/storage-fs/TC-TR-0009-01.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_ext4_repair.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，512MB 镜像 + loop，无外部依赖 | oe_test_storage_fs_ext4_repair.sh → test_storage_fs_ext4_repair.sh |
| TC-TR-0009-02 | testcases/functional/storage-fs/TC-TR-0009-02.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_xfs_repair.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，512MB 镜像 + loop，无外部依赖 | oe_test_storage_fs_xfs_repair.sh → test_storage_fs_xfs_repair.sh |
| TC-TR-0009-03 | testcases/functional/storage-fs/TC-TR-0009-03.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_lvm_manage.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，2GB 镜像 + loop 上做 PV/VG/LV | oe_test_storage_fs_lvm_manage.sh → test_storage_fs_lvm_manage.sh |
| TC-TR-0009-04 | testcases/functional/storage-fs/TC-TR-0009-04.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_raid0_assemble.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，两块 loop 成员盘，无外部依赖 | oe_test_storage_fs_raid0_assemble.sh → test_storage_fs_raid0_assemble.sh |
| TC-TR-0009-05 | testcases/functional/storage-fs/TC-TR-0009-05.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_raid1_rebuild.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，两块 loop 成员盘，无外部依赖 | oe_test_storage_fs_raid1_rebuild.sh → test_storage_fs_raid1_rebuild.sh |
| TC-TR-0009-06 | testcases/functional/storage-fs/TC-TR-0009-06.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_raid5_rebuild.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，三块 loop 成员盘，无外部依赖 | oe_test_storage_fs_raid5_rebuild.sh → test_storage_fs_raid5_rebuild.sh |
| TC-TR-0009-07 | testcases/functional/storage-fs/TC-TR-0009-07.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_nfs_mount.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，NFS 服务端与客户端同机走 127.0.0.1 | oe_test_storage_fs_nfs_mount.sh → test_storage_fs_nfs_mount.sh |
| TC-TR-0009-08 | testcases/functional/storage-fs/TC-TR-0009-08.md | testcases/function-test/storage-fs/storage-fs/test_storage_fs_cifs_mount.sh | suite2cases/function-test/storage-fs/storage-fs.json | P1 | KVM/物理机 | 1 | 字段满足；单机，Samba 服务端与客户端同机走 127.0.0.1 | oe_test_storage_fs_cifs_mount.sh → test_storage_fs_cifs_mount.sh |
| TC-TR-0009-09 | testcases/functional/storage-fs/TC-TR-0009-09.md | testcases/function-test/storage-fs/storage-fs-multi/test_storage_fs_node_upgrade_reboot.sh | suite2cases/function-test/storage-fs/storage-fs-multi.json | P1 | KVM/物理机 | 1 | 2 机：node1 跑脚本，node2 `dnf upgrade` 后 `REMOTE_REBOOT 2 600` 回连复核版本；有包则版本必须变，无包则 rc=0 且版本不变 | - |
| TC-TR-0010-01 | testcases/functional/network/TC-TR-0010-01.md | testcases/function-test/network/network-multi/test_network_connectivity_reboot.sh | suite2cases/function-test/network/network-multi.json | P1 | KVM/物理机 | 1 | 2 机：node2 重启；重启前后各做一次 getent/curl 200（owner 已放行公网） | - |
| TC-TR-0010-02 | testcases/functional/network/TC-TR-0010-02.md | testcases/function-test/network/network-multi/test_network_dhcp_client.sh | suite2cases/function-test/network/network-multi.json | P1 | KVM/物理机 | 1 | 2 机 + 各 1 张测试网卡：node1 起 dnsmasq 作 DHCP 服务端，node2 取租约并重启后再取 | - |
| TC-TR-0010-03 | testcases/functional/network/TC-TR-0010-03.md | testcases/function-test/network/network/test_network_link_recovery.sh | suite2cases/function-test/network/network.json | P1 | KVM/物理机 | 1 | 字段满足；单机 netns + veth 制造链路故障，无重启 | oe_test_network_link_recovery.sh → test_network_link_recovery.sh |
| TC-TR-0010-04 | testcases/functional/network/TC-TR-0010-04.md | testcases/function-test/network/network-multi/test_network_external_peer_after_reboot.sh | suite2cases/function-test/network/network-multi.json | P1 | KVM/物理机 | 1 | 2 机：node1 起对端服务，node2 重启后访问对端 | - |
| TC-TR-0010-05 | testcases/functional/network/TC-TR-0010-05.md | testcases/function-test/network/network/test_network_nftables_rules.sh | suite2cases/function-test/network/network.json | P1 | KVM/物理机 | 1 | 字段满足；单机 netns 作为对端，nft 规则自闭环 | oe_test_network_nftables_rules.sh → test_network_nftables_rules.sh |
| TC-TR-0010-06 | testcases/functional/network/TC-TR-0010-06.md | testcases/function-test/network/network-multi/test_network_link_down_recovery.sh | suite2cases/function-test/network/network-multi.json | P1 | KVM/物理机 | 1 | 2 机 + 各 1 张测试网卡：只断测试网、管理网不动；单网卡直接 `exit 1` | - |
| TC-TR-0011-01 | testcases/functional/network/TC-TR-0011-01.md | - | - | P2 | 物理机 | 2 | 覆盖设备=物理机；需真实无线网卡、AP 与已知 SSID/密码 | - |
| TC-TR-0011-02 | testcases/functional/network/TC-TR-0011-02.md | - | - | P2 | 物理机 | 2 | 覆盖设备=物理机；需真实无线网卡、AP 与已知 SSID/密码 | - |
| TC-TR-0012-01 | testcases/functional/network/TC-TR-0012-01.md | testcases/function-test/network/network/test_network_ssh_session.sh | suite2cases/function-test/network/network.json | P2 | KVM/物理机 | 1 | 字段满足；单机 localhost ssh，pre_test 为用户设置已知口令并还原 | oe_test_network_ssh_session.sh → test_network_ssh_session.sh |
| TC-TR-0013-01 | testcases/functional/security-auth/TC-TR-0013-01.md | testcases/function-test/security-auth/security-auth/test_security_auth_tls_cert.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机 openssl 自建 CA/证书与本地 TLS 端点 | oe_test_security_auth_tls_cert.sh → test_security_auth_tls_cert.sh |
| TC-TR-0013-02 | testcases/functional/security-auth/TC-TR-0013-02.md | testcases/function-test/security-auth/security-auth/test_security_auth_ssh_credentials.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机 127.0.0.1 ssh，密钥/口令均本地生成 | oe_test_security_auth_ssh_credentials.sh → test_security_auth_ssh_credentials.sh |
| TC-TR-0013-03 | testcases/functional/security-auth/TC-TR-0013-03.md | testcases/function-test/security-auth/security-auth/test_security_auth_pam_auth.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机 PAM，配置改动前备份、post_test 还原 | oe_test_security_auth_pam_auth.sh → test_security_auth_pam_auth.sh |
| TC-TR-0013-04 | testcases/functional/security-auth/TC-TR-0013-04.md | testcases/function-test/security-auth/security-auth/test_security_auth_pam_limits.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机创建测试账号并验证 sudo/su/limits | oe_test_security_auth_pam_limits.sh → test_security_auth_pam_limits.sh |
| TC-TR-0013-05 | testcases/functional/security-auth/TC-TR-0013-05.md | testcases/function-test/security-auth/security-auth/test_security_auth_audit.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机 auditd，规则与日志全部本地 | oe_test_security_auth_audit.sh → test_security_auth_audit.sh |
| TC-TR-0013-06 | testcases/functional/security-auth/TC-TR-0013-06.md | testcases/function-test/security-auth/security-auth/test_security_auth_disk_encryption.sh | suite2cases/function-test/security-auth/security-auth.json | P0 | KVM/物理机 | 1 | 字段满足；单机 200MB 镜像 LUKS，无外部依赖 | oe_test_security_auth_disk_encryption.sh → test_security_auth_disk_encryption.sh |
| TC-TR-0014-01 | testcases/functional/package-mgmt/TC-TR-0014-01.md | testcases/function-test/package-mgmt/package-mgmt/test_package_mgmt_basic_ops.sh | suite2cases/function-test/package-mgmt/package-mgmt.json | P0 | KVM/物理机 | 1 | 字段满足；dnf 源内 htop 安装/卸载与 glibc 依赖拒绝 | oe_test_package_mgmt_basic_ops.sh → test_package_mgmt_basic_ops.sh |
| TC-TR-0014-02 | testcases/functional/package-mgmt/TC-TR-0014-02.md | testcases/function-test/package-mgmt/package-mgmt/test_package_mgmt_upgrade_downgrade.sh | suite2cases/function-test/package-mgmt/package-mgmt.json | P0 | KVM/物理机 | 1 | 字段满足；源内多版本包按 md 前置条件探测，无候选则 skip | oe_test_package_mgmt_upgrade_downgrade.sh → test_package_mgmt_upgrade_downgrade.sh |
| TC-TR-0014-03 | testcases/functional/package-mgmt/TC-TR-0014-03.md | testcases/function-test/package-mgmt/package-mgmt/test_package_mgmt_error_codes.sh | suite2cases/function-test/package-mgmt/package-mgmt.json | P0 | KVM/物理机 | 1 | 字段满足；dnf download 本仓包后截断，非法操作本地可造 | oe_test_package_mgmt_error_codes.sh → test_package_mgmt_error_codes.sh |
| TC-TR-0014-04 | testcases/functional/package-mgmt/TC-TR-0014-04.md | testcases/function-test/package-mgmt/package-mgmt/test_package_mgmt_repo_metadata.sh | suite2cases/function-test/package-mgmt/package-mgmt.json | P0 | KVM/物理机 | 1 | 字段满足；不可达仓库用 127.0.0.1:9 本地构造 | oe_test_package_mgmt_repo_metadata.sh → test_package_mgmt_repo_metadata.sh |
| TC-TR-0015-01 | testcases/functional/pkgs/TC-TR-0015-01.md | testcases/function-test/pkgs/pkgs/test_pkgs_tar_archive.sh | suite2cases/function-test/pkgs/pkgs.json | P1 | KVM/物理机 | 1 | 字段满足；单机自建 tar 素材 | oe_test_pkgs_tar_archive.sh → test_pkgs_tar_archive.sh |
| TC-TR-0015-02 | testcases/functional/pkgs/TC-TR-0015-02.md | testcases/function-test/pkgs/pkgs/test_pkgs_compress_formats.sh | suite2cases/function-test/pkgs/pkgs.json | P1 | KVM/物理机 | 1 | 字段满足；单机自建 4MB 数据，无外部依赖 | oe_test_pkgs_compress_formats.sh → test_pkgs_compress_formats.sh |
| TC-TR-0015-03 | testcases/functional/pkgs/TC-TR-0015-03.md | testcases/function-test/pkgs/pkgs/test_pkgs_coreutils_file_ops.sh | suite2cases/function-test/pkgs/pkgs.json | P1 | KVM/物理机 | 1 | 字段满足；单机 coreutils 文件操作与权限控制 | oe_test_pkgs_coreutils_file_ops.sh → test_pkgs_coreutils_file_ops.sh |
| TC-TR-0015-04 | testcases/functional/pkgs/TC-TR-0015-04.md | testcases/function-test/pkgs/pkgs/test_pkgs_error_tolerance.sh | suite2cases/function-test/pkgs/pkgs.json | P1 | KVM/物理机 | 1 | 字段满足；损坏包/空间不足全部本地构造（tmpfs） | oe_test_pkgs_error_tolerance.sh → test_pkgs_error_tolerance.sh |
| TC-TR-0015-05 | testcases/functional/pkgs/TC-TR-0015-05.md | testcases/function-test/pkgs/pkgs/test_pkgs_util_linux.sh | suite2cases/function-test/pkgs/pkgs.json | P1 | KVM/物理机 | 1 | 字段满足；单机 util-linux 只读查询与本地文件操作 | oe_test_pkgs_util_linux.sh → test_pkgs_util_linux.sh |
| TC-TR-0016-01 | testcases/functional/install/TC-TR-0016-01.md | - | - | P1 | KVM/物理机 | 2 | md 标可自动化=否；需 ISO 安装流程与安装器交互 | - |
| TC-TR-0017-01 | testcases/functional/install/TC-TR-0017-01.md | - | - | P2 | KVM/物理机 | 2 | md 标可自动化=否；需 ISO 安装流程与安装器交互 | - |
| TC-TR-0018-01 | testcases/functional/install/TC-TR-0018-01.md | - | - | P1 | KVM/物理机 | 2 | md 标可自动化=否；需 ISO 安装流程与安装器交互 | - |
| TC-TR-0019-01 | testcases/functional/install/TC-TR-0019-01.md | - | - | P2 | KVM/物理机 | 2 | md 标可自动化=否；需 ISO 安装流程与安装器交互 | - |
| TC-TR-0020-01 | testcases/functional/install/TC-TR-0020-01.md | - | - | P2 | KVM/物理机 | 2 | md 标可自动化=否；需 ISO 安装流程与磁盘扩容复核 | - |
| TC-TR-0021-01 | testcases/functional/install/TC-TR-0021-01.md | - | - | P1 | KVM/物理机 | 2 | 需宿主侧在引导前接入/移除 data ISO 并重启两次，用例内无法控制引导介质 | - |
| TC-TR-0022-01 | testcases/functional/virtualization/TC-TR-0022-01.md | - | - | P1 | KVM/物理机 | 2 | 需预置可引导 openRuyi riscv64 客户机镜像与 UEFI 固件素材，环境未提供且不能公网获取 | - |
| TC-TR-0022-02 | testcases/functional/virtualization/TC-TR-0022-02.md | - | - | P1 | KVM/物理机 | 2 | 同上，另需串口控制台登录客户机并重启客户机 | - |
| TC-TR-0022-03 | testcases/functional/virtualization/TC-TR-0022-03.md | - | - | P1 | KVM/物理机 | 2 | 同上，另需三台客户机与两个虚拟网络 | - |
| TC-TR-0022-04 | testcases/functional/virtualization/TC-TR-0022-04.md | - | - | P2 | KVM/物理机 | 2 | 同上，依赖客户机镜像与客户机内操作 | - |
| TC-TR-0023-01 | testcases/functional/cloud-native/TC-TR-0023-01.md | testcases/function-test/cloud-native/cloud-native/test_cloud_native_image_pull.sh | suite2cases/function-test/cloud-native/cloud-native.json | P1 | KVM/物理机 | 1 | 单机；owner 放行从公网 registry podman pull alpine:3.21（timeout 包住），校验收到的 digest 与本地一致、容器架构==宿主架构、rmi。镜像选型依据：需 riscv64 manifest，nginx 官方无，故用 alpine | - |
| TC-TR-0023-02 | testcases/functional/cloud-native/TC-TR-0023-02.md | testcases/function-test/cloud-native/cloud-native/test_cloud_native_lifecycle.sh | suite2cases/function-test/cloud-native/cloud-native.json | P1 | KVM/物理机 | 1 | 单机；alpine:3.21，校验 create/start/logs 输出 hello/退出码 0/宿主侧透传 42/stop 后 137/rm 后无残留 | - |
| TC-TR-0023-03 | testcases/functional/cloud-native/TC-TR-0023-03.md | testcases/function-test/cloud-native/cloud-native/test_cloud_native_network.sh | suite2cases/function-test/cloud-native/cloud-native.json | P1 | KVM/物理机 | 1 | 单机；alpine 内 apk add iproute2/iputils 后 commit 本地工具镜像（日志打 rc），校验地址/路由/DNS/跨网/isolate 双向隔离与清理 | - |
| TC-TR-0023-04 | testcases/functional/cloud-native/TC-TR-0023-04.md | testcases/function-test/cloud-native/cloud-native/test_cloud_native_error_cleanup.sh | suite2cases/function-test/cloud-native/cloud-native.json | P1 | KVM/物理机 | 1 | 单机；错误凭据拉 registry.redhat.io 私有镜像、不存在 tag、1M tmpfs 导入 podman save 生成的 >1M 归档，校验 125/ENOSPC/镜像完好/卸载 | - |
| TC-TR-0023-05 | testcases/functional/cloud-native/TC-TR-0023-05.md | testcases/function-test/cloud-native/cloud-native/test_cloud_native_isolation.sh | suite2cases/function-test/cloud-native/cloud-native.json | P1 | KVM/物理机 | 1 | 单机；apk add iproute2/iputils/netcat-openbsd 后 commit 本地工具镜像，对比默认/--privileged/--pid=host/--network=host 四容器的能力、设备、进程与宿主端口视图 | - |
| TC-TR-0024-01 | testcases/functional/desktop/TC-TR-0024-01.md | - | - | P2 | 物理机 | 2 | md 标可自动化=否；需物理显示器与人工观察 | - |
| TC-TR-0025-01 | testcases/functional/toolchain/TC-TR-0025-01.md | testcases/function-test/toolchain/toolchain/test_toolchain_gcc_build.sh | suite2cases/function-test/toolchain/toolchain.json | P1 | KVM/物理机 | 1 | 字段满足；单机 gcc 编译自建 C 程序 | oe_test_toolchain_gcc_build.sh → test_toolchain_gcc_build.sh |
| TC-TR-0025-02 | testcases/functional/toolchain/TC-TR-0025-02.md | testcases/function-test/toolchain/toolchain/test_toolchain_gcc_syntax_error.sh | suite2cases/function-test/toolchain/toolchain.json | P1 | KVM/物理机 | 1 | 字段满足；单机 gcc 语法错误诊断 | oe_test_toolchain_gcc_syntax_error.sh → test_toolchain_gcc_syntax_error.sh |
| TC-TR-0026-01 | testcases/functional/debug/TC-TR-0026-01.md | testcases/function-test/debug/debug/test_debug_gdb_basic.sh | suite2cases/function-test/debug/debug.json | P2 | KVM (RVA20/RVA23) | 1 | 字段满足；单机 gdb 调试自建 C 程序 | oe_test_debug_gdb_basic.sh → test_debug_gdb_basic.sh |
| TC-TR-0026-02 | testcases/functional/debug/TC-TR-0026-02.md | testcases/function-test/debug/debug/test_debug_strace_syscall.sh | suite2cases/function-test/debug/debug.json | P2 | KVM (RVA20/RVA23) | 1 | 字段满足；单机 strace 记录系统调用与信号 | oe_test_debug_strace_syscall.sh → test_debug_strace_syscall.sh |
| TC-TR-0026-03 | testcases/functional/debug/TC-TR-0026-03.md | testcases/function-test/debug/debug/test_debug_valgrind_memory.sh | suite2cases/function-test/debug/debug.json | P2 | KVM (RVA20) | 1 | 字段满足；单机 valgrind 检测自建缺陷程序 | oe_test_debug_valgrind_memory.sh → test_debug_valgrind_memory.sh |
| TC-TR-0026-04 | testcases/functional/debug/TC-TR-0026-04.md | testcases/function-test/debug/debug/test_debug_tool_errors.sh | suite2cases/function-test/debug/debug.json | P2 | KVM/物理机 | 1 | 字段满足；单机，以 openruyi 身份验证错误诊断 | oe_test_debug_tool_errors.sh → test_debug_tool_errors.sh |
| TC-SMOKE-001 | testcases/smoke/TC-SMOKE-001.md | testcases/smoke-test/smoke/test_smoke_boot_login.sh | suite2cases/smoke-test/smoke/smoke.json | P0 | KVM/物理机 | 1 | 字段满足；单机启动后基础命令与本次启动日志 | oe_test_smoke_boot_login.sh → test_smoke_boot_login.sh |

## Phase 1 统计

| 模块 | 用例数 |
|---|---|
| cloud-native | 5 |
| debug | 4 |
| kernel | 5 |
| network | 3 |
| network-multi | 4 |
| package-mgmt | 4 |
| pkgs | 5 |
| security-auth | 6 |
| storage-fs | 8 |
| storage-fs-multi | 1 |
| system | 5 |
| toolchain | 2 |
| smoke | 1 |
| **合计** | **53** |

- `network-multi` 外层 `machine num` 2、`add network interface` 1；`storage-fs-multi` 外层 2 机。
- `network`(3 例) 与 `storage-fs`(8 例) 的外层资源位**保持 1 机不变**——需要 node2 的用例一律进 `*-multi`，不许抬高原套件。
- 与集合 122（`343123195` 时点解析出 11 套 48 例）相比，本次新增 2 套 5 例。

Phase 2 = 14（desktop 1、install 6、network 2、system 1、virtualization 4）。
