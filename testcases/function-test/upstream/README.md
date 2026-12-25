# upstream —— 上游套件接入（LTP / blktests / kselftest）

一条用例 = 一个上游测试组。用例只做三件事：准备上游入口、跑它、按基线判红。
测试时**不下载、不编译**：LTP/blktests 装仓库里的包，kselftest 跑随本仓入库的
构建产物（`kselftest/`，来源是仓库自己的 `linux` src.rpm）。

## 1 包可用性（2026-12-24 实测）

openRuyi riscv64 仓库里两个包都在，且 `creek`（滚动）与 `departure/27-rc0`（发布）
版本一致：

```
仓库  https://boat.openruyi.cn/creek/rva23/repodata/
      primary.xml.gz sha256 c661683a75395fa8c857c9b0642a1211a2cb26fad9fe6297e7ba36e478c5495a
      https://boat.openruyi.cn/departure/27-rc0/rva23/repodata/
      primary.xml.gz sha256 e7a98eb66f7b4b69fbed292af19b1d1bd1a1121d74c2eec3935045bcc1a68709

ltp       riscv64  20260529-7.18.or
blktests  riscv64  0+git20260122.7c3ad92-4.22.or
```

`filelists` 确认 `/opt/ltp/runtest/*`、`/opt/ltp/kirk`、`/usr/lib/blktests/check`、
`/usr/lib/blktests/tests/*` 都在包内。

`xfstests`、`kselftest`、`linux-source`、`kernel-source` 仍然未打包（38,020 个包里
0 命中），`linux-devel` 也只有内核头文件，不含 `tools/testing/selftests`。因此
kselftest 改为**从仓库的 linux 源码包离线构建**并把产物入库：见 `kselftest/README.md`。
xfstests 的源码不在仓内，未接入（依赖集可满足，见交付报告）。

### runltp 已被上游删除

`ltp-20260529` 的 `/opt/ltp/runltp` 只剩一段提示并 `exit 1`：

```
runltp was removed from LTP use kirk instead
https://github.com/linux-test-project/kirk
```

因此"等价入口"是包内自带的 `/opt/ltp/kirk -f <runtest组>`，它读同一个
`/opt/ltp/runtest/<组>` 文件，并可用 `-o` 写 JSON 报告。仍按 `runltp -f <组>`
写脚本会在第一步就红，这是本目录改用 kirk 的唯一原因。

## 2 套件

| 套名 | 例数 | 上游入口 | 说明 |
| --- | --- | --- | --- |
| `upstream-ltp-syscall` | 23 | `kirk -f <组>` | fs / mm / sched / ipc / timer（timer、clock 在 `syscalls` 组内）/ 安全与容器行为 |
| `upstream-blktests` | 7 | `check <组>` | 只用 loop、null_blk、scsi_debug、dm、md 等软件构造的组 |

blktests 上游共 15 个组，只有 7 个不需要特定硬件（见 §6），因此该套 7 例低于
"单套 20~30 例"的预算下限；LTP 套 23 例在该区间内。没有为了凑数把测试拆成
非上游分组。

## 3 判据：基线比对，不是全绿

`manifest/baseline.tsv` 是唯一豁免清单，五列
`tool / group / test / kernel_regex / reason`，空原因为硬错误：

- 命中清单的失败 = 已知失败，不算红，报告 `known-fail` 与原因；
- 清单外的失败 = 新失败，判红，并打印 `BASELINE_CANDIDATE` 行；
- `TBROK` 一律判红（清单也不能豁免）；
- 报告缺失、为空、字段坏了、或用例数少于上游组内测试数 = `UNKNOWN`，同样判红；
- 整组一条都没执行、全是被上游自己 TCONF/not run 掉的 = `UNKNOWN`，同样判红：
  "全跳过"不是健康证据，典型成因是内核缺 `null_blk`/configfs/cgroup v2 io；
- 初始清单为空：目标内核上还没有实测失败，不允许凭空写豁免。首轮全红是预期，
  按 `BASELINE_CANDIDATE` 补行并写实测原因后再 review。

## 4 每例必须输出的行

每个用例结尾（`run_test` 末尾一次，`post_test` 末尾再打一次，幂等）都有：

```
UPSTREAM_RESULT passed=<n> failed=<n> skipped=<n> tool=<tool> group=<group> total=... broken=... new_fail=... verdict=<PASS|FAIL|SKIP|UNKNOWN> duration=<s>s
```

计数口径是两个工具各自的原生计数：LTP 取 kirk JSON 的 `stats`（子测试级
pass/fail/skip/broken），blktests 取 `results/` 下每个测试的 `status`
（pass / fail / not run）；blktests 的设备测试按每块 loop 设备各记一次执行。
缺这一行、或只有 `verdict=UNKNOWN`，都按"未跑/红"处理。

日志里只贴：上游控制台前 3 行、失败测试的名字与状态、该测试前 3 行输出、
最多 5 条 `TFAIL/TBROK` 原文。整段上游输出只留在临时目录，随后删除。

## 5 依赖、跳过与清理

