
**pkg-mgmt（40）**
pkgmgmt_01_install_remove_roundtrip — dnf install/remove roundtrip for <v> (install_rc:remove_rc:rpm-q state) — 240s
pkgmgmt_02_install_file_list_present — installed <v> must own a non-empty file list and every listed path must exist — 240s
pkgmgmt_03_remove_leaves_no_files — after dnf remove <v> no package file may remain (remove_rc=<v>) — 240s
pkgmgmt_04_rpm_verify_clean — rpm -V <v> must be silent (no size/mode/owner/digest deviation) — 240s
pkgmgmt_05_reinstall_verify_clean — dnf reinstall <v> must leave a clean, verifiable rpmdb entry — 240s
pkgmgmt_06_scriptlet_order — scriptlet order for oeft-scr (install rc : erase rc : %post,%preun,%postun) — 300s
pkgmgmt_07_provides_resolution — rpm -q --whatprovides <v> must resolve to <v> (actual owner='<v>') — 240s
pkgmgmt_08_rpmdb_no_duplicates — three install/remove cycles of <v> must keep rpmdb free of duplicate names — 300s
pkgmgmt_09_upgrade_version_moves — dnf upgrade of the locally built oeft-upg rpm must migrate VERSION 1.0 -> 2.0 — 300s
pkgmgmt_10_upgrade_replaces_paths — oeft-upg 1.0 -> 2.0 must remove old.txt and install new.txt (no side-by-side payload) — 300s
pkgmgmt_11_upgrade_config_noreplace — upgrade must keep /etc/oeft/upg.conf edits and ship the new default as .rpmnew — 300s
pkgmgmt_12_upgrade_verify_clean — after upgrade oeft-upg files must match the v2 payload and verify clean — 300s
pkgmgmt_13_downgrade_version_moves — dnf downgrade must migrate VERSION 2.0 -> 1.0 and replace the payload with v1 — 300s
pkgmgmt_14_downgrade_verify_clean — downgraded oeft-upg must pass rpm -V with no size/digest/mode deviation — 300s
pkgmgmt_15_downgrade_dependency_closure — downgrading oeft-app/oeft-dep together must leave no unresolved dependency — 300s
pkgmgmt_16_downgrade_upgrade_roundtrip — 2.0 -> 1.0 -> 2.0 roundtrip must land back on 2.0 with a clean rpm -V — 300s
pkgmgmt_17_downgrade_then_remove — removal after a downgrade must drop the rpmdb entry and the payload file — 300s
pkgmgmt_18_missing_dep_rejected — dnf install must fail and install nothing when Requires oeft-nonexistent-dependency is u — 300s
pkgmgmt_19_file_conflict_rejected — installing two rpms that own /opt/oeft/conflict/shared.txt must fail on the second one — 300s
pkgmgmt_20_version_constraint_rejected — Requires oeft-dep >= 9.0 must be rejected while only 1.0 is available — 300s
pkgmgmt_21_conflicts_header_rejected — oeft-b declares Conflicts: oeft-a, so dnf must refuse it while oeft-a is installed — 300s
pkgmgmt_22_rpm_test_missing_dep — rpm -Uvh --test must reject oeft-baddep and leave rpmdb untouched — 300s
pkgmgmt_23_local_rpm_pulls_repo_dep — dnf install of a local rpm must pull its repository dependency <v> — 300s
pkgmgmt_24_interrupted_install_verifydb — rpm --verifydb must stay consistent after a real mid-%pre kill (package must remain unin — 300s
pkgmgmt_25_interrupted_install_no_partial_files — a transaction killed in %pre must leave neither an rpmdb entry nor a payload file — 300s
pkgmgmt_26_interrupted_install_retry_succeeds — re-running the transaction after a kill must install oeft-slow completely — 360s
pkgmgmt_27_interrupted_erase_consistent — killed erase must roll back to the fully installed state (rpmdb + files intact) — 300s
pkgmgmt_28_interrupted_erase_retry — retrying a killed erase must complete the removal without residue — 360s
pkgmgmt_29_transaction_engine_recovers — after a killed transaction, a new dnf transaction must not be blocked by a stale lock — 360s
pkgmgmt_30_history_undo_install — dnf history undo of an install must remove both the package and its files — 300s
pkgmgmt_31_history_undo_remove — history undo of a repo remove must reinstall <v> at the exact version removed — 300s
pkgmgmt_32_history_rollback — history rollback to the install transaction must bring <v> back to that version — 300s
pkgmgmt_33_history_undo_service — history undo of the oeft-svc install must remove the unit and leave the service inactive — 300s
pkgmgmt_34_history_info_lists_package — dnf history info last must report oeft-hist as an Install transaction — 240s
pkgmgmt_35_history_rollback_two_txns — history rollback to the pre-install id must remove both packages installed after it — 300s
pkgmgmt_36_subpackage_split — main/subpackage file ownership must follow the %files split — 300s
pkgmgmt_37_subpackage_remove_parent — removing oeft-split-lib must not touch oeft-split or its payload — 300s
pkgmgmt_38_subpackage_requires — oeft-split requires oeft-split-lib = 1.0-1 and both must install in one transaction — 300s
pkgmgmt_39_arch_matches_system — rpm -q --qf %{ARCH} of <v> must be <v> or noarch — 240s
pkgmgmt_40_multilib_secondary_arch — glibc must be installed for both x86_64 and i686 after adding the multilib package — 300s

**storage（28）**
storage_01_etc_usr_separation — /etc must be on the root filesystem and outside /usr (FHS A01) — 120s
storage_02_etc_usr_split — openssh-server must place config under /etc and sshd under /usr (FHS A01) — 120s
storage_03_config_noreplace — dnf reinstall of <v> must keep /etc edits (%config noreplace) and ship .rpmnew — 300s
storage_04_config_registered — rpm -qc rsyslog must list /etc/rsyslog.conf as a config file — 240s
storage_05_readonly_root_write_fails — write to /etc on a read-only root must fail with EROFS and create nothing — 180s
storage_06_mount_roundtrip — ext4 payload must survive an unmount/remount cycle byte-for-byte — 240s
storage_07_readonly_mount_write_fails —  ] && echo intact || echo changed) — 240s
storage_08_nosuid_effective — nosuid on the loop mount must prevent the setuid copy from running as root — 240s
storage_09_bind_mount — mount --bind must expose src/file.txt at dst with the same content — 120s
storage_10_mount_move — mount --move must detach the source mount and keep the payload readable at the target — 240s
storage_11_fstab_bad_entry — mount -a must reject an fstab line whose device does not exist instead of skipping it — 120s
storage_12_fstab_valid — mount -a --fake must accept the distribution /etc/fstab as shipped — 120s
storage_13_fstab_missing_uuid — mount -a must fail on an fstab UUID that does not exist on this system — 120s
storage_14_fstab_unchanged — temporary fstab edits must not leak into /etc/fstab (isolation requirement) — 120s
storage_15_fsck_clean — a freshly mkfs.ext4 filesystem must pass e2fsck -fn with rc=0 — 240s
storage_16_fsck_corrupt_superblock — e2fsck -fn must report a non-zero status when the primary superblock is zeroed — 240s
storage_17_fsck_repair — e2fsck -fy must repair the zeroed superblock using a backup so a second check is clean — 240s
storage_18_quota_limit — a 4MiB write under a 1MiB user quota must fail instead of silently truncating — 300s
storage_19_quota_report — repquota must account the 32KiB written by <v> (usage column non-zero) — 300s
storage_20_lvm_lifecycle — PV/VG/LV create, mount, write and teardown must all succeed with no PV residue — 300s
storage_21_lvm_extend_online — lvextend + resize2fs must increase the mounted ext4 size (before <v> -> after <v>) — 300s
storage_22_lvm_snapshot — the LVM snapshot must expose the pre-modification content while the origin moved on — 300s
storage_23_loop_size — loop device capacity must match the 64MiB backing image byte for byte — 120s
storage_24_dm_zero — dm-zero must return 4096 zero bytes for a 4096-sector read — 120s
storage_25_loop_partition — after sfdisk + partprobe the kernel must expose <v> as a block device — 180s
storage_26_disk_full — filling the 16MiB ext4 must fail with ENOSPC while existing data stays readable — 240s
storage_27_badblocks — an error-returning block device must be reported by badblocks -n, not scanned as healthy — 180s
storage_28_busy_umount — umount must fail with EBUSY while a file is open and succeed after it is closed — 180s

