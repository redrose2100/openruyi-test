# 批次1 逐例表

分支 feat/ft-batch1，sha 481dafa06f 基础上再加工（最终 sha 见提交）。

## pkg-mgmt (40)

| 用例 | 测什么 | 断言期望 | EXECUTE_T(s) |
|---|---|---|---|
| pkgmgmt_01_install_remove_roundtrip | pkg-mgmt B01: dnf install then dnf remove leaves the package absent | 0:0:absent | 240 |
| pkgmgmt_02_install_file_list_present | pkg-mgmt B01: every path in rpm -ql exists after install | count=nonzero missing=<none> | 240 |
| pkgmgmt_03_remove_leaves_no_files | pkg-mgmt B01: dnf remove leaves no non-directory file behind | <none> | 240 |
| pkgmgmt_04_rpm_verify_clean | pkg-mgmt B01: rpm -V reports no deviation after a fresh install | install=0 verify_rc=0 output=<empty> | 240 |
| pkgmgmt_05_reinstall_verify_clean | pkg-mgmt B01: dnf reinstall keeps the rpm database verifiable | install=0 reinstall=0 verify_rc=0 output=<empty> | 240 |
| pkgmgmt_06_scriptlet_order | pkg-mgmt B01: erase runs %post, %preun and %postun in order | install=0 erase=0 order=post,preun,postun, | 300 |
| pkgmgmt_07_provides_resolution | pkg-mgmt B01: an installed executable resolves to its owning package via provides | yes | 240 |
| pkgmgmt_08_rpmdb_no_duplicates | pkg-mgmt B01: install/remove/install cycles do not duplicate rpmdb entries | rc=clean duplicates=<none> | 300 |
| pkgmgmt_09_upgrade_version_moves | pkg-mgmt B02: upgrading 1.0 -> 2.0 migrates the installed version | install=0 before=1.0 upgrade=0 after=2.0 | 300 |
| pkgmgmt_10_upgrade_replaces_paths | pkg-mgmt B02: upgrade removes the old path instead of keeping both versions | install=0 old_before=1 upgrade=0 old_after=gone new_after=present | 300 |
| pkgmgmt_11_upgrade_config_noreplace | pkg-mgmt B02/A02: %config(noreplace) keeps local edits across upgrade | install=0 edit=0 upgrade=0 marker=present rpmnew=present conf=default=1|local_edit=keep_me| | 300 |
| pkgmgmt_12_upgrade_verify_clean | pkg-mgmt B02: rpm -V is clean after upgrading a package | install=0 upgrade=0 verify_rc=0 output=<empty> content=v2 | 300 |
| pkgmgmt_13_downgrade_version_moves | pkg-mgmt B03: dnf downgrade moves VERSION 2.0 back to 1.0 | install=0 before=2.0 downgrade=0 after=1.0 content=v1 | 300 |
| pkgmgmt_14_downgrade_verify_clean | pkg-mgmt B03: rpm -V stays clean after a downgrade | install=0 downgrade=0 verify_rc=0 output=<empty> | 300 |
| pkgmgmt_15_downgrade_dependency_closure | pkg-mgmt B03: after downgrading app+dep the dependency closure still holds | install=0 downgrade=0 app=1.0 dep=1.0 check_rc=0 problems=<none> | 300 |
| pkgmgmt_16_downgrade_upgrade_roundtrip | pkg-mgmt B03: downgrade then upgrade returns to the newer version cleanly | downgrade=0 mid=1.0 upgrade=0 after=2.0 verify_rc=0 | 300 |
| pkgmgmt_17_downgrade_then_remove | pkg-mgmt B03: a downgraded package can be removed without residue | downgrade=0 remove=0 rpm_q_rc=1 leftover=none | 300 |
| pkgmgmt_18_missing_dep_rejected | pkg-mgmt B04: dnf refuses a local rpm whose Requires cannot be satisfied | install=refused package=absent | 300 |
| pkgmgmt_19_file_conflict_rejected | pkg-mgmt B04: file conflict between two packages is refused, owner unchanged | install_a=0 install_b=refused owner=oeft-conf-a content=oeft-conf-a | 300 |
| pkgmgmt_20_version_constraint_rejected | pkg-mgmt B04: an unsatisfiable versioned Requires is refused, dep untouched | dep_install=0 needy_install=refused dep_version=1.0 needy_package=absent | 300 |
| pkgmgmt_21_conflicts_header_rejected | pkg-mgmt B04: Conflicts: header is honoured and the conflicting package is not installed | a_install=0 b_install=refused a_package_rc=0 b_package=absent | 300 |
| pkgmgmt_22_rpm_test_missing_dep | pkg-mgmt B04: rpm -Uvh --test refuses an unsatisfied Requires without touching rpmdb | rpm_test=refused package_rc=1 | 300 |
| pkgmgmt_23_local_rpm_pulls_repo_dep | pkg-mgmt B04: dnf resolves a local rpm's Requires from the configured repository | install=0 dep=${DEP_PKG} dep_rc=0 app_rc=0 | 300 |
| pkgmgmt_24_interrupted_install_verifydb | pkg-mgmt B05: rpm --verifydb stays consistent after the transaction is SIGKILLed mid-%pre | verifydb_rc=0 output=<empty> interrupted=yes | 300 |
| pkgmgmt_25_interrupted_install_no_partial_files | pkg-mgmt B05: a killed install leaves no half-installed package or payload file | package=absent file=absent | 300 |
| pkgmgmt_26_interrupted_install_retry_succeeds | pkg-mgmt B05: after a killed install the same transaction can be retried successfully | first=absent retry=0 verify_rc=0 content=payload | 360 |
| pkgmgmt_27_interrupted_erase_consistent | pkg-mgmt B05: a killed erase keeps the package fully installed and verifiable | rpm_q_rc=0 verify_rc=0 output=<empty> file=present | 300 |
| pkgmgmt_28_interrupted_erase_retry | pkg-mgmt B05: a killed erase can be retried and then leaves no residue | first=still-installed retry=0 rpm_q_rc=1 file=absent | 360 |
| pkgmgmt_29_transaction_engine_recovers | pkg-mgmt B05: the transaction engine accepts a new repo transaction after a kill | killed_transaction=absent next_transaction=0 package_rc=0 | 360 |
| pkgmgmt_30_history_undo_install | pkg-mgmt B06: dnf history undo reverses an install (package and file disappear) | install=0 undo=0 rpm_q_rc=1 file=absent | 300 |
| pkgmgmt_31_history_undo_remove | pkg-mgmt B06: dnf history undo of a repo removal reinstalls the same version | install=0 remove=0 undo=0 version_restored=yes before='${version_before:-<none>}' after='${version_before:-<none>}' | 300 |
| pkgmgmt_32_history_rollback | pkg-mgmt B06: dnf history rollback to the install transaction restores the package | install=0 remove=0 rollback=0 restored=yes after='${version_before:-<none>}' | 300 |
| pkgmgmt_33_history_undo_service | pkg-mgmt B06: history undo removes the unit file and stops the service it started | install=0 enable=0 before=active undo=0 active=inactive unit_file=absent enabled=disabled | 300 |
| pkgmgmt_34_history_info_lists_package | pkg-mgmt B06: dnf history info reports the package installed by the last transaction | history=reported action=Install | 240 |
| pkgmgmt_35_history_rollback_two_txns | pkg-mgmt B06: dnf history rollback undoes two install transactions at once | install_a=0 install_b=0 both_installed=yes rollback=0 rolled_back=yes | 300 |
| pkgmgmt_36_subpackage_split | pkg-mgmt B01: subpackage payloads are split from the main package | install=0 split=ok-lib-ok main='/opt/oeft/split/bin/main|' lib='/opt/oeft/split/lib/lib.so|' | 300 |
| pkgmgmt_37_subpackage_remove_parent | pkg-mgmt B01: removing a subpackage leaves its independent parent installed | install=0 remove=0 main_rc=0 lib_rc=1 main_file=present lib_file=absent | 300 |
| pkgmgmt_38_subpackage_requires | pkg-mgmt B01: main package Requires its subpackage and both resolve together | install=0 requires_lib=1 main_rc=0 lib_rc=0 | 300 |
| pkgmgmt_39_arch_matches_system | pkg-mgmt B01: installed package architecture is the native arch or noarch | install=0 native=${native} arch=${arch:-<none>} verdict=compatible | 240 |
| pkgmgmt_40_multilib_secondary_arch | pkg-mgmt B01: x86_64 multilib installs i686 and x86_64 of the same package side by side | install=0 x86_64=yes i686=yes archs=i686 x86_64  | 300 |

