# 包级测试规划（function-test/packages）

## 1 定位与边界

```
证明：装得上、入口能跑、卸得干净
不证明：功能正确（那是 behavior）、深度行为（那是 upstream）
```

README 第一行必须写明："本树通过 ≠ 该包功能正确"，防止把包级覆盖率当成功能覆盖率。

## 2 三档划分

| 档 | 数量 | 做法 | 归属 |
|---|---|---|---|
| T1 关键包 | ≈60 | 手写行为用例（每包 3–5 例） | `function-test/behavior/` |
| T2 重要包 | ≈1000 | 生成六项检查（每包 3 例） | `function-test/packages/` |
| T3 其余 | ≈6000 | 不进用例，由全仓检查覆盖 | `packages/repo-checks/` |

T2 清单**从 repodata 派生**（排除 debuginfo/src/-devel/-static/纯文档），不手写；
`gen --diff` 输出本次相对上版的新增/删除/改名，包集合随版本自动跟随。

## 3 目录与命名

```
testcases/function-test/packages/
├── lib/pkgcheck.sh                       八项检查的唯一实现
├── gen/{gen_pkg_cases.py, pkglist-t2.txt, README.md}
└── <包名>/
    ├── test_pkgcheck_install.sh          ① 能装 ② 卸干净 ③ rpm -V 干净
    ├── test_pkgcheck_entries.sh          ④ %files 可执行存在且 -x ⑤ --version=0 ⑥ --help=0
    └── test_pkgcheck_conf.sh             ⑦ 关键配置存在可读 ⑧ 声明的 unit 能 start

suite2cases/function-test/packages/pkg-<包名>.json     一套 3 例，machine num 1
```

`pkg-` 前缀是必须的：平台以 json 文件名作为套件身份，且要求 `suite2cases/` 树内唯一；
不加前缀会与 `behavior/kernel.json`、`matrix/quota.json` 等撞名并**静默覆盖**。

## 4 生成器约定

```
gen_pkg_cases.py                     读 repodata → 生成 wrapper + json + 基线索引
gen_pkg_cases.py --check             与仓库内文件逐字节比对，不一致即 exit 1（进 CI）
gen_pkg_cases.py --diff <旧清单>      报新增/删除/改名
幂等：同一 repo revision 连跑两次，输出逐字节相同
```

生成物**禁止手改**；要改行为就改 `pkgcheck.sh` 或生成器。

## 5 全仓检查（repo-checks，1 套 4 例）

| 用例 | 断什么 | 时长 |
|---|---|---|
| repo_01_repoclosure | 依赖闭合；同一 soname 无多版本并存 | 5–15 min |
| repo_02_file_conflicts | 同一路径被多包提供（如 `/usr/bin/mkpasswd`） | 3–8 min |
| repo_03_install_erase_sample | 随机 200 包：装→卸→旧版→升级，末态 `rpm -V` 干净 | 20–40 min |
| repo_04_abi_symbols | 导出符号与 so 主版本无删除、无静默降级 | 5–10 min |

这 4 例执行段远大于准备段，因此**不受"每套 ≥20 例"约束**。

## 6 成本（实测）

```
每套 total p50 = 60.3 min（准备 50.7 + 执行 1.8）⇒ 88% 成本在建机装镜像
1000 套：并发 50 → 20.1 小时；按实测填充率 31.7 → 31.7 小时
增量（30–80 个变化包）：1–2.5 小时
```

执行策略：**每周跑增量（变化的包），发版前跑全量**，单包定位时点名跑（约 1 小时）。

## 7 已知风险

- 排序尾部的大包（qt6 / torch / linux-firmware / texlive）600 秒内装完存疑 → 生成器按预估体积分档，
  超阈值包单独打标签并在报告里单列。
- `conf` 的 systemd unit 分支需实机验证（生成器只能在 Linux 上跑通这一支）。
- 包被移除后其生成的用例会判红（装不上）；这是信号不是噪声，但需要 `gen --diff` 提前告知。
