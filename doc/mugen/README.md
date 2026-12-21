# `mugen` 分支 —— 继承上游的用例集

从上游 mugen 社区用例集继承而来，保留上游组织方式，只做必要的适配与修复。

## 规模（取数 2026-12-21）

```
suite2cases/*.json   446 个套件定义
testcases/**/*.sh   3571 个用例脚本
```

## 目录布局

四个类别目录带 `-mugen` 后缀，`testcases` 与 `suite2cases` 逐层同构：

```
testcases/
├── function-test-mugen/
├── reliability-test-mugen/
├── security-test-mugen/
└── smoke-test-mugen/
suite2cases/  ← 同名同结构的 *.json
```

## 与上游的关系

- 目录按上游原样保留，改动以「修脚本缺陷」为主，不改组织结构
- 上游同步时先对齐目录树，再逐套件合并；`-mugen` 后缀是为了与 `openruyi` / `os` 的同类目录区分
- 用例命名沿用上游 `oe_test_*.sh`，不改成 `test_*`（改了会与上游分叉）

## 这个分支上的已知约束

- 用例组织方式见 [../common/测试用例架构.md](../common/测试用例架构.md)
- 套件 JSON 的 12 条校验规则见 [../common/suite2cases校验规则说明.md](../common/suite2cases校验规则说明.md)
- 依赖外部资源时的唯一跳过写法见 [../common/外部依赖跳过规范.md](../common/外部依赖跳过规范.md)

## 改动流向

改动只在本分支，不回流入 `openruyi` / `os`；三者的分工见 [../common/分支模型.md](../common/分支模型.md)。
