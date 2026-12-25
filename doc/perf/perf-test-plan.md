# 性能测试方案（perf-test）

状态：**讨论稿，2026-12-25 第一版，未实现**。按 owner 要求先在文档里对齐，确认后开工。
所有"工具是否可用"的结论都来自仓库 repodata 实查（primary.xml 38,020 包 + filelists.xml 逐包文件清单），不是推断。

---

## 1 目标与非目标

### 1.1 目标

```
G1  能回答"我们有没有把自己弄慢" —— 版本间回归（性能测试的主战场）
G2  机制可迁移：同一份脚本，QEMU 里能跑，物理机上原样能跑，一行不改
G3  结果可比：任何一条结果都带得出"和什么比、差多少、可信不可信"
G4  能进流程：结果落成可 review 的基线文件，回归由脚本判，不靠人眼
```

### 1.2 非目标（当前阶段明确不做）

```
N1  不做"性能达标"的绝对判定 —— 没有 SLA、没有对标机，这个结论给不出（见 §2）
N2  不在 QEMU 上出对外性能数字 —— 虚拟化失真，只出 SCRIPT_OK（见 §3）
N3  不做压测（找系统崩溃点）—— 那是 stress/可靠性测试，已在 security-test 的 stress 域
N4  不做业务应用性能（数据库调优、Web 业务链路）—— 在本方案里工具只是夹具，不做参数调优结论
```

---

## 2 判据模型（这是方案的地基）

性能没有"对错"，只有"和谁比"。判据必须由比较对象决定，不能由数字本身决定。

### 2.1 四类比较对象

| 类型 | 怎么判 | 回答 | 当前可用性 |
| --- | --- | --- | --- |
| **A 回归** | 同机同 `spec_hash`，改一版再比幅度 | 我们有没有把自己弄慢 | 有物理机后完全可用；QEMU 下只有弱形式 |
| **B 绝对门限** | 比固定值（SLA / 认证 / CI 超时预算） | 是否满足某要求 | 无外部依据 → **不可用** |
| **C 横向对标** | 同机换镜像比比值 | 比同族发行版快还是慢 | 需第二套系统 → **暂不可用** |
| **D 规模/稳定性** | 能否在 N 规模跑完不崩不超时 | 撑不撑得住 | 可用（与性能无关，但有用） |

**没有 A/B/C 任一依据时，用例只能给 `SCRIPT_OK`，不许判 PASS/FAIL。** 这是防"假结论"的第一道闸。

### 2.2 三档 verdict

```
SCRIPT_ONLY   QEMU 下的数值指标：机制验过，数字不外报
SCRIPT_OK     脚本机制正确：工具到位 / 参数真生效 / 输出可解析 / 统计正确 / 时长可控
BASELINE      首次记录基线（每 套 × env × spec_hash 各一份）
PASS|WARN|FAIL  vs 同 env 同 spec_hash 基线
UNKNOWN       CV 超门 或 样本不足：既不算红也不算绿，单列，不进分母
```

### 2.3 判红需要三条证据同时成立

```
① 幅度   变化 ≥ 阈值
② 分布   新旧分布不重叠（不是两个单点比大小）
③ 噪声   两轮 CV 都在门内
```

缺 ③ 的数据不可信；缺 ② 可能只是抖动。两条都过才判 `FAIL`，幅度到而 CV 超门判 `UNKNOWN`。

### 2.4 阈值不许拍脑袋，先测噪声地板

```
A/A 测试：同一版本、同一机器、同一参数连跑两轮，求中位数差与各自 CV
         ⇒ 得到该机的噪声地板（微基准常见 1–5%，端到端 5–10%）
阈值设定：必须 > 2 × 噪声地板
         噪声地板 3% → 阈值 10% 合理
         噪声地板 8% → 10% 阈值会随机红，必须先降噪声（固定核/关迁移/加大迭代）或换指标
```

对应到实现：`perf-meta` 套专门有一批"噪声地板"用例，每次换机型/换内核时先跑它，输出 `NOISE_FLOOR_*` 行，阈值由此确定并写进基线文件头。

### 2.5 各维度的默认阈值（待 A/A 实测后按机器调整）

