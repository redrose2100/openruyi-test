# packages：每包一套的包级测试

`function-test/packages` 是「每包一套」的包级测试层：一个生成器、一个检查实现、一批按包名命名的用例套件。每个包只有三个用例，检查「装得上、装完干净、装完能跑」这三件事；具体包的功能行为仍由 `function-test` 的 F1–F10 覆盖。

## 1 目录

```
testcases/function-test/packages/
├── README.md
├── lib/pkgcheck.sh                 检查实现（install_pkg / check_entries / check_conf）
├── gen/gen_pkg_cases.py            生成器
├── gen/pkglist-t2.txt              1000 个包的清单（生成产物，勿手改）
├── <pkg>/
│   ├── test_pkgcheck_install.sh
│   ├── test_pkgcheck_entries.sh
│   └── test_pkgcheck_conf.sh
└── ...
suite2cases/function-test/packages/pkg-<pkg>.json
```

命名有平台约束，不是风格问题：

- **目录用包名**：`testcases/function-test/packages/<pkg>/`。
- **套件 json 用 `pkg-` 前缀**：平台把 `suite2cases/` 下的 **json 文件名**当套件身份（backend `suiteName=fileName`），要求整棵树唯一。包名直接当套件名时，扩批后 `kernel`、`quota` 这类真实包名会与 behavior/matrix 的固定套名撞车，平台侧是静默覆盖，本地按目录查重看不见。前缀把包套件与其它层彻底隔开。
- **用例名固定**为三个 `test_pkgcheck_*`，不出现任何全局序号。

## 2 三个用例

三个用例都 `EXECUTE_T=600`，都只调用 `lib/pkgcheck.sh`，不复制逻辑；都不写 `trap … EXIT`（框架自己装了 EXIT trap 跑 `post_test`）。

| 用例 | 断言 | 失败时的口径 |
| --- | --- | --- |
| `test_pkgcheck_install` | `dnf install` 返回 0；`rpm -V` 返回 0 且无输出；`dnf remove` 返回 0；卸载后 `rpm -q` 非 0；卸载前包内存在的每个普通文件卸载后都不存在 | 打出期望值与实测值（返回码、`rpm -V` 输出、残留文件路径） |
| `test_pkgcheck_entries` | `rpm -q --qf '[%{FILEMODES} %{FILENAMES}\n]'` 里每个带执行位的普通文件存在、可执行；每个文件 `--version` 返回 0；每个文件 `--help` 返回 0 | 按返回码判，不要求输出非空；失败打出路径与实测返回码 |
| `test_pkgcheck_conf` | `rpm -qc` 列出的配置文件存在且可读；`rpm -ql` 里 `/usr/lib/systemd/system`（或 `/lib/systemd/system`、`/etc/systemd/system`）下的 `.service` 先 `LoadState=loaded`，条件满足（`ConditionResult≠no`）才 `systemctl start`，且 `systemctl is-active` 输出 `active` | 配置文件缺失/不可读、`LoadState` 非 `loaded`、`start` 非 0、`is-active` 非 `active` 都判红；`ConditionResult=no` 只打印原因、不启动、不判红 |

### 2.1 「基线」的取法

`test_pkgcheck_conf` 的基线就是包自身声明的元数据：配置文件取 `rpm -qc`（即 spec 里的 `%config`），systemd unit 取 `rpm -ql` 里包自己装的 unit 文件。两者都不需要额外维护的基线文件，换了 repo revision 也不会漂。包没有 `%config` 或没有 unit 时该子项没有断言，不算失败；基线里列了但文件缺失、unit 起不来一律判红。

模板 unit（`foo@.service`）没有默认实例，跳过启动并在日志里说明。unit 判定是三态，不把「装了但起不来」一律算红：

1. `systemctl show -p LoadState --value <unit>` 必须是 `loaded`。`not-found` / `bad-setting` / `masked` 判红，失败消息带实测值与 `systemctl show` 的 stderr：这是 unit 文件本身的缺陷。
2. `systemctl show -p ConditionResult --value <unit>` 为 `no` 时打印 `unit <u> 条件未满足（ConditionResult=no），本次不启动` 并跳过该 unit：这是环境没满足（缺配置、缺内核模块、需要集群），不是缺陷，但必须留痕，不许静默跳过。
3. 其余情况 `systemctl start` 并断言 `rc=0` 且 `is-active=active`；失败消息附 `journalctl -u <unit> -n 20 --no-pager` 的末 20 行，用于区分配置错与 unit 写错。

启动前已经 `active` 的 unit 不重启、也不登记成用例启动的（`post_test` 不会停它）。模板 unit 与 `ConditionResult=no` 之外不跳过任何 unit。

### 2.2 跳过约定

只有「环境前置不满足」才跳过：`exit 255`，并在**单独一行**打机器可读的 `skip_reason=<原因>`（同时按仓库规范打 `LOG_WARN "skip: …"`）。当前只有两种：

- `test_pkgcheck_install`：包已在基线镜像里装好。此时卸载会破坏镜像，且安装/卸载的增量观测不到，故整例跳过。
- `test_pkgcheck_conf`：包声明了 unit，但环境里没有 `systemctl`。

包不存在、仓库里装不上、配置文件缺失、`LoadState` 非 `loaded`、`start` 失败或 `is-active` 非 `active`，全部走 `CHECK_RESULT` 判红，不跳过。`ConditionResult=no` 不是跳过（不改退出码），只打印原因后不启动该 unit。

### 2.3 重包标记（`heavy=1`）