## storage (28)

| 用例 | 测什么 | 断言期望 | EXECUTE_T(s) |
|---|---|---|---|
| storage_01_etc_usr_separation | storage A01: /etc lives on the root filesystem, not under /usr | etc_target=/ etc_real=/etc under_usr=no | 120 |
| storage_02_etc_usr_split | storage A01: a service package ships config in /etc and the binary in /usr | list=0 etc=present sshd=present | 120 |
| storage_03_config_noreplace | storage A02: a %config(noreplace) file keeps local edits across reinstall | edit=0 reinstall=0 marker=present rpmnew=present | 300 |
| storage_04_config_registered | storage A02: the shipped rsyslog.conf is registered as a config file in rpm | rpm_qc_rc=0 conf_hits=1 | 240 |
| storage_05_readonly_root_write_fails | storage A06: with / remounted read-only, a write fails loudly with EROFS | write=failed errno=reported file=absent | 180 |
| storage_06_mount_roundtrip | storage: loop-backed ext4 survives an unmount/remount roundtrip with data intact | umount=0 remount=0 data=intact | 240 |
| storage_07_readonly_mount_write_fails | storage A06: remounting a mounted fs read-only makes writes fail, data stays intact |  =  | 240 |
| storage_08_nosuid_effective | storage: nosuid mount option really suppresses a setuid-root binary | option=present euid=65534 got_root=no | 240 |
| storage_09_bind_mount | storage: a bind mount exposes the source tree at the target path | bind=0 content=matched findmnt_target=matched | 120 |
| storage_10_mount_move | storage: mount --move transfers a mounted fs to a new target and keeps data readable | mount=0 move=0 source=empty target=mounted data=readable | 240 |
| storage_11_fstab_bad_entry | storage: a malformed /etc/fstab line is rejected by mount -a (no silent skip) | bad_fstab=rejected | 120 |
| storage_12_fstab_valid | storage: the shipped /etc/fstab itself parses cleanly (positive control for the bad-entry case) | entries=non-empty shipped_fstab=accepted | 120 |
| storage_13_fstab_missing_uuid | storage: an fstab entry with a non-existent UUID is rejected, not silently ignored | missing_uuid_entry=rejected | 120 |
| storage_14_fstab_unchanged | storage: fstab experiments never touch the real /etc/fstab | fstab_unchanged=yes | 120 |
| storage_15_fsck_clean | storage: e2fsck reports a freshly made ext4 as clean | fsck_rc=0 | 240 |
| storage_16_fsck_corrupt_superblock | storage: e2fsck detects a destroyed primary superblock | corruption=detected | 240 |
| storage_17_fsck_repair | storage: e2fsck -fy restores a superblock from backup and leaves the fs clean | corruption=detected after_repair=clean | 240 |
| storage_18_quota_limit | storage: ext4 user quota rejects a write past the block limit (EDQUOT) | write_beyond_quota=refused size=${size:-<none>} | 300 |
| storage_19_quota_report | storage: repquota reports the blocks a user actually consumed | write=0 report=0 usage=nonzero | 300 |
| storage_20_lvm_lifecycle | storage: LVM PV/VG/LV lifecycle works and tears down without residue | lifecycle=ok residue=none | 300 |
| storage_21_lvm_extend_online | storage: online LV extend plus resize2fs makes the mounted fs grow | grown=yes | 300 |
| storage_22_lvm_snapshot | storage: an LVM snapshot keeps the point-in-time content after the origin changes | snapshot=0 mount=0 snap_content=version-one origin_content=version-two | 300 |
| storage_23_loop_size | storage: a loop device over a sparse image reports the image size exactly | image_bytes=67108864 loop_bytes=67108864 equal=yes | 120 |
| storage_24_dm_zero | storage: the device-mapper zero target reads back all zeros | dd=0 content=zeros | 120 |
| storage_25_loop_partition | storage: a fresh partition table on a loop device is re-read by the kernel | sfdisk=0 partprobe=0 partition=present | 180 |
| storage_26_disk_full | storage: filling a 16MiB ext4 returns ENOSPC and keeps existing data readable | write=refused errno=reported data=intact usage=full | 240 |
| storage_27_badblocks | storage: badblocks surfaces I/O errors injected by the dm-error target | badblocks_reported_errors=yes | 180 |
| storage_28_busy_umount | storage: umount refuses a busy mount and succeeds once the user is gone | busy_umount=1 busy_state=mounted after_release=0 final=detached | 180 |