| 类别 | WARN | FAIL | 说明 |
| --- | --- | --- | --- |
| 微基准（perf bench / lmbench / sysbench cpu） | 5% | 10% | 迭代短、噪声小 |
| IO（fio / iozone） | 7% | 15% | 受 page cache 与背板影响 |
| 端到端（构建 / 压缩 / pgbench / ab） | 10% | 20% | 链路长，噪声大 |
| 启动时间（perf-boot） | 5% | 15% | 样例少，只比中位数 |

---

## 3 环境分层与 spec_hash

### 3.1 两层环境

| | QEMU（当前唯一可用） | 物理机（待到位） |
| --- | --- | --- |
| 能给的 verdict | `SCRIPT_ONLY` / `SCRIPT_OK` / `BASELINE(env=qemu)` | `BASELINE(env=physical)` + 完整 A 类判据 |
| 基线用途 | VM 内部自比，抓平台层退化（内核配置/驱动/镜像） | 对外唯一基线 |
| 跨环境比较 | **禁止**（`spec_hash` 不同，自动不可比） | 同 |

`env=qemu` 的基线不是废数据：同一 VM 内"突然慢 30%"是真实信号（内核配置变、virtio 退化、调度异常、内核态与用户态不匹配），成本几乎为零，值得留。

### 3.2 脚本零分支原则

```
允许：环境信息进 spec_hash、进报告字段
禁止：脚本里出现 if ENV=qemu then … / --qemu 开关 / 两套参数文件
原因：一旦出现分支，就不再有"同一份脚本"这个前提，G2 失效
```

### 3.3 spec_hash 组成

```
host_model       机型（云主机 SKU 或物理机型号）
cpu_model        型号字符串（/proc/cpuinfo）
cpu_cores        nproc 与 SMT 状态
governor         scaling_governor（物理机才有值；VM 记 unavailable）
thp              /sys/kernel/mm/transparent_hugepage/enabled
mem_total_mb     内存容量
numa_nodes       numactl --hardware 的节点数
disk_model       盘型（virtio / nvme 型号）
fs_mount         root 文件系统与挂载参数
mtu              eth0 MTU 与 offload 状态
mitigations      /sys/devices/system/cpu/vulnerabilities/* 摘要
kernel           uname -r
image_commit     镜像 URL 的 hash（与 CI 池同一口径）
tool_versions    perf/fio/… 各工具 rpm 版本
```

`spec_hash = sha256(上面 12 项的规范化串)`，前 12 位入报告。**任一字段不同 ⇒ 不可比**，不许"差不多"。

---

## 4 架构

### 4.1 目录与套

```
testcases/perf-test/
  perf-meta/        A/A 噪声地板、spec_hash 采集、工具自检
  perf-cpu/         纯计算
  perf-mem/         内存带宽与延迟
  perf-io/          块设备 IO（fio 矩阵）
  perf-io-lat/      IO 延迟分解（iozone / blktrace+btt）
  perf-net/         网络吞吐与往返（2 机）
  perf-sched/       调度（perf bench sched、sysbench threads）
  perf-build/       构建耗时
  perf-compress/    压缩吞吐
  perf-crypto/      密码学吞吐
  perf-db/          pgbench
  perf-web/         nginx + ab
  perf-boot/        启动分段耗时
testcases/lib/perf.sh          唯一共享库
suite2cases/perf-test/*.json   每套一份
```

`testcases/lib/perf.sh` 只做四件事，**不做断言策略**：

```
perf_spec_hash              采集 §3.3 各项，输出 SPEC HASH 行
perf_emit <key=value…>      只输出一行规范化的 PERF_RESULT（自动带 env/spec/suite/tool/case）
perf_stat <values…>         算 n / median / p90 / min / max / cv / stdev，输出 STAT 行
perf_verdict <base_file>    按 §2.3 三条证据算 verdict；无基线则 BASELINE；CV 超门则 UNKNOWN
```

### 4.2 执行链路

```
平台提交 → runner 调 mugen.sh -f perf-<suite> -r <case> -x
         → 用例内：装工具 → 采 spec → 预热 → N 次测量 → perf_stat → perf_emit → perf_verdict
         → 用例日志（stdout+stderr 全量回传）
         → 采集器按任务拉 S3 日志 → 抽 ^PERF_RESULT / ^NOISE_FLOOR → 汇总 tsv
         → perf_compare.py 对比两份 tsv → 回归表 + 判红
```