安装体积是 `EXECUTE_T=600` 的主要风险。生成器给两类包打 `heavy=1`：从 repodata 读到的包体积 ≥ 100 MiB，或名字属于已知重包族（`qt6-`、`python-torch`、`rocm-`、`linux-firmware`、`texlive`）。标记同时写进两处：

- `gen/pkglist-t2.txt` 的 `# heavy:` 头行（`--check` 由它复现，离线一致）；
- 对应 suite json 的顶层字段 `"heavy": 1`。

标记只作证据，不改变任何断言或跳过逻辑。当前 48 个套件带 `heavy=1`，完整清单就是 `gen/pkglist-t2.txt` 的 `# heavy:` 头行（`--check` 由它复现）。将来 600s 不够时，先看这些套件的 `heavy=1` 标记，不用逐偶发排查。

### 2.4 状态清理

`entries` 和 `conf` 用例如果发现包没装，会自己 `dnf install`，并在 `post_test` 里只卸载自己装的包；`conf` 只停自己启动的 unit（启动前已经 active 的不动）。工作目录统一在 `/tmp/pkgcheck/<pkg>`，`post_test` 删掉。

## 3 生成器

```bash
cd testcases/function-test/packages
python3 gen/gen_pkg_cases.py --repo https://boat.openruyi.cn/creek/rva23/repodata --out .
python3 gen/gen_pkg_cases.py --check
python3 gen/gen_pkg_cases.py --diff <旧清单>
```

- `--repo` 接受 repomd.xml 的 URL、`.../repodata` 目录 URL、仓库根 URL，也接受本地 repomd.xml / repodata 目录（便于离线复核）。生成时读 `repomd.xml` + `primary.xml.gz`，校验 sha256。
- 清单从 repodata 派生，不手写：只取 `riscv64` 与 `noarch`，排除 `-debuginfo/-debugsource/-src/-source/-devel/-static/-doc…/-langpack-*`，以及 provides 以 `crate(`/`go(` 开头的构建期制品（与 `-devel` 同性质）。扩批段（第 201 个起）另按 `EXT_EXCLUDE_RE` 排除字体包、图标主题、文档数据（`docbook-*`）、纯元包（`setup`/`filesystem`/`openruyi-release` 等）、构建期宏包（`*-rpm-macros`）与内核模块源码包（`*-dkms`）：这些装上也无可测行为。
- 排序：常用工具集（`COMMON_TOOLS`，+10000）优先，其余按被依赖次数降序，同分按名字升序。被依赖次数 = 本仓库候选包里 `Requires` 命中该包 `Provides` 能力的边数。**前 200 个冻结**：首批已入库，扩批不改动它们的顺序与内容，所以依赖数只在首批的候选集上统计（多排除一个候选就会改掉别人的依赖数，进而挪动首批位置）。
- 扩批 800 个在冻结的 200 个之后另行取序：先放 `EXTEND_PRIORITY_PREFIXES` 命中的服务类、容器与虚拟化、存储与文件系统工具、语言运行时（这四类被依赖次数极低，`podman` 只有 2，不单独提权会被上千个库挤出 1000），其余按被依赖次数降序补满 1000。提权只作用于第 201 个之后。
- `gen/pkglist-t2.txt` 头部记录 repo、repo revision、生成时刻、排除规则、排序规则与条数。**生成时刻取 repomd revision 的 UTC 时间，不写运行时刻**，所以同一条命令对同一个 repo revision 连跑两次逐字节相同。
- suite json 文件名是 `pkg-<包名>.json`（套件身份 = 文件名，全局唯一），目录仍是 `<包名>/`。`--check` 复现前缀；`--diff` 也按 `pkg-<包名>` 比对并输出。
- 重包标记写在 pkglist 的 `# heavy:` 头行与 suite json 的 `"heavy": 1`，`--check` 由头行复现（见 2.3）。
- 生成是与清单同步的：清单里没有的包目录和 `pkg-*.json` 会被删掉；没有 `pkg-` 前缀的遗留 json 会被 `--check` 判为 stray。
- `--check` 离线工作：读 `gen/pkglist-t2.txt`，按同一套模板重新渲染清单、3000 个用例脚本、1000 个 suite json，与仓库内文件逐字节比对；同时报出清单之外的孤儿包目录/json。比对前把 CRLF 归一成 LF（Windows 上 `core.autocrlf=true` 会把工作区换成 CRLF；仓库内保持一致仍是 LF）。
- `--diff <旧清单>` 报新增/删除/改名，有差异 exit 1，无差异 exit 0。改名从 repodata 的 `Obsoletes`/`Provides` 推断；拿不到元数据时退化为新增/删除并打 warning。

## 4 验收命令

```bash
python3 .github/scripts/check_suite_cases.py --all
python3 .github/scripts/check_trap_override.py --root .
find testcases/function-test/packages -name '*.sh' -print0 | xargs -0 -n1 bash -n
cd testcases/function-test/packages && python3 gen/gen_pkg_cases.py --check
```

预期：os 侧现有套/例数 + 本层 1000 套 / 3000 例（以 rebase 时的 os 头为准），trap 0 命中，`bash -n` 全过，`--check` 0 差异。

## 5 已知限制

- 排序只看流行度，不看安装体积。扩批后有 `qt6-*`、`python-torch*`、`linux-firmware-*`、`texlive-*`、`rocm-*`、`qemu-system`、`rust`、`ceph` 这类大包，`dnf install` 可能接近 600s 上限；这是排序口径的已知代价，不是用例逻辑问题，`heavy=1` 标记供回溯。
- `entries` 用例按规格逐个执行 `--version`/`--help` 并只判返回码。不提供这两个开关的可执行文件会判红，这是规格要求的行为。
- 基线镜像里已装的包，`install` 用例按 2.2 整例跳过。
