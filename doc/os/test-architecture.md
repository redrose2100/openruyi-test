# os 分支测试体系：总体架构

本文件是 `os` 分支自动化测试的总纲：分层、目录、规模、执行集、门禁、成本与判据。
配套文件：`test-standards.md`（用例标准），以及八份方案——
冒烟、功能（含包级 / 行为 / 矩阵 / 上游四个子层，四份文件）、安全、性能、可靠性、兼容性。

## 1 定位

- `os` 分支是本项目**唯一的新增测试入口**：从零建，不继承任何上游用例组织方式。
- 目标不是"用例多"，而是**能发现缺陷**：每条用例都必须存在"会变红"的路径。
- `mugen` 分支是历史回归基线，只修不扩；`openruyi` 分支是人工验证转自动化的过渡区。

## 2 分层

| 层 | 名称 | 判据 | 频率 |
|---|---|---|---|
| L0 | 冒烟 | 机器活着、基础命令可用 | 每次构建 |
| L1 | 包级 | 装得上、入口能跑、卸得干净 | 每周增量 / 发版全量 |
| L2 | 子系统行为 | 一条发行版契约是否成立 | 每晚 |
| L3 | 矩阵 / 上游 | 参数矩阵展开；内核与上层软件的深度行为 | 每晚 / 每周 |
| L4 | 非功能 | 性能基线、长稳、硬件特性 | 发版前 |

同一主题出现在两层不算重复，判据是**失败时指向的责任方是否相同**：
`F3 cgroup 限额` 红 = 我们配错了；`LTP cgroup` 红 = 内核实现有问题。

## 3 顶层目录（6 类测试 / 6 个目录）

```
testcases/
├── smoke-test/            L0 冒烟（发布门槛，目录独立以便整体先跑）
├── function-test/         L1 + L2 + L3
├── security-test/         安全
├── perf-test/             性能基线（未实现）
├── reliability-test/      长稳 / 压力 / 故障注入 / RAS（未建）
└── compatibility-test/    应用栈 / ABI / 跨版本 / 平台（未建）
```

`function-test/` 内部按层次分四个二级目录：

```
function-test/
├── behavior/    L2 子系统行为（F1–F10），手写、强断言
├── packages/    L1 包级，每包一套（生成）
├── matrix/      L3 参数矩阵
└── upstream/    L3 上游套件（LTP / blktests / kselftest / xfstests）
```

## 4 完整目录

规模以 `os` 分支头实数为准（统计口径见 §7）：

```
testcases/
├── smoke-test/                                  10 套 /  100 例
│   └── boot/ cmd/ fs/ log/ net/ pkg/ proc/ runtime/ service/ text/
│
├── function-test/                             1028 套 / 3648 例
│   ├── behavior/                                14 套 /  334 例
│   │   └── pkg-mgmt/ storage/ storage-multi/ svc-resource/ network/ network-multi/
│   │       kernel/ log-audit/ auth-time/ container/ install-upgrade/
│   ├── packages/                              1000 套 / 3000 例
│   │   ├── lib/pkgcheck.sh
│   │   ├── gen/{gen_pkg_cases.py, pkglist-t2.txt, README.md}
│   │   └── <包名>/test_pkgcheck_{install,entries,conf}.sh
│   ├── matrix/                                  11 套 /  283 例
│   │   └── fs/ cgroup/ net-proto/ firewall/ pkg-conflict/ quota/ signal/ init/ container-matrix/
│   └── upstream/                                 3 套 /   31 例（试点，规划 18 套 / 1160 例）
│       ├── lib/{run_ltp.sh, run_blktests.sh, parse.py}
│       └── manifest/{ltp-groups.txt, ltp-baseline.tsv, blktests-cats.txt}
│
├── security-test/                               32 套 /  370 例
│   ├── cve/          cve-kernel-2011-2017 / -2018-2021 / -2022-2026
│   ├── hardening/    kernel-hardening / binary-hardening / file-permission / openscap / lynis
│   ├── auth/         auth-remote
│   ├── audit/        audit-integrity
│   ├── boot/ crypto/ endpoint/ network/ runtime/ supply/
│   └── dataprotect/  LUKS / clevis+tang / IMA
│
├── perf-test/                        未实现（规划 13 套，见性能测试方案）
├── reliability-test/                 未建（见可靠性测试方案）
├── compatibility-test/               未建（见兼容性测试方案）
│
└── lib/                                        跨类共用 helper
    └── assert.sh  fixture.sh  restore.sh  matrix_tools.sh  pkgcheck.sh

suite2cases/                    与 testcases/ 一一对应、路径同名
```

