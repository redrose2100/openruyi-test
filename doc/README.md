# 文档索引

四分支各有一份说明；跨分支的规则集中在 `common/`。

## 按分支

| 分支 | 说明文档 | 内容 |
| --- | --- | --- |
| `master` | [master/README.md](master/README.md) | 文档主干怎么组织、怎么加文档 |
| `mugen` | [mugen/README.md](mugen/README.md) | 继承上游的用例集、446 套 / 3571 例、`-mugen` 后缀 |
| `os` | [os/README.md](os/README.md) | 保障企业级操作系统质量：六类测试、1070 套 / 4118 例、`test_*` 命名 |
| `openruyi` | [openruyi/README.md](openruyi/README.md) | 测试人员新增用例、13 套 / 53 例、两个 2 机套件 |

`os` 分支的六类测试各有方案文档，从 [os/README.md](os/README.md) 进入。

## 通用（跨分支）

| 文档 | 内容 |
| --- | --- |
| [common/测试用例架构.md](common/测试用例架构.md) | 目录树、类别与平台 `suiteTestType` 的对应、2 层/3 层深度规则、套件与用例的区别、命名、json 字段含义 |
| [common/分支模型.md](common/分支模型.md) | 四个分支的分工、改动流向、为什么 `master` 只放文档 |
| [common/commit规范说明.md](common/commit规范说明.md) | Conventional Commits 规范与流水线校验方式 |
| [common/suite2cases校验规则说明.md](common/suite2cases校验规则说明.md) | `suite2cases/` JSON 的校验规则、字段继承语义、运行时风险检查 |
| [common/测试用例检视规范.md](common/测试用例检视规范.md) | 用例命名、拆分/合并、注释与临时文件要求、PR 检视口径 |
| [common/外部依赖跳过规范.md](common/外部依赖跳过规范.md) | 依赖外部资源时 `exit 255` 跳过的唯一写法与自证要求 |
| [common/非root用户支持说明.md](common/非root用户支持说明.md) | 普通用户登录 + `sudo` 提权、部署路径变化、常见问题 |

## `os` 测试方案（按测试类型）

| 文档 | 内容 |
| --- | --- |
| [os/冒烟测试方案.md](os/冒烟测试方案.md) | 10 套 / 100 例：覆盖内容、脚本分布、逐例检查点 |
| [os/安全测试方案.md](os/安全测试方案.md) | 10 目录 / 32 套 / 370 例：企业级六类落点、对标体系、逐例检查点、缺口台账 |
| [os/功能测试方案.md](os/功能测试方案.md) | behavior 14 套 / matrix 11 套 / 617 例：契约覆盖、逐套说明 |
| [os/包级测试方案.md](os/包级测试方案.md) | 1000 套 / 3000 例：T1/T2/T3 三档、生成器、八项检查、unit 三态 |
| [os/上游套件方案.md](os/上游套件方案.md) | LTP/blktests/kselftest 3 套 / 31 例：`UPSTREAM_RESULT` 格式、基线比对 |
| [os/性能测试方案.md](os/性能测试方案.md) | 13 套设计（未实现）：判据模型、环境分层、架构、逐工具结果形态、分期 |
| [os/test-architecture.md](os/test-architecture.md) | 横切：分层、目录与平台 `suiteTestType` 对应、执行集、门禁、实测成本 |
| [os/test-standards.md](os/test-standards.md) | 横切：断言、`255` 边界、命名、失败归因六分类、报告口径 |
| [os/contract-matrix.md](os/contract-matrix.md) | 横切：69 条发行版契约与覆盖状态 |
