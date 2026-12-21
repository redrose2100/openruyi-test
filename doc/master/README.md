# `master` 分支 —— 文档主干

`master` 只放文档：`README.md` + `doc/`。**没有测试代码、没有框架、没有配置。**

## 这个分支管什么

- 仓库落地页（根 `README.md`）：四分支一览、每分支文档入口、缺陷政策
- 跨分支通用规则：`doc/common/`（用例架构、分支模型、commit 规范、suite2cases 校验、检视规范、外部依赖跳过、非 root 支持）
- 每个分支自己的说明：`doc/<分支名>/README.md`

## 目录布局

```
README.md                 仓库落地页（四分支入口）
doc/
├── README.md             文档总索引
├── common/               跨分支通用规则（7 篇）
├── master/               本分支说明
├── mugen/                mugen 分支说明
├── os/                   os 分支说明 + smoke 设计
└── openruyi/             openruyi 分支说明
```

## 怎么加文档

1. 只跟某个分支有关的 → 放 `doc/<该分支>/`，并在该分支的 `README.md` 里加一行链接。
2. 跨分支适用（命名、commit、用例架构、治理规则）→ 放 `doc/common/`，并在根 `README.md` 的「通用文档」表里加一行。
3. 分支名只有四个：`master` / `mugen` / `os` / `openruyi`。新分支先改 `doc/common/分支模型.md`，再建对应目录。
4. 文件名用中文描述用途，不用缩写；一篇文档只讲一件事。

## 不写进来的东西

- 分支上的代码细节（脚本清单、函数说明）——那是代码分支的 `README` 或代码注释的职责
- 任务 id、临时取数、一次性的排查记录——放 issue 或测试记录，不进仓库
