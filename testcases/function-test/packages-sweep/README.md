# packages-sweep —— 包完整性扇扫

一个用例负责 **N 个包**（N 由生成器按时间预算切，见 §3），逐包跑同一套四步：
装 → 声明过的二进制能不能跑 → 声明过的 unit 能不能起 → post_test 卸。

存在的理由：`function-test/packages` 那一层是「每包一套、深度优先」（1000 个包、
7000+ 例），单包成本高、只覆盖了仓库的一部分。扇扫是同一张仓库的第二张网——
**广度优先、单包成本低**，专门撞下面四类缺陷（都是 mugen 分支实测挖到过的形态）：

| # | 缺陷形态 | 扇扫怎么撞到 |
| --- | --- | --- |
| ① | 包里声明的二进制缺失或不可用（缺 `tjbench`、缺 `setcifsacl`、缺 `nghttpx`） | 二进制清单来自 `filelists.xml.gz`（不是装完 `glob`），装完逐个 `-f`/`-x`；`--version`/`--help` 的 rc ∈ {124,126,127,139} 判红 |
| ② | 子包存在但主包没声明依赖（`php` 缺 `php-zlib`、`clang` 缺 `gcc`） | 装完直接跑二进制：缺共享库/缺子命令时进程 rc=127，原句一起打出来 |
| ③ | `%post` 卡住或失败（`texlive-texmf` 的 `updmap`） | `dnf install` 套 `timeout -k 10 300`，rc=124 判红并留下 dnf 输出的首 3 行 |
| ④ | 有 unit 但服务起不来 / unit 名与同族不同（`memcached`、`kdump`、`kadmin` vs `kadmind`） | unit 清单同样来自 filelists；`LoadState` 必须 `loaded`，`start` 必须 rc=0 且 `is-active=active`，失败带 journal 末 20 行 |

断言只用 `CHECK_RESULT`，实现只有一处：`lib/pkgsweep.sh`（用例不复制判据）。

## 1 目录

```
testcases/function-test/packages-sweep/
├── README.md
├── lib/pkgsweep.sh          判据实现（install / check_bin / check_unit / cleanup）
├── lib/selftest.sh          判据自证：假输入下证明每条红判据真的判红（§5）
├── gen/gen_sweep_cases.py   生成器：filelists -> 候选 -> 多包一例 -> 套件
├── gen/sweep-plan.txt       套清单（生成产物，勿手改；--check 逐字节比对）
├── sweep-001/ … sweep-003/  本批 3 套、每套 20 例
suite2cases/function-test/packages-sweep/sweep-001.json … sweep-003.json
```

- **套件 json 名与用例目录同名**（`sweep-001` ↔ `sweep-001.json`）：平台以 json
  文件名当套件身份，这个名字在整棵树里唯一。
- **用例名 `test_sweep_s<套>_c<例>`**：同一套内必须唯一，跨套也不重名，便于按
  日志反查是第几套第几例。
- **每例覆盖的包数写在两处**：用例头注释 `# 覆盖包数 : N（bin X 项，unit Y 项）`，
  以及套清单 `gen/sweep-plan.txt` 的第 4 列（`<suite>\t<case>\t<class-counts>\t<pkgs>\t<est-sec>\t<package>...`）。

## 2 候选怎么来（离线、不靠猜）

生成器读 repodata 的 `filelists.xml.gz`（`primary.xml.gz` 没有文件清单），复用
`packages/gen/gen_pkg_cases.py` 的加载与校验（sha256、只取 riscv64/noarch、跳过源包）。
候选口径：

1. 包在 filelists 里声明了至少一个 `/usr/bin/` 或 `/usr/sbin/` 下的文件；
2. 不在 `packages/gen/pkglist-t2.txt` 里 —— 那一层已经按包深挖，扇扫不重复安排；
3. 命中「装上也没有可测行为」的排除口径（`-debuginfo`/`-devel`/`-doc`/字体/图标等，
   直接复用同一份正则，两层口径不分叉）；
4. 不命中套件门禁的物理机信号（`ipmitool`、`/dev/ipmi*`、`sriov_numvfs` 会让整例
   被迫声明 `machine type=physical`，扇扫不需要真硬件，所以整包不排）。

本次（`filelists` sha256 `1eff7da0…`，repo revision `1797901984`）算出来：
**1576** 个带二进制的包 → 排除 117（数据包）、433（已被每包一套覆盖）、1（物理机）
→ **1025 个候选**，本批排入 **915 个**，剩 110 个留给下一批。

排序决定先扫谁，同一档内按包名 `LC_ALL=C`：

- **A 档**：带 `/usr/lib/systemd/system/*.service` —— ④ 类的主战场；
- **B 档**：同族包（名形如 `主包-子包` 且主包在仓库里，或 `主包` 且子包在仓库里）
  —— ② 类的发生形态；
- **C 档**：其余。

本批 60 例的档位分布：A=73、B=754、C=88 个包。

## 3 一例多包怎么切

单包权重（秒）：

```
14 + size/8MiB + 0.2*bin数 + 25*unit数 + 2
```

累计到 **300s** 就换例，**480s** 或 **20 个包**是硬上限（`EXECUTE_T=600`，
余下 120s 留给 `post_test` 的卸载）：本批 60 例的预估落在 301~384s、单例 3~19 个包。
权重是估算，不是实测；上限留的就是「dnf 比估计慢一倍」的余量。重包（`mesa-demos`
307 个二进制、`moby`、`nfs-client`）自然把同例的包数压到 3~5 个。

