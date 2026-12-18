# smoke-test 设计

本文说明 `os` 分支 smoke 用例集的设计原则、10 个套件的模块划分，以及"每套 10 例、共 100 例"这个规模的来由。

取数时刻 **2026-12-18**，命令 `git ls-tree -r --name-only origin/os`（套件与用例清单逐条核对）。

## 1 定位

smoke 只回答一个问题：**这台机器装完以后，基本盘还在不在。** 它不追求功能深度，不做性能度量，不需要外部网络、外部服务或第二台机器。

实测范围：

| 项 | 值 | 取数方式 |
| --- | --- | --- |
| 套件数 | 10 | `git ls-tree --name-only origin/os:suite2cases/smoke-test` → 10 个 `.json` |
| 每套用例数 | 10（10 套全为 10） | `git ls-tree --name-only origin/os:testcases/smoke-test/<套件>` 计数 |
| 用例总数 | 100 | 同上合计 |
| 资源声明 | 10 个套件全部 `machine type = kvm`、`machine num = 1`，无 `add disk`、无 `add network interface` | 逐 JSON 读 `machine type` / `machine num` |
| 单例超时 | 全部 `EXECUTE_T=60` | 读脚本头 |
| 断言数 | 100 个脚本**各含且仅含 1 个 `CHECK_RESULT`** | `grep -c CHECK_RESULT` 逐文件统计，结果分布为 `100 × 1` |

单机 + `kvm` + 无额外资源的组合意味着：**10 个套件可以在一台虚拟机上依次跑完，不需要排队等物理机，也不需要准备额外磁盘与网卡。** 这是 smoke 最重要的工程性质。

## 2 设计原则

### 2.1 一例一检查点

一条用例只验证一个可观察事实。不要把"`ls` 能用 + `cp` 能用 + `rm` 能用"塞进一个脚本，也不要为了省脚本数量合并同类断言。

对照：`test_smoke_net_default_route.sh` 只查默认路由是否存在且带 `via` 网关与 `dev` 网卡；`test_smoke_net_loopback_ping.sh` 只查 `127.0.0.1` 可达。两者失败原因完全不同，合并后就无法从报告里区分是路由缺失还是回环被破坏。

### 2.2 一例一断言

每个脚本**只有一个** `CHECK_RESULT`，它前面允许有多条 `test` 条件，由 `&&` 串成"全部成立才算通过"。这样报告里的 pass/fail 与检查点一一对应，不会出现"前半通过后半失败但报告只显示一行"的模糊结论。

实测 100 个脚本的 `CHECK_RESULT` 数量分布全部为 1，无一例外。

### 2.3 断言必须可能为假

断言要挑"发行版真的可能做错"的事实，不写恒真式：

| 反例（恒真） | 本套件的写法 |
| --- | --- |
| `test -x /usr/bin/ls` | 真正执行 `ls` 并校验输出条目与退出码 |
| `test -f /etc/os-release` | 读四个必填字段 `NAME`/`ID`/`VERSION_ID`/`PRETTY_NAME`，逐个断言非空 |
| `command -v ip` | `ip route show default` 后断言存在 `default` 行且能解析出 `via` 与 `dev` |
| `test -d /tmp` | 在 `/tmp` 下实际建目录/写文件，再校验可写与内容 |

判断标准：把被测发行版打一个"少打包一个文件、服务默认不启用、配置字段缺失"的补丁，这条用例应该变红。如果不变红，断言就没有价值。

### 2.4 前置自带

用例不许假设"机器上已经有某个服务/某份数据/某个测试用户"。凡是能本地构造的，一律在 `pre_test` 里造：

- `test_smoke_runtime_make_optional.sh` 自己写一份 `Makefile`，再执行 `make`；
- `test_smoke_text_tar_roundtrip.sh` / `gzip_roundtrip.sh` 自己生成素材再解包比对；
- `test_smoke_boot_user_create.sh` 自建用户、`post_test` 删掉；
- 临时目录统一用 `/tmp/smoke_<模块>_<检查>`，`pre_test` 先 `rm -rf` 再 `mkdir -p`，`post_test` 删干净。

这样任意两条用例的先后顺序打乱都不影响结论，也满足 [测试用例检视规范.md](测试用例检视规范.md) 第 2.4 节"每个用例必须独立"。

### 2.5 失败消息写"对象 + 期望"

`CHECK_RESULT` 的第三个参数必须是给人看的中文句子，格式固定为 **`<对象> 应 <期望>, 实际: <实测值>`**。实测样例：

