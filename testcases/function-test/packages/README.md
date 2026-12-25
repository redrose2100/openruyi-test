# packages：每包一套的包级测试

`function-test/packages` 是「每包一套」的包级测试层：一个生成器、一个检查实现、一批按包名命名的用例套件。**每包多少用例不固定**，由包里实际提供的东西决定：安装与元数据自洽各 1 例恒有，其余按 filelists 里实际存在的可执行文件、systemd unit、`/etc` 配置文件、共享库、语言模块逐项展开（规则见第 2 节）。具体包的功能行为仍由 `function-test` 的 F1–F10 覆盖。

## 1 目录

```
testcases/function-test/packages/
├── README.md
├── lib/pkgcheck.sh                 检查实现（install_pkg / check_meta / check_bin / check_unit / check_conf / check_lib / check_mod）
├── gen/gen_pkg_cases.py            生成器
├── gen/pkglist-t2.txt              1000 个包的清单（生成产物，勿手改）
├── gen/case-plan.txt               每包用例计划 = 用例 inventory（生成产物，勿手改）
├── gen/coverage-report.md          本次生成的实测统计（直方图 / 溢出清单 / 每类条数）
├── <pkg>/
│   ├── test_pkgcheck_install.sh    恒有
│   ├── test_pkgcheck_meta.sh       恒有
│   ├── test_bin_<名>.sh            每个可执行文件 1 例
│   ├── test_unit_<unit>.sh         每个 unit 1 例
│   ├── test_conf_<名>.sh           /etc 下前 3 个文件各 1 例
│   ├── test_lib_soname.sh          有共享库时 1 例
│   └── test_mod_import.sh          有语言模块时 1 例
└── ...
suite2cases/function-test/packages/pkg-<pkg>.json      前 40 例
suite2cases/function-test/packages/pkg-<pkg>-2.json    溢出的后 40 例（-3、-4……）
```

命名有平台约束，不是风格问题：

- **目录用包名**：`testcases/function-test/packages/<pkg>/`。
- **套件 json 用 `pkg-` 前缀**：平台把 `suite2cases/` 下的 **json 文件名**当套件身份（backend `suiteName=fileName`），要求整棵树唯一。包名直接当套件名时，扩批后 `kernel`、`quota` 这类真实包名会与 behavior/matrix 的固定套名撞车，平台侧是静默覆盖，本地按目录查重看不见。前缀把包套件与其它层彻底隔开。
- **用例名从 artifact basename 派生**：`test_bin_<名>`、`test_unit_<unit>`、`test_conf_<名>`，非法字符转 `_`、截断到 60 字符；同一包内重名加 `_2 _3`。固定名只有 `test_pkgcheck_install`、`test_pkgcheck_meta`、`test_lib_soname`、`test_mod_import`。不出现任何全局序号。
- **单套上限 40 例**：超出的按用例顺序溢出到 `pkg-<名>-2`、`-3`……，同一 `path`、不同 `cases` 清单。下限 2 例（install + meta 恒有），所以不会出现空套。

## 2 用例类：例数由覆盖决定

所有用例都 `EXECUTE_T=600`，都只调用 `lib/pkgcheck.sh`，不复制逻辑；都不写 `trap … EXIT`（框架自己装了 EXIT trap 跑 `post_test`）。**没有「每包固定 N 例」这条规则**：例数 = 下表里命中项之和，纯数据包只剩 2 例，`systemd` 这种装 196 个 unit 的包会展开到 300 例以上（按 40 例一套切成 8 套）。

| 用例类 | 触发条件（来自 `filelists.xml.gz`） | 例数 | 用例名 |
| --- | --- | --- | --- |
| 安装/卸载 | 恒有 | 1 | `test_pkgcheck_install` |
| 元数据自洽 | 恒有 | 1 | `test_pkgcheck_meta` |
| 可执行 | `/usr/bin`、`/usr/sbin`、`/usr/libexec` 下的每个文件 | = 二进制数 | `test_bin_<名>` |
| systemd unit | `.service` `.socket` `.timer` `.path`（`/usr/lib/systemd/system/`、`/lib/systemd/system/`、`/etc/systemd/system/`） | = unit 数 | `test_unit_<unit>` |
| 配置文件 | `/etc/**` 下前 3 个文件 | ≤ 3 | `test_conf_<名>` |
| 共享库 | 任一 `/usr/lib(64)`、`/lib(64)` 直接子文件里的 `.so` 或 `.so.<ver>` | 0 或 1 | `test_lib_soname` |
| 语言模块 | 包名或文件路径命中 python/perl 模块形态 | 0 或 1 | `test_mod_import` |