### 4.3 结果落盘

```
机器行   PERF_RESULT（一行一条，字段见 §5）—— 用例日志即唯一真相，不回写平台
汇总     perf-result/<taskId>/<suite>.tsv        采集器生成，随报告附件
基线     perf-baseline/<env>/<spec_hash12>/<suite>.tsv    进仓，PR review 后生效
```

基线进仓的理由：可 diff、可 review、可回滚；谁改了基线、为什么改，都能追。基线文件头固定写：

```
# env=qemu spec=ab12cd34ef56 kernel=7.3.8-… noise_floor_cv=2.1% thresholds=warn5/fail10
# generated=<ts> task=<taskId> commit=<branch head>
```

### 4.4 对比工具

```
.github/scripts/perf_compare.py --base <tsv> --new <tsv> [--strict]
输出三张表：
  ① 变化表：case / metric / base_median / new_median / delta% / cv_b / cv_n / verdict
  ② 不可比表：spec_hash 不同、字段缺失、CV 超门
  ③ 汇总：FAIL / WARN / UNKNOWN / 新增 / 消失 各几例
判红：verdict=FAIL 的条数 > 0 → 退出码 1（--strict 时）；风格同现有门禁
```

### 4.5 多机套（perf-net）

`suite2cases/perf-net.json` 用 `machine num 2`：node1 客户端、node2 服务端，用框架的 `P_SSH_CMD --node 2` 起服务端。判据只在 node1 采。QEMU 内两机经软件交换，**数值 SCRIPT_ONLY**，只验"链路成立、工具可用、采集正确"。

### 4.6 时长与节奏

```
单例    每组 ≥10 s 真实工作；N≥3，微基准 N=5
单套    ≤ 6 h（沿用 test-standards 的上限）；性能套允许 8–18 例（见 §8 待定 1）
夜窗    哨兵 2 套（perf-io + perf-cpu）每夜；全量 13 套每周一次
```

---

## 5 结果形态（机器行 schema）

### 5.1 PERF_RESULT（每个 (case, metric) 一行）

```
PERF_RESULT env=<qemu|physical> spec=<hash12> suite=<perf-io> tool=fio
            case=<randread4k_q16> metric=<iops> unit=<iops>
            runs=5 min=4410 median=4471 max=4530 p90=4520 cv=1.8%
            verdict=<SCRIPT_ONLY|SCRIPT_OK|BASELINE|PASS|WARN|FAIL|UNKNOWN>
            baseline=<physical:ab12cd34:4520|none> delta=<+3.2%|none>
            feature=<sha_ext|avx512|none> note=<单行补充>
```

必填：`env spec suite tool case metric unit runs median cv verdict`。缺任一 → 采集器丢弃并报"无效行"（防单点结论进表）。

### 5.2 STAT / SPEC / NOISE 行

```
PERF_SPEC    env=… spec=… kernel=… cpu=… cores=… mem_mb=… numa=… disk=… fs=… mtu=… gov=… thp=…
PERF_STAT    case=… n=5 median=… p90=… min=… max=… stdev=… cv=…
NOISE_FLOOR  suite=perf-cpu case=bench_sched_pipe cv=2.1% floor_delta=3.4% threshold=warn5/fail10
```

### 5.3 人读块（用例日志末尾，固定顺序）

```
=== PERF SUMMARY  perf-io  env=qemu  spec=ab12cd34ef56 ===
工具 fio 7.4 / 内核 7.3.8 / 镜像 sha256:… / 参数 qd=16 bs=4k runtime=10s iodepth=16
case                      metric   median      cv    verdict
randread4k_q16            iops      4471   1.8%   SCRIPT_ONLY
randwrite4k_q16           iops      3912   2.2%   SCRIPT_ONLY
seqread128k_q1            MB/s       412   3.1%   SCRIPT_ONLY
--- 不可比/不可判 ---
net_*                     —          —      —    UNAVAILABLE reason=virtual-nic
```

---

## 6 工具清单（仓库实测可用性）

取数：primary.xml 38,020 包 + filelists.xml 逐包文件清单（2026-12-25）。