**storage-multi（12）**
storage_multi_01_raid1_both_nodes — RAID1 over two loop disks must assemble healthy on node1 and node2 — 300s
storage_multi_02_raid1_degraded_local — after failing one member the mounted RAID1 must keep old data readable and accept writes — 300s
storage_multi_03_raid1_degraded_remote — node 2 RAID1 must keep old data readable and accept writes after one member fails — 300s
storage_multi_04_raid1_rebuild — re-adding <v> must bring the RAID1 back to degraded=0 within 90s — 360s
storage_multi_05_raid0_span — RAID0 across two 64MiB loops must expose >125MiB on both nodes — 300s
storage_multi_06_raid5_degraded — 3-disk RAID5 must serve reads after one member fails on both nodes — 360s
storage_multi_07_dm_linear — dm-linear capacity must equal the sum of both backing devices on node1 and node2 — 300s
storage_multi_08_lvm_two_pv — a VG spanning two loop PVs must mount and serve data on node1 and node2 — 360s
storage_multi_09_lvm_on_raid1 — an LV on RAID1 must keep read/write working after one RAID member is failed — 360s
storage_multi_10_reassemble — a stopped RAID1 must reassemble and expose its data on node1 and node2 — 360s
storage_multi_11_three_disks — all three data disks must mount and serve I/O on node1 and node2 — 360s
storage_multi_12_capacity_consistency — identical 2x64MiB RAID1 arrays must report identical usable size on node1 and node2 — 300s