- 包/工具缺失判红：`DNF_INSTALL` 的 dnf 原文留在日志，随后 `rpm -q` 与
  `dnf repoquery` / `dnf provides` 再核对一次，缺了直接 `exit 1`。
- blktests 先 `modprobe loop`；仍无空闲 loop 设备才 `LOG_WARN "skip: ..."` + `exit 255`，
  且跳过行带 `verdict=SKIP skip_reason=...`。这是唯一的跳过口子。
- dm / md / throtl / zbd 需要的 `dm-mod`、`md-mod`、`null_blk`、`scsi_debug`
  缺失、或 cgroup v2 `io` 控制器缺失，判红（工具/内核能力缺失，不是外部资源）。
- 每例用 2 个 512 MiB 稀疏文件做 loop 设备，`post_test` 里 `losetup -d` 并删除；
  LTP 的 kirk 报告与控制台日志在同一个临时目录，一并删除。
- 包不卸载：`ltp`、`blktests` 是发行版提供的测试工具，24 例反复装卸只会放大耗时。

## 6 blktests 组选择

选用（7）：`block`、`loop`、`dm`、`md`、`throtl`、`zbd`、`blktrace`。

排除（8）：

| 组 | 原因 |
| --- | --- |
| `nbd` | 需要 `nbd-server` / `nbd-client`；仓库只有 `libnbd`，没有 nbd 服务端/客户端包 |
| `nvme` | 默认 `nvme_trtype=pcie`，需要真实 NVMe；loop transport 需 nvme-loop/configfs，另属一套配置 |
| `scsi` | 要求测试设备本身是 SCSI（`tests/scsi/rc` 的 `_require_test_dev_is_scsi`），loop 设备会被整组跳过 |
| `srp`、`rnbd` | 需要 RDMA 链路与对端 |
| `ublk` | 需要 `ublk_drv` 与 `rublk`，仓库未打包 `rublk` |
| `meta` | blktests 自身的契约测试，组内包含**故意失败**的用例（如 `meta/004` 返回非零、`meta/005` 输出不符），整组不是绿/红语义 |

## 7 预计耗时（未在 riscv 实机测量）

依据：组内测试条数、runtest 行里的固定 sleep/迭代上限、以及仓库里 mugen 旧
`./runltp` 全量 140.1 分钟的上界记录；riscv 实机首轮后按实测替换本表。
`EXECUTE_T` 与 kirk `-T` 都是上界，不是估计值。

| 组 | 例数 | 预计 | EXECUTE_T |
| --- | --- | --- | --- |
| ltp fs | 1 | 30m | 60m |
| ltp fs_perms_simple | 1 | 3m | 20m |
| ltp fs_bind | 1 | 10m | 30m |
| ltp fs_readonly | 1 | 10m | 30m |
| ltp fcntl-locktests | 1 | 1m | 10m |
| ltp dio | 1 | 8m | 30m |
| ltp ltp-aiodio.part1 | 1 | 15m | 40m |
| ltp ltp-aiodio.part2 | 1 | 10m | 30m |
| ltp ltp-aiodio.part3 | 1 | 3m | 15m |
| ltp ltp-aiodio.part4 | 1 | 4m | 15m |
| ltp mm | 1 | 30m | 60m |
| ltp hugetlb | 1 | 10m | 30m |
| ltp numa | 1 | 5m | 20m |
| ltp sched | 1 | 8m | 25m |
| ltp syscalls-ipc | 1 | 6m | 25m |
| ltp pty | 1 | 3m | 15m |
| ltp syscalls | 1 | 60m | 180m |
| ltp cve | 1 | 20m | 45m |
| ltp capability | 1 | 1m | 10m |
| ltp crypto | 1 | 2m | 15m |
| ltp containers | 1 | 20m | 45m |
| ltp kernel_misc | 1 | 10m | 30m |
| ltp commands | 1 | 8m | 30m |
| **LTP 合计** | **23** | **≈4.5h** | — |
| blktests block | 1 | 20m | 45m |
| blktests loop | 1 | 6m | 20m |
| blktests dm | 1 | 3m | 15m |
| blktests md | 1 | 10m | 25m |
| blktests throtl | 1 | 12m | 30m |
| blktests zbd | 1 | 8m | 30m |
| blktests blktrace | 1 | 3m | 15m |
| **blktests 合计** | **7** | **≈58m** | — |

进 w-weekly，不进 nightly。

## 8 本地执行

```sh
export OET_PATH=<repo>
cd "${OET_PATH}"
bash testcases/function-test/upstream/ltp/test_ltp_fs.sh
```

直接跑需要 root、目标机已配置 openRuyi 仓库。`EXECUTE_T` 只被 mugen 框架读取；
直接跑时不生效，用 `timeout` 自行包一层。

报告解析器可独立验证：

```sh
python3 testcases/function-test/upstream/lib/upstream_report.py \
  --tool ltp --group fs --report /tmp/report.json \
  --expected 68 --kernel "$(uname -r)" \
  --baseline testcases/function-test/upstream/manifest/baseline.tsv
```
