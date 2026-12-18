# openruyi-test

openRuyi 发行版的黑盒测试仓库：测试团队用可重复执行的脚本，从外部验证 openRuyi 的系统能力，把发现的缺陷沉淀成 issue，把每条缺陷固化成一条会长期失败的用例。

- 本仓库**不做白盒验证**，不读发行版源码，不依赖构建中间产物；一切结论来自被测机器上可观察的行为。
- 本仓库**不改 openRuyi 的构建配置与宏**。打包错误、宏定义缺失、版本号不一致一律提 issue 到发行版仓库，由发行版维护者修改；测试仓库只负责稳定复现。
- 缺陷统一提到 <https://github.com/woqidaideshi/openRuyi-test/issues>，这是本项目的唯一缺陷入口。

## 本分支（`main`）只放文档

`main` 是**文档主干**，只包含 `README.md` 与 `doc/`，没有任何测试代码、框架、配置。

| 分支 | 内容 | 谁维护 |
| --- | --- | --- |
| `main` | 仓库落地页 + 治理/设计文档 | 全体，评审走文档 PR |
| `mugen` | 继承上游 mugen 框架的用例集，`testcases/*-mugen/` | 框架同步者 |
| `openruyi` | 测试人员按 openRuyi 需求新增的用例 | 测试人员 |
| `os` | 自由新增的自动化用例（已清空过 `suite2cases/` 与 `testcases/`） | 自动化作者 |

**代码不在 `main`。** 要跑用例、要改用例，请切到 `openruyi` 或 `os` 分支；三个代码分支的分工、改动流向与 `main` 的定位见 [doc/分支模型.md](doc/分支模型.md)。

## 文档索引

设计类文档（本分支新写）：

| 文档 | 内容 |
| --- | --- |
| [doc/测试用例架构.md](doc/测试用例架构.md) | 目录树、9 个顶层类别与平台 `suiteTestType` 的对应、2 层/3 层深度规则、`testcases` 与 `suite2cases` 同构、套件与用例的区别、命名规则、json 字段含义 |
| [doc/smoke-test设计.md](doc/smoke-test设计.md) | smoke 的设计原则、10 个套件按模块划分、每套 10 例共 100 例的理由与清单 |
| [doc/分支模型.md](doc/分支模型.md) | `mugen` / `os` / `openruyi` 三分支分工、改动流向、"`main` 只放文档"的理由 |

治理类文档（从代码分支迁入，正文未改，原文件名保留）：

| 文档 | 内容 | 迁入来源 |
| --- | --- | --- |
| [doc/commit规范说明.md](doc/commit规范说明.md) | Conventional Commits 规范与流水线校验方式 | `master` |
| [doc/suite2cases校验规则说明.md](doc/suite2cases校验规则说明.md) | `suite2cases/` JSON 的 12 条校验规则、字段继承语义、运行时风险检查 | `master` |
| [doc/测试用例检视规范.md](doc/测试用例检视规范.md) | 用例命名、拆分/合并、注释与临时文件要求、PR 检视口径 | `master` |
| [doc/非root用户支持说明.md](doc/非root用户支持说明.md) | 普通用户登录 + `sudo` 提权的配置、部署路径变化、常见问题 | `master` |
| [doc/外部依赖跳过规范.md](doc/外部依赖跳过规范.md) | 依赖外部资源时 `exit 255` 跳过的唯一写法与自证要求 | `os`（`master` 无此文件，`os`/`mugen`/`openruyi` 三分支均有） |

> 迁入的治理文档里引用的脚本与目录（`.github/scripts/check_suite_cases.py`、`libs/locallibs/check_environment.py`、`mugen.sh`、`check_casename.py` 等）都在**代码分支**上，`main` 不承载这些文件；阅读这些路径时请对照 `os` / `openruyi` / `mugen` 分支。

## 如何跑一轮测试

本仓库不提供执行入口，也没有 CI 触发脚本。一轮测试在**百草测试平台**上发起：在平台选择被测镜像与套件，平台负责申请机器、下发代码、串行/并发调度套件、收集结果。

- 仓库侧只需要保证：`suite2cases/*.json` 能被平台解析、`testcases/` 与 `suite2cases/` 逐目录同构、用例能被 `mugen` 框架直接执行。
- 机器数量、网卡张数、磁盘列表等资源需求全部写在套件 JSON 里（字段语义见 [doc/测试用例架构.md](doc/测试用例架构.md)），平台按此分配，不要在脚本里假设环境。
- 平台内部实现不在本文档范围内。

## 缺陷处理政策

1. **只提 issue，不改发行版**：任何由 openRuyi 发行版本身导致的问题（打包缺文件、依赖错误、宏缺失、服务默认状态不符）提到 <https://github.com/woqidaideshi/openRuyi-test/issues>。
2. **用例保持红**：复现该缺陷的用例**不合入跳过、不断言放宽、不改期望值**来让流水线变绿。红灯就是回归驱动，缺陷修复后用例自然转绿。
3. **例外只有一个**：外部资源在本环境不具备且无法本地构造时，按 [doc/外部依赖跳过规范.md](doc/外部依赖跳过规范.md) 写 `LOG_WARN "skip: ..."` + `exit 255`，报告里记 skipped。跳过不等于放宽断言。
4. **不改构建配置**：修改 openRuyi 的 spec、宏、构建脚本属于发行版维护者职责，测试仓库不越界。

## 数据来源

本文与 `doc/` 下所有"实测"结论，取数时刻 **2026-12-18**，命令为：

```bash
git ls-remote origin 'refs/heads/*'
git ls-tree -r --name-only origin/os
git ls-tree -r --name-only origin/openruyi
git ls-tree -r --name-only origin/mugen
```

分支 sha 快照见 [doc/分支模型.md](doc/分支模型.md) 第 4 节。仓库内容变化后请重新取数，不要沿用旧快照当现状。
