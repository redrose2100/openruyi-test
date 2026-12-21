# `openruyi` 分支 —— 测试人员按需求新增的用例

按 openRuyi 的测试需求（上游 testcases 清单）逐条实现的用例集，与 `mugen` 的上游用例不重叠。

## 规模（取数 2026-12-21）

```
suite2cases/*.json   13 个套件
testcases/**/*.sh    53 条用例
```

## 目录布局

```
testcases/
├── function-test/
│   ├── cloud-native/cloud-native/
│   ├── debug/debug/
│   ├── kernel/kernel/
│   ├── network/network/、network/network-multi/     ← 后者要 2 台机
│   ├── package-mgmt/package-mgmt/
│   ├── pkgs/pkgs/
│   ├── security-auth/security-auth/
│   ├── storage-fs/storage-fs/、storage-fs/storage-fs-multi/   ← 后者要 2 台机
│   ├── system/system/
│   └── toolchain/toolchain/
└── smoke-test/smoke/
suite2cases/  ← 同名同结构的 *.json
```

## 用例写法（本分支的约定）

- 文件名 `test_<模块>_<短名>.sh`，不带 `oe_` 前缀（与 `mugen` 区分）
- 一条用例一个检查点；同一对象的多条断言要么合并进一条，要么拆成多条用例
- 需要 2 台机的套件在 json 里写 `"machine num": 2`，**单开一个套件**，不把 1 机用例和 2 机用例混在一起排队
- 依赖外部镜像/仓库时按 [../common/外部依赖跳过规范.md](../common/外部依赖跳过规范.md) 处理，不许在脚本里写死外部站点

## 两个多机套件

| 套件 | 机器 | 额外网卡 | 说明 |
| --- | --- | --- | --- |
| `function-test/network/network-multi` | 2 | 1 | node2 用于链路/隔离类验证 |
| `function-test/storage/storage-fs-multi` | 2 | 1 | node2 用于跨机挂载/升级重启 |

平台按 json 的 `machine num` / `addNetworkInterface` 分配资源；脚本里不要假设一定能拿到第二台。

通用规则仍适用：[../common/测试用例架构.md](../common/测试用例架构.md)、
[../common/suite2cases校验规则说明.md](../common/suite2cases校验规则说明.md)。
