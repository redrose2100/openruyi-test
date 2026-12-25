# kselftest —— 从仓内内核源码构建的上游套件

`kselftest` 没有独立包：它是内核源码树的 `tools/testing/selftests`。openRuyi 仓库
（`https://boat.openruyi.cn/creek/rva23/`，38,020 个包）里 `kselftest`、`xfstests`、
`linux-source`、`kernel-source` 全部 0 命中；`linux-devel` 只有
`/usr/src/kernels/<ver>/include`（7,854 个文件，无 `tools/testing/selftests`）。

因此本目录的二进制不是"下载的上游源码现场编译"，而是：

```
来源  仓库里的 linux 源码包  src/linux-7.3.8-3.0_577.5.or.src.rpm
      sha256 746efdf8b344568b4951a034f0c5636be6a76e4cd18c115466356ea7127cab2b
      （repodata primary 的 pkgid，下载后本地复核一致）
      → 内含 linux-7.3.8.tar.xz（162,697,748 字节，含 tools/testing/selftests，5709 个文件）
构建  riscv64 目标，见下面"复现构建"
产物  bin/<group>/<test>，sha256 与体积记在 bin/MANIFEST.tsv
运行  用例只跑已入库的产物：不下载、不编译、不装包
```

**关键结论：kselftest 可以完全离线构建，不需要外站内核 tarball。** 仓库的 `linux`
src.rpm 就是完整内核树。

## 1 用例形态

一条用例 = 一个上游测试组（一个 selftest 目录里的一个被测目标），例如
`mm/mremap_test`。用例脚本只负责：校验产物 → 跑上游入口 → 按基线判红。

| 文件 | 作用 |
| --- | --- |
| `test_kselftest_mm_mremap.sh` | 试点：`mm/mremap_test`，TAP plan 26 |
| `bin/mm/mremap_test` | riscv64 产物（53,712 字节） |
| `bin/MANIFEST.tsv` | 产物 sha256 / 体积 / 来源 src.rpm 及其 sha256 |
| `../lib/kselftest_case.sh` | pre/run/post 三个钩子；产物校验 + 判红 |

`pre_test` 四类硬错误（一律判红，不跳过）：清单缺失、产物缺失、产物不可执行、
产物 sha256 与清单不符；非 riscv64 机器也判红（产物是 riscv64 的，装错机器不是
"跳过"的理由）。

## 2 判红：基线比对

`manifest/baseline.tsv` 是唯一豁免清单，`tool` 列取 `kselftest`，`group` 列用
`<group>/<test>` 形式（如 `mm/mremap_test`），`test` 列是 TAP 名称原文
（如 `mremap move multiple vmas [dontunnmap]`）。名称里的 `[` `]` 按字面匹配：
比对先做等值判断，再做 fnmatch，否则 `[...]` 会被当成字符集而永远匹配不上。

判红口径与 LTP/blktests 一致：清单外失败 = 新失败 = 红；`not ok # error` 计 broken，
永远红；TAP plan 与结果条数不一致（被杀/截断）或计划数与清单里记录的 plan 不符 =
UNKNOWN，也判红。

TAP 语义映射：

```
ok N name                  pass
ok N name # SKIP           skip
ok N name # XFAIL          skip（人读块单列 "expected-fail n"）
ok N name # XPASS / # TODO pass（上游同样按通过计数）
not ok N name              fail
not ok N name # error      fail + broken
not ok N name # TODO       skip
```

## 3 复现构建（riscv64 产物）

在上游 riscv64 机器上（原生）：

```bash
dnf install -y gcc make binutils tar xz glibc-devel
rpm2cpio linux-7.3.8-3.0_577.5.or.src.rpm | cpio -id --quiet linux-7.3.8.tar.xz
tar xf linux-7.3.8.tar.xz
cd linux-7.3.8/tools/testing/selftests/mm
make headers
make "$PWD/mremap_test"
```

在没有 riscv64 机器时（本次实测的做法，x86_64 openEuler 24.03 LTS SP2 + qemu-user），
用仓库自己的 riscv64 包建一个 sysroot，再让 riscv64 gcc 的 cc1/as/ld 通过
qemu-riscv64-static 执行：

```bash
# 1) riscv64 sysroot（只用本仓，不碰外站）
dnf -y --installroot=/root/srcbuild/rv --forcearch=riscv64 --releasever=27 --nogpgcheck \
    --setopt=install_weak_deps=False --disablerepo='*' \
    --repofrompath=rva23,https://boat.openruyi.cn/creek/rva23/ --enablerepo=rva23 \
    install filesystem glibc gcc glibc-devel make binutils coreutils bash grep sed gawk tar xz

# 2) qemu-user-static（x86_64 包，仅取其中的 qemu-riscv64-static 静态文件）
curl -O https://boat.openruyi.cn/creek/x86_64/x86_64/qemu-user-static-11.2.0-21.1.or.x86_64.rpm
rpm2cpio qemu-user-static-11.2.0-21.1.or.x86_64.rpm | cpio -id --quiet
cp usr/bin/qemu-riscv64-static /root/srcbuild/qemu/

# 3) 只把 riscv64 gcc 的 cc1/as/ld/collect2 包成一起调 qemu 的包装脚本
#    （不注册内核 binfmt，宿主机零改动；见报告）
CC="/root/srcbuild/qemu/qemu-riscv64-static -L /root/srcbuild/rv \
    /root/srcbuild/rv/usr/bin/gcc --sysroot=/root/srcbuild/rv -B/root/srcbuild/wrap"
make headers
make "$PWD/mremap_test" CC="$CC"
```

实测（2026-12-25，8 vCPU openEuler 24.03 LTS SP2）：

```
make headers          43,345 字节日志，生成 usr/include（452 个头文件安装动作）
make mremap_test      1 条 CC 规则，产物 53,712 字节
mremap_test 本身      3.7 秒（qemu-user TCG，26 个 TAP 结果）
```

已知限制：qemu-user 只模拟用户态，`mremap_test` 跑的是**宿主机内核**（6.6）而不是
目标 riscv64 内核（7.3.8）。因此本次在 x86_64 上得到的 7 条失败（
`mremap expand merge`、`mremap move multiple vmas*` 等，成因是宿主内核
`CONFIG_USERFAULTFD` 未开）**不代表目标机**；仓内 `baseline.tsv` 因此保持空表，
目标机首轮全红是预期行为。

## 4 为什么不打包（A/B 取舍）

- **A 产物入库**（本次试点采用）：单条 kselftest 产物 53 KB，37 例规模约 2 MB，
  入库可接受；优点是不依赖内网仓库写权限，产物按 sha256 可复核。缺点：二进制进
  git，内核/工具链升级时需要人工重建并 review 新 sha256。
- **B 打成 RPM 放内网仓库**：需要内网仓库写权限（目前没有，要走 ops）；优点是与
  LTP/blktests 的 `DNF_INSTALL` 路径统一，产物随仓库版本管理。
- xfstests 不能用 A：整套产物是几十 MB 量级（本次无法实测，因源码不在仓内），
  只能走 B 或镜像内预装。

结论与建议见交付说明：单条 kselftest 用 A；xfstests 与成规模的 kselftest 组必须
走 B（内网仓库）或镜像预装。