## storage-multi (12)

| 用例 | 测什么 | 断言期望 | EXECUTE_T(s) |
|---|---|---|---|
| storage_multi_01_raid1_both_nodes | storage-multi: RAID1 over two loops assembles on both nodes (two machines) | local_rc=0 local_degraded=0 remote_rc=0 remote_degraded=0 | 300 |
| storage_multi_02_raid1_degraded_local | storage-multi: local RAID1 still serves reads after one of two disks is failed | degraded_raid1=served | 300 |
| storage_multi_03_raid1_degraded_remote | storage-multi: RAID1 on node 2 also serves degraded reads after a disk failure | remote_rc=0 state=served | 300 |
| storage_multi_04_raid1_rebuild | storage-multi: a failed RAID1 member re-adds and the array rebuilds to healthy | create=0 failed_member=1 add=0 rebuilt=yes | 360 |
| storage_multi_05_raid0_span | storage-multi: RAID0 spans two disks on both nodes and exposes the summed capacity | local_rc=0 local=summed remote_rc=0 remote=summed | 300 |
| storage_multi_06_raid5_degraded | storage-multi: RAID5 over three loops keeps serving after one member is failed | local=0 mount=0 fail=0 local_data=raid5-payload remote=0 remote_data=remote-raid5 | 360 |
| storage_multi_07_dm_linear | storage-multi: dm-linear concatenates two disks on both nodes with summed capacity | local=summed remote=summed | 300 |
| storage_multi_08_lvm_two_pv | storage-multi: LVM VG over two PVs mounts and serves data on both nodes | two_pv_lvm=lifecycle=ok | 360 |
| storage_multi_09_lvm_on_raid1 | storage-multi: LVM on top of RAID1 keeps serving after one PV member fails | lvm_on_degraded_raid1=served=yes | 360 |
| storage_multi_10_reassemble | storage-multi: RAID1 reassembles after stop (reboot simulation) with data intact | raid1=reassembled=both | 360 |
| storage_multi_11_three_disks | storage-multi: three independent data disks all mount and serve I/O on both nodes | local=3/3 remote=3/3 | 360 |
| storage_multi_12_capacity_consistency | storage-multi: identical RAID1 setups report the same capacity on both nodes | capacity_equal=yes | 300 |