| 套 | 工具 | 包名 | 二进制 | 在仓 | QEMU 下 |
| --- | --- | --- | --- | --- | --- |
| perf-cpu / perf-sched | perf | `linux-tools` | `/usr/bin/perf` | ✅ | 可跑，数值 SCRIPT_ONLY |
| perf-cpu | sysbench | `sysbench` | `/usr/bin/sysbench` | ✅ | 同上 |
| perf-cpu | stress-ng | `stress-ng` | `/usr/bin/stress-ng` | ✅ | 同上 |
| perf-mem | lmbench | `lmbench` | `/usr/lib/lmbench/bin/{lat_mem_rd,bw_mem,lat_ctx,…}` | ✅ | 单节点可跑；NUMA 项 UNAVAILABLE |
| perf-io | fio | `fio` | `/usr/bin/fio` | ✅ | 可跑，数值 SCRIPT_ONLY |
| perf-io-lat | iozone | `iozone` | `/usr/bin/iozone` | ✅ | 同上 |
| perf-io-lat | blktrace / btt | `blktrace` | `/usr/bin/blktrace`、`/usr/bin/btt` | ✅ | 延迟分解受 virtio 影响，标 SCRIPT_ONLY |
| perf-net | netperf | `netperf` | `/usr/bin/netperf` | ✅ | 2 机可跑，数值无意义 |
| perf-net | iperf3 | `iperf`（注意：包名 iperf，提供 `/usr/bin/iperf3`） | `/usr/bin/iperf3` | ✅ | 同上 |
| perf-build | gcc/make | `gcc` `make` | — | ✅ | 相对值可用 |
| perf-compress | zstd | `zstd` | `/usr/bin/zstd` | ✅ | 相对值可用 |
| perf-compress | xz | `xz` | `/usr/bin/xz` | ✅ | 同上 |
| perf-compress | 7z | `p7zip` | `/usr/bin/7z` | ✅ | 同上 |
| perf-crypto | openssl | `openssl` | `/usr/bin/openssl` | ✅ | **加密指令在 TCG 下可能缺 → 先探测，缺则 UNAVAILABLE** |
| perf-db | pgbench | `postgresql-contrib`（不是 postgresql） | `/usr/bin/pgbench` | ✅ | 可跑，绝对值 SCRIPT_ONLY |
| perf-web | ab | `httpd-tools` | `/usr/bin/ab` | ✅ | 可跑，数值 SCRIPT_ONLY |
| perf-web | nginx | `nginx` | `/usr/sbin/nginx` | ✅ | 同 |
| perf-boot | systemd-analyze | `systemd` | `/usr/bin/systemd-analyze` | ✅ | 可用；firmware 段在 VM 无意义 |
| perf-meta | numactl | `numactl` | `/usr/bin/numactl`、`numastat` | ✅ | 单节点 |

**缺口（仓库无包）**：

```
rt-tests（hackbench）      → 调度类先用 perf bench sched messaging 代，后续可源码编译
wrk                        → 已用 ab 覆盖，不引入
iperf3 独立包名            → 实际由 iperf 包提供 iperf3，已核实，不成问题
```

---

## 7 每个工具跑完，结果长什么样

格式统一：**调用 → 原始输出关键行 → 提取 → 落成 PERF_RESULT → 判据可用性**。
"原始输出关键行"是按各工具真实格式写的，实现时按此解析。

### 7.1 perf bench（perf-cpu / perf-sched）

调用

```
perf bench sched pipe -l 100000
perf bench sched messaging -g 16 -l 10000
perf bench mem memcpy -s 64K -l 1000
perf bench syscall basic
```

原始输出关键行

```
# Executing 'pipe' benchmark:
# Iterations: 100000
Operations per second = 1234567.89 (0.8% diff)
# 或 messaging:  Time: 1.234 [sec]  Throughput: 8103.7 ops/sec
# 或 memcpy:     12345.6 MB/sec
# 或 syscall:    1.234 usecs/op  |  810126 ops/sec
```

提取 → 落行

```
metric=ops_per_sec / MB_per_sec / usec_per_op
PERF_RESULT env=qemu spec=… suite=perf-sched tool=perf-bench case=sched_pipe_l100k \
  metric=ops_per_sec unit=ops/s runs=5 min=1210000 median=1234567 max=1250000 p90=1245000 cv=1.4% \
  verdict=SCRIPT_ONLY baseline=none delta=none feature=none note=iterations=100000
```

