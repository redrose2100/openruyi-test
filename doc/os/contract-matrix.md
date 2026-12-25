# 发行版契约矩阵

"这套测试够不够"的唯一判据不是用例数，而是**这张表被填满**：每条契约至少有一条能变红的用例。
状态只有三种：`覆盖`（有且能失败）、`部分`（只覆盖了主路径）、`缺口`（无用例）。

> 维护规则：新增契约先加行、再写用例；用例被删时必须同步改这一行，不允许表与仓库对不上。
> 来源列写依据（FHS / POSIX / systemd 文档 / 本项目 SPECS / 发行版承诺），便于争议时回溯。

## A 文件系统与布局

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| A01 | `/usr` 与 `/etc` 分离，配置在 `/etc`、程序在 `/usr` | FHS 3.0 | behavior/storage, repo-checks | 部分 |
| A02 | `%config(noreplace)` 的配置文件升级时保留用户修改 | SPECS 约定 | behavior/install-upgrade | 部分 |
| A03 | `/tmp` 权限 1777、`/root` 仅 root 可写 | FHS | security/hardening/file-permission | 覆盖 |
| A04 | 系统目录内无 world-writable 普通文件 | 等保 2.0 | security/hardening/file-permission | 覆盖 |
| A05 | SUID/SGID 清单相对基线无新增 | CIS | security/hardening/file-permission | 覆盖 |
| A06 | 只读根下写操作必须报错（不得静默丢数据） | 发行版承诺 | behavior/storage | 缺口 |