**svc-resource（36）**
svc_01_active_state — is-active and ActiveState/SubState must agree on an active unit (C01) — 120s
svc_02_inactive_state — after stop the unit must be inactive/dead with no MainPID (C01) — 120s
svc_03_failed_state — a unit whose ExecStart exits 1 must be failed, not silently inactive (C01) — 120s
svc_04_enabled_state — enable must create the multi-user.target.wants symlink and report enabled (C01) — 120s
svc_05_disabled_state — disable must remove the wants symlink and report disabled (C01) — 120s
svc_06_masked_state — mask must link the unit to /dev/null, report masked and reject start (C01) — 120s
svc_07_reload_effective — systemctl reload must execute ExecReload without replacing the MainPID (C02) — 120s
svc_08_reload_unsupported — reload on a unit without ExecReload must return non-zero and keep the process running (C — 120s
svc_09_restart_on_failure — Restart=on-failure must increase NRestarts for a failing ExecStart (C03) — 180s
svc_10_no_restart_on_success — an ExecStart exit 0 must not be restarted by Restart=on-failure (C03) — 120s
svc_11_restart_limit — StartLimitBurst=2 must stop the restart loop with the unit failed (C03) — 180s
svc_12_restart_on_sigkill — restarted=yes NRestarts_nonzero=yes — 180s
svc_13_requires_stop_propagates — stopping a Requires= dependency must stop the dependent unit too (C04) — 150s
svc_14_requires_failure_propagates —  ] && echo yes || echo no) dependency=<v> — 150s
svc_15_wants_failure_isolated — a failing Wants= dependency must not stop the dependent unit (C04) — 150s
svc_16_wants_stop_isolated — stopping a Wants= dependency must leave the dependent unit active (C04) — 150s
svc_17_reload_hup — ExecReload must SIGHUP the running process without replacing it (C02) — 150s
svc_18_reload_not_restart — reload must keep the service active with the same PID and NRestarts=0 (C02) — 120s
svc_19_sshd_unit_startable — openssh-server's sshd unit must start and listen on port 22 (C05) — 150s
svc_20_crond_unit_startable — the cronie crond unit must start and keep a live MainPID (C05) — 180s
svc_21_stop_kills_children — systemctl stop must kill the child process of the unit, not leave it orphaned (C06) — 150s
svc_22_main_exit_kills_children — a background child left behind by an exiting MainPID must not survive the unit (C06) — 150s
svc_23_failed_unit_no_children — a failed unit must not leave the sleep child running after the failure (C06) — 150s
svc_24_cgroup_v2_unified — hierarchy=v2 controllers_present=yes — 60s
svc_25_cpu_quota — CPUQuota=20% must throttle a busy loop (nr_throttled > 0) while the unit stays active (D — 180s
svc_26_memory_max — MemoryMax=32M must be applied to memory.max and keep current usage under the cap (D01) — 180s
svc_27_pids_max — TasksMax=8 must cap pids.max and keep pids.current at or below 8 (D01) — 180s
svc_28_io_weight — IOWeight=100 must appear in the unit cgroup io.weight (D01) — 150s
svc_29_oom_kills_offender — a 64MiB allocation under MemoryMax=16M must be OOM-killed and stop the unit (D02) — 180s
svc_30_oom_system_survives — oom_kill_counter_positive=yes system_responsive=yes — 180s
svc_31_oom_recorded — cgroup v2 memory.events must increment oom_kill for the killed service (D02) — 180s
svc_32_limit_nofile — LimitNOFILE=64 must be visible as ulimit -n inside the service process (D03) — 120s
svc_33_limit_nproc — LimitNPROC=32 must be visible as ulimit -u inside the service process (D03) — 120s
svc_34_limit_inherited — a child of the service must inherit LimitNOFILE=128 and cannot raise it (D03) — 120s
svc_35_nice — Nice=10 must be visible as field 19 of /proc/MainPID/stat (D04) — 120s
svc_36_ionice — IOSchedulingClass=idle must show up as ionice class idle for MainPID (D04) — 120s