判据可用性：QEMU 下 `SCRIPT_ONLY`；物理机上 A 回归可用（阈值 warn5/fail10）。

### 7.2 perf stat（perf-cpu）

调用

```
perf stat -x, -e task-clock,cycles,instructions,cache-misses,branch-misses -- <固定负载>
```

原始输出关键行（CSV）

```
1234.56,,task-clock,1234567890,100.00,,
987654321,,cycles,1234567890,100.00,,
1234567890,,instructions,1234567890,100.00,,   → IPC = instructions/cycles（派生）
```

提取 → 落行

```
PERF_RESULT … tool=perf-stat case=ipc_matrix_64k metric=ipc unit=ratio \
  runs=1 median=1.25 … verdict=SCRIPT_ONLY note=cycles=987654321 instructions=1234567890
```

说明：`runs=1` 是允许的例外（计数器抖动小于墙钟），但必须同时给 `taskset` 固定核记录，且 `PERF_RESULT` 里 `note` 写明核号。

### 7.3 lmbench（perf-mem）

调用

```
/usr/lib/lmbench/bin/lat_mem_rd -t -N 3 64 16
/usr/lib/lmbench/bin/bw_mem -N 3 64m rd
/usr/lib/lmbench/bin/lat_ctx -P 1 -N 3 -s 64 16
```

原始输出关键行

```
lat_mem_rd:   0.00049 1.234        ← 第一列 MB，第二列 ns
              0.00098 1.298
bw_mem:       64.00 12345.6        ← 第一列 MB，第二列 MB/s
lat_ctx:      16 1.23              ← 第一列 size(kB)，第二列 µs
```

提取 → 落行

```
metric=latency_ns（取指定 size，如 16MB）/ bw_MBps（取 64MB）/ ctx_us
PERF_RESULT … suite=perf-mem tool=lmbench case=lat_mem_rd_16m metric=latency_ns unit=ns \
  runs=3 median=98.4 cv=1.1% verdict=SCRIPT_ONLY
```

判据可用性：**跨环境绝对延迟不可比**（VM 页表与 TLB 不同），但同机回归可用。

### 7.4 fio（perf-io）

调用（矩阵，每格一例）

```
fio --name=randread4k --rw=randread --bs=4k --iodepth=16 --ioengine=libaio --direct=1 \
    --runtime=10 --time_based --ramp_time=3 --group_reporting --output-format=json
```

原始输出（JSON，关键路径）

```
jobs[0].read.iops          = 4471.2
jobs[0].read.bw            = 18330        (KiB/s)
jobs[0].read.clat_ns.percentile["99.000000"] = 812345
jobs[0].read.lat_ns.mean   = 3571234
jobs[0].usr_cpu / sys_cpu  = 8.1 / 92.0
```

提取 → 落行

```
PERF_RESULT … suite=perf-io tool=fio case=randread4k_q16 metric=iops unit=iops \
  runs=5 min=4410 median=4471 max=4530 p90=4520 cv=1.8% verdict=SCRIPT_ONLY \
  note="bw=18330KiB/s p99clat=812us cpu=8/92 qd=16 direct=1"
```

矩阵（每格一例，共 18 例）：`{randread,randwrite,read,write,randrw} × {4k,128k} × {qd1,qd16}`，其中 `qd128` 只跑 1 例作"能跑"验证（QEMU 队列深度无意义）。

### 7.5 iozone（perf-io-lat）

调用

```
iozone -a -i 0 -i 1 -s 256m -r 4k -n 64m -g 1g -b out.xls -q 8k
```

原始输出关键行（表格，Kbyte/s）

```
 kB   reclen  write  rewrite  read  reread
 65536     4096  125000  138000 410000 420000
```

提取 → 落行

```
metric=KBps（write/read 两个 metric 各一行）
PERF_RESULT … suite=perf-io-lat tool=iozone case=read_4k_64m metric=read_KBps unit=KB/s \
  runs=3 median=410000 cv=2.4% verdict=SCRIPT_ONLY
```

### 7.6 blktrace + btt（perf-io-lat）

调用

```
blktrace -d /dev/vda -o /tmp/blk -w 10
btt -i /tmp/blk
```

原始输出关键行

```
Q2D 平均、D2C 平均、Q2C 平均（秒）
```

