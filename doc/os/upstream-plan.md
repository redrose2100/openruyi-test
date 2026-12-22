# 上游套件接入规划（function-test/upstream）

## 1 可用性现状

```
已在仓库（可直接 DNF_INSTALL）
  ltp        ltp-20260529-7.18.or.riscv64
  blktests   blktests-0+git20260122.7c3ad92-4.22.or.riscv64
  fio / iperf / netperf / stress-ng / sysbench / unixbench / phoronix-test-suite

未打包（需请求发行版补齐）
  xfstests     SPECS 无；块层与 fs 深度暂由 blktests + fio + storage 手写用例覆盖
  kselftest    linux.spec 无 kselftest 子包；需由内核构建流水线产出并随内核版本联动
```

原则：**测试运行时只依赖本项目仓库内的包**，不 vendoring 源码、不在测试时下载。

## 2 目录

```
testcases/function-test/upstream/
├── lib/
│   ├── run_ltp.sh          run_ltp_group <runtest> <pattern>
│   ├── run_blktests.sh     run_blktests_cat <category>
│   ├── run_xfstests.sh     （待打包）
│   └── parse.py            上游输出 → UPSTREAM_RESULT 一行
├── manifest/
│   ├── ltp-groups.txt      子集清单：组名 + 预估时长 + 启用开关
│   ├── ltp-baseline.tsv    已知失败基线（按内核版本）
│   └── blktests-cats.txt
├── ltp-syscall/  (8 套)    blktests/ (2 套)
├── kselftest/    (4 套)    xfstests/ (4 套)   ← 待打包
suite2cases/function-test/upstream/<group>.json
```

一条用例 = 一个上游测试组（如 `runtest=syscalls, pattern=mmap*`），
不逐条映射 subtest：LTP 数千个 subtest 逐条成例会变成上千行报告，且多数单条无独立意义。

## 3 结果必须在日志末尾打印（硬要求）

原因：上游输出量大（单套可达数百 MB），分析时不可能逐行翻；且平台日志按套整批上传，
**结构化摘要必须落在用例自己输出的最后**，任何人 `tail` 就能看到结论。

### 3.1 单行机读格式（必须）

```
UPSTREAM_RESULT tool=ltp group=syscalls.mmap total=42 pass=40 fail=2 skip=0 brok=0 new_fail=0 verdict=PASS duration=185s
```

字段固定、顺序固定、空格分隔、值内不允许空格。`verdict ∈ {PASS, FAIL, SKIP, UNKNOWN}`。

### 3.2 人读块（必须，紧接在单行之后）

```
===== UPSTREAM RESULT =====
tool      ltp
group     syscalls.mmap
runtest   syscalls   pattern mmap*
total 42   pass 40   fail 2   skip 0   brok 0
baseline  manifest/ltp-baseline.tsv (kernel 7.3.6-1.0_575.1.or)
known-fail mmap16 mmap12
new-fail  none
verdict   PASS
====================
```

### 3.3 实现约束

```
1 摘要在 run_test 末尾打印一次；post_test 再打印一次（幂等，只在摘要文件存在时打）
   —— 中途被 SIGTERM 时 post_test 仍会跑（框架救援路径），摘要不会丢
2 摘要内容先写到临时文件，再由打印函数原样输出；不要在两个地方各算一次
3 解析不到上游汇总行 → verdict=UNKNOWN + parse_error=<原始行>，**不得判 PASS**
4 被 255 跳过时也必须打印：verdict=SKIP + skip_reason=<值>
5 上游全量输出 gzip 留存，摘要不得被压进 gzip；日志里保留头 200 行 + 尾 200 行
6 摘要是用例输出的最后一段，其后不得再打印其它内容
```

## 4 判红规则：基线比对，不是"全绿"

上游在 riscv 上必然有长期失败项。按"FAIL>0 即红"会导致每轮全红，很快没人看。

```
首次运行      记录基线：group + 内核版本 + 已知失败项清单
之后每轮      判红条件 = 出现基线外的新失败，或 brok>0
              基线内失败不计红，单列"已知失败 n 条"
基线失效      内核大版本或 ltp 大版本变化 ⇒ 重采基线，报告注明
```

## 5 规模与执行集

```
ltp-syscall 8 套 × 70 例 = 560 ｜ blktests 2 套 × 50 = 100
kselftest 4 × 75 = 300 ｜ xfstests 4 × 50 = 200（均待打包）
合计 18 套 / 1160 例，进 w-weekly（上游单条较慢，不进 nightly）
```

## 6 与其它层的关系

- syscall/mm/块层等**内核行为**归上游；发行版配置与集成归 `behavior/`。
- 两条用例失败时指向的责任方不同，不算重复；重复判据与处置见 `upstream-overlap.md`（待补）。

## 7 待办

```
① 真机验证：ltp 包在镜像上能否跑、runltp 是否支持 -s 精确到单条、单条耗时（决定是否值得逐条成例）
② blktests 在 riscv 上是否需要额外块设备（fixture 里造 loop）
③ xfstests / kselftest 的打包请求（issue 草稿 → owner 审核后提交）
```
