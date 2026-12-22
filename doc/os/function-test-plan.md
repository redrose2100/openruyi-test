# function-test 规划

`function-test/` 分四层：`behavior`（手写行为）、`packages`（包级，生成）、`matrix`（参数矩阵）、
`upstream`（上游套件）。本文件只写 `behavior` 与 `matrix`，另两份见 `package-test-plan.md`、
`upstream-plan.md`。

## behavior：11 套 / 274 例

判定标准：**单机（少数 2 台）、单关注点、单例分钟级**。断言对象是"发行版是否把这件事配对"，
不是"内核实现是否正确"（后者归 upstream）。

| 类 | 套 / 例 | 覆盖目标 | 关键用例组 |
|---|---|---|---|
| F1 包管理事务 | 1 / 40 | B01–B06 | 安装卸载往返、升级/降级、依赖冲突、事务中断、repo 签名、`dnf history` 回滚、本地 rpm 一致性、子包与多架构 |
| F2 存储与文件系统 | 2 / 40 | A01 A02 A06 | 挂载往返、fstab 坏项、fs 特性矩阵入口、fsck、只读根、配额、LVM 生命周期、loop/dm/快照、满盘与坏块、多盘 |
| F3 服务与进程资源 | 1 / 36 | C01–C06 D01–D04 | unit 六态、reload 语义、失败重启、依赖顺序、cgroup v2 限额、OOM、ulimit/优先级、信号与子进程 |
| F4 网络 | 2 / 36 | E01–E06 | 配置持久化、路由、DNS、防火墙、bond/vlan/bridge、netns 与端口转发、多机连通与断网恢复 |
| F5 内核与驱动接口 | 1 / 30 | F01–F05 | 内核参数契约、sysfs/procfs 节点、模块装卸、uname/ABI、RAS/EDAC |
| F6 日志与审计 | 1 / 20 | G01–G05 | journald 持久化与轮转、rsyslog 路由、auditd 真产事件、dmesg 等级、崩溃与 pstore |
| F7+F8 认证与时间 | 1 / 32 | H01–H05 I01–I04 | 用户组与 UID、PAM 栈、sudo/sudoers、ssh 两种认证、密码策略；chrony、时区、时钟跳变、hwclock |
| F9 容器与虚拟化 | 1 / 20 | J01–J04 | 镜像导入/拉取、生命周期与退出码、容器网络、存储驱动 |
| F10 安装与升级 | 1 / 20 | K01–K04 | 装机路径、跨版本升级、回滚、断点恢复、大版本跳变 |

## matrix：9 套 / 326 例

同一测试逻辑、不同参数组合。目的是把"一条用例覆盖一个点"扩展成"一条逻辑覆盖一族"。

| 套 | 展开 | 例数 |
|---|---|---|
| fs | 4 个 fs × 12 个操作 | 48 |
| cgroup | 5 个控制器 × 5 个场景 | 25 |
| net-proto | 4 个协议族 × 6 个场景 | 24 |
| firewall | 4 个表/链 × 8 个动作 | 32 |
| pkg-conflict | 6 类依赖冲突 × 4 例 | 24 |
| quota | 3 个 fs × 4 个场景 | 12 |
| signal | 8 个信号 × 4 个行为 | 32 |
| init | 5 类启动路径 × 6 | 30 |
| container-matrix | 4 个存储驱动 × 5 个场景 | 20 |
| 契约缺口补齐 | 按 `contract-matrix.md` 的"缺口"逐条补 | 79 |

## 写作顺序与验收

```
批次 1  lib/（assert、fixture、restore）+ F1(40) + F2(40) + F3(36) = 116 例 / 3 套
批次 2  F4(36) + F5(30) + F6(20)                                  =  86 例 / 3 套
批次 3  F7+F8(32) + F9(20) + F10(20)                              =  72 例 / 3 套
批次 4  matrix 9 套 / 326 例
```

每批验收：

```
check_suite_cases --all 用例数逐项对上、0 error
check_trap_override 0 命中
bash -n 全过（按 blob 去 CR）
平台跑一轮，逐例定性（[S]/[P]/[E]/[T]/[F]/?），红因不明的不得写"通过"
发现产品缺陷 → 提 issue 草稿，等 owner 审核后正式提交
```

## 与其他层的边界

- 与 `packages`：包级只证明"装得上、入口能跑"；行为用例证明"配对没有"。
- 与 `upstream`：syscall 语义、mm、块层深度归上游；我们只保留"发行版契约"。
- 与非功能：性能、长稳、硬件特性不进 `function-test`。