每个类的断言与失败口径：

| 用例类 | 断言 | 失败时的口径 |
| --- | --- | --- |
| `test_pkgcheck_install` | `dnf install` 返回 0；`rpm -V` 返回 0 且无输出；`dnf remove` 返回 0；卸载后 `rpm -q` 非 0；卸载前包内存在的每个普通文件卸载后都不存在 | 打出期望值与实测值（返回码、`rpm -V` 输出、残留文件路径） |
| `test_pkgcheck_meta` | `rpm -ql` 非空；`rpm -qR` 的每条需求（`rpmlib(...)` 除外）都有 `rpm -q --whatprovides` 提供者；`rpm -qf --qf '%{NAME}'` 批量反查归本包；`dnf repoquery --requires` 返回 0 | 空清单、未满足需求（列全部）、归属异常（列实测包名）、repoquery 返回码，逐项判红 |
| `test_bin_<名>` | 文件存在且可执行；`command -v <名>` 命中（`/usr/libexec` 类不在 PATH 的退回声明路径）；超时 10s 依次试 `--version` / `--help` / `-h`，至少一支返回 0 | 文件缺失/不可执行、rc 为 126/127/139（不可执行/找不到/段错误）直接判红；三支全失败列出三个返回码与日志末行 |
| `test_unit_<unit>` | unit 文件存在；`systemctl cat` 返回 0；三态判定见 2.1 | 文件缺失、`cat` 非 0、`LoadState` 非 `loaded`、`start` 非 0、`is-active` 非 `active`；起不来带 journal 末 20 行 |
| `test_conf_<名>` | 路径存在、可读、非空（普通文件）；mode/属主/属组与 `rpm -ql --dump` 的记录一致 | 逐项给出期望值与实测值；不做「必须 644」这类自造期望 |
| `test_lib_soname` | `ldconfig -p` 能按 soname 解析；该文件 `ldd` 输出里没有 `not found` | 未解析的 soname、存在未解析依赖（列出原文） |
| `test_mod_import` | `python3 -c 'import <mod>'` 返回 0；perl 模块用 `perl -M<mod> -e1` 返回 0 | 解释器缺失或返回码非 0，带 stderr 末 3 行 |

### 2.1 「基线」的取法

基线全部来自包自身的元数据，不维护任何额外基线文件，换 repo revision 也不会漂：

- 用例集合（哪些文件要测）：`filelists.xml.gz` 里包自己的文件清单，按第 2 节的触发条件展开成 `gen/case-plan.txt`。
- 配置文件的 mode/属主/属组：`rpm -ql --dump` 里包自己声明的记录。
- systemd unit：`rpm -ql` 里包自己装的 unit 文件。

包里没有某一类东西时该类不出用例（不是失败），出了用例但文件缺失、unit 起不来、soname 解析不到、模块导不进一律判红。

模板 unit（`foo@.service`）没有默认实例，跳过启动并在日志里说明。unit 判定是三态，不把「装了但起不来」一律算红：

1. `systemctl show -p LoadState --value <unit>` 必须是 `loaded`。`not-found` / `bad-setting` / `masked` 判红，失败消息带实测值与 `systemctl show` 的 stderr：这是 unit 文件本身的缺陷。
2. `systemctl show -p ConditionResult --value <unit>` 为 `no` 时打印 `unit <u> 条件未满足（ConditionResult=no），本次不启动` 并跳过该 unit：这是环境没满足（缺配置、缺内核模块、需要集群），不是缺陷，但必须留痕，不许静默跳过。
3. 其余情况 `systemctl start` 并断言 `rc=0` 且 `is-active=active`；失败消息附 `journalctl -u <unit> -n 20 --no-pager` 的末 20 行，用于区分配置错与 unit 写错。

启动前已经 `active` 的 unit 不重启、也不登记成用例启动的（`post_test` 不会停它）。模板 unit 与 `ConditionResult=no` 之外不跳过任何 unit。

### 2.2 跳过约定

只有「环境前置不满足」才跳过：`exit 255`，并在**单独一行**打机器可读的 `skip_reason=<原因>`（同时按仓库规范打 `LOG_WARN "skip: …"`）。当前只有两种：