## svc-resource (36)

| 用例 | 测什么 | 断言期望 | EXECUTE_T(s) |
|---|---|---|---|
| svc_01_active_state | svc-resource C01: a started unit reports active consistently | start=0 is_active=active ActiveState=active SubState=running | 120 |
| svc_02_inactive_state | svc-resource C01: a stopped unit reports inactive everywhere | stop=0 is_active=inactive ActiveState=inactive SubState=dead MainPID=0 | 120 |
| svc_03_failed_state | svc-resource C01: a unit whose ExecStart fails reaches failed state | ActiveState=failed Result=exit-code is_active=failed | 120 |
| svc_04_enabled_state | svc-resource C01: enable creates the wants symlink and is-enabled says enabled | enable=0 is_enabled=enabled wants_link=present target=/etc/systemd/system/${UNIT} | 120 |
| svc_05_disabled_state | svc-resource C01: disable removes the wants symlink and reports disabled | disable=0 is_enabled=disabled wants_link=absent | 120 |
| svc_06_masked_state | svc-resource C01: mask makes the unit unmaskable-to-start and is-enabled=masked | masked=yes start_blocked=yes start_after_unmask=0 | 120 |
| svc_07_reload_effective | svc-resource C02: ExecReload really runs and reload keeps the same MainPID | reload=0 marker=present pid_same=yes | 120 |
| svc_08_reload_unsupported | svc-resource C02: reload without ExecReload is refused, not silently accepted | reload_refused=yes process_alive=yes | 120 |
| svc_09_restart_on_failure | svc-resource C03: Restart=on-failure restarts a failing service (NRestarts>0) | restarted=yes | 180 |
| svc_10_no_restart_on_success | svc-resource C03: a successful exit is not restarted by Restart=on-failure | restarted=no ActiveState=inactive SubState=dead | 120 |
| svc_11_restart_limit | svc-resource C03: StartLimitBurst stops the restart loop and leaves the unit failed | reached_failed=1 restarts_at_least_burst=yes stopped=yes | 180 |
| svc_12_restart_on_sigkill | svc-resource C03: SIGKILL on the main process triggers a restart with a new PID |  -ge 1 ] && echo yes || echo no) | 180 |
| svc_13_requires_stop_propagates | svc-resource C04: Requires= propagates stop from the dependency to the dependent unit | requires_stop_propagated=yes A_after=inactive | 150 |
| svc_14_requires_failure_propagates | svc-resource C04: a failed Requires= dependency prevents the dependent from running |  =  | 150 |
| svc_15_wants_failure_isolated | svc-resource C04: Wants= dependency failure does not propagate to the dependent | wants_failure_isolated=yes A=active B=failed | 150 |
| svc_16_wants_stop_isolated | svc-resource C04: stopping a Wants= dependency leaves the dependent running | wants_stop_isolated=yes A=active B=inactive | 150 |
| svc_17_reload_hup | svc-resource C02: ExecReload=/bin/kill -HUP $MAINPID delivers SIGHUP to the service | reload=0 hup_received=present pid_same=yes | 150 |
| svc_18_reload_not_restart | svc-resource C02: reload does not count as a restart (NRestarts stays 0) | reload=0 pid_same=yes restarts=NRestarts_zero active=active | 120 |
| svc_19_sshd_unit_startable | svc-resource C05: the package-declared sshd unit actually starts and listens on 22 | start=0 ActiveState=active port22=listening | 150 |
| svc_20_crond_unit_startable | svc-resource C05: the cronie package-declared crond unit starts from a stopped state | start=0 ActiveState=active SubState=running main_pid_alive=yes | 180 |
| svc_21_stop_kills_children | svc-resource C06: stopping a unit also kills the child processes it spawned | child=gone unit=inactive | 150 |
| svc_22_main_exit_kills_children | svc-resource C06: when MainPID exits, its background child is reaped by systemd | unit=inactive child=gone | 150 |
| svc_23_failed_unit_no_children | svc-resource C06: a failed unit leaves no leftover child processes | unit=failed child=gone | 150 |
| svc_24_cgroup_v2_unified | svc-resource D01: the system runs a unified cgroup v2 hierarchy |  ] && echo yes || echo no) | 60 |
| svc_25_cpu_quota | svc-resource D01: CPUQuota=20% produces real CPU throttling (cpu.stat nr_throttled) | throttled=yes active=active | 180 |
| svc_26_memory_max | svc-resource D01: MemoryMax=32M lands in memory.max and bounds memory.current | memory_max=33554432 within_limit=yes | 180 |
| svc_27_pids_max | svc-resource D01: TasksMax=8 caps pids.current even when the unit forks 20 children | pids_max=8 within_cap=yes | 180 |
| svc_28_io_weight | svc-resource D01: IOWeight=100 is programmed into the unit's io.weight | io_weight=yes unit_value=100 | 150 |
| svc_29_oom_kills_offender | svc-resource D02: a service over MemoryMax is OOM-killed and does not stay active | oom_counter=yes service_killed=yes | 180 |
| svc_30_oom_system_survives | svc-resource D02: the system stays usable after an OOM kill of a service |  -ge 1 ] && echo yes || echo no) system_responsive=${responsive} | 180 |
| svc_31_oom_recorded | svc-resource D02: the OOM event is recorded in memory.events and the journal | oom_event_recorded=yes | 180 |
| svc_32_limit_nofile | svc-resource D03: LimitNOFILE=64 is enforced for the service process | service_nofile=64 | 120 |
| svc_33_limit_nproc | svc-resource D03: LimitNPROC=32 is enforced for the service process | service_nproc=32 | 120 |
| svc_34_limit_inherited | svc-resource D03: the service's ulimit is inherited by its children (cannot be bypassed) | parent_child_inherit=yes values='128,128,' | 120 |
| svc_35_nice | svc-resource D04: Nice=10 is applied to the service's main process | nice=10 | 120 |
| svc_36_ionice | svc-resource D04: IOSchedulingClass=idle is visible through ionice for the service | ionice_idle=yes unit_class=idle | 120 |