```bash
test -r "${osr}" && test -z "${missing}"
CHECK_RESULT $? 0 0 "/etc/os-release NAME/ID/VERSION_ID/PRETTY_NAME 应可读且非空, 实际: 缺失字段='${missing:-none}' NAME='${name}'"
```

```bash
test "${route_rc}" -eq 0 && test "${default_count}" -ge 1 && test -n "${gateway}" && test -n "${dev}"
CHECK_RESULT $? 0 0 "默认路由应存在并带 via 网关与 dev 网卡, 实际: rc=${route_rc} count=${default_count} gateway='${gateway}' dev='${dev}' stderr='$(cat "${TEST_DIR}/route.err")'"
```

要点：把每个参与判断的变量都打出来（退出码、计数、解析出的字段、stderr 内容）。看报告的人不需要登机器、不需要读脚本，就能判断是产品问题还是环境问题。

### 2.6 `_optional` 用例的例外写法

100 例中有 5 例带 `_optional` 后缀：`smoke-log/test_smoke_log_audit_status_optional`、`smoke-net/test_smoke_net_ethtool_optional`、`smoke-runtime/test_smoke_runtime_make_optional`、`smoke-runtime/test_smoke_runtime_pip_optional`、`smoke-text/test_smoke_text_diff_optional`。

它们的写法是：`pre_test` 里用 `command -v <工具>` 探测，工具没随镜像打包就打一行 `[skip-optional] <工具> not packaged` 并 `exit 0`；工具存在则必须完整通过断言。

| 项 | 说明 |
| --- | --- |
| 判据 | "这个工具**可能不打包**"且"它的缺失不算发行版缺陷"。auditd 的 `auditctl`、`ethtool`、`make`、`pip`、`diff` 都属于此类：openRuyi 最小镜像不保证带 |
| 与跳过规范的差异 | [外部依赖跳过规范.md](外部依赖跳过规范.md) 要求外部资源缺失时 `exit 255`（报告记 skipped）；本批 `_optional` 用例用 `exit 0`（计 pass 并留日志）。**差异是有意的**：外部资源缺失是环境不足、必须可见；工具未打包是镜像裁剪的正常结果、不该污染 smoke 的通过率。口径是否统一由 owner 定，本文件只记录现状 |
| 不许滥用 | 只有"工具不存在"能这样写。"工具存在但行为不对"必须走正常断言变红，不许在断言失败后 `exit 0` |

## 3 十个套件按模块划分

| # | 套件 | 模块 | 覆盖的基本盘 |
| --- | --- | --- | --- |
| 1 | `smoke-boot` | 启动与系统身份 | 内核映像、`os-release`、hostname、locale、timezone、machine-id、root 登录、建用户、dmesg、启动耗时 |
| 2 | `smoke-cmd` | 基础文件命令 | `ls` `cat` `cp` `mv` `rm` `mkdir` `ln` `chmod` `chown` `df` |
| 3 | `smoke-fs` | 文件系统与挂载 | 根挂载点、`fstab`、`blkid`/`lsblk` 可读、根与 `/tmp`/`/var/log` 可写、根用量、`find`、unlink |
| 4 | `smoke-log` | 日志与账户权限 | journald 有内容、`/etc/hosts`、`passwd`/`shadow` 权限、`sshd_config` 语法、`su`/`sudo`、`timedatectl`、chronyd、磁盘未满 |
| 5 | `smoke-net` | 网络基础 | 默认路由、地址/路由解析、网卡 up、回环 ping、`getent hosts`、hostname 解析、`ss` 监听、`ip_forward`、`ethtool` |
| 6 | `smoke-pkg` | 包管理 | `dnf list installed`、`dnf --version`、`repolist`、本地装/卸、`rpm -qi`/`-ql`/`-q` 核心包/`-V` 核心包/`--checksig` |
| 7 | `smoke-proc` | 进程与资源视图 | `ps`、`top -b`、`uptime`、`free`、`/proc/cpuinfo`、`/proc/meminfo`、`sysctl`、`ulimit`、`nice`、信号自检 |
| 8 | `smoke-runtime` | 运行时与工具链 | `bash`、`python3`、`perl`、`openssl`、`tar`、`ldd`、`ldconfig`、ssh 客户端、`make`、`pip` |
| 9 | `smoke-service` | systemd 与服务状态 | `systemd is-system-running`、无 failed 单元、`list-units`/`list-timers`、sshd/journald/dbus/udev/getty/network 为 active |
| 10 | `smoke-text` | 文本与归档工具 | `grep`、`sed`、`awk`、`wc`、`head`/`tail`、`sort`/`uniq`、`md5sum`、`tar`/`gzip` 往返、`diff` |