- `test_pkgcheck_install`：包已在基线镜像里装好。此时卸载会破坏镜像，且安装/卸载的增量观测不到，故整例跳过。
- `test_unit_<unit>`：包声明了 unit，但环境里没有 `systemctl`。

包不存在、仓库里装不上、配置文件缺失、`LoadState` 非 `loaded`、`start` 失败或 `is-active` 非 `active`，全部走 `CHECK_RESULT` 判红，不跳过。`ConditionResult=no` 不是跳过（不改退出码），只打印原因后不启动该 unit。

### 2.3 重包标记（`heavy=1`）

安装体积是 `EXECUTE_T=600` 的主要风险。生成器给两类包打 `heavy=1`：从 repodata 读到的包体积 ≥ 100 MiB，或名字属于已知重包族（`qt6-`、`python-torch`、`rocm-`、`linux-firmware`、`texlive`）。标记同时写进两处：

- `gen/pkglist-t2.txt` 的 `# heavy:` 头行（`--check` 由它复现，离线一致）；
- 对应 suite json 的顶层字段 `"heavy": 1`。

标记只作证据，不改变任何断言或跳过逻辑。当前 48 个重包（溢出成 53 个套件）带 `heavy=1`，完整清单就是 `gen/pkglist-t2.txt` 的 `# heavy:` 头行（`--check` 由它复现）。将来 600s 不够时，先看这些套件的 `heavy=1` 标记，不用逐偶发排查。

### 2.4 状态清理

除 `test_pkgcheck_install` 外的用例如果发现包没装，会自己 `dnf install`，并在 `post_test` 里只卸载自己装的包；`test_unit_<unit>` 只停自己启动的 unit（启动前已经 active 的不动）。工作目录统一在 `/tmp/pkgcheck/<pkg>`，`post_test` 删掉。

## 3 生成器

```bash
cd testcases/function-test/packages
python3 gen/gen_pkg_cases.py --repo https://boat.openruyi.cn/creek/rva23/repodata --out .
python3 gen/gen_pkg_cases.py --check
python3 gen/gen_pkg_cases.py --diff <旧清单>
```

- `--repo` 接受 repomd.xml 的 URL、`.../repodata` 目录 URL、仓库根 URL，也接受本地 repomd.xml / repodata 目录（便于离线复核）。生成时读 `repomd.xml`，再按其中的 `location` 取 `primary.xml.gz`（选包）与 `filelists.xml.gz`（展开用例），两者都校验 sha256。**不要拼 metadata 路径**：文件名带内容哈希，只能从 repomd 里取。
- 用例展开只看 filelists 的 `<file>` 条目，`type="dir"` 的目录条目跳过（否则 `/etc/foo` 这种目录会被当成配置文件去比 mode/owner）。每包至少 2 例（install + meta），不会出现空套。
- 清单从 repodata 派生，不手写：只取 `riscv64` 与 `noarch`，排除 `-debuginfo/-debugsource/-src/-source/-devel/-static/-doc…/-langpack-*`，以及 provides 以 `crate(`/`go(` 开头的构建期制品（与 `-devel` 同性质）。扩批段（第 201 个起）另按 `EXT_EXCLUDE_RE` 排除字体包、图标主题、文档数据（`docbook-*`）、纯元包（`setup`/`filesystem`/`openruyi-release` 等）、构建期宏包（`*-rpm-macros`）与内核模块源码包（`*-dkms`）：这些装上也无可测行为。
- 排序：常用工具集（`COMMON_TOOLS`，+10000）优先，其余按被依赖次数降序，同分按名字升序。被依赖次数 = 本仓库候选包里 `Requires` 命中该包 `Provides` 能力的边数。**前 200 个冻结**：首批已入库，扩批不改动它们的顺序与内容，所以依赖数只在首批的候选集上统计（多排除一个候选就会改掉别人的依赖数，进而挪动首批位置）。
- 扩批 800 个在冻结的 200 个之后另行取序：先放 `EXTEND_PRIORITY_PREFIXES` 命中的服务类、容器与虚拟化、存储与文件系统工具、语言运行时（这四类被依赖次数极低，`podman` 只有 2，不单独提权会被上千个库挤出 1000），其余按被依赖次数降序补满 1000。提权只作用于第 201 个之后。
- `gen/pkglist-t2.txt` 头部记录 repo、repo revision、生成时刻、排除规则、排序规则与条数。**生成时刻取 repomd revision 的 UTC 时间，不写运行时刻**，所以同一条命令对同一个 repo revision 连跑两次逐字节相同。
- suite json 文件名是 `pkg-<包名>.json`（套件身份 = 文件名，全局唯一），目录仍是 `<包名>/`。`--check` 复现前缀；`--diff` 也按 `pkg-<包名>` 比对并输出。
- 重包标记写在 pkglist 的 `# heavy:` 头行与 suite json 的 `"heavy": 1`，`--check` 由头行复现（见 2.3）。
- 生成是与清单同步的：清单里没有的包目录和 `pkg-*.json` 会被删掉；没有 `pkg-` 前缀的遗留 json 会被 `--check` 判为 stray。
- `gen/case-plan.txt` 是用例 inventory：一行一例（`包名 TAB 类 TAB 用例名 TAB 参数…`），顺序即用例顺序。`--check` 由它复现全部脚本与 json，并校验「由 `(类, 参数)` 重新派生的用例名 == 计划里的用例名」，防止命名逻辑漂移。
- `gen/coverage-report.md` 是本次生成的实测统计（直方图、总套/总例、溢出套清单、每类条数），样例见 §4。
- `--check` 离线工作：读 `gen/pkglist-t2.txt` + `gen/case-plan.txt`，按同一套模板重新渲染清单、计划、报告、全部用例脚本与 suite json，与仓库内文件逐字节比对；并自检 `emitted_cases == inventory_cases`、无套 >40 例、无套 <2 例、无重名、无空 cases；同时报出清单之外的孤儿包目录/json。比对前把 CRLF 归一成 LF（Windows 上 `core.autocrlf=true` 会把工作区换成 CRLF；仓库内保持一致仍是 LF）。
- `--check --repo <url>` 额外按线上 `filelists.xml.gz` 复算一遍 inventory，与仓库里的 `gen/case-plan.txt` 逐字节比对：filelists 变了而没重生成会直接判红，不会静默放过。
- `--diff <旧清单>` 报新增/删除/改名，有差异 exit 1，无差异 exit 0。改名从 repodata 的 `Obsoletes`/`Provides` 推断；拿不到元数据时退化为新增/删除并打 warning。