所有外部命令都带 timeout，没有无界等待：

| 动作 | timeout |
| --- | --- |
| `dnf -y install <pkg>` | `timeout -k 10 300` |
| `dnf -y remove <pkg>`（post_test） | `timeout -k 10 180` |
| `<bin> --version` / `--help` | `timeout -k 2 10` |
| `systemctl show/start/is-active/is-failed/stop` | `timeout 60`（`start` 是 `-k 10`） |
| `journalctl -n 20` | `timeout 30` |
| 安装超时后等 rpm 锁 | 最多 60s，然后照常往下跑 |

## 4 判据细则

逐包：`pkgsweep_package <pkg> [bin:<路径>|unit:<路径>]...`

a. **安装**：`dnf -y install` rc≠0 判红（rc=124 即 `%post` 卡住），带 dnf 输出首 3 行；
   安装返回 0 但 `rpm -q` 仍非 0 也判红（包没入库）。已经装在基线镜像里的包不装卸、
   只做 b/c——把 `bash`、`coreutils` 卸掉等于自毁环境。安装失败时**只判一次红**，
   同一包的二进制/unit 检查跳过（避免一个 `%post` 失败产出一串同因红点）。

b. **二进制**：路径来自 filelists 声明，不是装完 `glob`。先要求存在（①：声明了却没有）
   与可执行；再 `--version`、`--help` 各一次、rc 都记进日志。判红：文件缺失、不可执行、
   rc ∈ {126(不可执行), 127(找不到/加载不了共享库), 139(段错误), 124(超时)}，消息里带
   该次输出的首 3 行原句。**两支都非 0 但不是上述 rc 时只记 LOG_INFO 不判红**——很多
   工具对这两个选项本来就返回 1，按缺陷记会变成假红。

c. **unit**：`LoadState` 必须 `loaded`（`not-found`/`bad-setting`/`masked` 判红，这就是
   「unit 名与同族不同」的现场）；`ConditionResult=no` 说明环境条件没满足，不是服务
   起不来，记日志不启动、不判红；`Type=oneshot` 跑完本来就是 `inactive`，只要求 start
   成功且不是 `failed`；其余要求 `start` rc=0 且 `is-active=active`。失败消息带
   `systemctl start` 输出的首 3 行与 `journalctl -u <unit> -n 20`。模板 unit（`x@.service`）
   不实例化，只核对 `LoadState`。

d. **卸载**：在 `post_test` 里 `pkgsweep_cleanup`，先停本用例启动的 unit，再按倒序卸
   `installed_by_us`（只含本用例真正装上/装失败的包，基线里已有的包一个不动）。
   卸载失败只 `LOG_WARN`——清理失败不该再改一次已经判过的结果，但现场必须留。

**255 的边界**：只有「本环境不可能构造」才跳过。含 unit 的用例在 `pre_test` 先证
systemd 总线可用（`systemctl is-system-running` 不是 `offline`/`unknown`/空），不可用则
打 `skip_reason=systemd-bus-unavailable:<状态>` 后 exit 255。纯二进制的用例不需要总线，
照跑不跳。包缺失、文件缺失、命令非 0 一律判红，不走 255。

## 5 判据自证

```bash
bash testcases/function-test/packages-sweep/lib/selftest.sh
```

用桩替换 `dnf`/`rpm`/`systemctl`/`journalctl`（不需要 root、不需要 dnf、不需要 systemd），
在假输入上跑**同一份** `lib/pkgsweep.sh`，逐条比对 `exec_result`：

- 红例：声明了却不存在的二进制、`exec` 找不到依赖（rc=127）、`--version` 卡住（rc=124）、
  `dnf install` `%post` 卡住（rc=124）、unit `LoadState=not-found`、`start` 非 0、
  `start` 返回 0 但 `is-active` 非 `active`；
- 负例（防「永远判红」与「判据空转」）：oneshot unit 正常跑完不判红、正常包不判红、
  `--version`/`--help` 都返回 1 不判红。

每个红例除了要求 `exec_result>0`，还要求输出里出现该判据自己的证据片段（例如
`返回码 127`）；每个负例要求输出里出现它真的跑到的那一步（例如 `启动后 active`）。
少了这个约束，「桩没生效 → dnf: command not found → 判红」也会被当成判据生效，
自证就白跑了。

## 6 生成器

```bash
# 离线生成（--repo 可以是本地 repodata 目录 / repomd.xml / URL，也可用 SWEEP_REPO）
python3 testcases/function-test/packages-sweep/gen/gen_sweep_cases.py \
    --repo /path/to/repodata
# 校验产物是否最新（不进 worktree 的改动靠这条）
python3 testcases/function-test/packages-sweep/gen/gen_sweep_cases.py --repo ... --check
# 只看计划不写文件
python3 testcases/function-test/packages-sweep/gen/gen_sweep_cases.py --repo ... --dry-run
```

生成是幂等的：不写运行时刻，头部只记 repo revision 与 filelists sha256；同一份
repodata 连跑两次输出逐字节相同。`--suites`/`--cases-per-suite` 可以往后扩批，
缩批时生成器会删掉多出来的旧用例与旧套件（不会留下孤儿脚本）。