模块划分的依据是"出问题时找谁"：boot 找内核与安装器，pkg 找打包，service 找 unit 文件与默认 enable 状态，runtime 找工具链与解释器。一个套件对应一类责任人。

## 4 一百例清单

以下清单逐条来自 `origin/os:testcases/smoke-test/<套件>/`（2026-12-18），脚本名去掉 `.sh` 即 `cases[].name`。

### 4.1 `smoke-boot`（10）

`test_smoke_boot_dmesg_readable`、`test_smoke_boot_hostname_static_match`、`test_smoke_boot_kernel_image_present`、`test_smoke_boot_locale_available`、`test_smoke_boot_machine_id_present`、`test_smoke_boot_os_release_fields`、`test_smoke_boot_root_login`、`test_smoke_boot_systemd_analyze_boot`、`test_smoke_boot_timezone_valid`、`test_smoke_boot_user_create`

### 4.2 `smoke-cmd`（10）

`test_smoke_cmd_cat`、`test_smoke_cmd_chmod`、`test_smoke_cmd_chown`、`test_smoke_cmd_cp`、`test_smoke_cmd_df`、`test_smoke_cmd_ln`、`test_smoke_cmd_ls`、`test_smoke_cmd_mkdir`、`test_smoke_cmd_mv`、`test_smoke_cmd_rm`

### 4.3 `smoke-fs`（10）

`test_smoke_fs_blkid_readable`、`test_smoke_fs_df_root_usage`、`test_smoke_fs_find_after_mkdir`、`test_smoke_fs_fstab_readable`、`test_smoke_fs_lsblk_readable`、`test_smoke_fs_mount_root_present`、`test_smoke_fs_root_writable`、`test_smoke_fs_tmp_writable`、`test_smoke_fs_unlink_invisible`、`test_smoke_fs_var_log_writable`

### 4.4 `smoke-log`（10）

`test_smoke_log_audit_status_optional`、`test_smoke_log_chronyd_running`、`test_smoke_log_etc_hosts_readable`、`test_smoke_log_journal_nonempty`、`test_smoke_log_no_disk_full`、`test_smoke_log_passwd_perm`、`test_smoke_log_shadow_perm`、`test_smoke_log_sshd_config_syntax`、`test_smoke_log_su_or_sudo`、`test_smoke_log_timedatectl`

### 4.5 `smoke-net`（10）

`test_smoke_net_default_route`、`test_smoke_net_ethtool_optional`、`test_smoke_net_getent_hosts`、`test_smoke_net_hostname_resolve`、`test_smoke_net_iface_up`、`test_smoke_net_ip_addr_parse`、`test_smoke_net_ip_forward_readable`、`test_smoke_net_ip_route_parse`、`test_smoke_net_loopback_ping`、`test_smoke_net_ss_listen`

### 4.6 `smoke-pkg`（10）

`test_smoke_pkg_dnf_list_installed`、`test_smoke_pkg_dnf_version`、`test_smoke_pkg_local_install`、`test_smoke_pkg_local_remove`、`test_smoke_pkg_repolist`、`test_smoke_pkg_rpm_checksig`、`test_smoke_pkg_rpm_info`、`test_smoke_pkg_rpm_list_files`、`test_smoke_pkg_rpm_query_core`、`test_smoke_pkg_rpm_verify_core`

### 4.7 `smoke-proc`（10）

`test_smoke_proc_cpuinfo`、`test_smoke_proc_free_parse`、`test_smoke_proc_kill_self_check`、`test_smoke_proc_meminfo`、`test_smoke_proc_nice_run`、`test_smoke_proc_ps`、`test_smoke_proc_sysctl_read`、`test_smoke_proc_top_batch`、`test_smoke_proc_ulimit_read`、`test_smoke_proc_uptime`

### 4.8 `smoke-runtime`（10）

`test_smoke_runtime_bash`、`test_smoke_runtime_ldconfig`、`test_smoke_runtime_ldd`、`test_smoke_runtime_make_optional`、`test_smoke_runtime_openssl`、`test_smoke_runtime_perl`、`test_smoke_runtime_pip_optional`、`test_smoke_runtime_python3`、`test_smoke_runtime_ssh_client`、`test_smoke_runtime_tar_version`