## 4 验收命令

当前实测（repo revision `1797901984`）：1000 个包、1042 个套件、7323 个用例
（install 1000 / meta 1000 / bin 3728 / unit 546 / conf 292 / lib 535 / mod 222）。
每包例数分布：1–2 例 48 包、3–5 例 691 包、6–10 例 146 包、11–20 例 67 包、21–40 例 31 包、>40 例溢出 17 包；最大单包 305 例（`systemd`，切成 8 套）。完整数据见 `gen/coverage-report.md`。

```bash
python3 .github/scripts/check_suite_cases.py --all
python3 .github/scripts/check_trap_override.py --root .
find testcases/function-test/packages -name '*.sh' -print0 | xargs -0 -n1 bash -n
cd testcases/function-test/packages && python3 gen/gen_pkg_cases.py --check
```

预期：`check_suite_cases` 0 error（本层 1042 套 / 7323 例），`check_trap_override` ok，`bash -n` 全过，`--check` 0 差异且打印 `emitted_cases == inventory_cases`。

## 5 已知限制

- 排序只看流行度，不看安装体积。扩批后有 `qt6-*`、`python-torch*`、`linux-firmware-*`、`texlive-*`、`rocm-*`、`qemu-system`、`rust`、`ceph` 这类大包，`dnf install` 可能接近 600s 上限；这是排序口径的已知代价，不是用例逻辑问题，`heavy=1` 标记供回溯。
- `test_bin_<名>` 按规格逐个执行 `--version`/`--help`/`-h` 并只判返回码，三支全失败才判红。三支都不支持的可执行文件会判红，这是规格要求的行为；`/usr/sbin` 下的守护进程名单只跑 `--help`，绝不 start。
- `/etc` 下前 3 个文件按路径字典序取，不区分「配置」与「运行期数据」；mode/属主/属组一律以 `rpm -ql --dump` 为准，不做额外期望。
- `test_mod_import` 的模块名从 site-packages / perl5 的文件路径推导（`python-pyyaml` → `yaml`、`python-pillow` → `PIL`），不靠 dist 名硬映射；包名与文件名都给不出模块名时不出该例。
- 基线镜像里已装的包，`install` 用例按 2.2 整例跳过。
