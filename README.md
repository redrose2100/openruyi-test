# openruyi-test

openRuyi 发行版的黑盒测试仓库：测试团队用可重复执行的脚本，从外部验证 openRuyi 的系统能力，把发现的缺陷沉淀成 issue，把每条缺陷固化成一条会长期失败的用例。

- 本仓库**不做白盒验证**，不读发行版源码，不依赖构建中间产物；一切结论来自被测机器上可观察的行为。
- 本仓库**不改 openRuyi 的构建配置与宏**。打包错误、宏定义缺失、版本号不一致一律提 issue，由发行版维护者修改；测试仓库只负责稳定复现。
- 缺陷统一提到 <https://github.com/woqidaideshi/openRuyi-test/issues>，这是本项目的唯一缺陷入口。

## 四个分支

`master` 只放文档；三个代码分支各管一类用例。

| 分支 | 是什么 | 规模 | 文档 |
| --- | --- | --- | --- |
| **`master`** | 文档主干，只有 `README.md` + `doc/` | — | **[→ master 文档](doc/master/README.md)** |
| **`mugen`** | 继承上游 mugen 社区的用例集，目录带 `-mugen` 后缀 | 446 套 / 3571 例 | **[→ mugen 文档](doc/mugen/README.md)** |
| **`os`** | 保障企业级操作系统质量自动化测试 | 六类测试 / 1070 套 / 4118 例<br>（含包级 1000 套 / 3000 例） | **[→ os 测试方案总览](doc/os/README.md)** |
| **`openruyi`** | 按上游 testcases 清单逐条实现的用例 | 13 套 / 53 例 | **[→ openruyi 文档](doc/openruyi/README.md)** |

规模取数时刻 **2026-12-21**（`os` 行取数 **2026-12-25**，`git ls-tree -r --name-only origin/<分支>` 计数）。仓库内容变化后请重新取数，不要沿用旧快照当现状。

## 按分支找文档

### `master` —— 文档主干

只放文档，没有任何测试代码、框架或配置。怎么组织文档、怎么新增一篇，见 **[doc/master/README.md](doc/master/README.md)**。

### `mugen` —— 继承上游的用例集

四个类别目录 `function-test-mugen` / `reliability-test-mugen` / `security-test-mugen` / `smoke-test-mugen`，`testcases` 与 `suite2cases` 逐层同构；用例沿用上游 `oe_test_*.sh` 命名。分工、与上游的同步方式见 **[doc/mugen/README.md](doc/mugen/README.md)**。

### `os` —— 保障企业级操作系统质量自动化测试

从零写、`test_<模块>_<短名>.sh` 命名，不受上游组织方式约束。**一份测试类型一份方案**，每份方案固定三节：覆盖内容、脚本分布、逐例说明。总览见 **[doc/os/README.md](doc/os/README.md)**。

| # | 测试类型 | 回答什么问题 | 规模 | 状态 | 方案 |
| --- | --- | --- | --- | --- | --- |
| 1 | 冒烟测试 | 装完能不能用，基本盘有没有塌 | 10 套 / 100 例 | 已落地 | [冒烟测试方案](doc/os/冒烟测试方案.md) |
| 2 | 功能测试 | 发行版承诺的事，配对没有 | 1028 套 / 3648 例 | 已落地 | [功能测试方案](doc/os/功能测试方案.md) |
| 3 | 安全测试 | 默认配置够不够企业基线 | 32 套 / 370 例 | 已落地 | [安全测试方案](doc/os/安全测试方案.md) |
| 4 | 兼容性测试 | 别家能跑的东西，在这里还跑不跑得动 | 未建 | 规划 | [兼容性测试方案](doc/os/兼容性测试方案.md) |
| 5 | 性能测试 | 我们有没有把自己弄慢 | 13 套（设计） | 未实现 | [性能测试方案](doc/os/性能测试方案.md) |
| 6 | 可靠性测试 | 长时间跑、被打断，还站得住吗 | 未建 | 规划 | [可靠性测试方案](doc/os/可靠性测试方案.md) |

