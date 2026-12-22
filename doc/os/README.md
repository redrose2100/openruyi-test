# `os` 分支 —— 自由新增的自动化用例

从 `mugen` 拉出、清空过 `suite2cases/` 与 `testcases/` 的自有测试集，用例从零写，不受上游组织方式约束。

## 体系文档

- [总体架构与目录](test-architecture.md) —— 分层、6 大类目录、规模、执行集、门禁、实测成本
- [测试标准](test-standards.md) —— 断言、255 边界、命名、12 小时上限、失败归因六分类
- [发行版契约矩阵](contract-matrix.md) —— 69 条契约与覆盖状态（"够不够"的唯一判据）
- [function-test 规划](function-test-plan.md) —— behavior 11 套 / matrix 9 套
- [包级测试规划](package-test-plan.md) —— T1/T2/T3 三档、生成器、命名与成本
- [smoke 设计](smoke-test设计.md)、[安全测试设计](安全测试设计.md)

## 规模（取数 2026-12-22）

```
suite2cases/smoke-test/*.json        10 套 /  100 例（已验证）
suite2cases/security-test/*.json     11 套 /  151 例（W1–W3 已落地，平台跑过）

规划总量（见 test-architecture.md）
  1074 套 / 5201 例，其中包级 1000 套 / 3000 例
```

## 目录布局

```
testcases/
├── smoke-test/
│   ├── smoke-boot/
│   ├── smoke-cmd/
│   ├── smoke-fs/
│   ├── smoke-log/
│   ├── smoke-net/
│   ├── smoke-pkg/
│   ├── smoke-proc/
│   ├── smoke-runtime/
│   ├── smoke-service/
│   └── smoke-text/
└── security-test/            ← 安全用例（W1 实施中）
    ├── kernel-hardening/
    ├── file-permission/
    ├── auth-remote/
    ├── binary-hardening/
    └── …（见安全测试设计）
suite2cases/smoke-test/*.json      ← 与 smoke 逐目录同构
suite2cases/security-test/*.json   ← 与 security-test 逐目录同构
```

每套 10 条用例，共 100 条。

## 用例写法（本分支的约定）

- 文件名 `test_<模块>_<短名>.sh`，**不带 `oe_` 前缀**（与 `mugen` 区分）
- **一条用例只做一个检查点**：失败时看用例名就知道哪个对象出了问题
- 每条用例自带 `pre_test` / `run_test` / `post_test`，不依赖其它用例留下的状态
- 缺依赖就装并断言（`DNF_INSTALL` + `rpm -q`），不许用「探测不到就跳过」掩盖
- 断言必须可失败：落在「已保证成立」分支里的断言不写

## smoke 设计

10 个套件按模块切分、每套 10 例的理由与完整清单见 [smoke-test设计.md](smoke-test设计.md)。

## 安全测试

12 个测试域、分 W1–W4 四波推进；W1 为静态/单机、11 套 / 106 例，一条用例一个检查点。

- 域划分、对标体系（CIS / OpenSCAP+SSG / 等保 2.0）、逐套检查点、判据示例与覆盖状态见 [安全测试设计.md](安全测试设计.md)
- W1 十一个域：`kernel-hardening`、`file-permission`、`account-identity`、`auth-pam`、`auth-remote`、`auth-privilege`、`crypto-tls`、`runtime-sandbox`、`binary-hardening`、`network-firewall`、`supply-chain`
- 安全用例与 smoke 遵循同一套门禁（`check_suite_cases.py`、`check_false_green.py`、`check_commit_msg.py`），且**断言"生效值"而非配置文件文本**
- 前置缺失（缺 `sysctl` 键、缺包、缺 unit）判红、不判跳过：发行版声明了却没提供，本身就是要抓的问题

通用规则仍适用：[../common/测试用例架构.md](../common/测试用例架构.md)、
[../common/测试用例检视规范.md](../common/测试用例检视规范.md)、
[../common/外部依赖跳过规范.md](../common/外部依赖跳过规范.md)。