提取 → `metric=q2c_avg_ms`、`metric=d2c_avg_ms`。判据：**QEMU 下只做 SCRIPT_ONLY**（虚拟队列会放大/掩盖），物理机上用于定位"延迟是排队还是设备"。

### 7.7 netperf（perf-net，2 机）

调用

```
node2: netserver -D
node1: netperf -H <node2_ip> -t TCP_STREAM -l 10 -- -m 64K
       netperf -H <node2_ip> -t TCP_RR     -l 10
```

原始输出关键行

```
TCP STREAM TEST: 87380 16384 65536 10.00 9123.45      ← 最后一列 10^6 bits/s
TCP REQUEST/RESPONSE TEST: … 12345.67                 ← 最后一列 trans/s
```

提取 → `metric=mbps` / `metric=trans_per_sec`。

判据可用性：**QEMU 内两机经软件交换，数值无对外意义** → `SCRIPT_ONLY`；连"同机回归"也只能抓大退化（>30%）。物理机 + 直连才有意义。

### 7.8 iperf3（perf-net，2 机）

调用

```
node2: iperf3 -s -D
node1: iperf3 -c <node2_ip> -P 4 -t 10 -J
```

原始输出（JSON）`end.sum_received.bits_per_second`、`end.sum_sent.retransmits`。

提取 → `metric=gbps` + `note="retransmits=<n>"`。QEMU 下同上，`SCRIPT_ONLY`。

### 7.9 sysbench（perf-cpu / perf-mem / perf-sched）

调用与原始输出关键行

```
sysbench cpu --threads=$(nproc) --time=10 run
  → "events per second: 12345.67"
sysbench memory --memory-block-size=1M --memory-total-size=8G run
  → "8192.00 MiB transferred (12345.67 MiB/sec)"
sysbench threads --threads=16 --thread-yields=1000 --time=10 run
  → "total number of events: 1234567"（以及 avg latency）
```

提取 → `metric=eps` / `metric=MiB_per_sec` / `metric=events`。

### 7.10 构建耗时（perf-build）

调用（固定源码，包内自带，不外站取）

```
/usr/bin/time -f 'BUILD real=%e user=%U sys=%S maxrss=%M' make -j$(nproc)
```

原始输出关键行：`BUILD real=812.34 user=… sys=… maxrss=…`

提取 → `metric=real_sec`、`metric=user_sec`，`note="j=<nproc>"`。

**源码来源（关键约束）**：只用仓内可得的源。已实测可行的两条：

```
① 内核构建：linux src.rpm 自带完整 7.3.8 树（38,020 包里无 linux-source 包，但 src.rpm 有）
② kselftest 试点：已从 src.rpm 离线构建出 mm/mremap_test（53,712 B，26 个 TAP）→ 说明这条链可行
```

判据：`real` 与 `user` 都要记；`user/real < 0.8 × nproc` 说明并行度没到（本身就是一个可判红的点）。

### 7.11 压缩（perf-compress）

```
zstd -b3 -e3 -i3 -q <corpus>        → "3#corpus : 2097152 -> 612345 (3.423), 1234.5 MB/s, 456.7 MB/s"
xz  -k -6 -c corpus > /dev/null     → 无内建速率行，用 /usr/bin/time 算 MB/s = size/real
7z  a -mx=5 out.7z corpus           → 无稳定速率行，同上用 time
gzip -6 -c corpus > /dev/null       → 同上
```

提取 → `metric=c_MBps` / `metric=d_MBps`（zstd 有内建速率）；xz/7z/gzip 用 `real_sec` + `metric=MBps` 派生。

### 7.12 openssl speed（perf-crypto）

调用

```
openssl speed -evp aes-256-gcm -seconds 3
openssl speed -evp sha256        -seconds 3
openssl speed rsa2048            -seconds 3
```

原始输出关键行

```
aes-256-gcm   1234567.89k  2345678.90k  3456789.01k  4567890.12k  5123456.78k
```

（按块大小 16/64/256/1024/8192 分列，单位 k ops/s）

提取 → `metric=kops_8192`（最大块）+ `note="block=8192"`。

**QEMU 注意（必须实现的探测）**：TCG 下可能缺 crypto 扩展，`openssl speed` 仍能跑但数字极低。做法：先读 `/proc/cpuinfo` 的 isa 串与 `openssl engine`，缺扩展时该例 `verdict=UNAVAILABLE reason=no-crypto-extension`，不报数字。