功能测试分四个子层：包级（`function-test/packages/`，1000 套 / 3000 例）、行为（`behavior/`，14 套 / 334 例）、矩阵（`matrix/`，11 套 / 283 例）、上游套件（`upstream/`，LTP/blktests/kselftest，3 套 / 31 例）。冒烟是功能测试链的 L0，因它是发布门槛、目录与调度独立，单列第 1 行。

横切文档：[总体架构与目录](doc/os/test-architecture.md)、[测试标准](doc/os/test-standards.md)。

### `openruyi` —— 测试人员新增用例

13 个套件 / 53 条用例，其中 `network-multi` 与 `storage-fs-multi` 要 2 台机。布局、命名、多机套件约定见 **[doc/openruyi/README.md](doc/openruyi/README.md)**。

## 通用文档（跨分支）

无论改哪个分支，这些都适用。完整清单见 **[doc/README.md](doc/README.md)**。

| 文档 | 什么时候看 |
| --- | --- |
| [测试用例架构](doc/common/测试用例架构.md) | 新增套件/用例，要确认目录深度、类别与平台 `suiteTestType` 的对应、json 字段含义 |
| [分支模型](doc/common/分支模型.md) | 判断一处改动该提到哪个分支、`master` 为什么只放文档 |
| [commit 规范说明](doc/common/commit规范说明.md) | 提交前核对标题格式（流水线会拦） |
| [suite2cases 校验规则说明](doc/common/suite2cases校验规则说明.md) | 改套件 json，要对齐 12 条校验规则与字段继承语义 |
| [测试用例检视规范](doc/common/测试用例检视规范.md) | 写/审用例：命名、拆分合并、注释、临时文件 |
| [外部依赖跳过规范](doc/common/外部依赖跳过规范.md) | 用例依赖外部资源时，唯一允许的 `exit 255` 跳过写法 |
| [非 root 用户支持说明](doc/common/非root用户支持说明.md) | 用例要以普通用户 + `sudo` 运行时的配置与坑 |

> 上述文档引用的脚本（`.github/scripts/check_suite_cases.py`、`check_commit_msg.py`、`mugen.sh` 等）都在**代码分支**上，`master` 不承载这些文件；读到时请切到对应分支。

## 如何跑一轮测试

本仓库不提供执行入口，也没有 CI 触发脚本。一轮测试在**百草测试平台**上发起：选择被测镜像与套件，平台负责申请机器、下发代码、调度套件、收集结果。

- 仓库侧只需保证：`suite2cases/*.json` 能被平台解析、`testcases/` 与 `suite2cases/` 逐目录同构、用例能被 `mugen` 框架直接执行。
- 机器数、网卡张数、磁盘列表等资源需求全部写在套件 JSON 里（见 [测试用例架构](doc/common/测试用例架构.md)），平台按此分配，不要在脚本里假设环境。
- 平台内部实现不在本文档范围内。

## 缺陷处理政策

1. **只提 issue，不改发行版**：由 openRuyi 本身导致的问题（打包缺文件、依赖错误、宏缺失、服务默认状态不符）提到 <https://github.com/woqidaideshi/openRuyi-test/issues>。
2. **用例保持红**：复现该缺陷的用例**不合入跳过、不断言放宽、不改期望值**来让流水线变绿。红灯就是回归驱动，缺陷修复后用例自然转绿。
3. **例外只有一个**：外部资源在本环境不具备且无法本地构造时，按 [外部依赖跳过规范](doc/common/外部依赖跳过规范.md) 写 `LOG_WARN "skip: ..."` + `exit 255`，报告里记 skipped。跳过不等于放宽断言。
4. **不改构建配置**：修改 openRuyi 的 spec、宏、构建脚本属于发行版维护者职责，测试仓库不越界。
