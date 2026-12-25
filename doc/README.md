# 文档索引

四分支各有一份说明；跨分支的规则集中在 `common/`。

## 按分支

| 分支 | 说明文档 | 内容 |
| --- | --- | --- |
| `master` | [master/README.md](master/README.md) | 文档主干怎么组织、怎么加文档 |
| `mugen` | [mugen/README.md](mugen/README.md) | 继承上游的用例集、446 套 / 3571 例、`-mugen` 后缀 |
| `os` | [os/README.md](os/README.md) | 自有自动化用例、10 套 / 100 例 smoke + 11 套 / 106 例安全（实现中）、`test_*` 命名 |
| `openruyi` | [openruyi/README.md](openruyi/README.md) | 测试人员新增用例、13 套 / 53 例、两个 2 机套件 |

`os` 分支另有一篇设计文档：[os/smoke-test设计.md](os/smoke-test设计.md)。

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

## 专题规划

| 文档 | 内容 |
| --- | --- |
| [perf/perf-test-plan.md](perf/perf-test-plan.md) | 性能测试方案（讨论稿）：判据模型、环境分层、架构、逐工具结果形态、13 套设计、分期 |