## 5 规模

已落地的四类（`os` 分支头实数）：

| 类 | 套 | 例 |
|---|---|---|
| smoke-test | 10 | 100 |
| function-test / behavior | 14 | 334 |
| function-test / packages | 1000 | 3000 |
| function-test / matrix | 11 | 283 |
| function-test / upstream | 3 | 31（试点） |
| security-test | 32 | 370 |
| **合计** | **1070** | **4118** |

未实现的三类只有方案，没有用例：

| 类 | 规划 | 状态 |
|---|---|---|
| perf-test | 13 套 | 讨论稿 |
| reliability-test | 18 套（5 域） | 规划稿 |
| compatibility-test | 15 套（4 域） | 规划稿 |

## 6 执行集

| 集 | 内容 | 规模 | 墙钟（并发 50） |
|---|---|---|---|
| `g-build` | smoke + repo-checks | 12 套 / 108 例 | ~15 分钟 |
| `n-nightly` | + security + behavior + matrix | 40 套 / 854 例 | ~1 小时 |
| `w-weekly` | + 包级增量（变化的包）+ upstream | +30–80 套 | +1–1.5 小时 |
| `r-release` | + 包级全量 1000 套 + 非功能三类 | 1070 套 / 4118 例 | 20 小时（跨两夜） |

## 7 门禁

```
check_suite_cases.py     suite2cases 与 testcases 一致；json 文件名在 suite2cases 树内唯一
check_trap_override.py   禁止用例注册 EXIT trap（会覆盖框架救援路径）
check_false_green.py     恒真空断言
check_pkg_cases.py       gen_pkg_cases.py --check（生成物被手改即红）
check_naming.py          smoke 一词只许出现在 smoke-test/；命名规范
check_test_sets.py       执行集里的套件都存在、无重复、新增套件必须进至少一个集
```

runner 侧（已合并入 mugen-generator dev）：套收尾校验 `声明例数 vs 实际产出`，不等即 error 并写
`incomplete`；被 SIGTERM 中途终止 → exit 143。

## 8 实测成本与硬约束

```
每套准备 p50 ≈ 50 min（建机 + 装镜像 + 内层 QEMU），与用例数无关
包级套 total p50 = 60.3 min，其中准备 50.7、执行 1.8 ⇒ 88% 成本在准备
并发：平台单任务默认 50 套；202 实测峰值 49、平均填充 31.7
单套硬上限：obsp task_timeout = 43200 s = 12 小时（超过即截断，尾部用例不下发）
```

由此三条设计约束：

1. **单套 total < 12 小时，建议 < 6 小时**（留重试余量）；按 2.26 min/例 推算，上限约 130–150 例。
2. **套大小 20–30 例**（执行段 ≥ 准备段；且故障爆炸半径可控）。
3. 降低总成本只能压准备段（预置镜像 / 复用容器），压执行段收益接近零。

## 9 度量

```
① 广度   契约覆盖率（发行版该配对的事，每一条都有 ≥1 条能变红的用例）
② 有效性 抽 10% 做故障注入（关服务、改 sysctl、删 socket 目录），必须变红；不变红即假断言
③ 稳定性 同 commit 连跑 2 次，flaky < 2%
④ 报告   每份终表附 commitId、套件完整率、[E]/[T] 单列
```

## 10 状态（2026-12-25，`os` 分支头）

```
已落地  smoke-test 10/100 ｜ function-test 1028/3648（behavior 14/334、matrix 11/283、
        packages 1000/3000、upstream 3/31 试点）｜ security-test 32/370
未实现  perf-test 13 套 ｜ reliability-test 18 套（待开工）｜ compatibility-test 15 套（待开工）
```