## B 包管理与升级

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| B01 | 安装/卸载后 `rpm -V` 干净、无残留文件 | rpm 语义 | behavior/pkg-mgmt, packages/* | 覆盖 |
| B02 | 升级后版本号准确迁移、旧文件被替换而非并存 | 发行版承诺 | behavior/pkg-mgmt | 部分 |
| B03 | 降级后依赖仍闭合 | dnf 语义 | behavior/pkg-mgmt | 缺口 |
| B04 | 依赖缺失时拒装并非零退出 | dnf 语义 | behavior/pkg-mgmt | 覆盖 |
| B05 | 事务中途中断后 `rpm --verifydb` 一致、无半装状态 | rpm 语义 | behavior/pkg-mgmt | 缺口 |
| B06 | `dnf history` 回滚后版本/文件/服务状态回到事务前 | dnf 语义 | behavior/pkg-mgmt | 缺口 |
| B07 | 仓库依赖闭合（每个 Requires 都能被仓库满足） | 仓库契约 | function-test/packages/repo-checks | 覆盖 |
| B08 | 同一路径不被多个包提供 | 仓库契约 | repo-checks | 覆盖 |
| B09 | 导出符号与 so 主版本号相对基线无删除 | LSB / 发行版承诺 | repo-checks | 覆盖 |

## C 服务与进程

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| C01 | unit 六态与 `is-active`/`is-enabled` 一致 | systemd 文档 | behavior/svc-resource | 覆盖 |
| C02 | `ExecReload` 存在时 reload 真生效，否则明确不支持 | systemd 文档 | behavior/svc-resource | 覆盖 |
| C03 | `Restart=on-failure` 生效、超过限制后停止 | systemd 文档 | behavior/svc-resource | 部分 |
| C04 | `Requires` 失败传播停止；`Wants` 不传播 | systemd 文档 | behavior/svc-resource | 缺口 |
| C05 | 包声明的 unit 能 start（不只文件存在） | 发行版承诺 | packages/*、smoke-service | 覆盖 |
| C06 | 服务退出后无残留子进程 | PID 1 语义 | behavior/svc-resource | 部分 |

## D 资源与调度

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| D01 | cgroup v2 CPU/内存/IO/pids 限额实测生效 | 内核文档 | behavior/svc-resource, matrix/cgroup | 部分 |
| D02 | OOM 触发后目标进程被 kill 且系统存活 | 内核文档 | behavior/svc-resource | 部分 |
| D03 | ulimit 生效且不可被子进程绕过 | POSIX | behavior/svc-resource | 缺口 |
| D04 | nice/ionice 生效 | POSIX | behavior/svc-resource | 缺口 |

## E 网络

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| E01 | 网络配置重启后保持 | 发行版承诺 | behavior/network | 部分 |
| E02 | 路由表/默认路由变更可回滚 | 发行版承诺 | behavior/network | 部分 |
| E03 | DNS 解析正确、resolv.conf 被覆盖后有恢复策略 | 发行版承诺 | behavior/network | 缺口 |
| E04 | 防火墙规则生效可验证（不是"命令返回 0"） | 发行版承诺 | behavior/network | 缺口 |
| E05 | bond/vlan/bridge 可用，成员故障不整网中断 | 内核文档 | behavior/network | 缺口 |
| E06 | 多机连通与断网自动恢复 | 发行版承诺 | behavior/network-multi | 缺口 |

## F 内核与驱动

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| F01 | 内核参数（sysctl）契约值与来源一致 | KSPP / 发行版承诺 | behavior/kernel, security/*hardening | 覆盖 |
| F02 | `sysfs`/`procfs` 关键节点的类型/权限/格式 | 内核文档 | behavior/kernel | 部分 |
| F03 | 模块可加载卸载，卸载后节点消失 | 内核文档 | behavior/kernel | 部分 |
| F04 | 架构与 ABI（指针宽度、时间位数）一致 | ABI 承诺 | behavior/kernel | 覆盖 |
| F05 | RAS/EDAC 错误计数可读可清零、事件留痕 | 内核文档 | behavior/kernel, reliability/ras | 缺口 |
| F06 | syscall 语义符合 POSIX（上游子集） | POSIX | upstream/ltp-syscall | 缺口 |
| F07 | 块层行为（上游子集） | 内核文档 | upstream/blktests | 缺口 |

## G 日志与审计

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| G01 | journald 持久化：重启后日志在 | systemd 文档 | behavior/log-audit | 部分 |
| G02 | 日志轮转按大小/时间生效且不丢关键行 | 发行版承诺 | behavior/log-audit | 缺口 |
| G03 | rsyslog 规则路由正确，远端转发失败要报错 | 发行版承诺 | behavior/log-audit | 缺口 |
| G04 | auditd 规则挂上后真产生审计事件 | 内核审计 | security/audit/audit-integrity | 覆盖 |
| G05 | panic 后 pstore/ramoops 有内容（无硬件则 255 带原因） | 内核文档 | behavior/log-audit | 缺口 |

## H 认证与权限

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| H01 | 用户/组 UID 不复用、系统账户范围正确 | 发行版承诺 | behavior/auth-time | 缺口 |
| H02 | PAM 栈模块顺序生效、失败返回码正确 | Linux-PAM | behavior/auth-time, security/auth | 部分 |
| H03 | sudo 授权/拒绝可验证，sudoers 语法错误被拒 | sudo 文档 | behavior/auth-time | 缺口 |
| H04 | ssh 密钥与口令两种认证真走通；禁用后确实不能登 | OpenSSH 文档 | behavior/auth-time, security/auth | 覆盖 |
| H05 | 密码策略/过期/失败锁定生效 | Linux-PAM | behavior/auth-time | 缺口 |
| H06 | 弱 MAC/KEX/加密算法默认不可协商 | CIS | security/hardening/auth-remote | 覆盖 |
| H07 | 二进制加固：PIE/RELRO/NX/canary/FORTIFY 达标 | CIS | security/hardening/binary-hardening | 覆盖 |
| H08 | 文件 capability 集合不超出仓库基线 | 内核 / 发行版承诺 | security/hardening/binary-hardening | 覆盖 |

## I 时间

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| I01 | chrony/NTP 有源时同步、无源时明确失败 | 发行版承诺 | behavior/auth-time | 部分 |
| I02 | 时区切换生效且不破坏已有时刻 | 发行版承诺 | behavior/auth-time | 缺口 |
| I03 | 时钟跳变后单调时钟不倒退 | POSIX | behavior/auth-time | 缺口 |
| I04 | hwclock 与系统时钟一致、重启后保持 | 发行版承诺 | behavior/auth-time | 缺口 |

## J 容器与虚拟化

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| J01 | 镜像本地导入与仓库拉取均可用，摘要校验失败即拒 | OCI | behavior/container | 缺口 |
| J02 | 容器生命周期与退出码透传 | OCI | behavior/container | 缺口 |
| J03 | 容器网络（端口映射、DNS、互通） | OCI | behavior/container | 缺口 |
| J04 | 存储驱动层数与空间回收 | OCI | behavior/container | 缺口 |

## K 安装与升级

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| K01 | 最小/标准装机成功，分区方案生效 | 发行版承诺 | behavior/install-upgrade | 缺口 |
| K02 | 跨版本升级完成且服务配置保留 | 发行版承诺 | behavior/install-upgrade | 缺口 |
| K03 | 回滚后系统可启动、配置一致 | 发行版承诺 | behavior/install-upgrade | 缺口 |
| K04 | 升级中断后可恢复 | 发行版承诺 | behavior/install-upgrade | 缺口 |

## L 安全基线

| ID | 契约 | 来源 | 覆盖用例 | 状态 |
|---|---|---|---|---|
| L01 | 内核加固项与 KSPP 基线一致 | KSPP | security/hardening/kernel-hardening | 覆盖 |
| L02 | 已知 CVE 的修复可验证 | 发行版安全公告 | security/cve/* | 覆盖 |
| L03 | openscap 在发行版自有 datastream 上可评估并产出结果 | OpenSCAP+SSG | security/hardening/openscap | 覆盖 |
| L04 | 硬化指数不低于基线 | lynis | security/hardening/lynis | 覆盖 |
| L05 | 数据保护：LUKS / clevis / IMA 路径可用 | 发行版承诺 | security/dataprotect | 部分 |

## 统计

```
覆盖   22 条
部分   15 条
缺口   31 条
合计   68 条契约
```

> 本块数字由表体逐行统计得出（`grep -cE '^\| [A-L][0-9]+'` 与状态列计数），改动表体后必须同步重算。
