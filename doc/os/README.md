# `os` 分支 —— 自由新增的自动化用例

从 `mugen` 拉出、清空过 `suite2cases/` 与 `testcases/` 的自有测试集，用例从零写，不受上游组织方式约束。

## 规模（取数 2026-12-21）

```
suite2cases/*.json   10 个套件
testcases/**/*.sh   100 条用例
```

## 目录布局

```
testcases/
└── smoke-test/
    ├── smoke-boot/
    ├── smoke-cmd/
    ├── smoke-fs/
    ├── smoke-log/
    ├── smoke-net/
    ├── smoke-pkg/
    ├── smoke-proc/
    ├── smoke-runtime/
    ├── smoke-service/
    └── smoke-text/
suite2cases/smoke-test/*.json   ← 与上面逐目录同构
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

通用规则仍适用：[../common/测试用例架构.md](../common/测试用例架构.md)、
[../common/测试用例检视规范.md](../common/测试用例检视规范.md)、
[../common/外部依赖跳过规范.md](../common/外部依赖跳过规范.md)。