### 4.9 `smoke-service`（10）

`test_smoke_service_dbus_active`、`test_smoke_service_getty_active`、`test_smoke_service_journald_active`、`test_smoke_service_network_active`、`test_smoke_service_sshd_active`、`test_smoke_service_systemctl_list_units`、`test_smoke_service_systemctl_list_timers`、`test_smoke_service_systemd_is_running`、`test_smoke_service_systemd_no_failed`、`test_smoke_service_udev_active`

### 4.10 `smoke-text`（10）

`test_smoke_text_awk`、`test_smoke_text_diff_optional`、`test_smoke_text_grep`、`test_smoke_text_gzip_roundtrip`、`test_smoke_text_head_tail`、`test_smoke_text_md5sum_verify`、`test_smoke_text_sed`、`test_smoke_text_sort_uniq`、`test_smoke_text_tar_roundtrip`、`test_smoke_text_wc`

## 5 为什么是 10 套 × 10 例

### 5.1 10 个套件：按"出问题找谁"切，不按包切

smoke 的失败必须能立刻定位到责任人，因此套件边界对齐**问题归属**而不是包清单：

- 一个套件 = 一个模块 = 一类责任人（boot → 内核/安装器；pkg → 打包；service → unit 与默认启用状态；runtime → 工具链）。
- 10 个模块覆盖了"装完能不能用"必须验证的全部基础面：启动、文件命令、文件系统、日志权限、网络、包管理、进程视图、运行时、服务、文本工具。少于 10 个会留下整块盲区（例如只有启动和命令，打包与服务的默认状态就没人查）；多于 10 个则开始出现"同一责任人被拆成两套"的冗余，报告里看不出区别。
- 套件数直接等于平台上的调度单元数：10 个套件、每套单机，意味着一台机器串行跑 10 轮，任意一轮卡住只影响一个模块的结论。

### 5.2 每套 10 例：一个模块的最小完备集

每个套件 10 例，取的是"该模块最常见的 10 个可观察事实"，覆盖"文件在不在、命令能不能跑、输出对不对、权限对不对、默认状态对不对"这几类失败模式。例如 `smoke-service` 的 10 例分成三组：systemd 整体状态（`is_running`、`no_failed`）、单元清单（`list_units`、`list_timers`）、关键服务 active（sshd/journald/dbus/udev/getty/network）——整体状态挂了与某个 unit 没启用是两种不同缺陷，必须分开报。

10 这个数量也是**执行成本的折中**：单例 `EXECUTE_T=60`，10 例一套、10 套 100 例，即使串行执行也在一次 smoke 窗口内跑完；如果把每套扩到 30 例，smoke 就退化成功能测试，反馈周期变长，红灯不再"一眼看出是基本盘塌了"。

### 5.3 100 例：规模与信号质量

| 规模 | 优点 | 缺点 |
| --- | --- | --- |
| < 50 例 | 快 | 模块覆盖不全，容易出现"smoke 全绿但镜像装不上包" |
| **100 例（现状）** | 10 个模块各 10 个检查点；单机可跑完；报告按模块聚合一眼可读 | 每模块只有 10 个检查点，深度不足——这是刻意的，深度交给 `function-test` |
| > 200 例 | 覆盖更细 | 反馈慢；失败原因分散，"是否可发布"的判断变模糊 |

100 例是**冒烟门槛**而不是覆盖率指标。它不负责证明发行版功能齐全，只负责证明"基本盘没塌"；任何一条红都应当阻断发布。

## 6 清单来源与复核

清单不是设计稿，是 `os` 分支的实际目录。复核命令（2026-12-18 执行）：

```bash
# 套件清单
git ls-tree --name-only origin/os:suite2cases/smoke-test

# 每个套件的用例清单
git ls-tree --name-only origin/os:testcases/smoke-test/smoke-boot

# 每套数量（10 套 × 10 例）
for d in $(git ls-tree --name-only origin/os:testcases/smoke-test); do
    echo "$d $(git ls-tree --name-only "origin/os:testcases/smoke-test/$d" | wc -l)"
done

# 每例断言数（全部为 1）
git ls-tree -r --name-only origin/os:testcases/smoke-test | while read -r f; do
    git show "origin/os:testcases/smoke-test/$f" | grep -c CHECK_RESULT
done | sort | uniq -c
# 输出：100 1
```

目录变了就以目录为准并同步修订本文；本文不预设"应该有哪些用例"。