### 7.13 pgbench（perf-db）

调用

```
pg_ctl -D <dir> start            （用测试自有目录，不用系统 /var/lib/pgsql）
createdb bench && pgbench -i -s 10 bench
pgbench -c 8 -j 4 -T 30 bench
```

原始输出关键行

```
tps = 1234.567890 (without initial connection time)
latency average = 6.481 ms
```

提取 → `metric=tps`、`metric=latency_avg_ms`，`note="c=8 j=4 scale=10"`。

### 7.14 ab（perf-web）

调用

```
node1: nginx 起在本地（静态 index.html），ab -n 20000 -c 100 http://127.0.0.1/
```

原始输出关键行

```
Requests per second:    12345.67 [#/sec] (mean)
Time per request:       8.100 [ms] (mean)
Failed requests:        0
  50%    5
  90%   12
  99%   34
```

提取 → `metric=rps`、`metric=p99_ms`，`note="c=100 n=20000 failed=0"`。

### 7.15 启动耗时（perf-boot）

```
systemd-analyze                 → "Startup finished in 1.2s (firmware) + 0.5s (loader) + 2.3s (kernel) + 3.4s (userspace) = 7.6s"
systemd-analyze blame | head -5 → 最慢 5 个 unit 及耗时（作 note）
```

提取 → `metric=kernel_sec`、`metric=userspace_sec`、`metric=total_sec`。

判据：`firmware`/`loader` 在 VM 里无意义 → 不采；`kernel`/`userspace` 可比较；但 QEMU 下 `UNAVAILABLE`（虚拟化 boot 成本不同），只记数供趋势看。

### 7.16 perf-meta（基础套，必须先跑）

```
spec_hash 采集          → PERF_SPEC 行
A/A 噪声地板（每个代表用例跑两轮）→ NOISE_FLOOR 行，阈值由此定
工具自检（每个工具 --version 与一次最小调用）→ TOOL_OK 行
```

判据：这层不判性能，只产"能不能判"的前提；`NOISE_FLOOR` 缺失时，其它套的 `FAIL` 一律降级为 `UNKNOWN`（防止拿没测噪声的机器判红）。

---

## 8 待讨论（需要 owner 定，逐条回）

```
1  性能套是否允许低于 20 例（现规则 20–30 例）
   建议：允许 8–18 例。理由：单例 30–120 s，20 例一逾越 6 h；性能套的价值在指标覆盖不在例数

2  基线是否进仓（perf-baseline/<env>/<spec>/<suite>.tsv）
   建议：进仓。可 diff/review/回滚；不进仓就会变成"某台机器上的一个文件"，无法追溯

3  物理机规格与数量（perf-net 要 2 台直连）
   不定则 P2 无法开工；P0/P1（QEMU 内）可先做

4  物理机是否独占（与功能测试共用则数字不可用）

5  跨发行版对标要不要做（要则必须同一台物理机换镜像，需要 openEuler/Ubuntu 的 riscv64 镜像）

6  perf-build 的"固定源码"用哪个：内核树（src.rpm，已证明可行）还是再引一个小型 C 项目
   建议：内核树（离线可得、体量大、能测并行度）

7  夜窗占用：全量 13 套约 8–10 h，与现有 os/mugen 全量抢槽位
   建议：性能全量放周日，其余夜只跑 perf-io + perf-cpu 两套哨兵

8  工具缺口是否补：rt-tests（hackbench）源码编译
   建议：先不补，perf bench sched messaging 足以测调度；等物理机到位再评估
```

## 9 分期

```
P0  2–3 天   perf.sh + perf-meta + 12 套脚本；QEMU 内全部 SCRIPT_OK，零机位等待
P1  1 天     QEMU 基线（env=qemu）+ 噪声地板实测，产出第一份 BASELINE 与阈值
P2  物理机到位 ① spec_hash 采集固化 ② 每套 N=5 采物理基线（这两步之外不许改脚本）
P3  常态     每版本一轮全量 + 每夜两套哨兵；回归由 perf_compare.py 判，报告只看 FAIL/UNKNOWN
```

**迁移物理机只做两件事：采 spec_hash、跑一轮采基线。** 如果发现还得改脚本，说明违反 §3.2，那是设计返工，不是环境问题。
