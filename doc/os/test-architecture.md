# os 分支测试体系：总体架构

本文件是 `os` 分支自动化测试的总纲：分层、目录、规模、执行集、门禁、成本与判据。
配套文件：`test-standards.md`（用例标准）、`contract-matrix.md`（契约覆盖表），
以及六份测试方案：`冒烟测试方案.md`、`安全测试方案.md`、`功能测试方案.md`、`包级测试方案.md`、`上游套件方案.md`、`性能测试方案.md`。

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

## 3 顶层目录（按测试类型，6 类）

```
testcases/
├── smoke-test/            L0
├── function-test/         L1 + L2 + L3
├── security-test/         安全
├── performance-test/      性能基线
├── reliability-test/      长稳 / 压力 / 故障注入 / RAS
└── hardware-test/         硬件特性与平台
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

```
testcases/
├── smoke-test/                                 10 套 /  100 例
│   └── boot/ cmd/ fs/ log/ net/ pkg/ proc/ runtime/ service/ text/
│
├── function-test/
│   ├── behavior/                               11 套 /  274 例
│   │   ├── pkg-mgmt/ (40)      storage/ (28)    storage-multi/ (12, 2 台)
│   │   ├── svc-resource/ (36)  network/ (24)    network-multi/ (12, 2 台)
│   │   ├── kernel/ (30)        log-audit/ (20)  auth-time/ (32)
│   │   └── container/ (20)     install-upgrade/ (20)
│   ├── packages/                             1000 套 / 3000 例
│   │   ├── lib/pkgcheck.sh
│   │   ├── gen/{gen_pkg_cases.py, pkglist-t2.txt, README.md}
│   │   └── <包名>/test_pkgcheck_{install,entries,conf}.sh
│   ├── matrix/                                  9 套 /  326 例
│   │   └── fs/ cgroup/ net-proto/ firewall/ pkg-conflict/ quota/ signal/ init/ container/
│   └── upstream/                               18 套 / 1160 例
│       ├── lib/{run_ltp.sh, run_blktests.sh, run_xfstests.sh, parse.py}
│       ├── manifest/{ltp-groups.txt, ltp-baseline.tsv, blktests-cats.txt}
│       ├── ltp-syscall/ (8 套)  blktests/ (2 套)
│       └── kselftest/ (4 套)    xfstests/ (4 套)   ← 待发行版打包
│
├── security-test/                              11 套 /  151 例
│   ├── cve/          cve-kernel-2011-2017(49) / -2018-2021(34) / -2022-2026(14)
│   ├── hardening/    kernel-hardening(14) binary-hardening(8) file-permission(12)
│   │                 openscap(1) lynis(1)
│   ├── auth/         auth-remote(14)
│   ├── audit/        audit-integrity(1)
│   └── dataprotect/  LUKS / clevis+tang / IMA (3)
│
├── performance-test/                            5 套 /   60 例
│   └── cpu/ mem/ io/ net/ boot-time/            （baseline/ 放基线）
│
├── reliability-test/                            6 套 /   80 例
│   └── soak/ stress/ fault-inject/ ras/ oom/ fs-degrade/
│
├── hardware-test/                               4 套 /   50 例
│   └── cpu-features/ numa/ pci/ firmware/
│
└── lib/                                        跨类共用 helper
    └── assert.sh  fixture.sh  restore.sh

suite2cases/                    与 testcases/ 一一对应、路径同名
test-sets/                      执行集：g-build / n-nightly / w-weekly / r-release
```

## 5 规模

| 类 | 套 | 例 |
|---|---|---|
| smoke-test | 10 | 100 |
| security-test | 11 | 151 |
| function-test / behavior | 11 | 274 |
| function-test / packages | 1000 | 3000 |
| function-test / matrix | 9 | 326 |
| function-test / upstream | 18 | 1160 |
| performance-test | 5 | 60 |
| reliability-test | 6 | 80 |
| hardware-test | 4 | 50 |
| **合计** | **1074** | **5201** |

## 6 执行集

| 集 | 内容 | 规模 | 墙钟（并发 50） |
|---|---|---|---|
| `g-build` | smoke + repo-checks | 12 套 / 108 例 | ~15 分钟 |
| `n-nightly` | + security + behavior + matrix | 40 套 / 854 例 | ~1 小时 |
| `w-weekly` | + 包级增量（变化的包）+ upstream | +30–80 套 | +1–1.5 小时 |
| `r-release` | + 包级全量 1000 套 + 非功能三类 | 1074 套 / 5201 例 | 20 小时（跨两夜） |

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
① 广度   契约矩阵覆盖率（每条契约 ≥1 条能变红的用例）
② 有效性 抽 10% 做故障注入（关服务、改 sysctl、删 socket 目录），必须变红；不变红即假断言
③ 稳定性 同 commit 连跑 2 次，flaky < 2%
④ 报告   每份终表附 commitId、套件完整率、[E]/[T] 单列
```

## 10 状态（2026-12-22）

```
已完成  smoke-test 10/100 ｜ security-test 11/151
进行中  function-test/packages 生成器与 200 包试点
待建    function-test/behavior 274、matrix 326、upstream 1160、三类非功能 190
```
